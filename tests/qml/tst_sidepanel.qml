import QtQuick
import QtTest
import AppUnderTest

TestCase {
    id: tc
    name: "SidePanel"
    width: 1920
    height: 1080
    visible: true
    when: windowShown

    Component {
        id: panelComp
        SidePanel {
            id: panel
            open: true
            title: "Subtitles"
            PanelPage {
                host: panel
                name: "root"
                PanelList { anchors.fill: parent; rows: [{ id: "head", kind: "header", label: "Movies" }, { id: "name", label: "Name" }, { id: "size", label: "Size", detail: "Of the text" }] }
            }
        }
    }

    function labelled(item, text) {
        if (item.text === text && item.role !== undefined && item.visible) return item
        for (let i = 0; i < item.children.length; ++i) {
            const hit = labelled(item.children[i], text)
            if (hit) return hit
        }
        return null
    }
    function cleanup() { Theme.scale = 1; Theme.textScale = 1 }

    function test_theTitleLinesUpWithTheRows_data() {
        return [[1, 1], [1.5, 1], [1, 1.6], [2, 1.3]].map(c => ({ tag: "scale " + c[0] + " text " + c[1], scale: c[0], text: c[1] }))
    }
    function test_theTitleLinesUpWithTheRows(data) {
        Theme.scale = data.scale; Theme.textScale = data.text
        const panel = createTemporaryObject(panelComp, tc)
        tryVerify(function() { return ["Subtitles", "Movies", "Name", "Of the text"].every(t => labelled(panel, t)) })
        const left = t => labelled(panel, t).mapToItem(panel, 0, 0).x
        for (const t of ["Movies", "Name", "Of the text"]) compare(left(t), left("Subtitles"), t)
    }
}
