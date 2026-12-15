import CoreGraphics
import Foundation
import Vision

struct DetectedBarcode: Identifiable, Equatable {
    let id: UUID
    let payload: String
    let symbologyName: String
    /// Normalized bounding box in top-left origin [0, 1] relative to the analyzed image.
    let boundingBoxTopLeft: CGRect

    init(id: UUID = UUID(), payload: String, symbologyName: String, boundingBoxTopLeft: CGRect) {
        self.id = id
        self.payload = payload
        self.symbologyName = symbologyName
        self.boundingBoxTopLeft = boundingBoxTopLeft
    }

    var webURL: URL? {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              url.host != nil else {
            return nil
        }
        return url
    }
}

enum BarcodeService {
    /// Detect QR codes and standard 1D/2D barcodes 100% locally via Apple Vision.
    static func detectBarcodes(in cgImage: CGImage) async -> [DetectedBarcode] {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNDetectBarcodesRequest { req, err in
                    if let err {
                        NSLog("[myShot] Vision Barcode error: \(err.localizedDescription)")
                        continuation.resume(returning: [])
                        return
                    }
                    guard let observations = req.results as? [VNBarcodeObservation] else {
                        continuation.resume(returning: [])
                        return
                    }

                    var seenPayloads = Set<String>()
                    var results: [DetectedBarcode] = []

                    for obs in observations {
                        guard let rawPayload = obs.payloadStringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                              !rawPayload.isEmpty else { continue }
                        let key = "\(obs.symbology.rawValue)|\(rawPayload)"
                        guard seenPayloads.insert(key).inserted else { continue }

                        // Vision boundingBox is bottom-left normalized; convert to top-left normalized.
                        let bb = obs.boundingBox
                        let topLeftRect = CGRect(
                            x: max(0, min(1, bb.minX)),
                            y: max(0, min(1, 1.0 - bb.maxY)),
                            width: max(0, min(1, bb.width)),
                            height: max(0, min(1, bb.height))
                        )
                        results.append(DetectedBarcode(
                            payload: rawPayload,
                            symbologyName: displayName(for: obs.symbology),
                            boundingBoxTopLeft: topLeftRect
                        ))
                    }
                    continuation.resume(returning: results)
                }

                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                do {
                    try handler.perform([request])
                } catch {
                    NSLog("[myShot] Barcode VNImageRequestHandler failed: \(error.localizedDescription)")
                    continuation.resume(returning: [])
                }
            }
        }
    }

    static func displayName(for symbology: VNBarcodeSymbology) -> String {
        switch symbology {
        case .qr: return "QR Code"
        case .ean13: return "EAN-13"
        case .ean8: return "EAN-8"
        case .upce: return "UPC-E"
        case .code128: return "Code 128"
        case .code39, .code39Checksum, .code39FullASCII, .code39FullASCIIChecksum: return "Code 39"
        case .code93, .code93i: return "Code 93"
        case .pdf417: return "PDF417"
        case .aztec: return "Aztec"
        case .dataMatrix: return "Data Matrix"
        case .itf14: return "ITF-14"
        default: return "Barcode"
        }
    }
}
