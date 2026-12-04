#!/usr/bin/env bash
# The ASUS USB-BT600 (RTL8761CU) occasionally stalls its ACL transmit path and
# the kernel kills the link ("link tx timeout / killing stalled connection").
# BlueZ does not always bring the headphone back afterwards, so audio stays
# silent until a manual reconnect. Reconnect on the drop and restore playback.
set -uo pipefail

MAC="${BT_MAC:-2C:BE:EE:87:B4:60}"
SLUG="${MAC//:/_}"
CARD="bluez_card.$SLUG"
SINK="bluez_output.$SLUG.1"
POLL=3

connected() { bluetoothctl info "$MAC" 2>/dev/null | grep -q "Connected: yes"; }

restore_audio() {
  for _ in $(seq 1 10); do
    if pactl list short cards 2>/dev/null | grep -q "$CARD"; then
      pactl set-card-profile "$CARD" a2dp-sink 2>/dev/null
      pactl set-default-sink "$SINK" 2>/dev/null
      return
    fi
    sleep 1
  done
}

was_connected=false
while sleep "$POLL"; do
  if connected; then
    [ "$was_connected" = true ] || restore_audio
    was_connected=true
    continue
  fi

  # Only retry right after a drop, so a powered-off headset is left alone.
  if [ "$was_connected" = true ]; then
    for _ in 1 2 3 4 5; do
      bluetoothctl connect "$MAC" >/dev/null 2>&1
      if connected; then restore_audio; break; fi
      sleep 3
    done
  fi
  was_connected=false
done
