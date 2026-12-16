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
}
