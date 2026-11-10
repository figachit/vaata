import QtQuick

// A placeholder for something still loading: a soft light band sweeping over
// a flat tile. `phase` (0 to 1, repeating) comes from the page, so every
// placeholder on screen sweeps together instead of each one running its own
// animation. With phase fixed at 0 (Reduce motion) the band stays out of view
// and the tile is simply flat.
Item {
    id: root
    property real phase: 0
    property real radius: Theme.coverRadius
    clip: true

    Rectangle { anchors.fill: parent; radius: root.radius; color: Theme.surface }
    Rectangle {
        width: parent.width * 0.7
        height: parent.height
        // From fully left of the tile to fully right of it.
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
