import QtQuick
import QtQuick.Effects

// `sourceItem` must not contain the panel. The margin around it is blurred too, or the edges darken.
Item {
    id: root
    property Item sourceItem
    property rect sourceRect
    property color tint: Theme.panel(0.62)
    property int blurMax: 36
    readonly property real pad: Theme.px(32)

    clip: true
    visible: opacity > 0

    // Without a base, the sharp content shows through the gaps in the copy.
    Rectangle {
        anchors.fill: parent
        color: Theme.bg
    }

    ShaderEffectSource {
        id: snap
        sourceItem: root.sourceItem
        sourceRect: Qt.rect(root.sourceRect.x - root.pad, root.sourceRect.y - root.pad,
                            root.sourceRect.width + root.pad * 2, root.sourceRect.height + root.pad * 2)
        // Quarter resolution: blurred anyway, at a sixteenth of the cost.
        textureSize: Qt.size(Math.ceil(sourceRect.width / 4), Math.ceil(sourceRect.height / 4))
        live: root.visible
        hideSource: false
        visible: false
    }
    MultiEffect {
        x: -root.pad
        y: -root.pad
        width: root.width + root.pad * 2
        height: root.height + root.pad * 2
        source: snap
        blurEnabled: true
        blur: 1.0
        blurMax: root.blurMax
        saturation: 0.15
        autoPaddingEnabled: false
    }
    Rectangle {
        anchors.fill: parent
        color: root.tint
    }
}
