import QtQuick
import QtQuick.Controls as QQC

FocusScope {
    id: overlay
    property MpvItem video
    property var controls
    property bool osdAllowed: true
    property bool keepOsd: false
    property bool scrubbing: false
    property bool awake: !(video && video.paused)
    // The page is closing: its timers must not act on the page that comes back.
    readonly property bool leaving: QQC.StackView.status === QQC.StackView.Deactivating
    onLeavingChanged: if (leaving) osdTimer.stop()
    onAwakeChanged: if (app.playbackOwner === overlay) inhibitor.active = awake
    readonly property bool volumeShown: volumeFlash.running
    signal videoClicked()
    signal videoDoubleClicked()
    signal scrubCancelled()

    // One-shot keys must not run again on a keyboard's repeats.
    readonly property list<int> oneShotKeys: [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space, Qt.Key_Escape, Qt.Key_Back, Qt.Key_Backspace,
        Qt.Key_MediaStop, Qt.Key_MediaPlay, Qt.Key_MediaPause, Qt.Key_MediaTogglePlayPause, Qt.Key_MediaNext,
        Qt.Key_MediaPrevious, Qt.Key_G, Qt.Key_T, Qt.Key_S, Qt.Key_A, Qt.Key_M, Qt.Key_Z, Qt.Key_F1, Qt.Key_F2]
    function ignoreRepeat(e) {
        if (!e.isAutoRepeat || oneShotKeys.indexOf(e.key) < 0) return false
        e.accepted = true
        return true
    }

    function showOsd(zone) {
        if (!osdAllowed || leaving) return
        controls.shown = true
        osdTimer.restart()
        if (zone) controls.focusZone(zone)
    }
    function hideOsd() {
        if (leaving) return
        if (scrubbing) { scrubCancelled(); return }
        controls.shown = false
        // Clear it first, or this FocusScope hands active focus straight back.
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
        onTriggered: if (!overlay.leaving && !overlay.video.paused && !overlay.keepOsd && overlay.controls.seekPreview < 0) overlay.hideOsd()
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
        app.playbackOwner = overlay
        inhibitor.active = awake
        library.playing = true
    }
    // The next page may be up already (B, then Play within the fade).
    Component.onDestruction: {
        if (app.playbackOwner !== overlay) return
        app.playbackOwner = null
        sounds.suppressed = false   // a Binding going away doesn't put the old value back
        inhibitor.active = false
        library.playing = false
    }
}
