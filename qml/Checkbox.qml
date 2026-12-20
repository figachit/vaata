import QtQuick

// A check box on a row-sized pill: the box, a label, and an optional detail on the right (a path, a size). It never flips
// itself: the owner binds `checked` and changes its data on `toggled()`, so the box always shows the real state (as
// Switch). A, Enter or a click toggle on press, Space once on release; a held key toggles once. States come from
// Pressable; the gallery pins one with `previewState`.
Pressable {
    id: root
    property string label
    property string detail
    readonly property bool solid: look === "focus" || look === "pressed"
    readonly property var roles: Theme.toneRoles("neutral")
    readonly property color fill: look === "disabled" ? Theme.fillSubtle
        : look === "pressed" ? roles.pressed
        : look === "focus" ? roles.container
        : look === "hover" || look === "pointerPressed" ? Theme.fillStrong
        : look === "clickFocus" ? Theme.fillSelected
        : Theme.fillControl   // as Button: rest, a click's faint focus, hover, each a step up
    readonly property color ink: solid ? Theme.accentInk : Theme.text

    implicitWidth: Theme.px(360)
    implicitHeight: Theme.even(Theme.px(64))
    opacity: look === "disabled" ? 0.38 : 1
    focusPolicy: Qt.StrongFocus
    activeFocusOnTab: true
    Accessible.role: Accessible.CheckBox
    Accessible.name: label
    Accessible.description: detail
    Accessible.checkable: true
    Accessible.checked: checked

    // Return and Enter act on press (not on repeats); Space goes to the template, which clicks on release.
    function keyDown(e) {
        if (!e.isAutoRepeat) root.keyHeldDown = true
        if (!e.isAutoRepeat && root.enabled) root.toggled()
    }
    onClicked: toggled()
    onActiveFocusChanged: if (!activeFocus) keyHeldDown = false
    Keys.onReturnPressed: (e) => root.keyDown(e)
    Keys.onEnterPressed: (e) => root.keyDown(e)
    // A held Space comes as release and press pairs marked as repeats: kept from the template, so it is one press.
    Keys.onSpacePressed: (e) => { e.accepted = e.isAutoRepeat }
    Keys.onReleased: (e) => {
        if (!e.isAutoRepeat && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)) root.keyHeldDown = false
        if (e.key === Qt.Key_Space && e.isAutoRepeat) e.accepted = true
    }

    background: Rectangle {
        radius: Theme.shape.md
        color: root.fill
        Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
    }
    contentItem: Item {
        Rectangle {
            id: box
            anchors { left: parent.left; leftMargin: Theme.pad(18); verticalCenter: parent.verticalCenter }
            width: Theme.even(Theme.px(28)); height: width; radius: Theme.shape.sm
            color: root.checked ? Theme.accent : "transparent"
            border.width: Theme.even(Theme.px(2))
            border.color: root.checked ? Theme.accent : root.solid ? Theme.accentInk : Theme.textFaint
            Icon { anchors.centerIn: parent; visible: root.checked; name: "check"; size: Theme.even(Theme.px(20)); color: Theme.accentInk; stroke: 3 }
        }
        Label {
            anchors { left: box.right; leftMargin: Theme.pad(16); right: detailText.left; rightMargin: Theme.pad(16); verticalCenter: parent.verticalCenter }
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: root.label
            color: root.ink
            font.weight: Font.DemiBold
        }
        Label {
            id: detailText
            role: "caption"
            anchors { right: parent.right; rightMargin: Theme.pad(18); verticalCenter: parent.verticalCenter }
            visible: text !== ""
            width: text === "" ? 0 : Math.min(implicitWidth, parent.width * 0.55)
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideMiddle
            text: root.detail
            color: root.solid ? Qt.rgba(Theme.accentInk.r, Theme.accentInk.g, Theme.accentInk.b, 0.75) : Theme.textDim
        }
    }
}
