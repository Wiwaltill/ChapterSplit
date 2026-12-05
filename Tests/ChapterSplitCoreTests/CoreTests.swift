import XCTest

@testable import ChapterSplitCore

final class CoreTests: XCTestCase {
    func testURLNormalization() throws {
        for url in [
            "https://youtu.be/N3bs3hQ3j5U?t=3", "https://music.youtube.com/watch?v=N3bs3hQ3j5U&si=x",
            "https://www.youtube.com/watch?v=N3bs3hQ3j5U&t=30", "https://youtube.com/shorts/N3bs3hQ3j5U",
        ] {
            XCTAssertEqual(
                try YouTubeURL.normalize(url).absoluteString, "https://www.youtube.com/watch?v=N3bs3hQ3j5U")
        }
        for url in [
            "https://youtube.com.evil.com/watch?v=N3bs3hQ3j5U", "file:///etc/passwd",
            "https://youtu.be/invalid", "https://evil.com/N3bs3hQ3j5U",
        ] { XCTAssertThrowsError(try YouTubeURL.normalize(url)) }
    }
    func testTimeFormats() {
        XCTAssertEqual(ChapterParser.seconds("3:25"), 205)
        XCTAssertEqual(ChapterParser.seconds("01:15:30"), 4530)
        XCTAssertEqual(ChapterParser.time(4530), "01:15:30")
        for invalid in ["3:60", "1:99:00", "-1:00", "x:00", "00:NaN", "1:2:3:4", "inf:00", "nan:00"] {
            XCTAssertNil(ChapterParser.seconds(invalid))
        }
    }
    func testMetadata() {
        let a = ChapterParser.metadata(
            "I Spy - Originalfassung von \"Tennisschläger und Kanonen\" - Earle Hagen")
        XCTAssertEqual(a.0, "I Spy - Originalfassung von \"Tennisschläger und Kanonen\"")
        XCTAssertEqual(a.1, "Earle Hagen")
        let b = ChapterParser.metadata("Paul-Temple-Suite – Hans Jönsson")
        XCTAssertEqual(b.0, "Paul-Temple-Suite")
        XCTAssertEqual(b.1, "Hans Jönsson")
        XCTAssertEqual(ChapterParser.metadata("Rózsa — Titel", mode: .composerTitle).1, "Rózsa")
        XCTAssertEqual(ChapterParser.metadata("A - B", mode: .titleOnly).0, "A - B")
        XCTAssertEqual(ChapterParser.metadata("No delimiter").1, "")
    }
    func testParsingAndValidation() {
        let tracks = ChapterParser.parse(
            "• [00:00] Ä - József\n(03:25) Second – Composer\n* 07:42 Third", duration: 600)
        XCTAssertEqual(tracks.count, 3)
        XCTAssertEqual(tracks[0].duration, 205)
        XCTAssertEqual(tracks[1].end, 462)
        XCTAssertEqual(tracks[2].duration, 138)
        XCTAssertTrue(ChapterParser.issues(tracks, duration: 600).isEmpty)
        XCTAssertFalse(
            ChapterParser.issues(
                ChapterParser.parse("00:00 A\n00:00 B\n12:00 C", duration: 600), duration: 600
            ).isEmpty)
    }
    func testFileNames() {
        var a = Album()
        a.artist = "WDR"
        a.title = "Album"
        let t = Track(start: 0, end: 1, title: "Stahlnetz / Der Kommissar", composer: "Rózsa")
        XCTAssertEqual(
            FileNames.render("{track} - {title} - {artist}", track: t, number: 2, album: a),
            "02 - Stahlnetz - Der Kommissar - WDR")
        XCTAssertEqual(FileNames.sanitize("../"), "-")
        XCTAssertFalse(FileNames.sanitize("a/b:c").contains("/"))
    }
    func testMalformedMarkersRemainEditable() {
        let tracks = ChapterParser.parse("00:00 A\n01:99 Invalid\n1:2 Broken", duration: 100)
        XCTAssertEqual(tracks.count, 3)
        XCTAssertFalse(ChapterParser.issues(tracks, duration: 100).isEmpty)
    }
    func testUTF8FilenameLimit() {
        XCTAssertLessThanOrEqual(FileNames.sanitize(String(repeating: "🎵", count: 300)).utf8.count, 220)
    }
    func testProjectRoundTrip() throws {
        var p = Project()
        p.album.title = "Kein Mucks! – In Concert"
        p.cover = Data([1, 2, 3])
        p.tracks = [Track(start: 0, end: 10, title: "Ä", composer: "Miklòs Rózsa")]
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try p.save(to: url)
        XCTAssertEqual(try Project.open(url), p)
    }
    func testExampleFixture() throws {
        let url = Bundle.module.url(forResource: "concert", withExtension: "txt")!
        let tracks = ChapterParser.parse(try String(contentsOf: url, encoding: .utf8), duration: 7500)
        XCTAssertEqual(tracks.count, 15)
        XCTAssertEqual(tracks[1].start, 661)
        XCTAssertEqual(tracks[14].start, 7036)
        XCTAssertEqual(tracks[14].end, 7500)
        XCTAssertEqual(tracks[0].composer, "Miklòs Rózsa, Walter Schumann, Herbert Jarczyk")
        XCTAssertEqual(tracks[11].composer, "Raymond Lefèvre")
        XCTAssertTrue(ChapterParser.issues(tracks, duration: 7500).isEmpty)
    }
    func testStructuredMetadata() throws {
        let data = try Data(contentsOf: Bundle.module.url(forResource: "metadata", withExtension: "json")!)
        let video = try YouTubeMetadataService.decode(data)
        XCTAssertEqual(video.chapters.count, 15)
        XCTAssertEqual(video.duration, 7358)
        XCTAssertEqual(video.chapters.last?.end, 7358)
        XCTAssertEqual(video.chapters[1].composer, "Earle Hagen")
        XCTAssertEqual(video.uploadDate, "20240407")
    }
    func testProcessCancellation() async throws {
        let task = Task { try await ProcessRunner.run(URL(fileURLWithPath: "/bin/sleep"), ["30"]) }
        try await Task.sleep(nanoseconds: 100_000_000)
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch is CancellationError {} catch { XCTFail("\(error)") }
    }
    func testCancellationTerminatesProcessGroup() async throws {
        let start = Date()
        // Static synthetic test script only; application services never use shell commands.
        let task = Task {
            try await ProcessRunner.run(
                URL(fileURLWithPath: "/bin/sh"), ["-c", "trap '' TERM; sleep 30 & wait"])
        }
        try await Task.sleep(nanoseconds: 100_000_000)
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch is CancellationError {} catch { XCTFail("\(error)") }
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }
    func testProcessErrorAndLargeOutput() async throws {
        let r = try await ProcessRunner.run(URL(fileURLWithPath: "/usr/bin/seq"), ["1", "100000"])
        XCTAssertGreaterThan(r.output.count, 500000)
        do {
            _ = try await ProcessRunner.run(URL(fileURLWithPath: "/usr/bin/false"), [])
            XCTFail("Expected failure")
        } catch {}
    }
}
