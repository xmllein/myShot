import CoreGraphics
import Foundation
import Vision

/// Languages text is read in. Vision reads best when told what to expect, so the choice is
/// offered in the result window and remembered.
enum OCRLanguage: String, CaseIterable, Identifiable {
    case chineseEnglish
    case english
    case japanese
    case korean
    case automatic

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .chineseEnglish: return L10n.t("中文 + 英文", "Chinese + English")
        case .english: return L10n.t("英文", "English")
        case .japanese: return L10n.t("日文", "Japanese")
        case .korean: return L10n.t("韩文", "Korean")
        case .automatic: return L10n.t("自动检测", "Detect Automatically")
        }
    }

    /// Vision language codes, most likely first; empty for automatic detection.
    var visionLanguages: [String] {
        switch self {
        case .chineseEnglish: return ["zh-Hans", "zh-Hant", "en-US"]
        case .english: return ["en-US"]
        case .japanese: return ["ja-JP", "en-US"]
        case .korean: return ["ko-KR", "en-US"]
        case .automatic: return []
        }
    }

    private static let lastUsedKey = "ocrLanguage"

    static var lastUsed: OCRLanguage {
        get { UserDefaults.standard.string(forKey: lastUsedKey).flatMap(OCRLanguage.init(rawValue:)) ?? .chineseEnglish }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: lastUsedKey) }
    }
}

enum OCRService {
    /// Perform 100% offline Apple Vision OCR, in `language` (Chinese and English by default).
    /// Nil when the image could not be read, which is not the same as holding no text.
    static func recognizeText(in cgImage: CGImage, language: OCRLanguage = .chineseEnglish) async -> String? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: recognizeTextSync(in: cgImage, language: language))
            }
        }
    }

    /// Runs Vision on the calling thread. The results are read after `perform` instead of in a
    /// completion handler: when a request fails, Vision both calls the handler with the error and
    /// throws from `perform`, which would resume the caller's continuation twice and crash.
    private static func recognizeTextSync(in cgImage: CGImage, language: OCRLanguage) -> String? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        if language == .automatic {
            request.automaticallyDetectsLanguage = true
        } else {
            request.recognitionLanguages = language.visionLanguages
        }
        request.usesLanguageCorrection = true

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            NSLog("[myShot] Vision OCR failed: \(error.localizedDescription)")
            return nil
        }
        let observations = request.results ?? []
        // Sort top-to-bottom, then left-to-right for natural reading order
        let sorted = observations.sorted { a, b in
            let dy = abs(a.boundingBox.midY - b.boundingBox.midY)
            if dy > 0.015 {
                return a.boundingBox.midY > b.boundingBox.midY
            }
            return a.boundingBox.minX < b.boundingBox.minX
        }
        let lines = sorted.compactMap { $0.topCandidates(1).first?.string }
        return lines.joined(separator: "\n")
    }
}

/// Joins recognized lines into running text for "Merge Lines".
enum OCRTextMerger {
    static func merge(_ text: String) -> String {
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var result = ""
        for line in lines {
            guard let last = result.last, let first = line.first else {
                result = line
                continue
            }
            if last == "-", result.count >= 2,
               result.dropLast().last?.isLetter == true, first.isLowercase {
                // A word hyphenated across lines ("recog-" + "nition").
                result.removeLast()
                result += line
            } else if isCJK(last) || isCJK(first) {
                // Chinese and Japanese text has no spaces between words.
                result += line
            } else {
                result += " " + line
            }
        }
        return result
    }

    /// Han characters, kana, and CJK or full-width punctuation. Hangul is left out: Korean uses spaces.
    static func isCJK(_ character: Character) -> Bool {
        character.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3000...0x303F,   // CJK symbols and punctuation
                 0x3040...0x30FF,   // Hiragana, Katakana
                 0x3400...0x4DBF,   // CJK Extension A
                 0x4E00...0x9FFF,   // CJK Unified Ideographs
                 0xF900...0xFAFF,   // CJK Compatibility Ideographs
                 0xFF00...0xFFEF,   // Half-width and full-width forms
                 0x20000...0x2FA1F: // CJK Extensions B and later
                return true
            default:
                return false
            }
        }
    }
}
