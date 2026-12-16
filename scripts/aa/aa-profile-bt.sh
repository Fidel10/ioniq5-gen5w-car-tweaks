#!/bin/sh
# Per-profile Bluetooth + AA authorization for the car's user profiles:
#   Profile 1 -> that profile's phone ONLY
#   Profile 2 -> that profile's phone ONLY
#   Profile 0 (guest) -> neither personal phone auto-connects
#
# The phone mapping lives in /rw_data/aa/profile-bt.conf (not in git):
#   PAULO_MAC="AA:BB:CC:DD:EE:01"      # profile 1 Bluetooth address
#   PAULO_SERIAL="SERIAL1"             # profile 1 AA/WPP serial
#   CLAUDIA_MAC="AA:BB:CC:DD:EE:02"    # profile 2 Bluetooth address
#   CLAUDIA_SERIAL="SERIAL2"           # profile 2 AA/WPP serial
# See scripts/aa/profile-bt.conf.sample.
#
# Usage:
#   aa-profile-bt.sh          - check current profile and enforce if changed or wrong phone connected
#   aa-profile-bt.sh --force  - unconditionally apply for current profile
#   aa-profile-bt.sh --status - print current profile, allowed phone, and BT state
set -u
AA=/rw_data/aa
LOG=$AA/profile-bt.log
STATE=/run/aa_profile_driver_id
SERIAL_FILE=/run/aa_allowed_serial
CONF=${AA_PROFILE_BT_CONF:-$AA/profile-bt.conf}

PAULO_MAC=""
PAULO_SERIAL=""
CLAUDIA_MAC=""
CLAUDIA_SERIAL=""
[ -r "$CONF" ] && . "$CONF"

mac_to_dev(){ printf '%s\n' "$1" | tr ':' '_'; }
PAULO_DEV=$(mac_to_dev "$PAULO_MAC")
CLAUDIA_DEV=$(mac_to_dev "$CLAUDIA_MAC")

BUS=$(sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' /tmp/session_appmgr.env 2>/dev/null | head -1)
[ -n "$BUS" ] || exit 0
export DBUS_SESSION_BUS_ADDRESS="$BUS"

log(){ echo "$(date -u 2>/dev/null) $*" >> "$LOG" 2>/dev/null; }
write_serial(){ printf '%s\n' "${1:-none}" > "$SERIAL_FILE"; }

get_driver_id(){
    dbus-send --session --print-reply --reply-timeout=1500 \
        --dest=org.bluez.Adapter.Adapter.v2_0_lge1 --type=method_call \
        /lge1 org.bluez.Adapter.Adapter.v2_0.GetUserProfileDriverId 2>/dev/null \
        | awk '/int32/ {print $2; exit}'
}

is_connected(){ # $1 = DEV (D0_49_... or E8_D5_...)
    dbus-send --session --print-reply --reply-timeout=1200 \
        --dest="org.bluez.Device.Device.v2_0_dev_$1" --type=method_call \
        "/dev_$1" org.bluez.Device.Device.v2_0.getConnectedAttribute 2>/dev/null \
        | grep -q 'boolean true'
}

is_blocked(){ # $1 = DEV
    dbus-send --session --print-reply --reply-timeout=1200 \
        --dest="org.bluez.Device.Device.v2_0_dev_$1" --type=method_call \
        "/dev_$1" org.bluez.Device.Device.v2_0.getBlockedAttribute 2>/dev/null \
        | grep -q 'boolean true'
}

allow_dev(){ # $1 = DEV, $2 = connect_if_disconnected (0|1)
    for m in setBlockedAttribute setBlockHfpConnectionAttribute setBlockAvConnectionAttribute; do
        dbus-send --session --print-reply --reply-timeout=1200 \
            --dest="org.bluez.Device.Device.v2_0_dev_$1" --type=method_call \
            "/dev_$1" "org.bluez.Device.Device.v2_0.$m" boolean:false >/dev/null 2>&1
    done
    if [ "${2:-0}" = "1" ] && ! is_connected "$1"; then
        dbus-send --session --dest="org.bluez.Device.Device.v2_0_dev_$1" --type=method_call \
            "/dev_$1" org.bluez.Device.Device.v2_0.Connect >/dev/null 2>&1
    fi
}

block_dev(){ # $1 = DEV
    for m in setBlockedAttribute setBlockHfpConnectionAttribute setBlockAvConnectionAttribute; do
        dbus-send --session --print-reply --reply-timeout=1200 \
            --dest="org.bluez.Device.Device.v2_0_dev_$1" --type=method_call \
            "/dev_$1" "org.bluez.Device.Device.v2_0.$m" boolean:true >/dev/null 2>&1
    done
    if is_connected "$1"; then
        log "disconnecting disallowed device $1"
        dbus-send --session --dest="org.bluez.Device.Device.v2_0_dev_$1" --type=method_call \
            "/dev_$1" org.bluez.Device.Device.v2_0.DisconnectSPP >/dev/null 2>&1
        dbus-send --session --dest="org.bluez.Device.Device.v2_0_dev_$1" --type=method_call \
            "/dev_$1" org.bluez.Device.Device.v2_0.Disconnect >/dev/null 2>&1
    fi
}

set_autoconnect_off(){
    dbus-send --session --print-reply --reply-timeout=1200 \
        --dest=org.bluez.Adapter.Adapter.v2_0_lge1 --type=method_call \
        /lge1 org.bluez.Adapter.Adapter.v2_0.setAutoConnectableAttribute \
        boolean:false >/dev/null 2>&1
}

drv=$(get_driver_id)
[ -n "$drv" ] || exit 0

if [ -z "$PAULO_MAC" ] || [ -z "$CLAUDIA_MAC" ]; then
    [ "${1:-}" = "--status" ] && echo "profile-bt.conf missing/incomplete ($CONF)"
    log "profile-bt.conf missing/incomplete; nothing enforced"
    exit 0
fi

if [ "${1:-}" = "--status" ]; then
    echo "driver_id=$drv (1=profile A, 2=profile B, 0=guest)"
    echo "allowed_serial=$(cat "$SERIAL_FILE" 2>/dev/null)"
    echo "profile1 ($PAULO_MAC): connected=$(is_connected "$PAULO_DEV" && echo yes || echo no) blocked=$(is_blocked "$PAULO_DEV" && echo yes || echo no)"
    echo "profile2 ($CLAUDIA_MAC): connected=$(is_connected "$CLAUDIA_DEV" && echo yes || echo no) blocked=$(is_blocked "$CLAUDIA_DEV" && echo yes || echo no)"
    exit 0
fi

prev=$(cat "$STATE" 2>/dev/null || echo "")
changed=0
[ "$drv" != "$prev" ] && changed=1
[ "${1:-}" = "--force" ] && changed=1

case "$drv" in
1) # profile 1 -> its phone only
    write_serial "$PAULO_SERIAL"
    if [ "$changed" = "1" ] || ! is_blocked "$CLAUDIA_DEV" || is_connected "$CLAUDIA_DEV" || is_blocked "$PAULO_DEV" || ! is_connected "$PAULO_DEV"; then
        log "enforcing profile 1: allow $PAULO_MAC, block $CLAUDIA_MAC [changed=$changed]"
        block_dev "$CLAUDIA_DEV"
        allow_dev "$PAULO_DEV" 1
        set_autoconnect_off
        printf '%s\n' "$drv" > "$STATE"
    fi
    ;;
2) # profile 2 -> its phone only
    write_serial "$CLAUDIA_SERIAL"
    if [ "$changed" = "1" ] || ! is_blocked "$PAULO_DEV" || is_connected "$PAULO_DEV" || is_blocked "$CLAUDIA_DEV" || ! is_connected "$CLAUDIA_DEV"; then
        log "enforcing profile 2: allow $CLAUDIA_MAC, block $PAULO_MAC [changed=$changed]"
        block_dev "$PAULO_DEV"
        allow_dev "$CLAUDIA_DEV" 1
        set_autoconnect_off
        printf '%s\n' "$drv" > "$STATE"
    fi
    ;;
0) # guest -> block both personal phones
    write_serial "none"
    if [ "$changed" = "1" ] || ! is_blocked "$PAULO_DEV" || ! is_blocked "$CLAUDIA_DEV" || is_connected "$PAULO_DEV" || is_connected "$CLAUDIA_DEV"; then
        log "enforcing guest profile: block $PAULO_MAC and $CLAUDIA_MAC [changed=$changed]"
        block_dev "$PAULO_DEV"
        block_dev "$CLAUDIA_DEV"
        set_autoconnect_off
        printf '%s\n' "$drv" > "$STATE"
    fi
    ;;
esac

if [ "$changed" = "1" ] && [ "${AA_NO_SESSION_RESET:-0}" != "1" ]; then
    log "profile changed: resetting AA transport to drop the previous phone"
    "$AA/bin/aa-on.sh" --prep >> "$LOG" 2>&1 &
fi
