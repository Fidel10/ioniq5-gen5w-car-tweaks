#!/bin/sh
# AA crash watchdog: snapshot logs when AppProjection/relay/bridge restarts,
# and keep a rolling relay-history for session drops without a process restart.
set -u
AA=/rw_data/aa
OUT=$AA/crashes
LOG=$AA/watchdog.log
mkdir -p "$OUT"
log(){ echo "$(date -u 2>/dev/null) $*" >> "$LOG" 2>/dev/null; }

snapshot(){
    reason=$1
    ts=$(date -u +%Y%m%dT%H%M%SZ 2>/dev/null)
    d="$OUT/$ts-$reason"
    mkdir -p "$d"
    {
        date -u
        echo "reason=$reason"
        uptime
        echo "app=$(pidof AppProjection)"
        echo "relay=$(pidof aa_relay)"
        echo "bridge=$(pidof aa_spp_bridge_ap)"
        echo "vbtd=$(pidof vbtd)"
        echo "--- status.json"
        cat /rw_data/wifi/status.json 2>/dev/null
        echo "--- meminfo"
        head -5 /proc/meminfo 2>/dev/null
        echo "--- mounts"
        mount 2>/dev/null | grep -E "liblinux|libdlt|iap2"
    } > "$d/meta.txt" 2>&1
    for f in /tmp/aa_relay.log /rw_data/aa/aa_on.log /rw_data/aa/keepalive.log \
             /rw_data/aa/aa_spp.log /tmp/ev_aa_model.log /rw_data/aa/relay-history.log; do
        [ -f "$f" ] && cp "$f" "$d/$(basename "$f")" 2>/dev/null
    done
    dmesg 2>/dev/null | tail -150 > "$d/dmesg.txt"
    journalctl -b --no-pager 2>/dev/null | tail -250 > "$d/journal.txt"
    ls -1dt "$OUT"/* 2>/dev/null | tail -n +11 | while read -r old; do rm -rf "$old"; done
    log "snapshot $d ($reason)"
}

last_app=$(pidof AppProjection 2>/dev/null | awk '{print $1}')
last_relay=$(pidof aa_relay 2>/dev/null | awk '{print $1}')
last_bridge=$(pidof aa_spp_bridge_ap 2>/dev/null | awk '{print $1}')
log "watchdog start app=${last_app:-none} relay=${last_relay:-none} bridge=${last_bridge:-none}"
tick=0
while :; do
    sleep 2
    tick=$((tick + 1))
    app=$(pidof AppProjection 2>/dev/null | awk '{print $1}')
    relay=$(pidof aa_relay 2>/dev/null | awk '{print $1}')
    bridge=$(pidof aa_spp_bridge_ap 2>/dev/null | awk '{print $1}')
    reason=""
    if [ -n "$last_app" ] && [ "$app" != "$last_app" ]; then reason="appprojection"; fi
    if [ -n "$last_relay" ] && [ "$relay" != "$last_relay" ]; then reason="${reason:+$reason+}relay"; fi
    if [ -n "$last_bridge" ] && [ "$bridge" != "$last_bridge" ]; then reason="${reason:+$reason+}bridge"; fi
    if [ -n "$reason" ]; then
        snapshot "$reason"
        last_app=$app; last_relay=$relay; last_bridge=$bridge
    fi
    # every 4 s: enforce per-profile Bluetooth device authorization (Paulo=1, Claudia=2, Convidado=0)
    if [ $((tick % 2)) -eq 0 ] && [ -x "$AA/bin/aa-profile-bt.sh" ]; then
        "$AA/bin/aa-profile-bt.sh" >/dev/null 2>&1 || true
    fi
    # every 30 s: rolling relay history (session drops without a process restart)
    if [ $((tick % 15)) -eq 0 ]; then
        {
            echo "=== $(date -u 2>/dev/null) app=$app relay=$relay bridge=$bridge"
            tail -80 /tmp/aa_relay.log 2>/dev/null
        } > "$AA/relay-history.tmp" 2>/dev/null && mv -f "$AA/relay-history.tmp" "$AA/relay-history.log"
    fi
done
