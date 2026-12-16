# NEXUS OS 10

Sistema Linux en construcción basado en Debian 13 (trixie), escritorio XFCE, imagen Live para USB.

**Estado:** la imagen se construye y se publica como artefacto (1,6 GB), pero todavía no se ha arrancado en ninguna máquina. Hasta que una prueba en máquina virtual funcione, esto no es un sistema operativo arrancable verificado.

## Qué hace este repositorio

El flujo de trabajo `.github/workflows/build.yml` construye una ISO híbrida con live-build dentro de un contenedor Debian 13:

| Componente | Valor |
| --- | --- |
| Base | Debian 13 (trixie) |
| Arquitectura | amd64 |
| Tipo de imagen | `iso-hybrid` (BIOS + UEFI) |
| Escritorio | XFCE |
| Gestor de sesión | LightDM |
| Red | NetworkManager |
| Audio | PipeWire |
| Instalador | Calamares |
| Kernel | `linux-image-amd64` |
| Volumen ISO | `NEXUS_OS_10` |

Personalización incluida: nombre del sistema en `/usr/lib/os-release`, banner en `/etc/issue`, locale `es_ES.UTF-8` generado en el chroot, teclado `latam` y un archivo de bienvenida en el escritorio del usuario Live.

## Cómo construir la ISO

1. Entra en la pestaña **Actions** del repositorio.
2. Abre **Construir NEXUS OS V10** y pulsa **Run workflow**.
3. Espera a que termine la ejecución (puede tardar entre 30 y 60 minutos).
4. Descarga el artefacto **NEXUS-OS-10**. Contiene `NEXUS-OS-10-amd64.iso` y `SHA256SUMS`.

La ejecución también se lanza automáticamente al modificar el archivo del flujo de trabajo.

## Cómo comprobar la descarga

```
sha256sum -c SHA256SUMS
```

## Cómo probar sin riesgo

- Usa una máquina virtual (4 GB de RAM, 2 núcleos, arranque UEFI) antes de tocar ningún equipo real.
- No cambies el firmware del Chromebook ni instales en él hasta que la ISO arranque en la máquina virtual.
- Quitar ChromeOS borra los archivos del equipo, y un fallo de firmware puede dejarlo inservible.

## Pruebas automáticas de arranque

El flujo de trabajo hace tres comprobaciones sobre la ISO recién construida.

**1. Estructura de arranque** (`scripts/iso-check.sh`): lee el catálogo El Torito y confirma que existen imágenes de arranque BIOS y UEFI. También imprime las líneas `append`/`linux` de las configuraciones de arranque.

**2. Arranque del sistema** (`scripts/boot-test.sh ... directo`): extrae `/live/vmlinuz` e `/live/initrd.img` de la ISO, los arranca en QEMU con el CD de la ISO conectado y parámetros de consola serie controlados por la prueba. Esta prueba es obligatoria: falla si no arranca el kernel, si live-boot no encuentra el sistema de archivos, si hay un kernel panic o si no se llega a systemd. Si llega a systemd pero no a la sesión gráfica dentro del tiempo de espera, deja un aviso y no marca la ejecución en rojo.

**3. Arranque por firmware** (modos `bios` y `uefi`): arranca la ISO como CD con firmware BIOS y con UEFI (OVMF). Son diagnósticos y no hacen fallar la ejecución. En las ejecuciones hechas hasta ahora, el firmware UEFI carga la imagen de arranque pero el kernel no escribe en la consola serie, así que esta ruta todavía no está verificada de extremo a extremo.

```
bash scripts/iso-check.sh NEXUS-OS-10-amd64.iso
bash scripts/boot-test.sh NEXUS-OS-10-amd64.iso directo 1500
bash scripts/boot-test.sh NEXUS-OS-10-amd64.iso bios 240
bash scripts/boot-test.sh NEXUS-OS-10-amd64.iso uefi 240
```

Los runners de GitHub no tienen KVM, así que QEMU emula el procesador por software: el arranque es lento y no refleja la velocidad de un equipo real. Que el sistema arranque en QEMU no demuestra que arranque en el Chromebook.

## Última construcción

| Dato | Valor |
| --- | --- |
| Fecha | 2026-12-15 |
| Ejecución | [49671701570](https://github.com/luidxc3dsc962/nexus-os/actions/runs/49671701570) |
| Resultado | en verde |
| Archivo | `NEXUS-OS-10-amd64.iso` (`live-image-amd64.hybrid.iso`) |
| Tamaño | 1.613.086.720 bytes (1,6 GB) |
| SHA256 | `c0a65a6b4f49c72cb03961dd28214e02be642751fdf85bcbfe5750442db141c1` |

Esta construcción generó la imagen y pasó la comprobación de tamaño del flujo de trabajo. Que arranque sigue sin comprobar: no se ha iniciado en ninguna máquina virtual.

## Pendiente

- [x] Primera ISO construida
- [ ] Arranque comprobado en una máquina virtual propia (la prueba con QEMU no cuenta como prueba en hardware)
- [ ] Escritorio NEXUS propio (hoy es XFCE sin personalizar)
- [ ] Instalación comprobada con Calamares
- [ ] Wi-Fi, Bluetooth, sonido y suspensión comprobados en hardware real
- [ ] Prueba en el Dell Chromebook (solo con firmware alternativo y sin datos que importen)
- [ ] Actualizaciones del sistema
- [ ] Soporte ARM64

## Archivos

```
.github/workflows/build.yml   construcción de la ISO y pruebas de arranque
scripts/iso-check.sh          comprobación del catálogo de arranque de la ISO
scripts/boot-test.sh          arranque en QEMU (sistema, BIOS y UEFI)
README.md                     este documento
```
