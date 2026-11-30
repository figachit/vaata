import QtQuick
import QtTest
import KinazalaUnderTest

// CoverGridLayout on the Deck's 1280 px screen (48 px gutters): how many covers a chosen count really gives.
TestCase {
    id: tc
    name: "CoverGridLayout"

    Component { id: layoutComp; CoverGridLayout { span: 1280 - 2 * 48; left: 48 } }
    function cleanup() { settings.coverColumns = 0 }

    function test_columns_data() {
        return [{ tag: "5", wanted: 5, columns: 5 }, { tag: "8", wanted: 8, columns: 8 },
                { tag: "9 fits the Deck", wanted: 9, columns: 9 }, { tag: "held back", wanted: 12, columns: 9 }]
    }
    function test_columns(data) {
        settings.coverColumns = data.wanted
        const l = createTemporaryObject(layoutComp, tc)
        compare(l.columns, data.columns)
        verify(l.coverWidth >= 110)
        verify(l.width <= l.span + l.gap)
    }
}
