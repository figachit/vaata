import QtQuick

// `hovering`, as Qt's hover stays on after a tap on the Deck.
MouseArea {
    id: area
    readonly property bool hovering: containsMouse && app.hoverAt(area)
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
}
