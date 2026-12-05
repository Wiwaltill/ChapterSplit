import AppKit
import SwiftUI

#if canImport(ChapterSplitCore)
    import ChapterSplitCore
#endif
@main struct ChapterSplitApp: App {
    @StateObject private var model = AppModel()
    @AppStorage("appearance") private var appearance = "system"
    var body: some Scene {
        Window("ChapterSplit", id: "main") {
            MainView(model: model)
                .frame(minWidth: 1050, minHeight: 740)
                .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
                .onOpenURL { model.open($0) }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Project") { model.newProject() }.keyboardShortcut("n").disabled(model.busy)
                Button("Open Project…") { model.open() }.keyboardShortcut("o").disabled(model.busy)
                Button("Save Project") { model.save() }.keyboardShortcut("s").disabled(model.busy)
                Button("Save As…") { model.save(asNew: true) }.keyboardShortcut(
                    "s", modifiers: [.command, .shift]
                ).disabled(model.busy)
            }
            CommandGroup(after: .newItem) {
                Menu("Open Recent") {
                    ForEach(NSDocumentController.shared.recentDocumentURLs, id: \.self) { url in
                        Button(url.lastPathComponent) { model.open(url) }
                    }.disabled(model.busy)
                }
            }
            CommandGroup(replacing: .undoRedo) {
                Button("Undo") { model.undoEdit() }.keyboardShortcut("z").disabled(
                    model.undo.isEmpty || model.busy)
                Button("Redo") { model.redoEdit() }.keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(model.redo.isEmpty || model.busy)
            }
        }
        Settings { SettingsView().disabled(model.busy).frame(width: 720, height: 540) }
    }
}
struct MainView: View {
    @ObservedObject var model: AppModel
    @State private var confirmOverwrite = false
    @State private var rights = false
    @AppStorage("autoBoundaries") private var autoBoundaries = true
    @State private var showSetup = false
    @State private var showHelp = false
    @State private var splitTime = "00:00:00"
    @State private var showDescription = false
    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    source
                    HStack(alignment: .top, spacing: 28) {
                        album
                        cover.frame(width: 170)
                    }
                    Divider()
                    HStack {
                        Text("Tracks").font(.headline)
                        Text("\(model.project.tracks.count)").foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            model.addTrack()
                        } label: {
                            Image(systemName: "plus")
                        }.help("Add Track")
                        Button {
                            model.removeTracks()
                        } label: {
                            Image(systemName: "minus")
                        }.disabled(model.selected.isEmpty).help("Remove selected tracks")
                        Button("Import Timestamps…") {
                            model.importText = model.project.timestampText
                            model.showImport = true
                        }
                        Button("CSV…") { model.csv() }
                    }
                    HStack {
                        Toggle("Automatic boundaries", isOn: $autoBoundaries)
                        Button("Recalculate boundaries") { model.recalculate() }
                        Spacer()
                        if !model.boundaryIssues.isEmpty {
                            Text("Check track boundaries").foregroundStyle(.red).help(
                                model.boundaryIssues.joined(separator: "\n"))
                        }
                    }.font(.caption)
                    trackTable.frame(minHeight: 250, idealHeight: 310)
                    DisclosureGroup("Original description", isExpanded: $showDescription) {
                        ScrollView {
                            Text(model.project.timestampText).textSelection(.enabled).frame(
                                maxWidth: .infinity, alignment: .leading)
                        }.frame(height: 130)
                    }
                    exportSettings
                }.padding(22)
            }.disabled(model.busy)
            Divider()
            HStack {
                if model.busy {
                    if model.total > 0 {
                        VStack {
                            ProgressView(
                                value: Double(model.completed) + model.trackProgress,
                                total: Double(model.total))
                            Text("\(model.completed)/\(model.total) · \(ChapterParser.time(model.elapsed))")
                                .font(.caption2)
                        }.frame(width: 130)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
                Text(model.status).font(.callout).lineLimit(2).textSelection(.enabled)
                Spacer()
                if model.busy {
                    Button("Cancel") { model.task?.cancel() }
                } else {
                    Button("Show in Finder") {
                        if let path = model.project.outputPath {
                            NSWorkspace.shared.open(URL(fileURLWithPath: path))
                        }
                    }.disabled(model.project.outputPath == nil)
                    Button("Export Tracks") {
                        if model.project.settings.existingFiles == .overwrite {
                            confirmOverwrite = true
                        } else {
                            model.export()
                        }
                    }.buttonStyle(.borderedProminent).disabled(
                        model.project.audioPath == nil || model.project.outputPath == nil
                            || model.project.album.title.isEmpty || model.project.album.artist.isEmpty
                            || model.project.tracks.filter(\.enabled).isEmpty || !model.boundaryIssues.isEmpty
                    )
                }
            }.padding(14)
        }
        .onChange(of: model.parsingMode) { _, value in model.project.parsingMode = value.rawValue }
        .onChange(of: model.project) { old, new in
            if old.audioPath != new.audioPath || old.audioDuration != new.audioDuration {
                model.duration = new.audioDuration ?? new.video?.duration ?? 0
            }
            let historyChanged = model.isHistoryChange
            if historyChanged {
                model.isHistoryChange = false
            } else if !model.busy, model.undo.last != old {
                model.undo.append(old)
                if model.undo.count > 50 { model.undo.removeFirst() }
                model.redo.removeAll()
            }
            model.recoverLater()
            if autoBoundaries, old.settings.offset != new.settings.offset, !model.project.tracks.isEmpty {
                model.project.tracks[model.project.tracks.count - 1].end = max(
                    0, model.duration - new.settings.offset)
            }
            if !historyChanged, autoBoundaries, old.tracks.map(\.start) != new.tracks.map(\.start),
                old.tracks.count == new.tracks.count
            {
                model.project.tracks.sort { $0.start < $1.start }
                for i in model.project.tracks.indices {
                    model.project.tracks[i].end =
                        i + 1 < model.project.tracks.count
                        ? model.project.tracks[i + 1].start
                        : max(0, model.duration - model.project.settings.offset)
                }
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Button {
                    model.newProject()
                } label: {
                    Label("New Project", systemImage: "doc.badge.plus")
                }
                Button {
                    model.open()
                } label: {
                    Label("Open Project", systemImage: "folder")
                }
                Button {
                    model.save()
                } label: {
                    Label("Save Project", systemImage: "square.and.arrow.down")
                }.disabled(model.busy)
            }
            ToolbarItem { SettingsLink { Label("Settings", systemImage: "gearshape") } }
            ToolbarItem {
                Button {
                    showHelp = true
                } label: {
                    Label("Help", systemImage: "questionmark.circle")
                }
            }
        }
        .sheet(isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            ErrorView(model: model)
        }
        .sheet(isPresented: $model.showImport) {
            VStack(alignment: .leading) {
                Text("Import Timestamps").font(.headline)
                TextEditor(text: $model.importText).font(.system(.body, design: .monospaced))
                Picker("Parsing mode", selection: $model.parsingMode) {
                    ForEach(ParsingMode.allCases, id: \.self) {
                        Text(LocalizedStringKey($0.rawValue)).tag($0)
                    }
                }
                HStack {
                    Button("Cancel") { model.showImport = false }
                    Spacer()
                    Button("Import") { model.importTracks() }.keyboardShortcut(.defaultAction)
                }
            }.padding(20).frame(width: 680, height: 450)
        }
        .onAppear {
            if !UserDefaults.standard.bool(forKey: "setupDismissed"),
                DependencyManager.names.contains(where: { (try? model.tools.tool($0)) == nil })
            {
                showSetup = true
            }
        }
        .sheet(isPresented: $showSetup) {
            VStack(alignment: .leading) {
                Text("Welcome to ChapterSplit").font(.headline).padding([.top, .horizontal])
                Text(
                    "Install helper tools to analyze YouTube videos and export audio. You can also configure them later in Settings."
                ).padding(.horizontal)
                ToolsView()
                HStack {
                    Spacer()
                    Button("Continue") {
                        UserDefaults.standard.set(true, forKey: "setupDismissed")
                        showSetup = false
                    }.keyboardShortcut(.defaultAction)
                }.padding()
            }.frame(width: 720, height: 620)
        }
        .sheet(isPresented: $showHelp) { HelpView() }
        .sheet(isPresented: $model.showCover) { CoverEditor(model: model) }
        .confirmationDialog("Overwrite existing files?", isPresented: $confirmOverwrite) {
            Button("Overwrite and Export", role: .destructive) { model.export() }
        } message: {
            Text("Existing output files will be replaced. The source audio will always be preserved.")
        }
        .confirmationDialog("Download audio?", isPresented: $rights) {
            Button("I have the rights · Download") { model.download() }
        } message: {
            Text(
                "Only download and process content you are authorized to use. No access restrictions are bypassed."
            )
        }
    }
    var source: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "link").foregroundStyle(.secondary)
                TextField("YouTube URL", text: $model.project.youtubeURL).textFieldStyle(.roundedBorder)
                Button {
                    model.project.youtubeURL = NSPasteboard.general.string(forType: .string) ?? ""
                } label: {
                    Image(systemName: "doc.on.clipboard")
                }.help("Paste URL")
                Button("Analyze Video") { model.analyze() }.disabled(model.project.youtubeURL.isEmpty)
            }
            HStack {
                Picker("Parsing mode", selection: $model.parsingMode) {
                    ForEach(ParsingMode.allCases, id: \.self) {
                        Text(LocalizedStringKey($0.rawValue)).tag($0)
                    }
                }.frame(width: 350)
                Button("Reparse labels") { model.reparse() }.disabled(model.project.tracks.isEmpty)
                Spacer()
            }
            if let video = model.project.video {
                Text(video.title).font(.headline)
                Text(
                    "\(video.channel) · \(ChapterParser.time(video.duration)) · \(video.chapters.count) chapters"
                ).foregroundStyle(.secondary)
                if !(video.warnings ?? []).isEmpty {
                    DisclosureGroup("Chapter conflicts") {
                        ForEach(video.warnings ?? [], id: \.self) { Text($0).font(.caption) }
                        HStack {
                            Button("Use structured chapters") {
                                model.checkpoint()
                                model.project.tracks = video.officialChapters ?? []
                            }
                            Button("Use description timestamps") {
                                model.checkpoint()
                                model.project.tracks = ChapterParser.parse(
                                    video.description, duration: model.duration, mode: model.parsingMode)
                            }
                        }
                    }
                }
            }
        }
    }
    var album: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Album Metadata").font(.headline)
            HStack {
                TextField("Album", text: $model.project.album.title)
                TextField("Artist", text: $model.project.album.artist)
            }
            HStack {
                TextField("Album Artist (defaults to Artist)", text: $model.project.album.albumArtist)
                TextField("Genre", text: $model.project.album.genre)
                TextField("Year", text: $model.project.album.year).frame(width: 70)
            }
            HStack {
                Stepper("Disc \(model.project.album.disc)", value: $model.project.album.disc, in: 1...99)
                Stepper(
                    "Total Discs \(model.project.album.totalDiscs)", value: $model.project.album.totalDiscs,
                    in: 1...99)
                TextField("Comment", text: $model.project.album.comment)
            }
        }.textFieldStyle(.roundedBorder)
    }
    var cover: some View {
        VStack(spacing: 6) {
            Group {
                if let data = model.project.cover, let image = NSImage(data: data) {
                    Image(nsImage: image).resizable().scaledToFit()
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8).fill(.quaternary)
                        Image(systemName: "music.note").font(.largeTitle).foregroundStyle(.secondary)
                    }
                }
            }.frame(width: 120, height: 120).clipShape(RoundedRectangle(cornerRadius: 6))
                .dropDestination(for: URL.self) { urls, _ in
                    guard let url = urls.first else { return false }
                    model.loadCover(url)
                    return true
                }
            HStack {
                Button("Choose…") { model.chooseCover() }
                Button("Edit…") { model.showCover = true }.disabled(model.project.cover == nil)
            }
            if model.project.cover != nil {
                Button("Remove Cover") {
                    model.checkpoint()
                    model.project.cover = nil
                    model.project.coverSource = nil
                    model.originalCover = nil
                }.font(.caption)
            }
        }
    }
    var trackTable: some View {
        Table($model.project.tracks, selection: $model.selected) {
            TableColumn("Use") { $track in Toggle("", isOn: $track.enabled).labelsHidden() }.width(35)
            TableColumn("#") { $track in
                Text("\((model.project.tracks.firstIndex(where: { $0.id == track.id }) ?? 0) + 1)")
                    .monospacedDigit()
            }.width(30)
            TableColumn("Start") { $track in TimeField(value: $track.start) }.width(85)
            TableColumn("End") { $track in TimeField(value: $track.end) }.width(85)
            TableColumn("Duration") { $track in
                Text(ChapterParser.time(track.duration)).foregroundStyle(
                    track.duration > 0 ? Color.secondary : Color.red)
            }.width(80)
            TableColumn("Title") { $track in TextField("Title", text: $track.title) }.width(
                min: 170, ideal: 330)
            TableColumn("Composer") { $track in TextField("Composer", text: $track.composer) }.width(
                min: 140, ideal: 210)
            TableColumn("Artist") { $track in TextField("Artist", text: $track.artist) }.width(
                min: 80, ideal: 120)
            TableColumn("Status") { $track in
                Image(
                    systemName: track.duration <= 0 || track.start < 0 || track.end > model.duration + 0.05
                        ? "exclamationmark.triangle"
                        : track.composer.isEmpty ? "questionmark.circle" : "checkmark.circle"
                ).foregroundStyle(
                    track.duration <= 0 || track.start < 0 || track.end > model.duration + 0.05
                        ? Color.red : Color.secondary
                ).help(track.original)
            }.width(45)
        }
        .contextMenu {
            Button("Copy Tracks") { model.copyTracks() }
            Button("Paste Timestamps…") { model.pasteTracks() }
            Divider()
            Button("Duplicate") { model.duplicate() }
            Button("Merge Selected") { model.merge() }
            Button("Remove") { model.removeTracks() }
            Divider()
            TextField("Split at (HH:MM:SS)", text: $splitTime)
            Button("Split") { if let seconds = ChapterParser.seconds(splitTime) { model.split(at: seconds) } }
            Button("Preview") {
                if let t = model.project.tracks.first(where: { model.selected.contains($0.id) }) {
                    model.preview(t)
                }
            }
            Button("Stop Preview") { model.player?.pause() }
        }
    }
    var exportSettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Audio & Export").font(.headline)
            HStack {
                Button("Choose Audio…") { model.chooseAudio() }
                Text(
                    model.project.audioPath.map { URL(fileURLWithPath: $0).lastPathComponent }
                        ?? localized("No audio selected")
                ).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Button("Download Audio…") { rights = true }.disabled(model.project.youtubeURL.isEmpty)
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first else { return false }
                model.loadAudio(url)
                return true
            }
            HStack {
                Picker("Format", selection: $model.project.settings.format) {
                    ForEach(AudioFormat.allCases, id: \.self) { Text($0.rawValue.uppercased()).tag($0) }
                }.frame(width: 160)
                Picker("Quality", selection: $model.project.settings.quality) {
                    ForEach(["128", "192", "256", "320", "VBR"], id: \.self) {
                        Text($0 == "VBR" ? "VBR" : "\($0) kbit/s").tag($0)
                    }
                }.frame(width: 180)
                Toggle("Stream copy if compatible", isOn: $model.project.settings.streamCopy)
                Picker("ID3", selection: $model.project.settings.id3Version) {
                    Text("2.3").tag(3)
                    Text("2.4").tag(4)
                }.frame(width: 110)
            }
            if model.project.settings.format == .wav || model.project.settings.format == .aiff {
                Text(
                    "WAV and AIFF have limited metadata support. Cover embedding is available for MP3, M4A and FLAC."
                ).font(.caption).foregroundStyle(.secondary)
            }
            Text(
                "Stream copy preserves quality with frame-based cuts. Disable it for precise cuts with re-encoding."
            ).font(.caption).foregroundStyle(.secondary)
            HStack {
                Picker(
                    "Filename scheme",
                    selection: Binding(
                        get: {
                            [
                                "{track} - {title}", "{track} - {artist} - {title}", "{artist} - {title}",
                                "{track} - {title} - {composer}", "{title}",
                            ].contains(model.project.settings.template)
                                ? model.project.settings.template : "custom"
                        }, set: { if $0 != "custom" { model.project.settings.template = $0 } })
                ) {
                    Text("01 - Title").tag("{track} - {title}")
                    Text("01 - Artist - Title").tag("{track} - {artist} - {title}")
                    Text("Artist - Title").tag("{artist} - {title}")
                    Text("01 - Title - Composer").tag("{track} - {title} - {composer}")
                    Text("Title").tag("{title}")
                    Text("Custom").tag("custom")
                }
                Picker("Existing files", selection: $model.project.settings.existingFiles) {
                    Text("Rename").tag(ExistingFilePolicy.rename)
                    Text("Skip").tag(ExistingFilePolicy.skip)
                    Text("Overwrite (confirm before export)").tag(ExistingFilePolicy.overwrite)
                }
            }
            HStack {
                TextField("Filename template", text: $model.project.settings.template)
                Text("Offset (s)")
                TextField("0", value: $model.project.settings.offset, format: .number).frame(width: 80)
                Toggle("Save cover.jpg", isOn: $model.project.settings.saveCover)
            }.textFieldStyle(.roundedBorder)
            if let t = model.project.tracks.first {
                Text(
                    FileNames.render(
                        model.project.settings.template, track: t, number: 1, album: model.project.album)
                        + "." + model.project.settings.format.rawValue
                ).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button("Output Folder…") { model.chooseOutput() }
                Text(model.project.outputPath ?? localized("No folder selected")).foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}
struct TimeField: View {
    @Binding var value: Double
    @State private var text = ""
    @State private var invalid = false
    var body: some View {
        TextField("00:00:00", text: $text).font(.system(.body, design: .monospaced)).foregroundStyle(
            invalid ? Color.red : Color.primary
        ).onAppear {
            text = value < 0 ? "" : ChapterParser.time(value)
            invalid = value < 0
        }.onChange(of: value) { _, v in
            text = v < 0 ? "" : ChapterParser.time(v)
            invalid = v < 0
        }.onSubmit {
            if let seconds = ChapterParser.seconds(text) {
                value = seconds
                invalid = false
            } else {
                invalid = true
            }
        }
    }
}
