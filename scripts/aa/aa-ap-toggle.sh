#!/bin/sh
# Opt-in control for the AA test stack. Runs on the car as root.
#   aa-ap-toggle.sh on      - arm AA at boot, publish ListenSPP, start the AP
#   aa-ap-toggle.sh off     - remove the boot marker, StopListenSPP, back to client
#   aa-ap-toggle.sh status  - print mode/IP/listeners
# The AP is the car's own 5 GHz hotspot (IONIQ5-CarPlay); SSH stays on
# 0.0.0.0:2222, so from an AP client: ssh car@10.10.0.1 -p 2222.
set -u
AA=/rw_data/aa
CFG=/rw_data/wifi/config.conf
FW=$AA/bin/aa-fw-5277.sh
LOG=$AA/ap-toggle.log
BUS=$(sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' /tmp/session_appmgr.env 2>/dev/null | head -n1)
log(){ echo "$(date -u 2>/dev/null) $*" >> "$LOG" 2>/dev/null; }

listen_spp(){ # $1 = ListenSPP|StopListenSPP
    [ -n "$BUS" ] || return 0
    DBUS_SESSION_BUS_ADDRESS="$BUS" dbus-send --session \
        --dest=org.bluez.Adapter.Adapter.v2_0_lge1 --type=method_call --print-reply \
        /lge1 org.bluez.Adapter.Adapter.v2_0."$1" \
        string:"4DE17A00-52CB-11E6-BDF4-0800200C9A66" string:"Android Auto" \
        >> "$LOG" 2>&1
}

daemon(){ # $1 = path
    wget -q -O /dev/null "http://127.0.0.1:8090$1" 2>/dev/null || \
        /rw_data/wifi/bin/busybox wget -q -O /dev/null "http://127.0.0.1:8090$1" 2>/dev/null
}

status(){
    echo "mode: $(sed -n 's/.*"mode":"\([^"]*\)".*/\1/p' /rw_data/wifi/status.json 2>/dev/null)"
    echo "ip:   $(ip -4 addr show wlan0 2>/dev/null | sed -n 's/.*inet \([0-9.]*\).*/\1/p')"
    echo "ssid: $(iw dev wlan0 info 2>/dev/null | sed -n 's/^[[:space:]]*ssid //p')"
    echo "ssh:  $(cat /rw_data/wifi/ssh.bound 2>/dev/null)"
    echo "aa_boot_marker: $([ -f $AA/boot_aa ] && echo yes || echo no)"
    echo "listen_5277: $( (netstat -ltn 2>/dev/null || ss -ltn 2>/dev/null) | grep -c ':5277')"
    echo "fw_5277: $(iptables -S AA_RELAY_5277 2>/dev/null | grep -c 'dport 5277')"
}

case "${1:-status}" in
on)
    mkdir -p "$AA"
    : > "$AA/boot_aa"
    log "on: marker armed; starting AP"
    daemon "/mode?value=carplay"
    sleep 4
    [ -x "$FW" ] && "$FW" on >> "$LOG" 2>&1
    listen_spp ListenSPP
    log "on: done"
    status
    ;;
off)
    rm -f "$AA/boot_aa"
    log "off: marker removed"
    listen_spp StopListenSPP
    daemon "/mode?value=client"
    [ -x "$FW" ] && "$FW" off >> "$LOG" 2>&1
    sleep 2
    # Remove a preload/unit left by an older tap test, if the helper is present.
    [ -x "$AA/bin/aa-tap-down.sh" ] && "$AA/bin/aa-tap-down.sh" >> "$LOG" 2>&1
    log "off: done"
    status
    ;;
status)
    status
    ;;
*)
    echo "usage: $0 on|off|status" >&2
    exit 2
    ;;
esac
