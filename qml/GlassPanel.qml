import QtQuick
import QtQuick.Effects

// Frosted glass: a blurred, tinted live copy of what scrolls behind the
// panel, so the bar takes on the colours passing under it (as in Steam's
// library). `sourceItem` must not contain the panel itself (a sibling of an
// ancestor is fine); `sourceRect` is the panel's area in sourceItem's
// coordinates. A margin of content around that area is blurred too, so the
// edges don't darken where the blur would run out of picture.
Item {
    id: root
    property Item sourceItem
    property rect sourceRect
    property color tint: Theme.panel(0.62)
    property int blurMax: 36            // blur radius on the quarter-size copy; one strength for every frosted surface
    readonly property real pad: Theme.px(32)

    clip: true
    visible: opacity > 0

    // Solid base: the panel sits over the sharp content it copies, and the
    // blurred copy is see-through wherever the content is (gaps, softened
    // edges); without a base the sharp edges would show through.
    Rectangle {
        anchors.fill: parent
        color: Theme.bg
    }

    ShaderEffectSource {
        id: snap
        sourceItem: root.sourceItem
        sourceRect: Qt.rect(root.sourceRect.x - root.pad, root.sourceRect.y - root.pad,
                            root.sourceRect.width + root.pad * 2, root.sourceRect.height + root.pad * 2)
        // Quarter resolution: it is blurred anyway, and the copy (re-drawn
        // on every frame while the content under it moves) costs a sixteenth.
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
