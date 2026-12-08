#!/bin/bash
# После сборки: каждый @rpath из бинарника есть в бандле, процесс живёт 6 секунд.
set -euo pipefail

app="${1:-dist/Stikki.app}"
bin="$app/Contents/MacOS/Stikki"
if [[ ! -x "$bin" ]]; then
  echo "Нет бинарника $bin" >&2
  exit 1
fi

echo "otool -L $bin"
otool -L "$bin"

missing=0
while IFS= read -r dep; do
  case "$dep" in
    @rpath/*)
      rel="${dep#@rpath/}"
      if [[ -e "$app/Contents/Frameworks/$rel" ]]; then
        continue
      fi
      found="$(find "$app" -path "*${rel}" -print -quit 2>/dev/null || true)"
      if [[ -z "$found" ]]; then
        echo "В бандле нет $dep" >&2
        missing=1
      fi
      ;;
  esac
done < <(otool -L "$bin" | awk 'NR>1 { print $1 }')

if [[ "$missing" -ne 0 ]]; then
  exit 1
fi

log="$(mktemp)"
STIKKI_SMOKE=1 "$bin" >"$log" 2>&1 &
pid=$!
sleep 6
if ! kill -0 "$pid" 2>/dev/null; then
  echo "Stikki завершился раньше 6 секунд." >&2
  cat "$log" >&2
  exit 1
fi
kill "$pid" 2>/dev/null || true
wait "$pid" 2>/dev/null || true
echo "Дымовая проверка прошла: процесс был жив 6 секунд."
