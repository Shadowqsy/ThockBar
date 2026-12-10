#!/usr/bin/env bash
# Runs the test suite. With only Command Line Tools installed (no Xcode),
# Swift Testing lives outside SwiftPM's default search paths, so add them.
set -euo pipefail
cd "$(dirname "$0")"
D=/Library/Developer/CommandLineTools/Library/Developer
if [[ "$(xcode-select -p)" == /Library/Developer/CommandLineTools* && -d "$D/Frameworks/Testing.framework" ]]; then
  exec swift test -Xswiftc -F -Xswiftc "$D/Frameworks" -Xlinker -F -Xlinker "$D/Frameworks" \
    -Xlinker -rpath -Xlinker "$D/Frameworks" -Xlinker -rpath -Xlinker "$D/usr/lib" "$@"
fi
exec swift test "$@"
