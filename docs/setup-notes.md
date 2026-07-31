# Setup notes

## Hardware de origen

- **CPU:** AMD Ryzen 7 9850X3D 8-Core
- **GPU:** AMD Radeon AI PRO R9700 (driver: amdgpu, kernel 7.1.5-arch1-2)
- **Motherboard:** nct6799D Super IO (driver: nct6775)
- **iGPU:** AMD Radeon Graphics (hwmon2)

## Fans controlables (nct6799)

| Canal | Header probable | Profile aplicado |
|---|---|---|
| fan1 | CPU_FAN | CPU Fan Curve (Tctl) |
| fan2-5, fan7 | Chassis | Chassis Fans Curve (Cputin) |

**No controlables en este kernel:** GPU fan (amdgpu pwm1 not writable) y GPU iGPU fan (sin pwm).

## Curvas iniciales (referencia)

**CPU Fan Curve** — `temp_source: CPU Temp Tctl (k10temp, temp1)`
```
30°C → 25%
50°C → 40%
70°C → 65%
85°C → 90%
95°C → 100%
```

**Chassis Fans Curve** — `temp_source: Cputin (nct6799, temp2)`
```
30°C → 25%
50°C → 45%
70°C → 70%
85°C → 100%
```

Ajustar si los componentes son diferentes en la máquina destino.

## OpenRGB

- Profile: `~/.config/OpenRGB/prof.orp`
- Config GUI: `~/.config/OpenRGB/OpenRGB.json`
- Mode: `static` con color del DMS accent (`#9ecafc`)

Si en la máquina destino no hay dispositivos RGB compatibles, el profile se carga igual pero no hace nada (es seguro).

## Secretos / passwords

- CoolerControl pass default después de reset: `CCAdmin` / `coolAdmin`
- El bootstrap script usa esa pass; si la cambiaste, te la pide en runtime

## Notas de seguridad

- `i2c` group: cualquier user en este grupo puede acceder al bus I2C del sistema. No es crítico en desktop pero saberlo.
- `openrgb-server` escucha solo en `127.0.0.1:6742` (loopback), no expuesto.
- Los servicios user con `linger` corren incluso sin sesión gráfica activa (consumen poca CPU).