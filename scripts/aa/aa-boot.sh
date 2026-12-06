#!/bin/sh
# Boot hook for the opt-in AA test stack. Does nothing unless
# /rw_data/aa/boot_aa exists, so installing the unit never forces AA.
set -u
AA=/rw_data/aa
LOG=$AA/boot.log
BUS=$(sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' /tmp/session_appmgr.env 2>/dev/null | head -n1)

[ -f "$AA/boot_aa" ] || exit 0
log(){ echo "$(date -u 2>/dev/null) $*" >> "$LOG" 2>/dev/null; }
log "boot: marker present; waiting for vbtd"

i=0
while [ $i -lt 60 ]; do
    pidof vbtd-51 vbtd-63 >/dev/null 2>&1 && break
    i=$((i+1)); sleep 1
done
pidof vbtd-51 vbtd-63 >/dev/null 2>&1 || { log "boot: vbtd missing"; exit 1; }

[ -n "$BUS" ] || { log "boot: no session bus"; exit 1; }
DBUS_SESSION_BUS_ADDRESS="$BUS" dbus-send --session \
    --dest=org.bluez.Adapter.Adapter.v2_0_lge1 --type=method_call --print-reply \
    /lge1 org.bluez.Adapter.Adapter.v2_0.ListenSPP \
    string:"4DE17A00-52CB-11E6-BDF4-0800200C9A66" string:"Android Auto" \
    >> "$LOG" 2>&1
log "boot: ListenSPP rc=$?"
exit 0
