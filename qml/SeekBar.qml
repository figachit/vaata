import QtQuick

// The seek bar: where playback is, what a held ◀▶ or the mouse is pointing
// at (a bubble with the time), and a click or drag seeks.
FocusScope {
    id: barZone
    property var overlay        // the Osd: mpv, seekPreview, endPreview(), activity()
    property var bar             // its bottom block: dur, pos
    property Item timesRow       // the times above it
    x: Theme.gutter
    y: barZone.timesRow.height + Theme.px(8)
    width: parent.width - Theme.gutter * 2
    height: Theme.px(30)
    activeFocusOnTab: true

    Rectangle {
        id: track
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
        height: barZone.activeFocus || (seekMouse.containsMouse && app.hoverAt(seekMouse)) ? Theme.px(7) : Theme.px(5)
        radius: height / 2
        color: Theme.track
        readonly property real frac: barZone.bar.dur > 0 ? Math.min(1, barZone.bar.pos / barZone.bar.dur) : 0
        // White at rest; the accent while the bar is focused (or
        // hovered), when it is the thing being used.
        Rectangle {
            width: parent.width * track.frac
            height: parent.height
            radius: height / 2
            color: barZone.activeFocus || (seekMouse.containsMouse && app.hoverAt(seekMouse)) ? Theme.accent : Theme.text
            Behavior on color { ColorAnimation { duration: Theme.anim } }
        }
        Repeater {
            model: barZone.overlay.mpv ? barZone.overlay.mpv.chapters : []
            Rectangle {
                visible: barZone.bar.dur > 0 && modelData.time > 1
                x: Math.round(parent.width * modelData.time / Math.max(1, barZone.bar.dur) - width / 2)
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.px(3); height: Theme.px(11)
                color: "#CCFFFFFF"
            }
        }
        Rectangle {
            readonly property real d: barZone.activeFocus ? Theme.px(22) : Theme.px(16)
            x: parent.width * track.frac - d / 2
            anchors.verticalCenter: parent.verticalCenter
            width: d; height: d; radius: d / 2
            color: Theme.text
            border.width: barZone.activeFocus ? Theme.px(3) : 0
            border.color: Theme.accent
        }
        // While scrubbing: the target time, with how far it jumps beside
        // it in a quieter tone. With a mouse over the bar (not pressed):
        // the time under the pointer. A small single-line pill.
        Rectangle {
            id: bubble
            readonly property bool scrubbing: barZone.overlay.seekPreview >= 0
            readonly property bool hovering: !scrubbing && seekMouse.containsMouse && app.hoverAt(seekMouse) && barZone.bar.dur > 0
            readonly property real at: scrubbing ? barZone.overlay.seekPreview : barZone.bar.dur * Math.max(0, Math.min(1, seekMouse.mouseX / track.width))
            visible: scrubbing || hovering
            readonly property real cx: scrubbing ? parent.width * track.frac : seekMouse.mouseX
            x: Math.max(0, Math.min(parent.width - width, Math.round(cx - width / 2)))
            // Centred 30 px above the bar's middle, level with the times
            // at its ends (whatever the bar's own height, focused or not).
            y: Math.round(track.height / 2 - Theme.px(30) - height / 2)
            width: bubbleRow.implicitWidth + Theme.px(20)
            height: Theme.px(30)
            radius: height / 2
            color: Theme.panel(0.9)
            border.width: 1
            border.color: Theme.hairline
            Row {
                id: bubbleRow
                anchors.centerIn: parent
                spacing: Theme.pad(8)
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Theme.formatTime(bubble.at)
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontBody
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: bubble.scrubbing
                    // (Only while scrubbing: it needn't follow playback, four times a second, otherwise.)
                    readonly property real d: bubble.scrubbing && barZone.overlay.mpv ? barZone.overlay.seekPreview - barZone.overlay.mpv.position : 0
                    text: (d >= 0 ? "+" : "−") + Theme.formatTime(Math.abs(d))
                    color: Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontCaption
                    font.features: { "tnum": 1 }
                }
            }
        }
        // Click or drag to seek; the video jumps on release.
        MouseArea {
            id: seekMouse
            anchors { fill: parent; topMargin: -Theme.px(12); bottomMargin: -Theme.px(12) }
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            function frac(m) { return Math.max(0, Math.min(1, m.x / track.width)) }
            onPressed: (m) => { barZone.forceActiveFocus(); barZone.overlay.seekPreview = barZone.bar.dur * frac(m); barZone.overlay.activity() }
            onPositionChanged: (m) => { if (pressed) { barZone.overlay.seekPreview = barZone.bar.dur * frac(m); barZone.overlay.activity() } }
            onReleased: (m) => { barZone.overlay.seekPreview = barZone.bar.dur * frac(m); barZone.overlay.mpv.seek(barZone.overlay.seekPreview, true); barZone.overlay.endPreview(true) }
            onCanceled: barZone.overlay.endPreview(false)
        }
    }
}
