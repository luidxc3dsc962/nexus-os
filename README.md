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

El flujo de trabajo hace cinco comprobaciones sobre la ISO recién construida.

**1. Estructura de arranque** (`scripts/iso-check.sh`): lee el catálogo El Torito y confirma que existen imágenes de arranque BIOS y UEFI. También imprime las líneas `append`/`linux` de las configuraciones de arranque.

**2. Escritorio dentro de la ISO** (`scripts/iso-desktop-check.sh`): extrae `/live/filesystem.squashfs`, lista su contenido y confirma que están los paquetes y archivos del escritorio: LightDM, `lightdm-gtk-greeter`, Xorg, `xfce4-session`, `xfwm4`, la unidad `lightdm.service`, el enlace `display-manager.service` y los controladores DRI de mesa. Falla si falta algo esencial y solo avisa si falta algo recomendado. Así se corta rápido: si la ISO no lleva escritorio, no tiene sentido esperar a QEMU.

**3. Arranque del sistema** (`scripts/boot-test.sh ... directo`): extrae `/live/vmlinuz` e `/live/initrd.img` de la ISO, los arranca en QEMU con el CD de la ISO conectado y parámetros de consola serie controlados por la prueba. Usa `-vga none -device virtio-vga` para que el kernel tenga KMS (`virtio_gpu`) y Xorg pueda arrancar. Esta prueba es obligatoria: falla si no arranca el kernel, si live-boot no encuentra el sistema de archivos, si hay un kernel panic o si no se llega a systemd. Si llega a systemd pero no a la sesión gráfica dentro del tiempo de espera, deja un aviso y no marca la ejecución en rojo.

**4. Arranque por firmware** (modos `bios` y `uefi`): arranca la ISO como CD con firmware BIOS y con UEFI (OVMF), sin inyectar ninguna tecla, y usan la misma tarjeta emulada que la prueba gráfica (`-vga none -device virtio-vga`) para que el veredicto sea comparable. Son diagnósticos y no hacen fallar la ejecución. Hoy dan kernel, systemd y sesión gráfica en los dos (ver "Última construcción").

**5. Actualizaciones dentro de la ISO** (`scripts/iso-update-check.sh`): extrae `/live/filesystem.squashfs`, entra en ese sistema de archivos y ejecuta `apt-get update` y una simulación de `apt-get upgrade`. Comprueba que la ISO trae fuentes de paquetes utilizables y que el sistema puede resolver una mejora, sin instalar nada. Es diagnóstico y no hace fallar la ejecución. No dice nada sobre actualizar un equipo real ya instalado.

### Cómo se comprueba la sesión gráfica

Los mensajes de estado de systemd en la consola serie se quedan en `Starting lightdm.service` y no muestran el desenlace, así que la prueba no se fía del texto de la consola. Cuando la línea de comandos del kernel incluye `nexus.diag`, la ISO arranca `nexus-diag.service`, que a los 90 segundos escribe en la consola serie el estado real de LightDM, los procesos Xorg, `lightdm-gtk-greeter`, `xfce4-session` y `xfwm4`, los trabajos pendientes de systemd y los registros de LightDM y de Xorg. La prueba da la sesión gráfica por buena cuando LightDM está `active` y Xorg corre.

En esa unidad no se ejecuta nada si el kernel no trae `nexus.diag`. La ISO construida sí lo lleva en su entrada de arranque por defecto (lo añade el mismo gancho binario que pone los tiempos de espera), para que los arranques por firmware puedan informar igual. El guion no escribe nada si el sistema no tiene `/dev/ttyS0`, así que en un equipo sin puerto serie no ensucia la pantalla.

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
| Ejecución | [49793166982](https://github.com/luidxc3dsc962/nexus-os/actions/runs/49793166982) |
| Resultado | en verde |
| Archivo | `NEXUS-OS-10-amd64.iso` (`live-image-amd64.hybrid.iso`) |
| Tamaño | 1.613.086.720 bytes (1,6 GB) |
| SHA256 | `9cff821038517634e5c761d427a908dcd33de8518fb456b63798d8a74e9ea156` |
| Escritorio dentro de la ISO | 0 esenciales que faltan, 0 avisos |
| Arranque del sistema | kernel a los 5 s, systemd a los 15 s y sesión gráfica sí |
| Arranque por firmware BIOS | kernel, systemd y sesión gráfica, sin pulsar teclas |
| Arranque por firmware UEFI | kernel, systemd y sesión gráfica, sin pulsar teclas |
| Calamares dentro de la ISO | paquete `calamares`, `calamares-settings-debian` y binario `/usr/bin/calamares` |
| Actualizaciones dentro de la ISO | `apt-get update` funciona y la simulación de mejora se resuelve (0 paquetes) |
| Menús de arranque en la ISO | `timeout 100` (isolinux) y `set timeout=10` (grub) |

Evidencia de la sesión gráfica en esa ejecución: `lightdm=active xorg=si greeter=no sesion=si xfwm=si`. No aparece el greeter porque la imagen Live entra directamente con el usuario `nexus`. El kernel inicializa `virtio_gpu` y su framebuffer (`fb0`), y Xorg corre en `:0` sobre `vt7`.

### Arranque por firmware: causa encontrada y corrección

Hasta la ejecución 49711783672 los modos `bios` y `uefi` no mostraban nada en la consola serie. La causa no era la consola ni el kernel, sino los menús de arranque:

- `/isolinux/isolinux.cfg` de la ISO traía `timeout 0`, que en syslinux significa esperar para siempre.
- `/boot/grub/grub.cfg` no definía ningún `timeout`.

Con esa configuración el cargador se quedaba parado en el menú y nunca cedía el control al kernel. La prueba quedó demostrada en dos pasos: sin teclas no aparecía nada en 150 s, y al inyectar un Enter a los 25 s por el monitor de QEMU llegaban kernel y systemd (BIOS: kernel a los 43 s; UEFI: kernel a los 33 s).

La corrección es un gancho binario de live-build, `config/hooks/normal/9001-nexus-arranque-auto.hook.binary`, que antes de crear la ISO pone `timeout 100` en el menú de isolinux y `set timeout=10` en el de grub. Es defensivo: si el archivo no existe o ya tiene una espera, no toca nada. `iso-check.sh` lee la ISO ya construida y confirma que la espera está dentro: `isolinux.cfg:4:timeout 100` y `set timeout=10`.

En la ejecución 49717718404 los dos diagnósticos de firmware arrancaron solos, sin ninguna tecla (`no se envía ninguna tecla (PULSAR=0)`): BIOS llegó al kernel a los 20 s y a systemd a los 33 s; UEFI llegó al kernel a los 20 s y a systemd a los 25 s.

### Sesión gráfica bajo firmware

En esa ruta faltaba el diagnóstico: la línea de comandos de la ISO no llevaba `nexus.diag`, así que la prueba no podía confirmar LightDM ni Xorg, y además esos modos usaban la VGA por defecto (`bochs-drm`) en vez de `virtio-vga`.

Los dos cambios están en el gancho binario y en `scripts/boot-test.sh`: la ISO lleva `nexus.diag` en su entrada de arranque por defecto (solo en las entradas que ya piden consola serie; la entrada `failsafe` no se toca) y los modos `bios` y `uefi` piden `-vga none -device virtio-vga`.

Resultado en la ejecución 49727760474, en los tres modos y sin pulsar teclas:

| Modo | kernel | systemd | gráfico | diagnóstico del sistema |
| --- | --- | --- | --- | --- |
| directo | sí | sí | sí | `lightdm=active xorg=si greeter=no sesion=si xfwm=si` |
| BIOS | sí | sí | sí | `lightdm=active xorg=si greeter=no sesion=si xfwm=si` |
| UEFI | sí | sí | sí | `lightdm=active xorg=si greeter=no sesion=si xfwm=si` |

Antes de esa ejecución, en BIOS y en el modo directo faltaban las últimas líneas del diagnóstico (`greeter`, `sesion`, `xfwm`) porque la prueba cortaba en cuanto veía LightDM activo y Xorg, y el resto de la salida se quedaba sin escribir. Ahora la prueba espera 8 s antes de apagar QEMU y las tres rutas dan el diagnóstico completo. La comprobación gráfica obligatoria sigue siendo el modo `directo`.

## Objetivos

| Objetivo | Estado | Evidencia o motivo |
| --- | --- | --- |
| Primera ISO construida | hecho | artefacto `NEXUS-OS-10` de cada ejecución |
| Sesión gráfica en QEMU con `virtio-vga` | hecho | modo `directo`: `lightdm=active xorg=si` |
| Arranque por firmware BIOS y UEFI sin pulsar teclas | hecho | modos `bios` y `uefi`: kernel y systemd |
| Sesión gráfica bajo firmware BIOS y UEFI | hecho | modos `bios` y `uefi`: `lightdm=active xorg=si greeter=no sesion=si xfwm=si` |
| Arranque en una máquina virtual propia | pendiente | la prueba con QEMU no cuenta como prueba en hardware |
| Escritorio NEXUS propio | pendiente | hoy es XFCE sin personalizar |
| Instalación comprobada con Calamares | pendiente | el instalador está en la ISO (paquete y binario), pero no hay prueba de una instalación completa |
| Wi-Fi, Bluetooth, sonido y suspensión en hardware real | pendiente | hace falta un equipo físico |
| Prueba en el Dell Chromebook | pendiente | solo con firmware alternativo y sin datos que importen |
| Actualizaciones del sistema | hecho | dentro de la ISO: `apt-get update` funciona y la simulación de mejora se resuelve. No probado en un equipo real |
| Soporte ARM64 | pendiente | hace falta otra construcción completa |

## Archivos

```
.github/workflows/build.yml   construcción de la ISO y pruebas de arranque
scripts/iso-check.sh          comprobación del catálogo de arranque de la ISO
scripts/iso-desktop-check.sh  comprobación del escritorio dentro de la ISO
scripts/boot-test.sh          arranque en QEMU (sistema, BIOS y UEFI)
scripts/iso-update-check.sh   apt-get update y simulación de mejora dentro de la ISO
README.md                     este documento
```
