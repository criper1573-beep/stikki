#!/bin/bash
# Ищет в исходниках API, которые программа не должна вызывать:
# подписка на клавиатуру — нигде;
# универсальный доступ — только чтение бейджа Дока в DockBadge.swift.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
keyboard='keyDown|keyUp|kCGEventKeyDown|CGEventType\.key|NSEvent\.EventType\.key'
accessibility='AXUIElement|kAX|NSAccessibility'

if grep -R -n -E "$keyboard" "$root/App/Sources" "$root/StikkiCore/Sources" --include='*.swift'; then
  echo "В исходниках есть подписка на клавиатуру." >&2
  exit 1
fi

if grep -R -n -E "$accessibility" "$root/App/Sources" "$root/StikkiCore/Sources" --include='*.swift' --exclude='DockBadge.swift'; then
  echo "Универсальный доступ разрешён только в DockBadge.swift." >&2
  exit 1
fi

echo "Запрещённых API в исходниках нет. Бейджи Дока читает только DockBadge.swift."
