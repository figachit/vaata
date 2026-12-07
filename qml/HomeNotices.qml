import QtQuick

// Home's notices, top centre between the Search and Settings buttons, each a pill of its own: nothing up there is dark enough to read them on. Background work (scanning, artwork; offline says why), and an unplugged drive while other titles still show. The drive notice stays until dismissed (▲ from the row reaches it, A or a click dismisses it) and the drive has come back and gone again.
Column {
    id: notices
    property var page           // Home
    property ListView featuredRow   // where focus goes back to
    readonly property Item drive: drivePill   // for focus from the row
    readonly property Item keyNotice: keyPill
    // The same room on both sides, so the pills stay centred on the screen and clear of the buttons even when one has grown to show its label and hint.
    readonly property real side: Theme.gutter + Theme.px(230)
    readonly property real maxWidth: Math.max(0, notices.page.width - 2 * side)
    x: side
    width: maxWidth
    y: notices.page.cornerY + Math.round((Theme.controlH - Theme.pillH) / 2)
    spacing: Theme.pad(8)
    Rectangle {
        id: statusPill
        readonly property bool offline: library.tmdbKeyStatus === "offline"
                                        && (library.status !== "" || library.unmatchedCount > 0)
        visible: library.status !== "" || offline
        width: Math.min(statusText.implicitWidth + Theme.px(24), notices.maxWidth)
        x: Math.round((notices.maxWidth - width) / 2)
        height: Theme.pillH
        radius: height / 2
        color: Theme.glass
        Text {
            id: statusText
            anchors.centerIn: parent
            width: parent.width - Theme.px(24)
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            text: library.status !== "" ? library.status
                : qsTr("You're offline. Artwork and info will load when you reconnect.")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontCaption
        }
    }
    // No TMDB key, or one TMDB did not accept: without it there are no covers or info. A or a click opens Settings on that row.
    FocusScope {
        id: keyPill
        readonly property bool missing: library.tmdbKeyStatus === "none"
        visible: missing || library.tmdbKeyStatus === "invalid"
        width: Math.min(Math.ceil(keyText.implicitWidth) + Theme.px(28), notices.maxWidth)
        x: Math.round((notices.maxWidth - width) / 2)
        height: Theme.pillH
        onVisibleChanged: if (!visible && activeFocus) notices.featuredRow.forceActiveFocus()
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: keyPill.activeFocus ? Theme.text : keyMouse.containsMouse && app.hoverAt(keyMouse) ? Theme.surfaceHi : Theme.glass
            Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
            Text {
                id: keyText
                anchors { left: parent.left; leftMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
                width: parent.width - Theme.px(28)
                elide: Text.ElideRight
                text: keyPill.missing ? qsTr("Add a TMDB key to get covers and info") : qsTr("Your TMDB key wasn't accepted")
                color: keyPill.activeFocus ? Theme.bg : Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontCaption
            }
            MouseArea {
                id: keyMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: app.openSettings("tmdbKey")
            }
        }
        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) app.openSettings("tmdbKey") }
        Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) app.openSettings("tmdbKey") }
        Keys.onDownPressed: (drivePill.visible ? drivePill : notices.featuredRow).forceActiveFocus()
        Keys.onUpPressed: notices.page.searchBtn.forceActiveFocus()
        Keys.onEscapePressed: notices.featuredRow.forceActiveFocus()
    }
    // One pill in two parts, a hairline of clear space between: the notice, and its ✕. ▲ from the row focuses the ✕ only; A (or a click on it) dismisses.
    FocusScope {
        id: drivePill
        readonly property list<string> away: notices.featuredRow.count > 0 && !library.scanning ? notices.page.absentDrives : []
        // A dismissed drive that came back is forgotten, so its
        // notice shows again the next time it goes.
        onAwayChanged: {
            if (library.scanning || notices.featuredRow.count === 0) return   // no answer now, not "every drive is back"
            const keep = settings.dismissedDrives.filter(function(d) { return drivePill.away.indexOf(d) >= 0 })
            if (keep.length !== settings.dismissedDrives.length) settings.dismissedDrives = keep
        }
        readonly property list<string> shown: away.filter(function(d) { return settings.dismissedDrives.indexOf(d) < 0 })
        visible: shown.length > 0
        onVisibleChanged: if (!visible && activeFocus) notices.featuredRow.forceActiveFocus()
        width: driveRow.width
        x: Math.round((notices.maxWidth - width) / 2)
        height: Theme.pillH
        function dismiss() {
            settings.dismissedDrives = settings.dismissedDrives.concat(shown)
            notices.featuredRow.forceActiveFocus()
        }
        Row {
            id: driveRow
            spacing: Theme.pad(2)
            // The notice: rounded on the left only.
            Item {
                width: Math.min(driveText.implicitWidth + Theme.px(28), notices.maxWidth - Theme.px(42))
                height: drivePill.height
                clip: true
                Rectangle {
                    width: parent.width + height
                    height: parent.height
                    radius: height / 2
                    color: Theme.glass   // the same focused or not: only the ✕ lights up
                    // Focused: a faint outline ties the notice to its lit ✕.
                    border.width: drivePill.activeFocus ? Math.max(1, Theme.px(1)) : 0
                    border.color: Theme.fillStrong
                }
                Text {
                    id: driveText
                    anchors { left: parent.left; leftMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
                    width: parent.width - Theme.px(28)
                    elide: Text.ElideRight
                    text: qsTr("%1 isn't plugged in. Its titles will show again when you plug it in.").arg(drivePill.shown.join(", "))
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontCaption
                }
            }
            // The ✕: rounded on the right only; the focus is here.
            Item {
                width: Theme.px(40)
                height: drivePill.height
                clip: true
                Rectangle {
                    x: -height
                    width: parent.width + height
                    height: parent.height
                    radius: height / 2
                    color: drivePill.activeFocus ? Theme.text
                         : closeMouse.containsMouse && app.hoverAt(closeMouse) ? Theme.surfaceHi
                         : Theme.glass
                    Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
                }
                Icon {
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: -Theme.px(2)
                    name: "close"
                    size: Theme.px(14)
                    color: drivePill.activeFocus ? Theme.bg : Theme.text
                }
                MouseArea {
                    id: closeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: drivePill.dismiss()
                }
            }
        }
        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) dismiss() }
        Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) dismiss() }
        Keys.onDownPressed: notices.featuredRow.forceActiveFocus()
        Keys.onUpPressed: (keyPill.visible ? keyPill : notices.page.searchBtn).forceActiveFocus()
        Keys.onEscapePressed: notices.featuredRow.forceActiveFocus()
    }
}
