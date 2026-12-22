import Foundation

/// Keeps a data file that could not be read next to the original, so the next save does not
/// overwrite it and the user can still recover what was in it.
enum DamagedFile {
    /// `name.json` → `name.damaged-yyyy-MM-dd_HH-mm-ss.json`, in the same folder.
    static func backupURL(for url: URL, date: Date = Date()) -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let dir = url.deletingLastPathComponent()
        let base = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension.isEmpty ? "" : ".\(url.pathExtension)"
        return dir.appendingPathComponent("\(base).damaged-\(formatter.string(from: date))\(ext)")
    }

    /// Moves the file aside and returns where it went, or nil if it could not be moved.
    static func moveAside(_ url: URL, date: Date = Date()) -> URL? {
        let backup = backupURL(for: url, date: date)
        do {
            try FileManager.default.moveItem(at: url, to: backup)
            return backup
        } catch {
            NSLog("[myShot] Could not keep the damaged file \(url.lastPathComponent): \(error)")
            return nil
        }
    }

    /// Copies the file aside, for one that is still partly usable, and returns where the copy went,
    /// or nil if it could not be made.
    static func copyAside(_ url: URL, date: Date = Date()) -> URL? {
        let backup = backupURL(for: url, date: date)
        do {
            try FileManager.default.copyItem(at: url, to: backup)
            return backup
        } catch {
            NSLog("[myShot] Could not copy the damaged file \(url.lastPathComponent): \(error)")
            return nil
        }
    }

    /// The copies of `url` kept by `moveAside` and `copyAside` that are still there.
    static func backups(of url: URL) -> [URL] {
        let dir = url.deletingLastPathComponent()
        let prefix = "\(url.deletingPathExtension().lastPathComponent).damaged-"
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { $0.hasPrefix(prefix) }.map { dir.appendingPathComponent($0) }
    }
}

/// An array element that may be unreadable: decoding `[LossyElement<Value>]` keeps the elements
/// that can be read, where decoding `[Value]` would fail for all of them because of one.
struct LossyElement<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: Decoder) throws {
        value = try? Value(from: decoder)
    }
}
