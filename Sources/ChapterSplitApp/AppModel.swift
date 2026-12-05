import AVFoundation
import AppKit
import SwiftUI
import UniformTypeIdentifiers

#if canImport(ChapterSplitCore)
    import ChapterSplitCore
#endif
@MainActor final class AppModel: ObservableObject {
    @Published var project = Project()
    @Published var status = localized("Ready")
    @Published var error: String?
    @Published var busy = false
    @Published var completed = 0
    @Published var total = 0
    @Published var trackProgress = 0.0
    @Published var elapsed = 0.0
    var started: Date?
    @Published var duration = 0.0
    @Published var showCover = false
    @Published var showImport = false
    @Published var importText = ""
    @Published var parsingMode: ParsingMode = .automatic
    @Published var selected: Set<UUID> = []
    init() {
        Preferences.register()
        project = Preferences.project()
        parsingMode =
            ParsingMode(rawValue: Preferences.store.string(forKey: "parsingMode") ?? "automatic")
            ?? .automatic
        if Preferences.store.bool(forKey: "restoreProject"),
            let recovered = try? Project.open(Preferences.recoveryURL)
        {
            project = recovered
            originalCover = recovered.coverSource ?? recovered.cover
            duration =
                recovered.audioDuration ?? recovered.video?.duration
                ?? ((recovered.tracks.map(\.end).max() ?? 0) + recovered.settings.offset)
            parsingMode = ParsingMode(rawValue: recovered.parsingMode) ?? .automatic
            status = localized("Project restored")
        }
    }
    func newProject() {
        guard !busy else { return }
        checkpoint()
        project = Preferences.project()
        parsingMode = ParsingMode(rawValue: project.parsingMode) ?? .automatic
        projectURL = nil
        originalCover = nil
        duration = 0
        selected.removeAll()
        status = localized("Ready")
    }
    func recoverLater() {
        recoveryTask?.cancel()
        let snapshot = project
        recoveryTask = Task {
            do {
                try await Task.sleep(nanoseconds: 600_000_000)
                guard Preferences.store.bool(forKey: "restoreProject") else { return }
                try FileManager.default.createDirectory(
                    at: Preferences.recoveryURL.deletingLastPathComponent(), withIntermediateDirectories: true
                )
                try snapshot.save(to: Preferences.recoveryURL)
            } catch {}
        }
    }
    var recoveryTask: Task<Void, Never>?
    var originalCover: Data?
    var task: Task<Void, Never>?
    var retryOperation: (@MainActor () async throws -> Void)?
    var projectURL: URL?
    var isHistoryChange = false
    var undo: [Project] = [], redo: [Project] = []
    var player: AVPlayer?
    let tools = ToolPaths()
    func checkpoint() {
        undo.append(project)
        if undo.count > 50 { undo.removeFirst() }
        redo.removeAll()
    }
    func undoEdit() {
        guard let p = undo.popLast() else { return }
        redo.append(project)
        isHistoryChange = true
        project = p
    }
    func redoEdit() {
        guard let p = redo.popLast() else { return }
        undo.append(project)
        isHistoryChange = true
        project = p
    }
    func run(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        retryOperation = operation
        busy = true
        error = nil
        completed = 0
        total = 0
        started = Date()
        trackProgress = 0
        task = Task {
            do { try await operation() } catch is CancellationError { status = localized("Cancelled") } catch
            {
                self.error = error.localizedDescription
                status = localized("Failed")
            }
            busy = false
            task = nil
        }
    }
    func analyze() {
        run { [self] in
            status = localized("Loading video metadata…")
            let video = try await YouTubeMetadataService(tools: tools).analyze(
                project.youtubeURL, mode: parsingMode)
            checkpoint()
            project.video = video
            project.youtubeURL = try YouTubeURL.normalize(project.youtubeURL).absoluteString
            project.tracks = video.chapters
            project.timestampText = video.description
            if duration == 0 { duration = video.duration }
            if project.album.title.isEmpty { project.album.title = video.title }
            status = String(format: localized("%d chapters found"), video.chapters.count)
            project.cover = nil
            project.coverSource = nil
            originalCover = nil
            var loadedCover = false
            let candidates = (video.thumbnailURLs ?? []) + [video.thumbnail].compactMap { $0 }
            for string in candidates {
                guard let url = URL(string: string), url.scheme == "https" else { continue }
                status = localized("Loading cover…")
                do {
                    let (data, response) = try await URLSession.shared.data(from: url)
                    guard (response as? HTTPURLResponse)?.statusCode == 200 else { continue }
                    let cover = try CoverService.render(
                        data, size: project.coverConfiguration.size,
                        mode: CoverService.Mode(rawValue: project.coverConfiguration.mode) ?? .crop,
                        quality: project.coverConfiguration.quality)
                    originalCover = data
                    project.coverSource = data
                    project.cover = cover
                    loadedCover = true
                    break
                } catch is CancellationError { throw CancellationError() } catch { continue }
            }
            status =
                String(format: localized("%d chapters found"), video.chapters.count)
                + (loadedCover ? "" : " · " + localized("Thumbnail unavailable; choose your own cover"))
        }
    }
    func chooseAudio() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes =
            [.audio]
            + ["mp3", "wav", "m4a", "aac", "flac", "aiff", "aif", "opus", "ogg"].compactMap {
                UTType(filenameExtension: $0)
            }
        if panel.runModal() == .OK, let url = panel.url { loadAudio(url) }
    }
    func loadAudio(_ url: URL) {
        run { [self] in
            status = localized("Inspecting audio…")
            let info = try await AudioProcessingService(tools: tools).probe(url)
            guard info.duration > 0 else { throw AppError.message("Audio has no valid duration") }
            checkpoint()
            project.audioPath = url.path
            project.audioDuration = info.duration
            duration = info.duration
            if !project.tracks.isEmpty {
                project.tracks[project.tracks.count - 1].end = max(0, duration - project.settings.offset)
            }
            status = localized("Audio ready")
            if let video = project.video, abs(video.duration - duration) > 2 {
                status = String(
                    format: localized("Warning: audio and video durations differ by %d seconds"),
                    Int(abs(video.duration - duration)))
            }
        }
    }
    func download() {
        run { [self] in
            let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("ChapterSplit/\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            do {
                let url = try await YouTubeMetadataService(tools: tools).download(
                    project.youtubeURL, directory: folder
                ) { [weak self] line in Task { @MainActor in self?.status = line } }
                let info = try await AudioProcessingService(tools: tools).probe(url)
                checkpoint()
                project.audioPath = url.path
                project.audioDuration = info.duration
                duration = info.duration
                if !project.tracks.isEmpty {
                    project.tracks[project.tracks.count - 1].end = max(0, duration - project.settings.offset)
                }
                status = localized("Audio ready")
            } catch {
                try? FileManager.default.removeItem(at: folder)
                throw error
            }
        }
    }
    func chooseOutput() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        if panel.runModal() == .OK { project.outputPath = panel.url?.path }
    }
    func chooseCover() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.jpeg, .png, .heic]
        if panel.runModal() == .OK, let url = panel.url { loadCover(url) }
    }
    func loadCover(_ url: URL) {
        do {
            let data = try Data(contentsOf: url)
            checkpoint()
            originalCover = data
            project.coverSource = data
            project.cover = try CoverService.render(
                data, size: project.coverConfiguration.size,
                mode: CoverService.Mode(rawValue: project.coverConfiguration.mode) ?? .crop,
                quality: project.coverConfiguration.quality)
        } catch { self.error = error.localizedDescription }
    }
    func export() {
        let snapshot = project
        run { [self] in
            status = localized("Exporting…")
            let folder = try await AudioProcessingService(tools: tools).export(
                snapshot,
                onTrackProgress: { [weak self] value in
                    Task { @MainActor in
                        self?.trackProgress = value
                        self?.elapsed = Date().timeIntervalSince(self?.started ?? Date())
                    }
                }
            ) { [weak self] done, count, title in
                Task { @MainActor in
                    self?.trackProgress = 0
                    self?.completed = done
                    self?.total = count
                    self?.status = String(format: localized("%d/%d · %@"), done, count, title)
                }
            }
            status = localized("Export complete")
            if UserDefaults.standard.bool(forKey: "openAfterExport") { NSWorkspace.shared.open(folder) }
        }
    }
    func save(asNew: Bool = false) {
        if projectURL == nil || asNew {
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "Project.chaptersplit"
            if panel.runModal() != .OK { return }
            projectURL = panel.url
        }
        guard let url = projectURL else { return }
        do {
            try project.save(to: url)
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            status = localized("Project saved")
        } catch { self.error = error.localizedDescription }
    }
    func open() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [UTType(filenameExtension: "chaptersplit") ?? .json]
        if p.runModal() == .OK, let url = p.url { open(url) }
    }
    func open(_ url: URL) {
        do {
            let p = try Project.open(url)
            checkpoint()
            project = p
            projectURL = url
            originalCover = p.coverSource ?? p.cover
            duration =
                p.audioDuration ?? p.video?.duration ?? ((p.tracks.map(\.end).max() ?? 0) + p.settings.offset)
            parsingMode = ParsingMode(rawValue: p.parsingMode) ?? .automatic
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            status = localized("Project opened")
        } catch { self.error = error.localizedDescription }
    }
    func importTracks() {
        checkpoint()
        project.timestampText = importText
        project.tracks = ChapterParser.parse(importText, duration: duration, mode: parsingMode)
        showImport = false
    }
    func reparse() {
        checkpoint()
        for i in project.tracks.indices {
            let t = project.tracks[i]
            let parsed = ChapterParser.parse(t.original, duration: t.end, mode: parsingMode).first
            let labels = ChapterParser.metadata(t.original.isEmpty ? t.title : t.original, mode: parsingMode)
            project.tracks[i].title = parsed?.title ?? labels.0
            project.tracks[i].composer = parsed?.composer ?? labels.1
        }
    }
    func addTrack() {
        checkpoint()
        let start = project.tracks.last?.end ?? 0
        project.tracks.append(
            Track(start: start, end: max(duration, start + 60), title: "Track \(project.tracks.count + 1)"))
    }
    func removeTracks() {
        checkpoint()
        project.tracks.removeAll { selected.contains($0.id) }
        selected.removeAll()
    }
    func duplicate() {
        checkpoint()
        let copies = project.tracks.filter { selected.contains($0.id) }.map { t -> Track in
            var t = t
            t.id = UUID()
            return t
        }
        project.tracks.append(contentsOf: copies)
    }
    func merge() {
        let indexes = project.tracks.indices.filter { selected.contains(project.tracks[$0].id) }
        guard indexes.count > 1, indexes.last! - indexes.first! + 1 == indexes.count else { return }
        checkpoint()
        project.tracks[indexes[0]].end = project.tracks[indexes.last!].end
        for i in indexes.dropFirst().reversed() { project.tracks.remove(at: i) }
    }
    func split(at seconds: Double) {
        guard let i = project.tracks.firstIndex(where: { selected.contains($0.id) }),
            seconds > project.tracks[i].start, seconds < project.tracks[i].end
        else { return }
        checkpoint()
        var t = project.tracks[i]
        t.id = UUID()
        t.start = seconds
        project.tracks[i].end = seconds
        project.tracks.insert(t, at: i + 1)
    }
    func preview(_ track: Track) {
        guard let path = project.audioPath else { return }
        player = AVPlayer(url: URL(fileURLWithPath: path))
        player?.seek(
            to: CMTime(seconds: max(0, track.start + project.settings.offset), preferredTimescale: 600))
        player?.play()
    }
    func copyTracks() {
        let text = project.tracks.filter { selected.isEmpty || selected.contains($0.id) }.map {
            "\(ChapterParser.time($0.start)) \($0.title)" + ($0.composer.isEmpty ? "" : " - \($0.composer)")
        }.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
    func pasteTracks() {
        guard let text = NSPasteboard.general.string(forType: .string) else { return }
        importText = text
        showImport = true
    }
    func recalculate() {
        checkpoint()
        project.tracks.sort { $0.start < $1.start }
        for i in project.tracks.indices {
            project.tracks[i].end =
                i + 1 < project.tracks.count
                ? project.tracks[i + 1].start : max(0, duration - project.settings.offset)
        }
    }
    var boundaryIssues: [String] {
        ChapterParser.issues(project.tracks, duration: duration, offset: project.settings.offset)
    }
    func csv() {
        let p = NSSavePanel()
        p.nameFieldStringValue = "tracks.csv"
        guard p.runModal() == .OK, let url = p.url else { return }
        func quote(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        let rows = project.tracks.enumerated().map { i, t in
            [
                String(i + 1), ChapterParser.time(t.start), ChapterParser.time(t.end), t.title, t.composer,
                t.artist,
            ].map(quote).joined(separator: ",")
        }
        do {
            try ("Track,Start,End,Title,Composer,Artist\n" + rows.joined(separator: "\n")).write(
                to: url, atomically: true, encoding: .utf8)
        } catch { self.error = error.localizedDescription }
    }
}
