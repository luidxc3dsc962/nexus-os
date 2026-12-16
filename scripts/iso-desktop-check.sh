#!/usr/bin/env bash
# Comprueba, leyendo el sistema de archivos de la ISO, que el escritorio
# (LightDM, Xorg, XFCE) está realmente instalado y habilitado.
#
# Uso: iso-desktop-check.sh <iso>
#
# Sirve para cortar rápido: si LightDM o Xorg no están dentro de la ISO, no
# tiene sentido gastar diez minutos arrancando la imagen en QEMU.
#
# Falla (exit 1) si falta algo esencial; solo avisa si falta algo que puede
# impedir la sesión gráfica pero no siempre (mesa/DRI, enlace del gestor de
# pantalla).

set -uo pipefail

ISO="${1:-}"
if [ -z "$ISO" ] || [ ! -f "$ISO" ]; then
  echo "FALLO: no encuentro la ISO indicada: ${ISO:-<vacío>}" >&2
  exit 1
fi
for herramienta in xorriso unsquashfs; do
  command -v "$herramienta" >/dev/null 2>&1 || { echo "FALLO: falta $herramienta" >&2; exit 1; }
done

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
SQ="$TMP/filesystem.squashfs"
LISTA="$TMP/lista"

echo "--- leyendo el sistema de archivos de la ISO ---"
if ! xorriso -osirrox on -indev "$ISO" -extract /live/filesystem.squashfs "$SQ" >"$TMP/xorriso.log" 2>&1; then
  tail -n 20 "$TMP/xorriso.log" || true
  echo "FALLO: no pude extraer /live/filesystem.squashfs de la ISO" >&2
  exit 1
fi
if [ ! -s "$SQ" ]; then
  echo "FALLO: /live/filesystem.squashfs está vacío" >&2
  exit 1
fi

if ! unsquashfs -ll "$SQ" >"$LISTA" 2>"$TMP/lista.err"; then
  unsquashfs -l "$SQ" >"$LISTA" 2>>"$TMP/lista.err" || true
fi
if [ ! -s "$LISTA" ]; then
  tail -n 20 "$TMP/lista.err" || true
  echo "FALLO: no pude listar el contenido del sistema de archivos" >&2
  exit 1
fi

# Un paquete instalado deja su .list en /var/lib/dpkg/info.
tiene_paquete() {
  # Los paquetes Multi-Arch dejan el archivo como paquete:amd64.list.
  grep -qE "var/lib/dpkg/info/$1(:[^/]*)?\.list" "$LISTA"
}
# Presencia de una ruta cualquiera dentro de la ISO.
tiene_ruta() { grep -qF "$1" "$LISTA"; }

falta_ruta() { # ruta, etiqueta
  if tiene_ruta "$1"; then
    echo "ok      $2 ($1)"
  else
    echo "FALTA   $2 ($1)"
    return 1
  fi
}

fallos=0
avisos=0

echo ""
echo "--- paquetes del escritorio ---"
for paquete in lightdm lightdm-gtk-greeter xserver-xorg-core xfce4-session xfwm4 xorg; do
  if tiene_paquete "$paquete"; then
    echo "ok      paquete $paquete"
  else
    echo "FALTA   paquete $paquete"
    fallos=$((fallos + 1))
  fi
done
for paquete in libgl1-mesa-dri fonts-dejavu-core; do
  if tiene_paquete "$paquete"; then
    echo "ok      paquete $paquete"
  else
    echo "AVISO   paquete $paquete (recomendado para Xorg/mesa)"
    avisos=$((avisos + 1))
  fi
done

echo ""
echo "--- instalador (solo presencia) ---"
for paquete in calamares calamares-settings-debian; do
  if tiene_paquete "$paquete"; then
    echo "ok      paquete $paquete"
  else
    echo "AVISO   paquete $paquete (instalador)"
  fi
done
if tiene_ruta "usr/bin/calamares"; then
  echo "ok      binario calamares"
else
  echo "AVISO   sin usr/bin/calamares"
fi

echo ""
echo "--- archivos del escritorio ---"
falta_ruta "usr/sbin/lightdm" "binario de LightDM" || fallos=$((fallos + 1))
falta_ruta "etc/lightdm/lightdm.conf" "configuración de LightDM" || fallos=$((fallos + 1))
falta_ruta "etc/lightdm/lightdm-gtk-greeter.conf" "configuración del greeter" || avisos=$((avisos + 1))
falta_ruta "usr/bin/xfce4-session" "sesión de XFCE" || fallos=$((fallos + 1))
falta_ruta "usr/bin/xfwm4" "gestor de ventanas de XFCE" || fallos=$((fallos + 1))

if tiene_ruta "usr/lib/xorg/Xorg" || tiene_ruta "usr/bin/Xorg" || tiene_ruta "usr/lib/xorg/Xorg.wrap"; then
  echo "ok      servidor Xorg"
else
  echo "FALTA   servidor Xorg"
  fallos=$((fallos + 1))
fi

if tiene_ruta "usr/bin/X"; then
  echo "ok      enlace /usr/bin/X"
else
  echo "AVISO   sin /usr/bin/X: LightDM podría no poder lanzar el servidor X"
  avisos=$((avisos + 1))
fi

if tiene_ruta "lib/systemd/system/lightdm.service"; then
  echo "ok      unidad lightdm.service"
else
  echo "FALTA   unidad lightdm.service"
  fallos=$((fallos + 1))
fi

if tiene_ruta "etc/systemd/system/display-manager.service"; then
  echo "ok      enlace display-manager.service (gestor habilitado)"
else
  echo "AVISO   sin enlace display-manager.service: el sistema podría no arrancar LightDM solo"
  avisos=$((avisos + 1))
fi

if grep -qF "x86_64-linux-gnu/dri/" "$LISTA"; then
  echo "ok      controladores DRI de mesa (glamor/modesetting)"
else
  echo "AVISO   sin controladores DRI de mesa: Xorg puede fallar con la tarjeta emulada"
  avisos=$((avisos + 1))
fi

echo ""
echo "resumen: $fallos esenciales que faltan, $avisos avisos"

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### Escritorio dentro de la ISO"
    echo ""
    echo "| Comprobación | Resultado |"
    echo "| --- | --- |"
    if [ "$fallos" -eq 0 ]; then
      echo "| LightDM, Xorg y XFCE | presentes |"
    else
      echo "| LightDM, Xorg y XFCE | faltan $fallos elementos esenciales |"
    fi
    echo "| Avisos | $avisos |"
    echo ""
  } >> "$GITHUB_STEP_SUMMARY"
fi

if [ "$fallos" -gt 0 ]; then
  echo "FALLO: la ISO no lleva todo el escritorio; la prueba en QEMU no podría tener sesión gráfica" >&2
  exit 1
fi
echo "OK: la ISO lleva LightDM, Xorg y XFCE"
