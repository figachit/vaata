import QtQuick

// The mouse side of something that draws its own look (a tile, a row, a notice, the seek bar): a click with the hand
// cursor, and `hovering`, the real pointer over it (Qt's hover stays on after a tap on the Deck: app.hoverAt asks where
// the pointer really is). It draws nothing, so it changes no look. A hold for a menu: HoldMouseArea, built on this. A
// control with the app's standard states: Pressable.
MouseArea {
    id: area
    readonly property bool hovering: containsMouse && app.hoverAt(area)
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
}
