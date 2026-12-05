import CryptoKit
import Foundation

public struct DependencyManager: Sendable {
    public let paths: ToolPaths
    public init(paths: ToolPaths = ToolPaths()) { self.paths = paths }
    struct Receipt: Codable {
        var source: String
        var archiveSHA256: String
        var binarySHA256: String
        var installed: Date
    }
    private func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    public static let names = ["yt-dlp", "deno", "ffmpeg", "ffprobe"]
    public func version(_ name: String) async -> String {
        do {
            let binary = try paths.tool(name)
            if let data = try? Data(
                contentsOf: paths.directory.appendingPathComponent(name + ".receipt.json")),
                let receipt = try? JSONDecoder().decode(Receipt.self, from: data)
            {
                guard hash(try Data(contentsOf: binary)) == receipt.binarySHA256 else {
                    return localized("Damaged installation – reinstall")
                }
            } else {
                return localized("Installed without verification receipt – reinstall")
            }
            let r = try await ProcessRunner.run(
                binary, [name == "ffmpeg" || name == "ffprobe" ? "-version" : "--version"])
            return String(decoding: r.output, as: UTF8.self).components(separatedBy: .newlines).first
                ?? "Installed"
        } catch { return localized("Not installed") }
    }
    public func remove(_ name: String) throws {
        guard Self.names.contains(name) else { return }
        try FileManager.default.removeItem(at: paths.directory.appendingPathComponent(name))
        try? FileManager.default.removeItem(
            at: paths.directory.appendingPathComponent(name + ".receipt.json"))
    }
    public func install(name: String, url: URL, sha256: String) async throws {
        guard Self.names.contains(name), url.scheme == "https",
            sha256.range(of: "^[a-fA-F0-9]{64}$", options: .regularExpression) != nil
        else { throw AppError.message("HTTPS download and SHA-256 checksum required") }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200, response.url?.scheme == "https" else {
            throw AppError.message("Tool download failed")
        }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard digest == sha256.lowercased() else {
            throw AppError.message("Checksum mismatch. Nothing installed.")
        }
        let work = StoragePaths.temporaryRoot.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let binary: URL
        if url.pathExtension == "zip" {
            let archive = work.appendingPathComponent("download.zip")
            try data.write(to: archive)
            let entries = try await ProcessRunner.run(
                URL(fileURLWithPath: "/usr/bin/unzip"), ["-Z1", archive.path])
            guard
                String(decoding: entries.output, as: UTF8.self).components(separatedBy: .newlines).allSatisfy(
                    { !$0.hasPrefix("/") && !$0.split(separator: "/").contains("..") })
            else { throw AppError.message("Unsafe archive paths") }
            _ = try await ProcessRunner.run(
                URL(fileURLWithPath: "/usr/bin/ditto"), ["-x", "-k", archive.path, work.path])
            binary = work.appendingPathComponent(name)
        } else {
            binary = work.appendingPathComponent(name)
            try data.write(to: binary)
        }
        try Task.checkCancellation()
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)
        _ = try await ProcessRunner.run(
            binary, [name == "ffmpeg" || name == "ffprobe" ? "-version" : "--version"])
        try FileManager.default.createDirectory(at: paths.directory, withIntermediateDirectories: true)
        let destination = paths.directory.appendingPathComponent(name)
        let stage = paths.directory.appendingPathComponent(".\(UUID().uuidString)")
        try FileManager.default.copyItem(at: binary, to: stage)
        if FileManager.default.fileExists(atPath: destination.path) {
            _ = try FileManager.default.replaceItemAt(destination, withItemAt: stage)
        } else {
            try FileManager.default.moveItem(at: stage, to: destination)
        }
        let receipt = Receipt(
            source: url.absoluteString, archiveSHA256: sha256.lowercased(),
            binarySHA256: hash(try Data(contentsOf: destination)), installed: Date())
        try JSONEncoder().encode(receipt).write(
            to: paths.directory.appendingPathComponent(name + ".receipt.json"), options: .atomic)
    }
    public func installOfficial(_ name: String) async throws {
        struct Release: Decodable {
            struct Asset: Decodable {
                var name: String
                var browser_download_url: String
                var digest: String?
            }
            var assets: [Asset]
        }
        if name == "ffmpeg" || name == "ffprobe" {
            #if arch(arm64)
                let architecture = "arm64"
            #else
                let architecture = "amd64"
            #endif
            let url = URL(
                string:
                    "https://ffmpeg.martin-riedl.de/redirect/latest/macos/\(architecture)/release/\(name).zip"
            )!
            var head = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
            head.setValue("bytes=0-0", forHTTPHeaderField: "Range")
            head.setValue("ChapterSplit/0.1", forHTTPHeaderField: "User-Agent")
            let (_, resolved) = try await URLSession.shared.data(for: head)
            guard let pinned = resolved.url, pinned.host == url.host, pinned.path.hasPrefix("/download/")
            else {
                throw AppError.message(
                    "Unexpected download redirect: \(resolved.url?.absoluteString ?? "nil") HTTP \((resolved as? HTTPURLResponse)?.statusCode ?? 0)"
                )
            }
            let (bytes, response) = try await URLSession.shared.data(
                from: pinned.appendingPathExtension("sha256"))
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                let hash = String(decoding: bytes, as: UTF8.self).split(whereSeparator: { $0.isWhitespace })
                    .first
            else { throw AppError.message("Publisher checksum unavailable") }
            try await install(name: name, url: pinned, sha256: String(hash))
            return
        }
        guard name == "yt-dlp" || name == "deno" else { throw AppError.message("Unknown tool") }
        let repository = name == "yt-dlp" ? "yt-dlp/yt-dlp" : "denoland/deno"
        #if arch(arm64)
            let arch = "aarch64"
        #else
            let arch = "x86_64"
        #endif
        let assetName = name == "yt-dlp" ? "yt-dlp_macos" : "deno-\(arch)-apple-darwin.zip"
        var request = URLRequest(
            url: URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!)
        request.setValue("ChapterSplit", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw AppError.message("Release lookup failed")
        }
        let release = try JSONDecoder().decode(Release.self, from: data)
        guard let asset = release.assets.first(where: { $0.name == assetName }),
            let url = URL(string: asset.browser_download_url)
        else { throw AppError.message("No compatible release found") }
        var checksum = asset.digest?.replacingOccurrences(of: "sha256:", with: "")
        if checksum == nil, name == "yt-dlp",
            let sums = release.assets.first(where: { $0.name == "SHA2-256SUMS" })
        {
            let (bytes, _) = try await URLSession.shared.data(from: URL(string: sums.browser_download_url)!)
            checksum = String(decoding: bytes, as: UTF8.self).components(separatedBy: .newlines).first(
                where: { $0.hasSuffix(assetName) })?.split(separator: " ").first.map(String.init)
        }
        guard let checksum else {
            throw AppError.message("Release provides no SHA-256 digest. Use verified manual installation.")
        }
        try await install(name: name, url: url, sha256: checksum)
    }
}
