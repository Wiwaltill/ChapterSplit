# Release

1. Run the entire synthetic-audio test suite with FFmpeg and FFprobe available; check for skipped tests.
2. Build the universal artifact with `scripts/build-release.sh` and inspect `dist/ChapterSplit.app` on Apple Silicon and Intel, in both languages and appearances. Cross-compilation alone does not verify Intel runtime behavior.
3. For public distribution, replace the ad-hoc signature with an Apple Developer ID Application signature using hardened runtime, e.g. `codesign --force --options runtime --timestamp --sign "$DEVELOPER_ID" dist/ChapterSplit.app`. Credentials are intentionally not stored in the repository. No app sandbox is enabled because user-installed subprocesses and arbitrary audio folders are required.
4. Verify with `codesign --verify --deep --strict --verbose=2 dist/ChapterSplit.app`. Recreate the ZIP with `ditto`, submit using `xcrun notarytool submit ... --keychain-profile ... --wait`, then staple with `xcrun stapler staple dist/ChapterSplit.app`. Keep the notarization log.
5. Rebuild the ZIP and optional DMG after stapling. Sign/notarize the DMG as appropriate and verify Gatekeeper assessment on a clean machine.
6. Publish only after reviewing helper source licenses and supported minimum systems. GitHub CI uploads an unsigned/ad-hoc development artifact; it does not pretend to publish a notarized release.

An ad-hoc or unsigned local build can be developed without Apple credentials. It has no verified developer identity, and a downloaded artifact may be blocked by Gatekeeper. Do not instruct users to disable Gatekeeper globally. A signed/notarized public build is a separate release step requiring the maintainer's credentials.

Helper programs are installed after consent into Application Support. Each executable has independent signing and licensing properties; app notarization does not vouch for later downloads. Check helper provider availability before a release. No remote installation shell scripts, sudo or PATH modification are used.
