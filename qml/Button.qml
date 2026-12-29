import QtQuick
import QtQuick.Shapes

Pressable {
    id: root
    property string tone: "neutral"
    property bool quiet: false
    property real iconSize: iconOnly ? Theme.px(24) : Theme.px(20)
    property real iconStroke: 2
    property color restFill: Theme.fillControl
    property string tip
    // Long, so moving across controls shows no labels.
    property int tipDelay: 1200
    property color iconColor: "transparent"
    property string hint
    property bool busy: false
    property bool hintOnDemand: false
    readonly property bool hintShown: hint !== "" && !keyInjector.mouseActive && (!hintOnDemand || app.hintsShown)
    property bool round: false
    readonly property bool iconOnly: text === "" || (round && !revealLabel)
    property string accessibleName
    Accessible.name: text || tip || accessibleName
    property bool revealLabel: false
    property bool dimResting: true
    readonly property bool collapsed: revealLabel && !hintShown && (look === "rest" || look === "disabled")
    signal activated()
    // Only soon after a press: a page refreshing its state stays quiet.
    property real pressedAt: 0
    onActivated: { pressedAt = Date.now(); sounds.play("activate") }
    onClicked: { if (root.focusPolicy !== Qt.NoFocus) root.forceActiveFocus(); if (!root.busy) root.activated() }
    focusPolicy: Qt.StrongFocus
    onCheckedChanged: if (Date.now() - pressedAt < 1500) sounds.play(checked ? "toggle-on" : "toggle-off")

    // With an icon of its own colour, the icon shows the state, not the pill.
    readonly property bool checkedLook: checked && iconColor.a === 0
    readonly property var roles: Theme.toneRoles(checkedLook ? Theme.checkedTone(tone) : tone)
    readonly property color checkedText: Theme.checkedText(tone)
    readonly property bool solid: look === "focus" || look === "pressed"
    readonly property bool danger: tone === "danger"

    function pulse() { if (!Theme.reduceMotion) pulseAnim.restart() }
    SequentialAnimation {
        id: pulseAnim
        NumberAnimation { target: iconItem; property: "scale"; to: 1.35; duration: Theme.dur.exitQuick; easing.type: Easing.OutCubic }
        NumberAnimation { target: iconItem; property: "scale"; to: 1; duration: Theme.dur.enter; easing.type: Easing.InOutCubic }
    }

    scale: dip.value
    Spring { id: dip; target: look === "pressed" || look === "pointerPressed" ? 0.97 : 1; stiffness: Theme.spatialFast.stiffness; damping: Theme.spatialFast.damping }

    implicitWidth: iconOnly || collapsed ? implicitHeight
                 : revealLabel ? row.x + row.implicitWidth + sidePadding
                 : row.implicitWidth + 2 * sidePadding
    property real sidePadding: Theme.pad(18)
    property real maxLabelWidth: Infinity
    readonly property alias labelWidth: label.width
    property bool caps: false
    property Component trailing: null
    implicitHeight: Theme.controlH
    Behavior on implicitWidth { enabled: root.revealLabel; NumberAnimation { duration: Theme.move(Theme.dur.change); easing.type: Easing.OutCubic } }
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

    property bool dimRest: revealLabel && dimResting
    readonly property color fg: root.checkedLook && root.look === "disabled" ? Qt.rgba(root.checkedText.r, root.checkedText.g, root.checkedText.b, 0.4)
                              : root.look === "disabled" ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.38)
                              : root.solid ? root.roles.on
                              : root.checkedLook ? root.checkedText
                              : root.look === "pointerPressed" ? (root.danger ? "white" : Theme.text)
                              : root.look === "hover" ? root.roles.rest
                              : root.dimRest ? Theme.textDim
                              : root.roles.rest
    // Same animation as the pill, so they never show another state mid-way.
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
        // Turns with Reduce motion too: it says that work goes on.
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
            // Not its visible: that follows this Loader's, and it could never come back.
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

    property bool tipLeft: false
    property real tipGap: Theme.pad(8)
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

    // A held A that opened a menu must not press its first button.
    property bool holdKeys: false
    signal keyHeld(bool autoRepeat)
    signal keyReleased()
    function keyDown(e) {
        if (!e.isAutoRepeat) root.keyHeldDown = true
        if (root.holdKeys) root.keyHeld(e.isAutoRepeat)
        else if (!e.isAutoRepeat && !root.busy) root.activated()
    }
    onActiveFocusChanged: {
        if (activeFocus || !keyHeldDown) return
        keyHeldDown = false
        if (holdKeys) keyReleased()   // the real release goes to another item
    }
    // Qt's buttons take Space only.
    Keys.onReturnPressed: (e) => root.keyDown(e)
    Keys.onEnterPressed: (e) => root.keyDown(e)
    // A held Space comes as release and press pairs: the template would click on each.
    Keys.onSpacePressed: (e) => {
        if (root.holdKeys) { root.keyDown(e); e.accepted = true; return }
        e.accepted = e.isAutoRepeat
    }
    Keys.onReleased: (e) => {
        if (!e.isAutoRepeat && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)) root.keyHeldDown = false
        if (e.key === Qt.Key_Space && e.isAutoRepeat && !root.holdKeys) e.accepted = true
        else if (root.holdKeys && !e.isAutoRepeat && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space)) {
            root.keyHeldDown = false
            root.keyReleased()
            e.accepted = true
        }
    }
}
