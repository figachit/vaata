import QtQuick

// An empty or error state: an illustration, a title, one sentence on what
// to do, and up to two actions. Errors use the same calm layout with the
// detail in red, never a red screen. A takes the main action; it takes
// focus with forceActiveFocus() (focuses the main button, the right one when there are two).
FocusScope {
    id: root
    property string art: "search"
    property string title
    property string message
    property bool error: false
    property bool compact: false          // smaller, for cards and panels
    property string actionText
    property string secondaryText
    signal action()
    signal secondary()

    implicitWidth: Math.min(Theme.px(520), parent ? parent.width : Theme.px(520))
    implicitHeight: col.implicitHeight
    width: implicitWidth

    Column {
        id: col
        width: parent.width
        spacing: root.compact ? Theme.pad(10) : Theme.pad(14)

        Illustration {
            anchors.horizontalCenter: parent.horizontalCenter
            name: root.art
            tone: root.error ? Theme.danger : Theme.accent
            size: root.compact ? Theme.px(72) : Theme.px(112)
        }
        Text {
            width: parent.width
            visible: text !== ""
            horizontalAlignment: Text.AlignHCenter
            text: root.title
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: root.compact ? Theme.fontBody : Theme.fontTitle
            font.letterSpacing: root.compact ? 0 : Theme.displaySpacing(Theme.fontTitle)
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
        }
        Text {
            width: parent.width
            visible: text !== ""
            horizontalAlignment: Text.AlignHCenter
            text: root.message
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: root.compact ? Theme.fontCaption : Theme.fontBody
            lineHeight: 1.15
            // Paths have no spaces to break at.
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        }
        Item { width: 1; height: Theme.px(4); visible: actions.visible }
        Row {
            id: actions
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.actionText !== ""
            spacing: Theme.pad(12)
            // Back (the second action) comes first in the row, as everywhere; A still starts on the main action.
            Button {
                id: secondBtn
                visible: root.secondaryText !== ""
                text: root.secondaryText
                onActivated: root.secondary()
                KeyNavigation.right: mainBtn
            }
            Button {
                id: mainBtn
                text: root.actionText
                focus: true
                onActivated: root.action()
                KeyNavigation.left: secondBtn.visible ? secondBtn : null
            }
        }
    }
}
