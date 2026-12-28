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

    /// What a secret is called on screen: "API Key", "api_key", "secret-access-key", "密码". Matches
    /// at the end of longer names, too ("OPENAI_API_KEY", "数据库密码").
    private static let secretLabel = #"(?:api[ _\-]?key|access[ _\-]?(?:token|key)|secret[ _\-]?(?:access[ _\-]?)?key|(?:client|app)[ _\-]?secret|(?:auth|refresh)[ _\-]?token|private[ _\-]?key|password|passwd|passphrase|密码|密碼|口令|密钥|密鑰|金鑰|访问令牌|存取權杖)"#

    /// A piece of text that holds a label and nothing after it but perhaps a colon (group 1).
    private static let labelOnly = try? NSRegularExpression(
        pattern: "^.{0,40}?" + secretLabel + #"["'”’]?\s*([:=：]?)\s*$"#,
        options: [.caseInsensitive]
    )

    private static let rules: [Rule] = {
        let defs: [(SensitiveCategory, String, Int, NSRegularExpression.Options)] = [
            // Email addresses
            (.email, #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#, 0, []),

            // Known API tokens & JWTs
            (.token, #"eyJ[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}"#, 0, []),
            (.token, #"(?:sk|pk|rk)_(?:live|test)_[A-Za-z0-9]{16,}"#, 0, []),
            // Prefixes such as sk- only count at the start of a word, so "risk-assessment-report"
            // is left alone.
            (.token, #"(?<![A-Za-z0-9_\-])sk-(?:proj-|ant-|or-v1-)?[A-Za-z0-9_\-]{16,}"#, 0, []),
            (.token, #"(?<![A-Za-z0-9_])gh[pousr]_[A-Za-z0-9_]{20,}"#, 0, []),
            (.token, #"github_pat_[A-Za-z0-9_]{20,}"#, 0, []),
            (.token, #"xox[baprs]-[A-Za-z0-9\-]{10,}"#, 0, []),
            (.token, #"(?<![A-Za-z0-9])AKIA[0-9A-Z]{16}"#, 0, []),
            (.token, #"(?<![A-Za-z0-9_\-])AIza[0-9A-Za-z_\-]{35}"#, 0, []),
            (.token, #"Bearer\s+([A-Za-z0-9._~+/=\-]{16,})"#, 1, [.caseInsensitive]),

            // Generic secret key-value assignments (redacts only the secret value). The value may
            // hold symbols ("P@ssw0rd!"); Chinese labels and the full-width colon are what text
            // recognition reads from Chinese screens. The label may be quoted, as in JSON.
            (.credential, secretLabel + #"\\?["'”’]?\s*(?:=>|[:=：])\s*\\?["'“‘]?([^\s"'“”‘’，,；;]{6,})"#, 1, [.caseInsensitive]),

            // The password in an address such as postgres://user:password@host
            (.credential, #"[A-Za-z][A-Za-z0-9+.\-]*://[^\s/:@]*:([^\s/@]+)@"#, 1, []),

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

    /// Text recognition returns a label and the value beside it as separate pieces when they are far
    /// apart, as in a form or a settings page. Finds the values that only their label gives away.
    /// - Parameter pieces: each piece of text and its box; only the boxes' positions relative to
    ///   each other matter.
    /// - Returns: for the index of a piece, the part of it that is the secret.
    static func valuesBesideLabels(in pieces: [(text: String, box: CGRect)]) -> [Int: SensitiveTextMatch] {
        var found: [Int: SensitiveTextMatch] = [:]
        for (index, label) in pieces.enumerated() {
            let whole = NSRange(label.text.startIndex..<label.text.endIndex, in: label.text)
            guard let match = labelOnly?.firstMatch(in: label.text, options: [], range: whole) else { continue }
            let hasColon = match.range(at: 1).length > 0
            let beside = pieces.indices.filter { other in
                let box = pieces[other].box
                let overlap = min(box.maxY, label.box.maxY) - max(box.minY, label.box.minY)
                return other != index
                    && box.midX > label.box.maxX
                    && overlap >= min(box.height, label.box.height) * 0.5
            }
            guard let nearest = beside.min(by: { pieces[$0].box.minX < pieces[$1].box.minX }) else { continue }
            let text = pieces[nearest].text
            guard let value = text.split(whereSeparator: \.isWhitespace).first, value.count >= 6 else { continue }
            // Without a colon the label may be a heading or a button, with plain words beside it.
            guard hasColon || (value.contains(where: \.isNumber) && value.contains(where: \.isLetter)) else { continue }
            found[nearest] = SensitiveTextMatch(
                category: .credential,
                range: value.startIndex..<value.endIndex,
                matchedText: String(value)
            )
        }
        return found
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
    /// Space added around the text found, in points.
    static let horizontalPadding: CGFloat = 4.0
    static func verticalPadding(for horizontal: CGFloat) -> CGFloat { max(2.0, horizontal * 0.65) }

    /// Whether one of `mosaics` already hides the text `region` was found for. A see-through mosaic
    /// hides nothing, and one that leaves some characters out leaves them readable; only the
    /// padding around the text may stick out.
    /// - Parameter scale: canvas points per point of the image, below 1 when it is shown smaller.
    static func isHidden(_ region: CGRect, by mosaics: [(rect: CGRect, opacity: Float)], scale: CGFloat = 1) -> Bool {
        let text = region.insetBy(
            dx: min(horizontalPadding * scale, region.width * 0.25),
            dy: min(verticalPadding(for: horizontalPadding) * scale, region.height * 0.25)
        )
        return mosaics.contains { $0.opacity >= 0.99 && $0.rect.contains(text) }
    }

    /// What to say when nothing was added: `found` is how many sensitive spans were read, nil when
    /// the image could not be read at all. That must not sound like "there is nothing to hide".
    static func nothingRedactedNote(found: Int?) -> (message: String, kind: OverlayToastKind) {
        guard let found else {
            return (L10n.t(
                "识别出错，没有自动打码。请自行检查，或再按一次 I",
                "Couldn’t read the image, so nothing was redacted. Check it yourself or press I again"
            ), .warning)
        }
        return (found == 0
            ? L10n.t("未检测到邮箱、手机号或 Token 等敏感信息", "No emails, phone numbers, or tokens detected")
            : L10n.t("检测到的敏感区域已全部打码", "All detected sensitive regions are already redacted"), .info)
    }

    /// Run 100% offline Vision OCR on `cgImage` and return canvas-space rectangles for detected
    /// sensitive spans, or nil when the image could not be read.
    /// - Parameter scale: canvas points per point of the image. Below 1 the text is small on the
    ///   canvas too, and full-size padding around it would cover the lines above and below.
    static func detectSensitiveRegions(
        in cgImage: CGImage,
        selectionRectInCanvas: CGRect,
        scale: CGFloat = 1
    ) async -> [SmartRedactMatch]? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: detectSensitiveRegionsSync(
                    in: cgImage,
                    selectionRectInCanvas: selectionRectInCanvas,
                    scale: scale
                ))
            }
        }
    }

    /// Results are read after `perform`, not in a completion handler: a failing request both calls
    /// the handler and throws, which would resume the caller's continuation twice and crash.
    private static func detectSensitiveRegionsSync(
        in cgImage: CGImage,
        selectionRectInCanvas: CGRect,
        scale: CGFloat
    ) -> [SmartRedactMatch]? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
        request.usesLanguageCorrection = false

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            NSLog("[myShot] SmartRedact Vision failed: \(error.localizedDescription)")
            return nil
        }

        let lines = (request.results ?? []).compactMap { obs in
            obs.topCandidates(1).first.map { (box: obs.boundingBox, candidate: $0) }
        }
        let labelled = SensitiveTextMatcher.valuesBesideLabels(in: lines.map { ($0.candidate.string, $0.box) })

        var results: [SmartRedactMatch] = []
        for (index, line) in lines.enumerated() {
            let candidate = line.candidate
            var matches = SensitiveTextMatcher.findMatches(in: candidate.string)
            if let value = labelled[index] {
                // Replaces a match on part of it. One that reaches further, such as a card number
                // with spaces, stays as well.
                matches.removeAll {
                    value.range.lowerBound <= $0.range.lowerBound && $0.range.upperBound <= value.range.upperBound
                }
                matches.append(value)
            }

            for m in matches {
                let boxNorm: CGRect
                if let subBox = try? candidate.boundingBox(for: m.range)?.boundingBox {
                    boxNorm = subBox
                } else {
                    boxNorm = line.box
                }

                // Vision boundingBox is normalized bottom-left; map into top-left canvas selection rect.
                let rawRect = CGRect(
                    x: selectionRectInCanvas.minX + boxNorm.minX * selectionRectInCanvas.width,
                    y: selectionRectInCanvas.minY + (1.0 - boxNorm.maxY) * selectionRectInCanvas.height,
                    width: boxNorm.width * selectionRectInCanvas.width,
                    height: boxNorm.height * selectionRectInCanvas.height
                )
                let padded = rawRect
                    .insetBy(dx: -horizontalPadding * scale, dy: -verticalPadding(for: horizontalPadding) * scale)
                    .intersection(selectionRectInCanvas)
                guard !padded.isNull, padded.width >= 6 * scale, padded.height >= 6 * scale else { continue }
                results.append(SmartRedactMatch(
                    category: m.category,
                    matchedText: m.matchedText,
                    rectInCanvas: padded
                ))
            }
        }
        return results
    }
}
