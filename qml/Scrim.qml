import QtQuick

// Fades between two opacities of one colour, for shading art behind text. Eased in and out (smoothstep) with enough stops that no kink shows: a straight ramp shows a light band where it meets solid or clear. `start` and `end` (0..1 along the rectangle) bound the fade.
Rectangle {
    id: root
    property color tone: Theme.bg
    property real from: 1          // opacity at `start`
    property real to: 0            // opacity at `end`
    property real start: 0
    property real end: 1
    property bool horizontal: false

    function stop(t) {
        const s = t * t * (3 - 2 * t)
        const a = from + (to - from) * s
        return Qt.rgba(tone.r, tone.g, tone.b, Theme.highContrast ? a + (1 - a) * 0.35 : a)   // high contrast: the art darker under text
    }
    function at(t) { return start + (end - start) * t }

    color: "transparent"
    gradient: Gradient {
        orientation: root.horizontal ? Gradient.Horizontal : Gradient.Vertical
        GradientStop { position: root.at(0);     color: root.stop(0) }
        GradientStop { position: root.at(0.1);   color: root.stop(0.1) }
        GradientStop { position: root.at(0.2);   color: root.stop(0.2) }
        GradientStop { position: root.at(0.3);   color: root.stop(0.3) }
        GradientStop { position: root.at(0.4);   color: root.stop(0.4) }
        GradientStop { position: root.at(0.5);   color: root.stop(0.5) }
        GradientStop { position: root.at(0.6);   color: root.stop(0.6) }
        GradientStop { position: root.at(0.7);   color: root.stop(0.7) }
        GradientStop { position: root.at(0.8);   color: root.stop(0.8) }
        GradientStop { position: root.at(0.9);   color: root.stop(0.9) }
        GradientStop { position: root.at(1);     color: root.stop(1) }
    }
}
