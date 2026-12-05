import XCTest

@testable import ChapterSplitCore

/// Explicit opt-in checks. Mandatory CI tests and fixtures never depend on YouTube.
final class NetworkTests: XCTestCase {
    func testVerifiedInstallAndLiveAnalysis() async throws {
        guard ProcessInfo.processInfo.environment["CHAPTERSPLIT_NETWORK_TESTS"] == "1" else {
            throw XCTSkip("Opt-in live service validation")
        }
        let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
            ".build/network-tools")
        let paths = ToolPaths(directory: folder)
        let manager = DependencyManager(paths: paths)
        for name in DependencyManager.names {
            try await manager.installOfficial(name)
            let version = await manager.version(name)
            XCTAssertFalse(version.contains("Not installed"), version)
            XCTAssertFalse(version.contains("reinstall"), version)
        }
        let video = try await YouTubeMetadataService(tools: paths).analyze(
            "https://www.youtube.com/watch?v=N3bs3hQ3j5U")
        XCTAssertEqual(video.id, "N3bs3hQ3j5U")
        XCTAssertEqual(video.chapters.count, 15)
        XCTAssertGreaterThan(video.duration, 7000)
        if let string = video.thumbnail, let url = URL(string: string) {
            let (data, _) = try await URLSession.shared.data(from: url)
            XCTAssertFalse(try CoverService.render(data).isEmpty)
        }
        // A modified binary must be detected without executing it.
        let deno = folder.appendingPathComponent("deno")
        var bytes = try Data(contentsOf: deno)
        bytes.append(0)
        try bytes.write(to: deno)
        let damaged = await manager.version("deno")
        XCTAssertTrue(damaged.contains("Damaged"), damaged)
        try await manager.installOfficial("deno")
    }
}
