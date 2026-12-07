#!/usr/bin/env bash
# Retakes the appstore screenshots (store/emery_*.png) in the emery emulator with fixed
# readings, so every run shows the same thing. Takes about three minutes, and wipes the
# emulator's data first.
set -euo pipefail
script=$(realpath "$0")
cd "$(dirname "$script")/.."
# Always the flake's current tools, even from a dev shell opened before flake.nix changed
[[ -n ${PEBBLE_DECK_SHELL:-} ]] || PEBBLE_DECK_SHELL=1 exec nix develop -c "$script" "$@"

# The dev shell's alsa-lib needs a newer glibc than qemu's SDL has, so run headless without it
export LD_LIBRARY_PATH= SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy
E="--emulator emery"
delay() { python3 -c "import time; time.sleep($1)"; }
q() { "$@" 2>&1 | { grep -v "new pebble-tool\|Update with\|^$\|N/A%" || true; }; }

pebble clean >/dev/null
pebble build >/dev/null 2>&1 || { pebble build; exit 1; }

# send-app-message only takes numeric keys, and they move whenever messageKeys changes
declare -A KEY
while IFS='=' read -r name num; do KEY[$name]=$num; done < <(
  node -p 'Object.entries(require("./build/js/message_keys.json")).map(e => e.join("=")).join("\n")')

shot() {  # name bpm then send-app-message arguments, with message key names
  local name=$1 bpm=$2 args=() a key
  for a in "${@:3}"; do
    case $a in
      --*) args+=("$a") ;;
      *) key=${a%%=*}
         [[ -n ${KEY[$key]:-} ]] || { echo "No message key $key" >&2; exit 1; }
         args+=("${KEY[$key]}=${a#*=}") ;;
    esac
  done

  pebble kill >/dev/null 2>&1 || true
  q pebble install $E
  delay 15
  q pebble emu-battery $E --percent 76
  q pebble emu-steps $E 8432
  q pebble send-app-message $E "${args[@]}"
  # The sensor only takes a reading now and then, so keep offering one. There's no
  # emu-set-time: once the clock has passed a reading, later ones are ignored until real time
  # catches up, and that survives reboots until `pebble wipe`.
  for _ in $(seq 20); do q pebble emu-heart-rate $E "$bpm"; delay 2; done
  q pebble screenshot $E --no-open "store/$name.png"
}

pebble kill >/dev/null 2>&1 || true
q pebble wipe

# Slots: 1 SYS, 2 PWR, 3 MEM, 4 NAV, 5 BPM, 6 STP, 7 MET, 8 ALT, 10 TZ2, 11 TZ3, 12 LUN
shot emery_1 64 \
  --string "Conditions=12C CLOUDY" Density=high ActiveSlots1=1 ActiveSlots2=2 ActiveSlots3=3 \
    ActiveSlots4=4 ActiveSlots5=5 ActiveSlots6=6 ActiveSlots7=7 ActiveSlots8=10 ActiveSlots9=12 \
    ActiveSlots10=8 \
  --int Alt=1250 BackgroundColor=0 TextColor=$((0x00FFFF)) Tz2Offset=0 Tz3Offset=0
shot emery_2 71 \
  --string "Conditions=9C SHRA" Density=low ActiveSlots1=1 ActiveSlots2=7 ActiveSlots3=5 \
    ActiveSlots4=6 ActiveSlots5=4 ActiveSlots6=2 ActiveSlots7=10 ActiveSlots8=12 \
  --int Alt=1250 BackgroundColor=0 TextColor=$((0x00FF00)) Tz2Offset=-5 Tz3Offset=0
shot emery_3 58 \
  --string "Conditions=-3C SNOW" Density=high ActiveSlots1=1 ActiveSlots2=10 ActiveSlots3=11 \
    ActiveSlots4=7 ActiveSlots5=8 ActiveSlots6=4 ActiveSlots7=6 ActiveSlots8=5 ActiveSlots9=12 \
    ActiveSlots10=2 \
  --int Alt=4300 BackgroundColor=0 TextColor=$((0xFFAA00)) Tz2Offset=9 Tz3Offset=-8

pebble kill >/dev/null 2>&1 || true
echo "Check the BPM line in each: if it says SCANNING..., run this again."
