import Foundation

public struct Track: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var enabled = true
    public var start: Double
    public var end: Double
    public var title: String
    public var composer: String
    public var artist = ""
    public var original = ""
    public var duration: Double { end - start }
    public init(start: Double, end: Double, title: String, composer: String = "", original: String = "") {
        self.start = start
        self.end = end
        self.title = title
        self.composer = composer
        self.original = original
    }
}
public struct Album: Codable, Equatable, Sendable {
    public var title = "", artist = "", albumArtist = "", genre = "", year = "", comment = ""
    public var disc = 1, totalDiscs = 1
    public init() {}
}
public enum AudioFormat: String, Codable, CaseIterable, Sendable { case mp3, m4a, flac, wav, aiff }
public enum ExistingFilePolicy: String, Codable, CaseIterable, Sendable { case rename, skip, overwrite }
public struct ExportSettings: Codable, Equatable, Sendable {
    public var existingFiles: ExistingFilePolicy = .rename
    public var albumArtistAuto = true
    public var format: AudioFormat = .mp3
    public var quality = "320"
    public var streamCopy = true
    public var id3Version = 3
    public var template = "{track} - {title}"
    public var offset = 0.0
    public var saveCover = true
    public var embedCover = true
    public var leadingZeros = true
    public init() {}
}
public struct Video: Codable, Equatable, Sendable {
    public var id: String, title: String, channel: String, description: String
    public var duration: Double
    public var thumbnail: String?
    public var thumbnailURLs: [String]?
    public var uploadDate: String?
    public var audioFormats: [String]?
    public var officialChapters: [Track]?
    public var warnings: [String]?
    public var chapters: [Track]
}
public struct CoverConfiguration: Codable, Equatable, Sendable {
    public var mode = "crop"
    public var size = 1200
    public var zoom = 1.0, x = 0.0, y = 0.0, blur = 30.0, quality = 0.94
    public var red = 0.0, green = 0.0, blue = 0.0
    public init() {}
}
public struct Project: Codable, Equatable, Sendable {
    public var version = 1
    public var youtubeURL = "", timestampText = ""
    public var video: Video?
    public var tracks: [Track] = []
    public var album = Album()
    public var settings = ExportSettings()
    public var audioPath: String?, outputPath: String?
    public var audioDuration: Double?
    public var parsingMode = "automatic"
    public var cover: Data?
    public var coverSource: Data?
    public var coverConfiguration = CoverConfiguration()
    public init() {}
    public func save(to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }
    public static func open(_ url: URL) throws -> Project {
        let p = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        guard p.version == 1 else { throw AppError.message("Unsupported project version") }
        return p
    }
}
public enum AppError: LocalizedError {
    case message(String)
    public var errorDescription: String? {
        if case .message(let s) = self { return localized(s) }
        return nil
    }
}
