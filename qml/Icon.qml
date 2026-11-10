import QtQuick
import QtQuick.Shapes

// Vector icons drawn with Qt Quick Shapes, so they render the same on every
// system (font glyphs like ⌕ or ⚙ are missing from many fonts).
// Paths use a 24×24 grid; `s` parts are outlined, `f` parts filled.
Item {
    id: root
    property string name
    property color color: Theme.text
    property real size: Theme.px(22)
    property real stroke: 2           // outline width on the 24 grid (thicker for a small icon that must stay bold)
    implicitWidth: size
    implicitHeight: size

    readonly property var def: IconData.icons[name] || ({})
    function has(n) { return IconData.icons[n] !== undefined }

    Shape {
        width: 24
        height: 24
        scale: root.size / 24
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: root.def.s ? root.color : "transparent"
            strokeWidth: root.stroke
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
