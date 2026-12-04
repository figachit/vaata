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

    Component { id: pillComp; TabPill { label: "Season 2"; chip: true; count: "8" } }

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
    function test_noNewEpisodesNoAccent() {
        const r = read({ news: 0 })
        compare(r.chips.length, 1)
        verify(!Qt.colorEqual(r.chips[0].color, Theme.accent))
    }
}
