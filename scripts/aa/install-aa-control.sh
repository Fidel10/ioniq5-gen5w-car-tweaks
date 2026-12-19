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
    systemctl disable --now aa-boot.service aa-watch.service 2>/dev/null || true
    rm -f "$UNIT" /etc/systemd/system/aa-watch.service "$AA/boot_aa"
    systemctl daemon-reload 2>/dev/null || true
    mount -o remount,ro / 2>/dev/null || true
    echo "aa-control removed"
    exit 0
fi

mkdir -p "$AA/bin" "$AA/backup"
cp -f "$DIR/aa-ap-toggle.sh" "$AA/bin/aa-ap-toggle.sh"
cp -f "$DIR/aa-boot.sh" "$AA/bin/aa-boot.sh"
cp -f "$DIR/aa-on.sh" "$AA/bin/aa-on.sh"
cp -f "$DIR/aa-off.sh" "$AA/bin/aa-off.sh"
cp -f "$DIR/aa-status.sh" "$AA/bin/aa-status.sh"
cp -f "$DIR/aa-tile-remove.sh" "$AA/bin/aa-tile-remove.sh"
cp -f "$DIR/aa-fw-5277.sh" "$AA/bin/aa-fw-5277.sh"
cp -f "$DIR/aa-watch.sh" "$AA/bin/aa-watch.sh"
cp -f "$DIR/aa-lean.sh" "$AA/bin/aa-lean.sh"
cp -f "$DIR/aa-profile-bt.sh" "$AA/bin/aa-profile-bt.sh"
cp -f "$DIR/profile-bt.conf.sample" "$AA/profile-bt.conf.sample"
[ -f "$AA/profile-bt.conf" ] || \
    echo "note: create $AA/profile-bt.conf from profile-bt.conf.sample" >&2
cp -f "$DIR/../usb/pull-all.sh" "$AA/bin/pull-all.sh"
[ -f "$DIR/aa-http" ] && cp -f "$DIR/aa-http" "$AA/bin/aa-http"
chmod 755 "$AA/bin/aa-ap-toggle.sh" "$AA/bin/aa-boot.sh" "$AA/bin/aa-on.sh" "$AA/bin/aa-off.sh" "$AA/bin/aa-status.sh" "$AA/bin/aa-tile-remove.sh" "$AA/bin/aa-fw-5277.sh" "$AA/bin/aa-watch.sh" "$AA/bin/aa-lean.sh" "$AA/bin/aa-profile-bt.sh" "$AA/bin/pull-all.sh"
[ -x "$AA/bin/aa-http" ] && chmod 755 "$AA/bin/aa-http"

mount -o remount,rw / 2>/dev/null || true
cp -f "$DIR/aa-boot.service" "$UNIT"
cp -f "$DIR/aa-watch.service" /etc/systemd/system/aa-watch.service
systemctl daemon-reload
systemctl enable aa-boot.service aa-watch.service >/dev/null 2>&1 || true
systemctl restart aa-watch.service >/dev/null 2>&1 || true
mount -o remount,ro / 2>/dev/null || true

echo "installed $AA/bin/aa-ap-toggle.sh and $UNIT"
echo "marker absent: aa-boot is inert until '$AA/bin/aa-ap-toggle.sh on'"
