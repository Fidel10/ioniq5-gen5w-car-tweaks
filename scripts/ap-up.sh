#!/bin/sh
# SPDX-FileCopyrightText: 2026 The SCOURGE Project contributors
# SPDX-License-Identifier: AGPL-3.0-only
# 5 GHz AP without ConnMan: wpa_supplicant in AP mode + busybox udhcpd.
# The FullMAC firmware only beacons 5 GHz on 149,153,157,161,165 (no
# ch36-48), so 5 GHz uses the vendor chanspec prime on ch149 before the
# supplicant starts. Called by the WiFi daemon (POST /carplay/start).
CFG=/rw_data/wifi/config.conf
DIR=/rw_data/wifi
LOG=$DIR/ap.log
BB=$DIR/bin/busybox
IP=10.10.0.1

get() { sed -n "s/^$1=//p" "$CFG" 2>/dev/null | head -n1; }
SSID=$(get carplay_ssid); [ -n "$SSID" ] || SSID="IONIQ5-CarPlay"
PSK=$(get carplay_psk);   [ -n "$PSK" ]  || PSK="Ioniq5-AP-2026"
BAND=$(get carplay_band); CH=$(get carplay_channel)
case "$BAND" in
  2.4) [ -n "$CH" ] || CH=6;  FREQ=$((2407 + CH * 5)); HW=g ;;
  *)   [ -n "$CH" ] || CH=149; FREQ=$((5000 + CH * 5)); HW=a ;;
esac

echo "=== ap-up $(date) ssid=$SSID band=$HW ch=$CH freq=$FREQ" >>"$LOG"

# Take wlan0 away from ConnMan / the OEM supervisor / our client supplicant.
connmanctl tether wifi off >/dev/null 2>&1
connmanctl disable wifi >/dev/null 2>&1
systemctl stop supplicantmanager.path supplicantmanager.service >/dev/null 2>&1
[ -f "$DIR/wpa_supplicant.pid" ] && kill "$(cat "$DIR/wpa_supplicant.pid")" 2>/dev/null
[ -f "$DIR/ap-wpa.pid" ] && kill "$(cat "$DIR/ap-wpa.pid")" 2>/dev/null
"$BB" pkill -f 'wpa_supplicant.*wlan0' >/dev/null 2>&1
sleep 2
ip link set wlan0 down >/dev/null 2>&1

# 5 GHz: the vendor chanspec must be primed while the interface is DOWN.
# wl ap 1 + chanspec 149/20 is what makes this firmware beacon; cfg80211
# may still report country 00 and that is not the blocker.
if [ "$HW" = "a" ]; then
    /usr/sbin/wl -i wlan0 country PT >>"$LOG" 2>&1
    /usr/sbin/wl -i wlan0 ap 1 >>"$LOG" 2>&1
    /usr/sbin/wl -i wlan0 chanspec "${CH}/20" >>"$LOG" 2>&1
    /usr/sbin/wl -i wlan0 chanspec >>"$LOG" 2>&1
fi

ip link set wlan0 up >/dev/null 2>&1
# The address is assigned BEFORE the supplicant starts: this is the
# sequence that actually beacons on this unit.
ip addr flush dev wlan0 >/dev/null 2>&1
ip addr add $IP/24 dev wlan0 >/dev/null 2>&1

cat >"$DIR/ap-wpa.conf" <<EOF
ctrl_interface=/var/run/wpa_supplicant_ap
ap_scan=2
country=PT
network={
    ssid="$SSID"
    psk="$PSK"
    proto=RSN
    key_mgmt=WPA-PSK
    pairwise=CCMP
    group=CCMP
    mode=2
    frequency=$FREQ
}
EOF

mkdir -p /var/run/wpa_supplicant_ap
START=$(wc -l <"$LOG" 2>/dev/null || echo 0)
nohup /usr/sbin/wpa_supplicant -Dnl80211 -iwlan0 -c"$DIR/ap-wpa.conf" \
    -P"$DIR/ap-wpa.pid" >>"$LOG" 2>&1 &
sleep 4
if ! tail -n +$((START + 1)) "$LOG" 2>/dev/null | grep -q 'AP-ENABLED'; then
    echo "ap-up: no AP-ENABLED in the supplicant log" >>"$LOG"
    tail -n 30 "$LOG" >&2
    exit 1
fi

cat >"$DIR/ap-udhcpd.conf" <<EOF
start 10.10.0.10
end 10.10.0.50
interface wlan0
lease_file /tmp/ap-udhcpd.leases
opt router $IP
opt subnet 255.255.255.0
opt lease 3600
EOF
[ -f "$DIR/ap-udhcpd.pid" ] && kill "$(cat "$DIR/ap-udhcpd.pid")" 2>/dev/null
"$BB" udhcpd -f "$DIR/ap-udhcpd.conf" >>"$LOG" 2>&1 &
echo $! >"$DIR/ap-udhcpd.pid"
echo "ap-up: running $SSID at $FREQ MHz, $IP" >>"$LOG"
exit 0
