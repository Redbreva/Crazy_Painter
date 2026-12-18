#!/bin/sh
# Runs the Swift tests, building outside iCloud Drive in ~/Developer/Builds/CrazyPainter/.build.
cd "$(dirname "$0")" || exit 1
exec swift test --scratch-path "${CRAZY_PAINTER_BUILD_DIR:-$HOME/Developer/Builds/CrazyPainter}/.build" "$@"
