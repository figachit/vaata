import QtQuick
import QtTest
import AppUnderTest

// Label: a Text that takes its size, weight, tracking and colour from a role in Theme.type.
TestCase {
    id: tc
    name: "Label"
    when: windowShown
    width: 400; height: 200

    Component { id: plain; Label { text: "Aa" } }
    Component { id: overridden; Label { role: "title"; text: "Aa"; color: "red"; font.weight: Font.Normal } }

    function test_eachRoleGivesItsSizeWeightAndTracking_data() {
        return [
            { tag: "display", size: Theme.fontDisplay, weight: Font.Bold, spacing: Theme.displaySpacing(Theme.fontDisplay), color: Theme.text },
            { tag: "page", size: Theme.fontPage, weight: Font.Bold, spacing: Theme.displaySpacing(Theme.fontPage), color: Theme.text },
            { tag: "title", size: Theme.fontTitle, weight: Font.DemiBold, spacing: Theme.displaySpacing(Theme.fontTitle), color: Theme.text },
            { tag: "body", size: Theme.fontBody, weight: Font.Normal, spacing: 0, color: Theme.text },
            { tag: "caption", size: Theme.fontCaption, weight: Font.Normal, spacing: 0, color: Theme.textDim },
            { tag: "caps", size: Theme.fontCaption, weight: Font.DemiBold, spacing: Theme.capsSpacing, color: Theme.textDim }
        ]
    }
    function test_eachRoleGivesItsSizeWeightAndTracking(d) {
        const l = createTemporaryObject(plain, tc, { role: d.tag })
        compare(l.font.family, Theme.font)
        compare(l.font.pixelSize, d.size)
        compare(l.font.weight, d.weight)
        fuzzyCompare(l.font.letterSpacing, d.spacing, 1 / 32)   // QFont keeps tracking in fixed point
        verify(Qt.colorEqual(l.color, d.color), d.tag + " colour")
    }
    function test_bodyIsTheDefault() {
        const l = createTemporaryObject(plain, tc)
        compare(l.font.pixelSize, Theme.fontBody)
    }
    function test_anExplicitColourAndWeightWin() {
        const l = createTemporaryObject(overridden, tc)
        compare(l.font.pixelSize, Theme.fontTitle)
        compare(l.font.weight, Font.Normal)
        verify(Qt.colorEqual(l.color, "red"))
    }

    // Titles, file names and what is typed come from outside: "<b>" in one is shown, not read as formatting (an <img> would
    // even be loaded).
    readonly property string markup: "A <b>bold</b> name"
    function test_textFromOutsideIsShownAsItIs_data() {
        return [
            { tag: "Label", type: "Label", set: { text: markup } },
            { tag: "CapText", type: "CapText", set: { text: markup } },
            { tag: "SettingRow", type: "SettingRow", set: { width: 380, label: markup, detail: markup } },
            { tag: "Button", type: "Button", set: { text: markup } },
            { tag: "PosterCard", type: "PosterCard", set: { card: { type: "movie", id: 1, title: markup } } },
            { tag: "EmptyState", type: "EmptyState", set: { title: markup, message: markup } }
        ]
    }
    function test_textFromOutsideIsShownAsItIs(d) {
        const item = createTemporaryObject(Qt.createComponent("AppUnderTest", d.type), tc, d.set)
        verify(item)
        let seen = 0
        const walk = function(i) {
            if (i.text === markup && i.textFormat !== undefined) { ++seen; compare(i.textFormat, Text.PlainText) }
            for (const c of i.children) walk(c)
        }
        walk(item)
        verify(seen > 0)
    }
}
