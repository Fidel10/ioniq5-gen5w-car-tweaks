#!/bin/sh
# AA crash watchdog: snapshot logs when AppProjection/relay/bridge restarts,
# when the AA session drops, and when the Wi-Fi link to the phone looks bad.
# Keeps a rolling relay history and a Wi-Fi telemetry ring in /tmp.
set -u
AA=/rw_data/aa
OUT=$AA/crashes
LOG=$AA/watchdog.log
TELEM=/tmp/aa-wifi-telemetry.log
mkdir -p "$OUT"
log(){ echo "$(date -u 2>/dev/null) $*" >> "$LOG" 2>/dev/null; }

session_active(){
    awk 'NR>1 && $2 ~ /:149D$/ && $4=="01"{f=1} END{exit !f}' /proc/net/tcp 2>/dev/null
}

phone_ip(){
    awk '$1 ~ /^10\.10\.0\./ && $4 != "00:00:00:00:00:00" {print $1; exit}' /proc/net/arp 2>/dev/null
}

assoc_count(){
    grep -h -c 'max_sta_exceeded' /rw_data/wifi/ap.log /rw_data/wifi/wpa_supplicant.log 2>/dev/null \
        | awk '{s+=$1} END{print s+0}'
}

ap_active(){
    grep -q '"ap_active":true' /rw_data/wifi/status.json 2>/dev/null && return 0
    iw dev wlan0 info 2>/dev/null | grep -q 'type AP' && return 0
    return 1
}

wifi_state(){
    echo "--- iw dev"
    iw dev 2>/dev/null
    echo "--- iw dev wlan0 link"
    iw dev wlan0 link 2>/dev/null
    echo "--- iw dev wlan0 station dump"
    iw dev wlan0 station dump 2>/dev/null
    echo "--- /proc/net/wireless"
    cat /proc/net/wireless 2>/dev/null
    echo "--- ip -s link show wlan0"
    ip -s link show wlan0 2>/dev/null
    echo "--- /proc/net/arp"
    cat /proc/net/arp 2>/dev/null
    echo "--- /proc/net/tcp (149D/149E)"
    grep -E ':149D|:149E' /proc/net/tcp 2>/dev/null
}

telemetry_sample(){
    ts=$(date -u +%H:%M:%S 2>/dev/null)
    ip=$(phone_ip)
    ping_ms="-"
    if [ -n "$ip" ]; then
        ping_ms=$(ping -c 1 -W 1 "$ip" 2>/dev/null \
            | sed -n 's/.*time=\([0-9.]*\).*/\1/p' | head -1)
        [ -n "$ping_ms" ] || ping_ms="loss"
    fi
    sig="-"; txb="-"; rxb="-"; inactive="-"; txf="-"
    sd=$(iw dev wlan0 station dump 2>/dev/null)
    if [ -n "$sd" ]; then
        sig=$(printf '%s\n' "$sd" | awk '/signal:/{print $2; exit}')
        txb=$(printf '%s\n' "$sd" | awk '/tx bitrate:/{print $3; exit}')
        rxb=$(printf '%s\n' "$sd" | awk '/rx bitrate:/{print $3; exit}')
        txf=$(printf '%s\n' "$sd" | awk '/tx failed:/{print $3; exit}')
        inactive=$(printf '%s\n' "$sd" | awk '/inactive time:/{print $3; exit}')
    fi
    lq=$(awk '$1 ~ /^wlan0:/{print $2, $3, $4; exit}' /proc/net/wireless 2>/dev/null)
    printf '%s ip=%s ping=%s sig=%s txbit=%s rxbit=%s txfail=%s inactive=%s lq=%s\n' \
        "$ts" "${ip:--}" "$ping_ms" "${sig:--}" "${txb:--}" "${rxb:--}" \
        "${txf:--}" "${inactive:--}" "${lq:--}" >> "$TELEM" 2>/dev/null
    tail -600 "$TELEM" > "$TELEM.tmp" 2>/dev/null && mv -f "$TELEM.tmp" "$TELEM"
}

snapshot(){
    reason=$1
    avail=$(df -k /rw_data 2>/dev/null | awk 'END{print $4}')
    case "$avail" in ''|*[!0-9]*) avail=999999 ;; esac
    if [ "$avail" -lt 32768 ]; then
        log "snapshot skipped ($reason): /rw_data free ${avail}K"
        return 0
    fi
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
        echo "--- df /rw_data"
        df -k /rw_data 2>/dev/null
        echo "--- mounts"
        grep -E "liblinux|libdlt|iap2" /proc/mounts 2>/dev/null
    } > "$d/meta.txt" 2>&1
    wifi_state > "$d/wifi.txt" 2>&1
    for f in /tmp/aa_relay.log /rw_data/aa/aa_on.log /rw_data/aa/keepalive.log \
             /rw_data/aa/aa_spp.log /tmp/ev_aa_model.log /rw_data/aa/relay-history.log \
             "$TELEM"; do
        [ -f "$f" ] || continue
        case "$f" in
            /tmp/aa_relay.log) tail -2000 "$f" > "$d/aa_relay.log" 2>/dev/null ;;
            /rw_data/aa/aa_spp.log) tail -2000 "$f" > "$d/aa_spp.log" 2>/dev/null ;;
            *) cp "$f" "$d/$(basename "$f")" 2>/dev/null ;;
        esac
    done
    tail -300 /rw_data/wifi/daemon.log 2>/dev/null > "$d/wifi-daemon.log"
    tail -200 /rw_data/wifi/ap.log 2>/dev/null > "$d/ap.log"
    tail -200 /rw_data/wifi/wpa_supplicant.log 2>/dev/null > "$d/wpa_supplicant.log"
    dmesg 2>/dev/null | grep -iE "dhd|wlan|cfg80211|mac80211|brcm|mlan|WLC_E|deauth|disassoc|beacon|roam|coex|txfail" \
        | tail -160 > "$d/dmesg-wifi.txt"
    ( dmesg -T 2>/dev/null || dmesg 2>/dev/null ) | tail -150 > "$d/dmesg.txt"
    journalctl -b --no-pager 2>/dev/null | tail -250 > "$d/journal.txt"
    ls -1dt "$OUT"/* 2>/dev/null | tail -n +11 | while read -r old; do rm -rf "$old"; done
    log "snapshot $d ($reason)"
}

last_app=$(pidof AppProjection 2>/dev/null | awk '{print $1}')
last_relay=$(pidof aa_relay 2>/dev/null | awk '{print $1}')
last_bridge=$(pidof aa_spp_bridge_ap 2>/dev/null | awk '{print $1}')
last_closed=$(grep -c 'phone closed' /tmp/aa_relay.log 2>/dev/null || true)
case "$last_closed" in ''|*[!0-9]*) last_closed=0 ;; esac
ping_fail=0
slow_count=0
last_wifi_snap=0
last_slow_snap=0
last_drop_snap=0
last_drop_reset=0
drop_pending=0
drop_time=0
drop_accept=0
last_assoc=$(assoc_count)
case "$last_assoc" in ''|*[!0-9]*) last_assoc=0 ;; esac
last_assoc_snap=0
log "watchdog start app=${last_app:-none} relay=${last_relay:-none} bridge=${last_bridge:-none} closed=$last_closed"
tick=0
while :; do
    sleep 2
    tick=$((tick + 1))
    app=$(pidof AppProjection 2>/dev/null | awk '{print $1}')
    relay=$(pidof aa_relay 2>/dev/null | awk '{print $1}')
    bridge=$(pidof aa_spp_bridge_ap 2>/dev/null | awk '{print $1}')
    if [ -z "$last_app" ] && [ -n "$app" ]; then last_app="$app"; fi
    if [ -z "$last_relay" ] && [ -n "$relay" ]; then last_relay="$relay"; fi
    if [ -z "$last_bridge" ] && [ -n "$bridge" ]; then last_bridge="$bridge"; fi
    reason=""
    if [ -n "$last_app" ] && [ "$app" != "$last_app" ]; then reason="appprojection"; fi
    if [ -n "$last_relay" ] && [ "$relay" != "$last_relay" ]; then reason="${reason:+$reason+}relay"; fi
    if [ -n "$last_bridge" ] && [ "$bridge" != "$last_bridge" ]; then reason="${reason:+$reason+}bridge"; fi
    if [ -n "$reason" ]; then
        snapshot "$reason"
        last_app=$app; last_relay=$relay; last_bridge=$bridge
    fi

    # AA session dropped without a process restart (relay saw "phone closed").
    if [ -f /tmp/aa_relay.log ]; then
        closed=$(grep -c 'phone closed' /tmp/aa_relay.log 2>/dev/null || true)
        case "$closed" in ''|*[!0-9]*) closed=0 ;; esac
        case "$closed" in ''|*[!0-9]*) closed=0 ;; esac
        if [ "$closed" -lt "$last_closed" ]; then
            last_closed=$closed          # relay log rotated
        elif [ "$closed" -gt "$last_closed" ]; then
            now_drop=$(date +%s 2>/dev/null || echo 0)
            # Switching the daemon to client / tearing down the AP makes the
            # phone close the TCP session; that is not an AA crash.
            if grep -q '"applying":true' /rw_data/wifi/status.json 2>/dev/null || ! ap_active; then
                log "session-drop ignored (AP switching/applying)"
                last_closed=$closed
                ping_fail=0
                drop_pending=0
            else
                if [ $((now_drop - last_drop_snap)) -ge 60 ]; then
                    snapshot "session-drop"
                    last_drop_snap=$now_drop
                else
                    log "session-drop suppressed (cooldown)"
                fi
                # The phone normally reconnects in ~5 s.  Do not reset the
                # transport immediately; arm a delayed reset and let the next
                # loop cancel it if the phone is back.
                if [ "$drop_pending" != "1" ]; then
                    drop_pending=1
                    drop_time=$now_drop
                    drop_accept=$(grep -c 'accept from' /tmp/aa_relay.log 2>/dev/null || true)
                    case "$drop_accept" in ''|*[!0-9]*) drop_accept=0 ;; esac
                fi
                last_closed=$closed
                ping_fail=0
            fi
        fi
    fi

    # Delayed reset: only if the phone did not come back within 15 s.
    if [ "$drop_pending" = "1" ]; then
        now_reset=$(date +%s 2>/dev/null || echo 0)
        accept_now=$(grep -c 'accept from' /tmp/aa_relay.log 2>/dev/null || true)
        case "$accept_now" in ''|*[!0-9]*) accept_now=0 ;; esac
        tcp_up=0
        awk 'NR>1 && $2 ~ /:149D$/ && $4=="01"{f=1} END{exit !f}' /proc/net/tcp 2>/dev/null && tcp_up=1
        if [ "$tcp_up" = "1" ] || [ "$accept_now" -gt "$drop_accept" ]; then
            log "session-drop: phone reconnected (accept $drop_accept -> $accept_now, tcp=$tcp_up)"
            drop_pending=0
        elif [ $((now_reset - drop_time)) -ge 15 ]; then
            if [ $((now_reset - last_drop_reset)) -ge 30 ]; then
                log "session-drop: no reconnect in 15s, resetting AA transport (relay/bridge/ListenSPP)"
                ( /rw_data/aa/bin/aa-on.sh --prep >> /rw_data/aa/aa_on.log 2>&1 ) &
                last_drop_reset=$now_reset
            fi
            drop_pending=0
        fi
    fi

    # AP association failures (the second phone hitting carplay_max_sta=1).
    if ap_active; then
        assoc=$(assoc_count)
        case "$assoc" in ''|*[!0-9]*) assoc=0 ;; esac
        if [ "$assoc" -lt "$last_assoc" ]; then
            last_assoc=$assoc
        elif [ "$assoc" -gt "$last_assoc" ]; then
            now_assoc=$(date +%s 2>/dev/null || echo 0)
            if [ $((now_assoc - last_assoc_snap)) -ge 60 ]; then
                snapshot "wifi-assoc"
                last_assoc_snap=$now_assoc
            else
                log "wifi-assoc suppressed (cooldown)"
            fi
            last_assoc=$assoc
        fi
    fi

    # every 2 s while an AA TCP session is up: sample the Wi-Fi link.
    # Do not treat ping loss as wifi-loss while the AP is still applying the
    # carplay mode switch (the firmware has no link yet and drops pings).
    if session_active && [ $((tick % 5)) -eq 0 ] && ! grep -q '"applying":true' /rw_data/wifi/status.json 2>/dev/null; then
        telemetry_sample
        if [ "${ping_ms:-}" = "loss" ]; then
            ping_fail=$((ping_fail + 1))
        else
            ping_fail=0
        fi
        slow=0
        case "${ping_ms:-}" in
            ''|'-'|'loss') ;;
            *) if awk -v p="$ping_ms" 'BEGIN{exit !(p+0 > 500)}'; then slow=1; fi ;;
        esac
        if [ "$slow" = "1" ]; then
            slow_count=$((slow_count + 1))
        else
            slow_count=0
        fi
        now=$(date +%s 2>/dev/null || echo 0)
        if [ "$ping_fail" -ge 2 ] && [ $((now - last_wifi_snap)) -ge 120 ]; then
            snapshot "wifi-loss"
            last_wifi_snap=$now
            ping_fail=0
        fi
        if [ "$slow_count" -ge 1 ] && [ $((now - last_slow_snap)) -ge 120 ]; then
            snapshot "wifi-slow"
            last_slow_snap=$now
            slow_count=0
        fi
    fi

    # Per-profile Bluetooth enforcement removed 2026-12-29 (manual AA phone
    # selection on the phone; all paired phones allowed).

    # every 30 s: rolling relay history (session drops without a process restart)
    if [ $((tick % 15)) -eq 0 ]; then
        {
            echo "=== $(date -u 2>/dev/null) app=$app relay=$relay bridge=$bridge"
            tail -80 /tmp/aa_relay.log 2>/dev/null
        } > "$AA/relay-history.tmp" 2>/dev/null && mv -f "$AA/relay-history.tmp" "$AA/relay-history.log"
    fi
done
