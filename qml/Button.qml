import QtQuick

// Focusable pill button. Activated with Return/Enter or a click.
// `icon` is an Icon name ("play", "search", …); anything else is shown as
// text. Without `text` the button is a round icon button.
FocusScope {
    id: root
    property string text
    property string icon
    property bool primary: false
    property bool danger: false        // destructive action: red
    property bool checked: false
    property bool flat: false          // no background until focused/hovered
    property string tip                // label shown above an icon button after resting on it
    // How long focus or the pointer must rest before the tip shows: long
    // enough for a remote, so moving across controls (or opening them, which
    // focuses one) shows no labels. 0 for tips that carry a live value.
    property int tipDelay: 1200
    // A checked toggle that says its state with its icon's colour (Watched:
    // green ✓, Favorite: red ♥) instead of the accent ring.
    property color checkedTint: "transparent"
    readonly property bool tinted: checked && checkedTint.a > 0
    // Gamepad button that triggers this action ("A", "B", "Y", …). Shown as
    // the device's glyph in place of the icon, like button prompts in games.
    property string hint
    // Show the glyph only as extra help (after unexpected key presses, see
    // Main.qml); the icon is shown otherwise.
    property bool hintOnDemand: false
    readonly property bool hintShown: hint !== "" && !keyInjector.mouseActive && (!hintOnDemand || app.hintsShown)
    // Drawn as focused while keys are handled elsewhere (e.g. a dialog that
    // keeps focus itself).
    property bool selected: false
    readonly property bool lit: activeFocus || selected
    readonly property bool hovered: mouse.containsMouse && app.hoverAt(root)   // see app.hoverAt
    readonly property bool iconOnly: text === ""
    // For secondary buttons that shouldn't compete with the content (Home's
    // Search and Settings): a dim icon at rest, brighter on hover, and the
    // label slides out beside the icon only while focused.
    property bool subtle: false
    // (Its glyph hint, when shown, brings the label out too: "Y Search".)
    readonly property bool collapsed: subtle && !activeFocus && !hintShown
    signal activated()
    // A toggle button (Watched, Favorite, Search as…) answers in its own
    // sound when the user flips it: only soon after it was pressed, so a page
    // loading or refreshing its state stays quiet.
    property real pressedAt: 0
    onActivated: { pressedAt = Date.now(); sounds.play("activate") }   // a click too, not only A
    onCheckedChanged: if (Date.now() - pressedAt < 1500) sounds.play(checked ? "toggle-on" : "toggle-off")

    // One quick pop of the icon to confirm a toggle took effect (Details
    // calls it on Watched / Favorite). Skipped with Reduce motion: the
    // label and outline change still say it.
    function pulse() { if (!Theme.reduceMotion) pulseAnim.restart() }
    SequentialAnimation {
        id: pulseAnim
        NumberAnimation { target: iconItem; property: "scale"; to: 1.35; duration: 110; easing.type: Easing.OutCubic }
        NumberAnimation { target: iconItem; property: "scale"; to: 1; duration: 180; easing.type: Easing.InOutCubic }
    }

    // Touch or mouse: the pill dips the moment it's pressed, not on release.
    scale: mouse.pressed ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: Theme.move(100); easing.type: Easing.OutCubic } }

    implicitWidth: iconOnly || collapsed ? implicitHeight
                 : subtle ? row.x + row.implicitWidth + Theme.px(18)
                 : row.implicitWidth + Theme.px(36)
    implicitHeight: Theme.px(44)
    Behavior on implicitWidth { enabled: root.subtle; NumberAnimation { duration: Theme.move(200); easing.type: Easing.OutCubic } }
    // The label of a subtle button is cut off while the pill is narrow.
    clip: subtle
    activeFocusOnTab: true

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.lit ? (root.danger ? Theme.dangerFill : root.primary ? Theme.accent : Theme.text)
                                : root.hovered ? Theme.fillStrong
                                : root.flat ? "transparent"
                                : (root.primary ? Theme.fillSelected : Theme.fillControl)
        border.width: root.checked && !root.lit && !root.tinted ? Theme.px(2) : 0
        border.color: Theme.accent
        Behavior on color { ColorAnimation { duration: Theme.anim } }
    }

    // Matches the background drawn above: accent (primary), red (danger)
    // or the light pill of a focused plain button.
    readonly property color fg: root.lit ? (root.danger ? "white" : root.primary ? Theme.accentText : Theme.bg)
                                         : root.danger ? Theme.danger
                                         : root.subtle && !root.hovered ? Theme.textDim : Theme.text

    Row {
        id: row
        // A subtle button keeps its icon where it sits in the round pill
        // and lets the label grow to the right of it.
        x: root.subtle ? (root.implicitHeight - iconItem.size) / 2 : (parent.width - width) / 2
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.px(8)
        ButtonGlyph {
            visible: root.hintShown
            btn: root.hint
            size: Theme.px(22)
            anchors.verticalCenter: parent.verticalCenter
        }
        Icon {
            id: iconItem
            visible: !root.hintShown && root.icon !== "" && has(root.icon)
            name: root.icon
            // On the light focused pill the green is darkened to keep 3:1.
            color: !root.tinted ? root.fg : root.lit ? Qt.darker(root.checkedTint, 1.35) : root.checkedTint
            Behavior on color { ColorAnimation { duration: Theme.anim } }
            size: root.iconOnly ? Theme.px(24) : Theme.px(20)
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            visible: !root.hintShown && root.icon !== "" && !iconItem.visible
            text: root.icon
            color: root.fg
            font.pixelSize: Theme.fontBody
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            id: label
            visible: !root.iconOnly
            opacity: root.collapsed ? 0 : 1
            Behavior on opacity { enabled: root.subtle; NumberAnimation { duration: Theme.move(160) } }
            text: root.text
            color: root.fg
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
            font.weight: Font.DemiBold
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    readonly property bool tipWanted: tip !== "" && (activeFocus || hovered)
    property bool tipShown: false
    onTipWantedChanged: {
        if (!tipWanted) { tipTimer.stop(); tipShown = false }
        else if (tipDelay <= 0) tipShown = true
        else tipTimer.restart()
    }
    Timer { id: tipTimer; interval: root.tipDelay; onTriggered: root.tipShown = root.tipWanted }

    Rectangle {
        visible: opacity > 0
        opacity: root.tipShown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: root.tipShown ? 150 : 80 } }
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.top; bottomMargin: Theme.px(10) }
        width: tipText.implicitWidth + Theme.px(16)
        height: tipText.implicitHeight + Theme.px(8)
        radius: Theme.px(6)
        color: "#E6161A21"
        Text {
            id: tipText
            anchors.centerIn: parent
            text: root.tip
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSmall
            font.weight: Font.DemiBold
        }
    }

    // Auto-repeat is ignored: a held A that just opened a menu must not
    // press the menu's first button.
    Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) root.activated() }
    Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) root.activated() }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { root.forceActiveFocus(); root.activated() }
    }
}
