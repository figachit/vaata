import QtQuick
import QtQuick.Shapes

Item {
    id: root
    property string name
    property color color: Theme.text
    property real size: Theme.px(22)
    property real stroke: 2
    // Whole device pixels: a 2.4 px line blurs.
    readonly property real unit: Math.max(1, Math.round(size)) / 24
    readonly property real strokeUnits: Math.max(1, Math.round(stroke * unit)) / unit
    implicitWidth: size
    implicitHeight: size

    readonly property var def: IconData.icons[name] || ({})
    function has(n) { return IconData.icons[n] !== undefined }

    Shape {
        width: 24
        height: 24
        scale: root.unit
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: root.def.s ? root.color : "transparent"
            strokeWidth: root.strokeUnits
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.def.s || "" }
        }
        ShapePath {
            strokeColor: "transparent"
            strokeWidth: 0
            fillColor: root.def.f ? root.color : "transparent"
            PathSvg { path: root.def.f || "" }
        }
    }
}
