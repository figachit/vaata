import QtQuick

// Whole pixels on every side, so no seam shows against a ring beside it.
Scale {
    id: s
    required property Item item
    property real lift: 0
    property int duration: Theme.move(Theme.anim)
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
