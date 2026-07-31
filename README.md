# dotfiles

Migración de configuración: **CoolerControl** (curvas de fans) + **OpenRGB** (RGB persistente) + **DMS RGB Sync** (RGB ↔ Dank Material Shell).

Funciona en Arch, Debian/Ubuntu y Fedora. Otros derivados pueden requerir ajustes en `install.sh`.

## Estructura

```
dotfiles/
├── install.sh                              # Instalador maestro (sudo)
├── .gitattributes                          # Normaliza line endings (LF en Win)
├── README.md
├── docs/
│   └── setup-notes.md
├── system/                                 # → /etc/* y /usr/local/bin/*
│   ├── etc/
│   │   ├── modules-load.d/openrgb.conf
│   │   ├── udev/rules.d/99-openrgb.rules
│   │   └── systemd/system/openrgb-server@.service
│   └── usr/local/bin/dms-rgb-sync.sh
├── home/                                   # → ~/.config/*
│   └── .config/
│       ├── OpenRGB/
│       │   ├── prof.orp                    # Perfil RGB
│       │   └── OpenRGB.json                # Config GUI OpenRGB
│       ├── coolercontrol-bootstrap/         # Exports JSON (perfiles+modos)
│       │   ├── profiles.json
│       │   ├── modes.json
│       │   ├── devices.json
│       │   └── active.json
│       └── systemd/user/dms-rgb-sync@.service
└── scripts/
    └── coolercontrol-bootstrap.sh          # Re-aplica perfiles via API
```

## Uso en máquina nueva

```bash
git clone <url> ~/dotfiles
cd ~/dotfiles
sudo ./install.sh
```

El instalador:
1. Detecta distro e instala paquetes (coolercontrol, openrgb, lm_sensors, inotify-tools, python)
2. Crea grupo `i2c` y agrega al usuario
3. Carga módulos `i2c-dev` y `i2c_piix4`
4. Copia configs a `/etc/*` y `/usr/local/bin/*`
5. Copia configs de usuario a `~/.config/*`
6. Habilita servicios: `coolercontrold`, `openrgb-server@$USER`, `dms-rgb-sync@$USER`
7. Habilita `linger` para que los user services arranquen al boot sin login
8. Re-aplica perfiles de CoolerControl via API

Después: **reiniciar**.

## Servicios creados

| Servicio | Tipo | Inicio |
|---|---|---|
| `coolercontrold.service` | system | boot |
| `openrgb-server@<user>.service` | system | boot |
| `dms-rgb-sync@<user>.service` | user | boot (gracias a `linger`) |

`@<user>` = template systemd instanciado por usuario. Si tenés varios users, cada uno tiene su instancia.

## Re-aplicar perfiles de CoolerControl después de cambios

Si modificás perfiles/modos en `~/.config/coolercontrol-bootstrap/*.json`, re-exportá y re-aplicá:

```bash
# Export desde máquina actual
curl -sk -b /tmp/cookies.txt https://127.0.0.1:11987/profiles > \
    ~/.config/coolercontrol-bootstrap/profiles.json
curl -sk -b /tmp/cookies.txt https://127.0.0.1:11987/modes > \
    ~/.config/coolercontrol-bootstrap/modes.json

# Aplicar en cualquier máquina
./scripts/coolercontrol-bootstrap.sh
```

## Personalización

### Cambiar curvas de fans

1. Abrir CoolerControl GUI o usar la API (ver `scripts/coolercontrol-bootstrap.sh`)
2. Modificar perfiles (la GPU/CPU cambia entre máquinas, ajustá los puntos)
3. Exportar con los curls de arriba
4. Commit + push

### Cambiar perfil RGB

1. Abrir OpenRGB GUI
2. Configurar colores/efectos
3. File → Save Profile (o Ctrl+S) → guarda en `~/.config/OpenRGB/prof.orp`
4. El servicio `openrgb-server@$USER.service` lo carga al boot

### Cambiar comportamiento del sync DMS

Editar `system/usr/local/bin/dms-rgb-sync.sh`:

```bash
# Reaccionar al urgent color en vez del accent
print(d.get('ui', {}).get('border_urgent', ''))

# Modo breathing en vez de static
openrgb --client 127.0.0.1:6742 --mode breathing --color "${hex^^}"
```

Después: `sudo cp system/usr/local/bin/dms-rgb-sync.sh /usr/local/bin/`

## Notas Windows

Los archivos `.sh` tienen `eol=lf` en `.gitattributes`. Si editás desde Windows con Notepad, mantenelo en LF. Con VSCode o cualquier editor decente, el `.gitattributes` se encarga.

OpenRGB y CoolerControl funcionan nativamente en Windows también — este dotfile está pensado para Linux, pero los `prof.orp` y `OpenRGB.json` se pueden copiar directamente.

## Troubleshooting

**No funciona el RGB:**
- Verificá `i2c-dev` cargado: `lsmod | grep i2c_dev`
- Usuario en grupo `i2c`: `groups` (debería listarlo)
- OpenRGB server escuchando: `ss -tln | grep 6742`
- Probá `openrgb --client 127.0.0.1:6742 --list-devices`

**Fans no responden a la curva:**
- `sensors | grep fan` para ver RPMs reales
- `cat /sys/class/hwmon/hwmon*/pwm*` para ver PWM raw (0-255)
- `cat /sys/class/hwmon/hwmon*/pwm*_mode` debería ser `1` (manual)

**DMS sync no actualiza:**
- ¿Existe el archivo? `ls ~/.config/dgop/colors.json`
- ¿El accent cambia al cambiar tema DMS? `cat ~/.config/dgop/colors.json | jq .ui.text_accent`
- Logs: `journalctl --user -u dms-rgb-sync@$USER -n 30 -f`