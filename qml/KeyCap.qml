import QtQuick

// One key of the on-screen keyboard, on Pressable. The keyboard owns the focus (the D-pad moves a cursor over the keys),
// so a key is told it is `cur` (Pressable's `selected`) and never takes focus itself. `on` sits over the states: Shift
// while it is active, in the same neutral checked wash as any other toggle.
Pressable {
    id: key
    property string label
    property string iconName
    property bool showLabel: iconName === ""
    property real labelSize: Theme.fontBody
    // The controller button that does the same (X deletes, Y types a space): drawn in the corner while hints show.
    property string shortcut
    property alias cur: key.selected
    property bool on: false

    readonly property color fill: look === "focus" ? Theme.text
        : on ? Theme.checkedFill(isPressed ? "pointerPressed" : look, "neutral")
        : isPressed ? Theme.fillStrong : look === "hover" ? Theme.fillSelected : Theme.fillSubtle
    readonly property color ink: look === "focus" ? Theme.bg : Theme.text

    focusPolicy: Qt.NoFocus
    Accessible.name: label !== "" ? label : iconName
    // Dips under the finger, so a tap registers before the key types.
    scale: dip.value
    Spring { id: dip; target: isPressed ? 0.94 : 1; stiffness: Theme.spatialFast.stiffness; damping: Theme.spatialFast.damping }
    background: Rectangle {
        radius: Theme.shape.sm
        color: key.fill
        Behavior on color { ColorAnimation { duration: Theme.move(Theme.anim); easing.type: Easing.OutCubic } }
    }

    // Loaded only on the keys that have one.
    Loader {
        id: glyph
        active: key.shortcut !== ""
        visible: active && app.hintsShown && !keyInjector.mouseActive
        anchors { top: parent.top; right: parent.right; margins: Theme.pad(4) }
        z: 1
        sourceComponent: ButtonGlyph { btn: key.shortcut; size: Theme.px(15) }
    }
    Row {
        // Leave room for the corner glyph on narrow keys.
        anchors { horizontalCenter: parent.horizontalCenter; horizontalCenterOffset: glyph.visible ? -Theme.px(4) : 0; verticalCenter: parent.verticalCenter }
        spacing: Theme.pad(6)
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            visible: key.iconName !== ""
            name: key.iconName
            size: Theme.px(22)
            color: key.ink
        }
        CapText {
            anchors.verticalCenter: parent.verticalCenter
            visible: key.showLabel
            text: key.label
            color: key.ink
            font.family: Theme.font
            font.pixelSize: key.labelSize
            font.weight: Font.DemiBold
        }
    }
}
