#!/usr/bin/env bash
# bt-audio-watch -- keep the ASUS USB-BT600 (RTL8761CU) -> Nothing Headphone (1)
# and CMF Buds Pro 2 audio paths alive.
#
# Three failure modes seen on this machine:
#   1. Link stall: "link tx timeout / killing stalled connection" in the kernel.
#      The device vanishes and the sink goes with it.
#   2. Silent stall: the sink stays RUNNING and the kernel logs nothing, but no
#      audio reaches the device. Caught by an L2CAP round trip to the device's
#      SDP port, which travels the same ACL as A2DP.
#   3. Dead transport: PipeWire thinks it is playing while BlueZ still reports
#      the MediaTransport as "active"/"idle" mismatch, so nothing is actually
#      going out.
#
# Recovery cycles the card profile (off -> chosen) so WirePlumber acquires a
# fresh transport, then re-asserts the default sink, the saved raw volume and
# the stream targets. The volume is never set to a value of its own choosing:
# it is saved as a raw integer and restored verbatim.
#
# Both devices are watched. The Nothing Headphone (1) is also reconnected on
# startup; the earbuds are only reconnected after a drop while they were
# connected (starting the watcher must not wake them in the case). The default
# sink and stream move only happens when the sink is the current default, was
# the default before the drop, or no other bluez_output sink exists, so one
# device coming back never steals audio from the other.
#
# The codec lives per device in ~/.config/bt-audio-watch/profile.<MAC with _>
# (the headphone still falls back to the legacy single-device `profile` file),
# so recovery always rebuilds the codec you picked instead of WirePlumber's
# highest priority one. Both default to SBC:
#   bt-audio-watch.sh set-profile a2dp-sink-sbc              # headphone
#   bt-audio-watch.sh set-profile a2dp-sink-sbc 3C:B0:ED:3A:B4:DC
# Profiles: a2dp-sink (AAC), a2dp-sink-sbc (SBC), a2dp-sink-sbc_xq.
set -uo pipefail

POLL=2
PROBE_EVERY=20
CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/bt-audio-watch"
LEGACY_PROFILE_CONF="$CONF_DIR/profile"
DEFAULT_PROFILE="a2dp-sink-sbc"
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}"
HEADPHONE_SLUG="2C_BE_EE_87_B4_60"
BUDS_SLUG="3C_B0_ED_3A_B4_DC"

# Space-separated MAC list; BT_MAC keeps the old single-device override.
SINGLE_OVERRIDE=false
if [ -n "${BT_MACS:-}" ]; then
  read -r -a MACS <<< "$BT_MACS"
elif [ -n "${BT_MAC:-}" ]; then
  MACS=("$BT_MAC")
  SINGLE_OVERRIDE=true
else
  MACS=("2C:BE:EE:87:B4:60" "3C:B0:ED:3A:B4:DC")
fi

declare -A MAC_OF SLUG_OF CARD_OF SINK_OF STATE_OF
declare -A WAS_CONNECTED LAST_RESET LAST_PROBE LAST_PROFILE_FIX DEAD_PROBES
declare -A BAD_TRANSPORT WAS_DEFAULT AUTOCONNECT
ORDER=()

add_device() {
  local mac="$1" slug
  slug="${mac//:/_}"
  MAC_OF[$slug]="$mac"
  SLUG_OF[$mac]="$slug"
  CARD_OF[$slug]="bluez_card.$slug"
  SINK_OF[$slug]="bluez_output.$slug.1"
  STATE_OF[$slug]="$RUNTIME_DIR/bt-audio-watch.$slug.volume"
  WAS_CONNECTED[$slug]=false
  LAST_RESET[$slug]=0
  LAST_PROBE[$slug]=0
  LAST_PROFILE_FIX[$slug]=0
  DEAD_PROBES[$slug]=0
  BAD_TRANSPORT[$slug]=0
  WAS_DEFAULT[$slug]=false
  AUTOCONNECT[$slug]=false
  ORDER+=("$slug")
}

for _mac in "${MACS[@]}"; do
  [ -n "$_mac" ] && add_device "$_mac"
done
unset _mac
if [ "${#ORDER[@]}" -eq 0 ]; then
  echo "no Bluetooth devices configured (BT_MACS/BT_MAC are empty)" >&2
  exit 2
fi
# The headphone is the device that should be reconnected at login; earbuds
# only reconnect after a drop. A single-device override keeps the old
# reconnect-on-start behaviour for that device.
if [ -n "${MAC_OF[$HEADPHONE_SLUG]:-}" ]; then
  AUTOCONNECT[$HEADPHONE_SLUG]=true
fi
if [ "$SINGLE_OVERRIDE" = true ]; then
  AUTOCONNECT[${ORDER[0]}]=true
fi

log() { printf '[%s] %s\n' "$(date +%T)" "$*" >&2; }

label() {
  local d="$1"
  case "$d" in
    "$HEADPHONE_SLUG") printf 'headphone' ;;
    "$BUDS_SLUG") printf 'buds' ;;
    *) printf '%s' "${MAC_OF[$d]}" ;;
  esac
}

connected() { timeout 5 bluetoothctl info "${MAC_OF[$1]}" 2>/dev/null | grep -q "Connected: yes"; }
sink_present() { pactl list short sinks 2>/dev/null | awk '{print $2}' | grep -qx "${SINK_OF[$1]}"; }
sink_state() { pactl list short sinks 2>/dev/null | awk -v s="${SINK_OF[$1]}" '$2==s{print $NF}'; }
streaming() { [ "$(sink_state "$1")" = "RUNNING" ] && pactl list sink-inputs 2>/dev/null | grep -q "Corked: no"; }

active_profile() {
  pactl list cards 2>/dev/null | awk -v c="${CARD_OF[$1]}" '
    $0 ~ ("Name: " c "$") { f=1 }
    f && /Active Profile:/ { sub(/.*Active Profile: /, ""); print; exit }'
}

desired_profile() {
  local d="$1" p f
  f="$CONF_DIR/profile.$d"
  # The legacy single-device file still applies to the headphone.
  if [ ! -f "$f" ] && [ "$d" = "$HEADPHONE_SLUG" ]; then
    f="$LEGACY_PROFILE_CONF"
  fi
  p=$(cat "$f" 2>/dev/null)
  case "$p" in
    a2dp-sink|a2dp-sink-sbc|a2dp-sink-sbc_xq) printf '%s' "$p" ;;
    *) printf '%s' "$DEFAULT_PROFILE" ;;
  esac
}

# WirePlumber picks the highest priority profile (AAC) whenever the card is
# recreated, so the chosen profile has to be applied and then verified.
apply_profile() {
  local d="$1" want got i
  want=$(desired_profile "$d")
  for i in 1 2 3 4 5; do
    pactl set-card-profile "${CARD_OF[$d]}" "$want" 2>/dev/null
    sleep 1
    got=$(active_profile "$d")
    [ "$got" = "$want" ] && return 0
  done
  log "$(label "$d"): could not select $want (active: ${got:-none})"
  return 1
}

raw_volume() { pactl get-sink-volume "${SINK_OF[$1]}" 2>/dev/null | grep -oE 'front-left: [0-9]+' | head -1 | awk '{print $2}'; }
save_volume() { local v; v=$(raw_volume "$1"); [ -n "$v" ] && echo "$v" > "${STATE_OF[$1]}"; }
restore_volume() { [ -s "${STATE_OF[$1]}" ] && pactl set-sink-volume "${SINK_OF[$1]}" "$(cat "${STATE_OF[$1]}")" 2>/dev/null; }

move_streams() {
  local d="$1" i
  for i in $(pactl list short sink-inputs 2>/dev/null | awk '{print $1}'); do
    pactl move-sink-input "$i" "${SINK_OF[$d]}" 2>/dev/null
  done
}

is_default_sink() { [ "$(pactl get-default-sink 2>/dev/null)" = "${SINK_OF[$1]}" ]; }
other_bluez_sink() {
  pactl list short sinks 2>/dev/null \
    | awk -v s="${SINK_OF[$1]}" '$2 ~ /^bluez_output\./ && $2 != s { found=1 } END { exit !found }'
}

# Never steal the default sink / playing streams from another Bluetooth device.
should_claim_default() {
  local d="$1"
  is_default_sink "$d" && return 0
  [ "${WAS_DEFAULT[$d]}" = true ] && return 0
  ! other_bluez_sink "$d"
}

# Air-side liveness: connecting to SDP (PSM 1) needs an ACL round trip.
acl_alive() {
  python3 - "${MAC_OF[$1]}" <<'PY' 2>/dev/null
import socket, sys
s = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_SEQPACKET, socket.BTPROTO_L2CAP)
s.settimeout(3)
try:
    s.connect((sys.argv[1], 1))
except OSError:
    sys.exit(1)
finally:
    s.close()
PY
}

# BlueZ still has a transport for the device? Its State is "active" only while
# audio is actually being handed to the controller.
transport_state() {
  local d="$1" p
  p=$(timeout 5 busctl --system call org.bluez / org.freedesktop.DBus.ObjectManager \
        GetManagedObjects 2>/dev/null | grep -oE "/org/bluez/hci0/dev_$d/sep[0-9]+/fd[0-9]+" | head -1)
  [ -n "$p" ] || return 0
  timeout 5 busctl --system get-property org.bluez "$p" org.bluez.MediaTransport1 State 2>/dev/null \
    | grep -oE '"[a-z]+"$' | tr -d '"'
}

# bluetoothctl connect blocks until BlueZ answers, so bound it.
reconnect() {
  local d="$1" i
  for i in 1 2 3 4 5; do
    timeout 15 bluetoothctl connect "${MAC_OF[$d]}" >/dev/null 2>&1
    connected "$d" && return 0
  done
  return 1
}

restore_audio() {
  local d="$1" i
  for i in $(seq 1 10); do
    if pactl list short cards 2>/dev/null | grep -q "${CARD_OF[$d]}"; then
      apply_profile "$d"
      if should_claim_default "$d"; then
        pactl set-default-sink "${SINK_OF[$d]}" 2>/dev/null
        WAS_DEFAULT[$d]=true
        restore_volume "$d"
        move_streams "$d"
      else
        restore_volume "$d"
      fi
      return 0
    fi
    sleep 1
  done
  log "$(label "$d"): card ${CARD_OF[$d]} never appeared"
  return 1
}

# Cycling the profile makes PipeWire Acquire a fresh transport on the endpoint.
reset_transport() {
  local d="$1" s
  log "$(label "$d"): resetting transport (codec $(desired_profile "$d"))"
  sink_present "$d" && save_volume "$d"
  pactl set-card-profile "${CARD_OF[$d]}" off 2>/dev/null
  sleep 2
  if ! apply_profile "$d"; then
    log "$(label "$d"): profile apply failed, bouncing the link"
    timeout 10 bluetoothctl disconnect "${MAC_OF[$d]}" >/dev/null 2>&1
    sleep 2
    reconnect "$d"
    sleep 2
    apply_profile "$d" || log "$(label "$d"): profile still not applied"
  fi
  sleep 2
  if sink_present "$d"; then
    if should_claim_default "$d"; then
      pactl set-default-sink "${SINK_OF[$d]}" 2>/dev/null
      WAS_DEFAULT[$d]=true
      restore_volume "$d"
      move_streams "$d"
    else
      restore_volume "$d"
    fi
  else
    log "$(label "$d"): no sink after reset"
  fi
  s=$(sink_state "$d")
  log "$(label "$d"): reset done: profile=$(active_profile "$d") sink=${s:-absent} vol=$(raw_volume "$d")"
}

after_reconnect() {
  local d="$1"
  restore_audio "$d"
  sleep 1
  sink_present "$d" || reset_transport "$d"
}

case "${1:-}" in
  set-profile)
    p="${2:-}"
    mac="${3:-${MACS[0]}}"
    slug="${mac//:/_}"
    case "$p" in
      a2dp-sink|a2dp-sink-sbc|a2dp-sink-sbc_xq) ;;
      *) echo "usage: $0 set-profile a2dp-sink|a2dp-sink-sbc|a2dp-sink-sbc_xq [MAC]" >&2; exit 2 ;;
    esac
    if [ -z "${MAC_OF[$slug]:-}" ]; then
      echo "unknown device $mac (watched: ${MACS[*]})" >&2
      exit 2
    fi
    mkdir -p "$CONF_DIR"
    printf '%s\n' "$p" > "$CONF_DIR/profile.$slug"
    log "$(label "$slug"): codec preference set to $p"
    if [ -n "$(active_profile "$slug")" ]; then
      apply_profile "$slug"
      exit $?
    fi
    exit 0
    ;;
esac

# At login this unit starts before the audio server exists; every pactl call
# would fail and a recovery could leave the card at profile "off".
for _ in $(seq 1 60); do
  pactl info >/dev/null 2>&1 && break
  sleep 1
done

for d in "${ORDER[@]}"; do
  log "$(label "$d"): start: codec=$(desired_profile "$d") connected=$(connected "$d" && echo yes || echo no)"
done
log "start: audio=$([ -n "$(pactl info 2>/dev/null)" ] && echo up || echo down)"

# A dropped link outlives a service restart, so recover on start too.
for d in "${ORDER[@]}"; do
  if connected "$d"; then
    WAS_CONNECTED[$d]=true
    restore_audio "$d"
  elif [ "${AUTOCONNECT[$d]}" = true ] && reconnect "$d"; then
    WAS_CONNECTED[$d]=true
    after_reconnect "$d"
  fi
done

while sleep "$POLL"; do
  now=$(date +%s)
  for d in "${ORDER[@]}"; do
    lbl="$(label "$d")"

    if ! connected "$d"; then
      if [ "${WAS_CONNECTED[$d]}" = true ]; then
        log "$lbl: link down"
        if reconnect "$d"; then
          log "$lbl: link reconnected"
          after_reconnect "$d"
          DEAD_PROBES[$d]=0
          BAD_TRANSPORT[$d]=0
        else
          log "$lbl: reconnect failed"
        fi
      fi
      WAS_CONNECTED[$d]=false
      continue
    fi

    if [ "${WAS_CONNECTED[$d]}" = false ]; then
      log "$lbl: link up"
      after_reconnect "$d"
      DEAD_PROBES[$d]=0
      BAD_TRANSPORT[$d]=0
      WAS_CONNECTED[$d]=true
      continue
    fi

    ap=$(active_profile "$d")

    # On a call the profile is HFP on purpose; do not yank it back to A2DP.
    case "$ap" in
      headset-*) save_volume "$d"; continue ;;
    esac

    if ! sink_present "$d"; then
      if [ $((now - LAST_RESET[$d])) -ge 30 ]; then
        LAST_RESET[$d]=$now
        log "$lbl: sink missing while connected (profile=${ap:-none})"
        reset_transport "$d"
      fi
      continue
    fi

    if is_default_sink "$d"; then
      WAS_DEFAULT[$d]=true
    fi
    save_volume "$d"

    # Re-assert the chosen codec, but never fight a manual switch more than
    # every 15s, and never while the user is on a call.
    if [ -n "$ap" ] && [ "$ap" != "$(desired_profile "$d")" ] && [ $((now - LAST_PROFILE_FIX[$d])) -ge 15 ]; then
      LAST_PROFILE_FIX[$d]=$now
      log "$lbl: profile drifted to $ap, re-applying $(desired_profile "$d")"
      apply_profile "$d" || log "$lbl: re-apply did not stick"
      sleep 2
    fi

    if streaming "$d" && [ $((now - LAST_PROBE[$d])) -ge "$PROBE_EVERY" ]; then
      LAST_PROBE[$d]=$now
      t0=$(date +%s%N)
      if acl_alive "$d"; then
        DEAD_PROBES[$d]=0
        ts=$(transport_state "$d")
        if [ "$ts" = "active" ]; then
          BAD_TRANSPORT[$d]=0
        else
          BAD_TRANSPORT[$d]=$((BAD_TRANSPORT[$d] + 1))
          log "$lbl: sink RUNNING but transport state=${ts:-unknown} (${BAD_TRANSPORT[$d]}/2)"
          if [ "${BAD_TRANSPORT[$d]}" -ge 2 ]; then
            BAD_TRANSPORT[$d]=0
            LAST_RESET[$d]=$(date +%s)
            log "$lbl: rebuilding on stale transport"
            reset_transport "$d"
          fi
        fi
        ms=$(( ($(date +%s%N) - t0) / 1000000 ))
        [ "$ms" -gt 700 ] && log "$lbl: ACL probe slow: ${ms}ms"
      else
        DEAD_PROBES[$d]=$((DEAD_PROBES[$d] + 1))
        log "$lbl: ACL probe failed (${DEAD_PROBES[$d]}/2)"
        if [ "${DEAD_PROBES[$d]}" -ge 2 ]; then
          DEAD_PROBES[$d]=0
          LAST_RESET[$d]=$(date +%s)
          log "$lbl: rebuilding on dead ACL"
          reset_transport "$d"
        fi
      fi
    fi
  done
done
