#!/bin/sh
# Runs `swift test`; with only Command Line Tools installed, Swift Testing needs explicit paths.
set -e
cd "$(dirname "$0")/.."
DEV=/Library/Developer/CommandLineTools/Library/Developer
if xcode-select -p | grep -q CommandLineTools; then
  exec swift test -Xswiftc -F$DEV/Frameworks -Xlinker -F$DEV/Frameworks \
    -Xlinker -rpath -Xlinker $DEV/Frameworks -Xlinker -rpath -Xlinker $DEV/usr/lib "$@"
fi
exec swift test "$@"
