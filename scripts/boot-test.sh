#!/usr/bin/env bash
# Prueba de arranque de la ISO de NEXUS OS en QEMU sin KVM (emulación TCG).
#
# Uso: boot-test.sh <iso> [directo|bios|uefi] [segundos]
#
#   directo -> arranca el kernel e initrd que contiene la ISO, con el CD de la ISO
#              conectado, y parámetros de consola serie controlados por la prueba.
#              Comprueba kernel, initramfs, espacio de usuario y sesión gráfica.
#   bios    -> arranca la ISO como CD con firmware BIOS. Diagnóstico.
#   uefi    -> arranca la ISO como CD con firmware UEFI (OVMF). Diagnóstico.
#
# Falla si no hay kernel, si no llega a systemd o si aparece un kernel panic.
# Si llega a systemd pero no a la sesión gráfica, avisa y termina en verde.

set -u

ISO="${1:-}"
MODE="${2:-directo}"
TIMEOUT="${3:-1200}"
WAIT_GREETER="${WAIT_GREETER:-600}"
SIN_SALIDA="${SIN_SALIDA:-300}"
PULSAR="${PULSAR:-0}"

GRAF_RE='Started .*lightdm|lightdm.*[Gg]reeter|Reached target .*[Gg]raphical|Xorg|xfwm4'

APPEND="boot=live components hostname=nexus-os username=nexus console=tty0 console=ttyS0,115200n8 nexus.diag"

echo_error() { echo "FALLO: $*" >&2; exit 1; }

[ -n "$ISO" ] && [ -f "$ISO" ] || echo_error "no encuentro la ISO indicada: ${ISO:-<vacío>}"
command -v qemu-system-x86_64 >/dev/null 2>&1 || echo_error "falta qemu-system-x86_64"

WORK="$(mktemp -d)"
LOG="$WORK/serial.log"
QEMU_OUT="$WORK/qemu.out"
MON="$WORK/monitor.sock"
VGA="$WORK/vga.bin"
VGA_PRE="$WORK/vga-antes.bin"
BLOQUES="$WORK/blockstats.txt"
: > "$LOG"

# Habla con el monitor de QEMU, si hay socket y socat.
hay_monitor() { [ -S "$MON" ] && command -v socat >/dev/null 2>&1; }
mon() { hay_monitor || return 0; printf '%s\n' "$@" | timeout 10 socat - "UNIX-CONNECT:$MON" >/dev/null 2>&1 || true; }
mon_out() { hay_monitor || return 0; printf '%s\n' "$@" | timeout 10 socat - "UNIX-CONNECT:$MON" 2>/dev/null || true; }

esperar_archivo() { # archivo, segundos
  i=0
  while [ "$i" -lt "$2" ] && [ ! -s "$1" ]; do sleep 1; i=$((i + 1)); done
}

# Guarda la memoria de texto de la tarjeta VGA (0xb8000) y la traduce a texto.
# En los modos con firmware sirve para ver qué cargador se ejecutó y qué dijo,
# aunque no escriba nada en la consola serie.
volcar_pantalla_texto() {
  archivo="${1:-$VGA}"
  if [ ! -s "$archivo" ]; then
    echo "(no se pudo guardar la memoria de vídeo)"
    return
  fi
  od -An -v -tu1 "$archivo" | tr -s ' ' '\n' | grep -v '^$' | awk '
    { b[NR-1]=$1 }
    END {
      lineas=0
      for (r=0; r<25; r++) {
        linea=""
        for (c=0; c<80; c++) {
          v=b[r*160 + c*2]
          if (v>=32 && v<127) linea=linea sprintf("%c", v); else linea=linea " "
        }
        sub(/[ ]+$/, "", linea)
        if (linea != "") { print linea; lineas++ }
      }
      if (lineas==0) print "(pantalla de texto vacía)"
    }'
}


COMUNES=(
  -accel tcg,thread=multi
  -cpu max
  -smp 2
  -m 3072
  -cdrom "$ISO"
  -display none
  -serial "file:$LOG"
  -no-reboot
  -net none
)

# Los modos de firmware usan la misma tarjeta que la prueba gráfica ya
# verificada, para que su veredicto gráfico sea comparable.
GPU=(-vga none -device virtio-vga)
if [ "$MODE" != "directo" ] && ! qemu-system-x86_64 -device help 2>&1 | grep -qw "virtio-vga"; then
  echo "::warning::este QEMU no lista virtio-vga; los modos de firmware podrían no dar gráficos"
fi

if [ "$MODE" = "directo" ]; then
  command -v xorriso >/dev/null 2>&1 || echo_error "falta xorriso para extraer kernel e initrd"
  KERNEL="$WORK/vmlinuz"
  INITRD="$WORK/initrd.img"
  if ! xorriso -osirrox on -indev "$ISO" \
        -extract /live/vmlinuz "$KERNEL" \
        -extract /live/initrd.img "$INITRD" >"$WORK/xorriso.out" 2>&1; then
    cat "$WORK/xorriso.out" >&2
    echo_error "no pude extraer /live/vmlinuz e /live/initrd.img de la ISO"
  fi
  [ -s "$KERNEL" ] && [ -s "$INITRD" ] || echo_error "kernel o initrd vacíos dentro de la ISO"
  ARGS=(-machine pc "${COMUNES[@]}" -monitor none -vga none -device virtio-vga -kernel "$KERNEL" -initrd "$INITRD" -append "$APPEND")
  # La tarjeta emulada debe dar KMS a Xorg; virtio-vga lo hace, la VGA por
  # defecto no. Avisamos si este QEMU no la conoce.
  if qemu-system-x86_64 -device help 2>&1 | grep -qw "virtio-vga"; then
    echo "tarjeta emulada: virtio-vga"
  else
    echo "::warning::este QEMU no lista virtio-vga; la sesión gráfica podría no arrancar"
  fi
elif [ "$MODE" = "uefi" ]; then
  CODE=""
  for candidato in /usr/share/OVMF/OVMF_CODE_4M.fd /usr/share/OVMF/OVMF_CODE.fd /usr/share/ovmf/OVMF.fd; do
    if [ -f "$candidato" ]; then CODE="$candidato"; break; fi
  done
  [ -n "$CODE" ] || echo_error "no encuentro el firmware OVMF (paquete ovmf)"
  ARGS=(-machine q35 "${COMUNES[@]}" -boot d -monitor "unix:$MON,server=on,wait=off" "${GPU[@]}" -drive "if=pflash,format=raw,readonly=on,file=$CODE")
  for vars in /usr/share/OVMF/OVMF_VARS_4M.fd /usr/share/OVMF/OVMF_VARS.fd; do
    if [ -f "$vars" ]; then
      cp "$vars" "$WORK/OVMF_VARS.fd"
      ARGS+=(-drive "if=pflash,format=raw,file=$WORK/OVMF_VARS.fd")
      break
    fi
  done
else
  ARGS=(-machine pc "${COMUNES[@]}" -boot d -monitor "unix:$MON,server=on,wait=off" "${GPU[@]}")
  echo "monitor: socat=$(command -v socat >/dev/null 2>&1 && echo sí || echo no)"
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
sin_medio=0
teclas=0
motivo=""
linea_graf=""

# El bloque de diagnóstico lo escribe la propia prueba dentro del sistema
# arrancado; no debe contar como prueba de sesión gráfica.
consola_previa() { awk '/=== nexus-diag ===/{exit} {print}' "$LOG" 2>/dev/null; }

# Evidencia desde dentro del sistema arrancado: nexus-diag.service escribe
# líneas "NEXUS-DIAG clave=valor" en la consola serie cuando la prueba pasa
# nexus.diag en la línea de comandos.
ver_diag() {
  # La consola serie añade \r y colores; hay que limpiarlos antes de comparar.
  tr -d '\r' < "$LOG" 2>/dev/null \
    | sed 's/\x1b\[[0-9;]*[A-Za-z]//g' \
    | grep -ao "NEXUS-DIAG $1=[^[:space:]]*" \
    | tail -n 1 | cut -d= -f2-
}

inicio=$(date +%s)
greeter_deadline=0
fin_graf=0
deadline=$(( inicio + TIMEOUT ))

while :; do
  if ! kill -0 "$QPID" 2>/dev/null; then
    motivo="qemu terminó por su cuenta"
    break
  fi

  if [ "$got_kernel" -eq 0 ] && grep -qa 'Linux version' "$LOG"; then
    got_kernel=1
    echo "etapa: kernel arrancado a los $(( $(date +%s) - inicio ))s"
  fi
  grep -qa 'Run /init as init process' "$LOG" && got_initramfs=1
  if [ "$got_systemd" -eq 0 ] && grep -qa 'systemd\[1\]' "$LOG"; then
    got_systemd=1
    echo "etapa: systemd a los $(( $(date +%s) - inicio ))s"
  fi
  if [ "$got_grafico" -eq 0 ] && consola_previa | grep -qaE "$GRAF_RE"; then
    got_grafico=1
    linea_graf="$(consola_previa | grep -m1 -aE "$GRAF_RE" | tr -d '\r' | cut -c1-160)"
  fi
  if [ "$got_grafico" -eq 0 ]; then
    diag_lightdm="$(ver_diag lightdm)"
    diag_xorg="$(ver_diag xorg)"
    if [ "$diag_lightdm" = "active" ] && [ "$diag_xorg" = "si" ]; then
      got_grafico=1
      linea_graf="diagnóstico del sistema: lightdm=$diag_lightdm xorg=$diag_xorg greeter=$(ver_diag greeter) sesion=$(ver_diag sesion) xfwm=$(ver_diag xfwm)"
    fi
  fi
  if grep -qa 'Kernel panic' "$LOG"; then got_panic=1; motivo="kernel panic"; break; fi
  if grep -qa 'Unable to find a medium' "$LOG"; then sin_medio=1; motivo="live-boot no encontró el sistema de archivos"; break; fi

  if [ "$got_grafico" -eq 1 ]; then
    # El diagnóstico escribe muchas líneas seguidas; si se apaga QEMU en el
    # mismo instante se pierden las últimas. Se deja un margen corto.
    ahora_graf=$(date +%s)
    if [ "$fin_graf" -eq 0 ]; then
      fin_graf=$(( ahora_graf + 8 ))
      echo "sesión gráfica vista; 8s de margen para que el diagnóstico termine de escribir"
    fi
    if [ "$ahora_graf" -ge "$fin_graf" ]; then
      motivo="sesión gráfica detectada"
      break
    fi
  fi

  ahora=$(date +%s)
  if [ "$MODE" != "directo" ] && [ "$teclas" -eq 0 ] && [ "$(( ahora - inicio ))" -ge 25 ]; then
    echo "monitor a los $(( ahora - inicio ))s: socket=$([ -S "$MON" ] && echo sí || echo no)"
    mon "pmemsave 0xb8000 4096 $VGA_PRE"
    esperar_archivo "$VGA_PRE" 3
    teclas=1
    if [ "$PULSAR" = "1" ]; then
      mon "sendkey ret"
      echo "tecla Enter enviada al cargador a los $(( ahora - inicio ))s"
    else
      echo "no se envía ninguna tecla (PULSAR=0)"
    fi
  fi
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

if hay_monitor; then
  mon "pmemsave 0xb8000 4096 $VGA"
  esperar_archivo "$VGA" 5
  mon_out "info blockstats" > "$BLOQUES" 2>/dev/null || true
fi

echo "--- etapas detectadas (modo $MODE) ---"
echo "kernel:    $(estado_de "$got_kernel")"
echo "initramfs: $(estado_de "$got_initramfs")"
echo "systemd:   $(estado_de "$got_systemd")"
echo "grafico:   $(estado_de "$got_grafico")"
if [ -n "$linea_graf" ]; then echo "linea de escritorio: $linea_graf"; fi
echo "motivo de parada: ${motivo:-desconocido}"

if [ -s "$LOG" ]; then
  echo "--- últimas líneas de la consola serie ---"
  tail -n 30 "$LOG"
else
  echo "--- la consola serie no recibió nada ---"
fi

if [ "$MODE" != "directo" ]; then
  echo "--- pantalla de texto antes de enviar teclas (${VGA_PRE}) ---"
  volcar_pantalla_texto "$VGA_PRE"
  echo "--- pantalla de texto al terminar (${VGA}) ---"
  volcar_pantalla_texto "$VGA"
  if [ -s "$BLOQUES" ]; then
    echo "--- lecturas del CD según el monitor de QEMU ---"
    grep -aE "rd_bytes|cd" "$BLOQUES" | head -n 12 || true
  fi
fi

if [ "$got_grafico" -eq 0 ] && [ -s "$LOG" ]; then
  if grep -aqiE 'virtio' "$LOG"; then
    echo "tarjeta virtio vista por el kernel: sí"
  else
    echo "tarjeta virtio vista por el kernel: no"
  fi
  if grep -aq '=== nexus-diag ===' "$LOG"; then
    echo "--- diagnóstico del escritorio (desde el sistema arrancado) ---"
    sed -n '/=== nexus-diag ===/,/--- fin nexus-diag ---/p' "$LOG" \
      | sed 's/\x1b\[[0-9;]*m//g' | head -n 150
  fi
  echo "--- rastro de escritorio (lightdm, Xorg, drm) ---"
  rastro="$(grep -aiE 'lightdm|xorg|modeset|glamor|drm|virtio_gpu' "$LOG" | tail -n 15 || true)"
  if [ -n "$rastro" ]; then
    printf '%s\n' "$rastro"
  else
    echo "(no hay ninguna línea de lightdm, Xorg ni drm en la consola serie)"
  fi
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
    if [ -n "$linea_graf" ]; then echo "| línea detectada | \`$(printf '%s' "$linea_graf" | tr '`' "'")\` |"; fi
    echo ""
    echo "Parada: ${motivo:-desconocido}"
    echo ""
  } >> "$GITHUB_STEP_SUMMARY"
fi

if [ "$got_panic" -eq 1 ]; then echo_error "kernel panic durante el arranque"; fi
if [ "$sin_medio" -eq 1 ]; then echo_error "live-boot no encontró el sistema de archivos de la ISO"; fi
if [ "$got_kernel" -eq 0 ]; then echo_error "la ISO no llegó a arrancar el kernel"; fi
if [ "$got_systemd" -eq 0 ]; then echo_error "arrancó el kernel pero no se llegó al espacio de usuario"; fi

if [ "$got_grafico" -eq 0 ]; then
  echo "::warning::Arranque hasta systemd correcto, pero sin sesión gráfica en el tiempo de espera"
fi

echo "OK: arranque hasta espacio de usuario en modo $MODE"
exit 0
