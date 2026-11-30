#!/usr/bin/env bash
# Draws the menu bar panel and each Settings section to PNG files with stand-in tweaks,
# without opening a window, taking focus, or starting a tweak.
#
#   scripts/render-previews.sh            # into build/renders
#   scripts/render-previews.sh <folder>   # somewhere else
#
# It builds the app with scripts/bundle.sh, which stamps the real SDK so SwiftUI draws with
# the current look, then runs the bundle's binary with --render-previews. That path sets the
# activation policy to prohibited and never orders a window front. See AGENTS.md.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="${1:-build/renders}"
./scripts/bundle.sh >/dev/null
rm -rf "$OUT"
build/mac-simplifying-tweaks.app/Contents/MacOS/mac-simplifying-tweaks --render-previews "$OUT"
