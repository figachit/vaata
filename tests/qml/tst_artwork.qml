import QtQuick
import QtTest
import AppUnderTest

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

    function noneChosen(kind) { return library.calls.indexOf("setArtwork movie 5 " + kind + " ") >= 0 }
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
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Right)
        compare(covers().currentIndex, 1)
        keyClick(Qt.Key_Left)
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
        compare(covers().count, 2)
        compare(app.lastToast, "Couldn't load artwork. No connection")
        verify(!findText(page, "No connection"))
        keyClick(Qt.Key_Return)
        verify(noneChosen("poster"), library.calls.join(", "))
    }
    function test_noneWhenNothingFound() {
        opened()
        library.artworkOptionsReady({ posters: [], backdrops: images(3, "b"), currentPoster: "", currentBackdrop: "" })
        compare(covers().count, 2)
        verify(!findText(page, "No covers found."))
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
    function test_inUseAgainDoesNothing() {
        library.custom = false
        page = createTemporaryObject(pageComp, tc)
        page.forceActiveFocus()
        library.artworkOptionsReady({ posters: images(3, "p"), backdrops: [], currentPoster: "/p1.jpg", currentBackdrop: "" })
        tryVerify(function() { return page.loaded && page.coversFocused })
        wait(50)
        library.calls = []
        covers().currentIndex = 3
        keyClick(Qt.Key_Return)
        compare(library.calls.length, 0, library.calls.join(", "))
        verify(!page.defaultButton.visible)
    }
    function test_choosingShowsIt() {
        open(false)
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Return)
        verify(library.calls.indexOf("setArtwork movie 5 poster /p0.jpg") >= 0, library.calls.join(", "))
        verify(page.defaultButton.visible)
    }
    function test_filesOfYourOwn() {
        opened()
        library.artworkOptionsReady({ posters: images(2, "p"), backdrops: [], folder: "/films/Heat",
                                      ownPoster: { path: "/data/mine.jpg", url: "", width: 1000, height: 1500 },
                                      folderPoster: { path: "/films/Heat/poster.jpg", url: "", width: 600, height: 900 },
                                      currentPoster: "/films/Heat/poster.jpg", currentBackdrop: "" })
        compare(covers().count, 6)
        verify(findText(page, "Your file"))
        verify(findText(page, "1000 × 1500"))
        verify(findText(page, "From folder · "))
        verify(findText(page, "In use"))
        verify(findText(page, "2000 × 3000"))
        verify(!findText(page, "TMDB"))
        page.forceActiveFocus()
        keyClick(Qt.Key_PageUp)
        covers().currentIndex = 2
        keyClick(Qt.Key_Return)
        verify(library.calls.indexOf("useArtworkFile movie 5 poster /data/mine.jpg") >= 0, library.calls.join(", "))
        verify(page.defaultButton.visible)
    }
    Component { id: stillComp; ArtworkPicker { width: tc.width; height: tc.height; type: "still"; itemId: 7; title: "S01E01" } }
    function test_episodeStills() {
        page = createTemporaryObject(stillComp, tc)
        page.forceActiveFocus()
        library.artworkOptionsReady({ posters: [], backdrops: images(2, "b"), folder: "/tv/Sev", currentPoster: "", currentBackdrop: "" })
        tryVerify(function() { return page.loaded })
        verify(!page.coversFocused)
        verify(findText(page, "Stills"))
        verify(!findText(page, "Covers"))
        keyClick(Qt.Key_Left)
        keyClick(Qt.Key_Left)
        keyClick(Qt.Key_Left)
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Return)
        compare(app.pickerTitle, "Choose a still")
        library.artworkOptionsReady({ error: "Offline", folderBackdrop: { path: "/tv/Sev/e1-thumb.jpg", url: "", width: 1280, height: 720 },
                                      currentBackdrop: "/tv/Sev/e1-thumb.jpg" })
        verify(findText(page, "From folder · "))
        verify(findText(page, "In use"))
        library.artworkImported("fanart", "")
        compare(app.lastToast, "Still changed")
    }
    function test_chooseAFile() {
        opened()
        library.artworkOptionsReady({ posters: [], backdrops: [], folder: "/films/Heat", currentPoster: "", currentBackdrop: "" })
        page.forceActiveFocus()
        keyClick(Qt.Key_PageDown)
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Return)
        compare(app.pickerTitle, "Choose a backdrop")
        compare(app.pickerPath, "/films/Heat")
        library.artworkImported("fanart", "")
        compare(app.lastToast, "Backdrop changed")
        verify(page.defaultButton.visible)
        library.artworkImported("fanart", "Couldn't use this picture.")
        compare(app.lastToast, "Couldn't use this picture.")
    }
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
    function at(list, i, dx) { var t = list.itemAtIndex(i); return t.mapToItem(tc, dx === undefined ? t.width / 2 : dx, t.height / 2) }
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

    function arrive() {
        for (var i = 0; i < 20; ++i) {
            library.artworkPreviewReady("p" + i, Qt.resolvedUrl("goldens/button.png"))
            library.artworkPreviewReady("b" + i, Qt.resolvedUrl("goldens/checkbox.png"))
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
