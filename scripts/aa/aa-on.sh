#!/bin/sh
# Start the validated AP-mode wireless AA stack on the car.
# Manual: aa-on.sh   Boot: aa-on.sh --boot (requires /rw_data/aa/boot_aa)
set -u
AA=/rw_data/aa
BIN=$AA/bin
HTTP=$BIN/aa-http
LOG=$AA/aa_on.log
LIB=$AA/liblinux_pure_v5.so
VBTD=$AA/vbtd.connectable
RELAY=$AA/aa_relay
BRIDGE=$AA/aa_spp_bridge_ap
BOOT=${1:-}

log(){ echo "$(date -u 2>/dev/null) $*" >> "$LOG" 2>/dev/null; }
[ "$BOOT" = "--boot" ] && [ ! -f "$AA/boot_aa" ] && exit 0

# OEM Phone Projection popup still says USB; switch the wired-only strings to
# the OEM "via an approved USB cable or wirelessly" translations RAM-only
# (reversible, same approach as addioCable f311a26e).
POPUP_XML=/app/share/SystemPopup/popup/noti_popup.xml
POPUP_RUN=/tmp/aa/noti_popup.xml
popup_bind(){
    [ -f "$POPUP_XML" ] || return 0
    grep -q " $POPUP_XML " /proc/mounts 2>/dev/null && return 0
    mkdir -p /tmp/aa
    if sed -e 's/STR_CST_BTN_USB_AA_CP/STR_CST_PP_WIRE_WIRELESS_ON/g' \
           -e 's/STR_CST_BTN_CONNECTION_AA_CP/STR_CST_PP_WIRE_WIRELESS_OFF/g' \
           "$POPUP_XML" > "$POPUP_RUN" 2>/dev/null && [ -s "$POPUP_RUN" ] &&
       grep -q 'STR_CST_PP_WIRE_WIRELESS_' "$POPUP_RUN"; then
        chmod 644 "$POPUP_RUN"
        chsmack -a '_' "$POPUP_RUN" 2>/dev/null || true
        mount --bind "$POPUP_RUN" "$POPUP_XML" 2>/dev/null && \
            log "popup UI: wireless Phone Projection text bound" || \
            log "popup UI: bind failed"
    else
        log "popup UI: noti_popup.xml not rewritten"
    fi
}

log "aa-on start (arg=${BOOT:-manual})"
[ -x "$HTTP" ] || { log "missing $HTTP"; exit 1; }
mkdir -p "$BIN"
popup_bind

# --- 0. Wait for session bus env and vbtd at boot
i=0
while [ $i -lt 45 ]; do
    [ -s /tmp/session_appmgr.env ] && pidof vbtd >/dev/null 2>&1 && break
    i=$((i+1)); sleep 1
done

# Prime Broadcom CLM country early so 5 GHz AP bring-up works on cold boot.
command -v wl >/dev/null 2>&1 && wl -i wlan0 country AZ 2>/dev/null || true

# --- 1. patched liblinux (persistent; install only if stock and source exists)
md5=$(md5sum /app/lib/liblinux-head-unit.so 2>/dev/null | cut -d' ' -f1)
if [ "$md5" != "a7876c2c6547460d651c1399217d6f01" ]; then
    if [ -f "$LIB" ]; then
        log "installing patched liblinux (was $md5)"
        mount -o remount,rw / 2>/dev/null || true
        cp -f /app/lib/liblinux-head-unit.so "$AA/liblinux_prev.so" 2>/dev/null || true
        cp -f "$LIB" /app/lib/liblinux-head-unit.so
        sync
        mount -o remount,ro / 2>/dev/null || true
        kill $(pidof AppProjection) 2>/dev/null || true
        sleep 2
    else
        log "lib not patched and $LIB missing"; exit 1
    fi
fi

# --- 2. patched vbtd as a real /tmp/vbtd
sha=$(sha256sum /tmp/vbtd 2>/dev/null | cut -d' ' -f1)
if [ "$sha" != "459d9147735a268fb05d225f8e6b4d268985057e553404d9f80cd5bb566e2282" ]; then
    [ -f "$VBTD" ] || { log "missing $VBTD"; exit 1; }
    log "installing patched vbtd"
    cp -f "$VBTD" /tmp/vbtd.new
    chmod 755 /tmp/vbtd.new
    chsmack -e App::bluetooth /tmp/vbtd.new 2>/dev/null || true
    chsmack -a _ /tmp/vbtd.new 2>/dev/null || true
    rm -f /tmp/vbtd
    mv -f /tmp/vbtd.new /tmp/vbtd
    rm -f /run/iap2bt/txlock
    systemctl restart vbtd.service 2>/dev/null || true
fi

# --- 3. SPP registration is deferred until the AP is up (register_spp),
# so the phone is not told to join Wi-Fi / ConnectSPP before 10.10.0.1.
register_spp() {
    BUS=$(sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' /tmp/session_appmgr.env 2>/dev/null | head -1)
    [ -n "$BUS" ] || return 0
    export DBUS_SESSION_BUS_ADDRESS="$BUS"
    i=0
    while [ $i -lt 45 ]; do
        if dbus-send --session --print-reply --reply-timeout=1500 \
            --dest=org.bluez.Adapter.Adapter.v2_0_lge1 --type=method_call \
            /lge1 org.bluez.Adapter.Adapter.v2_0.setConnectableAttribute boolean:true >/dev/null 2>&1; then
            break
        fi
        i=$((i+1)); sleep 1
    done
    log "vbtd dbus ready after ${i}s"
    dbus-send --session --dest=org.bluez.Adapter.Adapter.v2_0_lge1 --type=method_call \
        /lge1 org.bluez.Adapter.Adapter.v2_0.setDiscoverableAttribute boolean:true >/dev/null 2>&1
    dbus-send --session --dest=org.bluez.Adapter.Adapter.v2_0_lge1 --type=method_call --print-reply \
        /lge1 org.bluez.Adapter.Adapter.v2_0.ListenSPP \
        string:"4DE17A00-52CB-11E6-BDF4-0800200C9A66" string:"Android Auto" >> "$LOG" 2>&1
    # Per-profile phone enforcement removed 2026-12-29: the phone is chosen
    # manually on Android Auto; all paired phones are allowed.
}

# --- 4. relay + bridge + keepalive (fresh relay log for the watchdog)
if [ -f "$AA/keepalive.pid" ]; then
    kill "$(cat "$AA/keepalive.pid" 2>/dev/null)" 2>/dev/null || true
    rm -f "$AA/keepalive.pid"
fi
/sbin/start-stop-daemon --stop --pidfile "$AA/aa_relay.pid" --retry TERM/1/KILL/1 2>/dev/null || true
/sbin/start-stop-daemon --stop --pidfile "$AA/bridge.pid" --retry TERM/1/KILL/1 2>/dev/null || true
rm -f "$AA/aa_relay.pid" "$AA/bridge.pid" /run/iap2bt/txlock
[ -f /tmp/aa_relay.log ] && mv -f /tmp/aa_relay.log /tmp/aa_relay.log.prev
/sbin/start-stop-daemon --start --background --make-pidfile \
    --pidfile "$AA/aa_relay.pid" --exec "$RELAY"
/sbin/start-stop-daemon --start --background --make-pidfile \
    --pidfile "$AA/bridge.pid" --exec "$BRIDGE"
sleep 1

# Keepalive: re-register ListenSPP and restart bridge if vbtd restarts or finished init late.
# Skipped permanently while /rw_data/aa/lean exists (lean mode, aa-lean.sh on).
if [ ! -f "$AA/lean" ]; then
(
    # keepalive.pid is written by the parent with the subshell PID ($!), not $$.
    last_vbtd=$(pidof vbtd 2>/dev/null | awk '{print $1}')
    ticks=0
    while :; do
        sleep 5
        ticks=$((ticks+1))
        BUS=$(sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' /tmp/session_appmgr.env 2>/dev/null | head -1)
        [ -n "$BUS" ] && export DBUS_SESSION_BUS_ADDRESS="$BUS"
        cur_vbtd=$(pidof vbtd 2>/dev/null | awk '{print $1}')
        if [ -n "$cur_vbtd" ] && [ "$cur_vbtd" != "$last_vbtd" ]; then
            log "keepalive: vbtd pid changed ($last_vbtd -> $cur_vbtd), restarting bridge + ListenSPP"
            /sbin/start-stop-daemon --stop --pidfile "$AA/bridge.pid" --retry TERM/1/KILL/1 2>/dev/null || true
            rm -f "$AA/bridge.pid" /run/iap2bt/txlock
            /sbin/start-stop-daemon --start --background --make-pidfile \
                --pidfile "$AA/bridge.pid" --exec "$BRIDGE"
            sleep 2
            dbus-send --session --dest=org.bluez.Adapter.Adapter.v2_0_lge1 --type=method_call --print-reply \
                /lge1 org.bluez.Adapter.Adapter.v2_0.ListenSPP \
                string:"4DE17A00-52CB-11E6-BDF4-0800200C9A66" string:"Android Auto" >> "$LOG" 2>&1
            last_vbtd="$cur_vbtd"
        elif ! pidof aa_spp_bridge_ap >/dev/null 2>&1; then
            log "keepalive: bridge missing, restarting"
            rm -f "$AA/bridge.pid" /run/iap2bt/txlock
            /sbin/start-stop-daemon --start --background --make-pidfile \
                --pidfile "$AA/bridge.pid" --exec "$BRIDGE"
        fi
        # Re-assert ListenSPP at T+15s and T+30s after start in case BSA settled late on cold boot,
        # and keep connectable ONLY while no AA TCP session (:5277 = :149D) is established.
        if ! awk 'NR>1 && $2 ~ /:149D$/ && $4=="01"{f=1} END{exit !f}' /proc/net/tcp 2>/dev/null; then
            if grep -q '"ap_active":true' /rw_data/wifi/status.json 2>/dev/null; then
                if [ "$ticks" -eq 3 ] || [ "$ticks" -eq 6 ]; then
                    dbus-send --session --dest=org.bluez.Adapter.Adapter.v2_0_lge1 --type=method_call \
                        /lge1 org.bluez.Adapter.Adapter.v2_0.ListenSPP \
                        string:"4DE17A00-52CB-11E6-BDF4-0800200C9A66" string:"Android Auto" >/dev/null 2>&1
                fi
                dbus-send --session --dest=org.bluez.Adapter.Adapter.v2_0_lge1 --type=method_call \
                    /lge1 org.bluez.Adapter.Adapter.v2_0.setConnectableAttribute boolean:true >/dev/null 2>&1
            fi
        fi
    done
) >/dev/null 2>&1 &
echo $! > "$AA/keepalive.pid"
else
    log "lean mode: keepalive disabled"
fi

# Wait for the patched core TcpServer before exposing the AP.
i=0
while [ $i -lt 60 ]; do
    (netstat -ltn 2>/dev/null || ss -ltn 2>/dev/null) | grep -q ':5278' && break
    i=$((i+1)); sleep 1
done
log "core5278=$( (netstat -ltn 2>/dev/null || ss -ltn 2>/dev/null) | grep -c ':5278')"

# --- 5. firewall 5277 on the AP subnet
fw_on() {
    if [ -x "$BIN/aa-fw-5277.sh" ]; then
        AA_AP_SUBNET=10.10.0.0/24 "$BIN/aa-fw-5277.sh" on >> "$LOG" 2>&1
    else
        IPT=/usr/sbin/iptables; [ -x "$IPT" ] || IPT=/sbin/iptables; [ -x "$IPT" ] || IPT=iptables
        "$IPT" -N AA_RELAY_5277 2>/dev/null || true
        "$IPT" -C AA_RELAY_5277 -s 10.10.0.0/24 -p tcp --dport 5277 -j ACCEPT 2>/dev/null || \
            "$IPT" -I AA_RELAY_5277 1 -s 10.10.0.0/24 -p tcp --dport 5277 -j ACCEPT
        "$IPT" -C INPUT -i wlan0 -j AA_RELAY_5277 2>/dev/null || \
            "$IPT" -I INPUT 1 -i wlan0 -j AA_RELAY_5277
    fi
}
fw_on

if [ "$BOOT" = "--prep" ]; then
    register_spp
    log "prep done (relay/bridge/keepalive/firewall ready; AP left to the caller)"
    exit 0
fi

# --- 5b. EV model (opt-in /rw_data/aa/boot_ev)
if [ -f "$AA/boot_ev" ] && [ -x "$AA/ev/ndg_inject" ] && [ -f "$AA/ev/ev_aa_model.so" ]; then
    i=0
    while [ $i -lt 60 ]; do
        P=$(pidof AppProjection 2>/dev/null | awk '{print $1}')
        [ -n "$P" ] && break
        i=$((i+1)); sleep 1
    done
    P=$(pidof AppProjection 2>/dev/null | awk '{print $1}')
    if [ -n "$P" ] && ! grep -q ev_aa_model "/proc/$P/maps" 2>/dev/null; then
        SOC=""
        j=0
        while [ "$j" -lt 30 ]; do
            SOC=$(grep -o '"soc_pct":[0-9.]*' /rw_data/battery/status.json 2>/dev/null | head -1 | cut -d: -f2 | cut -d. -f1)
            if [ -n "$SOC" ] && [ "$SOC" -gt 0 ] && grep -q '"soc_valid":true' /rw_data/battery/status.json 2>/dev/null; then
                break
            fi
            SOC=""
            j=$((j + 1))
            sleep 2
        done
        [ -n "$SOC" ] || SOC=-1
        BUS=$(sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' /tmp/session_appmgr.env 2>/dev/null | head -1)
        cat > /tmp/ev_aa_model.conf <<EOF
EV_AA_CAPACITY_WH=67000
EV_AA_SOC=$SOC
EV_AA_CURVE=0
EV_AA_FUEL_FIX=1
EV_AA_CONNECTORS=2,5
EV_AA_AUTOARM=1
EV_AA_DBUS_SEND=/usr/bin/dbus-send
EV_AA_DBUS_ADDR=$BUS
EOF
        log "ev: injecting into pid=$P soc=$SOC"
        "$AA/ev/ndg_inject" "$P" "$AA/ev/ev_aa_model.so" >> "$LOG" 2>&1
        sleep 1
    fi
    if [ -x "$AA/bin/ev-soc-follow.sh" ]; then
        setsid "$AA/bin/ev-soc-follow.sh" </dev/null >/dev/null 2>&1 &
        log "ev: soc follower started"
    fi
fi

# --- 5c. AA TBT nav shim + Gen3 HUD/cluster follower (no libhudshim)
if [ -f "$AA/tbt/tbt_aa.so" ] && [ -x "$AA/bin/aa-tbt-ensure.sh" ]; then
    if [ ! -f "$AA/tbt-ensure.pid" ] || ! kill -0 "$(cat "$AA/tbt-ensure.pid" 2>/dev/null)" 2>/dev/null; then
        setsid "$AA/bin/aa-tbt-ensure.sh" >/dev/null 2>&1 < /dev/null &
        log "tbt: ensure started"
    fi
fi

# --- 6. AP (the daemon has no wget/curl; we ship aa-http)
i=0
while [ $i -lt 60 ]; do
    "$HTTP" GET /status >/dev/null 2>&1 && break
    i=$((i+1)); sleep 1
done
log "starting AP"

for attempt in 1 2; do
    "$HTTP" POST /carplay/start >> "$LOG" 2>&1
    i=0
    while [ $i -lt 30 ]; do
        ip -4 addr show wlan0 2>/dev/null | grep -q '10.10.0.1' && break
        i=$((i+1)); sleep 1
    done
    ip -4 addr show wlan0 2>/dev/null | grep -q '10.10.0.1' && break
    log "AP attempt $attempt did not reach 10.10.0.1; retrying"
    sleep 2
done
if ! ip -4 addr show wlan0 2>/dev/null | grep -q '10.10.0.1'; then
    log "AP failed to get 10.10.0.1"
    "$HTTP" POST /mode?value=client >> "$LOG" 2>&1
    "$BIN/aa-fw-5277.sh" off >> "$LOG" 2>&1 || true
    exit 1
fi
fw_on
log "AP up at 10.10.0.1"
register_spp

# --- 7. optional watchdog: only if AA_WATCHDOG_SECONDS is explicitly set;
# never drops a live session. Manual/boot AP stays until the user stops it.
WATCH=${AA_WATCHDOG_SECONDS:-0}
if [ "$WATCH" -gt 0 ]; then
    (
        sleep "$WATCH"
        if ! grep -q 'accept from' /tmp/aa_relay.log 2>/dev/null; then
            log "watchdog: no phone accept in ${WATCH}s, returning to client"
            "$HTTP" POST /mode?value=client >> "$LOG" 2>&1
            [ -x "$BIN/aa-fw-5277.sh" ] && "$BIN/aa-fw-5277.sh" off >> "$LOG" 2>&1
        else
            log "watchdog: phone session seen, keeping AP"
        fi
    ) >/dev/null 2>&1 &
    log "watchdog ${WATCH}s armed"
else
    log "watchdog disabled"
fi
log "done"
