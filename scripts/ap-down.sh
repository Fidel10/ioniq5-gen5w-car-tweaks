#!/bin/sh
# SPDX-FileCopyrightText: 2026 The SCOURGE Project contributors
# SPDX-License-Identifier: AGPL-3.0-only
# Stop the AP started by ap-up.sh and leave wlan0 ready for the client.
DIR=/rw_data/wifi
LOG=$DIR/ap.log
BB=$DIR/bin/busybox
echo "=== ap-down $(date)" >>"$LOG"
# No AP, no bootstrap endpoint: the key must not outlive the AP.
rm -f /rw_data/wifi/aa_endpoint.conf 2>/dev/null

[ -f "$DIR/ap-udhcpd.pid" ] && kill "$(cat "$DIR/ap-udhcpd.pid")" 2>/dev/null
[ -f "$DIR/ap-wpa.pid" ] && kill "$(cat "$DIR/ap-wpa.pid")" 2>/dev/null
# no pkill in this busybox; killall + /proc sweep
killall udhcpd wpa_supplicant >/dev/null 2>&1
"$BB" killall udhcpd wpa_supplicant >/dev/null 2>&1
for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    if tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Eq 'wpa_supplicant|udhcpd'; then
        kill -9 "${p#/proc/}" 2>/dev/null
    fi
done
sleep 1
ip addr flush dev wlan0 >/dev/null 2>&1
ip link set wlan0 down >/dev/null 2>&1
# Put the interface back to station before the client stack starts; without
# this the client supplicant cannot take wlan0 back from the AP type.
iw dev wlan0 set type managed >/dev/null 2>&1 || \
    iw dev wlan0 set type __sta >/dev/null 2>&1
ip link set wlan0 up >/dev/null 2>&1
# Clear scansuppress set by ap-up.sh; otherwise client scans fail with BCME_EPERM.
[ -x /usr/sbin/wl ] && /usr/sbin/wl -i wlan0 scansuppress 0 >/dev/null 2>&1 || true
exit 0
