import Foundation

enum FilenameTemplateFormatter {
    static let defaultTemplate = "myShot_{date}_{time}"

    static let availableTokens: [(token: String, descZh: String, descEn: String)] = [
        ("{date}", "日期 (2026-12-15)", "Date (2026-12-15)"),
        ("{time}", "时间 (14-30-05)", "Time (14-30-05)"),
        ("{datetime}", "日期时间", "Date & Time"),
        ("{timestamp}", "时间戳", "Unix Timestamp"),
        ("{width}", "宽度 px", "Width px"),
        ("{height}", "高度 px", "Height px"),
        ("{app}", "来源应用", "Source App"),
        ("{format}", "格式", "Format")
    ]

    static let presetTemplates: [(labelZh: String, labelEn: String, template: String)] = [
        ("标准日期时间", "Standard Date & Time", "myShot_{date}_{time}"),
        ("含分辨率", "With Resolution", "myShot_{date}_{time}_{width}x{height}"),
        ("按应用归类", "By Source App", "{app}_{date}_{time}"),
        ("简洁时间戳", "Compact Timestamp", "Screenshot_{timestamp}")
    ]

    static func renderBaseName(
        template: String,
        width: Int,
        height: Int,
        appName: String? = nil,
        format: String = "png",
        date: Date = Date()
    ) -> String {
        let effectiveTemplate = template.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? defaultTemplate
            : template

        let dateFmt = DateFormatter()
        dateFmt.locale = Locale(identifier: "en_US_POSIX")

        dateFmt.dateFormat = "yyyy-MM-dd"
        let dateStr = dateFmt.string(from: date)

        dateFmt.dateFormat = "HH-mm-ss"
        let timeStr = dateFmt.string(from: date)

        dateFmt.dateFormat = "yyyyMMdd_HHmmss"
        let dateTimeStr = dateFmt.string(from: date)

        dateFmt.dateFormat = "yyyy"
        let yearStr = dateFmt.string(from: date)

        let tsStr = "\(Int(date.timeIntervalSince1970))"
        let cleanApp = sanitize(appName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
        let resolvedApp = cleanApp.isEmpty ? "Desktop" : cleanApp

        var result = effectiveTemplate
        let replacements: [(String, String)] = [
            ("{datetime}", dateTimeStr),
            ("{date}", dateStr),
            ("{time}", timeStr),
            ("{year}", yearStr),
            ("{timestamp}", tsStr),
            ("{width}", "\(max(0, width))"),
            ("{height}", "\(max(0, height))"),
            ("{app}", resolvedApp),
            ("{format}", format.lowercased())
        ]
        for (token, value) in replacements {
            result = result.replacingOccurrences(of: token, with: value)
        }

        let sanitized = sanitize(result)
        if sanitized.isEmpty {
            return "myShot_\(tsStr)"
        }
        return sanitized
    }

    static func uniqueFileURL(
        in directoryURL: URL,
        template: String,
        width: Int,
        height: Int,
        appName: String? = nil,
        fileExtension: String,
        date: Date = Date()
    ) -> URL {
        let ext = fileExtension.trimmingCharacters(in: CharacterSet(charactersIn: ". ")).lowercased()
        let safeExt = ext.isEmpty ? "png" : ext
        let base = renderBaseName(
            template: template,
            width: width,
            height: height,
            appName: appName,
            format: safeExt,
            date: date
        )
        let fm = FileManager.default
        let candidate = directoryURL.appendingPathComponent("\(base).\(safeExt)")
        if !fm.fileExists(atPath: candidate.path) {
            return candidate
        }
        for index in 1...9999 {
            let indexed = directoryURL.appendingPathComponent("\(base)_\(index).\(safeExt)")
            if !fm.fileExists(atPath: indexed.path) {
                return indexed
            }
        }
        return directoryURL.appendingPathComponent("\(base)_\(UUID().uuidString.prefix(6)).\(safeExt)")
    }

    static func expandWatermarkText(_ template: String, date: Date = Date()) -> String {
        let dateFmt = DateFormatter()
        dateFmt.locale = Locale(identifier: "en_US_POSIX")
        dateFmt.dateFormat = "yyyy-MM-dd"
        let dateStr = dateFmt.string(from: date)
        dateFmt.dateFormat = "HH:mm"
        let timeStr = dateFmt.string(from: date)
        dateFmt.dateFormat = "yyyy"
        let yearStr = dateFmt.string(from: date)
        dateFmt.dateFormat = "yyyy-MM-dd HH:mm"
        let dtStr = dateFmt.string(from: date)

        return template
            .replacingOccurrences(of: "{datetime}", with: dtStr)
            .replacingOccurrences(of: "{date}", with: dateStr)
            .replacingOccurrences(of: "{time}", with: timeStr)
            .replacingOccurrences(of: "{year}", with: yearStr)
    }

    /// Characters a file name can't hold; `sanitize` turns each into "_".
    static let forbiddenScalars = CharacterSet(charactersIn: "/\\:*?\"<>|\0\n\r\t")

    /// The characters in `template` that `sanitize` will replace, each once, in order of
    /// appearance, so Settings can say which ones before a file is saved.
    static func forbiddenCharacters(in template: String) -> [Character] {
        var found: [Character] = []
        for character in template where character.unicodeScalars.contains(where: { forbiddenScalars.contains($0) }) {
            if !found.contains(character) { found.append(character) }
        }
        return found
    }

    /// What to type for `token` after `prefix`: a "_" in between, unless the prefix is empty or
    /// already ends with a separator.
    static func tokenInsertion(_ token: String, after prefix: String) -> String {
        guard let last = prefix.last, !"_- .".contains(last) else { return token }
        return "_" + token
    }

    static func sanitize(_ raw: String) -> String {
        let replaced = raw.unicodeScalars.map { forbiddenScalars.contains($0) ? "_" : String($0) }.joined()
        var trimmed = replaced.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        while trimmed.contains("__") {
            trimmed = trimmed.replacingOccurrences(of: "__", with: "_")
        }
        if trimmed.count > 120 {
            trimmed = String(trimmed.prefix(120))
        }
        // macOS allows 255 bytes of UTF-8 in a file name, and a Chinese character takes three:
        // 120 of them would not save. Cut on a character boundary, with room for "_9999.webp".
        if trimmed.utf8.count > maxBaseNameBytes {
            var cut = ""
            var bytes = 0
            for character in trimmed {
                let size = String(character).utf8.count
                if bytes + size > maxBaseNameBytes { break }
                cut.append(character)
                bytes += size
            }
            trimmed = cut.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        }
        return trimmed
    }

    /// Longest base name in UTF-8 bytes (the system limit is 255 for the whole name).
    static let maxBaseNameBytes = 200
}
