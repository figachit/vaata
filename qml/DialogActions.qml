pragma ComponentBehavior: Bound
import QtQuick

ListView {
    id: list
    property var actions: []
    property bool plain: false
    property int highlighted: -1
    signal picked(var action)

    readonly property string longest: actions.reduce(function(a, c) { return c.text.length > a.length ? c.text : a }, "")
    readonly property int n: actions.length   // not ListView.count, which lags while the delegates are made
    readonly property string mode: n <= 1 ? "single" : n === 2 && probe.implicitWidth <= Math.floor((width - Theme.pad(12)) / 2) ? "row" : "stack"
    readonly property real singleWidth: Math.max(Theme.px(200), probe.implicitWidth)
    readonly property int firstFocus: {
        for (let i = 0; i < n; ++i) if (!actions[i].danger && !actions[i].hold) return i
        return 0
    }
    function focusFirst() { currentIndex = firstFocus; forceActiveFocus() }

    Button { id: probe; visible: false; text: list.longest; hint: "B"; hintOnDemand: true }   // it only measures
    orientation: mode === "stack" ? ListView.Vertical : ListView.Horizontal
    layoutDirection: Qt.RightToLeft
    // Both sides, so one button is centred.
    readonly property real sideMargin: mode === "single" ? Math.max(0, Theme.even((width - singleWidth) / 2)) : 0
    leftMargin: sideMargin
    rightMargin: sideMargin
    property real maxHeight: Infinity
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
        hint: hold ? "A" : modelData.action === null ? "B" : ""
        hintOnDemand: true
        focus: ListView.isCurrentItem && list.highlighted < 0
        function choose() { list.picked(modelData.action) }
        function stopHold() { fill.stop(); progress = 0 }
        holdKeys: hold
        onKeyHeld: (repeat) => { if (!repeat) fill.restart() }
        onKeyReleased: stopHold()
        onActiveFocusChanged: if (!activeFocus) stopHold()
        onActivated: if (!hold) choose()
        NumberAnimation { id: fill; target: choice; property: "progress"; from: 0; to: 1; duration: choice.modelData.holdTime || Theme.holdTime; onFinished: choice.choose() }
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
