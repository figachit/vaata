import QtQuick
import QtQuick.Templates as T

// Focusable pill button on Qt Quick Controls' button (hover, pressed, Space, the screen-reader role come from it).
// Activated with a click, Space, Return or Enter. `icon.name` is an Icon name ("play", "search", …); anything else is
// shown as text. Without `text` the button is a round icon button.
T.AbstractButton {
    id: root
    property bool primary: false
    property bool danger: false        // destructive action: red
    // Destructive but quiet: neutral at rest, red text on hover, red while pressed (a Remove button in a list row).
    property bool quietDanger: false
    property real iconSize: iconOnly ? Theme.px(24) : Theme.px(20)
    property real iconStroke: 2        // outline width of the icon (on its 24 grid)
    property color restFill: Theme.fillControl   // the resting background (a button over artwork can be darker)
    property bool flat: false          // no background until focused/hovered
    property string tip                // label shown above an icon button after resting on it
    // How long focus or the pointer rests before the tip shows: long enough that moving across controls shows no labels. 0 for tips that carry a live value.
    property int tipDelay: 1200
    // A checked toggle that says its state with its icon's colour (Watched:
    // green ✓, Favorite: red ♥) instead of the accent ring.
    property color checkedTint: "transparent"
    readonly property bool tinted: checked && checkedTint.a > 0
    // Gamepad button that triggers this action ("A", "B", "Y", …). Shown as
    // the device's glyph in place of the icon, like button prompts in games.
    property string hint
    // The icon turns while something is under way (a search being answered). Still with Reduce motion.
    property bool spinIcon: false
    // Show the glyph only as extra help (after unexpected key presses, see
    // Main.qml); the icon is shown otherwise.
    property bool hintOnDemand: false
    readonly property bool hintShown: hint !== "" && !keyInjector.mouseActive && (!hintOnDemand || app.hintsShown)
    // Drawn as focused while keys are handled elsewhere (e.g. a dialog that
    // keeps focus itself).
    property bool selected: false
    // The full focus look: focused by keys or the controller (not by a click or a tap), or drawn as focused.
    readonly property bool keyLit: (activeFocus && !keyInjector.mouseActive) || selected
    // Focused by a click or a tap: a faint fill, so what A or Space would press stays visible.
    readonly property bool clickLit: activeFocus && !keyLit
    // Qt's hover stays on after a tap on the Deck (Steam turns taps into clicks that jump the pointer): ask where the
    // pointer really is.
    readonly property bool hoverLook: hovered && app.hoverAt(root)
    readonly property bool iconOnly: text === ""
    // What a screen reader says for an icon button with no tip.
    property string accessibleName
    Accessible.role: Accessible.Button
    Accessible.name: text || tip || accessibleName
    // In the player Space plays and pauses, also while a control has focus: the button passes it on instead.
    property bool spaceActivates: true
    signal spacePassed()
    // For secondary buttons that shouldn't compete with the content (Home's
    // Search and Settings): a dim icon at rest, brighter on hover, and the
    // label slides out beside the icon only while focused.
    property bool subtle: false
    property bool dimResting: true     // a subtle button's icon is dim at rest (off: full white, over artwork)
    // (Its glyph hint, when shown, brings the label out too: "Y Search".)
    readonly property bool collapsed: subtle && !activeFocus && !hintShown
    signal activated()
    // A toggle answers with its own sound when flipped, only soon after a press, so a page refreshing its state stays quiet.
    property real pressedAt: 0
    // A click counts too, not only A.
    onActivated: { pressedAt = Date.now(); sounds.play("activate") }
    // A click or Space (the template's): give the focus, as A would leave it here (unless the button takes none), then act.
    onClicked: { if (root.focusPolicy !== Qt.NoFocus) root.forceActiveFocus(); root.activated() }
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    padding: 0
    onCheckedChanged: if (Date.now() - pressedAt < 1500) sounds.play(checked ? "toggle-on" : "toggle-off")

    // One quick pop of the icon confirms a toggle. Skipped with Reduce motion; the label and outline still say it.
    function pulse() { if (!Theme.reduceMotion) pulseAnim.restart() }
    SequentialAnimation {
        id: pulseAnim
        NumberAnimation { target: iconItem; property: "scale"; to: 1.35; duration: 110; easing.type: Easing.OutCubic }
        NumberAnimation { target: iconItem; property: "scale"; to: 1; duration: 180; easing.type: Easing.InOutCubic }
    }

    // Touch, mouse or Space: the pill dips the moment it's pressed, not on release.
    scale: pressed ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: Theme.move(100); easing.type: Easing.OutCubic } }

    implicitWidth: iconOnly || collapsed ? implicitHeight
                 : subtle ? row.x + row.implicitWidth + Theme.pad(18)
                 : row.implicitWidth + 2 * Theme.pad(18)
    implicitHeight: Theme.controlH
    Behavior on implicitWidth { enabled: root.subtle; NumberAnimation { duration: Theme.move(200); easing.type: Easing.OutCubic } }
    // The label of a subtle button is cut off while the pill is narrow.
    clip: subtle

    background: Rectangle {
        radius: height / 2
        color: root.keyLit ? (root.danger ? Theme.dangerFill : root.primary ? Theme.accent : Theme.text)
                                : root.quietDanger && root.pressed ? Theme.dangerFill
                                : root.hoverLook ? Theme.fillStrong
                                : root.clickLit ? Theme.fillSelected
                                : root.flat ? "transparent"
                                : (root.primary ? Theme.fillSelected : root.restFill)
        border.width: root.checked && !root.keyLit && !root.tinted ? Theme.px(2) : 0
        border.color: Theme.accent
        Behavior on color { ColorAnimation { duration: Theme.anim } }
    }

    // Matches the background drawn above: accent (primary), red (danger)
    // or the light pill of a focused plain button.
    readonly property color fg: root.keyLit ? (root.danger ? "white" : root.primary ? Theme.accentText : Theme.bg)
                                         : root.quietDanger && root.pressed ? "white"
                                         : root.danger || (root.quietDanger && root.hoverLook) ? Theme.danger
                                         : (root.subtle && root.dimResting || root.quietDanger && root.iconOnly) && !root.hoverLook ? Theme.textDim : Theme.text
    // The label and glyph follow the pill's colour with the same animation, so they never show another state mid-way.
    property color fgNow: fg
    Behavior on fgNow { ColorAnimation { duration: Theme.anim } }
    // On the light focused pill the green is darkened to keep 3:1.
    readonly property color iconTarget: !tinted ? fg : keyLit ? Qt.darker(checkedTint, 1.35) : checkedTint
    property color iconNow: iconTarget
    Behavior on iconNow { ColorAnimation { duration: Theme.anim } }

    contentItem: Item {
    Row {
        id: row
        // A subtle button keeps its icon where it sits in the round pill
        // and lets the label grow to the right of it.
        x: root.subtle ? Math.round((root.implicitHeight - iconItem.size) / 2) : Math.round((parent.width - width) / 2)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.pad(8)
        ButtonGlyph {
            visible: root.hintShown
            btn: root.hint
            size: Theme.px(22)
            anchors.verticalCenter: parent.verticalCenter
        }
        Icon {
            id: iconItem
            visible: !root.hintShown && root.icon.name !== "" && iconItem.has(root.icon.name)
            name: root.icon.name
            color: root.iconNow
            size: root.iconSize
            stroke: root.iconStroke
            anchors.verticalCenter: parent.verticalCenter
            NumberAnimation on rotation { running: root.spinIcon && !Theme.reduceMotion; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
            Connections { target: root; function onSpinIconChanged() { if (!root.spinIcon) iconItem.rotation = 0 } }
        }
        Text {
            visible: !root.hintShown && root.icon.name !== "" && !iconItem.visible
            text: root.icon.name
            color: root.fgNow
            font.pixelSize: Theme.fontBody
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            id: label
            visible: !root.iconOnly
            opacity: root.collapsed ? 0 : 1
            Behavior on opacity { enabled: root.subtle; NumberAnimation { duration: Theme.move(160) } }
            text: root.text
            color: root.fgNow
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
            font.weight: Font.DemiBold
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    }

    readonly property bool tipWanted: tip !== "" && (activeFocus || hoverLook)
    property bool tipShown: false
    onTipWantedChanged: {
        if (!tipWanted) { tipTimer.stop(); tipShown = false }
        else if (tipDelay <= 0) tipShown = true
        else tipTimer.restart()
    }
    Timer { id: tipTimer; interval: root.tipDelay; onTriggered: root.tipShown = root.tipWanted }

    // The tip is the button's name, set under it as a caption. `tipLeft` starts it at the button's left edge (a long one at the screen's edge runs inwards).
    property bool tipLeft: false
    property real tipGap: Theme.pad(8)    // from the button; a larger button overhangs its row, so it takes less and its label shares the others' line
    Text {
        id: tipText
        visible: opacity > 0
        opacity: root.tipShown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.move(root.tipShown ? 160 : 80) } }
        x: root.tipLeft ? 0 : Math.round((root.width - width) / 2)
        y: root.height + root.tipGap
        text: root.tip
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontCaption
        font.weight: Font.DemiBold
        style: Text.Raised
        styleColor: Theme.textShadow
    }

    // Auto-repeat is ignored: a held A that opened a menu must not press its first button. With `holdKeys`, the keys report the press (with repeats) and the release instead, for buttons that act while held. A click still activates.
    property bool holdKeys: false
    signal keyHeld(bool autoRepeat)
    signal keyReleased()
    function keyDown(e) {
        if (root.holdKeys) root.keyHeld(e.isAutoRepeat)
        else if (!e.isAutoRepeat) root.activated()
    }
    // Return and Enter are the app's (Qt's buttons take Space only); Space goes to the template unless passed on.
    Keys.onReturnPressed: (e) => root.keyDown(e)
    Keys.onEnterPressed: (e) => root.keyDown(e)
    // A held Space comes as release and press pairs marked as repeats: they are kept from the template, which would
    // click on each, so a held Space is one press. On a button that acts while held, Space is held like Enter.
    readonly property bool spaceHolds: holdKeys && spaceActivates
    Keys.onSpacePressed: (e) => {
        if (root.spaceHolds) { root.keyDown(e); e.accepted = true; return }
        e.accepted = e.isAutoRepeat || !root.spaceActivates
        if (!root.spaceActivates && !e.isAutoRepeat) root.spacePassed()
    }
    Keys.onReleased: (e) => {
        if (e.key === Qt.Key_Space && (e.isAutoRepeat || !root.spaceActivates)) e.accepted = true
        else if (root.holdKeys && !e.isAutoRepeat
                && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || (root.spaceHolds && e.key === Qt.Key_Space))) {
            root.keyReleased()
            e.accepted = true
        }
    }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
}
