import QtQuick
import QtTest
import KinazalaUnderTest

// A tab with a count chip: new episodes only turn the chip to the accent. The number stays the total, and there is no
// second chip.
TestCase {
    id: tc
    name: "TabPill"
    width: 600
    height: 200
    visible: true
    when: windowShown

    Component { id: pillComp; TabPill { label: "Season 2"; count: "8" } }

    // The visible chips and the texts drawn inside the pill.
    function walk(item, chips, texts) {
        for (let i = 0; i < item.children.length; ++i) {
            const c = item.children[i]
            if (!c.visible) continue
            if (c.height === Theme.chipH && c.radius !== undefined) chips.push(c)
            if (c.text !== undefined && c.text !== "") texts.push(c.text)
            walk(c, chips, texts)
        }
    }
    function read(props) {
        const p = createTemporaryObject(pillComp, tc, props)
        wait(Theme.anim + 80)
        const chips = [], texts = []
        walk(p, chips, texts)
        return { chips: chips, texts: texts }
    }

    function test_newEpisodesTurnTheChipToTheAccent() {
        const r = read({ news: 2 })
        compare(r.chips.length, 1)
        verify(Qt.colorEqual(r.chips[0].color, Theme.accent))
        compare(r.texts, ["Season 2", "8"])
    }
    function test_theSameInEveryState() {
        for (const props of [{ news: 2, sel: true }, { news: 2, sel: true, lit: true }])
            verify(Qt.colorEqual(read(props).chips[0].color, Theme.accent))
    }
    // A tab is a quiet neutral Button: selected is the white wash, lit the white pill, others have dim labels.
    function test_looks() {
        let p = createTemporaryObject(pillComp, tc, {})
        compare(p.look, "rest")
        compare(p.fg, Theme.textDim)
        p = createTemporaryObject(pillComp, tc, { sel: true })
        verify(p.checkedLook)
        p = createTemporaryObject(pillComp, tc, { sel: true, lit: true })
        compare(p.look, "focus")
        p = createTemporaryObject(pillComp, tc, { sel: true, selFill: false })
        verify(!p.checkedLook, "Home's hero: the selected tab is not filled")
        compare(p.fg, Theme.text)
        p = createTemporaryObject(pillComp, tc, { pressedLook: true })
        compare(p.look, "pointerPressed")
        compare(p.Accessible.role, Accessible.PageTab)
    }
    // A ListView gives its current tab the focus; A and Space must still reach the row (a hold there opens the season menu).
    Component {
        id: rowComp
        FocusScope {
            property int got: 0
            width: 300; height: 60
            property int spaces: 0
            Keys.onReturnPressed: got++
            Keys.onSpacePressed: spaces++
            TabPill { label: "Season 1"; sel: true; focus: true }
        }
    }
    function test_keysReachTheRow() {
        const row = createTemporaryObject(rowComp, tc)
        row.forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(row.got, 1)
        // Space too: the app turns a held Space into A, so the tab must not take it as a click.
        keyClick(Qt.Key_Space)
        compare(row.spaces, 1)
    }
    // A tab with no count is as wide as a plain button with its name and padding: the hidden chip leaves no gap.
    Component { id: plainComp; Button { text: "Season 2"; sidePadding: Theme.pad(14); focusPolicy: Qt.NoFocus } }
    function test_noCountNoExtraSpace() {
        const bare = createTemporaryObject(pillComp, tc, { count: "" })
        const plain = createTemporaryObject(plainComp, tc)
        const counted = createTemporaryObject(pillComp, tc, { count: "8" })
        wait(Theme.anim + 80)
        compare(bare.width, plain.width)
        verify(counted.width >= bare.width + Theme.chipH, "the chip adds its width only when there is a count")
    }
    function test_noNewEpisodesNoAccent() {
        const r = read({ news: 0 })
        compare(r.chips.length, 1)
        verify(!Qt.colorEqual(r.chips[0].color, Theme.accent))
    }
}
