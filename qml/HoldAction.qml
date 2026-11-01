import QtQuick

// Tells a tap of A / Enter from a hold. Call pressed(e) and released(e) from
// a Keys handler: a release before `interval` emits tap(); holding past it
// emits held() at once (used to open the title menu).
Timer {
    id: root
    interval: 550
    property bool down: false
    signal tap()
    signal held()

    function pressed(e) {
        e.accepted = true
        if (e.isAutoRepeat || down) return
        down = true
        restart()
    }
    function released(e) {
        if (e.isAutoRepeat || !down) return
        e.accepted = true
        down = false
        if (running) { stop(); tap() }
    }
    onTriggered: { down = false; held() }
}
