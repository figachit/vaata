import QtQuick
import QtTest
import Vaata

TestCase {
    id: tc
    name: "TrailerPlayer"
    width: 1280
    height: 800
    visible: true
    when: windowShown

    Component { id: comp; TrailerPlayer { width: 1280; height: 800; trailerKey: "k"; title: "Heat" } }

    function init() {
        tryCompare(app, "playbackOwner", null)
        app.backs = 0
        app.volume = 100
        app.muted = false
    }

    function test_mediaControls() {
        const p = createTemporaryObject(comp, tc)
        compare(mediaControls.now, {})
        trailers.resolved("k", "https://v", "", "", "")
        p.video.duration = 100
        p.video.fileLoaded()
        compare(mediaControls.now, { id: "trailer", title: "Heat", from: "Trailer", duration: 100, paused: false, speed: 1, volume: 1 })
        mediaControls.asked("playPause", 0)
        verify(p.video.paused)
        mediaControls.asked("position", 50)
        mediaControls.asked("seek", -10)
        compare(p.video.position, 40)
        mediaControls.asked("stop", 0)
        compare(app.backs, 1)
        compare(mediaControls.now, {})
    }
    function test_mediaControlsHiddenAfterAFailure() {
        createTemporaryObject(comp, tc)
        trailers.resolved("k", "", "", "", "Couldn't load it")
        compare(mediaControls.now, {})
    }
}
