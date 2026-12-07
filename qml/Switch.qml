import QtQuick
import QtQuick.Templates as T

// On/off in a Settings or panel row, on Qt Quick Controls' switch. It does not flip itself: the row binds `checked` to
// the setting and changes the setting on `clicked`, so the switch always shows the setting's real state. It takes no
// focus: the row keeps it, and A or Space on the row flips it.
T.Switch {
    id: root
    property string accessibleName
    readonly property bool hoverLook: hovered && app.hoverAt(root)
    checkable: false
    focusPolicy: Qt.NoFocus
    hoverEnabled: true
    padding: 0
    implicitWidth: Theme.px(48)
    implicitHeight: Theme.px(28)
    Accessible.role: Accessible.CheckBox
    Accessible.name: accessibleName
    Accessible.checkable: true
    Accessible.checked: checked

    indicator: Rectangle {
        width: root.width
        height: root.height
        radius: height / 2
        color: root.checked ? Theme.accent : root.hoverLook ? Theme.fillStrong : Theme.track
        Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
        Rectangle {
            width: Theme.px(24); height: width; radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            x: root.checked ? parent.width - width - Theme.px(2) : Theme.px(2)
            Behavior on x { NumberAnimation { duration: Theme.move(140); easing.type: Easing.OutCubic } }
            color: "white"
            scale: root.pressed ? 0.92 : 1
        }
    }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
}
