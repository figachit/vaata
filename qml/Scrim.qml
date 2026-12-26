import QtQuick

// Eased, as a straight ramp shows a light band at its ends.
Rectangle {
    id: root
    property color tone: Theme.bg
    property real from: 1
    property real to: 0
    property real start: 0
    property real end: 1
    property bool horizontal: false

    function stop(t) {
        const s = t * t * (3 - 2 * t)
        const a = from + (to - from) * s
        return Qt.rgba(tone.r, tone.g, tone.b, Theme.highContrast ? a + (1 - a) * 0.35 : a)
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
