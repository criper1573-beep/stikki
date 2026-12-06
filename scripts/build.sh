#!/bin/bash
# Собирает неподписанный universal Stikki.app (arm64 + x86_64, macOS 14).
# Подписи нет: ни Developer ID, ни ad-hoc. На Linux скрипт сразу выходит.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "scripts/build.sh собирает .app только на macOS. Здесь можно прогнать scripts/test.sh — тесты StikkiCore." >&2
  exit 1
fi

export MACOSX_DEPLOYMENT_TARGET=14.0
cd "$root/App"

swift build -c release --triple arm64-apple-macosx14.0
swift build -c release --triple x86_64-apple-macosx14.0

find_bin() {
  find .build -type f -name Stikki -path "*${1}*" ! -path '*.dSYM/*' -print -quit
}

arm="$(find_bin arm64)"
x64="$(find_bin x86_64)"
if [[ -z "$arm" || -z "$x64" ]]; then
  echo "Не нашёл release-бинарники arm64 и x86_64 в App/.build." >&2
  exit 1
fi

app="$root/dist/Stikki.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
lipo -create "$arm" "$x64" -output "$app/Contents/MacOS/Stikki"
chmod +x "$app/Contents/MacOS/Stikki"
cp "$root/App/Support/Info.plist" "$app/Contents/Info.plist"
cp "$root/App/Sources/Stikki/Resources/Dot.riv" "$app/Contents/Resources/Dot.riv"

bundle="$(find .build -type d -name 'Stikki_Stikki.bundle' -path '*arm64*' ! -path '*.dSYM/*' -print -quit)"
if [[ -n "$bundle" ]]; then
  cp -R "$bundle" "$app/Contents/Resources/"
fi

echo "Собрано без подписи: $app"
echo "xcodebuild не используется. Первый запуск: контекстное меню → Открыть."
