import QtQuick
import QtQuick.Effects

// Fades the content of a clipped, scrolling list or text out to nothing at
// the side (or sides) where more is hidden: the cue that there is more, and
// it works over any backdrop, because the content itself turns transparent
// (a dark overlay looked wrong over busy art). Use it as the list's layer
// mask:
//     ListView { id: list; layer.enabled: edges.active; layer.effect: edges.effect }
//     EdgeMask { id: edges; view: list }
// `vertical` for text that scrolls up and down. The layer is only on while
// something is hidden, so a list that fits costs nothing.
Item {
    id: root
    property Flickable view
    property bool vertical: false
    property real fade: Theme.px(48)
    readonly property real pos: !view ? 0 : vertical ? view.contentY - view.originY : view.contentX - view.originX
    readonly property real span: !view ? 0 : vertical ? view.height : view.width
    readonly property real total: !view ? 0 : vertical ? view.contentHeight : view.contentWidth
    readonly property bool hiddenStart: pos > 1
    readonly property bool hiddenEnd: pos + span < total - 1
    readonly property bool active: hiddenStart || hiddenEnd || startAlpha < 1 || endAlpha < 1
    readonly property Item mask: maskItem
    // The effect for the view's `layer.effect`. The effect maps the mask's
    // alpha through a smoothstep centred on the threshold: centred at 0.5 and
    // 1 wide it passes the mask's own 0..1 alpha as a smooth fade (its
    // defaults pass everything, and 0 centres it so nothing ever hides).
    readonly property Component effect: maskEffect
    Component {
        id: maskEffect
        MultiEffect { maskEnabled: true; maskSource: root.mask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
    }

    // How opaque each end of the mask is: 1 at rest, 0 where content hides.
    property real startAlpha: hiddenStart ? 0 : 1
    property real endAlpha: hiddenEnd ? 0 : 1
    Behavior on startAlpha { NumberAnimation { duration: Theme.move(Theme.anim) } }
    Behavior on endAlpha { NumberAnimation { duration: Theme.move(Theme.anim) } }

    // The mask: opaque where the content shows, ramping to the alphas above
    // within `fade` of each end. Invisible itself; it only feeds the effect.
    Rectangle {
        id: maskItem
        visible: false
        layer.enabled: true
        width: root.view ? root.view.width : 0
        height: root.view ? root.view.height : 0
        readonly property real f: Math.min(0.5, root.fade / Math.max(1, root.vertical ? height : width))
        gradient: Gradient {
            orientation: root.vertical ? Gradient.Vertical : Gradient.Horizontal
            GradientStop { position: 0; color: Qt.rgba(0, 0, 0, root.startAlpha) }
            GradientStop { position: maskItem.f; color: "black" }
            GradientStop { position: 1 - maskItem.f; color: "black" }
            GradientStop { position: 1; color: Qt.rgba(0, 0, 0, root.endAlpha) }
        }
    }
}
