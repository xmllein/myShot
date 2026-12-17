import AppKit
import Foundation

struct AppSemanticVersion: Equatable, Comparable, CustomStringConvertible {
    let major: Int
    let minor: Int
    let patch: Int
    let prerelease: String?

    var description: String {
        if let prerelease, !prerelease.isEmpty {
            return "\(major).\(minor).\(patch)-\(prerelease)"
        }
        return "\(major).\(minor).\(patch)"
    }

    init?(raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let withoutPrefix = trimmed.hasPrefix("v") || trimmed.hasPrefix("V")
            ? String(trimmed.dropFirst())
            : trimmed
        let parts = withoutPrefix.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let coreParts = parts[0].split(separator: ".")
        guard !coreParts.isEmpty, coreParts.count <= 3 else { return nil }
        guard let maj = Int(coreParts[0]), maj >= 0 else { return nil }
        let min = coreParts.count > 1 ? Int(coreParts[1]) : 0
        let pat = coreParts.count > 2 ? Int(coreParts[2]) : 0
        guard let min, min >= 0, let pat, pat >= 0 else { return nil }

        self.major = maj
        self.minor = min
        self.patch = pat
        self.prerelease = parts.count > 1 && !parts[1].isEmpty ? String(parts[1]) : nil
    }

    static func < (lhs: AppSemanticVersion, rhs: AppSemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }
        switch (lhs.prerelease, rhs.prerelease) {
        case (nil, nil):
            return false
        case (_?, nil):
            // Prerelease is lower precedence than normal release
            return true
        case (nil, _?):
            return false
        case let (l?, r?):
            return l.compare(r, options: .numeric) == .orderedAscending
        }
    }
}

enum AppVersion {
    /// The bundle's marketing version. "0.0.0" only when running outside an app bundle
    /// (e.g. `swift run`), so a missing Info.plist never pretends to be a real release.
    static var current: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.0.0"
    }
}

/// Release notes are Markdown on GitHub; an alert shows plain text, so the markup is taken out.
enum ReleaseNotesText {
    static func plain(_ markdown: String) -> String {
        var text = markdown.replacingOccurrences(of: "\r\n", with: "\n")
        text = replacing(#"<!--[\s\S]*?-->"#, in: text, with: "")
        var lines: [String] = []
        for rawLine in text.components(separatedBy: "\n") {
            var line = rawLine
            if matches(#"^\s*([-*_])\s*(\1\s*){2,}$"#, line) {
                lines.append("")
                continue
            }
            line = replacing(#"^\s{0,3}#{1,6}\s+"#, in: line, with: "")
            line = replacing(#"^(\s*)[-*+]\s+"#, in: line, with: "$1• ")
            line = replacing(#"!\[[^\]]*\]\([^)]*\)"#, in: line, with: "")
            line = replacing(#"\[([^\]]+)\]\([^)]+\)"#, in: line, with: "$1")
            line = line.replacingOccurrences(of: "**", with: "")
                .replacingOccurrences(of: "__", with: "")
                .replacingOccurrences(of: "`", with: "")
            // Trailing spaces go too: a removed image or a Markdown line break leaves some.
            lines.append(replacing(#"\s+$"#, in: line, with: ""))
        }
        text = lines.joined(separator: "\n")
        text = replacing(#"\n{3,}"#, in: text, with: "\n\n")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func replacing(_ pattern: String, in text: String, with template: String) -> String {
        text.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
    }

    private static func matches(_ pattern: String, _ text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }
}

struct GitHubReleaseInfo: Equatable {
    let tagName: String
    let version: AppSemanticVersion
    let title: String
    let htmlURL: URL
    let releaseNotes: String
    let publishedAt: String?
    let dmgDownloadURL: URL?
}

enum UpdateCheckStatus: Equatable {
    case idle
    case checking
    case upToDate(currentVersion: String)
    case updateAvailable(GitHubReleaseInfo)
    case failed(String)
}

private struct GitHubReleaseAPIResponse: Decodable {
    struct Asset: Decodable {
        let name: String
        let browser_download_url: String
    }

    let tag_name: String
    let name: String?
    let html_url: String
    let body: String?
    let published_at: String?
    let draft: Bool?
    let prerelease: Bool?
    let assets: [Asset]?
}

final class UpdateCheckerService: ObservableObject {
    static let latestReleaseAPIURL = URL(string: "https://api.github.com/repos/xmllein/myShot/releases/latest")!
    static let latestReleasePageURL = URL(string: "https://github.com/xmllein/myShot/releases/latest")!
    static let releasesPageURL = URL(string: "https://github.com/xmllein/myShot/releases")!
    private static let lastCheckDefaultsKey = "io.myshot.updateChecker.lastCheckTimestamp"
    private static let autoCheckIntervalSeconds: TimeInterval = 24 * 60 * 60

    @Published private(set) var status: UpdateCheckStatus = .idle
    @Published private(set) var lastCheckedAt: Date?

    private var activeTask: Task<Void, Never>?
    private var autoCheckTimer: Timer?
    /// How often a long-running instance re-evaluates whether the 24-hour automatic check is due.
    private static let autoCheckPollInterval: TimeInterval = 60 * 60

    var currentVersionString: String {
        AppVersion.current
    }

    var currentVersion: AppSemanticVersion {
        AppSemanticVersion(raw: currentVersionString) ?? AppSemanticVersion(raw: "0.0.0")!
    }

    init() {
        let ts = UserDefaults.standard.double(forKey: Self.lastCheckDefaultsKey)
        if ts > 0 {
            self.lastCheckedAt = Date(timeIntervalSince1970: ts)
        }
    }

    /// Checks now and then hourly whether an automatic check is due, so a menu bar app that stays
    /// running for days still checks once a day. `config` is read each time, so turning the
    /// preference on or off takes effect without a relaunch. No request is made while it is off.
    func startAutomaticChecks(
        config: @escaping () -> AppConfigModel?,
        onUpdateFound: @escaping (GitHubReleaseInfo) -> Void
    ) {
        let tick: () -> Void = { [weak self] in
            guard let self, let current = config() else { return }
            self.checkAutomaticallyIfEnabled(config: current, onUpdateFound: onUpdateFound)
        }
        tick()
        autoCheckTimer?.invalidate()
        let timer = Timer.scheduledTimer(withTimeInterval: Self.autoCheckPollInterval, repeats: true) { _ in
            tick()
        }
        timer.tolerance = 5 * 60
        autoCheckTimer = timer
    }

    /// Runs an automatic update check ONLY when the user explicitly opted in via `check_updates_automatically`.
    /// Never makes any network request by default.
    func checkAutomaticallyIfEnabled(
        config: AppConfigModel,
        onUpdateFound: ((GitHubReleaseInfo) -> Void)? = nil
    ) {
        guard config.check_updates_automatically else { return }
        // Never cancel a check that is already running (e.g. one the user started manually).
        guard status != .checking else { return }
        let now = Date()
        if let last = lastCheckedAt, now.timeIntervalSince(last) < Self.autoCheckIntervalSeconds {
            return
        }
        checkForUpdates(
            manual: false,
            skippedVersion: config.skipped_update_version,
            onCompleted: { status in
                if case .updateAvailable(let info) = status {
                    onUpdateFound?(info)
                }
            }
        )
    }

    func checkForUpdates(
        manual: Bool,
        skippedVersion: String? = nil,
        onCompleted: ((UpdateCheckStatus) -> Void)? = nil
    ) {
        activeTask?.cancel()
        status = .checking

        let currentVer = self.currentVersion
        let currentStr = self.currentVersionString

        activeTask = Task { [weak self] in
            guard let self else { return }
            do {
                let release = try await Self.fetchLatestRelease(currentVersionString: currentStr)
                guard !Task.isCancelled else { return }

                let now = Date()
                UserDefaults.standard.set(now.timeIntervalSince1970, forKey: Self.lastCheckDefaultsKey)

                let nextStatus: UpdateCheckStatus
                if release.version > currentVer {
                    if !manual, let skipped = skippedVersion, skipped == release.tagName {
                        nextStatus = .upToDate(currentVersion: currentStr)
                    } else {
                        nextStatus = .updateAvailable(release)
                    }
                } else {
                    nextStatus = .upToDate(currentVersion: currentStr)
                }
                await MainActor.run {
                    self.lastCheckedAt = now
                    self.status = nextStatus
                    onCompleted?(nextStatus)
                }
            } catch {
                guard !Task.isCancelled else { return }
                let nextStatus: UpdateCheckStatus = manual ? .failed(error.localizedDescription) : .idle
                await MainActor.run {
                    self.status = nextStatus
                    onCompleted?(nextStatus)
                }
            }
        }
    }

    func openDownloadPage(for info: GitHubReleaseInfo) {
        NSWorkspace.shared.open(info.dmgDownloadURL ?? info.htmlURL)
    }

    func openReleasesPage() {
        NSWorkspace.shared.open(Self.releasesPageURL)
    }

    nonisolated static func parseReleaseResponse(data: Data, preferredArch: String = currentArchToken()) throws -> GitHubReleaseInfo {
        let decoded = try JSONDecoder().decode(GitHubReleaseAPIResponse.self, from: data)
        guard let semver = AppSemanticVersion(raw: decoded.tag_name),
              let htmlURL = URL(string: decoded.html_url) else {
            throw NSError(
                domain: "io.myshot.updateChecker",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: L10n.t("无法解析 GitHub Release 版本信息", "Could not parse GitHub Release version metadata")]
            )
        }

        let assets = decoded.assets ?? []
        let dmgAsset = assets.first(where: { $0.name.hasSuffix(".dmg") && $0.name.localizedCaseInsensitiveContains(preferredArch) })
            ?? assets.first(where: { $0.name.hasSuffix(".dmg") && $0.name.localizedCaseInsensitiveContains("universal") })
            ?? assets.first(where: { $0.name.hasSuffix(".dmg") })
        let dmgURL = dmgAsset.flatMap { URL(string: $0.browser_download_url) }

        return GitHubReleaseInfo(
            tagName: decoded.tag_name,
            version: semver,
            title: (decoded.name?.isEmpty == false ? decoded.name! : "myShot \(decoded.tag_name)"),
            htmlURL: htmlURL,
            releaseNotes: decoded.body ?? "",
            publishedAt: decoded.published_at,
            dmgDownloadURL: dmgURL
        )
    }

    nonisolated static func parseLatestReleaseRedirectURL(
        _ finalURL: URL,
        preferredArch: String = currentArchToken()
    ) throws -> GitHubReleaseInfo {
        let components = finalURL.pathComponents.filter { $0 != "/" }
        guard let tagIndex = components.firstIndex(of: "tag"),
              tagIndex + 1 < components.count else {
            throw NSError(
                domain: "io.myshot.updateChecker",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: L10n.t("无法解析 GitHub Release 版本信息", "Could not parse GitHub Release version metadata")]
            )
        }
        let rawTag = components[tagIndex + 1]
        let tagName = rawTag.removingPercentEncoding ?? rawTag
        guard let semver = AppSemanticVersion(raw: tagName) else {
            throw NSError(
                domain: "io.myshot.updateChecker",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: L10n.t("无法解析 GitHub Release 版本信息", "Could not parse GitHub Release version metadata")]
            )
        }

        let dmgArch = preferredArch.localizedCaseInsensitiveContains("arm64") ? "arm64" : "universal"
        let encodedTag = tagName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? tagName
        let dmgURL = URL(string: "https://github.com/xmllein/myShot/releases/download/\(encodedTag)/myShot-\(encodedTag)-macos-\(dmgArch).dmg")

        return GitHubReleaseInfo(
            tagName: tagName,
            version: semver,
            title: "myShot \(tagName)",
            htmlURL: finalURL,
            releaseNotes: "",
            publishedAt: nil,
            dmgDownloadURL: dmgURL
        )
    }

    nonisolated private static func currentArchToken() -> String {
        #if arch(arm64)
        return "arm64"
        #else
        return "universal"
        #endif
    }

    nonisolated static func fetchLatestRelease(
        currentVersionString: String,
        preferredArch: String = currentArchToken(),
        dataLoader: @escaping (URLRequest) async throws -> (Data, URLResponse) = { try await URLSession.shared.data(for: $0) }
    ) async throws -> GitHubReleaseInfo {
        var request = URLRequest(url: latestReleaseAPIURL)
        request.timeoutInterval = 12
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("myShot/\(currentVersionString)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await dataLoader(request)
        guard let http = response as? HTTPURLResponse else {
            throw NSError(
                domain: "io.myshot.updateChecker",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: L10n.t("无效的网络响应", "Invalid network response")]
            )
        }
        if (200...299).contains(http.statusCode) {
            return try parseReleaseResponse(data: data, preferredArch: preferredArch)
        }

        // Unauthenticated GitHub API requests share a 60 req/hour per-IP rate limit (often hit on
        // shared proxy/VPN egress nodes with HTTP 403/429). Fall back to the web `/releases/latest`
        // redirect, which is not subject to the REST API rate limit.
        if http.statusCode == 403 || http.statusCode == 429 {
            if let fallback = try? await fetchLatestReleaseViaRedirect(
                currentVersionString: currentVersionString,
                preferredArch: preferredArch,
                dataLoader: dataLoader
            ) {
                return fallback
            }
            if http.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0" || http.statusCode == 429 {
                throw NSError(
                    domain: "io.myshot.updateChecker",
                    code: http.statusCode,
                    userInfo: [NSLocalizedDescriptionKey: L10n.t("请求过于频繁（HTTP \(http.statusCode)），请稍后再试", "Too many requests (HTTP \(http.statusCode)). Try again later.")]
                )
            }
        }

        throw NSError(
            domain: "io.myshot.updateChecker",
            code: http.statusCode,
            userInfo: [NSLocalizedDescriptionKey: L10n.t("GitHub Releases 请求失败（HTTP \(http.statusCode)）", "GitHub Releases request failed (HTTP \(http.statusCode))")]
        )
    }

    nonisolated private static func fetchLatestReleaseViaRedirect(
        currentVersionString: String,
        preferredArch: String,
        dataLoader: @escaping (URLRequest) async throws -> (Data, URLResponse)
    ) async throws -> GitHubReleaseInfo {
        var request = URLRequest(url: latestReleasePageURL)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 12
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("myShot/\(currentVersionString)", forHTTPHeaderField: "User-Agent")

        let (_, response) = try await dataLoader(request)
        guard let http = response as? HTTPURLResponse else {
            throw NSError(
                domain: "io.myshot.updateChecker",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: L10n.t("无效的网络响应", "Invalid network response")]
            )
        }
        if (300...399).contains(http.statusCode),
           let location = http.value(forHTTPHeaderField: "Location"),
           let redirectURL = URL(string: location, relativeTo: latestReleasePageURL)?.absoluteURL {
            return try parseLatestReleaseRedirectURL(redirectURL, preferredArch: preferredArch)
        }
        guard (200...299).contains(http.statusCode), let finalURL = http.url else {
            throw NSError(
                domain: "io.myshot.updateChecker",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: L10n.t("GitHub Releases 请求失败（HTTP \(http.statusCode)）", "GitHub Releases request failed (HTTP \(http.statusCode))")]
            )
        }
        return try parseLatestReleaseRedirectURL(finalURL, preferredArch: preferredArch)
    }
}
