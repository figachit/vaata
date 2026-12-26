import QtQuick

Timer {
    id: root
    interval: Theme.holdTime
    property bool down: false
    // Losing its focus ends the hold: no menu for an item focus left.
    required property Item scope
    signal tap()
    signal held()

    function cancel() { stop(); down = false }
    readonly property Connections focusWatch: Connections {
        target: root.scope
        function onActiveFocusChanged() { if (!root.scope.activeFocus) root.cancel() }
    }

    function pressed(e) {
        e.accepted = true
        if (e.isAutoRepeat || down) return
        down = true
        app.holdKeyAt = Date.now()
        restart()
    }
    function released(e) {
        if (e.isAutoRepeat || !down) return
        e.accepted = true
        down = false
        if (running) { stop(); sounds.input(); sounds.play("activate"); tap() }
    }
    function keyReleased(e) { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) released(e) }
    // The press was over half a second ago, so count the hold as input. The key is still down: its repeats must not
    // reach what opens.
    onTriggered: { down = false; keyInjector.consumeHeld(); sounds.input(); sounds.play("hold"); held() }
}
