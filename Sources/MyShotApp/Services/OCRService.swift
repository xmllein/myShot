import CoreGraphics
import Foundation
import Vision

enum OCRService {
    /// Perform 100% offline Apple Vision OCR (Simplified/Traditional Chinese + English).
    static func recognizeText(in cgImage: CGImage) async -> String {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest { req, err in
                    if let err {
                        NSLog("[myShot] Vision OCR error: \(err.localizedDescription)")
                        continuation.resume(returning: "")
                        return
                    }
                    guard let observations = req.results as? [VNRecognizedTextObservation] else {
                        continuation.resume(returning: "")
                        return
                    }
                    // Sort top-to-bottom, then left-to-right for natural reading order
                    let sorted = observations.sorted { a, b in
                        let dy = abs(a.boundingBox.midY - b.boundingBox.midY)
                        if dy > 0.015 {
                            return a.boundingBox.midY > b.boundingBox.midY
                        }
                        return a.boundingBox.minX < b.boundingBox.minX
                    }
                    let lines = sorted.compactMap { $0.topCandidates(1).first?.string }
                    continuation.resume(returning: lines.joined(separator: "\n"))
                }
                request.recognitionLevel = .accurate
                request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
                request.usesLanguageCorrection = true

                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                do {
                    try handler.perform([request])
                } catch {
                    NSLog("[myShot] VNImageRequestHandler failed: \(error.localizedDescription)")
                    continuation.resume(returning: "")
                }
            }
        }
    }
}
