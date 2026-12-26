import QtQuick
import QtQuick.Shapes

Item {
    id: root
    property string name
    property color tone: Theme.accent
    property real size: Theme.px(112)
    implicitWidth: size
    implicitHeight: size

    readonly property var d: IconData.drawings[name] || IconData.drawings["search"]

    Shape {
        anchors.centerIn: parent
        width: root.size * 1.5
        height: width
        ShapePath {
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: root.size * 0.75; centerY: root.size * 0.75; centerRadius: root.size * 0.75
                focalX: centerX; focalY: centerY
                GradientStop { position: 0; color: Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.18) }
                GradientStop { position: 0.6; color: Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.05) }
                GradientStop { position: 1; color: Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0) }
            }
            PathRectangle { width: root.size * 1.5; height: root.size * 1.5 }
        }
    }

    Shape {
        width: 64
        height: 64
        scale: root.size / 64
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: Theme.textDim
            strokeWidth: 2.2
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.d.base }
        }
        ShapePath {
            strokeColor: root.tone
            strokeWidth: 2.6
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.d.detail }
        }
    }
}
