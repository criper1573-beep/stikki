#!/bin/bash
# Stikki.app для macOS 14+.
# Проекта Xcode нет: swift build, затем бандл собирается вручную.
# Подпись ad-hoc (`codesign -s -`), без нотаризации.
# На Маке скрипт сам выбирает Developer directory. xcodebuild не вызывается.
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

embed_rive() {
  local dest="$app/Contents/Frameworks"
  mkdir -p "$dest"
  local -a found=()
  while IFS= read -r path; do
    found+=("$path")
  done < <(find .build -type d -name 'RiveRuntime.framework' ! -path '*.dSYM/*' ! -path '*/Versions/*')
  if [[ "${#found[@]}" -eq 0 ]]; then
    echo "RiveRuntime.framework не найден в App/.build." >&2
    exit 1
  fi
  local base="${found[0]}"
  rm -rf "$dest/RiveRuntime.framework"
  cp -R "$base" "$dest/RiveRuntime.framework"
  local bin=""
  if [[ -f "$dest/RiveRuntime.framework/Versions/A/RiveRuntime" ]]; then
    bin="$dest/RiveRuntime.framework/Versions/A/RiveRuntime"
  else
    bin="$(find "$dest/RiveRuntime.framework" -type f -name RiveRuntime ! -path '*.dSYM/*' -print -quit)"
  fi
  if [[ -z "$bin" ]]; then
    echo "Внутри RiveRuntime.framework нет бинарника." >&2
    exit 1
  fi
  local slices=()
  local fw
  for fw in "${found[@]}"; do
    local slice=""
    if [[ -f "$fw/Versions/A/RiveRuntime" ]]; then
      slice="$fw/Versions/A/RiveRuntime"
    else
      slice="$(find "$fw" -type f -name RiveRuntime ! -path '*.dSYM/*' -print -quit)"
    fi
    if [[ -n "$slice" ]]; then
      slices+=("$slice")
    fi
  done
  if [[ "${#slices[@]}" -ge 2 ]]; then
    if lipo -create "${slices[@]}" -output "$bin"; then
      echo "RiveRuntime.framework: universal"
    else
      echo "RiveRuntime.framework: срезы не склеились, остаётся первый." >&2
      cp "${slices[0]}" "$bin"
    fi
  else
    echo "RiveRuntime.framework: один срез"
  fi
  if ! otool -l "$app/Contents/MacOS/Stikki" | grep -A2 LC_RPATH | grep -q '@executable_path/../Frameworks'; then
    install_name_tool -add_rpath @executable_path/../Frameworks "$app/Contents/MacOS/Stikki"
  fi
}

embed_rive
cp "$root/App/Support/Info.plist" "$app/Contents/Info.plist"
cp "$root/App/Sources/Stikki/Resources/Dot.riv" "$app/Contents/Resources/Dot.riv"
cp -R "$root/Packs" "$app/Contents/Resources/Packs"
rm -f "$app/Contents/Resources/Packs/starter/README_layers.md"
if [[ -d "$root/App/Support/ru.lproj" ]]; then
  cp -R "$root/App/Support/ru.lproj" "$app/Contents/Resources/ru.lproj"
fi
if [[ -d "$root/App/Support/en.lproj" ]]; then
  cp -R "$root/App/Support/en.lproj" "$app/Contents/Resources/en.lproj"
fi
if [[ -f "$root/App/Support/Stikki.icns" ]]; then
  cp "$root/App/Support/Stikki.icns" "$app/Contents/Resources/Stikki.icns"
fi

bundle="$(find .build -type d -name 'Stikki_Stikki.bundle' ! -path '*.dSYM/*' -print -quit)"
if [[ -n "$bundle" ]]; then
  cp -R "$bundle" "$app/Contents/Resources/"
fi

fw="$app/Contents/Frameworks/RiveRuntime.framework"
while IFS= read -r file; do
  if file "$file" | grep -q 'Mach-O'; then
    codesign -s - --force "$file"
  fi
done < <(find "$fw" -type f -print | awk '{ print length, $0 }' | sort -nr | cut -d' ' -f2-)
codesign -s - --force "$fw"
codesign -s - --force "$app"
echo "Собрано и подписано ad-hoc: $app"
echo "xcodebuild не использовался. Первый запуск: контекстное меню → Открыть."
