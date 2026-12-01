import QtQuick
import QtTest
import KinazalaUnderTest

// The artwork screen against a stand-in library: the "Use default" button.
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
    // Previews keep arriving after the screen is left.
    function test_lateAfterClose() {
        failOnWarning(/./)
        open(false)
        page.destroy()
        wait(50)
        library.artworkPreviewReady("p0", "file:///nowhere.jpg")
    }
}
