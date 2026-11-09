import QtQuick
import QtQuick.Shapes

// Polar-lights backdrop for titles without artwork. Soft, tall glows in
// hues around `base` (the colour of the title's placeholder card) drift
// slowly over a dark sky.
Item {
    id: root
    property color base: "#2a6a5a"
    // The glows drift while it's shown, unless motion is reduced. After a
    // while they stop where they are: nothing else on the screen moves, and
    // an animation that never stops keeps the render loop (and the GPU)
    // busy on every frame, which is the normal state without artwork.
    property bool running: visible && !Theme.reduceMotion && !settled
    property bool settled: false
    onVisibleChanged: if (visible) settled = false
    Timer { interval: 45000; running: root.visible; onTriggered: root.settled = true }
    clip: true

    readonly property real hue: base.hslHue < 0 ? 0.45 : base.hslHue
    function shade(dh, s, l) { return Qt.hsla((hue + dh + 1) % 1, s, l, 1) }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: root.shade(0.02, 0.45, 0.10) }
            GradientStop { position: 0.6; color: root.shade(-0.04, 0.40, 0.05) }
            GradientStop { position: 1.0; color: Qt.rgba(0.02, 0.02, 0.03, 1) }
        }
    }

    // One curtain of light: a radial glow stretched tall and tilted.
    component Glow: Item {
        id: glow
        property color color
        property real cx: 0.5          // centre, as a fraction of the backdrop
        property real cy: 0.4
        property real size: 0.5        // width as a fraction of the backdrop
        property real stretch: 2.4
        property real tilt: -18
        property real drift: 0.08      // horizontal sway, fraction of width
        property int period: 16000
        property real phase: 0

        width: root.width * size
        height: width
        x: root.width * cx - width / 2 + root.width * drift * phase
        y: root.height * cy - height / 2
        rotation: tilt
        transform: Scale { origin.x: glow.width / 2; origin.y: glow.height / 2; yScale: glow.stretch }

        Shape {
            anchors.fill: parent
            ShapePath {
                strokeWidth: -1
                fillGradient: RadialGradient {
                    centerX: glow.width / 2; centerY: glow.height / 2; centerRadius: glow.width / 2
                    focalX: centerX; focalY: centerY
                    GradientStop { position: 0.0; color: Qt.rgba(glow.color.r, glow.color.g, glow.color.b, 0.55) }
                    GradientStop { position: 0.45; color: Qt.rgba(glow.color.r, glow.color.g, glow.color.b, 0.22) }
                    GradientStop { position: 1.0; color: Qt.rgba(glow.color.r, glow.color.g, glow.color.b, 0) }
                }
                startX: 0; startY: 0
                PathLine { x: glow.width; y: 0 }
                PathLine { x: glow.width; y: glow.height }
                PathLine { x: 0; y: glow.height }
                PathLine { x: 0; y: 0 }
            }
        }
        SequentialAnimation on phase {
            running: root.running
            loops: Animation.Infinite
            NumberAnimation { from: -1; to: 1; duration: glow.period; easing.type: Easing.InOutSine }
            NumberAnimation { from: 1; to: -1; duration: glow.period; easing.type: Easing.InOutSine }
        }
    }

    Glow { color: root.shade(0.00, 0.75, 0.50); cx: 0.62; cy: 0.30; size: 0.55; tilt: -22; period: 17000 }
    Glow { color: root.shade(0.30, 0.80, 0.50); cx: 0.80; cy: 0.22; size: 0.42; tilt: -10; drift: 0.06; period: 23000; stretch: 2.8 }
    Glow { color: root.shade(-0.12, 0.70, 0.55); cx: 0.40; cy: 0.18; size: 0.40; tilt: 15; drift: 0.10; period: 19000 }
    Glow { color: root.shade(0.12, 0.65, 0.45); cx: 0.95; cy: 0.45; size: 0.35; tilt: -30; drift: 0.05; period: 29000; stretch: 2.0 }

    // Faint stars.
    Repeater {
        model: 40
        Rectangle {
            readonly property real r1: (Math.sin(index * 12.9898) * 43758.5453) % 1
            readonly property real r2: (Math.sin(index * 78.233) * 12345.678) % 1
            x: Math.abs(r1) * root.width
            y: Math.abs(r2) * root.height * 0.6
            width: Theme.px(2); height: width; radius: width / 2
            color: "white"
            opacity: 0.15 + Math.abs(r1 * r2) * 0.35
        }
    }
}
