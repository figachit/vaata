import QtQuick

// "Go to time": hours : minutes : seconds pickers.
//   ◀▶ choose a field, ▲▼ change it, A jumps, B cancels.
//   Digits typed on a keyboard fill the time from the right (1-3-0 → 1:30).
//   Mouse: click ▲/▼ or scroll over a field, then Go.
Dialog {
    id: root
    title: qsTr("Go to time")
    cancelKeys: false   // Backspace edits the typed digits first
    bodyHeight: col.implicitHeight
    // Cancel on the left, Go on the right (the layout of every dialog); ◀▶ reach them after the fields, and the focus
    // stays on the dialog, so the button under the cursor is drawn as selected.
    actions: [{ text: qsTr("Go"), action: function() { root.go() } }, { text: qsTr("Cancel"), action: null }]
    actionList.highlighted: root.field >= 3 && root.activeFocus ? (root.field === 4 ? 0 : 1) : -1
    property real duration: 0
    property int field: 1              // 0 h, 1 m, 2 s, 3 Cancel, 4 Go (left to right)
    property list<int> parts: [0, 0, 0]
    property string typed: ""
    signal accepted(real seconds)
    signal finished()   // closed by any way (the popup has a closed() of its own, sent after its fade)

    readonly property int total: parts[0] * 3600 + parts[1] * 60 + parts[2]
    readonly property bool showHours: duration >= 3600

    function show(position) {
        let p = Math.max(0, Math.floor(position))
        parts = [Math.floor(p / 3600), Math.floor(p % 3600 / 60), p % 60]
        field = 1
        typed = ""
        shown = true
        forceActiveFocus()
    }
    backdrop: Theme.dimVideo   // over the video
    onCancelled: close()
    onPicked: (act) => { if (act) act(); else close() }
    // Give up focus when closing, or the player's FocusScope would hand it
    // straight back to this (now hidden) dialog.
    function close() { shown = false; focus = false; finished() }
    function go() {
        const t = Math.min(total, Math.max(0, duration - 1))
        shown = false
        focus = false
        accepted(t)
    }
    function step(f, dir) {
        let p = parts.slice()
        const max = f === 0 ? Math.max(0, Math.floor(duration / 3600)) : 59
        p[f] = (p[f] + dir + max + 1) % (max + 1)
        parts = p
        typed = ""
    }
    function typeDigit(d) {
        typed = (typed + d).slice(-6)
        const s = ("000000" + typed).slice(-6)
        parts = [parseInt(s.slice(0, 2)), Math.min(59, parseInt(s.slice(2, 4))), Math.min(59, parseInt(s.slice(4, 6)))]
    }

    Column {
        id: col
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: root.section

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.pad(6)
            Repeater {
                model: 3
                Row {
                    visible: index > 0 || root.showHours
                    spacing: Theme.pad(6)
                    Label {
                        role: "display"
                        font.weight: Font.Normal
                        visible: index > 0 && root.showHours || index === 2
                        anchors.verticalCenter: parent.verticalCenter
                        text: ":"
                        color: Theme.textDim
                    }
                    Column {
                        id: fieldCol
                        readonly property bool cur: root.field === index && root.activeFocus
                        spacing: Theme.pad(2)
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "▲"
                            color: (upMouse.hovering) || fieldCol.cur ? Theme.text : Theme.textFaint
                            role: "caption"
                            TapArea { id: upMouse; anchors { fill: parent; margins: -Theme.px(10) }
                                        onClicked: { root.field = index; root.step(index, 1) } }
                        }
                        Rectangle {
                            width: Theme.px(84)
                            height: Theme.px(72)
                            radius: Theme.radius
                            color: fieldCol.cur ? Theme.text : Theme.fillSubtle
                            Label {
                                role: "display"
                                anchors.centerIn: parent
                                text: (root.parts[index] < 10 ? "0" : "") + root.parts[index]
                                color: fieldCol.cur ? Theme.bg : Theme.text
                                font.features: { "tnum": 1 }
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.field = index
                                onWheel: (w) => { root.field = index; root.step(index, w.angleDelta.y > 0 ? 1 : -1) }
                            }
                        }
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "▼"
                            color: (downMouse.hovering) || fieldCol.cur ? Theme.text : Theme.textFaint
                            role: "caption"
                            TapArea { id: downMouse; anchors { fill: parent; margins: -Theme.px(10) }
                                        onClicked: { root.field = index; root.step(index, -1) } }
                        }
                    }
                }
            }
        }

        Label {
            role: "caption"
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.total >= root.duration ? qsTr("That's past the end (%1). Pick an earlier time.").arg(Theme.formatTime(root.duration))
                                              : qsTr("of %1").arg(Theme.formatTime(root.duration))
            color: root.total >= root.duration ? Theme.danger : Theme.textDim
        }

        HintBar {
            anchors.horizontalCenter: parent.horizontalCenter
            hints: [{ btn: "▲▼", text: qsTr("Change") }, { btn: "◀▶", text: qsTr("Switch field") }]
        }
    }

    onKeyPressed: (e) => {
        const first = root.showHours ? 0 : 1
        switch (e.key) {
        case Qt.Key_Left: field = Math.max(first, field - 1); typed = ""; break
        case Qt.Key_Right: field = Math.min(4, field + 1); typed = ""; break
        case Qt.Key_Up: if (field < 3) step(field, 1); else field = 1; break
        case Qt.Key_Down: if (field < 3) step(field, -1); break
        case Qt.Key_Return: case Qt.Key_Enter:
            if (e.isAutoRepeat) break
            if (field === 3) close(); else go()
            break
        case Qt.Key_Escape: case Qt.Key_Back: close(); break
        case Qt.Key_Backspace:
            if (typed !== "") { typed = typed.slice(0, -1); typeDigit("") } else close()
            break
        default:
            if (e.text >= "0" && e.text <= "9" && e.text.length === 1) typeDigit(e.text)
            // Counts towards showing the button hints.
            else app.keyMissed(e)
        }
        e.accepted = true   // nothing reaches the player while open
    }
}
