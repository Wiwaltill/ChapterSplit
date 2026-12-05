# Architecture

The dependency-free Swift package separates `ChapterSplitCore` from `ChapterSplitApp`. The Xcode target compiles the same sources into a native macOS app. The `canImport` guards allow the app sources to use the core as a SwiftPM module or compile together in Xcode. Project generation is deterministic and requires only Python's standard library.

## Core

- `Models.swift`: value-type Codable/Sendable projects, tracks, album metadata, video metadata, cover and export settings. JSON has an explicit version; unsupported future versions are rejected.
- `Parsing.swift`: independent timestamp parser, time conversion, URL normalization, filename rendering and boundary validation. Duplicate times remain visible as invalid zero-length tracks. Malformed timestamp-like lines remain visible as invalid tracks. Composer splitting selects the final spaced delimiter, preserving internal hyphens and Unicode.
- `ProcessRunner.swift`: central argument-based POSIX spawn with a dedicated process group. Stdout and stderr are drained concurrently off the main actor, exit codes are checked, and cancellation sends group-wide termination followed by a bounded forced kill. No user text is interpreted by a shell.
- `Services.swift`: yt-dlp JSON decoding, chapter merging, explicit audio downloads, FFprobe probing and FFmpeg export. Description text takes precedence for matching start times because it often retains detailed composer labels; differences are retained as warnings and structured alternatives can be selected in the UI.
- `DependencyManager.swift`: per-user helper installation with architecture selection, checksummed HTTPS archives, path validation, version probes, replacement, receipts and installed-binary integrity checks. Providers are isolated from the export service through `ToolPaths`.
- `CoverService.swift`: native bitmap decoding and local Core Graphics/Core Image sRGB rendering. JPEG output is square and does not stretch source content. The original source image and editing configuration are saved separately from the rendered cover.
- `CoverExpansionProvider.swift`: optional future integration boundary, with no configured implementation or uploads.
- `AppLog.swift`: opt-in serial local logs, size bounded and stored with restrictive file permissions.

## App

`AppModel` owns observable project state and main-actor UI operations. Long external operations run through asynchronous services; cancellation belongs to the task. SwiftUI views handle panels, import, editing, local preview, setup, preferences and errors with expandable details. File panels require no shell knowledge. Settings use UserDefaults; app text resources follow the OS language or an explicit language preference after restart.

Projects are atomically saved and include edited tracks, original timestamp text, source metadata, album settings, cover source/configuration/output, local file references and export configuration. Recovery saves are debounced and separate from user-selected documents. The recovery file contains the same potentially personal local paths as an ordinary project and remains on the user's Mac.

## Export guarantees

Only enabled tracks are exported. Album title and artist, finite valid boundaries, overlaps, source duration and configuration are checked before processing. Metadata is never used as shell code. Filenames are sanitized separately from tags and limited by UTF-8 byte length. Rename is the default conflict policy. Overwrite requires UI confirmation and cannot target the resolved source audio path.

Tracks are processed sequentially into a temporary directory. Each is probed for duration and, for MP3/M4A/FLAC, required metadata and square cover presence. A completed file is staged on the destination volume and atomically published; a failure does not expose a partial track. Cancellation removes temporary work but retains already completed files. A subsequent rename export preserves these completed tracks; use skip or explicitly confirmed overwrite as appropriate. This is intentionally a per-track transaction rather than a whole-album rollback.

Stream copy is selected only when source codec and destination format match supported combinations. Otherwise a single encoding pass is used. Quality settings affect re-encoding, not existing MP3 frames. The last track uses the probed source duration, adjusted for global offset. WAV and AIFF have container-specific metadata limits.

## Extension and release work

A public release still requires real-device accessibility/VoiceOver and player-compatibility review, Intel runtime testing, credentials for Developer ID signing/notarization and long-term maintenance of helper provider contracts. The app deliberately has no automatic hidden binary updates, telemetry, credential extraction, DRM bypass or simulated AI cover feature. No Apple account is necessary for source development.
