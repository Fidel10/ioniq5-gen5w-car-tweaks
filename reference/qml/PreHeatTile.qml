// SPDX-FileCopyrightText: 2026 The SCOURGE Project contributors
// SPDX-License-Identifier: AGPL-3.0-only
// TWEAKS_PAYLOAD_260128
//
// Home-screen battery temperature tile, also a manual battery preconditioning
// toggle.  Press = POST battery_daemon /start (yellow while preconditioning);
// when the minimum cell temperature reaches the daemon cutoff (21 C) the tile
// turns green; press again = /stop (white).  No Google Maps trigger involved.
import QtQuick 2.0
import "common"
import HMIEVENTS 1.0
import AppHome_Enum 1.0

Item {
    id: root
    width: 306
    height: 249

    property bool pressActive: false
    property bool serviceOk: false
    property bool battValid: false
    property int battMinC: 0
    property string daemonState: ""
    property bool precondOn: false
    property double lastAction: 0
    // battery_daemon TEMP_CUTOFF_C is 21 C (same as the Battery page mark).
    property bool reached: root.battValid && root.battMinC >= 21
    property color tempColor: (!root.serviceOk || !root.battValid) ? "#B0B0B0"
                              : (root.precondOn
                                 ? (root.reached ? "#39FF88" : "#FFB300")
                                 : "#FFFFFF")

    Q_ThemeImage {
        id: bg
        anchors.centerIn: parent
        themeSource: mouseArea.pressed && root.pressActive
                     ? defineModel.home_bg_icon_p
                     : defineModel.home_bg_icon_n
    }

    QText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 78
        text: root.battValid ? root.battMinC + " \u00b0C" : "--"
        font.pixelSize: 34
        textBold: true
        color: root.tempColor
    }

    QText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 168
        text: "Bateria"
        font.pixelSize: 26
        color: root.tempColor
    }

    QText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 204
        text: !root.serviceOk ? "Servi\u00e7o indispon\u00edvel"
              : (!root.battValid ? "--"
              : (root.precondOn
                 ? (root.reached ? "Pronto" : "A pr\u00e9-condicionar\u2026")
                 : "Toque para pr\u00e9-condicionar"))
        font.pixelSize: 14
        color: root.precondOn ? root.tempColor : "#B0B0B0"
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        onPressed: root.pressActive = true
        onPositionChanged: if (!containsMouse) root.pressActive = false
        onReleased: {
            if (root.pressActive) {
                QML_Handler.qmlSendEvtKey(HMIEVENTS.EVT_HOME_SOUND_BEEP_PLAY)
                root.pressActive = false
                root.toggle()
            } else {
                root.pressActive = false
            }
        }
    }

    Timer {
        interval: 2000
        running: root.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    function refresh() {
        var x = new XMLHttpRequest()
        x.open("GET", "http://127.0.0.1:8088/status", true)
        x.onreadystatechange = function() {
            if (x.readyState !== 4) return
            if (x.status !== 200) { root.serviceOk = false; return }
            try {
                var d = JSON.parse(x.responseText)
                root.serviceOk = d.ok === true
                root.battValid = d.batt_valid === true
                root.battMinC = (typeof d.batt_min_c === "number") ? d.batt_min_c : 0
                root.daemonState = (typeof d.state === "string") ? d.state : ""
                var now = (new Date()).getTime()
                var reachedNow = root.battValid && root.battMinC >= 21
                var active = root.daemonState === "starting" ||
                             root.daemonState === "preparing" ||
                             root.daemonState === "active"
                if (active) {
                    // Don't let an in-flight status response undo a just-pressed stop.
                    if (root.precondOn || (now - root.lastAction) > 3000)
                        root.precondOn = true
                } else if (root.daemonState === "stopping") {
                    root.precondOn = false
                } else if (root.precondOn && !reachedNow &&
                           (now - root.lastAction) > 3000) {
                    // Daemon went idle/timeout/unconfirmed without reaching 21 C.
                    root.precondOn = false
                }
            } catch (e) { root.serviceOk = false }
        }
        x.send()
    }

    function post(path) {
        var x = new XMLHttpRequest()
        x.open("POST", "http://127.0.0.1:8088" + path, true)
        x.onreadystatechange = function() {
            if (x.readyState !== 4) return
            if (x.status === 409) {
                try {
                    var d = JSON.parse(x.responseText)
                    if (!d || d.reason !== "temp_high") root.precondOn = false
                } catch (e) { root.precondOn = false }
            }
            root.refresh()
        }
        x.send()
    }

    function toggle() {
        root.lastAction = (new Date()).getTime()
        if (root.precondOn) {
            root.precondOn = false
            root.post("/stop")
        } else {
            root.precondOn = true
            root.post("/start")
        }
    }
}
