#!/bin/sh
set -u
AA=/rw_data/aa
echo "mode: $(sed -n 's/.*"mode":"\([^"]*\)".*/\1/p' /rw_data/wifi/status.json 2>/dev/null)"
echo "ip:   $(ip -4 addr show wlan0 2>/dev/null | sed -n 's/.*inet \([0-9.]*\).*/\1/p')"
echo "lib:  $(md5sum /app/lib/liblinux-head-unit.so 2>/dev/null | cut -d' ' -f1)"
echo "vbtd: $(sha256sum /tmp/vbtd 2>/dev/null | cut -d' ' -f1)"
echo "relay: $(cat $AA/aa_relay.pid 2>/dev/null)  bridge: $(cat $AA/bridge.pid 2>/dev/null)"
echo "listen: $( (netstat -ltn 2>/dev/null || ss -ltn 2>/dev/null) | grep -E ':5277|:5278' | tr '\n' ' ')"
echo "fw5277: $(iptables -S AA_RELAY_5277 2>/dev/null | grep -c 'dport 5277')"
echo "marker: $([ -f $AA/boot_aa ] && echo yes || echo no)"
if [ -x "$AA/bin/aa-profile-bt.sh" ]; then
    echo "profile:"
    "$AA/bin/aa-profile-bt.sh" --status 2>/dev/null | sed 's/^/  /'
fi
echo "logs: $AA/aa_on.log $AA/aa_off.log /tmp/aa_relay.log"
