import QtQuick

TapArea {
    id: root
    property bool menuOpened: false
    readonly property bool pressedLook: pressed && !menuOpened
    property string clickText
    property string holdText
    readonly property bool hinting: hovering && keyInjector.mouseActive && !menuOpened && clickText !== "" && holdText !== ""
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
    onPressed: menuOpened = false
    onContainsMouseChanged: if (!containsMouse) menuOpened = false
    onPressAndHold: { menuOpened = true; held() }
}
