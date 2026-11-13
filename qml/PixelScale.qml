import QtQuick

// Grows `item` by `lift` whole pixels on every side (negative shrinks it), so its scaled edges land on pixels and no seam shows against a ring or border drawn beside it. The height grows by the same share as the width, which keeps the shape to within a percent. Use as `transform: PixelScale { item: id; lift: ... }`.
Scale {
    id: s
    required property Item item
    property real lift: 0
    property int duration: Theme.move(Theme.anim)
    // Whole pixels at rest; eased towards them, so a change still animates smoothly.
    readonly property real liftX: Math.round(lift)
    readonly property real liftY: Math.round(lift * item.height / Math.max(1, item.width))
    property real nowX: liftX
    property real nowY: liftY
    Behavior on nowX { NumberAnimation { duration: s.duration; easing.type: Easing.OutCubic } }
    Behavior on nowY { NumberAnimation { duration: s.duration; easing.type: Easing.OutCubic } }

    origin.x: item.width / 2
    origin.y: item.height / 2
    xScale: 1 + 2 * nowX / Math.max(1, item.width)
    yScale: 1 + 2 * nowY / Math.max(1, item.height)
}
