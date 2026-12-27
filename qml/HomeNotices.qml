import QtQuick

Item {
    id: notices
    property var page
    property ListView featuredRow
    readonly property Item drive: drivePill
    readonly property Item keyNotice: keyPill
    readonly property Item updateNotice: updatePill
    readonly property bool hidingUpdate: updatePill.onClose
    // Top to bottom; the focus walks through them.
    readonly property var stops: [drivePill, keyPill, updatePill].filter(function(p) { return p.visible })
    function step(from, dir) {
        const at = stops.indexOf(from) + dir
        const to = at < 0 ? page.searchBtn : at < stops.length ? stops[at] : featuredRow
        to.forceActiveFocus()
    }
    // The same on both sides, so the pills stay centred.
    readonly property real side: Theme.gutter + Theme.px(230)
    readonly property real maxWidth: Math.max(0, notices.page.width - 2 * side)
    x: side
    width: maxWidth
    property int rowsAbove: 0
    y: notices.page.cornerY + Math.round((Theme.controlH - Theme.pillH) / 2) + rowsAbove * (Theme.pillH + gap)
    Behavior on y { NumberAnimation { duration: Theme.move(Theme.dur.slide); easing.type: Theme.enterEasing } }
    readonly property int gap: Theme.pad(8)
    readonly property bool open: drivePill.activeFocus || keyPill.activeFocus || updatePill.activeFocus
    readonly property Item front: drivePill.visible ? drivePill : keyPill.visible ? keyPill : updatePill.visible ? updatePill : statusPill.visible ? statusPill : null
    readonly property int count: (drivePill.visible ? 1 : 0) + (keyPill.visible ? 1 : 0) + (updatePill.visible ? 1 : 0) + (statusPill.visible ? 1 : 0)
    function slot(above) { return open ? above * (Theme.pillH + gap) : 0 }
    function shows(pill) { return open || pill === front }
    height: count === 0 ? 0 : open ? count * (Theme.pillH + gap) - gap : Theme.pillH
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
        y: notices.slot(notices.stops.length)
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
                enabled: notices.shows(keyPill)   // folded behind the drive notice it is invisible: a click must not reach it
                onClicked: app.openSettings("tmdbKey")
            }
        }
        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) app.openSettings("tmdbKey") }
        Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) app.openSettings("tmdbKey") }
        Keys.onDownPressed: notices.step(keyPill, 1)
        Keys.onUpPressed: notices.step(keyPill, -1)
        Keys.onEscapePressed: notices.featuredRow.forceActiveFocus()
    }
    FocusScope {
        id: updatePill
        property bool onClose: false
        onActiveFocusChanged: if (activeFocus) onClose = false
        visible: updates.state === "available" && settings.hiddenUpdate !== updates.version
        onVisibleChanged: if (!visible && activeFocus) notices.featuredRow.forceActiveFocus()
        width: updateRow.width
        x: Math.round((notices.maxWidth - width) / 2)
        y: notices.slot(notices.stops.indexOf(updatePill))
        z: updatePill === notices.front ? 1 : 0
        opacity: notices.shows(updatePill) ? 1 : 0
        Fade on opacity { duration: Theme.dur.change }
        Behavior on y { NumberAnimation { duration: Theme.move(Theme.dur.slide); easing.type: Theme.enterEasing } }
        height: Theme.pillH
        function press() {
            if (onClose) settings.hiddenUpdate = updates.version
            else app.openSettings("updates")
        }
        component Half: Rectangle {
            property bool lit: false
            property bool hovering: false
            height: updatePill.height
            color: lit ? Theme.text : hovering ? Theme.surfaceHi : Theme.glass
            Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
        }
        Row {
            id: updateRow
            spacing: Theme.pad(2)
            Half {
                width: Math.min(Math.ceil(updateText.implicitWidth) + Theme.px(28), notices.maxWidth - Theme.px(42))
                topLeftRadius: height / 2
                bottomLeftRadius: height / 2
                lit: updatePill.activeFocus && !updatePill.onClose
                hovering: updateMouse.hovering
                Label {
                    id: updateText
                    role: "caption"
                    anchors { left: parent.left; leftMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
                    width: parent.width - Theme.px(28)
                    elide: Text.ElideRight
                    text: qsTr("Version %1 is available").arg(updates.version)
                    color: parent.lit ? Theme.bg : Theme.text
                }
                TapArea {
                    id: updateMouse
                    anchors.fill: parent
                    enabled: notices.shows(updatePill)
                    onClicked: app.openSettings("updates")
                }
            }
            Half {
                width: Theme.px(40)
                topRightRadius: height / 2
                bottomRightRadius: height / 2
                lit: updatePill.activeFocus && updatePill.onClose
                hovering: hideMouse.hovering
                Icon {
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: -Theme.px(2)
                    name: "close"
                    size: Theme.px(14)
                    color: parent.lit ? Theme.bg : Theme.text
                }
                TapArea {
                    id: hideMouse
                    anchors.fill: parent
                    enabled: notices.shows(updatePill)
                    onClicked: settings.hiddenUpdate = updates.version
                }
            }
        }
        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) press() }
        Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) press() }
        Keys.onLeftPressed: onClose = false
        Keys.onRightPressed: onClose = true
        Keys.onDownPressed: notices.step(updatePill, 1)
        Keys.onUpPressed: notices.step(updatePill, -1)
        Keys.onEscapePressed: notices.featuredRow.forceActiveFocus()
    }
    FocusScope {
        id: drivePill
        readonly property list<string> away: notices.featuredRow.count > 0 && !library.scanning ? notices.page.absentDrives : []
        // Its notice shows again the next time it goes.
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
            Item {
                width: Math.min(driveText.implicitWidth + Theme.px(28), notices.maxWidth - Theme.px(42))
                height: drivePill.height
                clip: true
                Rectangle {
                    width: parent.width + height
                    height: parent.height
                    radius: height / 2
                    color: Theme.glass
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
        Keys.onDownPressed: notices.step(drivePill, 1)
        Keys.onUpPressed: notices.step(drivePill, -1)
        Keys.onEscapePressed: notices.featuredRow.forceActiveFocus()
    }
}
