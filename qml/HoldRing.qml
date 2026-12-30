import QtQuick
import QtQuick.Shapes

// Starts after a delay, so a tap does not flash it.
Shape {
    id: ring
    property bool active: false
    property int holdTime: Theme.holdTime
    property int delay: Theme.ringDelay
    property real radius: Theme.coverRadius
    property real progress: 0

    anchors.fill: parent
    visible: progress > 0
    preferredRendererType: Shape.CurveRenderer

    onActiveChanged: {
        if (active) anim.restart()
        else { anim.stop(); progress = 0 }
    }
    // A cover makes its ring on the first hold, already active.
    Component.onCompleted: if (active) anim.restart()
    SequentialAnimation {
        id: anim
        PauseAnimation { duration: ring.delay }
        NumberAnimation { target: ring; property: "progress"; from: 0; to: 1; duration: ring.holdTime - ring.delay }
    }

    // The band of FocusRing, or it shows inside this one.
    readonly property int band: Theme.px(3) + Theme.px(1)
    readonly property real o: Theme.px(3) - band / 2
    readonly property real r: Math.min(radius + o, (height + 2 * o) / 2)
    readonly property real x0: -o
    readonly property real y0: -o
    readonly property real x1: width + o
    readonly property real y1: height + o
    ShapePath {
        strokeColor: Theme.accent
        strokeWidth: ring.band
        fillColor: "transparent"
        capStyle: ShapePath.RoundCap
        trim.end: ring.progress
        startX: ring.x0; startY: ring.y1 - ring.r
        PathLine { x: ring.x0; y: ring.y0 + ring.r }
        PathArc { x: ring.x0 + ring.r; y: ring.y0; radiusX: ring.r; radiusY: ring.r }
        PathLine { x: ring.x1 - ring.r; y: ring.y0 }
        PathArc { x: ring.x1; y: ring.y0 + ring.r; radiusX: ring.r; radiusY: ring.r }
        PathLine { x: ring.x1; y: ring.y1 - ring.r }
        PathArc { x: ring.x1 - ring.r; y: ring.y1; radiusX: ring.r; radiusY: ring.r }
        PathLine { x: ring.x0 + ring.r; y: ring.y1 }
        PathArc { x: ring.x0; y: ring.y1 - ring.r; radiusX: ring.r; radiusY: ring.r }
    }
}
