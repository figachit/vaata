import QtQuick
import QtTest
import AppUnderTest

TestCase {
    id: tc
    name: "SideMenu"
    width: 1280
    height: 800
    visible: true
    when: windowShown

    Button { id: opener; text: "Menu" }
    SideMenu { id: menu; sections: [{ k: "movies", t: "Movies", n: 75 }, { k: "shows", t: "Series", n: 8 }]; current: "movies" }
    Component {
        id: menuComp
        SideMenu { sections: [{ k: "movies", t: "Movies", n: 75 }, { k: "shows", t: "Series", n: 8 }]; current: "movies" }
    }
    SignalSpy { id: chosen; target: menu; signalName: "chosen" }
    Component { id: rowComp; MenuRow { width: 272; text: "Movies"; icon.name: "film"; count: "75" } }

    function init() {
        keyInjector.mouseActive = false
        app.hintsShown = false
        app.hoverAll = true
        chosen.clear()
        opener.forceActiveFocus()
        menu.open(opener)
        tryVerify(function() { return menu.opened })
    }
    function cleanup() {
        menu.close()
        tryVerify(function() { return !menu.visible })
        app.hintsShown = false
    }
    function all(item, test, out) {
        out = out || []
        if (test(item)) out.push(item)
        for (let i = 0; i < item.children.length; ++i) all(item.children[i], test, out)
        return out
    }
    function glyphs() { return all(menu.card, i => i.btn !== undefined && i.label !== undefined && i.visible && i.opacity > 0).map(g => g.btn) }
    function over(top, below) { return Qt.tint(below, top) }

    function test_keysShowOnlyWithTheHints() {
        compare(glyphs(), [])
        app.hintsShown = true
        tryVerify(function() { return glyphs().length === 3 })
        compare(glyphs().sort(), ["A", "B", "Y"])
        keyInjector.mouseActive = true
        tryVerify(function() { return glyphs().length === 0 })
    }
    function test_showingTheHintsMovesNothing() {
        const rows = () => all(menu.card, i => i.here !== undefined && i.visible).map(r => r.mapToItem(menu.card, 0, 0).y)
        const before = rows()
        compare(before.length, 4)
        app.hintsShown = true
        wait(300)
        compare(rows(), before)
    }
    function test_theHintsSitWhereTheGridsDo() {
        const bar = all(menu.card, i => i.inDialog === true)[0]
        compare(bar.mapToItem(menu.card, 0, 0).y, menu.card.height - Theme.hintStrip + Math.round((Theme.hintStrip - bar.height) / 2))
    }
    function test_aKeyBeforeTheFirstFrame() {
        menu.close()
        const m = createTemporaryObject(menuComp, tc)
        const row = name => all(m.card, i => i.here !== undefined && i.text === name)[0]
        m.open(opener)
        m.sync()
        verify(row("Movies").activeFocus)
        keyClick(Qt.Key_Down)
        verify(row("Series").activeFocus)
        m.close()
        tryVerify(function() { return !m.visible })
    }
    function test_enterSpaceAndAClickChoose() {
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        compare(chosen.count, 1)
        compare(chosen.signalArguments[0][0], "shows")
        verify(!menu.shown)
        verify(opener.activeFocus)

        menu.open(opener)
        tryVerify(function() { return menu.opened })
        keyClick(Qt.Key_Space)
        compare(chosen.signalArguments[1][0], "movies")

        menu.open(opener)
        tryVerify(function() { return menu.opened })
        const settingsRow = all(menu.card, i => i.here !== undefined && i.text === "Settings")[0]
        tryCompare(menu.card, "x", 0)
        mouseClick(settingsRow)
        compare(chosen.signalArguments[2][0], "settings")
        compare(chosen.count, 3)
    }
    function test_onlyTheCurrentSectionHasTheAccent() {
        const rows = all(menu.card, i => i.here !== undefined)
        for (const r of rows) {
            compare(r.here, r.text === "Movies")
            compare(Qt.colorEqual(r.iconInk, Theme.accent), r.here, r.text)
        }
    }
    function test_theCountStandsOutInEveryState() {
        for (const look of ["rest", "hover", "clickFocus", "focus", "pressed"]) {
            const r = createTemporaryObject(rowComp, tc, { previewState: look })
            const row = over(r.fillColor, Theme.surface), badge = over(r.badgeFill, row)
            verify(Theme.contrast(r.badgeInk, badge) >= 4.5, look + " number: " + Theme.contrast(r.badgeInk, badge))
            if (look === "focus" || look === "pressed" || look === "clickFocus")
                verify(Theme.contrast(badge, row) >= 3, look + " badge: " + Theme.contrast(badge, row))
        }
    }
}
