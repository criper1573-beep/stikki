#!/bin/bash
# Неподписанный Stikki.app для macOS 14+.
# Проекта Xcode нет: swift build, затем бандл собирается вручную.
# Подписи нет — ни Developer ID, ни ad-hoc.
# На Маке с Command Line Tools и Xcode-beta (macOS 26, Swift 6.4) скрипт
# сам выбирает Developer directory. xcodebuild не вызывается.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "scripts/build.sh собирает .app только на macOS. Здесь можно прогнать scripts/test.sh — тесты StikkiCore." >&2
  exit 1
fi

choose_developer_dir() {
  if [[ -n "${DEVELOPER_DIR:-}" && -d "${DEVELOPER_DIR}/usr/bin" ]]; then
    echo "Инструменты: DEVELOPER_DIR=$DEVELOPER_DIR"
    return
  fi
  local selected=""
  if command -v xcode-select >/dev/null 2>&1; then
    selected="$(xcode-select -p 2>/dev/null || true)"
  fi
  local beta="/Applications/Xcode-beta.app/Contents/Developer"
  local stable="/Applications/Xcode.app/Contents/Developer"
  if [[ -n "$selected" && "$selected" != *CommandLineTools* && -d "$selected/usr/bin" ]]; then
    export DEVELOPER_DIR="$selected"
  elif [[ -d "$beta/usr/bin" ]]; then
    export DEVELOPER_DIR="$beta"
    echo "xcode-select смотрит не на Xcode (${selected:-нет}). Беру Xcode-beta."
  elif [[ -d "$stable/usr/bin" ]]; then
    export DEVELOPER_DIR="$stable"
  elif [[ -n "$selected" && -d "$selected/usr/bin" ]]; then
    export DEVELOPER_DIR="$selected"
  fi
  if [[ -n "${DEVELOPER_DIR:-}" ]]; then
    echo "Инструменты: $DEVELOPER_DIR"
    export PATH="$DEVELOPER_DIR/usr/bin:$PATH"
  fi
}

choose_developer_dir
export MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-14.0}"

if ! command -v swift >/dev/null 2>&1; then
  echo "Не найден swift. Нужны Command Line Tools или Xcode-beta (/Applications/Xcode-beta.app)." >&2
  exit 1
fi
swift --version

cd "$root/App"
rm -rf .build

build_arch() {
  local triple="$1"
  echo "Сборка $triple"
  if swift build -c release --triple "$triple"; then
    return 0
  fi
  echo "triple $triple не собрался." >&2
  return 1
}

arm_ok=0
x64_ok=0
if build_arch arm64-apple-macosx14.0; then
  arm_ok=1
fi
if build_arch x86_64-apple-macosx14.0; then
  x64_ok=1
fi

if [[ "$arm_ok" -eq 0 ]]; then
  echo "Пробую swift build -c release --arch arm64 без явного triple."
  if swift build -c release --arch arm64; then
    arm_ok=1
  fi
fi

find_bin() {
  find .build -type f -name Stikki -path "*${1}*" ! -path '*.dSYM/*' -print -quit
}

arm=""
x64=""
if [[ "$arm_ok" -eq 1 ]]; then
  arm="$(find_bin arm64)"
  if [[ -z "$arm" ]]; then
    arm="$(find .build -type f -name Stikki -path '*release*' ! -path '*.dSYM/*' -print -quit)"
  fi
fi
if [[ "$x64_ok" -eq 1 ]]; then
  x64="$(find_bin x86_64)"
fi

if [[ -z "$arm" && -z "$x64" ]]; then
  echo "Бинарник Stikki не найден в App/.build." >&2
  exit 1
fi

app="$root/dist/Stikki.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
if [[ -n "$arm" && -n "$x64" ]]; then
  lipo -create "$arm" "$x64" -output "$app/Contents/MacOS/Stikki"
  echo "Universal: arm64 + x86_64"
elif [[ -n "$arm" ]]; then
  cp "$arm" "$app/Contents/MacOS/Stikki"
  echo "Только arm64. Для сегодняшнего Мака этого достаточно."
else
  cp "$x64" "$app/Contents/MacOS/Stikki"
  echo "Только x86_64."
fi
chmod +x "$app/Contents/MacOS/Stikki"
cp "$root/App/Support/Info.plist" "$app/Contents/Info.plist"
cp "$root/App/Sources/Stikki/Resources/Dot.riv" "$app/Contents/Resources/Dot.riv"

bundle="$(find .build -type d -name 'Stikki_Stikki.bundle' ! -path '*.dSYM/*' -print -quit)"
if [[ -n "$bundle" ]]; then
  cp -R "$bundle" "$app/Contents/Resources/"
fi

echo "Собрано без подписи: $app"
echo "xcodebuild не использовался. Первый запуск: контекстное меню → Открыть."
