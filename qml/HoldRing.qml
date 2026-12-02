import QtQuick
import QtQuick.Shapes

// Hold progress: while `active` the accent draws round the parent on a focus ring's line (1.5 px outside its edge), from the bottom-left up the left side and round, complete when the hold's action fires. It starts after `delay` (150 ms for keys, longer for the mouse) so a tap or a click does not flash it; released early, it goes.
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
    // Created already active (a cover loads its ring on the first hold).
    Component.onCompleted: if (active) anim.restart()
    SequentialAnimation {
        id: anim
        PauseAnimation { duration: ring.delay }
        NumberAnimation { target: ring; property: "progress"; from: 0; to: 1; duration: ring.holdTime - ring.delay }
    }

    readonly property real o: Theme.px(3) / 2
    readonly property real r: Math.min(radius + o, (height + 2 * o) / 2)
    readonly property real x0: -o
    readonly property real y0: -o
    readonly property real x1: width + o
    readonly property real y1: height + o
    ShapePath {
        strokeColor: Theme.accent
        strokeWidth: Theme.px(3)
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
