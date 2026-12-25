import QtQuick
import QtTest
import AppUnderTest

// A cover with no picture of its own asks for a frame of the video: frames are taken only for what is shown.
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
    // A picture set to None by the user: the plain placeholder, no blurred stand-in from the other pictures.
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
        verify(!other.chosenNone)   // only the backdrop is None: the cover still borrows it
        compare(other.softArt.length, 2)
    }
    function test_takenAlreadyAsksForNothing() {
        createTemporaryObject(cardComp, tc, { card: { type: "movie", id: 5, title: "Party", framePending: false, frameItem: 5 } })
        compare(library.calls, [])
    }

    // A watched title is dimmed. Another title in the same cover (a tab switch reuses covers) is dimmed or not at once;
    // only focus and hover fade it, as they are what the user just did.
    function test_newTitleDimsAtOnce() {
        const c = createTemporaryObject(cardComp, tc, { card: { type: "movie", id: 1, title: "Heat", watched: true } })
        const dim = findChild(c, "dim")
        tryCompare(dim, "opacity", 0.65)
        c.card = { type: "movie", id: 2, title: "Alien", watched: false }
        compare(dim.opacity, 0)
        c.card = { type: "movie", id: 3, title: "Fargo", watched: true }
        compare(dim.opacity, 0.65)
    }
    function test_focusFades() {
        const c = createTemporaryObject(cardComp, tc, { card: { type: "movie", id: 1, title: "Heat", watched: true } })
        const dim = findChild(c, "dim")
        tryCompare(dim, "opacity", 0.65)
        c.focused = true
        verify(dim.opacity > 0)
        tryCompare(dim, "opacity", 0)
    }

    // Compiled and plain QML turn a fractional size into pixels differently (round or cut), so a picture asked for at
    // 172.5 was not the one the keeper held: covers ask for whole pixels.
    function test_decodeWidthIsWhole() {
        const c = createTemporaryObject(cardComp, tc, { card: { type: "movie", id: 1, title: "Heat" }, artWidth: 150 })
        verify(Number.isInteger(c.artSourceWidth), String(c.artSourceWidth))
    }
}
