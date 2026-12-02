import QtQuick
import QtTest
import KinazalaUnderTest

// Theme's pure helpers: the list sync the grids rely on, tile placement, cycling and formatting.
TestCase {
    id: tc
    name: "Theme"

    ListModel { id: model }
    // Stand-in for a ListView: only the properties Theme reads and writes.
    QtObject { id: view; property int currentIndex: -1 }
    QtObject {
        id: strip
        property int currentIndex: -1
        property real highlightMoveDuration: 250
        property real spacing: 10
        property real leftMargin: 20
        property real rightMargin: 20
        property real width: 500
        property real contentX: 0
    }

    function key(c) { return c.id }
    function items(ids) { return ids.map(function(i) { return { id: i } }) }
    function uids() {
        var r = []
        for (var i = 0; i < model.count; ++i) r.push(model.get(i).uid)
        return r
    }
    function init() { model.clear(); view.currentIndex = -1 }

    function test_syncKeysRebuildsOnlyOnChange() {
        verify(Theme.syncKeys(model, items(["a", "b"]), key))
        compare(uids(), ["a", "b"])
        verify(!Theme.syncKeys(model, items(["a", "b"]), key), "same keys keep the model")
        verify(Theme.syncKeys(model, items(["b", "a"]), key), "another order is a change")
        compare(uids(), ["b", "a"])
        verify(Theme.syncKeys(model, items([]), key))
        compare(model.count, 0)
    }

    function test_syncViewKeepsTheSameTitleSelected() {
        Theme.syncView(view, model, items(["a", "b", "c"]), key)
        view.currentIndex = 1                                  // "b"
        verify(Theme.syncView(view, model, items(["x", "y", "b"]), key))
        compare(view.currentIndex, 2, "followed b to its new place")
    }

    function test_syncViewLeavesTheIndexWhenNothingChanged() {
        Theme.syncView(view, model, items(["a", "b", "c"]), key)
        view.currentIndex = 2
        verify(!Theme.syncView(view, model, items(["a", "b", "c"]), key))
        compare(view.currentIndex, 2)
    }

    function test_syncViewKeepsThePositionWhenTheTitleIsGone() {
        Theme.syncView(view, model, items(["a", "b", "c"]), key)
        view.currentIndex = 2                                  // "c" goes away
        Theme.syncView(view, model, items(["a", "b"]), key)
        compare(view.currentIndex, 1, "the last one that is left")
        Theme.syncView(view, model, items([]), key)
        compare(view.currentIndex, -1)
    }

    function test_syncViewSelectsTheFirstOnTheFirstFill() {
        Theme.syncView(view, model, items(["a", "b"]), key)
        compare(view.currentIndex, 0)
    }

    function test_placeAt_data() {
        // 10 tiles of 100 px, 10 px apart: a step of 110 and 1090 px in all. The list is 500 px wide, with 20 px margins.
        return [
            { tag: "first tile at the left", index: 0, at: 0, x: 0 },
            { tag: "a tile 50 px in", index: 5, at: 50, x: 500 },
            { tag: "clamped at the end", index: 9, at: 0, x: 610 },
            { tag: "clamped at the start, margin showing", index: 0, at: 100, x: -20 },
        ]
    }
    function test_placeAt(d) {
        Theme.placeAt(strip, d.index, 100, 10, d.at)
        compare(strip.currentIndex, d.index)
        compare(strip.contentX, d.x)
        compare(strip.highlightMoveDuration, 250, "the move animation is back")
    }

    function test_cycleWraps() {
        var list = ["a", "b", "c"]
        compare(Theme.cycle(list, "a", 1), "b")
        compare(Theme.cycle(list, "c", 1), "a")
        compare(Theme.cycle(list, "a", -1), "c")
        compare(Theme.cycle(list, "b", -1), "a")
    }

    function test_formatTime_data() {
        return [
            { tag: "zero", sec: 0, text: "0:00" },
            { tag: "seconds pad", sec: 5, text: "0:05" },
            { tag: "minutes", sec: 65, text: "1:05" },
            { tag: "fractions drop", sec: 59.9, text: "0:59" },
            { tag: "an hour", sec: 3600, text: "1:00:00" },
            { tag: "minutes pad after an hour", sec: 3725, text: "1:02:05" },
            { tag: "negative", sec: -4, text: "0:00" },
            { tag: "not a number", sec: NaN, text: "0:00" },
            { tag: "undefined", sec: undefined, text: "0:00" },
        ]
    }
    function test_formatTime(d) { compare(Theme.formatTime(d.sec), d.text) }

    function test_formatSize() {
        compare(Theme.formatSize(100), "1 KB")
        compare(Theme.formatSize(5 * 1048576), "5 MB")
        compare(Theme.formatSize(1610612736), "1.5 GB")
    }

    function test_cardKeyAndEscape() {
        compare(Theme.cardKey({ type: "movie", id: 7 }), "movie:7")
        compare(Theme.escapeHtml("a<b>&c"), "a&lt;b&gt;&amp;c")
    }

    function test_unknownAccentFallsBackToTheFirst() {
        compare(Theme.accentEntry("nope").k, Theme.accents[0].k)
        compare(Theme.accentEntry("sky").k, "sky")
    }

    // Settings rows: compact on a handheld, comfortable on a TV up to about 1080p, roomy above.
    function test_density_data() {
        return [{ tag: "Deck", handheld: true, scale: 1.0, d: 0 }, { tag: "large handheld", handheld: true, scale: 1.5, d: 0 },
                { tag: "720p TV", handheld: false, scale: 0.9, d: 1 }, { tag: "1080p TV", handheld: false, scale: 1.35, d: 1 },
                { tag: "1440p", handheld: false, scale: 1.8, d: 2 }, { tag: "4K", handheld: false, scale: 2.7, d: 2 }]
    }
    function test_density(data) { compare(Theme.densityFor(data.handheld, data.scale), data.d) }
    function keys(list) { return list.map(function(c) { return c.k }) }
    function test_homeCategoriesDefault() { compare(keys(Theme.homeCategories(false, false)), ["all", "movies", "shows", "other"]) }
    function test_homeCategoriesFavoritesAfterAll() {
        compare(keys(Theme.homeCategories(true, false)), ["all", "favorites", "movies", "shows", "other"])
    }
    function test_homeCategoriesHideAll() { compare(keys(Theme.homeCategories(false, true)), ["movies", "shows", "other"]) }
    function test_homeCategoriesBoth() { compare(keys(Theme.homeCategories(true, true)), ["favorites", "movies", "shows", "other"]) }
    function test_homeCategoriesNameFavorites() { compare(Theme.homeCategories(true, false)[1].t, "Favorites") }

    function test_rowHeightsOnTheDeckSize() {
        const want = [[52, 10, 46], [60, 14, 54], [68, 18, 60]]
        for (let d = 0; d < 3; ++d) {
            Theme.density = d
            compare([Theme.formRowMin, Theme.formRowPad, Theme.navRowH], want[d])
        }
        Theme.density = 0
    }
}
