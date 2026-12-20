import QtQuick
import QtTest
import KinazalaUnderTest

// Every control in the gallery tells a screen reader what it is and what it is called: the bases (Pressable, EntryField,
// Switch, Checkbox, Select, Menu) set the role and take the name from their text, so a screen gets it for free.
TestCase {
    id: tc
    name: "Accessibility"
    width: 1280
    height: 800
    visible: true
    when: windowShown

    Component { id: galleryComp; Gallery { width: tc.width; height: tc.height } }

    function controlsIn(item, out) {
        if (item instanceof Pressable || item instanceof EntryField || item instanceof Switch || item instanceof Checkbox
                || item instanceof Select)
            out.push(item)
        for (const c of item.children) controlsIn(c, out)
        return out
    }
    function describe(item) { return String(item).split("(")[0] + " " + JSON.stringify(item.text ?? item.label ?? "") }

    function test_everyControlHasARoleAndAName() {
        const g = createTemporaryObject(galleryComp, tc)
        verify(g)
        wait(100)
        const controls = controlsIn(g, [])
        verify(controls.length > 100, "found " + controls.length + " controls")
        const missing = []
        for (const c of controls) {
            if (!c.visible && !c.parent.visible) continue
            if (c.Accessible.role === Accessible.NoRole || c.Accessible.role === undefined) missing.push(describe(c) + ": no role")
            else if (!c.Accessible.name) missing.push(describe(c) + ": no name")
        }
        compare(missing, [])
    }

    function test_menuItemsHaveARoleAndAName() {
        const g = createTemporaryObject(galleryComp, tc)
        const menu = findChild(g, "demoMenu")
        verify(menu, "the gallery's menu")
        menu.open(g)
        tryCompare(menu, "opened", true)
        for (let i = 0; i < menu.items.length; ++i) {
            const it = menu.itemAt(i)
            compare(it.Accessible.role, Accessible.MenuItem, "item " + i)
            verify(it.Accessible.name !== "", "item " + i + " has a name")
        }
        menu.close()
    }
}
