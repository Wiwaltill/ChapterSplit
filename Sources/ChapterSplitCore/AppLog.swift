import Foundation

public enum AppLog {
    private static let queue = DispatchQueue(label: "de.chaptersplit.log")
    public static var url: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ChapterSplit/ChapterSplit.log")
    }
    public static func write(_ text: String) {
        guard UserDefaults.standard.bool(forKey: "debugLogging") else { return }
        queue.async {
            do {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
                if size > 2_000_000 { try? FileManager.default.removeItem(at: url) }
                if !FileManager.default.fileExists(atPath: url.path) {
                    FileManager.default.createFile(
                        atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600])
                }
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(
                    contentsOf: Data("\(ISO8601DateFormatter().string(from: Date())) \(text)\n".utf8))
            } catch {}
        }
    }
}
