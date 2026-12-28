import QtQuick

Modal {
    id: panel
    property string sectionName
    property var ideas: []
    property Item returnFocus: null
    signal picked(var opts)
    accessibleName: qsTr("Add a tab")
    cardWidth: Theme.px(420)
    cardHeight: body.height

    function open(section, name, from) {
        sectionName = name
        returnFocus = from
        ideas = library.tabIdeas(section, settings.tabs(section))
        shown = true
        list.focusStart()
    }
    function close() {
        shown = false
        if (returnFocus) returnFocus.forceActiveFocus()
    }
    onDismissed: close()

    SidePanel {
        id: body
        inline: true
        open: panel.shown
        title: qsTr("Add a tab")
        hintRoom: hints.shown ? hints.height + Theme.px(12) : 0
        bodyHeight: pageHeight + hintRoom
        PanelPage {
            host: body
            name: "root"
            wanted: list.contentHeight
            PanelList {
                id: list
                anchors.fill: parent
                rows: [{ id: "section", kind: "header", label: panel.sectionName }]
                    .concat(panel.ideas.map(function(idea, i) {
                        return { id: "idea" + i, label: Theme.tabName(idea), value: String(idea.count), opts: idea.opts }
                    }))
                    .concat([{ id: "own", label: qsTr("Choose filters yourself"), chevron: true, opts: {} }])
                onActivated: (row) => { panel.shown = false; panel.picked(row.opts) }
            }
        }
        HintBar {
            id: hints
            visible: panel.shown
            anchors { left: parent.left; leftMargin: Theme.pad(8); bottom: parent.bottom }
            hints: [{ btn: "A", text: qsTr("Add") }, { btn: "B", text: qsTr("Close") }]
        }
    }

    onKeyPressed: (e) => {
        if (e.key === Qt.Key_Escape || e.key === Qt.Key_Back || e.key === Qt.Key_Backspace) { if (!e.isAutoRepeat) close() }
        else app.keyMissed(e)
        e.accepted = true
    }
}
