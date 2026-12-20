import QtQuick

// Content taller than its box, scrolled by ▲▼ (the owner's keys call scrollBy) or by the pointer: Credits, the log, File
// info, the gallery, a title's description. The same everywhere: it stops at the ends and glides a step (cut with Reduce
// motion: it travels).
Flickable {
    id: pane
    property real step: Theme.px(120)
    property bool jumping: false
    // Scrolls `dir` steps (-1 up, 1 down). False when already at that end, so the key can do something else.
    function scrollBy(dir) {
        const to = Math.max(0, Math.min(Math.max(0, contentHeight - height), contentY + dir * step))
        if (to === contentY) return false
        contentY = to
        return true
    }
    // At once, with no glide (a pane opening at its start or end).
    function toTop() { jumping = true; contentY = 0; jumping = false }
    function toEnd() { jumping = true; contentY = Math.max(0, contentHeight - height); jumping = false }
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    Behavior on contentY {
        enabled: !pane.moving && !pane.jumping
        NumberAnimation { duration: Theme.move(Theme.dur.scroll); easing.type: Easing.OutCubic }
    }
}
