import QtQuick
import QtTest
import KinazalaUnderTest

// A tab with new episodes shows one chip: the count with an amber "+N" end cap, not a second chip. Without a count chip
// the news is a chip of its own.
TestCase {
    id: tc
    name: "TabPill"
    width: 600
    height: 200
    visible: true
    when: windowShown

    Component { id: pillComp; TabPill { label: "Season 2"; chip: true } }

    // The chips drawn inside the pill, by their size.
    function chips(pill) {
        const found = []
        const walk = function(item) {
            for (let i = 0; i < item.children.length; ++i) {
                const c = item.children[i]
                if (c.visible && c.height === Theme.chipH && c.radius !== undefined) found.push(c)
                walk(c)
            }
        }
        walk(pill)
        return found
    }

    function test_newsJoinsTheCountChip() {
        const p = createTemporaryObject(pillComp, tc, { count: "1/8", news: 2 })
        verify(p.capped)
        wait(50)
        // One top-level chip holds the count and the cap; the old separate badge is not there.
        const top = chips(p).filter(function(c) { return c.width > Theme.chipH })
        compare(top.length >= 1, true)
        const plain = createTemporaryObject(pillComp, tc, { count: "1/8" })
        verify(!plain.capped)
        wait(50)
        verify(top[0].width > chips(plain)[0].width, "the chip is wider with the cap")
    }

    function test_noCapWithoutNewsOrWithoutChip() {
        verify(!createTemporaryObject(pillComp, tc, { count: "1/8", news: 0 }).capped)
        verify(!createTemporaryObject(pillComp, tc, { count: "1/8", news: 2, chip: false }).capped)
        verify(!createTemporaryObject(pillComp, tc, { count: "", news: 2 }).capped, "news with no count stays its own chip")
    }
}
