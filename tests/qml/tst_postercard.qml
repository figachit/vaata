import QtQuick
import QtTest
import AppUnderTest

TestCase {
    id: tc
    name: "PosterCard"
    width: 400
    height: 400
    visible: true
    when: windowShown

    Component { id: cardComp; PosterCard { } }

    function init() { library.calls = [] }

    function test_noPictureAsksForAFrame() {
        const c = createTemporaryObject(cardComp, tc, { card: { type: "movie", id: 5, title: "Party", framePending: true, frameItem: 5 } })
        verify(c)
        compare(library.calls, ["requestFrame 5"])
    }
    function test_aPosterAsksForNothing() {
        ignoreWarning(/Invalid image provider: image:\/\/art/)   // the app's own, not here
        createTemporaryObject(cardComp, tc, { card: { type: "movie", id: 5, title: "Heat", poster: "image://art/items/5/poster/w342/p.jpg",
                                                      framePending: true, frameItem: 5 } })
        compare(library.calls, [])
    }
    function test_episodeWithoutStillAsksInARow() {
        createTemporaryObject(cardComp, tc, { landscape: true, card: { type: "episode", id: 8, title: "Dark", fanart: Qt.resolvedUrl("goldens/button.png"),
                                                                       framePending: true, frameItem: 8 } })
        compare(library.calls, ["requestFrame 8"])
    }
    function labels(card) {
        const c = createTemporaryObject(cardComp, tc, { landscape: true, card: Object.assign({ type: "version", id: 5, title: "Heat" }, card) })
        return [c.line1, c.line2]
    }
    function test_versionSaysWhatItIs() {
        compare(labels({ code: "4K HDR", quality: "4K HDR", runtime: "2h 51m", bytes: 54 * 1073741824, drive: "SanDisk" }),
                ["4K HDR · 54.0 GB", "2h 51m"])
        compare(labels({ code: "1080p · Extended", quality: "1080p", edition: "Extended", runtime: "2h 31m", bytes: 14 * 1073741824 }),
                ["1080p · 14.0 GB", "2h 31m · Extended"])
        compare(labels({ code: "1080p · Extended", quality: "1080p", edition: "Extended" }), ["1080p", "Extended"])
        compare(labels({ code: "some file", bytes: 1048576 }), ["some file · 1 MB", ""])
        compare(labels({ code: "Extended", edition: "Extended", runtime: "2h" }), ["Extended", "2h · Extended"])
    }
    function test_versionAsksForItsFrame() {
        createTemporaryObject(cardComp, tc, { landscape: true, card: { type: "version", id: 8, title: "Heat", code: "4K", framePending: true, frameItem: 8 } })
        compare(library.calls, ["requestFrame 8"])
    }

    function test_waitsForItsFrame() {
        const other = Qt.resolvedUrl("goldens/button.png"), frame = String(Qt.resolvedUrl("goldens/keycap.png"))
        const data = { type: "version", id: 8, title: "Heat", code: "4K", fanart: other, poster: other, framePending: true, frameItem: 8 }
        const c = createTemporaryObject(cardComp, tc, { landscape: true, waitForFrame: true, card: data })
        compare(c.art, "")
        compare(c.softArt, [])
        verify(c.shimmering)
        library.frameTaken(9, frame)
        compare(c.art, "")
        library.frameTaken(8, frame)
        compare(c.art, frame)
        tryCompare(c, "shimmering", false)
        c.card = Object.assign({}, data, { still: frame, framePending: false })
        compare(c.art, frame)
        verify(!c.shimmering)
    }
    function test_noFrameToWaitFor() {
        const other = Qt.resolvedUrl("goldens/button.png")
        const data = { type: "version", id: 8, title: "Heat", code: "4K", fanart: other, framePending: true, frameItem: 8 }
        const c = createTemporaryObject(cardComp, tc, { landscape: true, waitForFrame: true, card: data })
        verify(c.shimmering)
        library.frameTaken(8, "")
        compare(String(c.art), String(other))
        c.card = Object.assign({}, data, { framePending: false })
        compare(String(c.art), String(other))
        tryCompare(c, "shimmering", false)
    }

    function test_chosenNoneHasNoStandIn() {
        const cover = createTemporaryObject(cardComp, tc, { card: { type: "movie", id: 5, title: "Heat", none: 1,
                                                                    fanart: Qt.resolvedUrl("goldens/button.png") } })
        verify(cover.chosenNone)
        compare(cover.softArt, [])
        const still = createTemporaryObject(cardComp, tc, { landscape: true, card: { type: "episode", id: 8, title: "Dark", none: 4,
                                                                                     fanart: Qt.resolvedUrl("goldens/button.png") } })
        compare(still.art, "")
        compare(still.softArt, [])
        const other = createTemporaryObject(cardComp, tc, { card: { type: "movie", id: 6, title: "Up", none: 2,
                                                                    fanart: Qt.resolvedUrl("goldens/button.png") } })
        verify(!other.chosenNone)
        compare(other.softArt.length, 2)
    }
    function test_takenAlreadyAsksForNothing() {
        createTemporaryObject(cardComp, tc, { card: { type: "movie", id: 5, title: "Party", framePending: false, frameItem: 5 } })
        compare(library.calls, [])
    }

    function test_newTitleDimsAtOnce() {
        const c = createTemporaryObject(cardComp, tc, { card: { type: "movie", id: 1, title: "Heat", watched: true } })
        const dim = findChild(c, "dim")
        tryCompare(dim, "opacity", 0.65)
        c.card = { type: "movie", id: 2, title: "Alien", watched: false }
        compare(dim.opacity, 0)
        c.card = { type: "movie", id: 3, title: "Fargo", watched: true }
        compare(dim.opacity, 0.65)
    }
    function test_focusMarksANewTitleSeenOnce() {
        const c = createTemporaryObject(cardComp, tc, { showNew: true, card: { type: "show", id: 4, title: "Lost", isNew: true } })
        compare(library.calls, [])
        c.focused = true
        c.focused = false
        c.focused = true
        compare(library.calls, ["markSeen show 4"])
    }
    function test_focusFades() {
        const c = createTemporaryObject(cardComp, tc, { card: { type: "movie", id: 1, title: "Heat", watched: true } })
        const dim = findChild(c, "dim")
        tryCompare(dim, "opacity", 0.65)
        c.focused = true
        verify(dim.opacity > 0)
        tryCompare(dim, "opacity", 0)
    }

    function test_decodeWidthIsWhole() {
        const c = createTemporaryObject(cardComp, tc, { card: { type: "movie", id: 1, title: "Heat" }, artWidth: 150 })
        verify(Number.isInteger(c.artSourceWidth), String(c.artSourceWidth))
    }
}
