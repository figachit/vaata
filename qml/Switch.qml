import QtQuick
import QtQuick.Templates as T

// On/off in a Settings or panel row, on Qt Quick Controls' switch. It does not flip itself: the row binds `checked` to
// the setting and changes the setting on `clicked`, so the switch always shows the setting's real state. It takes no
// focus: the row keeps it, and A or Space on the row flips it.
T.Switch {
    id: root
    property string accessibleName
    readonly property bool hoverLook: hovered && app.hoverAt(root)
    // The state drawn, as Button's: the gallery pins one with previewState ("rest", "hover", "pressed", "disabled").
    // Focus is the row's (the switch takes none), so it has no look here.
    property string previewState: ""
    readonly property string look: previewState !== "" ? previewState : !enabled ? "disabled"
                                 : pressed ? "pressed" : hoverLook ? "hover" : "rest"
    // Off: a white wash that firms up on hover and press. On: the accent, lighter on hover, the accent's pressed shade
    // when pressed (Theme.toneRoles). Disabled fades the whole switch, keeping on and off apart.
    readonly property color trackColor: checked
        ? (look === "pressed" ? Theme.toneRoles("accent").pressed : look === "hover" ? Qt.tint(Theme.accent, Qt.rgba(1, 1, 1, 0.15)) : Theme.accent)
        : (look === "pressed" ? Qt.rgba(1, 1, 1, 0.42) : look === "hover" ? Qt.rgba(1, 1, 1, 0.34) : Theme.track)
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
        opacity: root.look === "disabled" ? 0.38 : 1
        color: root.trackColor
        Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
        Rectangle {
            width: Theme.px(24); height: width; radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            x: thumbSpring.value
            Spring { id: thumbSpring; target: root.checked ? root.width - Theme.px(24) - Theme.px(2) : Theme.px(2); stiffness: Theme.spatialFast.stiffness; damping: Theme.spatialFast.damping; epsilon: 0.1 }
            color: "white"
            scale: dip.value
            Spring { id: dip; target: root.look === "pressed" ? 0.92 : 1; stiffness: Theme.spatialFast.stiffness; damping: Theme.spatialFast.damping }
        }
    }
    HoverHandler { cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
}
