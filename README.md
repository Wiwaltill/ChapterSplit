# ChapterSplit

Native SwiftUI macOS application for turning chapter markers and a local or authorized YouTube audio source into tagged album tracks. Minimum macOS 14; Universal application for Apple Silicon and Intel. No Homebrew, Google API key, administrator privileges or terminal knowledge are needed to use the app.

## Start

Open `ChapterSplit.xcodeproj` in Xcode and run the ChapterSplit scheme. A locally built application is available under `dist/ChapterSplit.app` after running the release build script. See [build instructions](docs/BUILD.md) and [release/signing instructions](docs/RELEASE.md).

On first launch, install the four helper tools in the setup sheet. Their purpose, source, versions and installation location are displayed. Downloads are SHA-256 verified before execution. They can be updated, reinstalled or removed in Settings → Tools. See [sources, integrity and licenses](docs/DEPENDENCIES.md) and [third-party notices](THIRD_PARTY_NOTICES.md).

1. Paste a YouTube link and select **Analyze Video**, or import a timestamp list for fully offline work.
2. Enter **Album** and **Artist**. Check the editable track table; composers are separate from artists. Press Return after editing a time.
3. Choose a local audio file, or explicitly download audio you are authorized to use.
4. Review the cover, filename preview, format and output folder, then export. Keep the stream-copy option enabled to avoid re-encoding compatible audio; disable it for precise cuts.

YouTube analysis retrieves JSON metadata and thumbnails only. It never implicitly downloads audio or video. The live example supplied in the specification was analyzed successfully: 15 chapters, duration 7,358 seconds. Mandatory tests use local fixtures and synthetic audio instead of relying on that video.

## Included

- Normalized YouTube, Music, short and timestamp links; structured chapters and description timestamp parsing, conflict review and thumbnail fallback.
- Last spaced hyphen/en dash/em dash title–composer separation; four parsing modes, original text and Unicode preservation.
- Editable table, multiselection, enable/disable, duplicate, merge adjacent selections, split at a time, copy/paste timestamp lists, undo/redo, automatic boundaries and CSV export.
- Local MP3/WAV/M4A/AAC/FLAC/AIFF/Opus audio via FFprobe/FFmpeg; local AVPlayer preview; explicit cancellable downloads with yt-dlp progress text.
- MP3, M4A, FLAC, WAV and AIFF export, global timestamp offset, stream copy when compatible and single-pass precise encoding.
- ID3v2.3 by default, optional v2.4, album artist fallback, composers, disc/track totals and square embedded covers. Exported MP3/M4A/FLAC metadata and covers are verified with FFprobe.
- Local sRGB JPG covers from 600 to 3000 pixels; crop/position/zoom, fit with background color, blur background, image drop, custom JPG/PNG/HEIC import and JPG saving.
- Filename placeholders, sanitized paths, live preview, artist/album folders and skip/rename/confirmed overwrite policies. Original audio is protected even when overwrite is selected.
- JSON `.chaptersplit` documents including source image, cover settings and editable state; recent documents and debounced recovery; native preferences, light/dark appearance and German/English resources.
- Original app icon, unit and integration tests, macOS CI, Universal ZIP and DMG scripts.

## Development and verification

```sh
python3 scripts/fetch-test-tools.py
swift test
scripts/build-release.sh
```

Tests exercise all five export formats with real synthetic audio, Unicode tags, cover dimensions, ID3 versions, frame-based MP3 copies, source preservation, file collisions, corrupt input and process cancellation. A separate opt-in network test validates actual helper installation, corruption detection and metadata/cover retrieval; it never downloads audio:

```sh
CHAPTERSPLIT_NETWORK_TESTS=1 swift test --filter NetworkTests
```

See [architecture and behavior](docs/ARCHITECTURE.md) and [validation record](docs/VALIDATION.md). The optional AI expansion provider is only an extension protocol; there is no remote AI function or hidden image upload.

## Practical limits

- The generated release is a development build with an ad-hoc signature, not a Developer ID signed/notarized public release. Credentials are not required for local builds.
- Intel is cross-compiled; runtime verification on real Intel hardware is still required. Downloaded helpers use the Mac's native architecture and have their own minimum-system and distribution constraints.
- MP3 stream-copy boundaries are frame-based and may differ slightly from exact requested times. Lossy input cannot become higher quality through re-encoding.
- WAV/AIFF metadata compatibility is limited and embedded cover export is offered for MP3/M4A/FLAC. Player-specific display should be checked before release.
- Audio preview uses AVPlayer and its supported codecs; some files supported for FFmpeg export (for example particular Opus containers) may not preview in AVPlayer.
- Project paths are local references. If audio or folders move, select them again; downloaded sources are cached locally and are not embedded in project files. Clear Cache removes those downloaded files.
- Default helper installation requires network access and available upstream builds. No DRM, paywall or access-control bypass is implemented.

Application code is [MIT licensed](LICENSE). Downloaded helpers have independent licenses.
