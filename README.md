# NEXUS OS 10

Sistema Linux en construcción basado en Debian 13 (trixie), escritorio XFCE, imagen Live para USB.

**Estado:** la imagen se construye y se publica como artefacto (1,6 GB). En QEMU (procesador emulado, sin KVM) arranca hasta la sesión gráfica: LightDM activo, Xorg en `:0` y sesión de XFCE abierta. No se ha arrancado en hardware real ni instalado en ningún equipo, así que no es todavía un sistema operativo verificado en una máquina física.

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

El flujo de trabajo hace cuatro comprobaciones sobre la ISO recién construida.

**1. Estructura de arranque** (`scripts/iso-check.sh`): lee el catálogo El Torito y confirma que existen imágenes de arranque BIOS y UEFI. También imprime las líneas `append`/`linux` de las configuraciones de arranque.

**2. Escritorio dentro de la ISO** (`scripts/iso-desktop-check.sh`): extrae `/live/filesystem.squashfs`, lista su contenido y confirma que están los paquetes y archivos del escritorio: LightDM, `lightdm-gtk-greeter`, Xorg, `xfce4-session`, `xfwm4`, la unidad `lightdm.service`, el enlace `display-manager.service` y los controladores DRI de mesa. Falla si falta algo esencial y solo avisa si falta algo recomendado. Así se corta rápido: si la ISO no lleva escritorio, no tiene sentido esperar a QEMU.

**3. Arranque del sistema** (`scripts/boot-test.sh ... directo`): extrae `/live/vmlinuz` e `/live/initrd.img` de la ISO, los arranca en QEMU con el CD de la ISO conectado y parámetros de consola serie controlados por la prueba. Usa `-vga none -device virtio-vga` para que el kernel tenga KMS (`virtio_gpu`) y Xorg pueda arrancar. Esta prueba es obligatoria: falla si no arranca el kernel, si live-boot no encuentra el sistema de archivos, si hay un kernel panic o si no se llega a systemd. Si llega a systemd pero no a la sesión gráfica dentro del tiempo de espera, deja un aviso y no marca la ejecución en rojo.

**4. Arranque por firmware** (modos `bios` y `uefi`): arranca la ISO como CD con firmware BIOS y con UEFI (OVMF). Son diagnósticos y no hacen fallar la ejecución. En las ejecuciones hechas hasta ahora no aparece salida de kernel en la consola serie, así que esta ruta no está verificada de extremo a extremo. La configuración de arranque de la ISO sí incluye `console=ttyS0,115200n8`, según imprime `iso-check.sh`.

### Cómo se comprueba la sesión gráfica

Los mensajes de estado de systemd en la consola serie se quedan en `Starting lightdm.service` y no muestran el desenlace, así que la prueba no se fía del texto de la consola. Cuando la línea de comandos del kernel incluye `nexus.diag`, la ISO arranca `nexus-diag.service`, que a los 90 segundos escribe en la consola serie el estado real de LightDM, los procesos Xorg, `lightdm-gtk-greeter`, `xfce4-session` y `xfwm4`, los trabajos pendientes de systemd y los registros de LightDM y de Xorg. La prueba da la sesión gráfica por buena cuando LightDM está `active` y Xorg corre.

En esa unidad no se ejecuta nada si el kernel no trae `nexus.diag`, así que un arranque normal de la ISO no escribe nada de esto.

```
bash scripts/iso-check.sh NEXUS-OS-10-amd64.iso
bash scripts/iso-desktop-check.sh NEXUS-OS-10-amd64.iso
bash scripts/boot-test.sh NEXUS-OS-10-amd64.iso directo 1500
bash scripts/boot-test.sh NEXUS-OS-10-amd64.iso bios 240
bash scripts/boot-test.sh NEXUS-OS-10-amd64.iso uefi 240
```

Los runners de GitHub no tienen KVM, así que QEMU emula el procesador por software: el arranque es lento y no refleja la velocidad de un equipo real. Que el sistema arranque en QEMU no demuestra que arranque en el Chromebook.

## Última construcción

| Dato | Valor |
| --- | --- |
| Fecha | 2026-12-15 |
| Ejecución | [49705514252](https://github.com/luidxc3dsc962/nexus-os/actions/runs/49705514252) |
| Resultado | en verde |
| Archivo | `NEXUS-OS-10-amd64.iso` (`live-image-amd64.hybrid.iso`) |
| Tamaño | 1.613.086.720 bytes (1,6 GB) |
| SHA256 | `7c90b9d855863574d2798d2e4c400bea82fe81ef499534fe8ba32827eca531d1` |
| Escritorio dentro de la ISO | 0 esenciales que faltan, 0 avisos |
| Arranque del sistema | kernel a los 5 s, systemd a los 15 s y sesión gráfica sí |

Evidencia de la sesión gráfica en esa ejecución: `lightdm=active xorg=si greeter=no sesion=si xfwm=si`. No aparece el greeter porque la imagen Live entra directamente con el usuario `nexus`. El kernel inicializa `virtio_gpu` y su framebuffer (`fb0`), y Xorg corre en `:0` sobre `vt7`.

Las dos pruebas de firmware (BIOS y UEFI) siguen sin mostrar salida de kernel en la consola serie.

## Pendiente

- [x] Primera ISO construida
- [ ] Arranque comprobado en una máquina virtual propia (la prueba con QEMU no cuenta como prueba en hardware)
- [x] Sesión gráfica en QEMU: LightDM activo y Xorg corriendo con `virtio-vga`
- [ ] Arranque por firmware BIOS y UEFI verificado de extremo a extremo (hoy solo diagnóstico, sin salida de kernel)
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
scripts/iso-desktop-check.sh  comprobación del escritorio dentro de la ISO
scripts/boot-test.sh          arranque en QEMU (sistema, BIOS y UEFI)
README.md                     este documento
```
