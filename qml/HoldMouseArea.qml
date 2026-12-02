import QtQuick

// The mouse side of HoldAction: a click, or a press held past Theme.holdTime
// (held(), which opens a menu). After a hold the item stops looking pressed
// (pressedLook) while that menu is up.
MouseArea {
    id: root
    property bool menuOpened: false
    readonly property bool pressedLook: pressed && !menuOpened
    // What a click and a hold do here, for the mouse's hint bar (both empty: no hints).
    property string clickText
    property string holdText
    readonly property bool hinting: containsMouse && app.hoverAt(root) && keyInjector.mouseActive && !menuOpened && clickText !== "" && holdText !== ""
    onHintingChanged: hinting ? publishHints() : withdrawHints()
    Component.onDestruction: withdrawHints()
    function publishHints() {
        app.mouseHintsOwner = root
        app.mouseHints = [{ btn: "click", text: clickText }, { btn: "hold", text: holdText }, { btn: "right", text: qsTr("Back") }]
    }
    function withdrawHints() {
        if (app.mouseHintsOwner !== root) return
        app.mouseHints = []
        app.mouseHintsOwner = null
    }
    signal held()
    pressAndHoldInterval: Theme.holdTime
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onPressed: menuOpened = false
    // The menu a hold opened is over once the pointer has moved off: the item may show its hints again.
    onContainsMouseChanged: if (!containsMouse) menuOpened = false
    onPressAndHold: { menuOpened = true; held() }
}
