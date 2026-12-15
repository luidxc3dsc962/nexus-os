# NEXUS OS 10

Sistema Linux en construcción basado en Debian 13 (trixie), escritorio XFCE, imagen Live para USB.

**Estado:** la configuración de construcción está preparada. La ISO todavía no está verificada: hasta que una ejecución de Actions termine en verde y se pruebe en una máquina virtual, esto no es un sistema operativo arrancable.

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

## Pendiente

- [ ] Primera ISO construida y descargada
- [ ] Arranque comprobado en máquina virtual
- [ ] Escritorio NEXUS propio (hoy es XFCE sin personalizar)
- [ ] Instalación comprobada con Calamares
- [ ] Wi-Fi, Bluetooth, sonido y suspensión comprobados en hardware real
- [ ] Prueba en el Dell Chromebook (solo con firmware alternativo y sin datos que importen)
- [ ] Actualizaciones del sistema
- [ ] Soporte ARM64

## Archivos

```
.github/workflows/build.yml   construcción de la ISO en GitHub Actions
README.md                     este documento
```
