import QtQuick
import QtQuick.Shapes

// A soft dark shade in a top corner of the screen, behind a corner button that has focus, so the button reads over a pale picture. Round and fading to nothing: no edge shows.
Item {
    id: root
    property bool on: false
    property bool atRight: false
    readonly property real reach: Theme.px(360)
    readonly property real strength: Theme.highContrast ? 0.65 : 0.42
    width: reach
    height: reach
    opacity: on ? 1 : 0
    visible: opacity > 0
    enabled: false
    Fade on opacity { duration: Theme.anim }
    Shape {
        anchors.fill: parent
        ShapePath {
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: root.atRight ? root.reach : 0
                centerY: 0
                centerRadius: root.reach
                focalX: centerX
                focalY: 0
                GradientStop { position: 0; color: Qt.rgba(0, 0, 0, root.strength) }
                GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, root.strength * 0.5) }
                GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0) }
            }
            startX: 0; startY: 0
            PathLine { x: root.reach; y: 0 }
            PathLine { x: root.reach; y: root.reach }
            PathLine { x: 0; y: root.reach }
        }
    }
}
