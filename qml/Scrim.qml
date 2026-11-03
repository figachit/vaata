import QtQuick

// A fade between two opacities of one colour, for shading art behind text.
// A plain two-stop gradient changes at a constant rate and then stops
// changing where it meets solid or clear; the eye sees that kink as a light
// band. This one eases in and out (smoothstep, flat at both ends), drawn
// with enough stops that the steps don't show.
// `start` and `end` (0..1 along the rectangle) bound the fade; before and
// after it the colour stays at `from` and `to`.
Rectangle {
    id: root
    property color tone: Theme.bg
    property real from: 1          // opacity at `start`
    property real to: 0            // opacity at `end`
    property real start: 0
    property real end: 1
    property bool horizontal: false

    function stop(t) {
        var s = t * t * (3 - 2 * t)
        return Qt.rgba(tone.r, tone.g, tone.b, from + (to - from) * s)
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
