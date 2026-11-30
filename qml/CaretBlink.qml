import QtQuick

// The blink of a text caret: `lit` goes on and off every `interval` while `active`. wake() shows it at once and starts
// the wait over, so it stays solid while someone types or moves it. Steady with Reduce motion.
Item {
    id: root
    property bool active: false
    property int interval: 500
    property bool lit: true

    function wake() {
        lit = true
        if (timer.running) timer.restart()
    }

    Timer {
        id: timer
        interval: root.interval
        repeat: true
        running: root.active && !Theme.reduceMotion
        onTriggered: root.lit = !root.lit
        onRunningChanged: root.lit = true
    }
}
