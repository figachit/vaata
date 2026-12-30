import QtQuick
import QtQuick.Shapes

Item {
    id: root
    property real size: Theme.px(40)
    property color color: Theme.accent
    readonly property real stroke: Theme.even(size / 10)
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
            strokeWidth: root.stroke
            PathAngleArc { centerX: root.width / 2; centerY: root.height / 2; radiusX: (root.width - root.stroke) / 2; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.color
            strokeWidth: root.stroke
            capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: root.width / 2; centerY: root.height / 2; radiusX: (root.width - root.stroke) / 2; radiusY: radiusX; startAngle: -90; sweepAngle: 90 }
        }
        RotationAnimator on rotation { running: root.visible && !Theme.reduceMotion; from: 0; to: 360; duration: Theme.dur.spin; loops: Animation.Infinite }
    }
}
