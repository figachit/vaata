import QtQuick

// "Go to time": hours : minutes : seconds pickers.
//   ◀▶ choose a field, ▲▼ change it, A jumps, B cancels.
//   Digits typed on a keyboard fill the time from the right (1-3-0 → 1:30).
//   Mouse: click ▲/▼ or scroll over a field, then Go.
FocusScope {
    id: root
    property real duration: 0
    property bool open: false
    onOpenChanged: sounds.play(open ? "menu-open" : "menu-close")
    property int field: 1              // 0 h, 1 m, 2 s, 3 Go, 4 Cancel
    property var parts: [0, 0, 0]
    property string typed: ""
    signal accepted(real seconds)
    signal closed()

    anchors.fill: parent
    // Fades in with the card settling from slightly small; closes faster.
    visible: open || opacity > 0
    enabled: open
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: root.open ? 180 : 120 } }

    readonly property int total: parts[0] * 3600 + parts[1] * 60 + parts[2]
    readonly property bool showHours: duration >= 3600

    function show(position) {
        var p = Math.max(0, Math.floor(position))
        parts = [Math.floor(p / 3600), Math.floor(p % 3600 / 60), p % 60]
        field = 1
        typed = ""
        open = true
        forceActiveFocus()
    }
    // Give up focus when closing, or the player's FocusScope would hand it
    // straight back to this (now hidden) dialog.
    function close() { open = false; focus = false; closed() }
    function go() {
        var t = Math.min(total, Math.max(0, duration - 1))
        open = false
        focus = false
        accepted(t)
    }
    function step(f, dir) {
        var p = parts.slice()
        var max = f === 0 ? Math.max(0, Math.floor(duration / 3600)) : 59
        p[f] = (p[f] + dir + max + 1) % (max + 1)
        parts = p
        typed = ""
    }
    function typeDigit(d) {
        typed = (typed + d).slice(-6)
        var s = ("000000" + typed).slice(-6)
        parts = [parseInt(s.slice(0, 2)), Math.min(59, parseInt(s.slice(2, 4))), Math.min(59, parseInt(s.slice(4, 6)))]
    }

    // Dim the video and catch every click outside the card.
    Rectangle {
        anchors.fill: parent
        color: "#99000000"
        MouseArea { anchors.fill: parent; onClicked: root.close(); onWheel: (w) => w.accepted = true }
    }

    Rectangle {
        anchors.centerIn: parent
        width: Theme.px(420)
        height: col.implicitHeight + Theme.px(48)
        radius: Theme.radius * 2
        color: Theme.surface
        scale: root.open || Theme.reduceMotion ? 1 : 0.96
        Behavior on scale { NumberAnimation { duration: root.open ? 200 : 120; easing.type: Theme.enterEasing } }
        MouseArea { anchors.fill: parent }   // clicks on the card don't close it

        Column {
            id: col
            anchors.centerIn: parent
            spacing: Theme.px(18)

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Go to time")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontTitle
                font.letterSpacing: Theme.displaySpacing(Theme.fontTitle)
                font.weight: Font.Bold
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.px(6)
                Repeater {
                    model: 3
                    Row {
                        visible: index > 0 || root.showHours
                        spacing: Theme.px(6)
                        Text {
                            visible: index > 0 && root.showHours || index === 2
                            anchors.verticalCenter: parent.verticalCenter
                            text: ":"
                            color: Theme.textDim
                            font.family: Theme.font
                            font.pixelSize: Theme.fontHero
                            font.letterSpacing: Theme.displaySpacing(Theme.fontHero)
                        }
                        Column {
                            id: fieldCol
                            readonly property bool cur: root.field === index && root.activeFocus
                            spacing: Theme.px(2)
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "▲"
                                color: (upMouse.containsMouse && app.hoverAt(upMouse)) || fieldCol.cur ? Theme.text : Theme.textFaint
                                font.pixelSize: Theme.fontSmall
                                MouseArea { id: upMouse; anchors { fill: parent; margins: -Theme.px(10) } hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { root.field = index; root.step(index, 1) } }
                            }
                            Rectangle {
                                width: Theme.px(84)
                                height: Theme.px(72)
                                radius: Theme.radius
                                color: fieldCol.cur ? Theme.text : Theme.fillSubtle
                                Text {
                                    anchors.centerIn: parent
                                    text: (root.parts[index] < 10 ? "0" : "") + root.parts[index]
                                    color: fieldCol.cur ? Theme.bg : Theme.text
                                    font.family: Theme.font
                                    font.pixelSize: Theme.fontHero
                                    font.letterSpacing: Theme.displaySpacing(Theme.fontHero)
                                    font.weight: Font.Bold
                                    font.features: { "tnum": 1 }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: root.field = index
                                    onWheel: (w) => { root.field = index; root.step(index, w.angleDelta.y > 0 ? 1 : -1) }
                                }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "▼"
                                color: (downMouse.containsMouse && app.hoverAt(downMouse)) || fieldCol.cur ? Theme.text : Theme.textFaint
                                font.pixelSize: Theme.fontSmall
                                MouseArea { id: downMouse; anchors { fill: parent; margins: -Theme.px(10) } hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { root.field = index; root.step(index, -1) } }
                            }
                        }
                    }
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.total >= root.duration ? qsTr("Past the end (%1)").arg(Theme.formatTime(root.duration))
                                                  : qsTr("of %1").arg(Theme.formatTime(root.duration))
                color: root.total >= root.duration ? Theme.danger : Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontSmall
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.px(12)
                // A jumps from any field, B cancels; the glyphs say so.
                // ◀▶ reach the buttons after the fields; focus stays on the
                // dialog, so they're drawn as selected.
                Button {
                    hint: "A"
                    hintOnDemand: true
                    primary: true
                    text: qsTr("Go")
                    selected: root.field === 3 && root.activeFocus
                    onActivated: root.go()
                }
                Button {
                    hint: "B"
                    hintOnDemand: true
                    text: qsTr("Cancel")
                    selected: root.field === 4 && root.activeFocus
                    onActivated: root.close()
                }
            }

            HintBar {
                anchors.horizontalCenter: parent.horizontalCenter
                hints: [{ btn: "▲▼", text: qsTr("Change") }, { btn: "◀▶", text: qsTr("Field") }]
            }
        }
    }

    Keys.onPressed: (e) => {
        var first = root.showHours ? 0 : 1
        switch (e.key) {
        case Qt.Key_Left: field = Math.max(first, field - 1); typed = ""; break
        case Qt.Key_Right: field = Math.min(4, field + 1); typed = ""; break
        case Qt.Key_Up: if (field < 3) step(field, 1); else field = 1; break
        case Qt.Key_Down: if (field < 3) step(field, -1); break
        case Qt.Key_Return: case Qt.Key_Enter:
            if (e.isAutoRepeat) break
            if (field === 4) close(); else go()
            break
        case Qt.Key_Escape: case Qt.Key_Back: close(); break
        case Qt.Key_Backspace:
            if (typed !== "") { typed = typed.slice(0, -1); typeDigit("") } else close()
            break
        default:
            if (e.text >= "0" && e.text <= "9" && e.text.length === 1) typeDigit(e.text)
            else app.keyMissed(e)   // counts towards showing the button hints
        }
        e.accepted = true   // nothing reaches the player while open
    }
}
