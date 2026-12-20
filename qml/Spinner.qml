import QtQuick
import QtQuick.Shapes

// Something is being read and has no progress to show: a quarter ring turning. With Reduce motion it stands still.
Item {
    id: root
    property real size: Theme.px(40)
    property color color: Theme.accent
    implicitWidth: size
    implicitHeight: size
    Accessible.role: Accessible.Indicator
    Accessible.name: qsTr("Loading")

    Shape {
        id: ring
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"
            strokeColor: Theme.fillSubtle
            strokeWidth: Theme.even(Theme.px(4))
            PathAngleArc { centerX: root.width / 2; centerY: root.height / 2; radiusX: root.width / 2 - Theme.px(2); radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.color
            strokeWidth: Theme.even(Theme.px(4))
            capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: root.width / 2; centerY: root.height / 2; radiusX: root.width / 2 - Theme.px(2); radiusY: radiusX; startAngle: -90; sweepAngle: 90 }
        }
        RotationAnimator on rotation { running: root.visible && !Theme.reduceMotion; from: 0; to: 360; duration: Theme.dur.spin; loops: Animation.Infinite }
    }
}
