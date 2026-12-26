import QtQuick

// One after the other, so the rows never show on top of each other.
FocusScope {
    id: page
    required property var host
    property string name
    property real wanted: 0

    readonly property bool active: host.page === name
    readonly property int outMs: Theme.move(Theme.dur.exitQuick)
    readonly property int inMs: Theme.move(Theme.dur.change)
    readonly property real shift: Theme.reduceMotion ? 0 : Theme.px(40)
    property real shown: 0
    property real moved: 0
    property int side: 0

    width: parent.width
    height: parent.height - host.hintRoom
    x: Math.round(side * shift * (1 - moved))
    opacity: shown
    visible: shown > 0
    enabled: active

    Component.onCompleted: { shown = active ? 1 : 0; moved = shown; if (active) host.pageHeight = wanted }
    onActiveChanged: {
        slide.stop()
        side = active ? host.direction : -host.direction
        wait.duration = active ? outMs : 0
        fade.to = move.to = active ? 1 : 0
        fade.duration = move.duration = active ? inMs : outMs
        move.easing.type = active ? Theme.enterEasing : Easing.InQuad
        slide.start()
        if (active) host.pageHeight = wanted
    }
    onWantedChanged: if (active) host.pageHeight = wanted

    SequentialAnimation {
        id: slide
        PauseAnimation { id: wait }
        ParallelAnimation {
            NumberAnimation { id: fade; target: page; property: "shown" }
            NumberAnimation { id: move; target: page; property: "moved" }
        }
    }
}
