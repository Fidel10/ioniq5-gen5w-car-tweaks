#!/bin/sh
# Remove the main-menu AA tile and restore the QML before it was added.
# Run on the car (root) when it is reachable; safe to repeat.
set -u
Q=/app/share/AppHomeScreen/qml_eco3.0/HomeScreen/QHMI_HomeScreenMain_Advanced.qml
C=/app/share/AppHomeScreen/qml_eco3.0/component/AaTile.qml
B=/rw_data/tweaks/QHMI_HomeScreenMain_Advanced.before-aatile.qml
T=/rw_data/tweaks/QHMI_HomeScreenMain_Advanced.before-tile-remove.qml

[ -f "$B" ] || { echo "missing $B"; exit 1; }

if [ -f "$Q" ]; then
    cp -f "$Q" "$T" 2>/dev/null || true
    mount -o remount,rw / 2>/dev/null || true
    cp -f "$B" "$Q"
    chmod 644 "$Q"
    sync
    mount -o remount,ro / 2>/dev/null || true
fi
if [ -f "$C" ]; then
    cp -f "$C" /rw_data/tweaks/AaTile.removed.qml 2>/dev/null || true
    rm -f "$C"
fi

BUS=$(sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' /tmp/session_appmgr.env 2>/dev/null | head -1)
if [ -n "$BUS" ]; then
    export DBUS_SESSION_BUS_ADDRESS="$BUS"
    dbus-send --session --type=method_call --dest=com.lge.avn.applauncher \
        /Request com.lge.avn.applauncher.request.terminate int32:11 >/dev/null 2>&1 || true
    sleep 2
    for i in 1 2 3; do
        dbus-send --session --type=method_call --dest=com.lge.avn.applauncher \
            /Request com.lge.avn.applauncher.request.launch int32:11 \
            string:AppHomeScreen string:/app/bin/AppHomeScreen >/dev/null 2>&1 && break
        sleep 2
    done
fi
echo "AA tile removed"
