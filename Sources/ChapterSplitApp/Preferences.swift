import Foundation

#if canImport(ChapterSplitCore)
    import ChapterSplitCore
#endif
struct Preferences {
    static let store = UserDefaults.standard
    static func register() {
        store.register(defaults: [
            "format": "mp3", "quality": "320", "streamCopy": true, "id3Version": 3,
            "template": "{track} - {title}", "genre": "", "parsingMode": "automatic", "coverSize": 1200,
            "coverMode": "crop", "coverQuality": 0.94, "embedCover": true, "saveCover": true,
            "restoreProject": true, "autoBoundaries": true, "leadingZeros": true, "albumArtistAuto": true,
        ])
    }
    static func project() -> Project {
        var p = Project()
        p.parsingMode = store.string(forKey: "parsingMode") ?? "automatic"
        p.album.genre = store.string(forKey: "genre") ?? ""
        p.settings.format = AudioFormat(rawValue: store.string(forKey: "format") ?? "mp3") ?? .mp3
        p.settings.quality = store.string(forKey: "quality") ?? "320"
        p.settings.streamCopy = store.bool(forKey: "streamCopy")
        p.settings.id3Version = store.integer(forKey: "id3Version")
        p.settings.template = store.string(forKey: "template") ?? "{track} - {title}"
        p.settings.saveCover = store.bool(forKey: "saveCover")
        p.settings.embedCover = store.bool(forKey: "embedCover")
        p.settings.albumArtistAuto = store.bool(forKey: "albumArtistAuto")
        p.settings.leadingZeros = store.bool(forKey: "leadingZeros")
        p.coverConfiguration.size = store.integer(forKey: "coverSize")
        p.coverConfiguration.mode = store.string(forKey: "coverMode") ?? "crop"
        p.coverConfiguration.quality = store.double(forKey: "coverQuality")
        if let output = store.string(forKey: "defaultOutput"), !output.isEmpty { p.outputPath = output }
        return p
    }
    static var recoveryURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ChapterSplit/Recovery.chaptersplit")
    }
}
