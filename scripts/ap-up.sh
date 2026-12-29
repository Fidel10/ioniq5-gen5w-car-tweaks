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
SSID=$(get carplay_ssid); [ -n "$SSID" ] || SSID="IONIQ5-AA"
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
# busybox here has killall but NOT pkill; kill every supplicant and
# sweep /proc so the client instance cannot keep the driver mode.
killall wpa_supplicant >/dev/null 2>&1
"$BB" killall wpa_supplicant >/dev/null 2>&1
sleep 1
for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    if tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -q 'wpa_supplicant'; then
        kill -9 "${p#/proc/}" 2>/dev/null
    fi
done
sleep 1
ip link set wlan0 down >/dev/null 2>&1

# 5 GHz: the vendor chanspec must be primed while the interface is DOWN.
# "wl ap 1" does NOTHING on this firmware (the type stays managed); the
# AP role is taken with "iw dev wlan0 set type __ap" while still down.
if [ "$HW" = "a" ]; then
    # Broadcom bcmdhd SoftAP pre-tuning (while wlan0 is DOWN):
    # - mpc 0 keeps the chip clock active so bw_cap/vhtmode apply;
    # - EU 20 MHz HT20 (bw_cap 5g 0x1, vhtmode 0, mimo_bw_cap 0): 40/80 MHz
    #   doubles adjacent CCA stalls and reaches the CEN DSRC ch161 band;
    # - wme_apsd 0 avoids U-APSD hangs; scansuppress 1 stops off-channel scans.
    /usr/sbin/wl -i wlan0 down >>"$LOG" 2>&1
    /usr/sbin/wl -i wlan0 mpc 0 >>"$LOG" 2>&1
    /usr/sbin/wl -i wlan0 country PT >>"$LOG" 2>&1
    /usr/sbin/wl -i wlan0 vhtmode 0 >>"$LOG" 2>&1
    /usr/sbin/wl -i wlan0 mimo_bw_cap 0 >>"$LOG" 2>&1
    /usr/sbin/wl -i wlan0 wme_apsd 0 >>"$LOG" 2>&1
    /usr/sbin/wl -i wlan0 bw_cap 5g 0x1 >>"$LOG" 2>&1
    /usr/sbin/wl -i wlan0 chanspec "${CH}/20" >>"$LOG" 2>&1
    /usr/sbin/wl -i wlan0 scansuppress 1 >>"$LOG" 2>&1
    /usr/sbin/wl -i wlan0 PM 0 >>"$LOG" 2>&1
    /usr/sbin/wl -i wlan0 chanspec >>"$LOG" 2>&1
    /usr/sbin/wl -i wlan0 bw_cap 5g >>"$LOG" 2>&1
    /usr/sbin/wl -i wlan0 vhtmode >>"$LOG" 2>&1
fi

# The AP role must be taken while the interface is DOWN (the only call
# that works here), and the interface brought up afterwards.
iw dev wlan0 set type __ap >>"$LOG" 2>&1
ip link set wlan0 up >/dev/null 2>&1
if ! iw dev wlan0 info 2>/dev/null | grep -q 'type AP'; then
    iw dev wlan0 set type __ap >>"$LOG" 2>&1
fi

# The address is assigned BEFORE the supplicant starts: this is the
# sequence that actually beacons on this unit.
ip addr flush dev wlan0 >/dev/null 2>&1
ip addr add $IP/24 dev wlan0 >/dev/null 2>&1
# SoftAP route TCP metrics for AA media: faster RTO floor and thin-stream
# linear retransmit from the first loss (kernel 4.1 tcp_init_metrics).
ip route replace 10.10.0.0/24 dev wlan0 proto kernel scope link src 10.10.0.1 \
    rto_min 80ms ssthresh 64 >>"$LOG" 2>&1 || true

APCTRL=/var/run/wpa_supplicant_ap
HIDDEN=$(get carplay_hidden); [ -n "$HIDDEN" ] || HIDDEN=0
MAXSTA=$(get carplay_max_sta); [ -n "$MAXSTA" ] || MAXSTA=2
NAME=$(get carplay_name); [ -n "$NAME" ] || NAME="$SSID"
MANUF=$(get carplay_manufacturer); [ -n "$MANUF" ] || MANUF="Hyundai"
MODEL=$(get carplay_model); [ -n "$MODEL" ] || MODEL="Ioniq 5"
ID=$(get carplay_id)
if [ -n "$ID" ]; then IDLINE="carplay_id=\"$ID\""; else IDLINE=""; fi
cat >"$DIR/ap-wpa.conf" <<EOF
ctrl_interface=$APCTRL
ctrl_interface_group=0
update_config=0
ap_scan=2
beacon_int=100
max_num_sta=$MAXSTA
app_info=0
carplay_name="$NAME"
$IDLINE
manufacturer="$MANUF"
model_name="$MODEL"
model_number="260128"
device_name="$NAME"
network={
    ssid="$SSID"
    mode=2
    frequency=$FREQ
    scan_freq=$FREQ
    key_mgmt=WPA-PSK
    proto=RSN
    pairwise=CCMP
    group=CCMP
    psk="$PSK"
    auth_alg=OPEN
    ignore_broadcast_ssid=$HIDDEN
}
EOF

mkdir -p "$APCTRL"
START=$(wc -l <"$LOG" 2>/dev/null || echo 0)
nohup /usr/sbin/wpa_supplicant -Dnl80211 -iwlan0 -c"$DIR/ap-wpa.conf" \
    -O"$APCTRL" >>"$LOG" 2>&1 &
echo $! >"$DIR/ap-wpa.pid"
sleep 15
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

# AA bootstrap endpoint: only while the AP is up.  The LD_PRELOAD adapter in
# vbtd reads ssid/key/bssid/address/port and answers the phone's WPP
# WifiInfoResponse.  Port 5288 is the AA AP default (packages/aa/src/aa_ap.h).
BSSID=$(cat /sys/class/net/wlan0/address 2>/dev/null | tr 'a-f' 'A-F')
if [ -n "$SSID" ] && [ -n "$PSK" ] && [ -n "$BSSID" ]; then
    cat >"$DIR/aa_endpoint.conf" <<EOF
ssid=$SSID
key=$PSK
bssid=$BSSID
address=$IP
port=5288
EOF
    chmod 600 "$DIR/aa_endpoint.conf" 2>/dev/null
    echo "ap-up: aa endpoint written for $SSID bssid=$BSSID" >>"$LOG"
fi

echo "ap-up: running $SSID at $FREQ MHz, $IP" >>"$LOG"
exit 0
