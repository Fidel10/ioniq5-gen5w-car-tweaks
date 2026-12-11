#!/bin/sh
# Open (or close) TCP 5277 for the AA relay on the AP interface.
# The stock firewall has INPUT DROP; the phone can join the AP and still get
# "Connected via Android Auto" while no TCP session reaches the relay.
# The core :5278 is loopback-only and needs no inbound rule.
set -u
IPT=/usr/sbin/iptables
[ -x "$IPT" ] || IPT=/sbin/iptables
[ -x "$IPT" ] || IPT=iptables
CHAIN=AA_RELAY_5277
SUBNET=${AA_AP_SUBNET:-10.10.0.0/24}

case "${1:-status}" in
on)
    "$IPT" -n -L "$CHAIN" >/dev/null 2>&1 || "$IPT" -N "$CHAIN" 2>/dev/null
    "$IPT" -C "$CHAIN" -s "$SUBNET" -p tcp --dport 5277 -j ACCEPT >/dev/null 2>&1 || \
        "$IPT" -I "$CHAIN" 1 -s "$SUBNET" -p tcp --dport 5277 -j ACCEPT 2>/dev/null
    # Hook before the stock DROP policy.
    "$IPT" -C INPUT -i wlan0 -j "$CHAIN" >/dev/null 2>&1 || \
        "$IPT" -I INPUT 1 -i wlan0 -j "$CHAIN" 2>/dev/null
    "$IPT" -S "$CHAIN" 2>/dev/null
    ;;
off)
    while "$IPT" -C INPUT -i wlan0 -j "$CHAIN" >/dev/null 2>&1; do
        "$IPT" -D INPUT -i wlan0 -j "$CHAIN" 2>/dev/null || break
    done
    "$IPT" -F "$CHAIN" 2>/dev/null
    "$IPT" -X "$CHAIN" 2>/dev/null
    echo "5277 rules removed"
    ;;
status)
    "$IPT" -S "$CHAIN" 2>/dev/null || echo "chain $CHAIN absent"
    ;;
*)
    echo "usage: $0 on|off|status" >&2
    exit 2
    ;;
esac
