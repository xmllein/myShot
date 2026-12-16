import CoreGraphics
import Foundation
import Vision

enum SensitiveCategory: String, CaseIterable, Equatable {
    case email
    case phone
    case token
    case credential
    case idCard
    case bankCard

    var displayName: String {
        switch self {
        case .email: return L10n.t("邮箱", "Email")
        case .phone: return L10n.t("手机号", "Phone")
        case .token: return L10n.t("Token / 密钥", "Token / Key")
        case .credential: return L10n.t("密码 / 凭据", "Secret / Password")
        case .idCard: return L10n.t("身份证号", "ID Number")
        case .bankCard: return L10n.t("银行卡号", "Card Number")
        }
    }
}

struct SensitiveTextMatch: Equatable {
    let category: SensitiveCategory
    let range: Range<String.Index>
    let matchedText: String
}

struct SmartRedactMatch: Equatable {
    let category: SensitiveCategory
    let matchedText: String
    /// Bounding rectangle in canvas logical coordinates (top-left origin).
    let rectInCanvas: CGRect
}

// MARK: - Pure Swift Sensitive Pattern Matcher

enum SensitiveTextMatcher {
    private struct Rule {
        let category: SensitiveCategory
        let regex: NSRegularExpression
        /// Capture group index to redact (0 = entire match, 1 = value-only group).
        let groupIndex: Int
        /// Extra check on the matched text; a match is dropped when it returns false.
        var validator: ((String) -> Bool)? = nil
    }

    private static let rules: [Rule] = {
        let defs: [(SensitiveCategory, String, Int, NSRegularExpression.Options)] = [
            // Email addresses
            (.email, #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#, 0, []),

            // Known API tokens & JWTs
            (.token, #"eyJ[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}"#, 0, []),
            (.token, #"(?:sk|pk|rk)_(?:live|test)_[A-Za-z0-9]{16,}"#, 0, []),
            (.token, #"sk-(?:proj-|ant-|or-v1-)?[A-Za-z0-9_\-]{16,}"#, 0, []),
            (.token, #"gh[pousr]_[A-Za-z0-9_]{20,}"#, 0, []),
            (.token, #"github_pat_[A-Za-z0-9_]{20,}"#, 0, []),
            (.token, #"xox[baprs]-[A-Za-z0-9\-]{10,}"#, 0, []),
            (.token, #"AKIA[0-9A-Z]{16}"#, 0, []),
            (.token, #"AIza[0-9A-Za-z_\-]{35}"#, 0, []),
            (.token, #"Bearer\s+([A-Za-z0-9._~+/=\-]{16,})"#, 1, [.caseInsensitive]),

            // Generic secret key-value assignments (redacts only the secret value)
            (.credential, #"(?:api[_\-]?key|access[_\-]?token|secret[_\-]?key|client[_\-]?secret|auth[_\-]?token|password|passwd|private[_\-]?key)\s*[:=]\s*["']?([A-Za-z0-9._~+/=\-]{8,})["']?"#, 1, [.caseInsensitive]),

            // Mainland China 18-digit Resident ID
            (.idCard, #"(?<!\d)[1-9]\d{5}(?:19|20)\d{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])\d{3}[\dXx](?!\d)"#, 0, []),

            // Bank / credit card numbers grouped by spaces or hyphens: 4-4-4-4 with an optional
            // 1-3 digit tail (16-19 digits), or the 4-6-5 Amex layout (15 digits).
            (.bankCard, #"(?<!\d)\d{4}(?:[ \-]\d{4}){3}(?:[ \-]\d{1,3})?(?!\d)"#, 0, []),
            (.bankCard, #"(?<!\d)\d{4}[ \-]\d{6}[ \-]\d{5}(?!\d)"#, 0, []),

            // Mainland China mobile phone numbers (+86 optional, with optional spaces/hyphens)
            (.phone, #"(?<!\d)(?:\+?86[\s\-]?)?1[3-9]\d[\s\-]?\d{4}[\s\-]?\d{4}(?!\d)"#, 0, []),

            // International / North American phone numbers
            (.phone, #"(?<!\d)(?:\+\d{1,3}[\s.\-]?)?\(?\d{3}\)?[\s.\-]\d{3}[\s.\-]\d{4}(?!\d)"#, 0, [])
        ]

        var rules: [Rule] = defs.compactMap { cat, pattern, group, opts in
            guard let regex = try? NSRegularExpression(pattern: pattern, options: opts) else { return nil }
            return Rule(category: cat, regex: regex, groupIndex: group)
        }
        // Ungrouped card numbers (15-19 contiguous digits). Long digit runs are common (order IDs,
        // timestamps), so only those passing the Luhn checksum every card number carries are kept.
        if let contiguousCard = try? NSRegularExpression(pattern: #"(?<!\d)\d{15,19}(?!\d)"#) {
            rules.append(Rule(category: .bankCard, regex: contiguousCard, groupIndex: 0, validator: SensitiveTextMatcher.isLuhnValid))
        }
        return rules
    }()

    /// Luhn (mod 10) checksum over the digits of `number`; non-digits are ignored.
    static func isLuhnValid(_ number: String) -> Bool {
        let digits = number.compactMap { $0.wholeNumberValue }
        guard digits.count >= 12 else { return false }
        var sum = 0
        for (offset, digit) in digits.reversed().enumerated() {
            if offset % 2 == 1 {
                let doubled = digit * 2
                sum += doubled > 9 ? doubled - 9 : doubled
            } else {
                sum += digit
            }
        }
        return sum % 10 == 0
    }

    /// Find all non-overlapping sensitive spans in a line of text.
    static func findMatches(in text: String) -> [SensitiveTextMatch] {
        guard !text.isEmpty else { return [] }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        var rawMatches: [SensitiveTextMatch] = []

        for rule in rules {
            let matches = rule.regex.matches(in: text, options: [], range: nsRange)
            for m in matches {
                let idx = rule.groupIndex < m.numberOfRanges ? rule.groupIndex : 0
                let r = m.range(at: idx)
                guard r.location != NSNotFound,
                      let swiftRange = Range(r, in: text) else { continue }
                let snippet = String(text[swiftRange])
                guard !snippet.isEmpty else { continue }
                if let validator = rule.validator, !validator(snippet) { continue }
                rawMatches.append(SensitiveTextMatch(
                    category: rule.category,
                    range: swiftRange,
                    matchedText: snippet
                ))
            }
        }

        // Deduplicate overlapping matches, preferring longer / higher-priority matches.
        let sorted = rawMatches.sorted { a, b in
            if a.range.lowerBound != b.range.lowerBound {
                return a.range.lowerBound < b.range.lowerBound
            }
            return text.distance(from: a.range.lowerBound, to: a.range.upperBound)
                > text.distance(from: b.range.lowerBound, to: b.range.upperBound)
        }

        var accepted: [SensitiveTextMatch] = []
        for candidate in sorted {
            let overlaps = accepted.contains { existing in
                candidate.range.lowerBound < existing.range.upperBound
                    && existing.range.lowerBound < candidate.range.upperBound
            }
            if !overlaps {
                accepted.append(candidate)
            }
        }
        return accepted
    }
}

// MARK: - On-Device Apple Vision Smart Auto-Redaction Service

enum SmartRedactService {
    /// Run 100% offline Vision OCR on `cgImage` and return canvas-space rectangles for detected sensitive spans.
    static func detectSensitiveRegions(
        in cgImage: CGImage,
        selectionRectInCanvas: CGRect,
        paddingPt: CGFloat = 4.0
    ) async -> [SmartRedactMatch] {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest { req, err in
                    if let err {
                        NSLog("[myShot] SmartRedact Vision error: \(err.localizedDescription)")
                        continuation.resume(returning: [])
                        return
                    }
                    guard let observations = req.results as? [VNRecognizedTextObservation] else {
                        continuation.resume(returning: [])
                        return
                    }

                    var results: [SmartRedactMatch] = []
                    for obs in observations {
                        guard let candidate = obs.topCandidates(1).first else { continue }
                        let line = candidate.string
                        let matches = SensitiveTextMatcher.findMatches(in: line)
                        guard !matches.isEmpty else { continue }

                        for m in matches {
                            let boxNorm: CGRect
                            if let subBox = try? candidate.boundingBox(for: m.range)?.boundingBox {
                                boxNorm = subBox
                            } else {
                                boxNorm = obs.boundingBox
                            }

                            // Vision boundingBox is normalized bottom-left; map into top-left canvas selection rect.
                            let rawRect = CGRect(
                                x: selectionRectInCanvas.minX + boxNorm.minX * selectionRectInCanvas.width,
                                y: selectionRectInCanvas.minY + (1.0 - boxNorm.maxY) * selectionRectInCanvas.height,
                                width: boxNorm.width * selectionRectInCanvas.width,
                                height: boxNorm.height * selectionRectInCanvas.height
                            )
                            let padded = rawRect
                                .insetBy(dx: -paddingPt, dy: -max(2.0, paddingPt * 0.65))
                                .intersection(selectionRectInCanvas)
                            guard !padded.isNull, padded.width >= 6, padded.height >= 6 else { continue }
                            results.append(SmartRedactMatch(
                                category: m.category,
                                matchedText: m.matchedText,
                                rectInCanvas: padded
                            ))
                        }
                    }
                    continuation.resume(returning: results)
                }
                request.recognitionLevel = .accurate
                request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
                request.usesLanguageCorrection = false

                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                do {
                    try handler.perform([request])
                } catch {
                    NSLog("[myShot] SmartRedact handler failed: \(error.localizedDescription)")
                    continuation.resume(returning: [])
                }
            }
        }
    }
}
