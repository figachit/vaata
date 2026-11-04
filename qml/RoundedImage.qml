import QtQuick
import QtQuick.Effects

// An image with slightly rounded corners (covers, episode stills, artwork
// thumbnails). Qt Quick clips only to rectangles, so the corners come from a
// mask; the effect is drawn only once the picture has loaded.
Item {
    id: root
    property alias source: img.source
    property alias fillMode: img.fillMode
    property alias asynchronous: img.asynchronous
    property alias cache: img.cache
    property real sourceWidth: 0
    readonly property alias status: img.status
    property real radius: Theme.coverRadius

    Image {
        id: img
        anchors.fill: parent
        visible: false
        sourceSize.width: root.sourceWidth
        fillMode: Image.PreserveAspectCrop
    }
    Item {
        id: mask
        anchors.fill: parent
        visible: false
        layer.enabled: true
        Rectangle { anchors.fill: parent; radius: root.radius; antialiasing: true }
    }
    MultiEffect {
        anchors.fill: parent
        visible: img.status === Image.Ready
        source: img
        maskEnabled: true
        maskSource: mask
        // A one-pixel soft edge, so the corners aren't jagged.
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }
}
