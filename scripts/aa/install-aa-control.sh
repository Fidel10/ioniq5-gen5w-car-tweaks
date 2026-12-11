#!/bin/sh
# Install the opt-in AA control scripts and boot unit on the car.
#   sh install-aa-control.sh          # install (unit enabled, marker absent -> inert)
#   sh install-aa-control.sh --remove # disable/remove the unit and the marker
set -eu
DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
AA=/rw_data/aa
UNIT=/etc/systemd/system/aa-boot.service

if [ "${1:-}" = "--remove" ]; then
    mount -o remount,rw / 2>/dev/null || true
    systemctl disable --now aa-boot.service 2>/dev/null || true
    rm -f "$UNIT" "$AA/boot_aa"
    systemctl daemon-reload 2>/dev/null || true
    mount -o remount,ro / 2>/dev/null || true
    echo "aa-control removed"
    exit 0
fi

mkdir -p "$AA/bin" "$AA/backup"
cp -f "$DIR/aa-ap-toggle.sh" "$AA/bin/aa-ap-toggle.sh"
cp -f "$DIR/aa-boot.sh" "$AA/bin/aa-boot.sh"
cp -f "$DIR/../usb/pull-all.sh" "$AA/bin/pull-all.sh"
cp -f "$DIR/aa-fw-5277.sh" "$AA/bin/aa-fw-5277.sh"
chmod 755 "$AA/bin/aa-ap-toggle.sh" "$AA/bin/aa-boot.sh" "$AA/bin/pull-all.sh" "$AA/bin/aa-fw-5277.sh"

mount -o remount,rw / 2>/dev/null || true
cp -f "$DIR/aa-boot.service" "$UNIT"
systemctl daemon-reload
systemctl enable aa-boot.service >/dev/null 2>&1 || true
mount -o remount,ro / 2>/dev/null || true

echo "installed $AA/bin/aa-ap-toggle.sh and $UNIT"
echo "marker absent: aa-boot is inert until '$AA/bin/aa-ap-toggle.sh on'"
