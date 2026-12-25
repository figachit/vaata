import QtQuick
import QtQuick.Shapes

// Focusable pill button on Qt Quick Controls' button (hover, pressed, Space, the screen-reader role come from it).
// Activated with a click, Space, Return or Enter. `icon.name` is an Icon name ("play", "search", …); anything else is
// shown as text. Without `text` the button is a round icon button.
Pressable {
    id: root
    // The colour family: "neutral", "accent" (the main action) or "danger" (destructive). Every tone has the same states.
    property string tone: "neutral"
    // No fill at rest (over artwork, a Remove in a list row); the states are the tone's as usual.
    property bool quiet: false
    property real iconSize: iconOnly ? Theme.px(24) : Theme.px(20)
    property real iconStroke: 2        // outline width of the icon (on its 24 grid)
    property color restFill: Theme.fillControl   // the resting background (a button over artwork can be darker)
    property string tip                // label shown under the button after resting on it
    // How long focus or the pointer rests before the tip shows: long enough that moving across controls shows no labels. 0 for tips that carry a live value.
    property int tipDelay: 1200
    // The icon's own colour (Watched: green ✓, Favorite: red ♥); unset, it follows the label. On the light focused pill it
    // is darkened until it reads (3:1).
    property color iconColor: "transparent"
    // Gamepad button that triggers this action ("A", "B", "Y", …). Shown as
    // the device's glyph in place of the icon, like button prompts in games.
    property string hint
    // Something is under way (a search being answered): a spinner in place of the icon, and presses do nothing.
    property bool busy: false
    // Show the glyph only as extra help (after unexpected key presses, see
    // Main.qml); the icon is shown otherwise.
    property bool hintOnDemand: false
    readonly property bool hintShown: hint !== "" && !keyInjector.mouseActive && (!hintOnDemand || app.hintsShown)
    // A round button (IconButton): its text is its name, shown only when revealLabel brings it out.
    property bool round: false
    readonly property bool iconOnly: text === "" || (round && !revealLabel)
    // What a screen reader says for an icon button with no text or tip.
    property string accessibleName
    Accessible.name: text || tip || accessibleName
    // A round button whose label slides out beside the icon while focused or under the pointer (Home's Search and
    // Settings), with a dim icon at rest.
    property bool revealLabel: false
    property bool dimResting: true     // the icon is dim at rest (off: full white, over artwork)
    // (Its glyph hint, when shown, brings the label out too: "Y Search".)
    readonly property bool collapsed: revealLabel && !hintShown && (look === "rest" || look === "disabled")
    signal activated()
    // A toggle answers with its own sound when flipped, only soon after a press, so a page refreshing its state stays quiet.
    property real pressedAt: 0
    // A click counts too, not only A.
    onActivated: { pressedAt = Date.now(); sounds.play("activate") }
    // A click or Space (the template's): give the focus, as A would leave it here (unless the button takes none), then act.
    onClicked: { if (root.focusPolicy !== Qt.NoFocus) root.forceActiveFocus(); if (!root.busy) root.activated() }
    focusPolicy: Qt.StrongFocus
    onCheckedChanged: if (Date.now() - pressedAt < 1500) sounds.play(checked ? "toggle-on" : "toggle-off")

    // The state drawn is `look` (Pressable): pressed by the keys or while focused is the tone's pill a step darker; pressed
    // by a pointer elsewhere is the hover fill (red for danger), with the dip.
    // Checked is drawn with the tone's tint (see Theme.checkedFill), unless the icon has its own colour: then the icon
    // says it (Watched, Favorite) and the pill looks as unchecked.
    readonly property bool checkedLook: checked && iconColor.a === 0
    readonly property var roles: Theme.toneRoles(checkedLook ? Theme.checkedTone(tone) : tone)
    readonly property color checkedText: Theme.checkedText(tone)
    // The tone's solid pill: focused, or pressed while focused.
    readonly property bool solid: look === "focus" || look === "pressed"
    readonly property bool danger: tone === "danger"

    // One quick pop of the icon confirms a toggle. Skipped with Reduce motion; the label and outline still say it.
    function pulse() { if (!Theme.reduceMotion) pulseAnim.restart() }
    SequentialAnimation {
        id: pulseAnim
        NumberAnimation { target: iconItem; property: "scale"; to: 1.35; duration: Theme.dur.exitQuick; easing.type: Easing.OutCubic }
        NumberAnimation { target: iconItem; property: "scale"; to: 1; duration: Theme.dur.enter; easing.type: Easing.InOutCubic }
    }

    // Any press dips the pill the moment it's pressed, not on release.
    scale: dip.value
    Spring { id: dip; target: look === "pressed" || look === "pointerPressed" ? 0.97 : 1; stiffness: Theme.spatialFast.stiffness; damping: Theme.spatialFast.damping }

    implicitWidth: iconOnly || collapsed ? implicitHeight
                 : revealLabel ? row.x + row.implicitWidth + sidePadding
                 : row.implicitWidth + 2 * sidePadding
    property real sidePadding: Theme.pad(18)   // between the edge and the content, each side
    // The label is cut with an ellipsis past this (a button whose width is given).
    property real maxLabelWidth: Infinity
    readonly property alias labelWidth: label.width
    property bool caps: false                  // the label in bold capitals (Home's tabs)
    property Component trailing: null           // drawn after the label (a tab's count chip)
    implicitHeight: Theme.controlH
    Behavior on implicitWidth { enabled: root.revealLabel; NumberAnimation { duration: Theme.move(Theme.dur.change); easing.type: Easing.OutCubic } }
    // The label of a revealLabel button is cut off while the pill is narrow.
    clip: revealLabel

    background: Rectangle {
        radius: height / 2
        color: root.checkedLook && !root.solid ? Theme.checkedFill(root.look, root.tone)
             : root.look === "disabled" ? (root.quiet ? Theme.clear : Qt.rgba(1, 1, 1, 0.05))
             : root.look === "pressed" ? root.roles.pressed
             : root.look === "focus" ? root.roles.container
             : root.look === "pointerPressed" ? (root.danger ? root.roles.container : Theme.fillStrong)
             : root.look === "hover" ? Theme.fillStrong
             : root.look === "clickFocus" ? Theme.fillSelected
             : root.quiet ? Theme.clear
             : root.tone === "accent" ? Theme.fillSelected : root.restFill
        Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
    }

    // The label's colour for the state, matching the pill drawn above.
    // A dim label at rest (a revealLabel button's icon; the tabs that are not selected).
    property bool dimRest: revealLabel && dimResting
    readonly property color fg: root.checkedLook && root.look === "disabled" ? Qt.rgba(root.checkedText.r, root.checkedText.g, root.checkedText.b, 0.4)
                              : root.look === "disabled" ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.38)
                              : root.solid ? root.roles.on
                              : root.checkedLook ? root.checkedText
                              : root.look === "pointerPressed" ? (root.danger ? "white" : Theme.text)
                              : root.look === "hover" ? root.roles.rest
                              : root.dimRest ? Theme.textDim
                              : root.roles.rest
    // The label and glyph follow the pill's colour with the same animation, so they never show another state mid-way.
    property color fgNow: fg
    Behavior on fgNow { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
    readonly property color iconTarget: root.iconColor.a === 0 || root.look === "disabled" ? fg
                                      : root.solid ? root.readable(root.iconColor, root.look === "pressed" ? root.roles.pressed : root.roles.container)
                                      : root.iconColor
    property color iconNow: iconTarget
    Behavior on iconNow { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
    // Darkened until it reaches 3:1 on the pill.
    function readable(c, on) {
        let out = c
        for (let i = 0; i < 6 && Theme.contrast(out, on) < 3; ++i) out = Qt.darker(out, 1.2)
        return out
    }

    contentItem: Item {
    Row {
        id: row
        // A revealLabel button keeps its icon where it sits in the round pill
        // and lets the label grow to the right of it.
        x: root.revealLabel ? Math.round((root.implicitHeight - iconItem.size) / 2) : Math.round((parent.width - width) / 2)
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
            visible: !root.hintShown && !root.busy && root.icon.name !== "" && iconItem.has(root.icon.name)
            name: root.icon.name
            color: root.iconNow
            size: root.iconSize
            stroke: root.iconStroke
            anchors.verticalCenter: parent.verticalCenter
        }
        // Busy: a turning arc where the icon is. It turns with Reduce motion too, as it says that work goes on.
        // Made only for a busy button: most never are.
        Loader {
            active: root.busy && !root.hintShown
            visible: active
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: Shape {
                objectName: "busyArc"
                implicitWidth: root.iconSize; implicitHeight: root.iconSize
                preferredRendererType: Shape.CurveRenderer
                NumberAnimation on rotation { running: root.visible; from: 0; to: 360; duration: Theme.dur.spin; loops: Animation.Infinite }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: root.fgNow
                    strokeWidth: Math.max(2, Math.round(root.iconSize / 10))
                    capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: root.iconSize / 2; centerY: root.iconSize / 2; radiusX: root.iconSize * 0.38; radiusY: root.iconSize * 0.38; startAngle: 0; sweepAngle: 270 }
                }
            }
        }
        Label {
            visible: !root.hintShown && !root.busy && root.icon.name !== "" && !iconItem.has(root.icon.name)
            text: root.icon.name
            color: root.fgNow
            role: "body"
            anchors.verticalCenter: parent.verticalCenter
        }
        CapText {
            id: label
            visible: !root.iconOnly
            opacity: root.collapsed ? 0 : 1
            Fade on opacity { enabled: root.revealLabel; duration: Theme.dur.enterQuick }
            text: root.text
            width: Math.min(implicitWidth, root.maxLabelWidth)
            elide: Text.ElideRight
            color: root.fgNow
            role: "body"
            font.weight: root.caps ? Font.Bold : Font.DemiBold
            upper: root.caps
            anchors.verticalCenter: parent.verticalCenter
        }
        Loader {
            active: root.trailing !== null
            // A trailing item with no width (a tab with no count) takes no room, spacing included. Width, not its own
            // visible: that follows this Loader's, and it could never come back.
            visible: item !== null && (item as Item).width > 0
            sourceComponent: root.trailing
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    }

    readonly property bool tipWanted: tip !== "" && (activeFocus || hoverLook || (previewState !== "" && previewState !== "rest"))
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
    Label {
        id: tipText
        role: "caption"
        visible: opacity > 0
        opacity: root.tipShown ? 1 : 0
        Fade on opacity { duration: root.tipShown ? Theme.dur.enterQuick : Theme.anim }
        x: root.tipLeft ? 0 : Math.round((root.width - width) / 2)
        y: root.height + root.tipGap
        text: root.tip
        color: Theme.text
        font.weight: Font.DemiBold
        style: Text.Raised
        styleColor: Theme.textShadow
    }

    // Auto-repeat is ignored: a held A that opened a menu must not press its first button. With `holdKeys`, the keys report the press (with repeats) and the release instead, for buttons that act while held. A click still activates.
    property bool holdKeys: false
    signal keyHeld(bool autoRepeat)
    signal keyReleased()
    function keyDown(e) {
        if (!e.isAutoRepeat) root.keyHeldDown = true
        if (root.holdKeys) root.keyHeld(e.isAutoRepeat)
        else if (!e.isAutoRepeat && !root.busy) root.activated()
    }
    onActiveFocusChanged: if (!activeFocus) keyHeldDown = false
    // Return and Enter are the app's (Qt's buttons take Space only); Space goes to the template.
    Keys.onReturnPressed: (e) => root.keyDown(e)
    Keys.onEnterPressed: (e) => root.keyDown(e)
    // A held Space comes as release and press pairs marked as repeats: they are kept from the template, which would
    // click on each, so a held Space is one press. On a button that acts while held, Space is held like Enter.
    Keys.onSpacePressed: (e) => {
        if (root.holdKeys) { root.keyDown(e); e.accepted = true; return }
        e.accepted = e.isAutoRepeat
    }
    Keys.onReleased: (e) => {
        if (!e.isAutoRepeat && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)) root.keyHeldDown = false
        if (e.key === Qt.Key_Space && e.isAutoRepeat && !root.holdKeys) e.accepted = true
        else if (root.holdKeys && !e.isAutoRepeat && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space)) {
            root.keyReleased()
            e.accepted = true
        }
    }
}
