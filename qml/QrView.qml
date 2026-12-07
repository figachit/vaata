import QtQuick
import QtQuick.Shapes

// A QR code: its dark squares (`path`, one 1 x 1 square each, from qr.pathData) on a light tile with the blank border
// readers need (4 modules). Every module is a whole, even number of pixels, so the edges stay sharp at any screen size.
Item {
    id: root
    property string path
    property int modules: 0               // the side of the code, in modules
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
