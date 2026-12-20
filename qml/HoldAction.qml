import QtQuick

// Tells a tap of A / Enter from a hold. Call pressed(e) and released(e) from
// a Keys handler: a release before `interval` emits tap(); holding past it
// emits held() at once (used to open the title menu).
Timer {
    id: root
    interval: Theme.holdTime
    property bool down: false
    // The item whose Keys handlers call pressed() / released(): losing its
    // focus ends the hold, so a menu doesn't open for an item focus left.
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
        // A's click waits: a tap or a hold decides it.
        app.holdKeyAt = Date.now()
        restart()
    }
    function released(e) {
        if (e.isAutoRepeat || !down) return
        e.accepted = true
        down = false
        if (running) { stop(); sounds.input(); sounds.play("activate"); tap() }
    }
    // For a Keys.onReleased handler: only A / Enter end the hold.
    function keyReleased(e) { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) released(e) }
    // The hold completing is input too: what it opens answers it like a click
    // (the press itself was over half a second ago).
    // The key is still down: its repeats must not reach what the hold opens.
    onTriggered: { down = false; keyInjector.consumeHeld(); sounds.input(); sounds.play("hold"); held() }
}
