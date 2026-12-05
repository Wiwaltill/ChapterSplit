import Foundation

public enum StoragePaths {
    public static var temporaryRoot: URL {
        if let path = UserDefaults.standard.string(forKey: "temporaryRoot"), !path.isEmpty {
            return URL(fileURLWithPath: path).appendingPathComponent("ChapterSplit")
        }
        return FileManager.default.temporaryDirectory
    }
}
