import QtQuick
import QtTest
import AppUnderTest

TestCase {
    id: tc
    name: "ArtKeeper"
    width: 200
    height: 200
    visible: true
    when: windowShown

    readonly property url src: Qt.resolvedUrl("goldens/button.png")
    Item { id: holder }
    Component { id: imgComp; Image { property real w; property bool counted: false; asynchronous: true; sourceSize.width: w; fillMode: Image.PreserveAspectCrop } }

    function init() { ArtKeeper.holder = holder; ArtKeeper.budget = 256 * 1024 * 1024; ArtKeeper.clear() }
    function load(w, from) {
        const i = createTemporaryObject(imgComp, tc, { source: from || tc.src, w: w })
        tryCompare(i, "status", Image.Ready)
        return i
    }
    // Pushes it out of Qt's small cache of unused pictures.
    function flush() {
        for (let w = 1200; w < 1240; ++w) load(w).destroy()
        wait(50)
    }
    function showsAtOnce(w, from) {
        const b = imgComp.createObject(tc, { source: from || tc.src, w: w })
        const ready = b.status === Image.Ready
        b.destroy()
        return ready
    }

    function test_anUncachedPictureIsNotKept() {
        const i = load(300)
        i.cache = false
        ArtKeeper.shown(i, 300, -1)
        compare(ArtKeeper.count, 0)
        i.cache = true
        ArtKeeper.shown(i, 300, -1)
        compare(ArtKeeper.count, 1)
    }
    function test_keptShowsAtOnce() {
        load(300).destroy()
        ArtKeeper.keep(src, 300, -1, Image.PreserveAspectCrop)
        wait(50)
        flush()
        verify(showsAtOnce(300))
    }
    function test_keptFromAProviderShowsAtOnce() {
        const from = "image://slow/cover"
        load(310, from).destroy()
        ArtKeeper.keep(from, 310, -1, Image.PreserveAspectCrop)
        wait(50)
        flush()
        verify(showsAtOnce(310, from))
    }
    function test_fractionalWidthShowsAtOnce() {
        load(150 * 1.15).destroy()
        ArtKeeper.keep(src, 150 * 1.15, -1, Image.PreserveAspectCrop)
        wait(50)
        flush()
        verify(showsAtOnce(150 * 1.15))
    }
    function test_notKeptLoadsAgain() {   // the control: without the keeper
        load(301).destroy()
        wait(50)
        flush()
        verify(!showsAtOnce(301))
    }
    function test_budgetLetsTheOldestGo() {
        ArtKeeper.keep(src, 400, -1)
        tryVerify(function() { return ArtKeeper.used > 0 })
        ArtKeeper.budget = ArtKeeper.used + 1   // room for one: the newest stays even when over budget
        ArtKeeper.keep(src, 401, -1)
        tryCompare(ArtKeeper, "count", 1)
        verify(ArtKeeper.has(src, 401, -1))
        verify(!ArtKeeper.has(src, 400, -1))
    }
    function test_keepingAgainMakesItNewest() {
        ArtKeeper.keep(src, 500, -1)
        ArtKeeper.keep(src, 501, -1)
        tryCompare(ArtKeeper, "count", 2)
        tryVerify(function() { return ArtKeeper.used > 0 })
        ArtKeeper.keep(src, 500, -1)
        ArtKeeper.budget = ArtKeeper.used - 1
        ArtKeeper.keep(src, 499, -1)
        tryVerify(function() { return !ArtKeeper.has(src, 501, -1) })
        verify(ArtKeeper.has(src, 500, -1))
    }
}
