import AudioToolbox
import AVFoundation
import CoreAudio
import CoreGraphics
import CoreImage
import CoreMedia
import Foundation
import ImageIO
import ScreenCaptureKit
import UniformTypeIdentifiers
import VideoToolbox

// MARK: - macOS CoreAudio Input Device Discovery

struct AudioInputDevice: Identifiable, Equatable {
    let deviceID: AudioDeviceID
    let uid: String
    let name: String

    var id: String { uid }
}

enum AudioInputDeviceManager {
    static func defaultInputDeviceID() -> AudioDeviceID? {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )
        guard status == noErr, deviceID != kAudioObjectUnknown else { return nil }
        return deviceID
    }

    static func listInputDevices() -> [AudioInputDevice] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return []
        }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &deviceIDs) == noErr else {
            return []
        }

        var results: [AudioInputDevice] = []
        for devID in deviceIDs {
            guard hasInputChannels(deviceID: devID),
                  let uid = stringProperty(deviceID: devID, selector: kAudioDevicePropertyDeviceUID),
                  let name = stringProperty(deviceID: devID, selector: kAudioObjectPropertyName) else {
                continue
            }
            results.append(AudioInputDevice(deviceID: devID, uid: uid, name: name))
        }
        return results
    }

    static func defaultInputDeviceName() -> String? {
        guard let defID = defaultInputDeviceID() else { return nil }
        return stringProperty(deviceID: defID, selector: kAudioObjectPropertyName)
    }

    static func inputDevice(withID deviceID: AudioDeviceID) -> AudioInputDevice? {
        guard let uid = stringProperty(deviceID: deviceID, selector: kAudioDevicePropertyDeviceUID),
              let name = stringProperty(deviceID: deviceID, selector: kAudioObjectPropertyName) else { return nil }
        return AudioInputDevice(deviceID: deviceID, uid: uid, name: name)
    }

    static func deviceID(forUID uid: String?) -> AudioDeviceID? {
        guard let uid, !uid.isEmpty else { return nil }
        return listInputDevices().first(where: { $0.uid == uid })?.deviceID
    }

    private static func hasInputChannels(deviceID: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr,
              size > 0 else {
            return false
        }
        let rawPtr = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { rawPtr.deallocate() }
        let ablPtr = rawPtr.assumingMemoryBound(to: AudioBufferList.self)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, ablPtr) == noErr else {
            return false
        }
        let abl = UnsafeMutableAudioBufferListPointer(ablPtr)
        return abl.reduce(0) { $0 + Int($1.mNumberChannels) } > 0
    }

    private static func stringProperty(deviceID: AudioDeviceID, selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfStr: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &cfStr)
        guard status == noErr, let value = cfStr?.takeRetainedValue() else { return nil }
        return value as String
    }
}

// MARK: - Record Options

struct RecordOptions {
    let displayID: CGDirectDisplayID
    let selectionTopLeft: CGRect
    let scaleFactor: CGFloat
    let format: RecordFormat
    let fps: Int
    let captureSystemAudio: Bool
    let captureMicrophone: Bool
    let preferredMicDeviceUID: String?
    let showCursor: Bool
    let includedWindowIDs: [CGWindowID]
    let outputDirectory: String
    let quality: RecordQuality
    /// Full Retina resolution; false records 1 pixel per point.
    let retina: Bool
    let gifMaxWidth: Int

    init(
        displayID: CGDirectDisplayID,
        selectionTopLeft: CGRect,
        scaleFactor: CGFloat,
        format: RecordFormat,
        fps: Int,
        captureSystemAudio: Bool,
        captureMicrophone: Bool = false,
        preferredMicDeviceUID: String? = nil,
        showCursor: Bool,
        includedWindowIDs: [CGWindowID] = [],
        outputDirectory: String,
        quality: RecordQuality = .high,
        retina: Bool = true,
        gifMaxWidth: Int = 960
    ) {
        self.displayID = displayID
        self.selectionTopLeft = selectionTopLeft
        self.scaleFactor = scaleFactor
        self.format = format
        self.fps = fps
        self.captureSystemAudio = captureSystemAudio
        self.captureMicrophone = captureMicrophone
        self.preferredMicDeviceUID = preferredMicDeviceUID
        self.showCursor = showCursor
        self.includedWindowIDs = includedWindowIDs
        self.outputDirectory = outputDirectory
        self.quality = quality
        self.retina = retina
        self.gifMaxWidth = max(160, gifMaxWidth)
    }
}

// MARK: - AVAudioEngine + AVAudioConverter Microphone Capturer (Supports AirPods / Bluetooth HFP / USB / Built-in)

/// What became of the microphone while recording, when it is no longer the one recording began with.
enum MicrophoneChange: Equatable {
    /// Recording goes on with another microphone.
    case switched(to: String)
    /// No microphone could be started again; the rest of the recording has no voice.
    case lost
    /// A microphone works again after `lost`.
    case restored(to: String)
    /// The microphone chosen in Settings or the bar was not connected when recording began.
    case chosenMissing(using: String)
    /// The chosen microphone is connected, but macOS did not let myShot record from it.
    case chosenUnusable(using: String)

    var localizedMessage: String {
        switch self {
        case let .switched(name):
            return L10n.t("麦克风已变化，现在用「\(name)」录音", "The microphone changed. Now recording from “\(name)”")
        case .lost:
            return L10n.t("麦克风已断开，之后的录屏没有人声", "The microphone was lost. The rest of the recording has no voice")
        case let .restored(name):
            return L10n.t("麦克风已恢复，现在用「\(name)」录音", "The microphone is back. Now recording from “\(name)”")
        case let .chosenMissing(name):
            return L10n.t("所选的麦克风没有连接，正在用「\(name)」录音", "The chosen microphone isn’t connected. Recording from “\(name)”")
        case let .chosenUnusable(name):
            return L10n.t("所选的麦克风无法使用，正在用「\(name)」录音", "The chosen microphone can’t be used. Recording from “\(name)”")
        }
    }
}

/// Puts a microphone that sits on one side only on both. An audio interface with two inputs gives
/// two channels, and with a microphone in the first the voice would be heard on the left alone.
/// Used from one thread at a time.
final class OneSidedInput {
    /// The loudest sample on each side so far.
    private var peaks: (left: Float, right: Float) = (0, 0)
    /// Loud enough to be a voice rather than noise.
    static let voiceLevel: Float = 0.02
    /// An unused input is at least 40 dB below the one in use; the two sides of a stereo
    /// microphone are never that far apart.
    static let silentRatio: Float = 0.01

    func fillSilentSide(of interleavedStereo: inout [Float]) {
        let frames = interleavedStereo.count / 2
        for frame in 0..<frames {
            peaks.left = max(peaks.left, abs(interleavedStereo[frame * 2]))
            peaks.right = max(peaks.right, abs(interleavedStereo[frame * 2 + 1]))
        }
        let louder = max(peaks.left, peaks.right)
        guard louder >= Self.voiceLevel, min(peaks.left, peaks.right) < louder * Self.silentRatio else { return }
        let source = peaks.left > peaks.right ? 0 : 1
        for frame in 0..<frames {
            interleavedStereo[frame * 2 + 1 - source] = interleavedStereo[frame * 2 + source]
        }
    }
}

final class MicrophoneAudioCapturer {
    /// The engine in use, replaced on every start: one whose device went away, or that failed to
    /// start, keeps its old format and its tap, and a second tap on it would crash.
    private var engine: AVAudioEngine?
    private var converter: AVAudioConverter?
    private let targetFormat: AVAudioFormat
    /// Serializes start, stop, and restarts after a device change; guards the state above and below.
    private let control = DispatchQueue(label: "io.myshot.recorder.microphone")
    /// Starts again as the last `start` did; nil while stopped.
    private var restart: (() throws -> Void)?
    private var configurationObserver: NSObjectProtocol?
    /// Told, on `control`, when a restart ends up on another microphone or on none.
    private var onChange: ((MicrophoneChange) -> Void)?
    /// The microphone last started, kept while a restart is tried to tell whether it is the same one.
    private var deviceInUse: AudioInputDevice?
    /// The chosen microphone is connected but could not be selected, so the default one is used.
    private var chosenDeviceFailed = false
    /// Restarts in a row without the microphone having run steadily in between.
    private var restartCount = 0
    private var lastRestartUptime: TimeInterval = 0
    /// `lost` was reported. Starting is still tried now and then: the microphone may be plugged in
    /// again, and on a Mac without a built-in one there is no other to go on with.
    private var isLost = false
    /// Counts starts and stops, so what was scheduled for an earlier one does nothing.
    private var session = 0

    static let targetSampleRate: Double = 48_000
    static let maxRestartsInARow = 5
    static let restartDelay: TimeInterval = 0.3
    static let retryDelayWhenLost: TimeInterval = 5
    /// How long a microphone that came back must run before it counts as back.
    static let steadyTime: TimeInterval = 2

    init() {
        self.targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: Self.targetSampleRate,
            channels: 2,
            interleaved: true
        )!
    }

    func start(
        preferredDeviceUID: String?,
        onSamples: @escaping ([Float]) -> Void,
        onLevel: ((Float) -> Void)? = nil,
        onChange: ((MicrophoneChange) -> Void)? = nil
    ) throws {
        try control.sync {
            tearDown()
            restartCount = 0
            self.onChange = onChange
            try startEngine(preferredDeviceUID: preferredDeviceUID, onSamples: onSamples, onLevel: onLevel)
            if chosenDeviceFailed {
                onChange?(.chosenUnusable(using: deviceInUse?.name ?? L10n.t("默认麦克风", "Default Microphone")))
            }
            restart = { [weak self] in
                try self?.startEngine(preferredDeviceUID: preferredDeviceUID, onSamples: onSamples, onLevel: onLevel)
            }
        }
    }

    /// Runs on `control`, after `tearDown`.
    private func startEngine(
        preferredDeviceUID: String?,
        onSamples: @escaping ([Float]) -> Void,
        onLevel: ((Float) -> Void)?
    ) throws {
        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        var deviceID = AudioInputDeviceManager.defaultInputDeviceID()
        chosenDeviceFailed = false
        if let preferredID = AudioInputDeviceManager.deviceID(forUID: preferredDeviceUID),
           let audioUnit = inputNode.audioUnit {
            var devID = preferredID
            let err = AudioUnitSetProperty(
                audioUnit,
                kAudioOutputUnitProperty_CurrentDevice,
                kAudioUnitScope_Global,
                0,
                &devID,
                UInt32(MemoryLayout<AudioDeviceID>.size)
            )
            if err != noErr {
                NSLog("[myShot] Warning: failed to bind preferred mic device (status=\(err)), falling back to system default input")
                // The default may be the chosen one, and then nothing is lost.
                chosenDeviceFailed = preferredID != deviceID
            } else {
                deviceID = preferredID
            }
        }

        let hwFormat = inputNode.outputFormat(forBus: 0)
        guard hwFormat.sampleRate > 0, hwFormat.channelCount > 0 else {
            throw NSError(domain: "myShot", code: 13, userInfo: [
                NSLocalizedDescriptionKey: L10n.t("麦克风的输入格式无法使用，请检查耳机或“声音”设置中的输入设备", "The microphone’s input format isn’t usable — check the headset or the input in Sound settings")
            ])
        }

        guard let conv = AVAudioConverter(from: hwFormat, to: targetFormat) else {
            throw NSError(domain: "myShot", code: 14, userInfo: [
                NSLocalizedDescriptionKey: L10n.t("无法准备麦克风录音", "Couldn’t prepare the microphone for recording")
            ])
        }
        self.converter = conv

        // ~20ms tap buffer at hardware sample rate
        let tapFrames = AVAudioFrameCount(max(256, min(4096, Int(hwFormat.sampleRate * 0.02))))
        let targetFmt = self.targetFormat
        let oneSided = OneSidedInput()

        inputNode.installTap(onBus: 0, bufferSize: tapFrames, format: hwFormat) { [weak conv] buffer, _ in
            guard let conv else { return }
            if let levelCallback = onLevel {
                let peak = Self.computePeakLevel(buffer: buffer)
                levelCallback(peak)
            }
            if var converted = Self.convertToInterleavedStereoFloat48k(buffer: buffer, converter: conv, targetFormat: targetFmt),
               !converted.isEmpty {
                oneSided.fillSilentSide(of: &converted)
                onSamples(converted)
            }
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            inputNode.removeTap(onBus: 0)
            converter = nil
            throw error
        }
        self.engine = engine
        deviceInUse = deviceID.flatMap(AudioInputDeviceManager.inputDevice(withID:))

        // The engine stops itself when the input changes: a headset that disconnects, or one that
        // switches to its call mode as the microphone opens. Without starting again, the rest of
        // the recording would have no voice in it.
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: nil
        ) { [weak self, weak engine] _ in
            // Not here: the engine must not be released while it posts this.
            self?.control.asyncAfter(deadline: .now() + Self.restartDelay) { [weak self] in
                guard let self, let engine, self.engine === engine, !engine.isRunning else { return }
                // The level meter would stay at the last loud moment otherwise.
                onLevel?(0)
                self.restartAfterDeviceChange()
            }
        }
    }

    /// Runs on `control`. The chosen microphone is used again if it is still there, and the
    /// system's default input otherwise, as when a recording starts.
    /// - Parameter isRetry: called by `retry(after:)` rather than for a change of the devices.
    private func restartAfterDeviceChange(isRetry: Bool = false) {
        guard let restart else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if isLost {
            // One that comes back only to stop again must not be restarted without a break.
            guard isRetry else { return retry(after: Self.retryDelayWhenLost) }
        } else {
            if now - lastRestartUptime > 10 { restartCount = 0 }
            guard restartCount < Self.maxRestartsInARow else {
                NSLog("[myShot] The microphone keeps changing; recording goes on without it")
                isLost = true
                onChange?(.lost)
                return retry(after: Self.retryDelayWhenLost)
            }
        }
        restartCount += 1
        lastRestartUptime = now
        tearDownEngine()
        let previous = deviceInUse
        do {
            try restart()
            if isLost {
                reportRestoredWhenSteady()
                return
            }
            // A headset switching to its call mode restarts too, but is still the same microphone.
            if let deviceInUse, deviceInUse.uid != previous?.uid {
                onChange?(.switched(to: deviceInUse.name))
            }
        } catch {
            NSLog("[myShot] Couldn’t restart the microphone after a device change: \(error.localizedDescription)")
            // The new default input can take a moment to appear.
            retry(after: isLost ? Self.retryDelayWhenLost : 1)
        }
    }

    /// Runs on `control`: tries again later unless a microphone runs by then.
    private func retry(after delay: TimeInterval) {
        let session = self.session
        control.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.session == session, self.engine?.isRunning != true else { return }
            self.restartAfterDeviceChange(isRetry: true)
        }
    }

    /// Runs on `control`, after a start while the microphone counts as lost.
    private func reportRestoredWhenSteady() {
        let session = self.session
        guard let started = engine else { return }
        control.asyncAfter(deadline: .now() + Self.steadyTime) { [weak self, weak started] in
            guard let self, let started, self.session == session, self.isLost,
                  self.engine === started, started.isRunning else { return }
            self.isLost = false
            self.restartCount = 0
            self.onChange?(.restored(to: self.deviceInUse?.name ?? L10n.t("默认麦克风", "Default Microphone")))
        }
    }

    func stop() {
        control.sync { tearDown() }
    }

    private func tearDown() {
        session += 1
        restart = nil
        onChange = nil
        deviceInUse = nil
        isLost = false
        tearDownEngine()
    }

    private func tearDownEngine() {
        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
        }
        configurationObserver = nil
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        engine = nil
        converter = nil
    }

    /// Resamples and channel-converts any AVAudioPCMBuffer (e.g. 16kHz/24kHz mono Bluetooth headset, 44.1kHz USB) into 48kHz stereo interleaved Float32.
    static func convertToInterleavedStereoFloat48k(
        buffer: AVAudioPCMBuffer,
        converter: AVAudioConverter,
        targetFormat: AVAudioFormat
    ) -> [Float]? {
        let inRate = buffer.format.sampleRate
        guard inRate > 0, buffer.frameLength > 0 else { return nil }

        let ratio = targetFormat.sampleRate / inRate
        let outCapacity = AVAudioFrameCount(max(16, Int(ceil(Double(buffer.frameLength) * ratio)) + 32))
        guard let outBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: outCapacity) else {
            return nil
        }

        var consumed = false
        var convError: NSError?
        let status = converter.convert(to: outBuffer, error: &convError) { _, outStatus in
            if consumed {
                outStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            outStatus.pointee = .haveData
            return buffer
        }

        guard convError == nil,
              (status == .haveData || status == .inputRanDry || status == .endOfStream),
              outBuffer.frameLength > 0 else {
            return nil
        }

        let frames = Int(outBuffer.frameLength)
        let abl = UnsafeMutableAudioBufferListPointer(outBuffer.mutableAudioBufferList)
        guard let mData = abl.first?.mData else { return nil }
        let floatPtr = mData.assumingMemoryBound(to: Float.self)
        let count = frames * 2
        return Array(UnsafeBufferPointer(start: floatPtr, count: count))
    }

    /// The loudest channel counts: a microphone can be in the second input of an audio interface.
    static func computePeakLevel(buffer: AVAudioPCMBuffer) -> Float {
        guard let channelData = buffer.floatChannelData else { return 0 }
        let frames = Int(buffer.frameLength)
        guard frames > 0 else { return 0 }
        var peak: Float = 0
        let step = max(1, frames / 64)
        for channel in 0..<Int(buffer.format.channelCount) {
            // For interleaved audio each channel's pointer is offset, and `stride` skips the others.
            let samples = channelData[channel]
            var i = 0
            while i < frames {
                peak = max(peak, abs(samples[i * buffer.stride]))
                i += step
            }
        }
        return min(1.0, peak)
    }
}

// MARK: - Real-Time Dual-Buffer PCM Audio Mixer (System Audio + Microphone)

final class DualAudioMixer {
    private let lock = NSLock()
    private var systemBuffer: [Float] = []
    private var micBuffer: [Float] = []
    private let maxBufferedSamples = 48_000 * 2 * 2 // 2 seconds stereo @ 48kHz
    /// The least each buffer held in the current window, and how many ticks it has lasted.
    private var lowestSystemBacklog = Int.max
    private var lowestMicBacklog = Int.max
    private var backlogTicks = 0

    /// One second of 20 ms ticks.
    static let backlogWindowTicks = 50
    /// Samples that may wait all the time (60 ms) before the excess is cut, and what is left (20 ms).
    static let steadyBacklogLimit = 48_000 * 2 * 60 / 1000
    static let backlogAfterCut = 48_000 * 2 * 20 / 1000

    func reset() {
        lock.lock()
        systemBuffer.removeAll(keepingCapacity: false)
        micBuffer.removeAll(keepingCapacity: false)
        beginBacklogWindow()
        lock.unlock()
    }

    /// Call after each 20 ms tick. Sound that arrives late (a busy Mac, a microphone whose clock
    /// runs fast) is written after silence took its place, and everything behind it stays late: up
    /// to two seconds behind the picture. What was never needed during a whole second is such a
    /// delay, and is cut.
    /// - Parameter isCaughtUp: false while the file is still behind and will take more at once.
    func settleBacklog(isCaughtUp: Bool) {
        lock.lock()
        defer { lock.unlock() }
        guard isCaughtUp else {
            beginBacklogWindow()
            return
        }
        lowestSystemBacklog = min(lowestSystemBacklog, systemBuffer.count)
        lowestMicBacklog = min(lowestMicBacklog, micBuffer.count)
        backlogTicks += 1
        guard backlogTicks >= Self.backlogWindowTicks else { return }
        Self.cutBacklog(of: &systemBuffer, lowest: lowestSystemBacklog)
        Self.cutBacklog(of: &micBuffer, lowest: lowestMicBacklog)
        beginBacklogWindow()
    }

    private func beginBacklogWindow() {
        lowestSystemBacklog = .max
        lowestMicBacklog = .max
        backlogTicks = 0
    }

    private static func cutBacklog(of buffer: inout [Float], lowest: Int) {
        guard lowest > steadyBacklogLimit, lowest <= buffer.count else { return }
        // Whole frames, so left and right stay in place.
        let excess = (lowest - backlogAfterCut) / 2 * 2
        // 5 ms from one to the other, so the cut is not heard as a click.
        let fadeFrames = 240
        for frame in 0..<fadeFrames {
            let weight = Float(frame) / Float(fadeFrames)
            for index in [frame * 2, frame * 2 + 1] {
                buffer[excess + index] = buffer[index] * (1 - weight) + buffer[excess + index] * weight
            }
        }
        buffer.removeFirst(excess)
    }

    func enqueueSystemSamples(_ interleavedStereo: [Float]) {
        guard !interleavedStereo.isEmpty else { return }
        lock.lock()
        systemBuffer.append(contentsOf: interleavedStereo)
        if systemBuffer.count > maxBufferedSamples {
            systemBuffer.removeFirst(systemBuffer.count - maxBufferedSamples)
        }
        lock.unlock()
    }

    func enqueueMicrophoneSamples(_ interleavedStereo: [Float]) {
        guard !interleavedStereo.isEmpty else { return }
        lock.lock()
        micBuffer.append(contentsOf: interleavedStereo)
        if micBuffer.count > maxBufferedSamples {
            micBuffer.removeFirst(micBuffer.count - maxBufferedSamples)
        }
        lock.unlock()
    }

    func dequeueMicrophoneSamples(count: Int) -> [Float] {
        guard count > 0 else { return [] }
        lock.lock()
        defer { lock.unlock() }
        return popFrom(&micBuffer, count: count)
    }

    func dequeueMixedChunk(
        frameCount: Int,
        includeSystem: Bool,
        includeMic: Bool
    ) -> [Float] {
        let sampleCount = frameCount * 2
        guard sampleCount > 0 else { return [] }

        lock.lock()
        let sysSamples = includeSystem ? popFrom(&systemBuffer, count: sampleCount) : []
        let micSamples = includeMic ? popFrom(&micBuffer, count: sampleCount) : []
        lock.unlock()

        if includeSystem && includeMic {
            return Self.mixFloatSamples(system: sysSamples, mic: micSamples, systemGain: 0.80, micGain: 1.15)
        } else if includeMic {
            return Self.mixFloatSamples(system: [], mic: micSamples, systemGain: 0.0, micGain: 1.15)
        } else {
            return Self.mixFloatSamples(system: sysSamples, mic: [], systemGain: 1.0, micGain: 0.0)
        }
    }

    private func popFrom(_ buffer: inout [Float], count: Int) -> [Float] {
        if buffer.count >= count {
            let slice = Array(buffer.prefix(count))
            buffer.removeFirst(count)
            return slice
        }
        var out = buffer
        buffer.removeAll(keepingCapacity: true)
        if out.count < count {
            out.append(contentsOf: repeatElement(0.0 as Float, count: count - out.count))
        }
        return out
    }

    /// Level above which a sample is compressed, and the level it then approaches.
    static let softClipKnee: Float = 0.9
    static let softClipCeiling: Float = 0.99

    /// Samples up to the knee are untouched; louder ones bend smoothly toward the ceiling. The
    /// curve meets the straight part with the same value and slope, so it adds no jump of its own.
    static func softClip(_ sample: Float) -> Float {
        let level = abs(sample)
        guard level > softClipKnee else { return sample }
        let room = softClipCeiling - softClipKnee
        let clipped = softClipKnee + room * tanhf((level - softClipKnee) / room)
        return sample < 0 ? -clipped : clipped
    }

    /// Mix two interleaved stereo Float32 streams with gentle soft-clipping to avoid distortion.
    static func mixFloatSamples(
        system: [Float],
        mic: [Float],
        systemGain: Float = 0.85,
        micGain: Float = 1.0
    ) -> [Float] {
        let count = max(system.count, mic.count)
        guard count > 0 else { return [] }
        var output = [Float](repeating: 0, count: count)
        for i in 0..<count {
            let s = i < system.count ? system[i] * systemGain : 0
            let m = i < mic.count ? mic[i] * micGain : 0
            output[i] = softClip(s + m)
        }
        return output
    }

    /// Extracts interleaved 2-channel Float32 PCM samples from Float32 / Int16 / Int32 planar or interleaved CMSampleBuffers.
    static func extractInterleavedStereoFloat(from sampleBuffer: CMSampleBuffer) -> [Float]? {
        guard let formatDesc = CMSampleBufferGetFormatDescription(sampleBuffer),
              let asbdPtr = CMAudioFormatDescriptionGetStreamBasicDescription(formatDesc) else {
            return nil
        }
        let asbd = asbdPtr.pointee
        guard asbd.mFormatID == kAudioFormatLinearPCM else { return nil }

        let numFrames = CMSampleBufferGetNumSamples(sampleBuffer)
        guard numFrames > 0 else { return nil }
        let channels = max(1, Int(asbd.mChannelsPerFrame))
        let isFloat = (asbd.mFormatFlags & kAudioFormatFlagIsFloat) != 0
        let isSignedInt = (asbd.mFormatFlags & kAudioFormatFlagIsSignedInteger) != 0
        let isNonInterleaved = (asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0

        var blockBuffer: CMBlockBuffer?
        let bufferListSize = MemoryLayout<AudioBufferList>.size + max(0, channels - 1) * MemoryLayout<AudioBuffer>.size
        let rawListPtr = UnsafeMutableRawPointer.allocate(
            byteCount: bufferListSize,
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { rawListPtr.deallocate() }
        let audioBufferListPtr = rawListPtr.assumingMemoryBound(to: AudioBufferList.self)

        let status = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            bufferListSizeNeededOut: nil,
            bufferListOut: audioBufferListPtr,
            bufferListSize: bufferListSize,
            blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil,
            flags: kCMSampleBufferFlag_AudioBufferList_Assure16ByteAlignment,
            blockBufferOut: &blockBuffer
        )
        guard status == noErr else { return nil }

        let abl = UnsafeMutableAudioBufferListPointer(audioBufferListPtr)
        var stereo = [Float](repeating: 0, count: numFrames * 2)

        if isFloat && asbd.mBitsPerChannel == 32 {
            if isNonInterleaved {
                guard let leftRaw = abl.first?.mData else { return nil }
                let left = leftRaw.assumingMemoryBound(to: Float.self)
                let right = (abl.count >= 2 ? abl[1].mData?.assumingMemoryBound(to: Float.self) : nil) ?? left
                for i in 0..<numFrames {
                    stereo[i * 2] = left[i]
                    stereo[i * 2 + 1] = right[i]
                }
            } else {
                guard let dataRaw = abl.first?.mData else { return nil }
                let data = dataRaw.assumingMemoryBound(to: Float.self)
                if channels == 1 {
                    for i in 0..<numFrames {
                        let v = data[i]
                        stereo[i * 2] = v
                        stereo[i * 2 + 1] = v
                    }
                } else {
                    for i in 0..<numFrames {
                        stereo[i * 2] = data[i * channels]
                        stereo[i * 2 + 1] = data[i * channels + 1]
                    }
                }
            }
            return stereo
        } else if isSignedInt && asbd.mBitsPerChannel == 16 {
            let scale: Float = 1.0 / 32768.0
            if isNonInterleaved {
                guard let leftRaw = abl.first?.mData else { return nil }
                let left = leftRaw.assumingMemoryBound(to: Int16.self)
                let right = (abl.count >= 2 ? abl[1].mData?.assumingMemoryBound(to: Int16.self) : nil) ?? left
                for i in 0..<numFrames {
                    stereo[i * 2] = Float(left[i]) * scale
                    stereo[i * 2 + 1] = Float(right[i]) * scale
                }
            } else {
                guard let dataRaw = abl.first?.mData else { return nil }
                let data = dataRaw.assumingMemoryBound(to: Int16.self)
                if channels == 1 {
                    for i in 0..<numFrames {
                        let v = Float(data[i]) * scale
                        stereo[i * 2] = v
                        stereo[i * 2 + 1] = v
                    }
                } else {
                    for i in 0..<numFrames {
                        stereo[i * 2] = Float(data[i * channels]) * scale
                        stereo[i * 2 + 1] = Float(data[i * channels + 1]) * scale
                    }
                }
            }
            return stereo
        }

        return nil
    }

    static func makeInterleavedStereoSampleBuffer(
        samples: [Float],
        sampleRate: Double = 48_000,
        pts: CMTime
    ) -> CMSampleBuffer? {
        let numFrames = samples.count / 2
        guard numFrames > 0 else { return nil }

        var asbd = AudioStreamBasicDescription(
            mSampleRate: sampleRate,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 8,
            mFramesPerPacket: 1,
            mBytesPerFrame: 8,
            mChannelsPerFrame: 2,
            mBitsPerChannel: 32,
            mReserved: 0
        )

        var formatDesc: CMAudioFormatDescription?
        let fmtStatus = CMAudioFormatDescriptionCreate(
            allocator: kCFAllocatorDefault,
            asbd: &asbd,
            layoutSize: 0,
            layout: nil,
            magicCookieSize: 0,
            magicCookie: nil,
            extensions: nil,
            formatDescriptionOut: &formatDesc
        )
        guard fmtStatus == noErr, let formatDesc else { return nil }

        let byteCount = samples.count * MemoryLayout<Float>.size
        var blockBuffer: CMBlockBuffer?
        let createStatus = CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault,
            memoryBlock: nil,
            blockLength: byteCount,
            blockAllocator: kCFAllocatorDefault,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: byteCount,
            flags: 0,
            blockBufferOut: &blockBuffer
        )
        guard createStatus == kCMBlockBufferNoErr, let blockBuffer else { return nil }

        let copyStatus = samples.withUnsafeBytes { rawBuf -> OSStatus in
            guard let base = rawBuf.baseAddress else { return -1 }
            return CMBlockBufferReplaceDataBytes(
                with: base,
                blockBuffer: blockBuffer,
                offsetIntoDestination: 0,
                dataLength: byteCount
            )
        }
        guard copyStatus == kCMBlockBufferNoErr else { return nil }

        var sampleBuffer: CMSampleBuffer?
        let sbStatus = CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: kCFAllocatorDefault,
            dataBuffer: blockBuffer,
            formatDescription: formatDesc,
            sampleCount: numFrames,
            presentationTimeStamp: pts,
            packetDescriptions: nil,
            sampleBufferOut: &sampleBuffer
        )
        guard sbStatus == noErr else { return nil }
        return sampleBuffer
    }
}

// MARK: - Screen Recorder Service

// MARK: - GIF Frame Scheduling (memory bound + real-time delays)

enum GIFFrameLimitEvent: Equatable {
    case approaching
    case reached
}

/// Why ScreenCaptureKit ended a recording stream that myShot did not stop itself.
enum RecordStreamInterruption: Equatable {
    /// Stopped from the system's screen-sharing indicator in the menu bar.
    case stoppedByUser
    /// The captured display went away (unplugged, or the Mac went to sleep).
    case displayUnavailable
    /// The system ended the stream, e.g. Screen Recording permission was revoked.
    case stoppedBySystem
    case other(String)

    // Raw `SCStreamError.Code` values, compared as numbers so no case needs a newer SDK.
    static let noCaptureSourceCode = -3815      // SCStreamErrorNoCaptureSource
    static let userStoppedCode = -3817          // SCStreamErrorUserStopped
    static let systemStoppedStreamCode = -3821  // SCStreamErrorSystemStoppedStream

    init(error: Error) {
        let nsError = error as NSError
        guard nsError.domain == SCStreamErrorDomain else {
            self = .other(nsError.localizedDescription)
            return
        }
        switch nsError.code {
        case Self.userStoppedCode: self = .stoppedByUser
        case Self.noCaptureSourceCode: self = .displayUnavailable
        case Self.systemStoppedStreamCode: self = .stoppedBySystem
        default: self = .other(nsError.localizedDescription)
        }
    }

    var localizedReason: String {
        switch self {
        case .stoppedByUser:
            return L10n.t("已在系统菜单栏中停止屏幕录制", "Screen recording was stopped from the menu bar")
        case .displayUnavailable:
            return L10n.t("正在录制的显示器已断开或进入睡眠", "The recorded display was disconnected or went to sleep")
        case .stoppedBySystem:
            return L10n.t("系统停止了屏幕录制，请检查屏幕录制权限", "macOS stopped the recording — check Screen Recording permission")
        case let .other(description):
            return description
        }
    }
}

/// Decides which captured frames go into a GIF and with what delay.
///
/// ImageIO keeps every frame added to a GIF `CGImageDestination` in memory until it is finalized,
/// so the number of frames is capped by a byte budget of decoded frames. Each frame's delay comes
/// from the time until the next accepted frame, so static stretches (where ScreenCaptureKit sends
/// no new frames) keep their real duration instead of being collapsed into one frame interval.
/// Delays are whole 1/100 s, and what rounding one leaves over goes into the next: at 30 fps each
/// would otherwise be stored as 0.03 s instead of 0.0333 s, and the GIF would play 10% too fast.
struct GIFFrameScheduler {
    static let defaultMemoryBudgetBytes = 1 << 30 // 1 GiB of decoded BGRA frames
    /// GIF delays are stored in 1/100 s and most viewers slow down anything shorter than 0.02 s,
    /// so frames closer together than this are merged into the frame being held.
    static let minFrameDelay = 0.02
    /// Largest delay a GIF frame can store (65535 centiseconds).
    static let maxFrameDelay = 655.35
    static let warningFraction = 0.8

    enum Decision: Equatable {
        /// Too soon after the held frame: drop this one, the held frame keeps running.
        case skip
        /// First frame: hold it until its delay is known.
        case hold
        /// Add the held frame with `delay`, then hold this one in its place.
        case emitHeldAndHold(delay: Double)
        /// The frame budget is used up: stop recording.
        case limitReached
    }

    let maxFrames: Int
    let nominalDelay: Double
    /// Frames added to the destination plus the one being held.
    private(set) var acceptedFrames = 0
    private var heldFrameTime: Double?
    /// When the held frame appears in the GIF: the first frame's time plus all delays so far.
    private var heldFrameStart: Double = 0
    private var hasWarned = false

    init(frameBytes: Int, fps: Int, memoryBudgetBytes: Int = GIFFrameScheduler.defaultMemoryBudgetBytes) {
        self.maxFrames = max(1, memoryBudgetBytes / max(1, frameBytes))
        self.nominalDelay = max(Self.minFrameDelay, 1.0 / Double(max(1, fps)))
    }

    var hasHeldFrame: Bool { heldFrameTime != nil }

    /// The earliest time of a frame that would not be skipped; nil before the first one.
    var earliestNextFrameTime: Double? { heldFrameTime.map { $0 + Self.minFrameDelay } }

    /// `frameTime` is the frame's presentation time in seconds, with paused time already removed.
    mutating func offer(frameTime: Double) -> Decision {
        guard let held = heldFrameTime else {
            guard acceptedFrames < maxFrames else { return .limitReached }
            heldFrameTime = frameTime
            heldFrameStart = frameTime
            acceptedFrames += 1
            return .hold
        }
        // The small allowance is for rounding in the timestamps.
        if frameTime - held < Self.minFrameDelay - 0.0001 {
            return .skip
        }
        guard acceptedFrames < maxFrames else { return .limitReached }
        let rounded = ((frameTime - heldFrameStart) * 100).rounded() / 100
        let delay = min(max(rounded, Self.minFrameDelay), Self.maxFrameDelay)
        // Time beyond the longest delay is lost; the frames after it do not make up for it.
        heldFrameStart = delay < Self.maxFrameDelay ? heldFrameStart + delay : frameTime
        heldFrameTime = frameTime
        acceptedFrames += 1
        return .emitHeldAndHold(delay: delay)
    }

    /// The held frame's delay when the recording stops `seconds` after it was taken (paused time
    /// left out): at least one nominal frame, since the screen may have stayed still until Stop.
    func finalDelay(heldFor seconds: Double) -> Double {
        guard hasHeldFrame, seconds.isFinite else { return nominalDelay }
        return min(Self.maxFrameDelay, max(nominalDelay, seconds))
    }

    /// Returns true once, when accepted frames first reach `warningFraction` of the budget.
    mutating func consumeWarning() -> Bool {
        guard !hasWarned, Double(acceptedFrames) >= Double(maxFrames) * Self.warningFraction else {
            return false
        }
        hasWarned = true
        return true
    }
}

/// The newest frame the video encoder has not taken yet. ScreenCaptureKit sends a frame only when
/// the screen changes, so one dropped because the encoder was busy would leave the recording on the
/// old picture until something moved again.
struct WaitingFrame<Frame> {
    private(set) var frame: Frame?

    /// Writes `newFrame`, or the one still waiting when there is no newer, if the encoder is ready;
    /// otherwise keeps it for the next call. Returns the frame that was written.
    mutating func offer(_ newFrame: Frame?, isReady: Bool, write: (Frame) -> Bool) -> Frame? {
        if let newFrame { frame = newFrame }
        guard let next = frame, isReady, write(next) else { return nil }
        frame = nil
        return next
    }

    mutating func clear() {
        frame = nil
    }
}

/// A recording that broke off and does not play. Its file is kept, since repair tools can sometimes
/// read it, so the user is told where it is.
enum UnplayableRecording: Equatable {
    case inTrash(fileName: String)
    case inFolder(fileName: String)

    var note: String {
        switch self {
        case let .inTrash(name):
            return L10n.t("录到的文件无法播放，已放进废纸篓：\(name)", "The recorded file does not play. It is in the Trash: \(name)")
        case let .inFolder(name):
            return L10n.t("录到的文件无法播放，仍在保存文件夹里：\(name)", "The recorded file does not play. It is still in the save folder: \(name)")
        }
    }
}

final class ScreenRecorderService: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "io.myshot.recorder.queue", qos: .userInitiated)
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private let audioMixer = DualAudioMixer()
    private let micCapturer = MicrophoneAudioCapturer()

    private var stream: SCStream?
    private var assetWriter: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var audioPumpTimer: DispatchSourceTimer?

    private var sessionStarted = false
    private var sessionStartPTS: CMTime = .invalid
    private var lastAppendedVideoPTS: CMTime = .invalid
    /// The last frame written, repeated at the stop time (see `extendVideoToStopTime`).
    private var lastVideoSample: CMSampleBuffer?
    /// `systemUptime` when the last video frame was written, or the last GIF frame was held, and
    /// the paused time counted by then. Measured on the uptime clock, the still time before Stop
    /// does not depend on which clock the frames' timestamps use.
    private var lastFrameUptime: TimeInterval?
    private var pausedOffsetAtLastFrame: CMTime = .zero
    /// `systemUptime` of Stop, or of the pause that was still on when Stop was pressed.
    private var stopUptime: TimeInterval?
    private var totalPausedVideoOffset: CMTime = .zero
    private var totalAudioFramesWritten: Int64 = 0
    private var audioPumpStartUptime: TimeInterval = 0
    private var totalPausedAudioSeconds: TimeInterval = 0
    private var pauseStartUptime: TimeInterval?
    /// The newest frame sent while paused, and `systemUptime` when it came. ScreenCaptureKit sends
    /// a frame only when the screen changes, so without it a recording resumed on another slide
    /// would go on showing the old one until something moved.
    private var frameWhilePaused: (sample: CMSampleBuffer, uptime: TimeInterval)?

    /// A frame at its place in the recording, with `systemUptime` and the paused time when it came.
    private struct VideoFrame {
        let sample: CMSampleBuffer
        let uptime: TimeInterval
        let pausedOffset: CMTime
    }
    private var waitingFrame = WaitingFrame<VideoFrame>()
    /// Set on `queue` while another try to write `waitingFrame` is scheduled.
    private var isFrameRetryScheduled = false

    private var gifDestination: CGImageDestination?
    private var gifScheduler: GIFFrameScheduler?
    private var gifHeldFrame: CGImage?
    private var gifLimitReached = false
    private var gifFrameCount: Int = 0

    private var outputURL: URL?
    private var outputFolderAccessToken: ScopedFolderAccessToken?
    private var options: RecordOptions?
    private var isPaused: Bool = false
    private var isStopping: Bool = false
    /// Set on `queue` when ScreenCaptureKit ended the stream on its own, so `stop()` skips `stopCapture()`.
    private var streamEndedBySystem = false
    /// Set on `queue` once a failed file writer (a full disk, say) has been reported.
    private var writerFailureReported = false

    var onMicrophoneLevel: ((Float) -> Void)?
    /// Called on the main queue when the recording goes on with another microphone, or without one.
    var onMicrophoneChange: ((MicrophoneChange) -> Void)?
    /// Called on the main queue when the stream ends without `stop()` being called.
    /// Whatever was recorded until then can still be saved with `stop()`.
    var onStreamInterrupted: ((RecordStreamInterruption) -> Void)?
    /// Called on the main queue when a GIF recording nears or hits its frame budget.
    var onGIFFrameLimit: ((GIFFrameLimitEvent) -> Void)?

    deinit {
        audioPumpTimer?.cancel()
        audioPumpTimer = nil
        micCapturer.stop()
        outputFolderAccessToken?.release()
        outputFolderAccessToken = nil
    }

    static var hasMicrophoneAccess: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    /// Asks for the microphone the first time; throws with what to do about it when it is off.
    static func requestMicrophoneAccess() async throws {
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        if status == .notDetermined {
            let granted = await AVCaptureDevice.requestAccess(for: .audio)
            if !granted {
                throw NSError(domain: "myShot", code: 10, userInfo: [
                    NSLocalizedDescriptionKey: L10n.t("需要麦克风权限，请在系统设置中允许 myShot", "Microphone access needed — allow myShot in System Settings")
                ])
            }
        } else if status == .denied || status == .restricted {
            throw NSError(domain: "myShot", code: 11, userInfo: [
                NSLocalizedDescriptionKey: L10n.t("麦克风权限已关闭，请在“系统设置 › 隐私与安全性 › 麦克风”中允许 myShot", "Microphone access is off. Allow myShot in System Settings › Privacy & Security › Microphone")
            ])
        }
    }

    func start(options: RecordOptions) async throws -> URL {
        self.options = options
        self.isPaused = false
        self.isStopping = false
        self.streamEndedBySystem = false
        self.writerFailureReported = false
        self.sessionStarted = false
        self.sessionStartPTS = .invalid
        self.lastAppendedVideoPTS = .invalid
        self.lastVideoSample = nil
        self.lastFrameUptime = nil
        self.pausedOffsetAtLastFrame = .zero
        self.stopUptime = nil
        self.totalPausedVideoOffset = .zero
        self.totalAudioFramesWritten = 0
        self.audioPumpStartUptime = 0
        self.totalPausedAudioSeconds = 0
        self.pauseStartUptime = nil
        self.frameWhilePaused = nil
        self.waitingFrame.clear()
        self.gifFrameCount = 0
        self.gifScheduler = nil
        self.gifHeldFrame = nil
        self.gifLimitReached = false
        self.audioMixer.reset()

        let wantsMic = options.format != .gif && options.captureMicrophone
        let wantsSysAudio = options.format != .gif && options.captureSystemAudio
        let wantsAnyAudio = wantsMic || wantsSysAudio

        if wantsMic {
            try await Self.requestMicrophoneAccess()
        }

        outputFolderAccessToken?.release()
        outputFolderAccessToken = SecurityScopedFolderAccess.shared.beginAccessing(directoryPath: options.outputDirectory)
        var startedSuccessfully = false
        defer {
            if !startedSuccessfully {
                outputFolderAccessToken?.release()
                outputFolderAccessToken = nil
            }
        }

        let dirURL = URL(fileURLWithPath: options.outputDirectory, isDirectory: true)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        // POSIX locale keeps the digits ASCII and the clock 24-hour whatever the user's region.
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let stamp = formatter.string(from: Date())
        let ext = options.format.fileExtension
        var fileURL = dirURL.appendingPathComponent("myShot_Rec_\(stamp).\(ext)")
        var suffix = 2
        while FileManager.default.fileExists(atPath: fileURL.path) {
            fileURL = dirURL.appendingPathComponent("myShot_Rec_\(stamp)_\(suffix).\(ext)")
            suffix += 1
        }
        self.outputURL = fileURL

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        // The selection rectangle is in this display's coordinates. Recording another display
        // in its place would capture an unrelated region, so fail instead.
        guard let scDisplay = content.displays.first(where: { $0.displayID == options.displayID }) else {
            throw NSError(domain: "myShot", code: 1, userInfo: [NSLocalizedDescriptionKey: L10n.t("所选区域所在的显示器已断开，请重新选择录制区域", "The display with the selected area is no longer connected. Select the area again.")])
        }

        let myPID = ProcessInfo.processInfo.processIdentifier
        let ownApps = content.applications.filter { $0.processID == myPID }
        let includedSet = Set(options.includedWindowIDs)
        let exceptedWindows = content.windows.filter { includedSet.contains($0.windowID) }
        let filter = SCContentFilter(display: scDisplay, excludingApplications: ownApps, exceptingWindows: exceptedWindows)

        let area = Self.captureArea(
            selection: options.selectionTopLeft,
            pixelScale: options.retina ? options.scaleFactor : 1,
            maxWidth: options.format == .gif ? options.gifMaxWidth : nil
        )
        let targetW = area.width
        let targetH = area.height

        let scConfig = SCStreamConfiguration()
        scConfig.sourceRect = area.source
        scConfig.width = targetW
        scConfig.height = targetH
        scConfig.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(max(5, options.fps)))
        scConfig.pixelFormat = kCVPixelFormatType_32BGRA
        scConfig.showsCursor = options.showCursor
        // One more than usual: a frame can be held here until the encoder is ready for it.
        scConfig.queueDepth = 6
        if wantsSysAudio {
            scConfig.capturesAudio = true
            scConfig.excludesCurrentProcessAudio = true
            scConfig.sampleRate = 48_000
            scConfig.channelCount = 2
        } else {
            scConfig.capturesAudio = false
        }

        if options.format == .gif {
            self.gifScheduler = GIFFrameScheduler(frameBytes: targetW * targetH * 4, fps: max(5, options.fps))
            guard let dest = CGImageDestinationCreateWithURL(fileURL as CFURL, UTType.gif.identifier as CFString, 0, nil) else {
                throw NSError(domain: "myShot", code: 2, userInfo: [NSLocalizedDescriptionKey: L10n.t("无法创建 GIF 文件", "Couldn’t create the GIF file")])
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
            let writer = try Self.makeWriter(url: fileURL, fileType: fileType)

            let bitrate = options.quality.bitrate(width: targetW, height: targetH)
            let codec = Self.videoCodec(width: targetW, height: targetH)
            var compression: [String: Any] = [
                AVVideoAverageBitRateKey: bitrate,
                AVVideoExpectedSourceFrameRateKey: options.fps
            ]
            if codec == .h264 {
                compression[AVVideoProfileLevelKey] = AVVideoProfileLevelH264HighAutoLevel
            }
            let videoSettings: [String: Any] = [
                AVVideoCodecKey: codec,
                AVVideoWidthKey: targetW,
                AVVideoHeightKey: targetH,
                AVVideoCompressionPropertiesKey: compression
            ]
            let vInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            vInput.expectsMediaDataInRealTime = true
            if writer.canAdd(vInput) {
                writer.add(vInput)
            }
            self.videoInput = vInput

            if wantsAnyAudio {
                let audioSettings: [String: Any] = [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: 48_000,
                    AVNumberOfChannelsKey: 2,
                    AVEncoderBitRateKey: 192_000
                ]
                let aInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
                aInput.expectsMediaDataInRealTime = true
                if writer.canAdd(aInput) {
                    writer.add(aInput)
                    self.audioInput = aInput
                }
            }

            // Without this check the bar would count on while every frame is dropped.
            guard writer.startWriting() else {
                videoInput = nil
                audioInput = nil
                try? FileManager.default.removeItem(at: fileURL)
                throw writer.error ?? NSError(domain: "myShot", code: 15, userInfo: [
                    NSLocalizedDescriptionKey: L10n.t("无法写入录屏文件", "The recording file could not be written")
                ])
            }
            self.assetWriter = writer
        }

        do {
            if wantsMic {
                try micCapturer.start(
                    preferredDeviceUID: options.preferredMicDeviceUID,
                    onSamples: { [weak self] stereo48k in
                        guard let self else { return }
                        self.queue.async { [weak self] in
                            guard let self, !self.isStopping, !self.isPaused, self.sessionStarted else { return }
                            self.audioMixer.enqueueMicrophoneSamples(stereo48k)
                        }
                    },
                    onLevel: { [weak self] peak in
                        self?.onMicrophoneLevel?(peak)
                    },
                    onChange: { [weak self] change in
                        DispatchQueue.main.async { [weak self] in
                            self?.onMicrophoneChange?(change)
                        }
                    }
                )
            }

            let scStream = SCStream(filter: filter, configuration: scConfig, delegate: self)
            try scStream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
            if wantsSysAudio {
                try scStream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
            }
            try await scStream.startCapture()
            self.stream = scStream
            startedSuccessfully = true
            return fileURL
        } catch {
            micCapturer.stop()
            onMicrophoneLevel?(0)
            assetWriter?.cancelWriting()
            assetWriter = nil
            videoInput = nil
            audioInput = nil
            gifDestination = nil
            try? FileManager.default.removeItem(at: fileURL)
            throw error
        }
    }

    /// What to capture and the even pixel size video needs. A selection an odd number of pixels
    /// wide or high loses its last column or row: squeezing it into the even size instead would
    /// blur the whole picture. Wider than `maxWidth`, the picture is scaled down to it.
    static func captureArea(selection: CGRect, pixelScale: CGFloat, maxWidth: Int?) -> (source: CGRect, width: Int, height: Int) {
        let rawW = Int((selection.width * pixelScale).rounded())
        let rawH = Int((selection.height * pixelScale).rounded())
        if let maxWidth, rawW > maxWidth {
            let ratio = Double(maxWidth) / Double(rawW)
            return (selection, max(2, maxWidth & ~1), max(2, Int((Double(rawH) * ratio).rounded()) & ~1))
        }
        let width = max(2, rawW & ~1)
        let height = max(2, rawH & ~1)
        let source = CGRect(
            x: selection.minX,
            y: selection.minY,
            width: min(selection.width, CGFloat(width) / pixelScale),
            height: min(selection.height, CGFloat(height) / pixelScale)
        )
        return (source, width, height)
    }

    /// H.264, which plays everywhere, unless this Mac cannot encode it at this size: its encoders
    /// stop at about 4K, less than a 5K or 6K display. HEVC goes further.
    static func videoCodec(
        width: Int,
        height: Int,
        canEncode: (CMVideoCodecType, Int, Int) -> Bool = ScreenRecorderService.canEncode
    ) -> AVVideoCodecType {
        if canEncode(kCMVideoCodecType_H264, width, height) { return .h264 }
        return canEncode(kCMVideoCodecType_HEVC, width, height) ? .hevc : .h264
    }

    static func canEncode(_ codec: CMVideoCodecType, width: Int, height: Int) -> Bool {
        var session: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            width: Int32(width),
            height: Int32(height),
            codecType: codec,
            encoderSpecification: nil,
            imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback: nil,
            refcon: nil,
            compressionSessionOut: &session
        )
        guard status == noErr, let session else { return false }
        defer { VTCompressionSessionInvalidate(session) }
        return VTCompressionSessionPrepareToEncodeFrames(session) == noErr
    }

    /// What is left of a recording that could not be finished (a full disk, say): the file when it
    /// can be played up to where it broke off, as a MOV usually can. A video that does not play goes
    /// to the Trash rather than away for good: repair tools can sometimes read it.
    static func salvagedRecording(at url: URL) async -> (playable: URL?, unplayable: UnplayableRecording?) {
        guard FileManager.default.fileExists(atPath: url.path) else { return (nil, nil) }
        if url.pathExtension.lowercased() != "gif" {
            let asset = AVURLAsset(url: url)
            if let (isPlayable, duration) = try? await asset.load(.isPlayable, .duration),
               isPlayable, CMTimeGetSeconds(duration) > 0 {
                return (url, nil)
            }
            do {
                try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                return (nil, .inTrash(fileName: url.lastPathComponent))
            } catch {
                // Some disks have no Trash.
                NSLog("[myShot] Could not move the unfinished recording to the Trash: \(error)")
                return (nil, .inFolder(fileName: url.lastPathComponent))
            }
        }
        try? FileManager.default.removeItem(at: url)
        return (nil, nil)
    }

    /// For MOV, a writer that adds what is needed to read the file every few seconds, not only at
    /// the end, so a recording cut short by a crash or a power failure can still be opened. A
    /// finished MOV is an ordinary file again. MP4 is written as usual: whether a finished MP4
    /// would be one too has not been checked, and some players cannot read fragmented files.
    static func makeWriter(url: URL, fileType: AVFileType) throws -> AVAssetWriter {
        let writer = try AVAssetWriter(outputURL: url, fileType: fileType)
        if fileType == .mov {
            writer.movieFragmentInterval = CMTime(value: 10, timescale: 1)
        }
        return writer
    }

    private func startAudioPumpTimerIfNeeded() {
        guard audioPumpTimer == nil,
              let opts = options,
              opts.format != .gif,
              (opts.captureSystemAudio || opts.captureMicrophone) else {
            return
        }
        self.audioPumpStartUptime = ProcessInfo.processInfo.systemUptime
        self.totalAudioFramesWritten = 0

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + .milliseconds(20), repeating: .milliseconds(20), leeway: .milliseconds(2))
        timer.setEventHandler { [weak self] in
            self?.pumpMixedAudioTick()
        }
        timer.resume()
        self.audioPumpTimer = timer
    }

    private func pumpMixedAudioTick() {
        guard !isStopping, !isPaused, sessionStarted, let writer = assetWriter else { return }
        // On a still screen no frame comes that would notice it.
        if writer.status == .failed {
            reportWriterFailure(writer.error)
            return
        }
        guard writer.status == .writing,
              let opts = options,
              let aIn = audioInput, aIn.isReadyForMoreMediaData else {
            return
        }

        let chunkFrames = 960 // Exact 20ms at 48,000 Hz
        let elapsed = max(0, ProcessInfo.processInfo.systemUptime - audioPumpStartUptime - totalPausedAudioSeconds)
        let targetFrames = Int64(elapsed * 48_000.0)
        var chunksToWrite = 0
        while totalAudioFramesWritten + Int64(chunkFrames) <= targetFrames && chunksToWrite < 4 {
            let mixed = audioMixer.dequeueMixedChunk(
                frameCount: chunkFrames,
                includeSystem: opts.captureSystemAudio,
                includeMic: opts.captureMicrophone
            )
            let pts = CMTimeAdd(sessionStartPTS, CMTime(value: totalAudioFramesWritten, timescale: 48_000))
            if let sb = DualAudioMixer.makeInterleavedStereoSampleBuffer(samples: mixed, sampleRate: 48_000, pts: pts) {
                if aIn.isReadyForMoreMediaData {
                    aIn.append(sb)
                }
            }
            totalAudioFramesWritten += Int64(chunkFrames)
            chunksToWrite += 1
        }
        audioMixer.settleBacklog(isCaughtUp: totalAudioFramesWritten + Int64(chunkFrames) > targetFrames)
    }

    func setPaused(_ paused: Bool) {
        queue.async { [weak self] in
            guard let self, self.isPaused != paused else { return }
            self.isPaused = paused
            if paused {
                self.frameWhilePaused = nil
                // A GIF has no writer session; its paused time is left out the same way.
                if self.sessionStarted || self.gifDestination != nil {
                    self.pauseStartUptime = ProcessInfo.processInfo.systemUptime
                }
                self.audioMixer.reset()
                return
            }
            if let start = self.pauseStartUptime {
                let delta = max(0, ProcessInfo.processInfo.systemUptime - start)
                self.totalPausedAudioSeconds += delta
                self.totalPausedVideoOffset = CMTimeAdd(
                    self.totalPausedVideoOffset,
                    CMTime(seconds: delta, preferredTimescale: 600)
                )
                self.pauseStartUptime = nil
            }
            self.recordFrameSentWhilePaused()
        }
    }

    /// Runs on `queue`, right after resuming: shows what the screen looks like now, as if it had
    /// just changed.
    private func recordFrameSentWhilePaused() {
        guard let (sample, uptime) = frameWhilePaused else { return }
        frameWhilePaused = nil
        guard !isStopping else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sample)
        guard pts.isValid else { return }
        let earliest: CMTime
        if let next = gifScheduler?.earliestNextFrameTime {
            earliest = CMTime(seconds: next, preferredTimescale: 1_000_000)
        } else if lastAppendedVideoPTS.isValid {
            earliest = CMTimeAdd(lastAppendedVideoPTS, CMTime(value: 1, timescale: 600))
        } else {
            earliest = .invalid
        }
        let time = Self.recordedTime(
            ofFrameAt: pts,
            heldFor: max(0, ProcessInfo.processInfo.systemUptime - uptime),
            pausedOffset: totalPausedVideoOffset,
            earliest: earliest
        )
        // `handle` takes the paused time off again, as for any other frame.
        let shift = CMTimeSubtract(pts, CMTimeAdd(time, totalPausedVideoOffset))
        guard let resumed = Self.offsetSampleBufferTiming(sample, by: shift) else { return }
        handle(resumed, of: .screen)
    }

    /// Where a frame that came during a pause goes in the recording: at the moment of resuming, and
    /// no sooner than `earliest`, since frames must follow each other.
    /// - Parameters:
    ///   - pts: the frame's own timestamp.
    ///   - seconds: the time from the frame's arrival until resuming.
    ///   - pausedOffset: all paused time, this pause included.
    static func recordedTime(ofFrameAt pts: CMTime, heldFor seconds: Double, pausedOffset: CMTime, earliest: CMTime) -> CMTime {
        let resumedAt = CMTimeAdd(pts, CMTime(seconds: seconds, preferredTimescale: 600))
        let time = CMTimeSubtract(resumedAt, pausedOffset)
        return earliest.isValid ? CMTimeMaximum(time, earliest) : time
    }

    static func offsetSampleBufferTiming(_ sampleBuffer: CMSampleBuffer, by offset: CMTime) -> CMSampleBuffer? {
        guard offset != .zero else { return sampleBuffer }
        var count: CMItemCount = 0
        guard CMSampleBufferGetSampleTimingInfoArray(sampleBuffer, entryCount: 0, arrayToFill: nil, entriesNeededOut: &count) == noErr,
              count > 0 else { return nil }
        var timingInfo = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: count)
        guard CMSampleBufferGetSampleTimingInfoArray(sampleBuffer, entryCount: count, arrayToFill: &timingInfo, entriesNeededOut: nil) == noErr else {
            return nil
        }
        for i in 0..<count {
            if timingInfo[i].presentationTimeStamp.isValid {
                timingInfo[i].presentationTimeStamp = CMTimeSubtract(timingInfo[i].presentationTimeStamp, offset)
            }
            if timingInfo[i].decodeTimeStamp.isValid {
                timingInfo[i].decodeTimeStamp = CMTimeSubtract(timingInfo[i].decodeTimeStamp, offset)
            }
        }
        var outBuffer: CMSampleBuffer?
        let status = CMSampleBufferCreateCopyWithNewTiming(
            allocator: kCFAllocatorDefault,
            sampleBuffer: sampleBuffer,
            sampleTimingEntryCount: count,
            sampleTimingArray: &timingInfo,
            sampleBufferOut: &outBuffer
        )
        return status == noErr ? outBuffer : nil
    }

    /// Set by `stop()` when it returns nil but left a file that does not play.
    private(set) var unplayableRecording: UnplayableRecording?

    func stop() async -> URL? {
        let streamAlreadyEnded = queue.sync {
            isStopping = true
            stopUptime = isPaused ? (pauseStartUptime ?? ProcessInfo.processInfo.systemUptime) : ProcessInfo.processInfo.systemUptime
            audioPumpTimer?.cancel()
            audioPumpTimer = nil
            return streamEndedBySystem
        }

        micCapturer.stop()
        onMicrophoneLevel?(0)

        if let s = stream {
            if !streamAlreadyEnded {
                try? await s.stopCapture()
            }
            stream = nil
        }

        let (fileURL, isFinished) = await finishFile()
        var result = fileURL
        if !isFinished, let fileURL {
            let salvaged = await Self.salvagedRecording(at: fileURL)
            result = salvaged.playable
            unplayableRecording = salvaged.unplayable
        }
        // Held until here: a sandboxed build could not read or remove the file without it.
        queue.sync {
            outputFolderAccessToken?.release()
            outputFolderAccessToken = nil
        }
        return result
    }

    /// Completes the file being written. Returns where it is, and whether it was completed.
    private func finishFile() async -> (url: URL?, isFinished: Bool) {
        await withCheckedContinuation { (continuation: CheckedContinuation<(url: URL?, isFinished: Bool), Never>) in
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: (nil, false))
                    return
                }
                let savedURL = self.outputURL
                self.outputURL = nil
                self.frameWhilePaused = nil
                self.audioMixer.reset()

                if let dest = self.gifDestination {
                    if let held = self.gifHeldFrame, let scheduler = self.gifScheduler {
                        // Shown until Stop, however long the screen stayed still.
                        self.addGIFFrame(held, delay: scheduler.finalDelay(heldFor: self.stillSecondsBeforeStop()), to: dest)
                    }
                    self.gifHeldFrame = nil
                    self.gifScheduler = nil
                    let ok = self.gifFrameCount > 0 && CGImageDestinationFinalize(dest)
                    self.gifDestination = nil
                    continuation.resume(returning: (savedURL, ok))
                    return
                }

                guard let writer = self.assetWriter else {
                    continuation.resume(returning: (nil, false))
                    return
                }
                // Before the last frames: the writer may hold the picture back until it knows that
                // no more sound comes.
                self.audioInput?.markAsFinished()
                if self.sessionStarted && writer.status == .writing {
                    self.writeWaitingFrameBeforeStop()
                    self.extendVideoToStopTime(writer)
                }
                self.waitingFrame.clear()
                self.lastVideoSample = nil
                self.videoInput?.markAsFinished()

                if self.sessionStarted && writer.status == .writing {
                    writer.finishWriting {
                        let ok = writer.status == .completed
                        self.assetWriter = nil
                        self.videoInput = nil
                        self.audioInput = nil
                        continuation.resume(returning: (savedURL, ok))
                    }
                } else {
                    // Nothing was recorded: this removes the file. After a failure it does nothing.
                    writer.cancelWriting()
                    self.assetWriter = nil
                    self.videoInput = nil
                    self.audioInput = nil
                    continuation.resume(returning: (savedURL, false))
                }
            }
        }
    }

    /// Runs on `queue`. Gives a busy encoder up to half a second to take the frame still waiting:
    /// it is what the screen showed when the recording was stopped.
    private func writeWaitingFrameBeforeStop() {
        guard waitingFrame.frame != nil, let input = videoInput else { return }
        let deadline = ProcessInfo.processInfo.systemUptime + 0.5
        while !input.isReadyForMoreMediaData, ProcessInfo.processInfo.systemUptime < deadline {
            Thread.sleep(forTimeInterval: 0.01)
        }
        writeVideoFrame(nil)
    }

    /// ScreenCaptureKit sends a frame only when the screen changes, so a recording whose last
    /// seconds were still (a slide, a paused video) would end at its last change. The last frame
    /// is written again at the stop time and the session ends there. Runs on `queue`.
    private func extendVideoToStopTime(_ writer: AVAssetWriter) {
        let still = stillSecondsBeforeStop()
        // Under a frame or so the file already ends where it should.
        guard still.isFinite, still > 0.05, lastAppendedVideoPTS.isValid, let last = lastVideoSample else { return }
        let end = CMTimeAdd(lastAppendedVideoPTS, CMTime(seconds: still, preferredTimescale: 600))
        guard end.isValid, CMTimeCompare(end, lastAppendedVideoPTS) > 0 else { return }
        if let input = videoInput, input.isReadyForMoreMediaData,
           let tail = Self.offsetSampleBufferTiming(last, by: CMTimeSubtract(lastAppendedVideoPTS, end)),
           input.append(tail) {
            lastAppendedVideoPTS = end
        }
        writer.endSession(atSourceTime: end)
    }

    /// Seconds from the last frame to Stop, paused time left out; NaN when unknown. Runs on `queue`.
    private func stillSecondsBeforeStop() -> Double {
        guard let stop = stopUptime, let lastFrame = lastFrameUptime else { return .nan }
        let pausedSince = CMTimeGetSeconds(CMTimeSubtract(totalPausedVideoOffset, pausedOffsetAtLastFrame))
        return max(0, stop - lastFrame - max(0, pausedSince))
    }

    // MARK: - SCStreamOutput

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of outputType: SCStreamOutputType) {
        guard !isStopping, CMSampleBufferIsValid(sampleBuffer) else { return }
        if isPaused {
            if outputType == .screen, CMSampleBufferGetImageBuffer(sampleBuffer) != nil,
               (Self.frameStatus(of: sampleBuffer) ?? .complete) == .complete {
                frameWhilePaused = (sampleBuffer, ProcessInfo.processInfo.systemUptime)
            }
            return
        }
        handle(sampleBuffer, of: outputType)
    }

    /// Adds a frame or a piece of system audio to the recording. Runs on `queue`.
    private func handle(_ sampleBuffer: CMSampleBuffer, of outputType: SCStreamOutputType) {
        if let dest = gifDestination {
            handleGIFFrame(sampleBuffer, of: outputType, destination: dest)
            return
        }

        guard let writer = assetWriter else { return }
        guard writer.status == .writing else {
            // Every later frame would be dropped while the timer kept counting; end the recording
            // now and say why, as when the system ends the stream.
            if writer.status == .failed { reportWriterFailure(writer.error) }
            return
        }

        if outputType == .screen {
            guard CMSampleBufferGetImageBuffer(sampleBuffer) != nil else { return }
            let rawPTS = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            if !sessionStarted {
                writer.startSession(atSourceTime: rawPTS)
                sessionStartPTS = rawPTS
                lastAppendedVideoPTS = .invalid
                sessionStarted = true
                startAudioPumpTimerIfNeeded()
            }
            guard let adjustedBuffer = Self.offsetSampleBufferTiming(sampleBuffer, by: totalPausedVideoOffset) else {
                return
            }
            let adjustedPTS = CMSampleBufferGetPresentationTimeStamp(adjustedBuffer)
            if lastAppendedVideoPTS.isValid && CMTimeCompare(adjustedPTS, lastAppendedVideoPTS) <= 0 {
                return
            }
            writeVideoFrame(VideoFrame(
                sample: adjustedBuffer,
                uptime: ProcessInfo.processInfo.systemUptime,
                pausedOffset: totalPausedVideoOffset
            ))
        } else if outputType == .audio {
            guard sessionStarted else { return }
            if let sysStereo = DualAudioMixer.extractInterleavedStereoFloat(from: sampleBuffer) {
                audioMixer.enqueueSystemSamples(sysStereo)
            }
        }
    }

    /// Runs on `queue`: writes `newFrame`, or the one still waiting when nil. While the encoder is
    /// busy the frame waits, at its own time in the recording, and is tried again shortly.
    private func writeVideoFrame(_ newFrame: VideoFrame?) {
        guard let input = videoInput else { return }
        let written = waitingFrame.offer(newFrame, isReady: input.isReadyForMoreMediaData) { input.append($0.sample) }
        if let written {
            lastAppendedVideoPTS = CMSampleBufferGetPresentationTimeStamp(written.sample)
            lastVideoSample = written.sample
            lastFrameUptime = written.uptime
            pausedOffsetAtLastFrame = written.pausedOffset
        } else {
            retryWaitingFrameSoon()
        }
    }

    /// Runs on `queue`.
    private func retryWaitingFrameSoon() {
        guard waitingFrame.frame != nil, !isFrameRetryScheduled, !isStopping else { return }
        isFrameRetryScheduled = true
        queue.asyncAfter(deadline: .now() + .milliseconds(20)) { [weak self] in
            guard let self else { return }
            self.isFrameRetryScheduled = false
            guard !self.isStopping, self.waitingFrame.frame != nil, let writer = self.assetWriter else { return }
            if writer.status == .failed {
                self.reportWriterFailure(writer.error)
            } else if writer.status == .writing {
                self.writeVideoFrame(nil)
            }
        }
    }

    /// Runs on `queue`. The stream itself is still running, so `stop()` still stops it.
    private func reportWriterFailure(_ error: Error?) {
        guard !writerFailureReported, !isStopping else { return }
        writerFailureReported = true
        let reason = RecordStreamInterruption.other(
            error?.localizedDescription ?? L10n.t("无法写入录屏文件", "The recording file could not be written")
        )
        DispatchQueue.main.async { [weak self] in
            self?.onStreamInterrupted?(reason)
        }
    }

    // MARK: - GIF

    private func handleGIFFrame(_ sampleBuffer: CMSampleBuffer, of outputType: SCStreamOutputType, destination dest: CGImageDestination) {
        guard outputType == .screen, !gifLimitReached, var scheduler = gifScheduler else { return }
        // Idle/blank frames carry no new content; the held frame's delay covers that time instead.
        if let status = Self.frameStatus(of: sampleBuffer), status != .complete { return }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let rawPTS = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        guard rawPTS.isValid else { return }
        let frameTime = CMTimeGetSeconds(rawPTS) - CMTimeGetSeconds(totalPausedVideoOffset)

        let decision = scheduler.offer(frameTime: frameTime)
        switch decision {
        case .skip:
            break
        case .limitReached:
            gifLimitReached = true
            notifyGIFFrameLimit(.reached)
        case .hold, .emitHeldAndHold:
            let ciImg = CIImage(cvPixelBuffer: pixelBuffer)
            guard let cg = ciContext.createCGImage(ciImg, from: ciImg.extent) else { return }
            if case let .emitHeldAndHold(delay) = decision, let held = gifHeldFrame {
                addGIFFrame(held, delay: delay, to: dest)
            }
            gifHeldFrame = cg
            lastFrameUptime = ProcessInfo.processInfo.systemUptime
            pausedOffsetAtLastFrame = totalPausedVideoOffset
            if scheduler.consumeWarning() {
                notifyGIFFrameLimit(.approaching)
            }
        }
        gifScheduler = scheduler
    }

    private func addGIFFrame(_ image: CGImage, delay: Double, to dest: CGImageDestination) {
        CGImageDestinationAddImage(dest, image, Self.gifFrameProperties(delay: delay) as CFDictionary)
        gifFrameCount += 1
    }

    static func gifFrameProperties(delay: Double) -> [CFString: Any] {
        // Stored in whole 1/100 s. A tenth of a step more keeps 0.29 (28.999… steps) at 29 even
        // if the fraction is cut off rather than rounded.
        let stored = delay + 0.001
        return [
            kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFDelayTime: stored,
                kCGImagePropertyGIFUnclampedDelayTime: stored
            ]
        ]
    }

    private func notifyGIFFrameLimit(_ event: GIFFrameLimitEvent) {
        DispatchQueue.main.async { [weak self] in
            self?.onGIFFrameLimit?(event)
        }
    }

    private static func frameStatus(of sampleBuffer: CMSampleBuffer) -> SCFrameStatus? {
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let rawStatus = attachments.first?[.status] as? Int else {
            return nil
        }
        return SCFrameStatus(rawValue: rawStatus)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        NSLog("[myShot] SCStream stopped with error: \(error.localizedDescription)")
        let interruption = RecordStreamInterruption(error: error)
        queue.async { [weak self] in
            guard let self, !self.isStopping, !self.streamEndedBySystem else { return }
            self.streamEndedBySystem = true
            DispatchQueue.main.async { [weak self] in
                self?.onStreamInterrupted?(interruption)
            }
        }
    }
}
