import AVFoundation
import CoreGraphics
import CoreImage
import CoreMedia
import Foundation
import ImageIO
import ScreenCaptureKit
import UniformTypeIdentifiers

struct RecordOptions {
    let displayID: CGDirectDisplayID
    let selectionTopLeft: CGRect
    let scaleFactor: CGFloat
    let format: RecordFormat
    let fps: Int
    let captureSystemAudio: Bool
    let showCursor: Bool
    let outputDirectory: String
}

final class ScreenRecorderService: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "io.myshot.recorder.queue", qos: .userInitiated)
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    private var stream: SCStream?
    private var assetWriter: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var sessionStarted = false

    private var gifDestination: CGImageDestination?
    private var gifFrameDelay: Double = 1.0 / 15.0
    private var gifFrameCount: Int = 0

    private var outputURL: URL?
    private var options: RecordOptions?
    private var isPaused: Bool = false
    private var isStopping: Bool = false

    func start(options: RecordOptions) async throws -> URL {
        self.options = options
        self.isPaused = false
        self.isStopping = false
        self.sessionStarted = false
        self.gifFrameCount = 0

        let dirURL = URL(fileURLWithPath: options.outputDirectory, isDirectory: true)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
        let ts = Int(Date().timeIntervalSince1970)
        let fileURL = dirURL.appendingPathComponent("myShot_Rec_\(ts).\(options.format.fileExtension)")
        if FileManager.default.fileExists(atPath: fileURL.path) {
            try? FileManager.default.removeItem(at: fileURL)
        }
        self.outputURL = fileURL

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let scDisplay = content.displays.first(where: { $0.displayID == options.displayID }) ?? content.displays.first else {
            throw NSError(domain: "myShot", code: 1, userInfo: [NSLocalizedDescriptionKey: "未找到可录制的显示器"])
        }

        let myPID = ProcessInfo.processInfo.processIdentifier
        let ownApps = content.applications.filter { $0.processID == myPID }
        let filter = SCContentFilter(display: scDisplay, excludingApplications: ownApps, exceptingWindows: [])

        // Compute clean even pixel dimensions
        let rawW = Int((options.selectionTopLeft.width * options.scaleFactor).rounded())
        let rawH = Int((options.selectionTopLeft.height * options.scaleFactor).rounded())

        let targetW: Int
        let targetH: Int
        if options.format == .gif && rawW > 960 {
            let ratio = 960.0 / Double(rawW)
            targetW = 960
            targetH = max(2, Int((Double(rawH) * ratio).rounded()) & ~1)
        } else {
            targetW = max(2, rawW & ~1)
            targetH = max(2, rawH & ~1)
        }

        let scConfig = SCStreamConfiguration()
        scConfig.sourceRect = options.selectionTopLeft
        scConfig.width = targetW
        scConfig.height = targetH
        scConfig.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(max(5, options.fps)))
        scConfig.pixelFormat = kCVPixelFormatType_32BGRA
        scConfig.showsCursor = options.showCursor
        scConfig.queueDepth = 5
        if options.format != .gif && options.captureSystemAudio {
            scConfig.capturesAudio = true
            scConfig.excludesCurrentProcessAudio = true
            scConfig.sampleRate = 48_000
            scConfig.channelCount = 2
        } else {
            scConfig.capturesAudio = false
        }

        if options.format == .gif {
            self.gifFrameDelay = 1.0 / Double(max(5, options.fps))
            guard let dest = CGImageDestinationCreateWithURL(fileURL as CFURL, UTType.gif.identifier as CFString, 0, nil) else {
                throw NSError(domain: "myShot", code: 2, userInfo: [NSLocalizedDescriptionKey: "无法创建 GIF 文件"])
            }
            let fileProps: [CFString: Any] = [
                kCGImagePropertyGIFDictionary: [
                    kCGImagePropertyGIFLoopCount: 0
                ]
            ]
            CGImageDestinationSetProperties(dest, fileProps as CFDictionary)
            self.gifDestination = dest
        } else {
            let fileType: AVFileType = (options.format == .mov) ? .mov : .mp4
            let writer = try AVAssetWriter(outputURL: fileURL, fileType: fileType)

            let bitrate = max(4_000_000, targetW * targetH * 6)
            let videoSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: targetW,
                AVVideoHeightKey: targetH,
                AVVideoCompressionPropertiesKey: [
                    AVVideoAverageBitRateKey: bitrate,
                    AVVideoExpectedSourceFrameRateKey: options.fps,
                    AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
                ]
            ]
            let vInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            vInput.expectsMediaDataInRealTime = true
            if writer.canAdd(vInput) {
                writer.add(vInput)
            }
            self.videoInput = vInput

            if options.captureSystemAudio {
                let audioSettings: [String: Any] = [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: 48_000,
                    AVNumberOfChannelsKey: 2,
                    AVEncoderBitRateKey: 128_000
                ]
                let aInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
                aInput.expectsMediaDataInRealTime = true
                if writer.canAdd(aInput) {
                    writer.add(aInput)
                    self.audioInput = aInput
                }
            }

            writer.startWriting()
            self.assetWriter = writer
        }

        let scStream = SCStream(filter: filter, configuration: scConfig, delegate: self)
        try scStream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        if options.format != .gif && options.captureSystemAudio {
            try scStream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        }
        try await scStream.startCapture()
        self.stream = scStream
        return fileURL
    }

    func setPaused(_ paused: Bool) {
        queue.async { [weak self] in
            self?.isPaused = paused
        }
    }

    func stop() async -> URL? {
        queue.sync { isStopping = true }

        if let s = stream {
            try? await s.stopCapture()
            stream = nil
        }

        return await withCheckedContinuation { continuation in
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: nil)
                    return
                }
                let savedURL = self.outputURL

                if let dest = self.gifDestination {
                    let ok = self.gifFrameCount > 0 && CGImageDestinationFinalize(dest)
                    self.gifDestination = nil
                    continuation.resume(returning: ok ? savedURL : nil)
                    return
                }

                guard let writer = self.assetWriter else {
                    continuation.resume(returning: nil)
                    return
                }
                self.videoInput?.markAsFinished()
                self.audioInput?.markAsFinished()

                if self.sessionStarted && writer.status == .writing {
                    writer.finishWriting {
                        let ok = writer.status == .completed
                        self.assetWriter = nil
                        self.videoInput = nil
                        self.audioInput = nil
                        continuation.resume(returning: ok ? savedURL : nil)
                    }
                } else {
                    writer.cancelWriting()
                    self.assetWriter = nil
                    self.videoInput = nil
                    self.audioInput = nil
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    // MARK: - SCStreamOutput

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of outputType: SCStreamOutputType) {
        guard !isStopping, !isPaused, CMSampleBufferIsValid(sampleBuffer) else { return }

        if let dest = gifDestination {
            guard outputType == .screen, let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
            let ciImg = CIImage(cvPixelBuffer: pixelBuffer)
            if let cg = ciContext.createCGImage(ciImg, from: ciImg.extent) {
                let frameProps: [CFString: Any] = [
                    kCGImagePropertyGIFDictionary: [
                        kCGImagePropertyGIFDelayTime: gifFrameDelay,
                        kCGImagePropertyGIFUnclampedDelayTime: gifFrameDelay
                    ]
                ]
                CGImageDestinationAddImage(dest, cg, frameProps as CFDictionary)
                gifFrameCount += 1
            }
            return
        }

        guard let writer = assetWriter, writer.status == .writing else { return }

        if outputType == .screen {
            guard CMSampleBufferGetImageBuffer(sampleBuffer) != nil else { return }
            let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            if !sessionStarted {
                writer.startSession(atSourceTime: pts)
                sessionStarted = true
            }
            if let vIn = videoInput, vIn.isReadyForMoreMediaData {
                vIn.append(sampleBuffer)
            }
        } else if outputType == .audio {
            guard sessionStarted, let aIn = audioInput, aIn.isReadyForMoreMediaData else { return }
            aIn.append(sampleBuffer)
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        NSLog("[myShot] SCStream stopped with error: \(error.localizedDescription)")
    }
}
