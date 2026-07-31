#!/bin/bash
# install.sh — Instalador maestro del dotfile
# Detecta distro, instala paquetes, configura sistema y servicios.
#
# Uso:
#   ./install.sh           # instala todo (requiere sudo)
#   ./install.sh --help    # muestra ayuda

set -e

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
USER_NAME="${SUDO_USER:-$(whoami)}"
USER_HOME="$(getent passwd "${USER_NAME}" | cut -d: -f6)"

red()    { printf "\033[31m%s\033[0m\n" "$*"; }
green()  { printf "\033[32m%s\033[0m\n" "$*"; }
yellow() { printf "\033[33m%s\033[0m\n" "$*"; }
info()   { printf "\033[36m[install]\033[0m %s\n" "$*"; }

detect_distro() {
  if [ -f /etc/os-release ]; then
    . /etc/os-release
    DISTRO="${ID}"
    case "${DISTRO}" in
      arch|manjaro|endeavouros) echo "arch" ;;
      ubuntu|debian|pop|linuxmint) echo "debian" ;;
      fedora|rhel|centos|nobara) echo "fedora" ;;
      *) echo "unknown" ;;
    esac
  else
    echo "unknown"
  fi
}

install_packages() {
  local distro="$1"
  info "Instalando paquetes para ${distro}..."
  case "${distro}" in
    arch)
      sudo pacman -S --needed --noconfirm \
        coolercontrol openrgb lm_sensors inotify-tools python \
        systemd || true
      ;;
    debian)
      sudo apt update
      sudo apt install -y \
        coolercontrol openrgb lm-sensors inotify-tools python3 \
        systemd || true
      # OpenRGB en Debian puede no estar en repos oficiales
      # Se puede necesitar: sudo apt install openrgb (siede o flatpak)
      ;;
    fedora)
      sudo dnf install -y \
        coolercontrol openrgb lm_sensors inotify-tools python3 \
        systemd || true
      # En Fedora OpenRGB puede estar en RPM Fusion
      ;;
    *)
      yellow "⚠ Distro no reconocida. Instalá manualmente: coolercontrol, openrgb, lm_sensors"
      ;;
  esac
}

setup_system() {
  info "Copiando configs de sistema..."
  sudo install -m 644 "${DOTFILES_DIR}/system/etc/modules-load.d/openrgb.conf" \
    /etc/modules-load.d/openrgb.conf
  sudo install -m 644 "${DOTFILES_DIR}/system/etc/udev/rules.d/99-openrgb.rules" \
    /etc/udev/rules.d/99-openrgb.rules
  sudo install -m 644 "${DOTFILES_DIR}/system/etc/systemd/system/openrgb-server@.service" \
    /etc/systemd/system/openrgb-server@.service
  sudo install -m 755 "${DOTFILES_DIR}/system/usr/local/bin/dms-rgb-sync.sh" \
    /usr/local/bin/dms-rgb-sync.sh
  green "  ✓ Configs de sistema instaladas"
}

setup_user() {
  info "Copiando configs de usuario..."

  # OpenRGB profile + config
  mkdir -p "${USER_HOME}/.config/OpenRGB"
  cp -f "${DOTFILES_DIR}/home/.config/OpenRGB/prof.orp" \
    "${USER_HOME}/.config/OpenRGB/prof.orp"
  cp -f "${DOTFILES_DIR}/home/.config/OpenRGB/OpenRGB.json" \
    "${USER_HOME}/.config/OpenRGB/OpenRGB.json"

  # CoolerControl bootstrap (profiles + modes exportados)
  mkdir -p "${USER_HOME}/.config/coolercontrol-bootstrap"
  cp -rf "${DOTFILES_DIR}/home/.config/coolercontrol-bootstrap/." \
    "${USER_HOME}/.config/coolercontrol-bootstrap/"

  # User systemd service
  mkdir -p "${USER_HOME}/.config/systemd/user"
  cp -f "${DOTFILES_DIR}/home/.config/systemd/user/dms-rgb-sync@.service" \
    "${USER_HOME}/.config/systemd/user/dms-rgb-sync@.service"

  chown -R "${USER_NAME}:${USER_NAME}" \
    "${USER_HOME}/.config/OpenRGB" \
    "${USER_HOME}/.config/coolercontrol-bootstrap" \
    "${USER_HOME}/.config/systemd"

  green "  ✓ Configs de usuario instaladas"
}

setup_groups_and_modules() {
  info "Configurando grupos y módulos i2c..."

  # Crear grupo i2c si no existe
  if ! getent group i2c > /dev/null; then
    sudo groupadd i2c
  fi

  # Agregar usuario al grupo
  sudo usermod -aG i2c "${USER_NAME}"

  # Cargar módulos ahora
  sudo modprobe i2c-dev 2>/dev/null || true
  sudo modprobe i2c_piix4 2>/dev/null || true

  # Recargar udev
  sudo udevadm control --reload-rules
  sudo udevadm trigger

  green "  ✓ Grupo i2c + módulos listos"
}

setup_services() {
  info "Habilitando servicios systemd..."

  # CoolerControl (system service)
  sudo systemctl enable --now coolercontrold.service

  # OpenRGB server (system service, instanced por usuario)
  sudo systemctl daemon-reload
  sudo systemctl enable "openrgb-server@${USER_NAME}.service"
  sudo systemctl start  "openrgb-server@${USER_NAME}.service"

  # DMS RGB sync (user service)
  sudo loginctl enable-linger "${USER_NAME}"
  sudo -u "${USER_NAME}" XDG_RUNTIME_DIR="/run/user/$(id -u "${USER_NAME}")" \
    systemctl --user daemon-reload
  sudo -u "${USER_NAME}" XDG_RUNTIME_DIR="/run/user/$(id -u "${USER_NAME}")" \
    systemctl --user enable "dms-rgb-sync@${USER_NAME}.service"
  sudo -u "${USER_NAME}" XDG_RUNTIME_DIR="/run/user/$(id -u "${USER_NAME}")" \
    systemctl --user start  "dms-rgb-sync@${USER_NAME}.service"

  green "  ✓ Servicios habilitados y arrancados"
}

run_coolercontrol_bootstrap() {
  if [ -x "${USER_HOME}/dotfiles/scripts/coolercontrol-bootstrap.sh" ]; then
    info "Re-aplicando perfiles de CoolerControl via API..."
    sudo -u "${USER_NAME}" bash "${USER_HOME}/dotfiles/scripts/coolercontrol-bootstrap.sh"
  else
    yellow "⚠ coolercontrol-bootstrap.sh no encontrado, salteo re-aplicación de perfiles"
  fi
}

show_summary() {
  echo ""
  green "==========================================="
  green "  Instalación completa"
  green "==========================================="
  echo ""
  echo "Servicios:"
  echo "  • coolercontrold               (system) — curvas de fans"
  echo "  • openrgb-server@${USER_NAME}   (system) — RGB persistente"
  echo "  • dms-rgb-sync@${USER_NAME}     (user)   — RGB ↔ DMS accent"
  echo ""
  echo "Verificá con:"
  echo "  systemctl status coolercontrold openrgb-server@${USER_NAME}"
  echo "  sudo -u ${USER_NAME} systemctl --user status dms-rgb-sync@${USER_NAME}"
  echo ""
  echo "Si tenés DMS instalado, el accent se aplica solo."
  echo "Si no, usá OpenRGB GUI o el perfil .orp directo."
  echo ""
  yellow "⚠  REINICIÁ para que las curvas se apliquen al boot (apply_on_boot=true)"
}

main() {
  echo ""
  green "╔══════════════════════════════════════╗"
  green "║   Dotfiles installer                  ║"
  green "║   coolercontrol + openrgb + dms sync ║"
  green "╚══════════════════════════════════════╝"
  echo ""

  if [ "$(id -u)" -ne 0 ] && [ -z "${SUDO_USER}" ]; then
    red "✗ Necesita sudo. Corré con: sudo ./install.sh"
    exit 1
  fi

  local distro
  distro="$(detect_distro)"
  info "Distro detectada: ${distro}"

  install_packages "${distro}"
  setup_groups_and_modules
  setup_system
  setup_user
  setup_services
  run_coolercontrol_bootstrap
  show_summary
}

case "${1:-}" in
  --help|-h)
    echo "Uso: sudo ./install.sh"
    echo ""
    echo "Instala: paquetes, configs de sistema y usuario, servicios systemd."
    echo "Después del install, los servicios arrancan al boot y el RGB se"
    echo "sincroniza automáticamente con el accent de Dank Material Shell."
    exit 0
    ;;
  *)
    main
    ;;
esac