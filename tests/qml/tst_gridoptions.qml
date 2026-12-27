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

    function init() {
        dlg.shown = false
        settings.forgetGridOptions()
        library.facets = facets
        opener.forceActiveFocus()
        dlg.show("movies", "Movies", 0, opener)
        wait(0)
    }
    function cleanup() { dlg.close() }
    function saved() { return settings.gridOptions("movies") }
    function toRow(n) { for (let i = 0; i < n; ++i) keyClick(Qt.Key_Down) }

    function test_opensOnSortAndTheOtherRowsChangeInPlace() {
        compare(dlg.page, "root")
        keyClick(Qt.Key_Right)
        compare(saved().sort, "year")
        compare(dlg.page, "root")
        toRow(2)
        keyClick(Qt.Key_Return)
        compare(saved().show, "unwatched")
    }

    function test_genreOpensAPageAndTakesSeveralPicks() {
        toRow(3)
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
        settings.setGridOptions("movies", { genres: ["Drama", "Crime"] })
        dlg.show("movies", "Movies", 0, opener)
        toRow(3)
        keyClick(Qt.Key_Return)
        tryCompare(dlg, "page", "genres")
        keyClick(Qt.Key_Up)
        keyClick(Qt.Key_Return)
        verify(saved().genres === undefined)
    }

    function test_decadesTakeSeveralPicks() {
        toRow(4)
        keyClick(Qt.Key_Return)
        tryCompare(dlg, "page", "decades")
        keyClick(Qt.Key_Down); keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Down); keyClick(Qt.Key_Down); keyClick(Qt.Key_Return)
        compare(saved().decades, [2000, 1970])
        compare(dlg.decadeText(), "2000s, 1970s")
    }

    function test_summaryNamesTwoThenCounts() {
        compare(dlg.genreText(), "Any")
        settings.setGridOptions("movies", { genres: ["Drama", "Comedy", "Crime"] })
        dlg.show("movies", "Movies", 0, opener)
        compare(dlg.genreText(), "3 genres")
    }

    function test_backLeavesThePageThenCloses() {
        toRow(3)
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
        dlg.show("movies", "Movies", 0, opener)
        toRow(3)
        keyClick(Qt.Key_Return)
        wait(50)
        compare(dlg.page, "root")
    }

    function test_resetClearsEverything() {
        settings.setGridOptions("movies", { sort: "year", genres: ["Drama"], decades: [1990] })
        dlg.show("movies", "Movies", 0, opener)
        toRow(5)
        keyClick(Qt.Key_Return)
        compare(Object.keys(saved()).length, 0)
    }

    function test_xOpensOnShow() {
        dlg.show("movies", "Movies", 2, opener)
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
        settings.setGridOptions("movies", { sort: "year", genres: ["Drama", "Crime"], decades: [1990] })
        dlg.show("movies", "Movies", 0, opener)
        look("gridoptions-root")
    }
    function test_lookOfAPageOfPicks() {
        settings.setGridOptions("movies", { genres: ["Drama", "Crime"] })
        dlg.show("movies", "Movies", 0, opener)
        toRow(3)
        keyClick(Qt.Key_Return)
        tryCompare(dlg, "page", "genres")
        look("gridoptions-genres")
    }
}
