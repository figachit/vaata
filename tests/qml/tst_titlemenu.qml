import QtQuick
import QtTest
import AppUnderTest

// What More... offers on a title: Refresh info for a matched title while TMDB works.
TestCase {
    name: "TitleMenu"
    width: 200
    height: 200
    visible: true
    when: windowShown

    TitleActions { id: actions }

    function init() {
        library.calls = []
        library.answers = {}
        app.backs = 0
        library.tmdbKeyStatus = "valid"
    }
    function texts(d) { return actions.moreItems("movie", 7, d).map(function(c) { return c.text }) }

    function test_refreshForMatched() {
        verify(texts({ title: "Heat", matched: true }).indexOf("Refresh info") >= 0)
        verify(texts({ title: "Heat", matched: false }).indexOf("Refresh info") < 0)
    }
    function test_noRefreshWithoutWorkingKey() {
        library.tmdbKeyStatus = "offline"
        verify(texts({ title: "Heat", matched: true }).indexOf("Refresh info") < 0)
    }
    // --- A movie in several versions ---
    readonly property var uhd: ({ id: 9, type: "version", code: "4K HDR", quality: "4K HDR", title: "Heat", bytes: 2 * 1073741824, drive: "SanDisk" })
    readonly property var hd: ({ id: 7, type: "version", code: "1080p · Extended", quality: "1080p", edition: "Extended", title: "Heat", bytes: 1073741824, drive: "" })
    function choices() { return app.confirmChoices.map(function(c) { return c.text }) }
    function pick(text) {
        const c = app.confirmChoices.find(function(x) { return x.text === text })
        verify(c, text + " in " + choices())
        if (c.action) c.action()
    }
    function setLibrary(versions, away) {
        const answers = {}
        answers["removal movie 7"] = { paths: ["/a", "/b"], files: 2, bytes: 3 * 1073741824, versions: versions.length, away: away || 0, choices: versions.length > 1 ? versions : [] }
        answers["removal version 9"] = { paths: ["/b"], files: 1, bytes: 2 * 1073741824, versions: 1, away: 0 }
        library.answers = answers
    }

    function test_versionMenu() {
        actions.versionMenu(uhd)
        compare(app.confirmTitle, "4K HDR")
        compare(app.confirmMessage, "Heat")
        compare(choices(), ["Play", "File info…", "Identify…", "Hide this version", "Remove this version…"])
        const answers = {}
        answers["play item 9"] = { position: 2530 }
        library.answers = answers
        actions.versionMenu(uhd)
        compare(choices().slice(0, 3), ["Resume 42:10", "Start over", "File info…"])
        pick("Hide this version")
        compare(library.calls, ["setHidden version 9 true"])
    }
    // Hidden titles shows a hidden version with a cover of its own; its menu is the version's.
    function test_hiddenVersion() {
        actions.titleMenu({ type: "movie", id: 9, title: "Heat", code: "4K HDR", version: true, hidden: true })
        compare(app.confirmTitle, "4K HDR")
        pick("Unhide this version")
        compare(library.calls, ["setHidden version 9 false"])
    }
    function test_removeOneVersion() {
        setLibrary([uhd, hd])
        actions.versionMenu(uhd)
        pick("Remove this version…")
        compare(app.confirmTitle, "Remove the 4K HDR version?")
        compare(choices(), ["Remove", "Delete the file…", "Cancel"])
        pick("Remove")
        compare(library.calls, ["removeTitle version 9 false "])
        pick("Delete the file…")
        compare(app.confirmTitle, "Delete the 4K HDR version for good?")
        pick("Hold to delete")
        compare(library.calls[1], "removeTitle version 9 true /b")
        compare(app.backs, 0)   // the page has another version to show
    }
    // From Home: deleting asks which.
    function test_deleteAsksWhich() {
        setLibrary([uhd, hd], 1)
        actions.removeMenu("movie", 7, "Heat")
        compare(choices(), ["Remove", "Delete files…", "Cancel"])
        verify(app.confirmMessage.indexOf("All 2 versions") === 0, app.confirmMessage)
        pick("Delete files…")
        compare(app.confirmTitle, "Delete which version?")
        compare(choices(), ["4K HDR · 2.0 GB · SanDisk", "1080p · 1.0 GB · Internal · Extended", "All 2 versions · 3.0 GB", "Cancel"])
        pick("4K HDR · 2.0 GB · SanDisk")
        compare(app.confirmTitle, "Delete the 4K HDR version for good?")
        pick("Hold to delete")
        compare(library.calls, ["removeTitle version 9 true /b"])
        compare(app.backs, 0)

        actions.removeMenu("movie", 7, "Heat")
        pick("Delete files…")
        pick("All 2 versions · 3.0 GB")
        compare(app.confirmTitle, "Delete “Heat” for good?")
        verify(app.confirmMessage.indexOf("1 version is on a drive that isn't connected. It stays.") > 0, app.confirmMessage)
        pick("Hold to delete")
        compare(library.calls[1], "removeTitle movie 7 true /a,/b")
        compare(app.backs, 1)
    }
    function test_hiddenVersionSaysSoInTheList() {
        setLibrary([uhd, Object.assign({ hidden: true }, hd)])
        actions.removeMenu("movie", 7, "Heat")
        pick("Delete files…")
        compare(choices()[1], "1080p · 1.0 GB · Internal · Hidden · Extended")
    }
    // Every file is on a drive that isn't connected.
    function test_nothingToDelete() {
        const answers = {}
        answers["removal movie 7"] = { paths: [], files: 0, bytes: 0, versions: 0, away: 2, choices: [] }
        library.answers = answers
        actions.removeMenu("movie", 7, "Heat")
        compare(choices(), ["Remove", "Cancel"])
    }
    function test_linkedVersionCantBeDeletedAlone() {
        const answers = {}
        answers["removal version 9"] = { paths: ["/b"], files: 1, bytes: 1, versions: 1, away: 0, linked: true }
        library.answers = answers
        actions.deleteMenu("version", 9, "4K HDR")
        compare(choices(), ["Close"])
        compare(library.calls, [])
    }
    function test_oneVersionIsAsBefore() {
        setLibrary([hd])
        actions.removeMenu("movie", 7, "Heat")
        compare(choices(), ["Remove", "Delete the files…", "Cancel"])
        verify(app.confirmMessage.indexOf("version") < 0)
        pick("Delete the files…")
        compare(app.confirmTitle, "Delete “Heat” for good?")
    }

    function test_refreshAsks() {
        const items = actions.moreItems("movie", 7, { title: "Heat", matched: true })
        items.find(function(c) { return c.text === "Refresh info" }).action()
        compare(library.calls, ["refreshTitle movie 7"])
    }
}
