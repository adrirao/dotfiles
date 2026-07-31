#!/bin/bash
# coolercontrol-bootstrap.sh — Re-aplica perfiles y modos de CoolerControl via API
# Parte de ~/dotfiles

set -e

BOOTSTRAP_DIR="${HOME}/.config/coolercontrol-bootstrap"
CC_URL="https://127.0.0.1:11987"
CC_USER="CCAdmin"
CC_PASS_DEFAULT="coolAdmin"
COOKIE="/tmp/cc-cookies.txt"

red() { printf "\033[31m%s\033[0m\n" "$*"; }
green() { printf "\033[32m%s\033[0m\n" "$*"; }
yellow() { printf "\033[33m%s\033[0m\n" "$*"; }

echo "=== CoolerControl Bootstrap ==="
echo ""

# 1. Verificar que el daemon está corriendo
if ! curl -sk --max-time 2 "${CC_URL}/handshake" > /dev/null 2>&1; then
  red "✗ coolercontrold no responde en ${CC_URL}"
  echo "  ¿Está corriendo? systemctl status coolercontrold"
  exit 1
fi
green "✓ Daemon responde"

# 2. Login (intenta con default pass primero)
echo "  Intentando login con pass por default..."
if ! curl -sk -X POST -u "${CC_USER}:${CC_PASS_DEFAULT}" "${CC_URL}/login" -c "${COOKIE}" -o /dev/null; then
  red "✗ Login falló"
  echo "  Si cambiaste la pass, ingresala manualmente:"
  read -r -s -p "  Password: " CC_PASS
  echo
  if ! curl -sk -X POST -u "${CC_USER}:${CC_PASS}" "${CC_URL}/login" -c "${COOKIE}" -o /dev/null; then
    red "✗ Login falló con esa pass"
    exit 1
  fi
fi
green "✓ Login OK"

# 3. Esperar a que terminen de detectarse los devices
echo "  Esperando a que los devices se detecten..."
for i in {1..30}; do
  DEVICES=$(curl -sk -b "${COOKIE}" "${CC_URL}/devices" 2>/dev/null)
  COUNT=$(echo "${DEVICES}" | python3 -c "import sys, json; print(len(json.load(sys.stdin).get('devices', [])))" 2>/dev/null || echo 0)
  if [ "${COUNT}" -gt 0 ]; then
    green "✓ ${COUNT} devices detectados"
    break
  fi
  sleep 1
done
[ "${COUNT}" -eq 0 ] && { red "✗ No se detectaron devices"; exit 1; }

# 4. Cargar perfiles desde JSON
echo ""
echo "=== Aplicando profiles ==="
PROFILES=$(cat "${BOOTSTRAP_DIR}/profiles.json" | python3 -c "
import sys, json
data = json.load(sys.stdin)
for p in data.get('profiles', []):
  if p.get('uid') != '0':  # skip 'Unmanaged'
    print(json.dumps(p))
")

while IFS= read -r profile; do
  NAME=$(echo "${profile}" | python3 -c "import sys, json; print(json.load(sys.stdin)['name'])")
  echo "  → ${NAME}"
  curl -sk -b "${COOKIE}" -X POST "${CC_URL}/profiles" \
    -H "Content-Type: application/json" \
    -d "${profile}" -o /dev/null
done <<< "${PROFILES}"

# 5. Aplicar device settings (perfil → canal)
echo ""
echo "=== Aplicando device settings ==="
MODES=$(cat "${BOOTSTRAP_DIR}/modes.json" | python3 -c "
import sys, json
data = json.load(sys.stdin)
for m in data.get('modes', []):
  if m.get('uid') != '0':
    for device_uid, settings in m.get('device_settings', []):
      for s in settings:
        if s.get('profile_uid'):
          print(f'{device_uid}|{s[\"channel_name\"]}|{s[\"profile_uid\"]}')
")

while IFS='|' read -r device_uid channel profile_uid; do
  [ -z "${device_uid}" ] && continue
  echo "  → ${channel} ← ${profile_uid}"
  curl -sk -b "${COOKIE}" -X PUT \
    "${CC_URL}/devices/${device_uid}/settings/${channel}/profile" \
    -H "Content-Type: application/json" \
    -d "{\"profile_uid\":\"${profile_uid}\"}" -o /dev/null
done <<< "${MODES}"

# 6. Crear y activar el modo "Balanced"
echo ""
echo "=== Activando modo Balanced ==="
MODE_UID=$(curl -sk -b "${COOKIE}" "${CC_URL}/modes" | python3 -c "
import sys, json
data = json.load(sys.stdin)
for m in data.get('modes', []):
  if m.get('name') == 'Balanced':
    print(m['uid'])
    break
")

if [ -z "${MODE_UID}" ]; then
  echo "  Creando modo Balanced..."
  MODE_UID=$(curl -sk -b "${COOKIE}" -X POST "${CC_URL}/modes" \
    -H "Content-Type: application/json" \
    -d '{"name":"Balanced"}' | python3 -c "import sys, json; print(json.load(sys.stdin)['uid'])")
fi
green "  ✓ Mode UID: ${MODE_UID}"

curl -sk -b "${COOKIE}" -X PUT "${CC_URL}/modes/${MODE_UID}/settings" -o /dev/null
curl -sk -b "${COOKIE}" -X POST "${CC_URL}/modes-active/${MODE_UID}" -o /dev/null
green "  ✓ Modo activado"

echo ""
green "=== Bootstrap completo ==="
echo "Reiniciá para que apply_on_boot=true tome efecto:"
echo "  sudo reboot"