#!/bin/bash
# dms-rgb-sync.sh - Sincroniza RGB con accent color de Dank Material Shell
# Parte de ~/dotfiles — install.sh lo copia a /usr/local/bin

set -e

COLORS_FILE="${HOME}/.config/dgop/colors.json"
LAST_COLOR=""

apply_color() {
  local hex="$1"
  hex="${hex#\#}"
  # --client: conecta al SDK server local (no toca hw directamente)
  openrgb --client 127.0.0.1:6742 --mode static --color "${hex^^}" 2>/dev/null || true
}

read_color() {
  python3 -c "
import json, sys
try:
  with open('${COLORS_FILE}') as f:
    d = json.load(f)
  print(d.get('ui', {}).get('text_accent', ''))
except Exception:
  sys.exit(1)
" 2>/dev/null
}

echo "[dms-rgb-sync] Watching ${COLORS_FILE} (polling 3s, target=openrgb server 127.0.0.1:6742)"
while true; do
  CURR="$(read_color)"
  if [ -n "$CURR" ] && [ "$CURR" != "$LAST_COLOR" ]; then
    echo "[dms-rgb-sync] Color change: ${LAST_COLOR} -> ${CURR}"
    apply_color "$CURR"
    LAST_COLOR="$CURR"
  fi
  sleep 3
done