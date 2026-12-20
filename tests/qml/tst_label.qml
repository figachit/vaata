import QtQuick
import QtTest
import KinazalaUnderTest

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
}
