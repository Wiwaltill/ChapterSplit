import SwiftUI

#if canImport(ChapterSplitCore)
    import ChapterSplitCore
#endif
struct SettingsView: View {
    @AppStorage("appearance") var appearance = "system"
    @AppStorage("language") var language = "system"
    @AppStorage("openAfterExport") var openAfterExport = false
    @AppStorage("restoreProject") var restoreProject = true
    @AppStorage("defaultOutput") var defaultOutput = ""
    @AppStorage("format") var format = "mp3"
    @AppStorage("quality") var quality = "320"
    @AppStorage("streamCopy") var streamCopy = true
    @AppStorage("id3Version") var id3Version = 3
    @AppStorage("genre") var genre = ""
    @AppStorage("template") var template = "{track} - {title}"
    @AppStorage("parsingMode") var parsingMode = "automatic"
    @AppStorage("leadingZeros") var leadingZeros = true
    @AppStorage("albumArtistAuto") var albumArtistAuto = true
    @AppStorage("coverSize") var coverSize = 1200
    @AppStorage("coverMode") var coverMode = "crop"
    @AppStorage("coverQuality") var coverQuality = 0.94
    @AppStorage("embedCover") var embedCover = true
    @AppStorage("saveCover") var saveCover = true
    @AppStorage("temporaryRoot") var temporaryRoot = ""
    @AppStorage("debugLogging") var debugLogging = false
    @State var message = ""
    var body: some View {
        TabView {
            Form {
                Picker("Language", selection: $language) {
                    Text("System").tag("system")
                    Text("Deutsch").tag("de")
                    Text("English").tag("en")
                }.onChange(of: language) { _, value in
                    UserDefaults.standard.set(value == "system" ? [] : [value], forKey: "AppleLanguages")
                }
                Text("Language changes apply after restarting ChapterSplit.").font(.caption)
                Picker("Appearance", selection: $appearance) {
                    Text("System").tag("system")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                }
                Toggle("Open output folder after export", isOn: $openAfterExport)
                Toggle("Restore last project", isOn: $restoreProject)
                HStack {
                    Text(defaultOutput.isEmpty ? localized("No default folder") : defaultOutput).lineLimit(1)
                    Button("Choose…") {
                        let p = NSOpenPanel()
                        p.canChooseFiles = false
                        p.canChooseDirectories = true
                        if p.runModal() == .OK { defaultOutput = p.url?.path ?? "" }
                    }
                }
            }.padding(24).tabItem { Label("General", systemImage: "gearshape") }
            Form {
                Picker("Format", selection: $format) {
                    ForEach(AudioFormat.allCases, id: \.self) {
                        Text($0.rawValue.uppercased()).tag($0.rawValue)
                    }
                }
                Picker("Quality", selection: $quality) {
                    ForEach(["128", "192", "256", "320", "VBR"], id: \.self) { Text($0).tag($0) }
                }
                Toggle("Stream copy if compatible", isOn: $streamCopy)
                Picker("ID3", selection: $id3Version) {
                    Text("2.3").tag(3)
                    Text("2.4").tag(4)
                }
            }.padding(24).tabItem { Label("Audio", systemImage: "waveform") }
            Form {
                TextField("Default genre", text: $genre)
                TextField("Filename template", text: $template)
                Picker("Parsing mode", selection: $parsingMode) {
                    ForEach(ParsingMode.allCases, id: \.self) {
                        Text(LocalizedStringKey($0.rawValue)).tag($0.rawValue)
                    }
                }
                Toggle("Leading zeros", isOn: $leadingZeros)
                Toggle("Album Artist defaults to Artist", isOn: $albumArtistAuto)
                Text("Placeholders: {track}, {title}, {artist}, {album}, {composer}, {year}, {disc}").font(
                    .caption
                ).textSelection(.enabled)
            }.padding(24).tabItem { Label("Metadata", systemImage: "tag") }
            Form {
                Picker("Cover size", selection: $coverSize) {
                    ForEach([600, 1000, 1200, 1500, 2000, 3000], id: \.self) { Text("\($0) × \($0)").tag($0) }
                }
                Picker("Mode", selection: $coverMode) {
                    Text("Crop").tag("crop")
                    Text("Fit").tag("fit")
                    Text("Blurred Background").tag("blur")
                }
                Slider(value: $coverQuality, in: 0.5...1) { Text("JPG quality") }
                Toggle("Embed cover", isOn: $embedCover)
                Toggle("Save cover.jpg", isOn: $saveCover)
            }.padding(24).tabItem { Label("Cover", systemImage: "photo") }
            ToolsView().tabItem { Label("Tools", systemImage: "wrench.and.screwdriver") }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("ChapterSplit").font(.title2)
                    Text(
                        "Audio is processed locally. YouTube metadata and downloads use yt-dlp. Only process content you are authorized to use."
                    )
                    Toggle("Debug logging", isOn: $debugLogging)
                    Button("Open Log") { NSWorkspace.shared.open(AppLog.url) }
                    Text(
                        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
                            .appendingPathComponent("ChapterSplit").path
                    ).font(.caption).textSelection(.enabled)
                    Text(StoragePaths.temporaryRoot.path).font(.caption).textSelection(.enabled)
                    Button("Temporary Folder…") {
                        let panel = NSOpenPanel()
                        panel.canChooseDirectories = true
                        panel.canChooseFiles = false
                        if panel.runModal() == .OK { temporaryRoot = panel.url?.path ?? "" }
                    }
                    Button("Use System Temporary Folder") { temporaryRoot = "" }
                    Button("Clear Cache") {
                        do {
                            let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[
                                0
                            ]
                            .appendingPathComponent("ChapterSplit")
                            if FileManager.default.fileExists(atPath: cache.path) {
                                try FileManager.default.removeItem(at: cache)
                            }
                            message = localized("Cache cleared. Downloaded audio must be downloaded again.")
                        } catch { message = error.localizedDescription }
                    }
                    Button("Reset Settings") {
                        if let id = Bundle.main.bundleIdentifier {
                            UserDefaults.standard.removePersistentDomain(forName: id)
                            Preferences.register()
                            message = localized("Settings reset. Restart ChapterSplit.")
                        }
                    }
                    Text(message).font(.caption)
                    Text(ToolPaths().directory.path).font(.caption).textSelection(.enabled)
                    Button("Open Tool Folder") {
                        try? FileManager.default.createDirectory(
                            at: ToolPaths().directory, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(ToolPaths().directory)
                    }
                    Spacer()
                }.padding(24)
            }.tabItem { Label("Advanced", systemImage: "slider.horizontal.3") }
        }.onAppear { Preferences.register() }
    }
}
struct ToolsView: View {
    @State var versions: [String: String] = [:]
    @State var selected = "ffmpeg"
    @State var downloadURL = ""
    @State var checksum = ""
    @State var status = localized("")
    @State var busy = false
    @State var consent = false
    @State var installTask: Task<Void, Never>?
    let manager = DependencyManager()
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Helper Tools").font(.headline)
                Text(
                    "Install yt-dlp and Deno from their official GitHub releases. Downloads are verified against SHA-256 release digests before execution."
                )
                ForEach(DependencyManager.names, id: \.self) { name in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(name).font(.headline)
                            Text(versions[name] ?? localized("Checking…")).font(.caption).lineLimit(2)
                        }
                        Spacer()
                        if DependencyManager.names.contains(name) {
                            Button("Install / Update") {
                                selected = name
                                consent = true
                            }
                        }
                        Button("Remove") {
                            do {
                                try manager.remove(name)
                                Task { await refresh() }
                            } catch { status = error.localizedDescription }
                        }
                    }
                }
                Divider()
                Text("Verified download").font(.headline)
                Text(
                    "FFmpeg and FFprobe use architecture-specific builds from ffmpeg.martin-riedl.de, verified against the publisher’s SHA-256. Custom verified downloads can be installed below."
                ).font(.caption)
                Picker("Tool", selection: $selected) {
                    ForEach(DependencyManager.names, id: \.self) { Text($0).tag($0) }
                }
                TextField("HTTPS download URL", text: $downloadURL)
                TextField("SHA-256 (64 hexadecimal characters)", text: $checksum)
                HStack {
                    Button("Install Verified Download") {
                        guard let url = URL(string: downloadURL) else { return }
                        perform { try await manager.install(name: selected, url: url, sha256: checksum) }
                    }
                    Button("Check Versions") { Task { await refresh() } }
                }
                Text(manager.paths.directory.path).font(.caption).textSelection(.enabled)
                if busy { ProgressView() }
                Text(status).font(.caption).textSelection(.enabled)
            }.padding(24).disabled(busy)
        }.safeAreaInset(edge: .bottom) {
            if busy {
                HStack {
                    Spacer()
                    Button("Cancel") { installTask?.cancel() }
                }.padding()
            }
        }.task { await refresh() }.onDisappear { installTask?.cancel() }
            .confirmationDialog("Install \(selected)?", isPresented: $consent) {
                Button("Install") { perform { try await manager.installOfficial(selected) } }
            } message: {
                Text(
                    String(
                        format: localized("Source: %@\nPurpose: %@\nLocation: %@"),
                        selected == "deno"
                            ? "https://github.com/denoland/deno"
                            : selected == "yt-dlp"
                                ? "https://github.com/yt-dlp/yt-dlp" : "https://ffmpeg.martin-riedl.de",
                        localized(
                            selected == "deno"
                                ? "YouTube JavaScript support"
                                : selected == "yt-dlp"
                                    ? "Video analysis and authorized audio downloads"
                                    : selected == "ffprobe"
                                        ? "Audio inspection and export verification"
                                        : "Audio splitting, encoding and metadata"),
                        manager.paths.directory.path))
            }
    }
    func refresh() async {
        for name in DependencyManager.names { versions[name] = await manager.version(name) }
    }
    func perform(_ action: @escaping () async throws -> Void) {
        busy = true
        status = localized("Downloading and verifying…")
        installTask = Task {
            do {
                try await action()
                status = localized("Installed")
            } catch is CancellationError { status = localized("Cancelled") } catch {
                status = error.localizedDescription
            }
            await refresh()
            busy = false
            installTask = nil
        }
    }
}
