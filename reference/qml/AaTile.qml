// SPDX-FileCopyrightText: 2026 The SCOURGE Project contributors
// SPDX-License-Identifier: AGPL-3.0-only
// AA_AP_TILE_260128 — main-menu tile: Android Auto symbol, no label.
import QtQuick 2.0
import "common"
import HMIEVENTS 1.0
import AppHome_Enum 1.0

Item {
    id: root
    width: 306
    height: 249
    signal clicked()

    property string mode: "off"
    property bool busy: false

    function refresh() {
        var xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200 || xhr.status === 0) {
                    try {
                        var d = JSON.parse(xhr.responseText)
                        if (typeof d.mode === "string") root.mode = d.mode
                    } catch (e) {}
                }
            }
        }
        xhr.open("GET", "http://127.0.0.1:8090/status")
        xhr.send()
    }

    function toggle() {
        if (busy) return
        busy = true
        var path = (mode === "carplay") ? "/mode?value=client" : "/carplay/start"
        var xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                busy = false
                refresh()
            }
        }
        xhr.open("POST", "http://127.0.0.1:8090" + path)
        xhr.send()
    }

    Q_ThemeImage {
        id: bg
        anchors.centerIn: parent
        themeSource: mouseArea.pressed ? defineModel.home_bg_icon_p : defineModel.home_bg_icon_n
    }

    Canvas {
        id: aaIcon
        anchors.top: parent.top
        anchors.topMargin: 51
        anchors.horizontalCenter: parent.horizontalCenter
        width: 99
        height: 99
        opacity: root.busy ? 0.5 : 1

        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            var c = 49.5, r = 35
            ctx.strokeStyle = (root.mode === "carplay") ? "#4CAF50" : "#4A9EFF"
            ctx.fillStyle = ctx.strokeStyle
            ctx.lineWidth = 6
            ctx.lineCap = "round"
            ctx.beginPath(); ctx.arc(c, c, r, 0, Math.PI * 2); ctx.stroke()
            ctx.beginPath(); ctx.arc(c, c, 10, 0, Math.PI * 2); ctx.fill()
            // horizontal bar + lower spokes (steering wheel / AA mark)
            ctx.beginPath()
            ctx.moveTo(c - r + 7, c); ctx.lineTo(c - r * 0.58, c)
            ctx.moveTo(c + r - 7, c); ctx.lineTo(c + r * 0.58, c)
            ctx.moveTo(c - 8, c + 8); ctx.lineTo(c - 18, c + r - 5)
            ctx.moveTo(c + 8, c + 8); ctx.lineTo(c + 18, c + r - 5)
            ctx.stroke()
        }
    }

    Rectangle {
        visible: root.mode === "carplay"
        x: 78; y: 22; width: 10; height: 10; radius: 5
        color: "#4CAF50"
        border.width: 2; border.color: "#121212"
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        onClicked: root.toggle()
    }

    Timer {
        interval: 5000
        repeat: true
        running: true
        onTriggered: root.refresh()
    }

    Component.onCompleted: refresh()
    onModeChanged: aaIcon.requestPaint()
}
