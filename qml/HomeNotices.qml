import QtQuick

// Home's notices, top centre between the Search and Settings buttons, each a pill of its own: nothing up there is dark enough to read them on. Background work (scanning, artwork; offline says why), and an unplugged drive while other titles still show. The drive notice stays until dismissed (▲ from the row reaches it, A or a click dismisses it) and the drive has come back and gone again.
// Several at once fold into a stack: the first shows whole and the others peek out below it. Focus on one (▲ from the row, ▼ from
// Search) opens them into a list; leaving folds it. In front, what asks for an action: the drive, then the key, then the status.
Item {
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
    // Rows to leave free above the notices: the hints take the first while the stack is open.
    property int rowsAbove: 0
    y: notices.page.cornerY + Math.round((Theme.controlH - Theme.pillH) / 2) + rowsAbove * (Theme.pillH + gap)
    Behavior on y { NumberAnimation { duration: Theme.move(Theme.dur.slide); easing.type: Theme.enterEasing } }
    readonly property int gap: Theme.pad(8)
    readonly property bool open: drivePill.activeFocus || keyPill.activeFocus
    readonly property Item front: drivePill.visible ? drivePill : keyPill.visible ? keyPill : statusPill.visible ? statusPill : null
    readonly property int count: (drivePill.visible ? 1 : 0) + (keyPill.visible ? 1 : 0) + (statusPill.visible ? 1 : 0)
    // Where a pill sits: in the list when open, behind the front one when folded.
    function slot(above) { return open ? above * (Theme.pillH + gap) : 0 }
    function shows(pill) { return open || pill === front }
    height: count === 0 ? 0 : open ? count * (Theme.pillH + gap) - gap : Theme.pillH
    // The folded stack's edges: one per notice behind the front one, each a little narrower and fainter.
    Repeater {
        model: 2
        Rectangle {
            required property int index
            readonly property Item over: notices.front
            z: -1 - index
            width: over ? over.width - Theme.px(24) * (index + 1) : 0
            x: Math.round((notices.maxWidth - width) / 2)
            y: Theme.px(6) * (index + 1)
            height: Theme.pillH
            radius: height / 2
            color: Theme.glass
            opacity: !notices.open && notices.count > index + 1 ? (index === 0 ? 0.75 : 0.45) : 0
            Fade on opacity { duration: Theme.dur.change }
        }
    }
    Rectangle {
        id: statusPill
        readonly property bool offline: library.tmdbKeyStatus === "offline"
                                        && (library.status !== "" || library.unmatchedCount > 0)
        visible: library.status !== "" || offline
        width: Math.min(statusText.implicitWidth + Theme.px(24), notices.maxWidth)
        x: Math.round((notices.maxWidth - width) / 2)
        y: notices.slot((drivePill.visible ? 1 : 0) + (keyPill.visible ? 1 : 0))
        z: statusPill === notices.front ? 1 : 0
        opacity: notices.shows(statusPill) ? 1 : 0
        Fade on opacity { duration: Theme.dur.change }
        Behavior on y { NumberAnimation { duration: Theme.move(Theme.dur.slide); easing.type: Theme.enterEasing } }
        height: Theme.pillH
        radius: height / 2
        color: Theme.glass
        Label {
            id: statusText
            role: "caption"
            anchors.centerIn: parent
            width: parent.width - Theme.px(24)
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            text: library.status !== "" ? library.status
                : qsTr("You're offline. Artwork and info will load when you reconnect.")
            color: Theme.text
        }
    }
    // No TMDB key, or one TMDB did not accept: without it there are no covers or info. A or a click opens Settings on that row.
    FocusScope {
        id: keyPill
        readonly property bool missing: library.tmdbKeyStatus === "none"
        visible: missing || library.tmdbKeyStatus === "invalid"
        width: Math.min(Math.ceil(keyText.implicitWidth) + Theme.px(28), notices.maxWidth)
        x: Math.round((notices.maxWidth - width) / 2)
        y: notices.slot(drivePill.visible ? 1 : 0)
        z: keyPill === notices.front ? 1 : 0
        opacity: notices.shows(keyPill) ? 1 : 0
        Fade on opacity { duration: Theme.dur.change }
        Behavior on y { NumberAnimation { duration: Theme.move(Theme.dur.slide); easing.type: Theme.enterEasing } }
        height: Theme.pillH
        onVisibleChanged: if (!visible && activeFocus) notices.featuredRow.forceActiveFocus()
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: keyPill.activeFocus ? Theme.text : keyMouse.hovering ? Theme.surfaceHi : Theme.glass
            Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
            Label {
                id: keyText
                role: "caption"
                anchors { left: parent.left; leftMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
                width: parent.width - Theme.px(28)
                elide: Text.ElideRight
                text: keyPill.missing ? qsTr("Add a TMDB key to get covers and info") : qsTr("Your TMDB key wasn't accepted")
                color: keyPill.activeFocus ? Theme.bg : Theme.text
            }
            TapArea {
                id: keyMouse
                anchors.fill: parent
                enabled: notices.shows(keyPill)   // folded behind the drive notice it is invisible: a click there must not reach it
                onClicked: app.openSettings("tmdbKey")
            }
        }
        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) app.openSettings("tmdbKey") }
        Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) app.openSettings("tmdbKey") }
        Keys.onDownPressed: notices.featuredRow.forceActiveFocus()
        Keys.onUpPressed: (drivePill.visible ? drivePill : notices.page.searchBtn).forceActiveFocus()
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
        y: notices.slot(0)
        z: drivePill === notices.front ? 1 : 0
        opacity: notices.shows(drivePill) ? 1 : 0
        Fade on opacity { duration: Theme.dur.change }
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
                Label {
                    id: driveText
                    role: "caption"
                    anchors { left: parent.left; leftMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
                    width: parent.width - Theme.px(28)
                    elide: Text.ElideRight
                    text: qsTr("%1 isn't plugged in. Its titles will show again when you plug it in.").arg(drivePill.shown.join(", "))
                    color: Theme.text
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
                         : closeMouse.hovering ? Theme.surfaceHi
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
                TapArea {
                    id: closeMouse
                    anchors.fill: parent
                    onClicked: drivePill.dismiss()
                }
            }
        }
        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) dismiss() }
        Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) dismiss() }
        Keys.onDownPressed: (keyPill.visible ? keyPill : notices.featuredRow).forceActiveFocus()
        Keys.onUpPressed: notices.page.searchBtn.forceActiveFocus()
        Keys.onEscapePressed: notices.featuredRow.forceActiveFocus()
    }
}
