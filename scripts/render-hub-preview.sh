#!/bin/sh
# Render the HubPrototype.qml design mock to design/screenshots/hub-prototype.png.
# Needs qmlscene + Qt 5 Quick (software backend); no car and no OEM libs.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

if ! command -v qmlscene >/dev/null 2>&1; then
    echo "qmlscene missing (Debian/Ubuntu: apt-get install qmlscene)" >&2
    exit 1
fi

cp "$ROOT/reference/qml/HubPrototype.qml" "$TMP/HubPrototype.qml"
cat > "$TMP/HubPreview.qml" <<EOF
import QtQuick 2.0
Item {
    width: 1280; height: 480
    HubPrototype { id: hub; anchors.fill: parent }
    Timer {
        interval: 900; running: true; repeat: false
        onTriggered: {
            hub.grabToImage(function(result) {
                result.saveToFile("$TMP/hub-prototype.png")
                Qt.quit()
            })
        }
    }
}
EOF

cd "$TMP"
QT_QUICK_BACKEND=software QT_QPA_PLATFORM=offscreen qmlscene "$TMP/HubPreview.qml" >/dev/null 2>&1

mkdir -p "$ROOT/design/screenshots"
cp "$TMP/hub-prototype.png" "$ROOT/design/screenshots/hub-prototype.png"
echo "wrote $ROOT/design/screenshots/hub-prototype.png"
