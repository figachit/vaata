import QtQuick
import QtTest
import KinazalaUnderTest

// A picture the app has shown stays decoded (ArtKeeper), as a browser keeps its images: shown again, it is there in the
// same frame, with no placeholder. Qt itself keeps only about 2 MB of pictures nothing uses.
TestCase {
    id: tc
    name: "ArtKeeper"
    width: 200
    height: 200
    visible: true
    when: windowShown

    readonly property url src: Qt.resolvedUrl("goldens/button.png")
    Item { id: holder }
    // Asks for a width only, as a cover (RoundedImage) does, given as a real number (a cover's is 172.5 and so on).
    // Cropped, as covers and backdrops are: how a picture fills its box is part of what Qt finds it by.
    Component { id: imgComp; Image { property real w; asynchronous: true; sourceSize.width: w; fillMode: Image.PreserveAspectCrop } }

    function init() { ArtKeeper.holder = holder; ArtKeeper.budget = 256 * 1024 * 1024; ArtKeeper.clear() }
    function load(w, from) {
        const i = createTemporaryObject(imgComp, tc, { source: from || tc.src, w: w })
        tryCompare(i, "status", Image.Ready)
        return i
    }
    // Other pictures pass through Qt's small cache of unused ones, so one nothing holds is gone from it.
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

    function test_keptShowsAtOnce() {
        load(300).destroy()
        ArtKeeper.keep(src, 300, -1, Image.PreserveAspectCrop)
        wait(50)
        flush()
        verify(showsAtOnce(300))
    }
    // The app's TMDB pictures come from an image provider that loads on another thread (image://art).
    function test_keptFromAProviderShowsAtOnce() {
        const from = "image://slow/cover"
        load(310, from).destroy()
        ArtKeeper.keep(from, 310, -1, Image.PreserveAspectCrop)
        wait(50)
        flush()
        verify(showsAtOnce(310, from))
    }
    // The width a cover asks for is rarely whole: the keeper asks for the very same picture.
    function test_fractionalWidthShowsAtOnce() {
        load(150 * 1.15).destroy()
        ArtKeeper.keep(src, 150 * 1.15, -1, Image.PreserveAspectCrop)
        wait(50)
        flush()
        verify(showsAtOnce(150 * 1.15))
    }
    function test_notKeptLoadsAgain() {   // the control: without the keeper the picture is decoded again
        load(301).destroy()
        wait(50)
        flush()
        verify(!showsAtOnce(301))
    }
    function test_budgetLetsTheOldestGo() {
        ArtKeeper.keep(src, 400, -1)
        tryVerify(function() { return ArtKeeper.used > 0 })
        ArtKeeper.budget = ArtKeeper.used + 1   // room for one of these (the newest stays even when it alone is over)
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
        ArtKeeper.keep(src, 500, -1)   // used again: 501 is now the oldest
        ArtKeeper.budget = ArtKeeper.used - 1
        ArtKeeper.keep(src, 499, -1)   // a little smaller: 501 going is enough
        tryVerify(function() { return !ArtKeeper.has(src, 501, -1) })
        verify(ArtKeeper.has(src, 500, -1))
    }
}
