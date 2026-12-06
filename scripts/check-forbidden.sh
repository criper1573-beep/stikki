#!/bin/bash
# Ищет в исходниках API, которые прототип не должен вызывать:
# универсальный доступ, подписка на клавиатуру, чтение значков Dock.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
pattern='AXUIElement|kAX|NSAccessibility|keyDown|keyUp|kCGEventKeyDown|CGEventType\.key|NSEvent\.EventType\.key'

if grep -R -n -E "$pattern" "$root/App/Sources" "$root/StikkiCore/Sources" --include='*.swift'; then
  echo "В исходниках есть запрещённый API." >&2
  exit 1
fi
echo "Запрещённых API в исходниках нет."
