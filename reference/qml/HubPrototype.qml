// SPDX-FileCopyrightText: 2026 The SCOURGE Project contributors
// SPDX-License-Identifier: AGPL-3.0-only
// HUB_PROTOTYPE_260128 — standalone design prototype (Qt 5.4 safe)
import QtQuick 2.0

Item {
    id: root
    width: 1280
    height: 480

    signal closed()

    property string page: "Battery / Power"
    property string driveMode: "Battery"
    property string graphMode: "Charge curve"
    property real demoSoc: 41
    property real demoPower: -69.3
    property real demoT: 0
    property bool toast: false
    property string toastText: ""

    readonly property color bg: "#0E0E0E"
    readonly property color sideBg: "#121212"
    readonly property color cardBg: "#1B1B1B"
    readonly property color border: "#2B2B2B"
    readonly property color text: "#FFFFFF"
    readonly property color text2: "#9A9A9A"
    readonly property color text3: "#6E6E6E"
    readonly property color green: "#4CAF50"
    readonly property color amber: "#FFB300"
    readonly property color red: "#EF5350"

    property var nav: [
        { kind: "group", label: "DRIVE" },
        { kind: "item", label: "Battery / Power" },
        { kind: "item", label: "Speed / Chassis" },
        { kind: "item", label: "ADAS" },
        { kind: "item", label: "Climate" },
        { kind: "item", label: "N Sound" },
        { kind: "group", label: "PHONE" },
        { kind: "item", label: "Android Auto" },
        { kind: "item", label: "Preconditioning" },
        { kind: "group", label: "TWEAKS" },
        { kind: "item", label: "Tweaks" },
        { kind: "group", label: "DATA" },
        { kind: "item", label: "Logs" },
        { kind: "item", label: "Info" }
    ]

    Rectangle { anchors.fill: parent; color: root.bg }

    /* ------------------------------------------------------------------ */
    /* Sidebar                                                            */
    /* ------------------------------------------------------------------ */
    Rectangle {
        id: side
        width: 212
        height: parent.height
        color: root.sideBg
        Rectangle { width: 1; height: parent.height; anchors.right: parent.right; color: "#242424" }

        Text {
            x: 16; y: 14
            text: "SCOURGE"
            color: root.text2
            font.pixelSize: 10
            font.letterSpacing: 2.2
            font.bold: true
        }
        Rectangle { x: 16; y: 32; width: 6; height: 6; radius: 3; color: root.green }
        Text { x: 28; y: 28; text: "head unit · live"; color: root.text3; font.pixelSize: 9 }

        Column {
            x: 12
            y: 52
            width: 188
            spacing: 0

            Repeater {
                model: root.nav
                delegate: Item {
                    width: parent.width
                    height: modelData.kind === "group" ? 22 : 27

                    Text {
                        visible: modelData.kind === "group"
                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.label
                        color: root.text3
                        font.pixelSize: 9
                        font.letterSpacing: 1.4
                        font.bold: true
                    }

                    Rectangle {
                        visible: modelData.kind === "item"
                        x: 0
                        y: 1
                        width: parent.width
                        height: 24
                        radius: 7
                        color: root.page === modelData.label ? "#1D2A1D" : "transparent"
                        border.width: root.page === modelData.label ? 1 : 0
                        border.color: root.green

                        Rectangle {
                            x: 9; anchors.verticalCenter: parent.verticalCenter
                            width: 4; height: 4; radius: 2
                            color: root.page === modelData.label ? root.green : "#4A4A4A"
                        }
                        Text {
                            x: 21; anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            color: root.page === modelData.label ? root.text : root.text2
                            font.pixelSize: 12
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                root.page = modelData.label
                                root.toastText = modelData.label
                                root.toast = true
                                toastTimer.restart()
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            x: 12; y: parent.height - 46; width: 188; height: 32; radius: 8
            color: "#1A1212"; border.width: 1; border.color: "#4A2424"
            Text {
                x: 14; anchors.verticalCenter: parent.verticalCenter
                text: "◀  Close"; color: root.red; font.pixelSize: 12
            }
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    root.toastText = "Close (protótipo)"
                    root.toast = true
                    toastTimer.restart()
                    root.closed()
                }
            }
        }
    }

    /* ------------------------------------------------------------------ */
    /* Content                                                            */
    /* ------------------------------------------------------------------ */
    Item {
        id: content
        x: 212
        width: parent.width - 212
        height: parent.height

        Text {
            x: 22; y: 12
            text: "Battery"
            color: root.text
            font.pixelSize: 30
            font.bold: true
        }
        Text {
            x: 23; y: 45
            text: "traction battery · power · live"
            color: root.text2
            font.pixelSize: 12
        }

        Text {
            x: parent.width - 232; y: 10
            text: "Drive  ·  0 Nm"
            color: root.text3
            font.pixelSize: 10
            horizontalAlignment: Text.AlignRight
            width: 210
        }

        // Battery / Motor segmented control
        Rectangle {
            x: parent.width - 206; y: 26; width: 184; height: 24; radius: 12
            color: "#1A1A1A"; border.width: 1; border.color: "#2E2E2E"
            Rectangle {
                x: 2; y: 2; width: 90; height: 20; radius: 10
                color: root.driveMode === "Battery" ? "#2C2C2C" : "transparent"
                Text { anchors.centerIn: parent; text: "Battery"; color: root.driveMode === "Battery" ? root.text : root.text3; font.pixelSize: 9 }
                MouseArea { anchors.fill: parent; onClicked: root.driveMode = "Battery" }
            }
            Rectangle {
                x: 94; y: 2; width: 88; height: 20; radius: 10
                color: root.driveMode === "Motor" ? "#2C2C2C" : "transparent"
                Text { anchors.centerIn: parent; text: "Motor"; color: root.driveMode === "Motor" ? root.text : root.text3; font.pixelSize: 9 }
                MouseArea { anchors.fill: parent; onClicked: root.driveMode = "Motor" }
            }
        }

        /* ---------------- dashboard ---------------- */
        Item {
            id: dash
            visible: root.page === "Battery / Power"
            x: 22; y: 64
            width: parent.width - 44
            height: 370

            /* ----- State of charge ----- */
            Rectangle {
                x: 0; y: 0; width: 300; height: 166
                radius: 10; color: root.cardBg; border.width: 1; border.color: root.border

                Text { x: 14; y: 12; text: "State of charge"; color: root.text2; font.pixelSize: 11 }
                Text { x: 14; y: 12; width: 272; horizontalAlignment: Text.AlignRight; text: "CAN 0x55D"; color: root.text3; font.pixelSize: 8 }

                Text {
                    x: 14; y: 32
                    text: root.demoSoc.toFixed(0)
                    color: root.text; font.pixelSize: 54; font.bold: true
                }
                Text { x: 93; y: 56; text: "%"; color: root.text2; font.pixelSize: 20 }
                Text { x: 126; y: 38; text: "129"; color: root.text; font.pixelSize: 28; font.bold: true }
                Text { x: 126; y: 68; text: "km  range"; color: root.text3; font.pixelSize: 9 }

                Rectangle { x: 14; y: 102; width: 272; height: 6; radius: 3; color: "#2B2B2B" }
                Rectangle {
                    x: 14; y: 102; height: 6; radius: 3; color: root.green
                    width: Math.max(4, 272 * root.demoSoc / 100)
                }
                Rectangle { x: 14 + 272 * 0.90; y: 98; width: 2; height: 14; color: root.text }

                Text { x: 14; y: 114; text: "capacity 49.0 kWh  ·  BMS SoC 42.5%"; color: root.text2; font.pixelSize: 10 }
                Text { x: 14; y: 130; text: "bar mark = AC target  ·  CAN0 0x56A"; color: root.text3; font.pixelSize: 8 }
                Text { x: 14; y: 145; text: "DC 69.2 kW in  ·  target 90 / 100%"; color: root.green; font.pixelSize: 9 }
            }

            /* ----- Power gauge ----- */
            Rectangle {
                x: 310; y: 0; width: 330; height: 166
                radius: 10; color: root.cardBg; border.width: 1; border.color: root.border

                Text { x: 14; y: 12; text: "Battery power · charging"; color: root.text2; font.pixelSize: 11 }

                Canvas {
                    id: gauge
                    x: 22; y: 20; width: 286; height: 96
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        var cx = width / 2, cy = 90, r = 78
                        ctx.lineWidth = 6
                        ctx.strokeStyle = "#333333"
                        ctx.beginPath(); ctx.arc(cx, cy, r, Math.PI, 2 * Math.PI); ctx.stroke()
                        for (var i = 0; i <= 52; i++) {
                            var a = Math.PI + i * Math.PI / 52
                            var inr = (i % 5 === 0) ? r - 12 : r - 7
                            ctx.strokeStyle = (i < 20) ? "#4CAF50" : (i > 44 ? "#FFB300" : "#8A8A8A")
                            ctx.lineWidth = (i % 5 === 0) ? 2 : 1
                            ctx.beginPath()
                            ctx.moveTo(cx + Math.cos(a) * inr, cy + Math.sin(a) * inr)
                            ctx.lineTo(cx + Math.cos(a) * r, cy + Math.sin(a) * r)
                            ctx.stroke()
                        }
                        var v = Math.max(-100, Math.min(160, root.demoPower))
                        var na = Math.PI + ((v + 100) / 260) * Math.PI
                        ctx.strokeStyle = "#E0E0E0"; ctx.lineWidth = 2
                        ctx.beginPath(); ctx.moveTo(cx, cy)
                        ctx.lineTo(cx + Math.cos(na) * (r - 18), cy + Math.sin(na) * (r - 18)); ctx.stroke()
                        ctx.fillStyle = "#E0E0E0"; ctx.beginPath(); ctx.arc(cx, cy, 4, 0, 2 * Math.PI); ctx.fill()
                        ctx.fillStyle = "#6E6E6E"; ctx.font = "9px sans-serif"
                        ctx.fillText("-100", 4, cy + 14)
                        ctx.fillText("160", width - 24, cy + 14)
                    }
                }
                Text {
                    x: 0; y: 120; width: parent.width; horizontalAlignment: Text.AlignHCenter
                    text: root.demoPower.toFixed(1) + " kW"
                    color: root.text; font.pixelSize: 25; font.bold: true
                }
                Text {
                    x: 0; y: 146; width: parent.width; horizontalAlignment: Text.AlignHCenter
                    text: "peak 3 kW  ·  peak 77 kW"; color: root.text3; font.pixelSize: 8
                }
            }

            /* ----- Graph ----- */
            Rectangle {
                x: 650; y: 0; width: parent.width - 650; height: 166
                radius: 10; color: root.cardBg; border.width: 1; border.color: root.border

                Rectangle {
                    x: 10; y: 8; width: 192; height: 20; radius: 10
                    color: "#1A1A1A"; border.width: 1; border.color: "#2E2E2E"
                    Rectangle {
                        x: 2; y: 2; width: 94; height: 16; radius: 8
                        color: root.graphMode === "Last 2.5 min" ? "#2C2C2C" : "transparent"
                        Text { anchors.centerIn: parent; text: "Last 2.5 min"; color: root.graphMode === "Last 2.5 min" ? root.text : root.text3; font.pixelSize: 8 }
                        MouseArea { anchors.fill: parent; onClicked: root.graphMode = "Last 2.5 min" }
                    }
                    Rectangle {
                        x: 96; y: 2; width: 94; height: 16; radius: 8
                        color: root.graphMode === "Charge curve" ? "#2C2C2C" : "transparent"
                        Text { anchors.centerIn: parent; text: "Charge curve"; color: root.graphMode === "Charge curve" ? root.text : root.text3; font.pixelSize: 8 }
                        MouseArea { anchors.fill: parent; onClicked: root.graphMode = "Charge curve" }
                    }
                }

                Text {
                    x: 206; y: 12; width: parent.width - 214
                    horizontalAlignment: Text.AlignRight
                    text: "kW into the pack in SoC 0–100% · reference"
                    color: root.text3; font.pixelSize: 7
                }

                Canvas {
                    id: graph
                    x: 10; y: 30; width: parent.width - 20; height: 118
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        var l = 26, r = 6, t = 6, b = 18
                        var w = width - l - r, h = height - t - b
                        ctx.strokeStyle = "#2E2E2E"; ctx.lineWidth = 1
                        for (var gy = 0; gy <= 4; gy++) {
                            var y = t + h * gy / 4
                            ctx.beginPath(); ctx.moveTo(l, y); ctx.lineTo(l + w, y); ctx.stroke()
                        }
                        ctx.fillStyle = "#6E6E6E"; ctx.font = "8px sans-serif"
                        ctx.fillText("160", 2, t + 6)
                        ctx.fillText("0", 10, t + h + 3)
                        ctx.fillText("0", l - 2, t + h + 14)
                        ctx.fillText("100", l + w - 16, t + h + 14)

                        if (root.graphMode === "Charge curve") {
                            ctx.strokeStyle = "#FFB300"; ctx.lineWidth = 1
                            ctx.beginPath(); ctx.moveTo(l, t + 16); ctx.lineTo(l + w, t + 16); ctx.stroke()
                            ctx.strokeStyle = "#4CAF50"; ctx.lineWidth = 2
                            ctx.beginPath()
                            for (var i = 0; i <= 40; i++) {
                                var soc = 5 + i * 95 / 40
                                var kw = Math.min(150, 18 + 138 * Math.pow(soc / 100, 0.55))
                                var x = l + (soc / 100) * w
                                var y2 = t + h - (kw / 160) * h
                                if (i === 0) ctx.moveTo(x, y2); else ctx.lineTo(x, y2)
                            }
                            ctx.stroke()
                            ctx.fillStyle = "#4CAF50"
                            for (var m = 0; m < 4; m++) {
                                var soc2 = 22 + m * 22
                                var kw2 = Math.min(150, 18 + 138 * Math.pow(soc2 / 100, 0.55))
                                ctx.beginPath(); ctx.arc(l + (soc2 / 100) * w, t + h - (kw2 / 160) * h, 2.5, 0, 2 * Math.PI); ctx.fill()
                            }
                        } else {
                            for (var j = 0; j < 70; j++) {
                                var v = 40 + 55 * Math.sin((j + root.demoT * 2) / 7) + 12 * Math.sin(j / 3)
                                var x3 = l + j * w / 70
                                var y3 = t + h - Math.max(0, Math.min(160, v)) / 160 * h
                                ctx.fillStyle = v > 80 ? "#4CAF50" : "#9A9A9A"
                                ctx.fillRect(x3, y3, 2, t + h - y3)
                            }
                        }
                    }
                }
            }

            /* ----- bottom cards ----- */
            Rectangle {
                x: 0; y: 176; width: 248; height: 168
                radius: 10; color: root.cardBg; border.width: 1; border.color: root.border
                Text { x: 14; y: 12; text: "Charging"; color: root.text2; font.pixelSize: 11 }
                Text { x: 14; y: 30; text: "DC 69.2 kW in"; color: root.green; font.pixelSize: 16; font.bold: true }
                Text { x: 14; y: 55; text: "Target AC / DC"; color: root.text3; font.pixelSize: 9 }
                Text { x: 150; y: 55; text: "90 / 100 %"; color: root.text; font.pixelSize: 10; horizontalAlignment: Text.AlignRight; width: 84 }
                Text { x: 14; y: 76; text: "Time left AC"; color: root.text3; font.pixelSize: 9 }
                Text { x: 150; y: 76; text: "2 h 55 min"; color: root.text; font.pixelSize: 10; horizontalAlignment: Text.AlignRight; width: 84 }
                Text { x: 14; y: 97; text: "Time left DC"; color: root.text3; font.pixelSize: 9 }
                Text { x: 150; y: 97; text: "1 h 16 min"; color: root.text; font.pixelSize: 10; horizontalAlignment: Text.AlignRight; width: 84 }
                Text { x: 14; y: 118; text: "Session"; color: root.text3; font.pixelSize: 9 }
                Text { x: 150; y: 118; text: "7.11 kWh · 8 min"; color: root.text; font.pixelSize: 10; horizontalAlignment: Text.AlignRight; width: 84 }
                Text { x: 14; y: 144; text: "CAN 0x55E · 0x56A"; color: root.text3; font.pixelSize: 8 }
            }

            Rectangle {
                x: 258; y: 176; width: 248; height: 168
                radius: 10; color: root.cardBg; border.width: 1; border.color: root.border
                Text { x: 14; y: 12; text: "Battery thermal"; color: root.text2; font.pixelSize: 11 }
                Text { x: 14; y: 34; text: "min"; color: root.text3; font.pixelSize: 9 }
                Text { x: 44; y: 30; text: "20 °C"; color: root.text; font.pixelSize: 12 }
                Text { x: 100; y: 34; text: "max"; color: root.text3; font.pixelSize: 9 }
                Text { x: 130; y: 30; text: "24 °C"; color: root.text; font.pixelSize: 12 }
                Text { x: 14; y: 54; text: "Coolant in / out"; color: root.text3; font.pixelSize: 9 }
                Text { x: 150; y: 54; text: "33 / 31 °C"; color: root.text; font.pixelSize: 10; width: 84; horizontalAlignment: Text.AlignRight }
                Text { x: 14; y: 75; text: "Heater"; color: root.text3; font.pixelSize: 9 }
                Text { x: 150; y: 75; text: "3.0 kW"; color: root.text; font.pixelSize: 10; width: 84; horizontalAlignment: Text.AlignRight }
                Text { x: 14; y: 96; text: "Chiller"; color: root.text3; font.pixelSize: 9 }
                Text { x: 150; y: 96; text: "off"; color: root.amber; font.pixelSize: 10; width: 84; horizontalAlignment: Text.AlignRight }
                Text { x: 14; y: 117; text: "Coolant pump"; color: root.text3; font.pixelSize: 9 }
                Text { x: 150; y: 117; text: "on · 104/255"; color: root.green; font.pixelSize: 10; width: 84; horizontalAlignment: Text.AlignRight }
                Text { x: 14; y: 144; text: "Cell V min/max 3.88 / 3.90 V"; color: root.text3; font.pixelSize: 8 }
            }

            Rectangle {
                x: 516; y: 176; width: 248; height: 168
                radius: 10; color: root.cardBg; border.width: 1; border.color: root.border
                Text { x: 14; y: 12; text: "Power split"; color: root.text2; font.pixelSize: 11 }
                Text { x: 14; y: 34; text: "Climate"; color: root.text3; font.pixelSize: 9 }
                Text { x: 150; y: 34; text: "0.36 kW"; color: root.text; font.pixelSize: 10; width: 84; horizontalAlignment: Text.AlignRight }
                Text { x: 14; y: 55; text: "Electronics"; color: root.text3; font.pixelSize: 9 }
                Text { x: 150; y: 55; text: "0.00 kW"; color: root.text; font.pixelSize: 10; width: 84; horizontalAlignment: Text.AlignRight }
                Text { x: 14; y: 76; text: "Battery care"; color: root.text3; font.pixelSize: 9 }
                Text { x: 150; y: 76; text: "0.00 kW"; color: root.text; font.pixelSize: 10; width: 84; horizontalAlignment: Text.AlignRight }
                Text { x: 14; y: 97; text: "Driving motor"; color: root.text3; font.pixelSize: 9 }
                Text { x: 150; y: 97; text: "0.00 kW"; color: root.text; font.pixelSize: 10; width: 84; horizontalAlignment: Text.AlignRight }
                Text { x: 14; y: 118; text: "Other (charger in)"; color: root.text3; font.pixelSize: 9 }
                Text { x: 130; y: 118; text: "-79.10 kW"; color: root.green; font.pixelSize: 10; width: 104; horizontalAlignment: Text.AlignRight }
                Text { x: 14; y: 144; text: "CAN 0x55F · 0x57D"; color: root.text3; font.pixelSize: 8 }
            }

            Rectangle {
                x: 774; y: 176; width: parent.width - 774; height: 168
                radius: 10; color: root.cardBg; border.width: 1; border.color: root.border
                Text { x: 14; y: 12; text: "Energy since ignition"; color: root.text2; font.pixelSize: 11 }
                Text { x: 14; y: 34; text: "Driving"; color: root.text3; font.pixelSize: 9 }
                Text { x: 120; y: 34; text: "1505 Wh · 59 %"; color: root.text; font.pixelSize: 10; width: 114; horizontalAlignment: Text.AlignRight }
                Text { x: 14; y: 55; text: "Climate"; color: root.text3; font.pixelSize: 9 }
                Text { x: 120; y: 55; text: "449 Wh · 18 %"; color: root.text; font.pixelSize: 10; width: 114; horizontalAlignment: Text.AlignRight }
                Text { x: 14; y: 76; text: "Electronics"; color: root.text3; font.pixelSize: 9 }
                Text { x: 120; y: 76; text: "0 Wh · 0 %"; color: root.text; font.pixelSize: 10; width: 114; horizontalAlignment: Text.AlignRight }
                Text { x: 14; y: 97; text: "Battery care"; color: root.text3; font.pixelSize: 9 }
                Text { x: 120; y: 97; text: "600 Wh · 23 %"; color: root.text; font.pixelSize: 10; width: 114; horizontalAlignment: Text.AlignRight }
                Text { x: 14; y: 118; text: "Regen"; color: root.text3; font.pixelSize: 9 }
                Text { x: 120; y: 118; text: "404 Wh"; color: root.text; font.pixelSize: 10; width: 114; horizontalAlignment: Text.AlignRight }
                Rectangle { x: 14; y: 142; width: 226; height: 6; radius: 3; color: "#2B2B2B" }
                Rectangle { x: 14; y: 142; width: 226 * 0.59; height: 6; radius: 3; color: root.green }
                Rectangle { x: 14 + 226 * 0.59; y: 142; width: 226 * 0.18; height: 6; color: root.amber }
                Rectangle { x: 14 + 226 * 0.77; y: 142; width: 226 * 0.23; height: 6; color: "#8A8A8A" }
                Text { x: 14; y: 152; text: "CAN 0x56F"; color: root.text3; font.pixelSize: 8 }
            }
        }

        /* ---------------- placeholder page ---------------- */
        Rectangle {
            visible: root.page !== "Battery / Power"
            x: 22; y: 90; width: parent.width - 44; height: 330
            radius: 12; color: root.cardBg; border.width: 1; border.color: root.border
            Text {
                x: 24; y: 28
                text: root.page
                color: root.text; font.pixelSize: 34; font.bold: true
            }
            Text {
                x: 24; y: 74
                text: "Protótipo de navegação — conteúdo a migrar para o hub."
                color: root.text2; font.pixelSize: 13
            }
            Rectangle {
                x: 24; y: 120; width: 260; height: 44; radius: 9
                color: "#1D2A1D"; border.width: 1; border.color: root.green
                Text { anchors.centerIn: parent; text: "Voltar a Battery / Power"; color: root.green; font.pixelSize: 12 }
                MouseArea { anchors.fill: parent; onClicked: root.page = "Battery / Power" }
            }
            Text {
                x: 24; y: 190
                text: "Sidebar: grupo, item ativo e Close.\nSegmented control: Battery / Motor.\nGráfico: Last 2.5 min / Charge curve."
                color: root.text3; font.pixelSize: 11
            }
        }

        Text {
            x: 22; y: parent.height - 22
            text: "runner done · CAN live (2D) · climate src can1 · up 45 min"
            color: root.text3; font.pixelSize: 9
        }
    }

    Rectangle {
        visible: root.toast
        x: 480; y: 440; width: 320; height: 28; radius: 14
        color: "#202020"; border.width: 1; border.color: "#3A3A3A"
        Text { anchors.centerIn: parent; text: root.toastText; color: root.text2; font.pixelSize: 10 }
    }

    Timer {
        id: toastTimer
        interval: 1200; repeat: false
        onTriggered: root.toast = false
    }

    Timer {
        interval: 1000; repeat: true; running: true
        onTriggered: {
            root.demoT += 1
            root.demoPower = -69.3 + Math.sin(root.demoT / 6) * 7.5
            root.demoSoc = 41 + Math.sin(root.demoT / 22) * 0.4
            gauge.requestPaint()
            graph.requestPaint()
        }
    }
}
