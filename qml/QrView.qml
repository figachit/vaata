import QtQuick
import QtQuick.Shapes

// Readers need the 4 blank modules. Whole, even modules stay sharp.
Item {
    id: root
    property string path
    property int modules: 0
    readonly property int cell: Theme.even(Theme.px(6))
    readonly property int quiet: 4
    implicitWidth: modules > 0 ? (modules + 2 * quiet) * cell : 0
    implicitHeight: implicitWidth

    Rectangle { anchors.fill: parent; radius: Theme.radius; color: "#F2F4F7" }
    Shape {
        x: root.quiet * root.cell
        y: root.quiet * root.cell
        scale: root.cell
        transformOrigin: Item.TopLeft
        ShapePath {
            fillColor: "#0B0D11"
            strokeColor: "transparent"
            PathSvg { path: root.path }
        }
    }
}
