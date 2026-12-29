import QtQuick
import QtTest
import AppUnderTest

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
        app.opened = []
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
        compare(library.calls, ["removeTitle version 9"])
        pick("Delete the file…")
        compare(app.confirmTitle, "Delete the 4K HDR version for good?")
        pick("Hold to delete")
        compare(library.calls[1], "deleteTitle version 9 /b")
        compare(app.backs, 0)
    }
    function test_deletingFilesNeedsAHold() {
        setLibrary([hd])
        for (const what of [["movie", 7], ["version", 9]]) {
            actions.deleteMenu(what[0], what[1], "Heat")
            verify(app.confirmChoices.filter(function(c) { return c.action }).every(function(c) { return c.hold === true }), what[0])
        }
    }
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
        compare(library.calls, ["deleteTitle version 9 /b"])
        compare(app.backs, 0)

        actions.removeMenu("movie", 7, "Heat")
        pick("Delete files…")
        pick("All 2 versions · 3.0 GB")
        compare(app.confirmTitle, "Delete “Heat” for good?")
        verify(app.confirmMessage.indexOf("1 version is on a drive that isn't connected. It stays.") > 0, app.confirmMessage)
        pick("Hold to delete")
        compare(library.calls[1], "deleteTitle movie 7 /a,/b")
        library.titleDeleted("version", 9, true)
        compare(app.backs, 0)
        library.titleDeleted("movie", 7, true)
        compare(app.backs, 1)
    }
    function startDelete() {
        setLibrary([hd])
        app.confirmClosed = ""
        actions.deleteMenu("movie", 7, "Heat")
        pick("Hold to delete")
        verify(app.confirmOptions.stays)
    }
    function test_quickDeleteShowsNoProgress() {
        startDelete()
        library.titleDeleted("movie", 7, true)
        compare([app.confirmClosed, app.lastToast, app.backs], ["Delete “Heat” for good?", "“Heat” deleted", 1])
        wait(450)
        compare(app.confirmTitle, "Delete “Heat” for good?")
    }
    function test_slowDeleteShowsHowFar() {
        startDelete()
        tryCompare(app, "confirmTitle", "Deleting “Heat”")
        compare(choices(), ["Hide"])
        library.deleteProgress("movie", 8, 5, 9)
        library.deleteProgress("movie", 7, 1, 2)
        compare(app.confirmOptions.progress(), { value: 0.5, text: "1 of 2 files" })
        library.deleteProgress("movie", 7, 1, 1)
        compare(app.confirmOptions.progress(), { value: -1, text: "1 file" })
        library.titleDeleted("movie", 7, true)
        compare([app.confirmClosed, app.lastToast, app.backs], ["Deleting “Heat”", "“Heat” deleted", 1])
    }
    function test_hiddenDeleteLeavesThePageAtOnce() {
        startDelete()
        tryCompare(app, "confirmTitle", "Deleting “Heat”")
        pick("Hide")
        compare([library.calls[1], app.backs], ["hideWhileDeleting movie 7", 1])
        library.titleDeleted("movie", 7, true)
        compare([app.confirmClosed, app.lastToast, app.backs], ["", "“Heat” deleted", 1])
    }
    function test_failedDeleteStays() {
        startDelete()
        library.titleDeleted("movie", 7, false)
        compare([app.confirmClosed, app.backs], ["Delete “Heat” for good?", 0])
        verify(app.lastToast.startsWith("Couldn't delete some files of “Heat”"), app.lastToast)
    }
    function test_hiddenVersionSaysSoInTheList() {
        setLibrary([uhd, Object.assign({ hidden: true }, hd)])
        actions.removeMenu("movie", 7, "Heat")
        pick("Delete files…")
        compare(choices()[1], "1080p · 1.0 GB · Internal · Hidden · Extended")
    }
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

    readonly property var episode: ({ id: 5, type: "episode", code: "S1 E2", episodeTitle: "Lies", title: "Dark", watched: false, episodeFavorite: false })
    function test_episodeMenu() {
        actions.episodeMenu(episode)
        compare([app.confirmTitle, app.confirmMessage], ["S1 E2 · Lies", "Dark"])
        compare(choices(), ["Play", "Mark watched", "File info…", "Change artwork…", "Add to favorites"])
        for (const c of ["Play", "Mark watched", "Change artwork…", "Add to favorites"]) pick(c)
        compare(library.calls, ["setWatched episode 5 true", "toggleEpisodeFavorite 5"])
        compare(app.opened, ["player 5 0", "artwork still 5 S1 E2 · Lies"])
    }
    function test_episodeMenuTurnsThingsOff() {
        library.answers = { "play item 5": { position: 90 } }
        actions.episodeMenu(Object.assign({}, episode, { watched: true, episodeFavorite: true }))
        compare(choices(), ["Resume 1:30", "Start over", "Mark unwatched", "File info…", "Change artwork…", "Remove from favorites"])
        for (const c of ["Resume 1:30", "Start over", "Mark unwatched"]) pick(c)
        compare(library.calls, ["setWatched episode 5 false"])
        compare(app.opened, ["player 5 90", "player 5 0"])
    }
    function test_partMenuHasNoArtwork() {
        actions.episodeMenu(Object.assign({}, episode, { type: "part" }))
        compare(choices(), ["Play", "Mark watched", "File info…"])
    }
    function test_titleMenuOfAMovie() {
        library.answers = { "details movie 7": { id: 7, title: "Heat", year: 1995, playId: 7, watched: true, favorite: true, matched: false } }
        actions.titleMenu({ type: "movie", id: 7 })
        for (const c of ["Play", "Mark unwatched", "Remove from favorites", "Identify…"]) pick(c)
        compare(library.calls, ["setWatched movie 7 false", "toggleFavorite movie 7"])
        compare(app.opened, ["player 7 0", "identify movie 7 Heat 1995"])
    }
    function test_titleMenuOfAnEpisodeIsItsShow() {
        library.answers = { "details show 3": { id: 3, title: "Dark", playId: 8, matched: true }, "play item 5": { position: 90 } }
        actions.titleMenu({ type: "episode", id: 5, showId: 3, code: "S1 E2" })
        for (const c of ["Resume S1 E2", "Mark watched"]) pick(c)
        compare(app.opened, ["player 5 90"])
        compare(library.calls, ["setWatched show 3 true"])
    }
    function test_fileInfoIsOfTheLastFileAsked() {
        library.answers = { "play item 5": { kind: "episode", code: "S1 E2", episodeTitle: "Lies" }, "play item 9": { kind: "movie", title: "Heat" } }
        actions.showFileInfo(5)
        actions.showFileInfo(9)
        compare(library.calls, ["requestFileInfo 5", "requestFileInfo 9"])
        library.fileInfoReady(5, { size: 1 })
        compare(app.opened, ["loading S1 E2 · Lies", "loading Heat"])
        library.fileInfoReady(9, { size: 2 })
        compare(app.opened[2], "info Heat 2")
        library.fileInfoReady(9, { size: 2 })
        compare(app.opened.length, 3)
    }
}
