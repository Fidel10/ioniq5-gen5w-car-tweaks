#!/bin/sh
# Per-profile Bluetooth + AA authorization for the car's user profiles:
#   Profile 1 (Paulo)     -> OnePlus 8T (D0:49:7C:A7:0D:CB, serial ef6a57a3) ONLY
#   Profile 2 (Cláudia)   -> Pixel 8a   (E8:D5:2B:19:EB:8F, serial 41021JEKB21216) ONLY
#   Profile 0 (Convidado) -> neither phone auto-connects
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

PAULO_MAC="D0:49:7C:A7:0D:CB"
PAULO_DEV="D0_49_7C_A7_0D_CB"
PAULO_SERIAL="ef6a57a3"

CLAUDIA_MAC="E8:D5:2B:19:EB:8F"
CLAUDIA_DEV="E8_D5_2B_19_EB_8F"
CLAUDIA_SERIAL="41021JEKB21216"

BUS=$(sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' /tmp/session_appmgr.env 2>/dev/null | head -1)
[ -n "$BUS" ] || exit 0
export DBUS_SESSION_BUS_ADDRESS="$BUS"

log(){ echo "$(date -u 2>/dev/null) $*" >> "$LOG" 2>/dev/null; }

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

set_priority(){ # $1 = first MAC
    dbus-send --session --print-reply --reply-timeout=1200 \
        --dest=org.bluez.Adapter.Adapter.v2_0_lge1 --type=method_call \
        /lge1 org.bluez.Adapter.Adapter.v2_0.setAutoConnectPriorityListAttribute \
        array:string:"$1" >/dev/null 2>&1
}

drv=$(get_driver_id)
[ -n "$drv" ] || exit 0

if [ "${1:-}" = "--status" ]; then
    echo "driver_id=$drv (1=Paulo, 2=Claudia, 0=Convidado)"
    echo "allowed_serial=$(cat "$SERIAL_FILE" 2>/dev/null)"
    echo "OnePlus_8T ($PAULO_MAC): connected=$(is_connected "$PAULO_DEV" && echo yes || echo no) blocked=$(is_blocked "$PAULO_DEV" && echo yes || echo no)"
    echo "Pixel_8a   ($CLAUDIA_MAC): connected=$(is_connected "$CLAUDIA_DEV" && echo yes || echo no) blocked=$(is_blocked "$CLAUDIA_DEV" && echo yes || echo no)"
    exit 0
fi

prev=$(cat "$STATE" 2>/dev/null || echo "")
changed=0
[ "$drv" != "$prev" ] && changed=1
[ "${1:-}" = "--force" ] && changed=1

case "$drv" in
1) # Paulo -> OnePlus 8T only
    printf '%s\n' "$PAULO_SERIAL" > "$SERIAL_FILE"
    if [ "$changed" = "1" ] || ! is_blocked "$CLAUDIA_DEV" || is_connected "$CLAUDIA_DEV" || is_blocked "$PAULO_DEV"; then
        log "enforcing profile 1 (Paulo): allow OnePlus 8T ($PAULO_MAC), block Pixel 8a ($CLAUDIA_MAC) [changed=$changed]"
        block_dev "$CLAUDIA_DEV"
        allow_dev "$PAULO_DEV" "$changed"
        set_priority "$PAULO_MAC"
        printf '%s\n' "$drv" > "$STATE"
    fi
    ;;
2) # Cláudia -> Pixel 8a only
    printf '%s\n' "$CLAUDIA_SERIAL" > "$SERIAL_FILE"
    if [ "$changed" = "1" ] || ! is_blocked "$PAULO_DEV" || is_connected "$PAULO_DEV" || is_blocked "$CLAUDIA_DEV"; then
        log "enforcing profile 2 (Claudia): allow Pixel 8a ($CLAUDIA_MAC), block OnePlus 8T ($PAULO_MAC) [changed=$changed]"
        block_dev "$PAULO_DEV"
        allow_dev "$CLAUDIA_DEV" "$changed"
        set_priority "$CLAUDIA_MAC"
        printf '%s\n' "$drv" > "$STATE"
    fi
    ;;
0) # Convidado -> block both personal phones
    printf '%s\n' "none" > "$SERIAL_FILE"
    if [ "$changed" = "1" ] || ! is_blocked "$PAULO_DEV" || ! is_blocked "$CLAUDIA_DEV" || is_connected "$PAULO_DEV" || is_connected "$CLAUDIA_DEV"; then
        log "enforcing profile 0 (Convidado): block OnePlus 8T and Pixel 8a [changed=$changed]"
        block_dev "$PAULO_DEV"
        block_dev "$CLAUDIA_DEV"
        printf '%s\n' "$drv" > "$STATE"
    fi
    ;;
esac
