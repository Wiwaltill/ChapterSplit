# Validation record — 2026-12-05

Executed locally on Apple Silicon, macOS 15.7.7 (24G720), Xcode 26.3 (17C529), Swift 6.2.4. Deployment target is macOS 14.

## Automated checks

`CHAPTERSPLIT_NETWORK_TESTS=1 swift test --disable-sandbox` completed successfully: **20 tests, zero failures, zero skips** (38.8 seconds). The live-network opt-in was explicitly enabled for this local run. Normal CI leaves that one test skipped and runs the remaining 19 independently of YouTube.

Coverage includes URL normalization/rejection, time formats and malformed markers, the supplied 15-track fixture, structured metadata decoding, final-delimiter Unicode title/composer parsing, invalid/overlapping boundaries, UTF-8 filename limits/templates, project round-trip, cover sizes/modes and damaged image rejection.

Real FFmpeg integration tests generate sine-wave audio and export multiple tracks in MP3, M4A, FLAC, WAV and AIFF. They inspect durations, Unicode title/composer/artist/album tags, album artist, genre, track/disc totals and embedded 600×600 covers where supported. They verify MP3 ID3v2.3/v2.4 headers, MP3 stream copy, rename/skip/overwrite behavior, preservation of original audio, refusal to overwrite the source, corrupt-source errors and cancellation cleanup.

Process tests cover large pipe output, nonzero exits, ordinary termination and group-wide forced termination of a synthetic child that ignores SIGTERM. Simple termination completed in approximately 0.1 seconds; the force-kill fallback completed in approximately 2.2 seconds.

The opt-in network test installed and updated all four helpers through the application's real dependency manager, verified receipts, detected a deliberately modified Deno binary without executing it, reinstalled it, and analyzed the example video's metadata and thumbnail. It did **not** download audio or video.

Validated live metadata: video `N3bs3hQ3j5U`, channel ARD Klassik, 15 chapters, duration 7,358 seconds, publication date 2024-04-07. Mandatory tests retain local fixtures rather than depending on this video.

Tested helper releases: yt-dlp 2026.11.23, Deno 2.9.8, FFmpeg/FFprobe 9.1 Martin Riedl arm64 builds. Checksums and provider details are recorded in DEPENDENCIES.md and local installation receipts.

## Build and artifact checks

- SwiftPM executable/core/test compilation succeeded.
- Xcode Release build succeeded with both `arm64` and `x86_64` slices; verified with `lipo`.
- App includes `AppIcon.icns`, asset catalog and German/English localization folders.
- `codesign --verify --deep --strict` succeeded for the local ad-hoc signature.
- The GUI app stayed running during a three-second startup smoke check outside the restricted build sandbox, then was terminated by the check. This is a startup check, not visual layout or interactive end-to-end testing.
- Universal ZIP and compressed DMG were generated locally. `hdiutil verify` checked the DMG checksum.
- Python scripts, shell syntax and plist/string resources passed syntax/format validation.

Artifacts are generated under `dist/` and are intentionally ignored by Git. Local logs and downloaded test tools remain under `.build/` and are also ignored.

## Still requiring release review

No claim is made of runtime testing on Intel hardware or macOS 14, visual UI inspection, VoiceOver audit, Apple Music/Finder/VLC display checks, Developer ID signing or Apple notarization. The GitHub Actions workflow is configured but has not been run on GitHub in this session. No public release was published and no repository changes were committed.
