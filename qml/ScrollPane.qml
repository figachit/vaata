import QtQuick

Flickable {
    id: pane
    property real step: Theme.px(120)
    property bool jumping: false
    // False at the end, so the key can do something else.
    function scrollBy(dir) {
        const to = Math.max(0, Math.min(Math.max(0, contentHeight - height), contentY + dir * step))
        if (to === contentY) return false
        contentY = to
        return true
    }
    function toTop() { jumping = true; contentY = 0; jumping = false }
    function toEnd() { jumping = true; contentY = Math.max(0, contentHeight - height); jumping = false }
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    Behavior on contentY {
        enabled: !pane.moving && !pane.jumping
        NumberAnimation { duration: Theme.move(Theme.dur.scroll); easing.type: Easing.OutCubic }
    }
}
