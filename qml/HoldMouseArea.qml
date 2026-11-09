import QtQuick

// The mouse side of HoldAction: a click, or a press held past Theme.holdTime
// (held(), which opens a menu). After a hold the item stops looking pressed
// (pressedLook) while that menu is up.
MouseArea {
    id: root
    property bool menuOpened: false
    readonly property bool pressedLook: pressed && !menuOpened
    signal held()
    pressAndHoldInterval: Theme.holdTime
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onPressed: menuOpened = false
    onPressAndHold: { menuOpened = true; held() }
}
