import QtQuick
import QtQuick.Shapes

// Hold progress: while `active`, the accent draws itself around the parent
// on a focus ring's line (1.5 px outside its edge, `radius` matching its
// corners), from the bottom-left up the left side and round, complete when
// the hold's action fires. It starts after 150 ms so a tap doesn't flash it;
// released early it simply goes. Covers and Home's category tabs use it.
Shape {
    id: ring
    property bool active: false
    property int holdTime: Theme.holdTime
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
        PauseAnimation { duration: 150 }
        NumberAnimation { target: ring; property: "progress"; from: 0; to: 1; duration: ring.holdTime - 150 }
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
