import AppKit
import XCTest

@testable import ChapterSplitCore

final class AudioIntegrationTests: XCTestCase {
    var tools: ToolPaths {
        ToolPaths(
            directory: URL(
                fileURLWithPath: ProcessInfo.processInfo.environment["CHAPTERSPLIT_TEST_TOOLS"] ?? FileManager
                    .default.currentDirectoryPath + "/.build/test-tools"))
    }
    func requireTools() throws {
        for name in ["ffmpeg", "ffprobe"] {
            guard
                FileManager.default.isExecutableFile(
                    atPath: tools.directory.appendingPathComponent(name).path)
            else { throw XCTSkip("Install test tools or set CHAPTERSPLIT_TEST_TOOLS") }
        }
    }
    func directory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    func cover() throws -> Data {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 320, pixelsHigh: 180, bitsPerSample: 8, samplesPerPixel: 3,
            hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        return try CoverService.render(rep.representation(using: .png, properties: [:])!, size: 600)
    }
    func testCoverDimensionsAndModes() throws {
        let original = try cover()
        for mode in CoverService.Mode.allCases {
            let data = try CoverService.render(original, size: 1000, mode: mode)
            let image = NSBitmapImageRep(data: data)!
            XCTAssertEqual(image.pixelsWide, 1000)
            XCTAssertEqual(image.pixelsHigh, 1000)
        }
        XCTAssertThrowsError(try CoverService.render(Data()))
    }
    func testAllFormatsAndMetadata() async throws {
        try requireTools()
        let root = try directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let audio = root.appendingPathComponent("source.wav")
        _ = try await ProcessRunner.run(
            tools.tool("ffmpeg"),
            [
                "-v", "error", "-f", "lavfi", "-i", "sine=frequency=440:duration=6", "-c:a", "pcm_s16le",
                audio.path,
            ])
        let original = try Data(contentsOf: audio)
        for format in AudioFormat.allCases {
            var p = Project()
            p.audioPath = audio.path
            p.outputPath = root.appendingPathComponent(format.rawValue).path
            p.album.title = "Kein Mucks! – In Concert"
            p.album.artist = "WDR Funkhausorchester"
            p.album.genre = "Soundtrack"
            p.album.albumArtist = "Album Artist"
            p.album.year = "2024"
            p.album.comment = "Kommentar Ä"
            p.album.disc = 2
            p.album.totalDiscs = 3
            p.cover = try cover()
            p.settings.format = format
            p.settings.streamCopy = false
            p.tracks = [
                Track(start: 0, end: 2, title: "Ä – Titel", composer: "Miklòs Rózsa"),
                Track(start: 2, end: 6, title: "Zweiter", composer: "Earle Hagen"),
            ]
            let service = AudioProcessingService(tools: tools)
            let folder = try await service.export(p) { _, _, _ in }
            let files = try FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil
            ).filter { $0.pathExtension == format.rawValue }.sorted {
                $0.lastPathComponent < $1.lastPathComponent
            }
            XCTAssertEqual(files.count, 2)
            for (i, file) in files.enumerated() {
                let info = try await service.probe(file)
                XCTAssertEqual(info.duration, i == 0 ? 2 : 4, accuracy: 0.15)
                if format == .mp3 || format == .m4a || format == .flac {
                    let tags = Dictionary(
                        uniqueKeysWithValues: (info.format.tags ?? [:]).map {
                            ($0.key.lowercased(), $0.value)
                        })
                    XCTAssertEqual(tags["title"], p.tracks[i].title)
                    XCTAssertEqual(tags["composer"], p.tracks[i].composer)
                    XCTAssertEqual(tags["artist"], p.album.artist)
                    XCTAssertEqual(tags["album"], p.album.title)
                    XCTAssertEqual(tags["album_artist"], p.album.albumArtist)
                    XCTAssertEqual(tags["genre"], "Soundtrack")
                    XCTAssertEqual(tags["track"], "\(i+1)/2")
                    XCTAssertEqual(tags["disc"], "2/3")
                    XCTAssertTrue(
                        info.streams.contains {
                            $0.codec_type == "video" && $0.width == 600 && $0.height == 600
                        })
                }
            }
            // A second export must preserve existing output.
            _ = try await service.export(p) { _, _, _ in }
            XCTAssertEqual(
                try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                    .filter { $0.pathExtension == format.rawValue }.count, 4)
        }
        XCTAssertEqual(try Data(contentsOf: audio), original)
    }
    func testMP3StreamCopyAndID3Version() async throws {
        try requireTools()
        let root = try directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let audio = root.appendingPathComponent("source.mp3")
        _ = try await ProcessRunner.run(
            tools.tool("ffmpeg"),
            ["-v", "error", "-f", "lavfi", "-i", "sine=duration=4", "-c:a", "libmp3lame", audio.path])
        var p = Project()
        p.audioPath = audio.path
        p.outputPath = root.path
        p.album.title = "Album"
        p.album.artist = "Artist"
        p.tracks = [Track(start: 0, end: 2, title: "One"), Track(start: 2, end: 4, title: "Two")]
        let folder = try await AudioProcessingService(tools: tools).export(p) { _, _, _ in }
        let data = try Data(contentsOf: folder.appendingPathComponent("01 - One.mp3"))
        XCTAssertEqual(Array(data.prefix(4)), [73, 68, 51, 3])
        p.settings.id3Version = 4
        _ = try await AudioProcessingService(tools: tools).export(p) { _, _, _ in }
        let v4 = try Data(contentsOf: folder.appendingPathComponent("01 - One (2).mp3"))
        XCTAssertEqual(Array(v4.prefix(4)), [73, 68, 51, 4])
    }
    func testSkipOverwriteAndSourceProtection() async throws {
        try requireTools()
        let root = try directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("source.wav")
        _ = try await ProcessRunner.run(
            tools.tool("ffmpeg"), ["-v", "error", "-f", "lavfi", "-i", "sine=duration=2", source.path])
        var p = Project()
        p.audioPath = source.path
        p.outputPath = root.path
        p.album.title = "Album"
        p.album.artist = "Artist"
        p.tracks = [Track(start: 0, end: 2, title: "One")]
        let service = AudioProcessingService(tools: tools)
        let folder = try await service.export(p) { _, _, _ in }
        let target = folder.appendingPathComponent("01 - One.mp3")
        let bytes = try Data(contentsOf: target)
        p.settings.existingFiles = .skip
        p.tracks[0].composer = "Changed"
        _ = try await service.export(p) { _, _, _ in }
        XCTAssertEqual(try Data(contentsOf: target), bytes)
        p.settings.existingFiles = .overwrite
        _ = try await service.export(p) { _, _, _ in }
        XCTAssertNotEqual(try Data(contentsOf: target), bytes)
        p.audioPath = target.path
        do {
            _ = try await service.export(p) { _, _, _ in }
            XCTFail("Source must never be overwritten")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("source audio"), error.localizedDescription)
        }
        let contents = try FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil)
        XCTAssertEqual(contents.filter { $0.pathExtension == "mp3" }.count, 1)
        XCTAssertFalse(contents.contains { $0.lastPathComponent.hasPrefix(".chaptersplit") })
    }
    func testExportCancellation() async throws {
        try requireTools()
        let root = try directory()
        defer { try? FileManager.default.removeItem(at: root) }
        var p = Project()
        p.audioPath = root.appendingPathComponent("unused.wav").path
        p.outputPath = root.path
        p.album.title = "Album"
        p.album.artist = "Artist"
        p.tracks = [Track(start: 0, end: 1, title: "One")]
        let service = AudioProcessingService(tools: tools)
        let snapshot = p
        let task = Task { try await service.export(snapshot) { _, _, _ in } }
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch is CancellationError {} catch { XCTFail("\(error)") }
        XCTAssertTrue(
            try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil).isEmpty)
    }
    func testCorruptSource() async throws {
        try requireTools()
        let root = try directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("broken.mp3")
        try Data("broken".utf8).write(to: source)
        do {
            _ = try await AudioProcessingService(tools: tools).probe(source)
            XCTFail("Expected invalid audio error")
        } catch {}
    }
}
