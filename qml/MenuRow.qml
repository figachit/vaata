import QtQuick

ListRow {
    id: row
    property string count
    property string hint
    property bool here: false
    signal activated()

    readonly property bool strong: rowLook === "focus" || rowLook === "pressed" || rowLook === "clickFocus"
    readonly property bool lit: strong || rowLook === "hover"
    readonly property color ink: lit || here ? Theme.text : Theme.textDim
    readonly property color iconInk: here ? Theme.accent : ink
    readonly property color badgeFill: strong ? Theme.text : rowLook === "hover" ? Theme.fillStrong : Theme.fillControl
    readonly property color badgeInk: strong ? Theme.bg : lit ? Theme.text : Theme.textDim

    current: activeFocus
    focusPolicy: Qt.StrongFocus
    activeFocusOnTab: true
    implicitHeight: Theme.navRowH
    leftPadding: Theme.pad(18)
    rightPadding: Theme.pad(18)
    Accessible.role: Accessible.MenuItem
    Accessible.name: count !== "" ? text + ", " + count : text
    onClicked: { sounds.play("activate"); row.activated() }
    Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) row.click() }
    Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) row.click() }
    // A held Space comes as release and press pairs: the template would click on each.
    Keys.onSpacePressed: (e) => e.accepted = e.isAutoRepeat

    contentItem: Item {
        Icon {
            id: icon
            anchors.verticalCenter: parent.verticalCenter
            name: row.icon.name
            size: Theme.px(20)
            color: row.iconInk
        }
        CapText {
            anchors { left: icon.right; leftMargin: Theme.pad(14); right: badge.visible ? badge.left : parent.right; rightMargin: Theme.pad(10); verticalCenter: parent.verticalCenter }
            role: "body"
            text: row.text
            font.weight: Font.DemiBold
            color: row.ink
            elide: Text.ElideRight
        }
        Rectangle {
            id: badge
            visible: row.count !== ""
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            height: Theme.chipH
            width: Math.max(height, number.implicitWidth + 2 * Theme.pad(8))
            radius: height / 2
            color: row.badgeFill
            CapText {
                id: number
                anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter }
                role: "caption"
                text: row.count
                color: row.badgeInk
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
        ButtonGlyph {
            visible: row.hint !== "" && app.hintsShown && !keyInjector.mouseActive
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            btn: row.hint
            size: Theme.px(22)
        }
    }
}
