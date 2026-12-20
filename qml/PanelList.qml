import QtQuick

// The rows of one side panel page. `rows` is an array of descriptors:
// { id, kind, label, detail, value, selected, adjustable, chevron }. `kind` is
// "header", "separator" or "info" for rows focus skips; anything else is
// focusable. label, detail, value and selected may be functions, so a row
// follows the setting it shows without the list being rebuilt.
// Up/Down move (only highlights), A emits activated(), ◀▶ emit adjusted().
FocusScope {
    id: root
    property var rows: []
    readonly property real contentHeight: list.contentHeight
    readonly property int count: rows.length
    signal activated(var row)
    signal adjusted(var row, int dir, bool fast)
    signal upAtTop()        // ▲ on the first row: the panel moves focus to its breadcrumb

    function focusable(r) { return !!r && r.kind !== "header" && r.kind !== "separator" && r.kind !== "info" }
    function val(r, key, fallback) {
        let v = r[key]
        if (typeof v === "function") v = v()
        return v === undefined ? fallback : v
    }
    function indexOfId(id) {
        for (let i = 0; i < rows.length; ++i) if (rows[i].id === id) return i
        return -1
    }
    // The row to start on: the picked one, else the first that can be focused.
    function startIndex() {
        for (let i = 0; i < rows.length; ++i) if (focusable(rows[i]) && val(rows[i], "selected", false)) return i
        for (let i = 0; i < rows.length; ++i) if (focusable(rows[i])) return i
        return 0
    }
    function focusRow(i) {
        list.currentIndex = i
        forceActiveFocus()
    }
    function focusStart() {
        list.currentIndex = startIndex()
        forceActiveFocus()
    }

    // A new array (rows came or went) resets a ListView to the top; keep the highlighted row instead.
    onRowsChanged: {
        const id = list.currentIndex >= 0 && list.currentIndex < list.count && list.model[list.currentIndex] ? list.model[list.currentIndex].id : ""
        list.model = rows
        let i = indexOfId(id)
        list.currentIndex = i >= 0 ? i : startIndex()
    }
    Component.onCompleted: { list.model = rows; list.currentIndex = startIndex() }

    EdgeMask { id: edges; view: list; vertical: true; fade: Theme.px(24); slack: Theme.px(24) }   // (the list keeps the current row clear of it, below)

    FocusList {
        id: list
        anchors.fill: parent
        focus: true
        clip: true
        spacing: Theme.pad(2)
        interactive: contentHeight > height
        // Rows fade out at the edge where more is hidden, as the title page's text does (nothing where all fits).
        layer.enabled: edges.active
        layer.effect: edges.effect
        // The current row stays inside the unfaded part: the list scrolls once it comes within a fade's height of an edge. At the very start and end the rows still reach the edges.
        preferredHighlightBegin: edges.fade
        preferredHighlightEnd: height - edges.fade
        cacheBuffer: Theme.px(2000)   // builds every row, so contentHeight (the panel's height) is exact
        delegate: SettingRow {
            id: row
            readonly property var r: modelData
            width: list.width
            header: r.kind === "header"
            separator: r.kind === "separator"
            label: root.val(r, "label", "")
            detail: root.val(r, "detail", "")
            value: root.val(r, "value", "")
            adjustable: r.adjustable === true
            switchable: r.toggle !== undefined
            on: root.val(r, "toggle", false) === true
            chevron: r.chevron === true
            picked: root.val(r, "selected", false)
            current: ListView.isCurrentItem && list.activeFocus && root.focusable(r)
            onClicked: { list.forceActiveFocus(); list.currentIndex = index; root.activated(r) }
            onAdjust: (dir) => { list.forceActiveFocus(); list.currentIndex = index; root.adjusted(r, dir, false) }
        }
        function step(dir) {
            let i = currentIndex + dir
            while (i >= 0 && i < count && !root.focusable(root.rows[i])) i += dir
            if (i >= 0 && i < count) currentIndex = i
            else if (dir < 0) root.upAtTop()
        }
        Keys.onUpPressed: step(-1)
        Keys.onDownPressed: step(1)
        Keys.onLeftPressed: (e) => { let r = root.rows[currentIndex]; if (root.focusable(r)) root.adjusted(r, -1, e.isAutoRepeat) }
        Keys.onRightPressed: (e) => { let r = root.rows[currentIndex]; if (root.focusable(r)) root.adjusted(r, 1, e.isAutoRepeat) }
        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) activate() }
        Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) activate() }
        function activate() {
            let r = root.rows[currentIndex]
            if (root.focusable(r)) root.activated(r)
        }
    }
}
