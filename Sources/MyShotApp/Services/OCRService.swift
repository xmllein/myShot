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
        let lines = OCRReadingOrder.order(of: observations.map(\.boundingBox))
            .compactMap { observations[$0].topCandidates(1).first?.string }
        return lines.joined(separator: "\n")
    }
}

/// The order pieces of recognized text are read in: rows from top to bottom, each from left to right.
enum OCRReadingOrder {
    /// Pieces share a row when they overlap by at least half the height of the smaller one. That
    /// goes by the size of the text and not of the image: a fixed share of the height of a long
    /// scrolling capture spans many lines.
    /// - Parameter boxes: in Vision's coordinates, where y grows upward.
    /// - Returns: the indices of `boxes`, first to last.
    static func order(of boxes: [CGRect]) -> [Int] {
        var rows: [[Int]] = []
        for index in boxes.indices.sorted(by: { boxes[$0].midY > boxes[$1].midY }) {
            // Next to every piece already there, so something tall does not pull two lines together.
            if let row = rows.last, row.allSatisfy({ sharesRow(boxes[$0], boxes[index]) }) {
                rows[rows.count - 1].append(index)
            } else {
                rows.append([index])
            }
        }
        return rows.flatMap { row in row.sorted { boxes[$0].minX < boxes[$1].minX } }
    }

    private static func sharesRow(_ a: CGRect, _ b: CGRect) -> Bool {
        min(a.maxY, b.maxY) - max(a.minY, b.minY) >= min(a.height, b.height) * 0.5
    }
}

/// Joins recognized lines into running text for "Merge Lines".
enum OCRTextMerger {
    /// Empty lines stay: recognized text has none, so they were typed to keep paragraphs apart.
    static func merge(_ text: String) -> String {
        text.components(separatedBy: .newlines)
            .split { $0.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { mergeParagraph($0.joined(separator: "\n")) }
            .joined(separator: "\n\n")
    }

    private static func mergeParagraph(_ text: String) -> String {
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
