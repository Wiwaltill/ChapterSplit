#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
test -d dist/ChapterSplit.app
stage=$(mktemp -d "${TMPDIR:-/tmp}/chaptersplit-dmg.XXXXXX")
trap 'rm -rf "$stage"' EXIT
ditto dist/ChapterSplit.app "$stage/ChapterSplit.app"
ln -s /Applications "$stage/Applications"
hdiutil create -volname ChapterSplit -srcfolder "$stage" -ov -format UDZO dist/ChapterSplit.dmg
