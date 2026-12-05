# Helper programs

ChapterSplit never depends on Homebrew, a system PATH, administrator access or shell installation scripts. Open Settings → Tools or the initial setup sheet. All installations are explicit and per user:

`~/Library/Application Support/ChapterSplit/bin/`

| Tool | Purpose | Default distribution |
| --- | --- | --- |
| yt-dlp | JSON video analysis; explicit authorized audio downloads | Official `yt-dlp/yt-dlp` GitHub release, `yt-dlp_macos` universal executable |
| Deno | JavaScript runtime used by yt-dlp for current YouTube support | Official `denoland/deno` GitHub release, native Apple Darwin ZIP |
| FFmpeg | Splitting, encoding and writing metadata/covers | Martin Riedl's macOS release ZIP for arm64 or amd64 |
| FFprobe | Audio duration, codecs and export verification | Same third-party provider and architecture |

Documentation checked on 2026-12-05:

- [yt-dlp README](https://github.com/yt-dlp/yt-dlp#readme), [releases](https://github.com/yt-dlp/yt-dlp/releases) and [external JS runtime / EJS](https://github.com/yt-dlp/yt-dlp/wiki/EJS). Official standalone builds include the EJS component. Deno is passed by absolute path via `--js-runtimes`; fetching metadata uses `--skip-download --dump-single-json --no-playlist`. No Google API key is required.
- [Deno releases](https://github.com/denoland/deno/releases). The architecture-specific runtime is installed beside yt-dlp; no PATH changes are made. Current yt-dlp releases require a compatible recent runtime (at least Deno 2.3.0 at the time checked); the installer obtains the latest official release.
- [FFmpeg command documentation](https://ffmpeg.org/ffmpeg.html), [muxer / ID3 documentation](https://ffmpeg.org/ffmpeg-formats.html), [FFprobe documentation](https://ffmpeg.org/ffprobe.html).
- [Martin Riedl build server and source links](https://ffmpeg.martin-riedl.de/). These are independent third-party builds, not official FFmpeg binaries. The app resolves the architecture's release URL, pins that resolved URL and downloads its `.sha256` file. No PKG installer is executed. Intel availability is dependent on the provider; the provider announces discontinuing Intel release builds starting January 2027. Already installed tools remain usable; custom verified HTTPS downloads are available if the distribution changes.

## Verification and trust

GitHub release asset SHA-256 digests are preferred. yt-dlp's published `SHA2-256SUMS` is a fallback. FFmpeg ZIPs use the publisher's matching checksum; all are verified before extraction/execution. Installation fails closed if a checksum is missing or incorrect. A receipt records source URL, archive hash, installed binary hash and install date. Version checks compare the binary with its receipt before running it, detecting post-install damage. Updates replace binaries after a successful version probe. Failure preserves an existing installation until replacement.

Checksums retrieved over the same HTTPS provider protect against transfer corruption and inconsistent assets; they are not independent publisher authentication. No GPG verification is claimed. GitHub and the FFmpeg provider are trust boundaries. Signature/notarization of downloaded helpers is not guaranteed by ChapterSplit. Custom URLs must use HTTPS and require a 64-digit publisher checksum. Archives must contain the executable at their root and cannot contain absolute or parent traversal entry paths.

The local validation used FFmpeg and FFprobe 9.1 Martin Riedl arm64 builds:

- FFmpeg ZIP SHA-256: `1f66e9a690a7f1c9e60b012379f8869c11818d1797f45b21dbb2f2564ba61ae1`
- FFprobe ZIP SHA-256: `6ef2df5f575042923a28537ab37adf936f28bf3e7b85de23a1447ed447ec1dbd`

These record the tested build, not a forever-current dependency pin. Revalidate upstream versions and licenses for releases. See [third-party notices](../THIRD_PARTY_NOTICES.md).
