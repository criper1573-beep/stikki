#!/bin/bash
# Кладёт уже собранный dist/Stikki.app в ~/Applications. Сборку не делает.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
app="$root/dist/Stikki.app"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Установка .app возможна только на macOS." >&2
  exit 1
fi
if [[ ! -d "$app" ]]; then
  echo "Нет $app. Сначала запустите scripts/build.sh." >&2
  exit 1
fi

destination="${HOME}/Applications"
mkdir -p "$destination"
rm -rf "$destination/Stikki.app"
cp -R "$app" "$destination/Stikki.app"
echo "Скопировано в $destination/Stikki.app"
echo "Подписи нет. Если macOS не пускает двойной щелчок, откройте приложение через контекстное меню."
