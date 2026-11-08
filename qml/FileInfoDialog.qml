import QtQuick

// File info: what's in one video file, read by MediaProbe. The file at the
// top, its key facts as four figures, then one row per track under Video,
// Audio and Subtitles. ▲▼ scroll a long list; A or B closes.
FocusScope {
    id: root
    property string title
    property var info: ({})
    property Item returnFocus: null

    anchors.fill: parent
    z: 900
    // Opens and closes like ConfirmDialog.
    property bool shown: false
    onShownChanged: sounds.play(shown ? "menu-open" : "menu-close")
    visible: shown || opacity > 0
    enabled: shown
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: root.shown ? 180 : 120 } }

    function open(t, f) {
        title = t
        info = f || {}
        returnFocus = parent.Window.activeFocusItem
        flick.contentY = 0
        shown = true
        closeBtn.forceActiveFocus()
    }
    function close() {
        shown = false
        if (returnFocus) returnFocus.forceActiveFocus()
    }

    readonly property string fileName: String(info.path || "").split("/").pop()
    readonly property string folder: { var p = String(info.path || "").split("/"); p.pop(); return p.join("/") }
    readonly property bool readable: !!info.container
    readonly property var facts: !readable ? [] : [
        { value: Theme.formatSize(info.size || 0), label: qsTr("Size") },
        { value: info.duration > 0 ? Theme.formatTime(info.duration) : "–", label: qsTr("Duration") },
        { value: info.bitrate > 0 ? (info.bitrate / 1e6).toFixed(1) + " Mb/s" : "–", label: qsTr("Bitrate") },
        // "Matroska / WebM" → "Matroska": the first name is the one people use.
        { value: String(info.container).split(/ \/ |, /)[0], label: qsTr("Container") },
    ]
    function videoDetail(t) {
        var p = [t.width + "×" + t.height]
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

    // The box fits its content (the widest of title, facts and track rows)
    // between a minimum and a maximum; past the maximum, track rows give way
    // on the left (the track's name, then its language), never the codec.
    FontMetrics { id: fmTitle; font.family: Theme.font; font.pixelSize: Theme.fontTitle; font.weight: Font.DemiBold }
    FontMetrics { id: fmBody; font.family: Theme.font; font.pixelSize: Theme.fontBody }
    FontMetrics { id: fmFact; font.family: Theme.font; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold }
    FontMetrics { id: fmSmall; font.family: Theme.font; font.pixelSize: Theme.fontSmall }
    readonly property real factGap: Theme.px(32)
    readonly property real contentWidth: {
        var w = Math.max(fmTitle.advanceWidth(title), Theme.px(300))
        var facts = 0
        for (var i = 0; i < root.facts.length; ++i)
            facts += Math.max(fmFact.advanceWidth(root.facts[i].value), fmSmall.advanceWidth(root.facts[i].label)) + (i > 0 ? factGap : 0)
        w = Math.max(w, facts)
        for (var s = 0; s < sections.length; ++s) {
            var rows = sections[s].rows
            for (var r = 0; r < rows.length; ++r) {
                var x = Theme.px(12) + fmBody.advanceWidth(rows[r].main)
                      + (rows[r].sub ? Theme.px(10) + fmSmall.advanceWidth(rows[r].sub) : 0)
                      + Theme.px(32) + fmSmall.advanceWidth(rows[r].detail) + Theme.px(12)
                      + (rows[r].isDefault ? fmSmall.advanceWidth(qsTr("Default")) + Theme.px(24) : 0)
                w = Math.max(w, x)
            }
        }
        return Math.ceil(w)
    }

    Rectangle { anchors.fill: parent; color: Theme.scrim }
    MouseArea { anchors.fill: parent; onClicked: root.close(); onWheel: (w) => w.accepted = true }

    Rectangle {
        id: box
        anchors.centerIn: parent
        width: Math.min(parent.width - Theme.gutter * 2, Theme.px(720), root.contentWidth + Theme.px(64))
        height: Math.min(parent.height - Theme.px(48), body.implicitHeight + footer.height + Theme.px(56))
        radius: Theme.radius * 2
        color: Theme.surface
        scale: root.shown || Theme.reduceMotion ? 1 : 0.96
        Behavior on scale { NumberAnimation { duration: root.shown ? 200 : 120; easing.type: Theme.enterEasing } }
        MouseArea { anchors.fill: parent; onWheel: (w) => { flick.flick(0, w.angleDelta.y * 8); w.accepted = true } }

        Flickable {
            id: flick
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: footer.top
                      leftMargin: Theme.px(32); rightMargin: Theme.px(32); topMargin: Theme.px(28) }
            contentHeight: body.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Behavior on contentY { NumberAnimation { duration: Theme.move(160); easing.type: Easing.OutCubic } }

            Column {
                id: body
                width: flick.width
                spacing: Theme.px(18)

                // --- The file ---------------------------------------------
                Column {
                    width: parent.width
                    spacing: Theme.px(4)
                    Text {
                        width: parent.width
                        text: root.title
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.fontTitle
                        font.letterSpacing: Theme.displaySpacing(Theme.fontTitle)
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: root.fileName
                        color: Theme.textDim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontBody
                        // Release names have no spaces to break at.
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: root.folder
                        color: Theme.textFaint
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSmall
                        elide: Text.ElideMiddle
                    }
                }

                Text {
                    visible: !root.readable
                    width: parent.width
                    text: qsTr("The file can't be read. Is its drive connected?")
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontBody
                    wrapMode: Text.Wrap
                }

                // --- Key facts: figures side by side, a fixed gap apart ------
                Row {
                    visible: root.readable
                    spacing: root.factGap
                    Repeater {
                        model: root.facts
                        Column {
                            spacing: Theme.px(2)
                            Text {
                                text: modelData.value
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: Theme.fontBody
                                font.weight: Font.DemiBold
                                font.features: { "tnum": 1 }
                            }
                            Text {
                                text: modelData.label
                                color: Theme.textFaint
                                font.family: Theme.font
                                font.pixelSize: Theme.fontSmall
                            }
                        }
                    }
                }

                // --- Tracks, by kind ----------------------------------------
                Repeater {
                    model: root.sections
                    Column {
                        id: section
                        required property var modelData
                        visible: modelData.rows.length > 0
                        width: body.width
                        spacing: Theme.px(2)
                        // VIDEO / AUDIO · 3, like Settings' section headers.
                        Text {
                            bottomPadding: Theme.px(6)
                            text: section.modelData.rows.length > 1
                                  ? section.modelData.name + "  ·  " + section.modelData.rows.length : section.modelData.name
                            color: Theme.textFaint
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSmall
                            font.weight: Font.DemiBold
                            font.capitalization: Font.AllUppercase
                            font.letterSpacing: Theme.capsSpacing
                        }
                        Repeater {
                            model: section.modelData.rows
                            // One track: language and its name on the left,
                            // codec and channels on the right.
                            Item {
                                width: section.width
                                height: Theme.px(36)
                                Rectangle {
                                    anchors.fill: parent
                                    radius: Theme.radius
                                    color: Theme.fillSubtle
                                    visible: index % 2 === 0   // banded, so long lists stay easy to follow
                                }
                                Row {
                                    anchors { left: parent.left; leftMargin: Theme.px(12); verticalCenter: parent.verticalCenter }
                                    width: parent.width - detailRow.width - Theme.px(36)
                                    spacing: Theme.px(10)
                                    Text {
                                        id: mainText
                                        // Gives way only after the track's name has.
                                        width: Math.min(implicitWidth, parent.width)
                                        elide: Text.ElideRight
                                        text: modelData.main
                                        color: Theme.text
                                        font.family: Theme.font
                                        font.pixelSize: Theme.fontBody
                                    }
                                    Text {
                                        width: Math.max(0, parent.width - mainText.width - parent.spacing)
                                        visible: text !== ""
                                        anchors.baseline: mainText.baseline
                                        text: modelData.sub
                                        color: Theme.textDim
                                        font.family: Theme.font
                                        font.pixelSize: Theme.fontSmall
                                        elide: Text.ElideRight
                                    }
                                }
                                Row {
                                    id: detailRow
                                    anchors { right: parent.right; rightMargin: Theme.px(12); verticalCenter: parent.verticalCenter }
                                    spacing: Theme.px(10)
                                    Rectangle {
                                        visible: modelData.isDefault
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: defaultText.implicitWidth + Theme.px(14)
                                        height: Theme.px(20)
                                        radius: height / 2
                                        color: Theme.fillSelected
                                        Text {
                                            id: defaultText
                                            anchors.centerIn: parent
                                            text: qsTr("Default")
                                            color: Theme.textDim
                                            font.family: Theme.font
                                            font.pixelSize: Theme.fontCaption
                                            font.weight: Font.DemiBold
                                        }
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.detail
                                        color: Theme.textDim
                                        font.family: Theme.font
                                        font.pixelSize: Theme.fontSmall
                                        font.features: { "tnum": 1 }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Item {
            id: footer
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: closeBtn.height + Theme.px(48)
            // A hint that more is below, when the list is longer than the box.
            Scrim {
                anchors { left: parent.left; right: parent.right; bottom: parent.top }
                height: Theme.px(28)
                visible: !flick.atYEnd
                tone: Theme.surface
                from: 0
                to: 1
            }
            Button {
                id: closeBtn
                anchors.centerIn: parent
                primary: true   // as wide as its label
                text: qsTr("Close")
                onActivated: root.close()
                Keys.onUpPressed: flick.contentY = Math.max(0, flick.contentY - Theme.px(120))
                Keys.onDownPressed: flick.contentY = Math.min(Math.max(0, flick.contentHeight - flick.height), flick.contentY + Theme.px(120))
            }
        }
    }

    Keys.onEscapePressed: close()
    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Back || e.key === Qt.Key_Backspace) { close(); e.accepted = true }
    }
}
