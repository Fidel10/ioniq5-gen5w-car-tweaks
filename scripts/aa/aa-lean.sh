#!/bin/sh
# SPDX-FileCopyrightText: 2026 The SCOURGE Project contributors
# SPDX-License-Identifier: AGPL-3.0-only
#
# Lean AA test: stop optional load/logging/watchdogs without touching
# relay/bridge/AP/phone.  Reversible with `aa-lean.sh off`.
#
#   aa-lean.sh on [--freeze-nav]
#   aa-lean.sh off
#   aa-lean.sh status
#
# What `on` stops:
#   - aa-watch.service (2 s loop, telemetry/snapshots, 4 s profile loop, resets)
#   - DLT daemons/units (offline trace ~1 MB/10 s)
#   - auditd (syscall logging, ~5% CPU)
#   - aa-on.sh keepalive loop (5 s pidof/restart + ListenSPP re-register)
#   - EV shim + ev-soc-follow (EV stays off; boot_ev removed)
#   - optional --freeze-nav: SIGSTOP AppNavi (native nav ~16-23% CPU)
# Persistent while /rw_data/aa/lean exists: aa-on.sh skips the keepalive on
# boot/prep too. `off` removes the marker and re-enables services.
# Kept running: wifi_daemon/AP, aa_relay, aa_spp_bridge_ap, AppProjection,
#               aa-boot.service, active phone.
set -u
AA=/rw_data/aa
STATE=$AA/lean.state
LOG=$AA/lean.log
log(){ echo "$(date -u 2>/dev/null) $*" >> "$LOG" 2>/dev/null; }
add_state(){ grep -qxF "$1" "$STATE" 2>/dev/null || echo "$1" >> "$STATE"; }

case "${1:-status}" in
on)
    mkdir -p "$AA"
    [ -f "$STATE" ] || : > "$STATE"
    ROOT_RW=0
    mount -o remount,rw / 2>/dev/null && ROOT_RW=1

    # Our watchdog: snapshots, 15 s resets, profile loop, telemetry.
    for u in aa-watch.service; do
        if systemctl is-enabled --quiet "$u" 2>/dev/null || systemctl is-active --quiet "$u" 2>/dev/null; then
            add_state "SERVICE $u"
        fi
        systemctl stop "$u" 2>/dev/null || true
        systemctl disable "$u" 2>/dev/null || true
    done

    # DLT helper services only; keep dlt.service (apps depend on it) and
    # disable only the offline trace in /rw_data/dlt/dlt.conf.
    for u in auditd.service dlt-system.service dlt-receive.service; do
        if systemctl is-enabled --quiet "$u" 2>/dev/null || systemctl is-active --quiet "$u" 2>/dev/null; then
            add_state "SERVICE $u"
        fi
        systemctl stop "$u" 2>/dev/null || true
        systemctl disable "$u" 2>/dev/null || true
    done
    for p in dlt-system dlt-receive dlt-receiver dlt-convert auditd; do
        for pid in $(pidof "$p" 2>/dev/null); do
            add_state "PROC $pid"
            kill "$pid" 2>/dev/null || true
        done
    done
    DTC=/rw_data/dlt/dlt.conf
    if [ -f "$DTC" ]; then
        if [ ! -f "$AA/lean.dlt.conf" ]; then cp -f "$DTC" "$AA/lean.dlt.conf"; fi
        sed -e 's/^OfflineTraceFileSize[[:space:]]*=.*/OfflineTraceFileSize = 0/' \
            -e 's/^OfflineTraceMaxSize[[:space:]]*=.*/OfflineTraceMaxSize = 0/' \
            "$AA/lean.dlt.conf" > "$DTC"
        systemctl restart dlt.service 2>/dev/null || true
        sleep 1
    fi
    : > "$AA/lean"
    if [ "$ROOT_RW" = "1" ]; then sync; mount -o remount,ro / 2>/dev/null || true; fi

    # AA keepalive loop (not a service; restarted by aa-on --boot/prep).
    if [ -f "$AA/keepalive.pid" ]; then
        kp=$(cat "$AA/keepalive.pid" 2>/dev/null)
        if [ -n "$kp" ]; then add_state "KEEPALIVE $kp"; kill "$kp" 2>/dev/null || true; fi
        rm -f "$AA/keepalive.pid"
    fi

    # Keep the EV shim off during the test.
    [ -p /tmp/ev_aa_model.cmd ] && echo disarm > /tmp/ev_aa_model.cmd 2>/dev/null || true
    rm -f "$AA/boot_ev"
    if [ -f "$AA/ev-soc.pid" ]; then
        kill "$(cat "$AA/ev-soc.pid" 2>/dev/null)" 2>/dev/null || true
        rm -f "$AA/ev-soc.pid"
    fi

    # Optional: freeze native navigation to remove its CPU from the test.
    if [ "${2:-}" = "--freeze-nav" ]; then
        for pid in $(pidof AppNavi 2>/dev/null); do
            add_state "NAV $pid"
            kill -STOP "$pid" 2>/dev/null || true
        done
    fi

    log "lean on ($*); aa-watch/auditd/dlt helpers stopped; DLT daemon kept, offline trace off; keepalive stopped; EV off${2:+ nav=$2}"
    echo "lean on: aa-watch/auditd/DLT helpers stopped; DLT trace off (daemon kept); keepalive stopped; EV off."
    echo "AP/relay/bridge/phone kept. Test with Maps via AA, phone off car USB."
    ;;
off)
    if [ ! -f "$STATE" ]; then echo "lean not on"; exit 0; fi
    ROOT_RW=0
    mount -o remount,rw / 2>/dev/null && ROOT_RW=1
    while read -r kind val; do
        case "$kind" in
            SERVICE) systemctl enable "$val" 2>/dev/null || true; systemctl start "$val" 2>/dev/null || true ;;
            NAV) kill -CONT "$val" 2>/dev/null || true ;;
        esac
    done < "$STATE"
    # If DLT had no systemd unit captured, try the usual names.
    if ! grep -q '^SERVICE .*dlt' "$STATE" 2>/dev/null; then
        for u in dlt.service dlt-daemon.service dlt-system.service; do
            systemctl enable "$u" 2>/dev/null || true
            systemctl start "$u" 2>/dev/null || true
        done
    fi
    if ! grep -q '^SERVICE .*auditd' "$STATE" 2>/dev/null; then
        systemctl enable auditd.service 2>/dev/null || true
        systemctl start auditd.service 2>/dev/null || true
    fi
    if [ -f "$AA/lean.dlt.conf" ]; then
        cp -f "$AA/lean.dlt.conf" /rw_data/dlt/dlt.conf
        rm -f "$AA/lean.dlt.conf"
        systemctl restart dlt.service 2>/dev/null || true
        sleep 1
    fi
    if [ "$ROOT_RW" = "1" ]; then sync; mount -o remount,ro / 2>/dev/null || true; fi
    rm -f "$STATE" "$AA/lean"
    # Bring back relay/bridge/keepalive/profile/ListenSPP; AP stays as is.
    if [ -x "$AA/bin/aa-on.sh" ]; then
        setsid "$AA/bin/aa-on.sh" --prep >> "$AA/aa_on.log" 2>&1 < /dev/null &
    fi
    log "lean off; services re-enabled, aa-on --prep started"
    echo "lean off: services re-enabled, aa-on --prep started"
    ;;
status)
    echo "state=$([ -f "$STATE" ] && echo on || echo off)"
    echo "lean_marker=$([ -f "$AA/lean" ] && echo on || echo off)"
    echo "aa-watch=$(systemctl is-active aa-watch.service 2>/dev/null)"
    echo "auditd=$(systemctl is-active auditd.service 2>/dev/null)"
    echo "dlt=$(pidof dlt-daemon 2>/dev/null || echo none)"
    echo "dlt_offline=$(grep -E '^OfflineTrace(MaxSize|FileSize)' /rw_data/dlt/dlt.conf 2>/dev/null | tr '\n' ' ')"
    echo "keepalive=$([ -f "$AA/keepalive.pid" ] && cat "$AA/keepalive.pid" 2>/dev/null || echo none)"
    echo "appnavi=$(pidof AppNavi 2>/dev/null | tr '\n' ' ')"
    ;;
*)
    echo "usage: $0 {on [--freeze-nav]|off|status}" >&2
    exit 2
    ;;
esac
