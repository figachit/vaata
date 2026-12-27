import QtQuick

// `phase` comes from the page, so every placeholder sweeps together.
Item {
    id: root
    property real phase: 0
    property real radius: Theme.coverRadius
    clip: true

    Rectangle { anchors.fill: parent; radius: root.radius; color: Theme.surface }
    Rectangle {
        width: parent.width * 0.7
        height: parent.height
        x: -width + root.phase * (parent.width + width)
        visible: root.phase > 0
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0) }
            GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.07) }
            GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0) }
        }
    }
}
