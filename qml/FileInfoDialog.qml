import QtQuick

Dialog {
    id: root
    cardWidth: Math.min(root.width - Theme.gutter * 2, Theme.px(720), Math.max(Theme.px(420), root.factsWidth + 2 * inset))
    readonly property real factGap: Theme.px(32)
    message: fileName
    detail: folder
    bodyHeight: loading ? Theme.px(120) : body.implicitHeight
    actions: [{ text: qsTr("Close"), action: null }]
    property var info: ({})
    property bool loading: false
    property Item returnFocus: null

    z: 900

    function openLoading(t) { loading = true; title = t; info = {}; show() }
    function open(t, f) {
        loading = false
        title = t
        info = f || {}
        show()
    }
    function show() {
        if (!shown) returnFocus = parent.Window.activeFocusItem   // not the dialog's own button, when opened while shown
        flick.toTop()
        shown = true
        actionList.focusFirst()
    }
    onCancelled: close()
    onPicked: close()
    function close() {
        shown = false
        loading = false
        if (returnFocus && returnFocus.visible) returnFocus.forceActiveFocus()
        else app.focusPage()
    }

    readonly property string fileName: String(info.path || "").split("/").pop()
    readonly property string folder: { let p = String(info.path || "").split("/"); p.pop(); return p.join("/") }
    readonly property bool readable: !!info.container
    readonly property var facts: !readable ? [] : [
        { value: Theme.formatSize(info.size || 0), label: qsTr("Size") },
        { value: info.duration > 0 ? Theme.formatTime(info.duration) : "–", label: qsTr("Duration") },
        { value: info.bitrate > 0 ? (info.bitrate / 1e6).toFixed(1) + " Mb/s" : "–", label: qsTr("Bitrate") },
        { value: String(info.container).split(/ \/ |, /)[0], label: qsTr("File type") },
    ]
    FontMetrics { id: fmTitle; font.family: Theme.font; font.pixelSize: Theme.fontTitle; font.weight: Font.DemiBold }
    FontMetrics { id: fmBody; font.family: Theme.font; font.pixelSize: Theme.fontBody }
    FontMetrics { id: fmFact; font.family: Theme.font; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold }
    FontMetrics { id: fmSmall; font.family: Theme.font; font.pixelSize: Theme.fontCaption }
    readonly property real factsWidth: {
        let w = Math.max(fmTitle.advanceWidth(title), fmBody.advanceWidth(fileName))
        let facts = 0
        for (let i = 0; i < root.facts.length; ++i)
            // Tabular digits are a little wider than the metrics say.
            facts += Math.ceil(Math.max(fmFact.advanceWidth(root.facts[i].value) * 1.08, fmSmall.advanceWidth(root.facts[i].label))) + (i > 0 ? factGap : 0)
        w = Math.max(w, facts)
        for (let s = 0; s < sections.length; ++s) {
            const rows = sections[s].rows
            for (let r = 0; r < rows.length; ++r) {
                const x = Theme.px(12) + fmBody.advanceWidth(rows[r].main)
                      + (rows[r].sub ? Theme.px(10) + fmSmall.advanceWidth(rows[r].sub) : 0)
                      + Theme.px(32) + fmSmall.advanceWidth(rows[r].detail) + Theme.px(12)
                      + (rows[r].isDefault ? fmSmall.advanceWidth(qsTr("Default")) + Theme.px(24) : 0)
                w = Math.max(w, x)
            }
        }
        return Math.ceil(w)
    }
    function videoDetail(t) {
        let p = [t.width + "×" + t.height]
        if (t.fps > 0) p.push(Math.round(t.fps * 1000) / 1000 + " fps")
        if (t.hdr) p.push("HDR")
        return p.join(" · ")
    }
    readonly property var sections: !readable ? [] : [
        { name: qsTr("Video"), rows: (info.video || []).map(function(t) {
            return { main: t.codec, sub: "", detail: root.videoDetail(t), isDefault: false } }) },
        { name: qsTr("Audio"), rows: (info.audio || []).map(function(t) {
            return { main: t.languageName || qsTr("Unknown language"), sub: t.title || "",
                     detail: t.codec + (t.channels ? " · " + t.channels : ""), isDefault: t["default"] === true } }) },
        { name: qsTr("Subtitles"), rows: (info.subtitles || []).map(function(t) {
            return { main: t.languageName || qsTr("Unknown language"), sub: t.title || "",
                     detail: t.codec, isDefault: t["default"] === true } }) },
    ]

    MouseArea { anchors.fill: parent; onWheel: (w) => { flick.flick(0, w.angleDelta.y * 8); w.accepted = true } }

    ScrollPane {
        id: flick
        anchors.fill: parent
        contentHeight: body.implicitHeight

        Column {
            id: body
            width: flick.width
            spacing: root.section

            Item {
                visible: root.loading
                width: parent.width
                height: Theme.px(120)
                Spinner { anchors.centerIn: parent }
            }
            Label {
                role: "body"
                visible: !root.readable && !root.loading
                width: parent.width
                text: qsTr("Can't open this file. Connect its drive and try again.")
                wrapMode: Text.Wrap
            }

            Flow {
                visible: root.readable
                width: body.width + root.factGap
                spacing: Theme.pad(8)
                Repeater {
                    model: root.facts
                    Column {
                        rightPadding: root.factGap - Theme.pad(8)
                        spacing: Theme.pad(2)
                        Label {
                            role: "body"
                            width: Math.min(implicitWidth, body.width)
                            elide: Text.ElideRight
                            text: modelData.value
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }
                        Label {
                            role: "caption"
                            text: modelData.label
                            color: Theme.textFaint
                        }
                    }
                }
            }

            Repeater {
                model: root.sections
                Column {
                    id: section
                    required property var modelData
                    visible: modelData.rows.length > 0
                    width: body.width
                    spacing: Theme.pad(2)
                    Label {
                        role: "caps"
                        bottomPadding: Theme.pad(6)
                        text: section.modelData.rows.length > 1
                              ? section.modelData.name + "  ·  " + section.modelData.rows.length : section.modelData.name
                        color: Theme.textFaint
                        upper: true
                    }
                    Repeater {
                        model: section.modelData.rows
                        Item {
                            width: section.width
                            height: Theme.controlH - Theme.pad(8)
                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.radius
                                color: Theme.fillSubtle
                                visible: index % 2 === 0
                            }
                            Row {
                                anchors { left: parent.left; leftMargin: Theme.pad(12); verticalCenter: parent.verticalCenter }
                                width: parent.width - detailRow.width - Theme.px(36)
                                spacing: Theme.pad(10)
                                Label {
                                    id: mainText
                                    role: "body"
                                    width: Math.min(implicitWidth, parent.width)
                                    elide: Text.ElideRight
                                    text: modelData.main
                                }
                                Label {
                                    role: "caption"
                                    width: Math.max(0, parent.width - mainText.width - parent.spacing)
                                    visible: text !== ""
                                    anchors.baseline: mainText.baseline
                                    text: modelData.sub
                                    elide: Text.ElideRight
                                }
                            }
                            Row {
                                id: detailRow
                                anchors { right: parent.right; rightMargin: Theme.pad(12); verticalCenter: parent.verticalCenter }
                                spacing: Theme.pad(10)
                                Rectangle {
                                    visible: modelData.isDefault
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: defaultText.implicitWidth + Theme.px(14)
                                    height: Theme.px(20)
                                    radius: height / 2
                                    color: Theme.fillSelected
                                    Label {
                                        id: defaultText
                                        role: "caption"
                                        anchors.centerIn: parent
                                        text: qsTr("Default")
                                        font.weight: Font.DemiBold
                                    }
                                }
                                Label {
                                    role: "caption"
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.detail
                                    font.features: { "tnum": 1 }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    onKeyPressed: (e) => {
        if (e.key === Qt.Key_Up) { flick.scrollBy(-1); e.accepted = true }
        else if (e.key === Qt.Key_Down) { flick.scrollBy(1); e.accepted = true }
    }
}
