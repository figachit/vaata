pragma ComponentBehavior: Bound
import QtQuick

// The actions of a dialog, laid out one way everywhere. `actions` is [{text, action, danger, primary, hold, holdTime}]:
// the main action first, Cancel (action: null) last. One action is a single centered button; two are equal buttons side
// by side, the main one on the right (and Cancel on the left); more than two, or two whose labels do not fit half the
// width, are a stack with the main action on top. Only the main action turns amber, and only while it has the focus.
// A choice with hold: true is done by holding A (or the pointer) until its fill is full; a tap does nothing.
// A dialog that keeps the focus itself (Go to time) says which button its cursor is on with `highlighted`.
ListView {
    id: list
    property var actions: []
    property bool plain: false      // a list of equal items: the first is not the main action
    property int highlighted: -1
    signal picked(var action)

    // The longest label, measured with a real button, decides whether two of them fit side by side.
    readonly property string longest: actions.reduce(function(a, c) { return c.text.length > a.length ? c.text : a }, "")
    readonly property int n: actions.length   // (not ListView.count, which lags the model while the delegates are made)
    readonly property string mode: n <= 1 ? "single" : n === 2 && probe.implicitWidth <= Math.floor((width - Theme.pad(12)) / 2) ? "row" : "stack"
    readonly property real singleWidth: Math.max(Theme.px(200), probe.implicitWidth)
    // Neither a danger nor a hold action is where a dialog should start: the first safe one is.
    readonly property int firstFocus: {
        for (let i = 0; i < n; ++i) if (!actions[i].danger && !actions[i].hold) return i
        return 0
    }
    function focusFirst() { currentIndex = firstFocus; forceActiveFocus() }

    Button { id: probe; visible: false; text: list.longest; hint: "B"; hintOnDemand: true }   // (it only measures)
    orientation: mode === "stack" ? ListView.Vertical : ListView.Horizontal
    // Horizontal: the first action (the main one) sits on the right.
    layoutDirection: Qt.RightToLeft
    // (The margin sits at the start edge, which is the right one here: both sides, so one button is centered.)
    readonly property real sideMargin: mode === "single" ? Math.max(0, Theme.even((width - singleWidth) / 2)) : 0
    leftMargin: sideMargin
    rightMargin: sideMargin
    property real maxHeight: Infinity   // a longer stack scrolls, following the focus
    readonly property bool overflows: mode === "stack" && contentHeight > maxHeight
    height: mode === "stack" ? Math.min(contentHeight, maxHeight) : Theme.controlH
    clip: overflows
    highlightMoveDuration: Theme.move(Theme.dur.cursorWide)
    highlightMoveVelocity: -1
    layer.enabled: edges.active
    layer.effect: edges.effect
    EdgeMask { id: edges; view: list.overflows ? list : null; vertical: true }
    spacing: mode === "stack" ? Theme.pad(10) : Theme.pad(12)
    interactive: overflows
    keyNavigationEnabled: true
    keyNavigationWraps: mode === "stack"
    model: list.actions
    delegate: Button {
        id: choice
        required property var modelData
        required property int index
        readonly property bool hold: modelData.hold === true
        property real progress: 0
        width: list.mode === "stack" ? list.width : list.mode === "row" ? Theme.even(Math.floor((list.width - list.spacing) / 2)) : list.singleWidth
        text: modelData.text
        maxLabelWidth: width - 2 * sidePadding
        readonly property bool main: modelData.primary !== undefined ? modelData.primary : !list.plain && index === 0
        tone: modelData.danger === true ? "danger" : (activeFocus || selected) && main ? "accent" : "neutral"
        selected: list.highlighted === index
        // The gamepad glyph (B for Cancel, A for a hold) is shown only as extra help.
        hint: hold ? "A" : modelData.action === null ? "B" : ""
        hintOnDemand: true
        focus: ListView.isCurrentItem && list.highlighted < 0
        function choose() { list.picked(modelData.action) }
        function stopHold() { fill.stop(); progress = 0 }
        holdKeys: hold
        onKeyHeld: (repeat) => { if (!repeat) fill.restart() }
        onKeyReleased: stopHold()
        onActiveFocusChanged: if (!activeFocus) stopHold()
        // A click on a hold button does nothing: the pointer holds too (below).
        onActivated: if (!hold) choose()
        NumberAnimation { id: fill; target: choice; property: "progress"; from: 0; to: 1; duration: choice.modelData.holdTime || Theme.holdTime; onFinished: choice.choose() }
        // The hold's progress: the pill fills from the left.
        Rectangle {
            visible: choice.progress > 0
            height: parent.height
            width: Math.max(height, Math.round(parent.width * choice.progress))
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.28)
        }
        MouseArea {
            anchors.fill: parent
            enabled: choice.hold
            visible: choice.hold
            onPressed: { choice.forceActiveFocus(); fill.restart() }
            onReleased: choice.stopHold()
            onCanceled: choice.stopHold()
        }
    }
}
