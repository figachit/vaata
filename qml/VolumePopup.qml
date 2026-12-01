import QtQuick

// The volume level over the volume button while it has focus (or the mouse
// is on it): ▲▼ change it, a click or drag on the bar sets it.
Rectangle {
    id: volumePop
    property var overlay        // the Osd: volume, muted, volumeStep(), volumeSet()
    property Button button          // the volume button it belongs to
    readonly property bool shown: volumePop.button.activeFocus || volumePop.button.hoverLook || volMouse.containsMouse || hoverGap.running
    // The pointer crossing the gap from the button up to the popup: it stays a moment, so it can be reached.
    Timer { id: hoverGap; interval: 300 }
    Connections { target: volumePop.button; function onHoveredChanged() { if (!volumePop.button.hoverLook) hoverGap.restart() } }
    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.top; bottomMargin: Theme.pad(10) }
    width: Theme.controlH
    height: Theme.px(168)
    radius: width / 2
    color: "#F0161A21"
    border.width: 1
    border.color: Theme.hairline
    visible: opacity > 0
    opacity: shown ? 1 : 0
    scale: shown || Theme.reduceMotion ? 1 : 0.94
    transformOrigin: Item.Bottom
    Behavior on opacity { NumberAnimation { duration: volumePop.shown ? 150 : 100 } }
    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    Text {
        id: volText
        anchors { top: parent.top; topMargin: Theme.pad(10); horizontalCenter: parent.horizontalCenter }
        text: volumePop.overlay.muted ? "\u2014" : Math.round(volumePop.overlay.volume)
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontCaption
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }
    // The level: muted shows the track empty, the set level kept faint.
    Rectangle {
        id: volTrack
        anchors { top: volText.bottom; topMargin: Theme.pad(8); bottom: parent.bottom; bottomMargin: Theme.pad(16)
                  horizontalCenter: parent.horizontalCenter }
        width: Theme.px(6)
        radius: width / 2
        color: Theme.track
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: parent.height * Math.min(1, volumePop.overlay.volume / Theme.maxVolume)
            radius: width / 2
            color: volumePop.overlay.muted ? Theme.textFaint : Theme.text
            Behavior on height { NumberAnimation { duration: 100 } }
        }
    }
    // Mouse: click or drag along the bar to set it.
    MouseArea {
        id: volMouse
        anchors.fill: parent
        hoverEnabled: true
        function setAt(y) {
            const p = volTrack.mapFromItem(volMouse, 0, y).y
            const v = Math.round(Math.max(0, Math.min(1, 1 - p / volTrack.height)) * Theme.maxVolume)
            volumePop.overlay.volumeSet(v)
        }
        onPressed: (m) => setAt(m.y)
        onPositionChanged: (m) => { if (pressed) setAt(m.y) }
        onWheel: (w) => volumePop.overlay.volumeStep(w.angleDelta.y > 0 ? 1 : -1)
    }
}
