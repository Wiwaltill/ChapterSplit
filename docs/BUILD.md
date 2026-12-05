# Build and test

Requirements: macOS 14+, Xcode 16+ with Swift 6, command-line tools selected. No Swift package dependencies and no Homebrew requirement.

Open `ChapterSplit.xcodeproj`, select ChapterSplit / My Mac and run. The checked-in project is complete; `scripts/generate-project.py` only regenerates it when source files are added. To build without an Apple account, set Code Signing Identity to Sign to Run Locally, or use:

```sh
xcodebuild -project ChapterSplit.xcodeproj -scheme ChapterSplit -configuration Debug -derivedDataPath .build/Xcode CODE_SIGNING_ALLOWED=NO build
swift test
```

The Swift package exposes the core library, executable and XCTest suite. The Xcode project builds the application; run the test suite through SwiftPM. The app resources and document registrations are included in the Xcode app bundle, so use that bundle for normal GUI use rather than `swift run`.

Integration tests create synthetic sine-wave audio in temporary directories. Install test-only executables with `python3 scripts/fetch-test-tools.py`; they are stored under `.build/test-tools`. Alternatively set `CHAPTERSPLIT_TEST_TOOLS` to a directory containing `ffmpeg` and `ffprobe`. Missing tools produce explicit skipped integration tests, never a false pass. Parser, project, process and cover tests remain offline.

```sh
python3 scripts/fetch-test-tools.py
swift test
scripts/build-release.sh
scripts/create-dmg.sh
```

`build-release.sh` creates an arm64+x86_64 app, checks its architectures, gives it an ad-hoc local signature and produces a ZIP under `dist`. The DMG script is optional. Binaries downloaded for tests are not copied into the app. A macOS GitHub Actions runner performs these steps on pushes and pull requests.

In restricted environments, set `CLANG_MODULE_CACHE_PATH` and `SWIFTPM_MODULECACHE_OVERRIDE` to `$PWD/.build/ModuleCache` and pass `--disable-sandbox` to SwiftPM if its nested sandbox cannot operate. This is a build-environment workaround, not a requirement for end users.
