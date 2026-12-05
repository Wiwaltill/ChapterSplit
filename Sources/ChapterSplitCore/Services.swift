import Foundation

public struct ToolPaths: Sendable {
    public var directory: URL
    public init(
        directory: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ChapterSplit/bin")
    ) { self.directory = directory }
    public func tool(_ name: String) throws -> URL {
        let url = directory.appendingPathComponent(name)
        guard FileManager.default.isExecutableFile(atPath: url.path) else {
            throw AppError.message("Please install \(name) in Settings → Tools")
        }
        return url
    }
}
public struct YouTubeMetadataService: Sendable {
    let tools: ToolPaths
    public init(tools: ToolPaths = ToolPaths()) { self.tools = tools }
    func runtimeArguments() throws -> [String] {
        ["--js-runtimes", "deno:\(try tools.tool("deno").path)", "--ffmpeg-location", tools.directory.path]
    }
    public func analyze(_ text: String, mode: ParsingMode = .automatic) async throws -> Video {
        let url = try YouTubeURL.normalize(text)
        let result = try await ProcessRunner.run(
            tools.tool("yt-dlp"),
            ["--ignore-config", "--dump-single-json", "--skip-download", "--no-playlist"] + runtimeArguments()
                + [url.absoluteString])
        return try Self.decode(result.output, mode: mode)
    }
    public static func decode(_ data: Data, mode: ParsingMode = .automatic) throws -> Video {
        struct Info: Decodable {
            struct Chapter: Decodable {
                var start_time: Double
                var end_time: Double?
                var title: String
            }
            struct Thumbnail: Decodable {
                var url: String
                var width: Int?
                var height: Int?
            }
            struct Format: Decodable {
                var format_id: String?
                var acodec: String?
                var vcodec: String?
                var ext: String?
            }
            var upload_date: String?
            var formats: [Format]?
            var id: String
            var title: String
            var channel: String?
            var description: String?
            var duration: Double?
            var thumbnail: String?
            var thumbnails: [Thumbnail]?
            var chapters: [Chapter]?
        }
        let info = try JSONDecoder().decode(Info.self, from: data)
        guard let duration = info.duration, duration > 0 else {
            throw AppError.message("Video has no finite duration")
        }
        let parsed = ChapterParser.parse(info.description ?? "", duration: duration, mode: mode)
        var tracks = parsed
        var official: [Track] = []
        var warnings: [String] = []
        for c in info.chapters ?? [] {
            let m = ChapterParser.metadata(c.title, mode: mode)
            official.append(
                Track(
                    start: c.start_time, end: c.end_time ?? duration, title: m.0, composer: m.1,
                    original: c.title))
            if let existing = tracks.first(where: { abs($0.start - c.start_time) < 0.1 }),
                existing.original != c.title, existing.title != m.0
            {
                warnings.append("Conflicting chapter at \(ChapterParser.time(c.start_time)): \(c.title)")
            }
            if !tracks.contains(where: { abs($0.start - c.start_time) < 0.1 }) {
                let m = ChapterParser.metadata(c.title, mode: mode)
                tracks.append(
                    Track(
                        start: c.start_time, end: c.end_time ?? duration, title: m.0, composer: m.1,
                        original: c.title))
            }
        }
        tracks.sort { $0.start < $1.start }
        for i in tracks.indices { tracks[i].end = i + 1 < tracks.count ? tracks[i + 1].start : duration }
        let thumbnails = (info.thumbnails ?? []).sorted {
            ($0.width ?? 0) * ($0.height ?? 0) > ($1.width ?? 0) * ($1.height ?? 0)
        }.map(\.url)
        let thumbnail = thumbnails.first ?? info.thumbnail
        return Video(
            id: info.id, title: info.title, channel: info.channel ?? "", description: info.description ?? "",
            duration: duration, thumbnail: thumbnail, thumbnailURLs: thumbnails, uploadDate: info.upload_date,
            audioFormats: info.formats?.filter {
                $0.acodec != nil && $0.acodec != "none" && $0.vcodec == "none"
            }.map { "\($0.format_id ?? "") · \($0.ext ?? "") · \($0.acodec ?? "")" },
            officialChapters: official, warnings: warnings, chapters: tracks)
    }
    public func download(_ text: String, directory: URL, progress: @escaping @Sendable (String) -> Void)
        async throws -> URL
    {
        let url = try YouTubeURL.normalize(text)
        let result = try await ProcessRunner.run(
            tools.tool("yt-dlp"),
            [
                "--ignore-config", "--no-playlist", "--newline", "--progress", "-f", "bestaudio", "--print",
                "after_move:filepath", "-o", directory.appendingPathComponent("audio.%(ext)s").path,
            ] + runtimeArguments() + [url.absoluteString], onLine: progress)
        guard
            let path = String(decoding: result.output, as: UTF8.self).components(separatedBy: .newlines).last(
                where: { $0.hasPrefix(directory.path) }), FileManager.default.fileExists(atPath: path)
        else { throw AppError.message("Downloaded file could not be located") }
        return URL(fileURLWithPath: path)
    }
}
public struct AudioInfo: Decodable, Sendable {
    public struct Format: Decodable, Sendable {
        public var duration: String?
        public var tags: [String: String]?
    }
    public struct Stream: Decodable, Sendable {
        public var codec_name: String?
        public var codec_type: String?
        public var width: Int?
        public var height: Int?
    }
    public var format: Format
    public var streams: [Stream]
    public var duration: Double { Double(format.duration ?? "") ?? 0 }
}
public struct AudioProcessingService: Sendable {
    let tools: ToolPaths
    public init(tools: ToolPaths = ToolPaths()) { self.tools = tools }
    public func probe(_ url: URL) async throws -> AudioInfo {
        let r = try await ProcessRunner.run(
            tools.tool("ffprobe"), ["-v", "error", "-show_format", "-show_streams", "-of", "json", url.path])
        return try JSONDecoder().decode(AudioInfo.self, from: r.output)
    }
    public func export(
        _ project: Project, onTrackProgress: (@Sendable (Double) -> Void)? = nil,
        progress: @escaping @Sendable (Int, Int, String) -> Void
    ) async throws -> URL {
        guard let audio = project.audioPath, let output = project.outputPath, !audio.isEmpty, !output.isEmpty
        else { throw AppError.message("Select an audio source and output folder") }
        guard !project.album.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !project.album.artist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { throw AppError.message("Enter an album title and artist") }
        guard ["128", "192", "256", "320", "VBR"].contains(project.settings.quality),
            [3, 4].contains(project.settings.id3Version), project.settings.offset.isFinite
        else { throw AppError.message("Invalid export settings") }
        let source = URL(fileURLWithPath: audio)
        let info = try await probe(source)
        let issues = ChapterParser.issues(
            project.tracks, duration: info.duration, offset: project.settings.offset)
        guard issues.isEmpty else { throw AppError.message(issues.joined(separator: "\n")) }
        let tracks = project.tracks.filter(\.enabled)
        guard !tracks.isEmpty else { throw AppError.message("Select at least one track") }
        let folder = URL(fileURLWithPath: output).appendingPathComponent(
            FileNames.sanitize(project.album.artist)
        ).appendingPathComponent(FileNames.sanitize(project.album.title))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let work = StoragePaths.temporaryRoot.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let coverURL = work.appendingPathComponent("cover.jpg")
        if let cover = project.cover { try cover.write(to: coverURL) }
        for (i, track) in tracks.enumerated() {
            try Task.checkCancellation()
            progress(i, tracks.count, track.title)
            let ext = project.settings.format.rawValue
            let template =
                project.settings.leadingZeros
                ? project.settings.template
                : project.settings.template.replacingOccurrences(of: "{track}", with: String(i + 1))
            let name = FileNames.render(template, track: track, number: i + 1, album: project.album)
            var target = folder.appendingPathComponent(name).appendingPathExtension(ext)
            var suffix = 2
            if project.settings.existingFiles == .skip && FileManager.default.fileExists(atPath: target.path)
            {
                continue
            }
            while project.settings.existingFiles == .rename
                && FileManager.default.fileExists(atPath: target.path)
            {
                target = folder.appendingPathComponent("\(name) (\(suffix))").appendingPathExtension(ext)
                suffix += 1
            }
            guard
                target.resolvingSymlinksInPath().standardizedFileURL
                    != source.resolvingSymlinksInPath().standardizedFileURL
            else { throw AppError.message("The source audio cannot be overwritten") }
            let temporary = work.appendingPathComponent("track.\(ext)")
            var args = [
                "-hide_banner", "-nostdin", "-v", "error", "-n", "-ss",
                String(track.start + project.settings.offset), "-i", source.path,
            ]
            let supportsCover =
                project.settings.embedCover && [.mp3, .m4a, .flac].contains(project.settings.format)
            if project.cover != nil && supportsCover { args += ["-i", coverURL.path] }
            args += ["-t", String(track.duration), "-map", "0:a:0", "-map_metadata", "-1"]
            let codec = info.streams.first(where: { $0.codec_type == "audio" })?.codec_name
            let compatible =
                (ext == "mp3" && codec == "mp3") || (ext == "m4a" && codec == "aac")
                || (ext == "flac" && codec == "flac")
            if project.settings.streamCopy && compatible {
                args += ["-c:a", "copy"]
            } else {
                switch project.settings.format {
                case .mp3:
                    args += ["-c:a", "libmp3lame"]
                    args +=
                        project.settings.quality == "VBR"
                        ? ["-q:a", "0"] : ["-b:a", "\(project.settings.quality)k"]
                case .m4a: args += ["-c:a", "aac", "-b:a", "256k"]
                case .flac: args += ["-c:a", "flac"]
                case .wav: args += ["-c:a", "pcm_s16le"]
                case .aiff: args += ["-c:a", "pcm_s16be"]
                }
            }
            if project.cover != nil && supportsCover {
                args += [
                    "-map", "1:v:0", "-c:v", "mjpeg", "-disposition:v", "attached_pic", "-metadata:s:v",
                    "title=Album cover", "-metadata:s:v", "comment=Cover (front)",
                ]
            }
            if ext == "mp3" { args += ["-id3v2_version", String(project.settings.id3Version)] }
            let a = project.album
            for (key, value) in [
                "title": track.title, "artist": track.artist.isEmpty ? a.artist : track.artist,
                "album": a.title,
                "album_artist": a.albumArtist.isEmpty && project.settings.albumArtistAuto
                    ? a.artist : a.albumArtist, "composer": track.composer,
                "track": "\(i + 1)/\(tracks.count)", "disc": "\(a.disc)/\(a.totalDiscs)", "genre": a.genre,
                "date": a.year, "comment": a.comment,
            ] where !value.isEmpty { args += ["-metadata", "\(key)=\(value)"] }
            _ = try await ProcessRunner.run(
                tools.tool("ffmpeg"), args + ["-progress", "pipe:1", "-nostats", temporary.path]
            ) { line in
                if line.hasPrefix("out_time_us="),
                    let microseconds = Double(line.dropFirst("out_time_us=".count))
                {
                    onTrackProgress?(min(1, max(0, microseconds / 1_000_000 / track.duration)))
                }
            }
            let check = try await probe(temporary)
            if [.mp3, .m4a, .flac].contains(project.settings.format) {
                let tags = Dictionary(
                    (check.format.tags ?? [:]).map { ($0.key.lowercased(), $0.value) },
                    uniquingKeysWith: { first, _ in first })
                guard tags["title"] == track.title,
                    tags["artist"] == (track.artist.isEmpty ? a.artist : track.artist),
                    tags["album"] == a.title, track.composer.isEmpty || tags["composer"] == track.composer
                else { throw AppError.message("Metadata verification failed") }
                if supportsCover, project.cover != nil {
                    guard
                        check.streams.contains(where: {
                            $0.codec_type == "video" && $0.width == $0.height && ($0.width ?? 0) > 0
                        })
                    else { throw AppError.message("Cover verification failed") }
                }
            }
            guard check.duration > 0, abs(check.duration - track.duration) < 1 else {
                throw AppError.message("Export validation failed: \(track.title)")
            }
            // Stage on the destination volume so publication is atomic, even across volumes.
            let staged = folder.appendingPathComponent(".chaptersplit-\(UUID().uuidString).\(ext)")
            try FileManager.default.copyItem(at: temporary, to: staged)
            do {
                if project.settings.existingFiles == .overwrite
                    && FileManager.default.fileExists(atPath: target.path)
                {
                    _ = try FileManager.default.replaceItemAt(target, withItemAt: staged)
                } else {
                    try FileManager.default.moveItem(at: staged, to: target)
                }
            } catch {
                try? FileManager.default.removeItem(at: staged)
                throw error
            }
            try FileManager.default.removeItem(at: temporary)
        }
        if project.settings.saveCover, let cover = project.cover {
            let target = folder.appendingPathComponent("cover.jpg")
            if !FileManager.default.fileExists(atPath: target.path) {
                try cover.write(to: target, options: .withoutOverwriting)
            }
        }
        progress(tracks.count, tracks.count, "")
        return folder
    }
}
