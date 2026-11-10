import QtQuick

// Home's notices, top left under the Search button, each a pill of its own (there is no bar or shade
// up there to read it on): background work (scanning, fetching artwork;
// offline says why nothing arrives), and a drive that isn't connected while
// other titles still show (its toast is easy to miss on a TV). The drive
// notice stays until dismissed: ▲ from the row reaches it, A (or a click)
// dismisses it, until that drive has come back and gone again.
Column {
    id: notices
    property var page           // Home
    property ListView featuredRow   // where focus goes back to
    readonly property Item drive: drivePill   // for focus from the row
    x: Theme.gutter
    y: notices.page.cornerY + Theme.px(44) + Theme.px(8)   // below Search
    spacing: Theme.px(8)
    Rectangle {
        id: statusPill
        readonly property bool offline: library.tmdbKeyStatus === "offline"
                                        && (library.status !== "" || library.unmatchedCount > 0)
        visible: library.status !== "" || offline
        width: statusText.implicitWidth + Theme.px(24)
        height: Theme.px(32)
        radius: height / 2
        color: Theme.glass
        Text {
            id: statusText
            anchors.centerIn: parent
            text: library.status !== "" ? library.status
                : qsTr("Offline · artwork and details will load when you're back online")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSmall
        }
    }
    // One pill in two parts, a hairline of clear space between:
    // the notice, and its ✕. ▲ from the row focuses the ✕ only;
    // A (or a click on it) dismisses.
    FocusScope {
        id: drivePill
        readonly property var away: notices.featuredRow.count > 0 && !library.scanning ? notices.page.absentDrives : []
        // A dismissed drive that came back is forgotten, so its
        // notice shows again the next time it goes.
        onAwayChanged: {
            if (library.scanning) return
            var keep = settings.dismissedDrives.filter(function(d) { return drivePill.away.indexOf(d) >= 0 })
            if (keep.length !== settings.dismissedDrives.length) settings.dismissedDrives = keep
        }
        readonly property var shown: away.filter(function(d) { return settings.dismissedDrives.indexOf(d) < 0 })
        visible: shown.length > 0
        onVisibleChanged: if (!visible && activeFocus) notices.featuredRow.forceActiveFocus()
        width: driveRow.width
        height: Theme.px(32)
        function dismiss() {
            settings.dismissedDrives = settings.dismissedDrives.concat(shown)
            notices.featuredRow.forceActiveFocus()
        }
        Row {
            id: driveRow
            spacing: Theme.px(2)   // the clear line between the two parts
            // The notice: rounded on the left only.
            Item {
                width: driveText.implicitWidth + Theme.px(28)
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
                    anchors { left: parent.left; leftMargin: Theme.px(14); verticalCenter: parent.verticalCenter }
                    text: qsTr("%1 isn't connected · its titles come back when it is").arg(drivePill.shown.join(", "))
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSmall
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
                    Behavior on color { ColorAnimation { duration: Theme.anim } }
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
        Keys.onUpPressed: notices.page.searchBtn.forceActiveFocus()
        Keys.onEscapePressed: notices.featuredRow.forceActiveFocus()
    }
}
