#!/bin/bash
# Прогоняет XCTest пакета StikkiCore. AppKit здесь не нужен.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
if [[ -x "${HOME}/swift/usr/bin/swift" ]]; then
  export PATH="${HOME}/swift/usr/bin:${PATH}"
fi
cd "$root/StikkiCore"
swift test
