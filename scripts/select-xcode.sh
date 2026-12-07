#!/bin/bash
# На раннере GitHub выбирает самый новый Xcode и переключает xcode-select.
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "select-xcode: не macOS, шаг пропущен."
  exit 0
fi

shopt -s nullglob
apps=(/Applications/Xcode*.app)
if [[ ${#apps[@]} -eq 0 ]]; then
  echo "Xcode.app не найден, остаётся $(xcode-select -p)"
else
  selected="$(printf '%s\n' "${apps[@]}" | sort | tail -1)"
  sudo xcode-select -s "$selected/Contents/Developer"
  echo "DEVELOPER_DIR=$(xcode-select -p)"
fi
swift --version
