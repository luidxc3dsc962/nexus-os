#!/usr/bin/env bash
# Prueba de arranque de la ISO de NEXUS OS en QEMU sin KVM (emulación TCG).
#
# Uso: boot-test.sh <iso> [bios|uefi] [segundos]
#
# Etapas que intenta detectar en la consola serie:
#   kernel    -> el kernel arrancó
#   initramfs -> se ejecutó /init del initramfs
#   systemd   -> el espacio de usuario tomó el control
#   grafico   -> lightdm o target gráfico alcanzado
#
# Falla si no hay kernel, si no llega a systemd o si aparece un kernel panic.
# Si llega a systemd pero no a la sesión gráfica, avisa y termina en verde.

set -u

ISO="${1:-}"
MODE="${2:-bios}"
TIMEOUT="${3:-1800}"
WAIT_GREETER="${WAIT_GREETER:-600}"
SIN_SALIDA="${SIN_SALIDA:-300}"

if [ -z "$ISO" ] || [ ! -f "$ISO" ]; then
  echo "FALLO: no encuentro la ISO indicada: ${ISO:-<vacío>}" >&2
  exit 1
fi

if ! command -v qemu-system-x86_64 >/dev/null 2>&1; then
  echo "FALLO: falta qemu-system-x86_64" >&2
  exit 1
fi

WORK="$(mktemp -d)"
LOG="$WORK/serial.log"
QEMU_OUT="$WORK/qemu.out"
: > "$LOG"

MACHINE="pc"
if [ "$MODE" = "uefi" ]; then MACHINE="q35"; fi

ARGS=(
  -machine "$MACHINE"
  -accel tcg,thread=multi
  -cpu max
  -smp 2
  -m 3072
  -cdrom "$ISO"
  -boot d
  -display none
  -serial "file:$LOG"
  -monitor none
  -no-reboot
  -net none
)

if [ "$MODE" = "uefi" ]; then
  CODE=""
  for candidato in /usr/share/OVMF/OVMF_CODE_4M.fd /usr/share/OVMF/OVMF_CODE.fd /usr/share/ovmf/OVMF.fd; do
    if [ -f "$candidato" ]; then CODE="$candidato"; break; fi
  done
  if [ -z "$CODE" ]; then
    echo "FALLO: no encuentro el firmware OVMF (paquete ovmf)" >&2
    exit 1
  fi
  ARGS+=(-drive "if=pflash,format=raw,readonly=on,file=$CODE")
  for vars in /usr/share/OVMF/OVMF_VARS_4M.fd /usr/share/OVMF/OVMF_VARS.fd; do
    if [ -f "$vars" ]; then
      cp "$vars" "$WORK/OVMF_VARS.fd"
      ARGS+=(-drive "if=pflash,format=raw,file=$WORK/OVMF_VARS.fd")
      break
    fi
  done
fi

echo "Arrancando $ISO en QEMU (modo $MODE, sin KVM, límite ${TIMEOUT}s)"
qemu-system-x86_64 "${ARGS[@]}" >"$QEMU_OUT" 2>&1 &
QPID=$!

cleanup() {
  kill "$QPID" 2>/dev/null
  wait "$QPID" 2>/dev/null
}
trap cleanup EXIT

got_kernel=0
got_initramfs=0
got_systemd=0
got_grafico=0
got_panic=0
motivo=""

inicio=$(date +%s)
avisado_kernel=0
avisado_systemd=0

greeter_deadline=0
deadline=$(( $(date +%s) + TIMEOUT ))

while :; do
  if ! kill -0 "$QPID" 2>/dev/null; then
    motivo="qemu terminó por su cuenta"
    break
  fi

  if [ "$got_kernel" -eq 0 ] && grep -qa 'Linux version' "$LOG"; then
    got_kernel=1
    if [ "$avisado_kernel" -eq 0 ]; then
      echo "etapa: kernel arrancado a los $(( $(date +%s) - inicio ))s"; avisado_kernel=1
    fi
  fi
  grep -qa 'Run /init as init process' "$LOG" && got_initramfs=1
  if [ "$got_systemd" -eq 0 ] && grep -qa 'systemd\[1\]' "$LOG"; then
    got_systemd=1
    if [ "$avisado_systemd" -eq 0 ]; then
      echo "etapa: systemd a los $(( $(date +%s) - inicio ))s"; avisado_systemd=1
    fi
  fi
  if grep -qaEi 'lightdm|Reached target graphical' "$LOG"; then got_grafico=1; fi
  if grep -qa 'Kernel panic' "$LOG"; then got_panic=1; motivo="kernel panic"; break; fi

  if [ "$got_grafico" -eq 1 ]; then
    motivo="sesión gráfica detectada"
    break
  fi

  ahora=$(date +%s)
  if [ "$got_kernel" -eq 0 ] && [ "$(( ahora - inicio ))" -ge "$SIN_SALIDA" ]; then
    motivo="sin salida de kernel en consola serie tras ${SIN_SALIDA}s"
    break
  fi
  if [ "$got_systemd" -eq 1 ] && [ "$greeter_deadline" -eq 0 ]; then
    greeter_deadline=$(( ahora + WAIT_GREETER ))
  fi
  if [ "$greeter_deadline" -gt 0 ] && [ "$ahora" -ge "$greeter_deadline" ]; then
    motivo="sin sesión gráfica tras ${WAIT_GREETER}s desde systemd"
    break
  fi
  if [ "$ahora" -ge "$deadline" ]; then
    motivo="límite de ${TIMEOUT}s agotado"
    break
  fi

  sleep 5
done

cleanup
trap - EXIT

estado_de() { if [ "$1" -eq 1 ]; then echo "sí"; else echo "no"; fi; }

echo "--- etapas detectadas (modo $MODE) ---"
echo "kernel:    $(estado_de "$got_kernel")"
echo "initramfs: $(estado_de "$got_initramfs")"
echo "systemd:   $(estado_de "$got_systemd")"
echo "grafico:   $(estado_de "$got_grafico")"
echo "motivo de parada: ${motivo:-desconocido}"

if [ -s "$LOG" ]; then
  echo "--- últimas líneas de la consola serie ---"
  tail -n 30 "$LOG"
else
  echo "--- la consola serie no recibió nada ---"
fi

if [ -s "$QEMU_OUT" ]; then
  echo "--- salida de qemu ---"
  tail -n 20 "$QEMU_OUT"
fi

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### Prueba de arranque QEMU ($MODE)"
    echo ""
    echo "| Etapa | Detectada |"
    echo "| --- | --- |"
    echo "| kernel | $(estado_de "$got_kernel") |"
    echo "| initramfs | $(estado_de "$got_initramfs") |"
    echo "| systemd | $(estado_de "$got_systemd") |"
    echo "| sesión gráfica | $(estado_de "$got_grafico") |"
    echo ""
    echo "Parada: ${motivo:-desconocido}"
    echo ""
  } >> "$GITHUB_STEP_SUMMARY"
fi

if [ "$got_panic" -eq 1 ]; then
  echo "FALLO: kernel panic durante el arranque" >&2
  exit 1
fi

if [ "$got_kernel" -eq 0 ]; then
  echo "FALLO: la ISO no llegó a arrancar el kernel" >&2
  exit 1
fi

if [ "$got_systemd" -eq 0 ]; then
  echo "FALLO: arrancó el kernel pero no se llegó al espacio de usuario" >&2
  exit 1
fi

if [ "$got_grafico" -eq 0 ]; then
  echo "::warning::Arranque hasta systemd correcto, pero sin sesión gráfica en el tiempo de espera"
fi

echo "OK: arranque hasta espacio de usuario en modo $MODE"
exit 0
