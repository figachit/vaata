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
        compare(mediaControls.now, { id: mediaControls.now.id, title: "Heat", from: "Trailer", duration: 100, paused: false, speed: 1, volume: 1 })
        mediaControls.asked("playPause", 0)
        verify(p.video.paused)
        mediaControls.asked("position", 50)
        mediaControls.asked("seek", -10)
        compare(p.video.position, 40)
        mediaControls.asked("stop", 0)
        compare(app.backs, 1)
        compare(mediaControls.now, {})
    }
    function test_eachTrailerHasItsOwnId() {
        const ids = ["a-b", "a_b", "vimeo:1"].map(function(key) {
            const p = createTemporaryObject(comp, tc, { trailerKey: key })
            p.started = true
            const id = mediaControls.now.id
            p.destroy()
            tryCompare(app, "playbackOwner", null)
            return id
        })
        for (const id of ids) verify(/^[A-Za-z0-9_]+$/.test(id), id)
        compare(new Set(ids).size, 3)
    }
    function test_breaksWhilePlaying_data() { return [{ tag: "playing", panel: "" }, { tag: "panel open", panel: "quality" }] }
    function test_breaksWhilePlaying(row) {
        const p = createTemporaryObject(comp, tc)
        trailers.resolved("k", "https://v", "", "", "")
        p.video.fileLoaded()
        p.showOsd("bar")
        if (row.panel) p.openPanel(row.panel)
        p.video.endFile("stop")
        compare(p.error, "")
        ignoreWarning(/Trailer failed/)
        p.video.endFile("error: loading failed")
        verify(p.error !== "")
        compare(mediaControls.now, {})
        compare(p.panel, "")
        p.showOsd("bar")
        verify(!p.controls.shown)
        keyClick(Qt.Key_Return)
        compare(app.backs, 1)
    }
    function test_mediaControlsHiddenAfterAFailure() {
        createTemporaryObject(comp, tc)
        trailers.resolved("k", "", "", "", "Couldn't load it")
        compare(mediaControls.now, {})
    }
}
