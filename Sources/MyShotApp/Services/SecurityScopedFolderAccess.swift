import Foundation

/// Holds an active security-scoped resource access until `release()` or deallocation.
final class ScopedFolderAccessToken {
    private let lock = NSLock()
    private var accessedURL: URL?

    init(accessedURL: URL?) {
        self.accessedURL = accessedURL
    }

    func release() {
        lock.lock()
        let url = accessedURL
        accessedURL = nil
        lock.unlock()
        url?.stopAccessingSecurityScopedResource()
    }

    deinit {
        release()
    }
}

/// Persists and resolves macOS security-scoped folder bookmarks so a sandboxed build
/// (Mac App Store) keeps read/write access to user-chosen save folders across relaunches.
final class SecurityScopedFolderAccess {
    enum FolderSlot: String, CaseIterable {
        case captures
        case recordings
    }

    static let shared = SecurityScopedFolderAccess()

    private let defaults: UserDefaults
    private let keyPrefix: String
    private let lock = NSLock()

    init(defaults: UserDefaults = .standard, keyPrefix: String = "io.myshot.securityBookmark.") {
        self.defaults = defaults
        self.keyPrefix = keyPrefix
    }

    /// Saves a security-scoped bookmark for a folder the user explicitly selected in NSOpenPanel.
    @discardableResult
    func storeBookmark(for url: URL, slot: FolderSlot) -> Bool {
        let normalized = url.standardizedFileURL
        do {
            let data = try normalized.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            lock.lock()
            defaults.set(data, forKey: storageKey(for: slot))
            lock.unlock()
            return true
        } catch {
            // Outside App Sandbox (or in unit tests), `.withSecurityScope` may fail on some paths;
            // fall back to storing nothing rather than blocking non-sandboxed selection.
            NSLog("[myShot] Could not create security-scoped bookmark for \(normalized.path): \(error.localizedDescription)")
            return false
        }
    }

    func clearBookmark(for slot: FolderSlot) {
        lock.lock()
        defaults.removeObject(forKey: storageKey(for: slot))
        lock.unlock()
    }

    /// Begins security-scoped access for `directoryPath` (if covered by a stored bookmark).
    /// Always returns a token; releasing it stops access if it was started.
    func beginAccessing(directoryPath: String) -> ScopedFolderAccessToken {
        let targetPath = URL(fileURLWithPath: directoryPath, isDirectory: true).standardizedFileURL.path
        guard let bookmarkedURL = resolveMatchingBookmark(forPath: targetPath) else {
            return ScopedFolderAccessToken(accessedURL: nil)
        }
        let started = bookmarkedURL.startAccessingSecurityScopedResource()
        return ScopedFolderAccessToken(accessedURL: started ? bookmarkedURL : nil)
    }

    /// Begins security-scoped access for the parent directory of `fileURL`.
    func beginAccessing(fileURL: URL) -> ScopedFolderAccessToken {
        beginAccessing(directoryPath: fileURL.deletingLastPathComponent().path)
    }

    /// Runs `body` while holding security-scoped access to `directoryPath` (when a bookmark matches).
    func withAccess<T>(toDirectory directoryPath: String, _ body: () throws -> T) rethrows -> T {
        let token = beginAccessing(directoryPath: directoryPath)
        defer { token.release() }
        return try body()
    }

    /// Runs `body` while holding security-scoped access to `fileURL`'s parent folder (when a bookmark matches).
    func withAccess<T>(toFile fileURL: URL, _ body: () throws -> T) rethrows -> T {
        let token = beginAccessing(fileURL: fileURL)
        defer { token.release() }
        return try body()
    }

    /// True when the app is sandboxed and `directoryPath` lies outside the sandbox container
    /// without a stored security-scoped bookmark covering it.
    func needsUserAuthorization(forDirectory directoryPath: String, isSandboxed: Bool = AppDistribution.isSandboxed) -> Bool {
        guard isSandboxed else { return false }
        let normalized = URL(fileURLWithPath: directoryPath, isDirectory: true).standardizedFileURL.path
        let containerHome = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true).standardizedFileURL.path
        if Self.isPath(normalized, equalToOrInside: containerHome) {
            return false
        }
        return resolveMatchingBookmark(forPath: normalized) == nil
    }

    private func storageKey(for slot: FolderSlot) -> String {
        keyPrefix + slot.rawValue
    }

    private func resolveMatchingBookmark(forPath targetPath: String) -> URL? {
        for slot in FolderSlot.allCases {
            lock.lock()
            let data = defaults.data(forKey: storageKey(for: slot))
            lock.unlock()
            guard let data else { continue }

            var isStale = false
            guard let resolved = try? URL(
                resolvingBookmarkData: data,
                options: [.withSecurityScope, .withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) else {
                continue
            }

            let resolvedPath = resolved.standardizedFileURL.path
            guard Self.isPath(targetPath, equalToOrInside: resolvedPath) else {
                continue
            }

            if isStale {
                let accessed = resolved.startAccessingSecurityScopedResource()
                defer { if accessed { resolved.stopAccessingSecurityScopedResource() } }
                if let refreshed = try? resolved.bookmarkData(
                    options: .withSecurityScope,
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil
                ) {
                    lock.lock()
                    defaults.set(refreshed, forKey: storageKey(for: slot))
                    lock.unlock()
                }
            }
            return resolved
        }
        return nil
    }

    static func isPath(_ candidate: String, equalToOrInside ancestor: String) -> Bool {
        let normCandidate = URL(fileURLWithPath: candidate).standardizedFileURL.path
        let normAncestor = URL(fileURLWithPath: ancestor).standardizedFileURL.path
        if normCandidate == normAncestor {
            return true
        }
        let prefix = normAncestor.hasSuffix("/") ? normAncestor : normAncestor + "/"
        return normCandidate.hasPrefix(prefix)
    }
}
