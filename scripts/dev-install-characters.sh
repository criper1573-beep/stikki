#!/bin/bash
# Копирует папки векторных персонажей в ~/Library/Application Support/Stikki/Characters/
# Аргумент — папка, внутри которой лежат mochi/, boxy/, … с файлом <имя>_idle.svg.
# Если сам аргумент — одна такая папка, копируется она.
set -euo pipefail

src="${1:-}"
if [[ -z "$src" || ! -d "$src" ]]; then
  echo "Использование: scripts/dev-install-characters.sh <папка с персонажами>" >&2
  exit 1
fi
src="$(cd "$src" && pwd)"
dest="${HOME}/Library/Application Support/Stikki/Characters"
mkdir -p "$dest"

copy_one() {
  local dir="$1"
  local name
  name="$(basename "$dir")"
  if [[ ! -f "$dir/${name}_idle.svg" ]]; then
    echo "Пропуск $name: нет ${name}_idle.svg"
    return 1
  fi
  rm -rf "$dest/$name"
  mkdir -p "$dest/$name"
  cp -R "$dir"/. "$dest/$name/"
  echo "Скопирован $name"
  return 0
}

copied=0
if [[ -f "$src/$(basename "$src")_idle.svg" ]]; then
  if copy_one "$src"; then
    copied=$((copied + 1))
  fi
else
  shopt -s nullglob
  for dir in "$src"/*/; do
    if copy_one "${dir%/}"; then
      copied=$((copied + 1))
    fi
  done
fi

echo "Готово: $copied в $dest"
if [[ "$copied" -eq 0 ]]; then
  echo "Ни одной папки с <имя>_idle.svg. Имя папки и префикс файла должны совпадать, например mochi/mochi_idle.svg." >&2
  exit 1
fi
