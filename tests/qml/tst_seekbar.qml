import QtQuick
import QtTest
import AppUnderTest

TestCase {
    id: tc
    name: "SeekBar"
    width: 800
    height: 200
    visible: true
    when: windowShown

    Component {
        id: barComp
        SeekBar {
            overlay: QtObject {
                property var mpv: QtObject {
                    property real position: 100
                    property var chapters: []
                }
                property string film: "/a.mkv"
                function fileAt(s) { return film !== "" && s >= 3600 ? { path: "/b.mkv", start: 3600 } : { path: film, start: 0 } }
                property real seekPreview: -1
                property int chapterFocus: -1
                signal seekKey(int dir, bool autoRepeat, int step)
                signal seekRelease(int dir)
                property real seekHeld: -1
                function endPreview(committed) { }
                function activity() { }
            }
            bar: QtObject { property real dur: 7323; property real pos: 3723 }
            width: 800
            timesRow: Item { height: 20 }
        }
    }

    function test_readInWords() {
        const b = createTemporaryObject(barComp, tc)
        compare(b.Accessible.role, Accessible.Slider)
        compare(b.Accessible.name, "Seek")
        compare(b.Accessible.description, "1 hour, 2 minutes, 3 seconds of 2 hours, 2 minutes, 3 seconds")
    }

    function test_spokenTimeEdges() {
        compare(Theme.spokenTime(0), "0 seconds")
        compare(Theme.spokenTime(-5), "0 seconds")
        compare(Theme.spokenTime(NaN), "0 seconds")
        compare(Theme.spokenTime(1), "1 second")
        compare(Theme.spokenTime(60), "1 minute")
        compare(Theme.spokenTime(3600), "1 hour")
    }

    function test_stepsLikeTheKeys() {
        const b = createTemporaryObject(barComp, tc)
        const keys = createTemporaryObject(spyComp, tc, { target: b.overlay, signalName: "seekKey" })
        const rel = createTemporaryObject(spyComp, tc, { target: b.overlay, signalName: "seekRelease" })
        b.Accessible.increaseAction()
        compare(keys.count, 1)
        compare(Array.from(keys.signalArguments[0]), [1, false, 10])
        b.Accessible.decreaseAction()
        compare(Array.from(keys.signalArguments[1]), [-1, false, 10])
        compare(rel.count, 2)
    }
    Component { id: spyComp; SignalSpy { } }

    function init() { seekFrames.close(); seekFrames.wants = [] }
    function make(after) {
        const b = createTemporaryObject(barComp, tc)
        if (after !== undefined) b.picture.after = after
        return b
    }
    function seekTo(b, t) { b.overlay.seekPreview = b.bar.pos = t }

    function test_pictureNeedsTimeAndDistance() {
        const b = make()
        compare(b.picture.after, 1000)
        seekTo(b, 225)
        wait(500)
        compare(seekFrames.wants.length, 0, "too early")
        seekTo(b, 215)
        wait(700)
        compare(seekFrames.wants.length, 0, "too near")
        seekTo(b, 225)
        compare(seekFrames.wants, ["/a.mkv 225"])
        verify(!b.pictureShown, "nothing to show yet")
        seekFrames.source = "image://seek/1"
        verify(b.pictureShown)
        tryCompare(b.picture, "opacity", 1)
    }
    function test_pictureBackwards() {
        const b = make(50)
        b.overlay.mpv.position = 1000
        seekTo(b, 885)
        wait(100)
        compare(seekFrames.wants.length, 0)
        seekTo(b, 875)
        compare(seekFrames.wants, ["/a.mkv 875"])
    }
    function test_pictureComesWithoutMoving() {
        const b = make(100)
        seekTo(b, 2000)
        compare(seekFrames.wants.length, 0)
        tryCompare(seekFrames, "wants", ["/a.mkv 2000"])
    }
    function test_pictureStaysWhenComingBack() {
        const b = make(50)
        seekTo(b, 400)
        tryCompare(seekFrames, "wants", ["/a.mkv 400"])
        seekFrames.source = "image://seek/1"
        seekTo(b, 110)
        verify(b.pictureShown)
        compare(seekFrames.wants[1], "/a.mkv 110")
        b.overlay.seekPreview = -1   // cancelled
        verify(!b.pictureShown)
        tryCompare(b.picture, "visible", false)
    }
    function letGo(b) { b.overlay.seekHeld = b.overlay.seekPreview; b.overlay.seekPreview = -1 }
    function test_pictureStaysAMomentAfterLettingGo() {
        const b = make(50)
        b.picture.stay = 300
        seekTo(b, 400)
        tryCompare(seekFrames, "wants", ["/a.mkv 400"])
        seekFrames.source = "image://seek/1"
        letGo(b)
        wait(150)
        verify(b.pictureShown)
        b.picture.keep()
        wait(200)
        verify(b.pictureShown, "a press in between")
        tryVerify(() => !b.pictureShown)
        compare(seekFrames.wants.length, 1)
        b.picture.keep()
        verify(!b.pictureShown, "too late")
    }
    function test_seekingOnKeepsThePicture() {
        const b = make(50)
        b.picture.stay = 300
        seekTo(b, 400)
        tryCompare(seekFrames, "wants", ["/a.mkv 400"])
        seekFrames.source = "image://seek/1"
        letGo(b)
        b.overlay.mpv.position = 400
        seekTo(b, 390)
        compare(seekFrames.wants[1], "/a.mkv 390")
        compare(seekFrames.source, "image://seek/1")
        wait(400)
        verify(b.pictureShown)
    }
    function test_theFilmMovesOnWhileSeeking() {
        const b = make(50)
        seekTo(b, 215)
        wait(100)
        b.overlay.mpv.position = 90
        seekTo(b, 216)
        compare(seekFrames.wants.length, 0, "counts from where the seek began")
    }
    function test_nextSeekStartsClean() {
        const b = make(50)
        seekTo(b, 400)
        tryCompare(seekFrames, "wants", ["/a.mkv 400"])
        seekFrames.source = "image://seek/1"
        b.overlay.seekPreview = -1
        compare(seekFrames.source, "image://seek/1", "still there while it fades")
        b.overlay.mpv.position = 400
        seekTo(b, 410)
        compare(seekFrames.source, "")
        wait(100)
        verify(!b.pictureShown)
        compare(seekFrames.wants.length, 1)
    }
    function test_pictureIsFromTheRightPart() {
        const b = make(50)
        seekTo(b, 3700)
        tryCompare(seekFrames, "wants", ["/b.mkv 100"])
    }
    function test_pictureStaysInside_data() { return [{ tag: "start", at: 0 }, { tag: "middle", at: 3700 }, { tag: "end", at: 7322 }] }
    function test_pictureStaysInside(row) {
        const b = make(50)
        b.overlay.mpv.position = row.at > 3000 ? 0 : 3000
        seekTo(b, row.at)
        tryVerify(() => seekFrames.wants.length === 1)
        seekFrames.source = "image://seek/1"
        const p = b.picture.mapToItem(b, 0, 0)
        verify(p.x >= 0 && p.x + b.picture.width <= b.width, p.x)
        verify(b.picture.width > 200)
        fuzzyCompare(b.picture.width / b.picture.height, 16 / 9, 0.03)
        verify(p.y + b.picture.height <= b.timeBubble.mapToItem(b, 0, 0).y, "above the time")
    }
    function test_noPictureWithoutAFile() {
        const b = make(50)
        b.overlay.film = ""
        seekTo(b, 2000)
        wait(150)
        compare(seekFrames.wants.length, 0)
    }
    function test_noPictureOnHover() {
        const b = make(50)
        app.hoverAll = true
        wait(150)
        app.hoverAll = false
        compare(seekFrames.wants.length, 0)
    }
}
