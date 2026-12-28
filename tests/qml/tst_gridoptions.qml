import QtQuick
import QtTest
import AppUnderTest

TestCase {
    id: tc
    name: "GridOptions"
    width: 900
    height: 700
    visible: true
    when: windowShown

    Button { id: opener; text: "Open" }
    GridOptions { id: dlg }

    readonly property var facets: ({
        genres: [{ name: "Drama", count: 5 }, { name: "Comedy", count: 3 }, { name: "Crime", count: 2 }],
        decades: [{ decade: 2000, count: 4 }, { decade: 1990, count: 3 }, { decade: 1970, count: 1 }] })

    SignalSpy { id: renamed; target: dlg; signalName: "renameWanted" }
    SignalSpy { id: removed; target: dlg; signalName: "removeWanted" }
    SignalSpy { id: added; target: dlg; signalName: "addWanted" }

    function init() {
        dlg.shown = false
        settings.reset()
        library.facets = facets
        opener.forceActiveFocus()
        start({})
        for (const spy of [renamed, removed, added]) spy.clear()
        wait(0)
    }
    function cleanup() { dlg.close() }
    function start(opts, section) {
        settings.setTabs(section || "movies", [{ id: "all" }, { id: "t1", opts: { show: "watched" } }, { id: "t2", opts: opts }, { id: "t3", opts: { under: 60 } }])
        dlg.order = ["t1", "t2", "t3"]
        dlg.show(section || "movies", "Movies", "t2", "", opener)
    }
    function saved() { return settings.tabs("movies").find(t => t.id === "t2").opts }
    function toRow(id) {
        for (let i = 0; i < 12 && dlg.rootRows[dlg.rowList.current].id !== id; ++i) keyClick(Qt.Key_Down)
        compare(dlg.rootRows[dlg.rowList.current].id, id)
    }

    function test_opensOnTheNameAndRowsChangeInPlace() {
        compare(dlg.rootRows[dlg.rowList.current].id, "name")
        toRow("show")
        keyClick(Qt.Key_Return)
        compare(saved().show, "unwatched")
        toRow("under")
        keyClick(Qt.Key_Right); keyClick(Qt.Key_Right)
        compare(saved().under, 60)
        toRow("sort")
        keyClick(Qt.Key_Right)
        compare(saved().sort, "year")
        compare(dlg.page, "root")
    }

    function test_otherTabsStay() {
        toRow("show")
        keyClick(Qt.Key_Return)
        const list = settings.tabs("movies")
        compare(list.map(t => t.id), ["all", "t1", "t2", "t3"])
        compare(list[1].opts.show, "watched")
        compare(list[3].opts.under, 60)
    }

    function test_genreOpensAPageAndTakesSeveralPicks() {
        toRow("genre")
        keyClick(Qt.Key_Return)
        tryCompare(dlg, "page", "genres")
        keyClick(Qt.Key_Down); keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Down); keyClick(Qt.Key_Down); keyClick(Qt.Key_Return)
        compare(saved().genres, ["Drama", "Crime"])
        compare(dlg.page, "genres")
        keyClick(Qt.Key_Up); keyClick(Qt.Key_Up); keyClick(Qt.Key_Return)
        compare(saved().genres, ["Crime"])
        compare(dlg.genreText(), "Crime")
    }

    function test_anyClearsThePicks() {
        start({ genres: ["Drama", "Crime"] })
        toRow("genre")
        keyClick(Qt.Key_Return)
        tryCompare(dlg, "page", "genres")
        keyClick(Qt.Key_Up)
        keyClick(Qt.Key_Return)
        verify(saved().genres === undefined)
    }

    function test_decadesTakeSeveralPicks() {
        toRow("decade")
        keyClick(Qt.Key_Return)
        tryCompare(dlg, "page", "decades")
        keyClick(Qt.Key_Down); keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Down); keyClick(Qt.Key_Down); keyClick(Qt.Key_Return)
        compare(saved().decades, [2000, 1970])
        compare(dlg.decadeText(), "2000s, 1970s")
    }

    function test_summaryNamesTwoThenCounts() {
        compare(dlg.genreText(), "Any")
        start({ genres: ["Drama", "Comedy", "Crime"] })
        compare(dlg.genreText(), "3 genres")
    }

    function test_backLeavesThePageThenCloses() {
        toRow("genre")
        keyClick(Qt.Key_Return)
        tryCompare(dlg, "page", "genres")
        keyClick(Qt.Key_Escape)
        tryCompare(dlg, "page", "root")
        verify(dlg.shown)
        keyClick(Qt.Key_Escape)
        verify(!dlg.shown)
    }

    function test_noGenresNoPage() {
        library.facets = { genres: [], decades: [] }
        start({})
        toRow("genre")
        keyClick(Qt.Key_Return)
        wait(50)
        compare(dlg.page, "root")
    }

    function test_aPickWithoutTitlesCanBeTakenBack() {
        library.facets = { genres: [], decades: [] }
        start({ genres: ["Western"], decades: [1920] })
        toRow("genre")
        keyClick(Qt.Key_Return)
        tryCompare(dlg, "page", "genres")
        compare(dlg.genreRows.map(r => r.label), ["Any genre", "Western"])
        keyClick(Qt.Key_Return)
        verify(saved().genres === undefined)
        compare(dlg.decades, [1920])
    }

    function test_positionMovesTheTab() {
        toRow("place")
        keyClick(Qt.Key_Left)
        compare(settings.tabs("movies").map(t => t.id), ["all", "t2", "t1", "t3"])
        dlg.order = ["t2", "t1", "t3"]
        keyClick(Qt.Key_Left)
        compare(settings.tabs("movies").map(t => t.id), ["all", "t2", "t1", "t3"])
        keyClick(Qt.Key_Right)
        dlg.order = ["t1", "t2", "t3"]
        keyClick(Qt.Key_Right)
        compare(settings.tabs("movies").map(t => t.id), ["all", "t1", "t3", "t2"])
    }

    function test_nameIsTheirsUntilCleared() {
        start({ show: "unwatched" })
        keyClick(Qt.Key_Return)
        compare(renamed.count, 1)
        dlg.rename("Tonight")
        compare(Theme.tabName(settings.tabs("movies")[2]), "Tonight")
        dlg.rename("")
        compare(Theme.tabName(settings.tabs("movies")[2]), "Unwatched")
        dlg.rename("Unwatched")
        verify(settings.tabs("movies")[2].name === undefined, "the made name still follows the filters")
    }

    function test_removeAsksThePage() {
        toRow("remove")
        keyClick(Qt.Key_Return)
        compare(removed.count, 1)
        verify(!dlg.shown)
    }

    function test_allOnlyHasAnOrder() {
        dlg.show("movies", "Movies", "all", "show", opener)
        compare(dlg.rootRows.map(r => r.id), ["section", "sort", "reverse", "add"])
        keyClick(Qt.Key_Right)
        compare(settings.tabs("movies")[0].opts.sort, "year")
        toRow("add")
        keyClick(Qt.Key_Return)
        compare(added.count, 1)
    }

    function test_seriesHaveNoLength() {
        start({}, "shows")
        verify(!dlg.rootRows.some(r => r.id === "under"))
    }

    function test_xOpensOnShow() {
        dlg.show("movies", "Movies", "t2", "show", opener)
        keyClick(Qt.Key_Return)
        compare(saved().show, "unwatched")
    }

    function look(name) {
        wait(700)   // the slide and the card's spring
        const path = golden.tempPath(name)
        grabImage(dlg.card).save(path)
        const r = golden.check(path, name)
        verify(r.ok, r.message)
    }
    function test_lookOfTheOptions() {
        start({ sort: "year", genres: ["Drama", "Crime"], decades: [1990] })
        look("gridoptions-root")
    }
    function test_lookOfAPageOfPicks() {
        start({ genres: ["Drama", "Crime"] })
        toRow("genre")
        keyClick(Qt.Key_Return)
        tryCompare(dlg, "page", "genres")
        look("gridoptions-genres")
    }
}
