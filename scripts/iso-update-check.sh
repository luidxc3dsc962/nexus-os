#!/bin/bash
# Comprueba que el sistema dentro de la ISO puede actualizar paquetes.
# Extrae el sistema de archivos, entra en él y ejecuta apt-get update más una
# simulación de mejora. No instala nada ni toca la ISO.
set -uo pipefail

ISO="${1:?uso: iso-update-check.sh NEXUS-OS-10-amd64.iso}"

[ -f "$ISO" ] || { echo "FALLO: no existe $ISO" >&2; exit 2; }

for herramienta in xorriso unsquashfs; do
  command -v "$herramienta" >/dev/null 2>&1 || { echo "FALLO: falta $herramienta" >&2; exit 2; }
done

if [ "$(id -u)" != "0" ]; then
  echo "AVISO: hace falta root para entrar en el sistema de la ISO; no se comprueba"
  exit 0
fi

TMPD="$(mktemp -d)"
limpiar() {
  for punto in dev proc; do
    umount -l "$TMPD/raiz/$punto" 2>/dev/null || true
  done
  rm -rf "$TMPD"
}
trap limpiar EXIT

echo "--- extrayendo el sistema de la ISO ---"
if ! xorriso -osirrox on -indev "$ISO" -extract /live/filesystem.squashfs "$TMPD/fs.squashfs" >"$TMPD/xorriso.out" 2>&1; then
  cat "$TMPD/xorriso.out" >&2
  echo "FALLO: no pude extraer /live/filesystem.squashfs"
  exit 1
fi
if ! unsquashfs -d "$TMPD/raiz" "$TMPD/fs.squashfs" >"$TMPD/unsquashfs.out" 2>&1; then
  tail -n 20 "$TMPD/unsquashfs.out" >&2
  echo "FALLO: no pude descomprimir el sistema de archivos"
  exit 1
fi

cp /etc/resolv.conf "$TMPD/raiz/etc/resolv.conf" 2>/dev/null || true
mount --bind /dev "$TMPD/raiz/dev" 2>/dev/null || true
mount -t proc proc "$TMPD/raiz/proc" 2>/dev/null || true

echo "--- fuentes de paquetes dentro de la ISO ---"
chroot "$TMPD/raiz" /bin/sh -c 'ls /etc/apt/sources.list.d 2>/dev/null; grep -v "^#" /etc/apt/sources.list 2>/dev/null | grep -v "^$" | head -n 5' || true

echo "--- apt-get update dentro de la ISO ---"
if timeout 600 chroot "$TMPD/raiz" /bin/sh -c 'DEBIAN_FRONTEND=noninteractive apt-get update -qq' >"$TMPD/update.out" 2>&1; then
  echo "OK: apt-get update funciona dentro de la ISO"
else
  tail -n 20 "$TMPD/update.out" >&2
  echo "FALLO: apt-get update no funciona dentro de la ISO"
  exit 1
fi

echo "--- simulación de mejora de paquetes ---"
if timeout 300 chroot "$TMPD/raiz" /bin/sh -c 'DEBIAN_FRONTEND=noninteractive apt-get -s -y upgrade' >"$TMPD/upgrade.out" 2>&1; then
  CUENTA="$(grep -c '^Inst ' "$TMPD/upgrade.out" || true)"
  echo "OK: la simulación de mejora se resuelve; $CUENTA paquetes se actualizarían"
else
  tail -n 20 "$TMPD/upgrade.out" >&2
  echo "FALLO: la simulación de mejora no se resuelve"
  exit 1
fi

echo "resumen: el sistema de la ISO puede consultar los repositorios y resolver una mejora"
