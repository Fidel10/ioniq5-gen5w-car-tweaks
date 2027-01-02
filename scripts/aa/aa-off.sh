#!/bin/sh
# Stop AA and return to client/IOT. Optionally restore the stock lib.
#   aa-off.sh                keep the patched lib, stop AP/relay/bridge, stock vbtd
#   aa-off.sh --restore-lib  also restore /rw_data/aa/liblinux_prev.so
set -u
AA=/rw_data/aa
BIN=$AA/bin
HTTP=$BIN/aa-http
LOG=$AA/aa_off.log
log(){ echo "$(date -u 2>/dev/null) $*" >> "$LOG" 2>/dev/null; }

POPUP_XML=/app/share/SystemPopup/popup/noti_popup.xml
popup_unbind(){
    grep -q " $POPUP_XML " /proc/mounts 2>/dev/null && umount "$POPUP_XML" 2>/dev/null || true
    rm -f /tmp/aa/noti_popup.xml 2>/dev/null || true
}

popup_unbind

[ -x "$HTTP" ] && "$HTTP" POST /mode?value=client >> "$LOG" 2>&1
if [ -f "$AA/keepalive.pid" ]; then
    kill "$(cat "$AA/keepalive.pid" 2>/dev/null)" 2>/dev/null || true
    rm -f "$AA/keepalive.pid"
fi
if [ -f "$AA/ev-soc.pid" ]; then
    kill "$(cat "$AA/ev-soc.pid" 2>/dev/null)" 2>/dev/null || true
    rm -f "$AA/ev-soc.pid"
fi
/sbin/start-stop-daemon --stop --pidfile "$AA/aa_relay.pid" --retry TERM/1/KILL/1 2>/dev/null || true
/sbin/start-stop-daemon --stop --pidfile "$AA/bridge.pid" --retry TERM/1/KILL/1 2>/dev/null || true
rm -f "$AA/aa_relay.pid" "$AA/bridge.pid"
if [ -f "$AA/tbt-ensure.pid" ]; then
    kill "$(cat "$AA/tbt-ensure.pid" 2>/dev/null)" 2>/dev/null || true
    rm -f "$AA/tbt-ensure.pid"
fi
for p in $(pidof aa-tbt-follow 2>/dev/null); do kill "$p" 2>/dev/null || true; done
[ -x "$BIN/aa-fw-5277.sh" ] && "$BIN/aa-fw-5277.sh" off >> "$LOG" 2>&1

# restore the stock vbtd symlink (the patched one lives only in /tmp)
if [ -e /app/bin/vbtd-51 ]; then
    rm -f /tmp/vbtd
    ln -s /app/bin/vbtd-51 /tmp/vbtd
    systemctl restart vbtd.service 2>/dev/null || true
fi

if [ "${1:-}" = "--restore-lib" ] && [ -f "$AA/liblinux_prev.so" ]; then
    mount -o remount,rw / 2>/dev/null || true
    cp -f "$AA/liblinux_prev.so" /app/lib/liblinux-head-unit.so
    sync
    mount -o remount,ro / 2>/dev/null || true
    kill $(pidof AppProjection) 2>/dev/null || true
    log "stock lib restored"
fi
log "AA off, mode=client"
echo "AA off"
