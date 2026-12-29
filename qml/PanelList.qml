import QtQuick

// `kind`: "header", "separator" and "info" are skipped. Fields may be functions, so a row updates without a new list.
FocusScope {
    id: root
    property var rows: []
    readonly property real contentHeight: list.contentHeight
    readonly property int count: rows.length
    readonly property int current: list.currentIndex
    signal activated(var row)
    signal adjusted(var row, int dir, bool fast)
    signal upAtTop()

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

    // A new array resets a ListView to the top.
    onRowsChanged: {
        const id = list.currentIndex >= 0 && list.currentIndex < list.count && list.model[list.currentIndex] ? list.model[list.currentIndex].id : ""
        list.model = rows
        let i = indexOfId(id)
        list.currentIndex = i >= 0 ? i : startIndex()
    }
    Component.onCompleted: { list.model = rows; list.currentIndex = startIndex() }

    EdgeMask { id: edges; view: list; vertical: true; fade: Theme.px(24); slack: Theme.px(24) }

    FocusList {
        id: list
        anchors.fill: parent
        focus: true
        clip: true
        spacing: Theme.pad(2)
        interactive: contentHeight > height
        layer.enabled: edges.active
        layer.effect: edges.effect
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
            busy: root.val(r, "busy", false)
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
