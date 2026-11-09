import QtQuick

// The base of the two players (films and episodes, trailers): the controls
// overlay (video, controls) shown and hidden, volume and mute, the mouse
// (move: the controls; click, double-click: videoClicked(),
// videoDoubleClicked(); wheel: volume), and the app's state while playing
// (no screen saver, background work paused, no interface sounds after).
FocusScope {
    id: overlay
    property var video                 // the page's MpvItem
    property var controls              // the page's Osd
    property bool osdAllowed: true     // false while a panel or dialog is up
    property bool keepOsd: false       // something on the controls wants them kept up
    property bool scrubbing: false     // a seek is being picked (the player's)
    readonly property bool volumeShown: volumeFlash.running   // show the level for a moment
    signal videoClicked()
    signal videoDoubleClicked()
    signal scrubCancelled()            // B while scrubbing: put the position back

    // Keys that do one thing per press (B, A, pause, go to...): a real
    // keyboard repeats a held key, and these must not run again. ◀▶, volume
    // and the like do repeat.
    readonly property var oneShotKeys: [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space, Qt.Key_Escape, Qt.Key_Back, Qt.Key_Backspace,
        Qt.Key_MediaStop, Qt.Key_MediaPlay, Qt.Key_MediaPause, Qt.Key_MediaTogglePlayPause, Qt.Key_MediaNext,
        Qt.Key_MediaPrevious, Qt.Key_G, Qt.Key_T, Qt.Key_S, Qt.Key_A, Qt.Key_M, Qt.Key_F1, Qt.Key_F2]
    // True (and the key swallowed) for a repeat of a one-shot key.
    function ignoreRepeat(e) {
        if (!e.isAutoRepeat || oneShotKeys.indexOf(e.key) < 0) return false
        e.accepted = true
        return true
    }

    // Shows the controls. `zone` ("bar", "controls", "top" or a button key)
    // also moves focus into them; without it focus stays where it is (mouse).
    function showOsd(zone) {
        if (!osdAllowed) return
        controls.shown = true
        osdTimer.restart()
        if (zone) controls.focusZone(zone)
    }
    function hideOsd() {
        if (scrubbing) { scrubCancelled(); return }
        controls.shown = false
        // Clear the controls' focus first, otherwise this FocusScope hands
        // active focus straight back to them.
        controls.focus = false
        overlay.forceActiveFocus()
    }
    function restartOsdTimer() { osdTimer.restart() }
    function setVolume(v) {
        app.volume = Math.max(0, Math.min(Theme.maxVolume, Math.round(v / 5) * 5))
        app.muted = false
        video.setProp("volume", app.volume)
        video.setProp("mute", false)
        volumeFlash.restart()
    }
    function toggleMute() {
        app.muted = !app.muted
        video.setProp("mute", app.muted)
        volumeFlash.restart()
    }

    Timer {
        id: osdTimer
        interval: 4000
        // Not while paused, a seek is being previewed with the mouse, or
        // something on the controls holds them.
        onTriggered: if (!overlay.video.paused && !overlay.keepOsd && overlay.controls.seekPreview < 0) overlay.hideOsd()
    }
    Timer { id: volumeFlash; interval: 1500 }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onPositionChanged: overlay.showOsd()
        onClicked: overlay.videoClicked()
        onDoubleClicked: overlay.videoDoubleClicked()
        onWheel: (w) => {
            if (overlay.osdAllowed && w.angleDelta.y !== 0)
                overlay.setVolume(app.volume + (w.angleDelta.y > 0 ? 5 : -5))
        }
    }

    Component.onCompleted: {
        video.setProp("volume", app.volume)
        video.setProp("mute", app.muted)
        inhibitor.active = true
        library.playing = true   // pauses background work (episode stills)
    }
    Component.onDestruction: {
        sounds.suppressed = false   // (a Binding going away doesn't put the old value back)
        inhibitor.active = false
        library.playing = false
    }
}
