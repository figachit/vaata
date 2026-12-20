import QtQuick
import QtTest
import KinazalaUnderTest

// The artwork screen against a stand-in library: the "Use default" button, and rows that the mouse never moves.
TestCase {
    id: tc
    name: "Artwork"
    width: 1280
    height: 800
    visible: true
    when: windowShown

    Component { id: pageComp; ArtworkPicker { width: tc.width; height: tc.height; type: "movie"; itemId: 5; title: "Heat" } }
    property var page: null

    function images(n, kind) {
        var list = []
        for (var i = 0; i < n; ++i)
            list.push({ path: "/" + kind + i + ".jpg", thumb: kind + i, lang: "en", width: 2000, height: 3000 })
        return list
    }
    // The page with TMDB's answer in: `custom` is whether artwork was picked by hand.
    function open(custom) {
        library.custom = custom === true
        page = createTemporaryObject(pageComp, tc)
        page.forceActiveFocus()
        library.artworkOptionsReady({ posters: images(20, "p"), backdrops: images(20, "b"), currentPoster: "", currentBackdrop: "" })
        tryVerify(function() { return page.loaded && page.coversFocused })
        wait(50)
        library.calls = []
    }
    function init() {
        keyInjector.mouseActive = false
        app.hoverAll = true
        app.hintsShown = false
    }

    // "None" needs nothing from TMDB: it is the first tile of each row while the list loads, when it fails and when
    // TMDB has nothing, and A takes it.
    function noneChosen(kind) { return library.calls.indexOf("setArtwork movie 5 " + kind + " ") >= 0 }
    // A visible text item showing exactly this.
    function findText(item, text) {
        for (var i = 0; i < item.children.length; ++i) {
            var c = item.children[i]
            if (c.visible && c.text === text) return c
            if (c.visible && findText(c, text)) return true
        }
        return null
    }
    function opened() {
        page = createTemporaryObject(pageComp, tc)
        page.forceActiveFocus()
        tryVerify(function() { return page.coversFocused })
        library.calls = []
    }
    function test_noneWhileLoading() {
        opened()
        verify(page.waiting)
        keyClick(Qt.Key_Right)   // the placeholders are not tiles to pick
        compare(covers().currentIndex, 0)
        keyClick(Qt.Key_Return)
        verify(noneChosen("poster"), library.calls.join(", "))
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        verify(noneChosen("fanart"), library.calls.join(", "))
    }
    function test_noneWhenLoadingFailed() {
        opened()
        app.lastToast = ""
        library.artworkOptionsReady({ error: "No connection" })
        compare(covers().count, 1)
        // Said once, as an event; the rows keep only None, with nothing beside it.
        compare(app.lastToast, "Couldn't load artwork. No connection")
        verify(!findText(page, "No connection"))
        keyClick(Qt.Key_Return)
        verify(noneChosen("poster"), library.calls.join(", "))
    }
    function test_noneWhenNothingFound() {
        opened()
        library.artworkOptionsReady({ posters: [], backdrops: images(3, "b"), currentPoster: "", currentBackdrop: "" })
        compare(covers().count, 1)
        verify(!findText(page, "No covers found."))   // the heading's count, 0, says it
        page.forceActiveFocus()
        keyClick(Qt.Key_PageUp)
        keyClick(Qt.Key_Return)
        verify(noneChosen("poster"), library.calls.join(", "))
    }

    function test_buttonOnlyWhenCustom() {
        open(false)
        verify(!page.defaultButton.visible)
        page.destroy()
        open(true)
        verify(page.defaultButton.visible)
        compare(page.defaultButton.text, "Use default")
    }
    function test_buttonResets() {
        open(true)
        mouseClick(page.defaultButton)
        verify(library.calls.indexOf("resetArtwork movie 5") >= 0)
        verify(!page.defaultButton.visible)
        verify(page.coversFocused)
    }
    function test_upFromCoversReachesIt() {
        open(true)
        keyClick(Qt.Key_Up)
        verify(page.defaultButton.activeFocus)
        keyClick(Qt.Key_Down)
        verify(page.coversFocused)
    }
    function test_upStaysWhenHidden() {
        open(false)
        keyClick(Qt.Key_Up)
        verify(page.coversFocused)
    }
    function test_choosingShowsIt() {
        open(false)
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Return)
        verify(library.calls.indexOf("setArtwork movie 5 poster /p0.jpg") >= 0, library.calls.join(", "))
        verify(page.defaultButton.visible)
    }
    // The covers row's list (the first sideways list on the page).
    function covers(item) {
        var all = item || page
        for (var i = 0; i < all.children.length; ++i) {
            var c = all.children[i]
            if (c.contentX !== undefined && c.orientation === ListView.Horizontal) return c
            var d = covers(c)
            if (d) return d
        }
        return null
    }
    // The middle of tile `i` of `list` in the window, `dx` from its left edge.
    function at(list, i, dx) { var t = list.itemAtIndex(i); return t.mapToItem(tc, dx === undefined ? t.width / 2 : dx, t.height / 2) }
    // The first tile cut off by the right edge.
    function cutTile(list) {
        for (var i = 0; i < list.count; ++i) {
            var t = list.itemAtIndex(i)
            if (t && at(list, i, 0).x < tc.width - 20 && at(list, i, t.width).x > tc.width) return i
        }
        return -1
    }
    function openForMouse() {
        open(false)
        keyInjector.mouseActive = true
        return covers()
    }

    function test_clickDoesNotScroll() {
        var list = openForMouse()
        var i = cutTile(list)
        verify(i > 0)
        var x = list.contentX, p = at(list, i, 5)
        mouseClick(tc, p.x, p.y)
        wait(400)
        compare(list.contentX, x)
        compare(list.currentIndex, i, "the click still picks the tile")
    }
    function test_hoverDoesNotScroll() {
        var list = openForMouse()
        var x = list.contentX, p = at(list, cutTile(list), 5)
        mouseMove(tc, p.x, p.y)
        wait(400)
        compare(list.contentX, x)
    }
    function test_scrollStays() {
        var list = openForMouse()
        list.contentX = 900
        wait(100)
        var i = list.indexAt(list.contentX + 500, list.height / 2)
        var p = at(list, i)
        mouseClick(tc, p.x, p.y)
        wait(400)
        compare(list.contentX, 900)
    }
    function test_flickStays() {
        var list = openForMouse()
        list.flick(-2000, 0)
        tryVerify(function() { return !list.moving }, 5000)
        var x = list.contentX
        verify(x > 100)
        wait(400)
        compare(list.contentX, x)
    }
    function test_keysKeepSelectionInView() {
        var list = openForMouse()
        list.contentX = 900
        wait(50)
        keyInjector.mouseActive = false
        for (var i = 0; i < 12; ++i) keyClick(Qt.Key_Right)
        wait(600)
        var t = list.currentItem
        verify(t.x - list.contentX >= 0 && t.x + t.width - list.contentX <= list.width, "x " + (t.x - list.contentX))
    }

    // The placeholders' shimmer redraws the window every frame: only while something is still loading.
    function arrive() {
        for (var i = 0; i < 20; ++i) {
            library.artworkPreviewReady("p" + i, "file:///nowhere/p.jpg")
            library.artworkPreviewReady("b" + i, "file:///nowhere/b.jpg")
        }
    }
    function test_shimmerRunsWhilePending() {
        open(false)
        var phase = page.shimmerPhase
        wait(300)
        verify(page.shimmerPhase !== phase)
    }
    function test_idlePageStopsAnimating() {
        open(false)
        arrive()
        tryCompare(page, "shimmering", 0)
        wait(50)
        var phase = page.shimmerPhase
        wait(300)
        compare(page.shimmerPhase, phase)
    }

    // Previews keep arriving after the screen is left.
    function test_lateAfterClose() {
        failOnWarning(/./)
        open(false)
        page.destroy()
        wait(50)
        library.artworkPreviewReady("p0", "file:///nowhere.jpg")
    }
}
