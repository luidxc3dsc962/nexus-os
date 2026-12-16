#!/usr/bin/env bash
# Comprueba que la ISO tiene estructuras de arranque utilizables.
#
# Uso: iso-check.sh <iso>
#
# Revisa el catálogo El Torito y busca cargadores BIOS (isolinux) y UEFI.
# Falla si no hay ninguna imagen de arranque El Torito.

set -u

ISO="${1:-}"

if [ -z "$ISO" ] || [ ! -f "$ISO" ]; then
  echo "FALLO: no encuentro la ISO indicada: ${ISO:-<vacío>}" >&2
  exit 1
fi

if ! command -v xorriso >/dev/null 2>&1; then
  echo "FALLO: falta xorriso" >&2
  exit 1
fi

TORITO="$(xorriso -indev "$ISO" -report_el_torito plain 2>&1)"
AREA="$(xorriso -indev "$ISO" -report_system_area plain 2>&1)"

IMGS="$(printf '%s\n' "$TORITO" | grep -a 'El Torito boot img' || true)"
BIOS="no"
UEFI="no"
printf '%s\n' "$IMGS" | grep -qa 'BIOS' && BIOS="sí"
printf '%s\n' "$IMGS" | grep -qa 'UEFI' && UEFI="sí"

echo "--- catálogo El Torito ---"
printf '%s\n' "$IMGS"
echo "--- área de sistema ---"
printf '%s\n' "$AREA" | head -n 12
echo "BIOS: $BIOS | UEFI: $UEFI"

TMPD="$(mktemp -d)"
LINEAS=""
for cfg in /isolinux/isolinux.cfg /boot/grub/grub.cfg; do
  destino="$TMPD/$(echo "$cfg" | tr '/' '_')"
  if xorriso -osirrox on -indev "$ISO" -extract "$cfg" "$destino" >/dev/null 2>&1; then
    LINEAS="$LINEAS$(grep -aE '^[[:space:]]*(append|linux)' "$destino" | head -n 4)
"
  fi
done

echo "--- líneas de arranque encontradas ---"
if [ -n "$LINEAS" ]; then printf '%s\n' "$LINEAS"; else echo "(no se pudieron leer las configuraciones de arranque)"; fi

echo "--- consola serie en cada cargador ---"
SIN_CONSOLA=0
for cfg in /isolinux/isolinux.cfg /boot/grub/grub.cfg; do
  destino="$TMPD/$(echo "$cfg" | tr '/' '_')"
  if [ ! -f "$destino" ]; then
    echo "$cfg: no encontrado en la ISO"
    SIN_CONSOLA=$((SIN_CONSOLA + 1))
    continue
  fi
  n_consola=$(grep -ac 'console=ttyS0' "$destino" || true)
  n_entradas=$(grep -acE '^[[:space:]]*(append|linux)' "$destino" || true)
  n_serial=$(grep -aciE '^[[:space:]]*(serial|terminal_output|terminal_input)' "$destino" || true)
  echo "$cfg: $n_entradas entradas de arranque, $n_consola con console=ttyS0, $n_serial directivas de terminal serie"
  if [ "$n_entradas" -gt 0 ] && [ "$n_consola" -eq 0 ]; then
    SIN_CONSOLA=$((SIN_CONSOLA + 1))
  fi
done
echo "cargadores sin console=ttyS0 en sus entradas: $SIN_CONSOLA"

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### Estructura de arranque de la ISO"
    echo ""
    echo "| Cargador | Presente |"
    echo "| --- | --- |"
    echo "| BIOS (El Torito) | $BIOS |"
    echo "| UEFI (El Torito) | $UEFI |"
    echo ""
    if [ -n "$LINEAS" ]; then
      echo "Líneas de arranque:"
      echo ""
      echo '```'
      printf '%s\n' "$LINEAS"
      echo '```'
      echo ""
    fi
    if [ "${SIN_CONSOLA:-0}" -gt 0 ]; then
      echo "Cargadores sin \`console=ttyS0\` en sus entradas: ${SIN_CONSOLA}."
      echo ""
    fi
  } >> "$GITHUB_STEP_SUMMARY"
fi

if [ -z "$IMGS" ]; then
  echo "FALLO: la ISO no tiene imágenes de arranque El Torito" >&2
  exit 1
fi

echo "OK: la ISO declara imágenes de arranque"
exit 0
