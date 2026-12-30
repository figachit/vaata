import QtQuick
import QtTest
import AppUnderTest

TestCase {
    id: tc
    name: "Theme"

    ListModel { id: model }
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

    QtObject { id: scroller; property int currentIndex: 5; property real contentY: 900; property real originY: 0; property real topMargin: 120
        property real highlightMoveDuration: 250; property int count: 12 }
    Repeater { id: tiles; model: model; delegate: Item { required property string uid; property string made: uid } }

    function key(c) { return c.id }
    function items(ids) { return ids.map(function(i) { return { id: i } }) }
    function uids() {
        var r = []
        for (var i = 0; i < model.count; ++i) r.push(model.get(i).uid)
        return r
    }
    function init() { model.clear(); view.currentIndex = -1 }

    function test_shortCount() {
        compare(Theme.shortCount(0), "0")
        compare(Theme.shortCount(999), "999")
        compare(Theme.shortCount(1000), "1k")
        compare(Theme.shortCount(1234), "1k")
        compare(Theme.shortCount(56789), "57k")
        compare(Theme.shortCount(999600), "1M")
        compare(Theme.shortCount(1234567), "1.2M")
        compare(Theme.shortCount(98765432), "99M")
    }

    function test_startsSearch() {
        for (const t of ["a", "Z", "Ж", "é", "9", "電", "あ", "カ", "한"])
            verify(Theme.startsSearch(t), t)
        for (const t of ["", " ", "-", "!", "、", "🎬", "ab"])
            verify(!Theme.startsSearch(t), t)
    }

    function test_syncKeysRebuildsOnlyOnChange() {
        verify(Theme.syncKeys(model, items(["a", "b"]), key))
        compare(uids(), ["a", "b"])
        verify(!Theme.syncKeys(model, items(["a", "b"]), key), "same keys keep the model")
        verify(Theme.syncKeys(model, items(["b", "a"]), key), "another order is a change")
        compare(uids(), ["b", "a"])
        verify(Theme.syncKeys(model, items([]), key))
        compare(model.count, 0)
    }

    function test_syncKeysKeepsTheDelegatesOfTitlesThatStay() {
        Theme.syncKeys(model, items(["a", "b", "c", "d"]), key)
        const b = tiles.itemAt(1), d = tiles.itemAt(3)
        verify(Theme.syncKeys(model, items(["b", "d"]), key))
        compare(uids(), ["b", "d"])
        verify(tiles.itemAt(0) === b && tiles.itemAt(1) === d, "b and d were not rebuilt")
        verify(Theme.syncKeys(model, items(["a", "b", "c", "d", "e"]), key))
        compare(uids(), ["a", "b", "c", "d", "e"])
        verify(tiles.itemAt(1) === b && tiles.itemAt(3) === d, "still the same delegates after titles came back")
    }

    function test_syncKeysAnotherOrderFollowsTheNewOrder() {
        Theme.syncKeys(model, items(["a", "b", "c"]), key)
        verify(Theme.syncKeys(model, items(["c", "a", "b"]), key))
        compare(uids(), ["c", "a", "b"])
        verify(Theme.syncKeys(model, items(["z", "c"]), key))
        compare(uids(), ["z", "c"])
    }

    function test_replaceKeyListKeepsTheRowsInPlace_data() {
        return [{ tag: "fewer", want: ["x", "b"] }, { tag: "more", want: ["x", "a", "y", "c", "z"] }, { tag: "none", want: [] },
                { tag: "as many", want: ["c", "b", "a"] }]
    }
    function test_replaceKeyListKeepsTheRowsInPlace(d) {
        model.clear()
        Theme.replaceKeyList(model, ["a", "b", "c"])
        rows.clear()
        Theme.replaceKeyList(model, d.want)
        const got = []
        for (let i = 0; i < model.count; ++i) got.push(model.get(i).uid)
        compare(got, d.want)
        verify(rows.count <= 1, "the rest comes or goes in one step")
    }
    SignalSpy { id: rows; target: model; signalName: "countChanged" }
    function test_toStartGoesToTheFirstTitleAtOnce() {
        Theme.toStart(scroller)
        compare(scroller.currentIndex, 0)
        compare(scroller.contentY, -120)
        compare(scroller.highlightMoveDuration, 250)
        scroller.count = 0
        Theme.toStart(scroller)
        compare(scroller.currentIndex, -1)
        scroller.count = 12
    }

    function test_syncViewKeepsTheSameTitleSelected() {
        Theme.syncView(view, model, items(["a", "b", "c"]), key)
        view.currentIndex = 1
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
        view.currentIndex = 2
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

    function test_toneRolesReadable() {
        const keep = Theme.accentName
        for (let i = 0; i < Theme.accents.length; ++i) {
            Theme.accentName = Theme.accents[i].k
            for (const tone of ["neutral", "accent", "danger"]) {
                const r = Theme.toneRoles(tone)
                verify(Theme.contrast(r.on, r.container) >= 4.5, tone + " focused, " + Theme.accentName)
                verify(Theme.contrast(r.on, r.pressed) >= 4.5, tone + " pressed, " + Theme.accentName)
                const tint = Qt.tint(Theme.bg, Theme.checkedFill("hover", tone))
                verify(Theme.contrast(Theme.checkedText(tone), tint) >= 4.5, tone + " checked label on its tint, " + Theme.accentName)
                verify(Math.abs(Theme.luminance(r.pressed) - Theme.luminance(r.container)) > 0.02, tone + ": pressed differs from focused")
            }
        }
        Theme.accentName = keep
    }

    function test_unknownAccentFallsBackToTheFirst() {
        compare(Theme.accentEntry("nope").k, Theme.accents[0].k)
        compare(Theme.accentEntry("sky").k, "sky")
    }

    function test_density() { compare(Theme.densityFor(true), 0); compare(Theme.densityFor(false), 1) }

    function cleanup() { Theme.scale = 1; Theme.textScale = 1 }
    function spaces() { return [2, 4, 8, 12, 14, 18, 24, 48].reduce((all, v) => all.concat(Theme.pad(v), Theme.gap(v), Theme.space(v)), []) }

    function test_deckSpaceFollowsOnlyTheText_data() { return [{ tag: "smaller", text: 0.9 }, { tag: "default", text: 1 }, { tag: "largest", text: 1.2 }] }
    function test_deckSpaceFollowsOnlyTheText(d) {
        Theme.textScale = d.text
        compare(Theme.pad(48), Theme.even(48 * (1 + 0.2 * (d.text - 1))))
        compare(Theme.gap(48), Theme.even(48 * (1 + 0.6 * (d.text - 1))))
        compare(Theme.space(48), Theme.even(48 * d.text))
    }

    function test_4kTvIsA1080pTvTwiceAsSharp_data() { return [{ tag: "default", text: 1.1 }, { tag: "largest", text: 1.3 }] }
    function test_4kTvIsA1080pTvTwiceAsSharp(d) {
        Theme.textScale = d.text
        Theme.scale = 1.35
        const hd = spaces()
        Theme.scale = 2.7
        spaces().forEach((v, i) => verify(Math.abs(v - 2 * hd[i]) <= 2, v + " is not twice " + hd[i]))
    }

    function test_theFocusRingClearsTheTitle_data() { return [0.6, 1, 1.35, 1.8, 2.7].map(s => ({ tag: "scale " + s, scale: s })) }
    function test_theFocusRingClearsTheTitle(d) {
        Theme.scale = d.scale
        verify(Theme.pad(12) >= Theme.px(5) + Theme.px(3), Theme.pad(12) + " under a cover")
    }

    function test_smallWindowKeepsItsSpace() {
        Theme.scale = 0.6
        verify(spaces().every(v => v >= 2))
        verify(Theme.controlH > Theme.lineBody)
    }

    function test_tabNames_data() {
        return [
            { tag: "all", tab: { id: "all", opts: { sort: "year" } }, name: "All" },
            { tag: "show", tab: { opts: { show: "unwatched" } }, name: "Unwatched" },
            { tag: "two genres and a decade", tab: { opts: { genres: ["Horror", "Crime"], decades: [1980] } }, name: "Horror, Crime, 1980s" },
            { tag: "many", tab: { opts: { genres: ["Horror", "Crime", "Drama"], decades: [1980, 1990, 2000, 2010] } }, name: "Horror +2, 1980s +3" },
            { tag: "length", tab: { opts: { show: "watched", under: 90 } }, name: "Watched, Under 90 min" },
            { tag: "shorts", tab: { opts: { under: 40 } }, name: "Shorts" },
            { tag: "typed", tab: { name: "Date <b>night</b>", opts: { under: 90 } }, name: "Date <b>night</b>" },
            { tag: "nothing yet", tab: { id: "t1" }, name: "New collection" },
        ]
    }
    function test_tabNames(row) { compare(Theme.tabName(row.tab), row.name) }
}
