#!/bin/bash
# Stikki.app для macOS 14+.
# Проекта Xcode нет: swift build, затем бандл собирается вручную.
# Подпись ad-hoc (`codesign -s -`), без нотаризации.
# На Маке скрипт сам выбирает Developer directory. xcodebuild не вызывается.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"

# Печатает путь к только что собранному Stikki.
# Сначала `swift build --show-bin-path` с теми же флагами, затем известные каталоги
# (в том числе App/.build/out/Products/Release у Xcode-beta).
resolve_stikki_bin() {
  local shown=""
  if [[ -n "${STIKKI_SHOW_BIN_PATH_CMD:-}" ]]; then
    shown="$(bash -c "$STIKKI_SHOW_BIN_PATH_CMD" || true)"
  else
    shown="$(swift build -c release "$@" --show-bin-path 2>/dev/null || true)"
  fi
  shown="$(printf '%s\n' "$shown" | awk 'NF { line=$0 } END { print line }')"
  if [[ -n "$shown" ]]; then
    local nested
    for nested in "$shown/Stikki" "$shown/Products/Release/Stikki" "$shown/Products/release/Stikki"; do
      if [[ -f "$nested" ]]; then
        printf '%s\n' "$nested"
        return 0
      fi
    done
  fi

  local triple="" arch="" prev="" arg
  for arg in "$@"; do
    if [[ "$prev" == "--triple" || "$prev" == "--arch" ]]; then
      triple="$arg"
    fi
    case "$arg" in
      *arm64*) arch="arm64" ;;
      *x86_64*) arch="x86_64" ;;
    esac
    prev="$arg"
  done

  local candidates=()
  if [[ -n "$triple" ]]; then
    candidates+=(
      ".build/${triple}/release/Stikki"
      ".build/${triple}/Release/Stikki"
    )
  fi
  if [[ -n "$arch" ]]; then
    candidates+=(
      ".build/${arch}-apple-macosx/release/Stikki"
      ".build/${arch}-apple-macosx/Release/Stikki"
    )
  fi
  candidates+=(
    ".build/out/Products/Release/Stikki"
    ".build/out/Products/release/Stikki"
    ".build/Build/Products/Release/Stikki"
    ".build/Products/Release/Stikki"
    ".build/release/Stikki"
    ".build/Release/Stikki"
  )
  local candidate
  for candidate in "${candidates[@]}"; do
    if [[ -f "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done

  local found=""
  if [[ -d .build ]]; then
    if [[ -n "$arch" ]]; then
      found="$(find .build -type f -name Stikki -path "*${arch}*" ! -path '*.dSYM/*' -print -quit 2>/dev/null || true)"
    fi
    if [[ -z "$found" ]]; then
      found="$(find .build -type f -name Stikki ! -path '*.dSYM/*' -print -quit 2>/dev/null || true)"
    fi
  fi
  if [[ -n "$found" ]]; then
    printf '%s\n' "$found"
    return 0
  fi
  return 1
}

# Дописывает @executable_path/../Frameworks, если его ещё нет. Повторный запуск ничего не меняет.
# Сравнение через [[ ]], без grep -q: при pipefail grep закрывает канал и printf ловит SIGPIPE,
# проверка ошибочно считает, что rpath нет, и install_name_tool падает на повторном пути.
ensure_frameworks_rpath() {
  local bin="$1"
  local otool_bin="${STIKKI_OTOOL:-otool}"
  local install_bin="${STIKKI_INSTALL_NAME_TOOL:-install_name_tool}"
  local dump err
  dump="$("$otool_bin" -l "$bin" 2>/dev/null || true)"
  if [[ "$dump" == *"@executable_path/../Frameworks"* ]]; then
    return 0
  fi
  err="$(mktemp)"
  if ! "$install_bin" -add_rpath @executable_path/../Frameworks "$bin" 2>"$err"; then
    if [[ "$(cat "$err")" == *"would duplicate path"* ]]; then
      rm -f "$err"
      return 0
    fi
    cat "$err" >&2
    rm -f "$err"
    echo "Не удалось прописать rpath @executable_path/../Frameworks в $bin" >&2
    return 1
  fi
  rm -f "$err"
  dump="$("$otool_bin" -l "$bin" 2>/dev/null || true)"
  if [[ "$dump" != *"@executable_path/../Frameworks"* ]]; then
    echo "Не удалось прописать rpath @executable_path/../Frameworks в $bin" >&2
    return 1
  fi
  echo "Добавлен rpath @executable_path/../Frameworks"
}

self_test() {
  local tmp binroot
  tmp="$(mktemp -d)"
  binroot="$tmp/app"
  mkdir -p "$binroot"

  mkdir -p "$binroot/.build/shown" "$binroot/.build/out/Products/Release"
  echo shown > "$binroot/.build/shown/Stikki"
  echo other > "$binroot/.build/out/Products/Release/Stikki"
  (
    cd "$binroot"
    STIKKI_SHOW_BIN_PATH_CMD="printf '%s\n' '$binroot/.build/shown'"
    got="$(resolve_stikki_bin --triple arm64-apple-macosx14.0)"
    [[ "$got" == "$binroot/.build/shown/Stikki" ]]
  ) || { echo "self-test: show-bin-path не выбран" >&2; rm -rf "$tmp"; return 1; }

  rm -rf "$binroot/.build/shown"
  (
    cd "$binroot"
    STIKKI_SHOW_BIN_PATH_CMD="printf '%s\n' '/missing/bin'"
    got="$(resolve_stikki_bin --triple arm64-apple-macosx14.0)"
    [[ "$got" == ".build/out/Products/Release/Stikki" ]]
  ) || { echo "self-test: Products/Release не найден" >&2; rm -rf "$tmp"; return 1; }

  mkdir -p "$binroot/.build/x86_64-apple-macosx/release"
  echo x64 > "$binroot/.build/x86_64-apple-macosx/release/Stikki"
  (
    cd "$binroot"
    STIKKI_SHOW_BIN_PATH_CMD="printf '\n'"
    got="$(resolve_stikki_bin --triple x86_64-apple-macosx14.0)"
    [[ "$got" == ".build/x86_64-apple-macosx/release/Stikki" ]]
  ) || { echo "self-test: срез x86_64 не выбран" >&2; rm -rf "$tmp"; return 1; }

  rm -rf "$binroot/.build"
  mkdir -p "$binroot/.build/arm64-apple-macosx/release/Stikki.dSYM/Contents"
  echo dsym > "$binroot/.build/arm64-apple-macosx/release/Stikki.dSYM/Contents/Stikki"
  (
    cd "$binroot"
    STIKKI_SHOW_BIN_PATH_CMD="printf '\n'"
    if got="$(resolve_stikki_bin --triple arm64-apple-macosx14.0)"; then
      echo "self-test: dSYM принят как бинарник: $got" >&2
      exit 1
    fi
  ) || { rm -rf "$tmp"; return 1; }

  local fakebin="$tmp/Stikki"
  echo bin > "$fakebin"
  local otool_sh="$tmp/otool" install_sh="$tmp/install_name_tool"
  cat > "$otool_sh" <<'EOF'
#!/bin/bash
bin="${@: -1}"
cat "$bin.otool" 2>/dev/null || true
EOF
  cat > "$install_sh" <<'EOF'
#!/bin/bash
bin="${@: -1}"
printf '%s\n' "path ${2}" >> "$bin.otool"
printf '%s\n' "$2" >> "$bin.added"
EOF
  chmod +x "$otool_sh" "$install_sh"
  : > "$fakebin.otool"
  STIKKI_OTOOL="$otool_sh" STIKKI_INSTALL_NAME_TOOL="$install_sh" ensure_frameworks_rpath "$fakebin"
  STIKKI_OTOOL="$otool_sh" STIKKI_INSTALL_NAME_TOOL="$install_sh" ensure_frameworks_rpath "$fakebin"
  local count
  count="$(wc -l < "$fakebin.added" | tr -d ' ')"
  [[ "$count" == "1" ]] || { echo "self-test: rpath добавлен $count раз" >&2; rm -rf "$tmp"; return 1; }
  grep -q '@executable_path/../Frameworks' "$fakebin.otool" || { echo "self-test: rpath не записан" >&2; rm -rf "$tmp"; return 1; }

  local dupbin="$tmp/Dup" dup_install="$tmp/install_dup"
  echo bin > "$dupbin"
  : > "$dupbin.otool"
  cat > "$dup_install" <<'EOF'
#!/bin/bash
echo "error: install_name_tool: would duplicate path, file already has LC_RPATH" >&2
exit 1
EOF
  chmod +x "$dup_install"
  STIKKI_OTOOL="$otool_sh" STIKKI_INSTALL_NAME_TOOL="$dup_install" ensure_frameworks_rpath "$dupbin" \
    || { echo "self-test: повторный rpath не проглочен" >&2; rm -rf "$tmp"; return 1; }

  rm -rf "$tmp"
  echo "self-test: путь бинарника и rpath — ок"
}

if [[ "${1:-}" == "--self-test" ]]; then
  self_test
  exit 0
fi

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
stage="$(mktemp -d "${TMPDIR:-/tmp}/stikki-bins.XXXXXX")"
cleanup() { rm -rf "$stage"; }
trap cleanup EXIT

build_into() {
  local slot="$1"
  shift
  echo "Сборка $*"
  if ! swift build -c release "$@"; then
    echo "Сборка не удалась ($*)." >&2
    return 1
  fi
  local bin=""
  bin="$(resolve_stikki_bin "$@" || true)"
  if [[ -z "$bin" || ! -f "$bin" ]]; then
    echo "Сборка прошла, бинарник Stikki не найден ($*)." >&2
    return 1
  fi
  cp "$bin" "$stage/$slot"
  echo "Бинарник $slot: $bin"
}

arm=""
x64=""
if build_into arm --triple arm64-apple-macosx14.0; then
  arm="$stage/arm"
fi
if build_into x64 --triple x86_64-apple-macosx14.0; then
  x64="$stage/x64"
fi
if [[ -z "$arm" ]]; then
  echo "Пробую swift build -c release --arch arm64 без явного triple."
  if build_into arm --arch arm64; then
    arm="$stage/arm"
  fi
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
  # xcframework also contains iOS and tvOS. Only the macOS slice has Versions/A.
  local base=""
  base="$(find .build -type d -path '*macos*/RiveRuntime.framework' ! -path '*simulator*' ! -path '*.dSYM/*' ! -path '*/Versions/*' -print -quit)"
  if [[ -z "$base" ]]; then
    base="$(find .build -type d -name 'RiveRuntime.framework' -path '*macos*' ! -path '*.dSYM/*' ! -path '*/Versions/*' -print -quit)"
  fi
  if [[ -z "$base" || ! -f "$base/Versions/A/RiveRuntime" ]]; then
    echo "macOS RiveRuntime.framework/Versions/A/RiveRuntime не найден в App/.build." >&2
    find .build -type d -name 'RiveRuntime.framework' ! -path '*/Versions/*' -print >&2 || true
    exit 1
  fi
  rm -rf "$dest/RiveRuntime.framework"
  cp -R "$base" "$dest/RiveRuntime.framework"
  local bin="$dest/RiveRuntime.framework/Versions/A/RiveRuntime"
  if [[ ! -f "$bin" ]]; then
    echo "После копирования нет $bin" >&2
    exit 1
  fi
  echo "RiveRuntime.framework: $(lipo -info "$bin" 2>/dev/null || echo macos)"
  ensure_frameworks_rpath "$app/Contents/MacOS/Stikki"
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
