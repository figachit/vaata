import QtQuick

// The arrows go to the nearest item that takes the focus by Tab; a nested group is one stop. Chosen as
// Android's FocusFinder does: items in line first, then the least 13*along^2 + across^2.
FocusScope {
    id: group
    readonly property bool isFocusGroup: true
    property bool restore: true
    property Item lastFocused: null
    property Item entry: null
    property Item leftExit: null
    property Item rightExit: null
    property Item upExit: null
    property Item downExit: null

    function isNode(it) { return it.isFocusGroup === true || it.activeFocusOnTab === true }
    function contains(outer, it) {
        for (let p = it; p; p = p.parent) if (p === outer) return true
        return false
    }
    function rectOf(it) { return it.mapToItem(group, 0, 0, it.width, it.height) }
    // Not the window's edge: Down must reach a row below the fold, so the page scrolls to it.
    function onScreen(it) {
        let r = rectOf(it)
        for (let p = it.parent; p; p = p.parent) {
            if (!p.clip) continue
            const c = rectOf(p)
            const x1 = Math.max(r.x, c.x), y1 = Math.max(r.y, c.y)
            const x2 = Math.min(r.x + r.width, c.x + c.width), y2 = Math.min(r.y + r.height, c.y + c.height)
            if (x2 <= x1 || y2 <= y1) return false
            r = Qt.rect(x1, y1, x2 - x1, y2 - y1)
        }
        return true
    }
    function usable(it) { return it.visible && it.enabled && it.opacity > 0 && it.width > 0 && it.height > 0 && onScreen(it) }
    // Columns and rows place their items with the next frame, and a key may come sooner. Inner ones first: they set the size.
    function settle(p) {
        const kids = p.children
        for (let i = 0; i < kids.length; ++i)
            if (kids[i].visible && (kids[i].isFocusGroup === true || !isNode(kids[i]))) settle(kids[i])
        if (p.positioningComplete !== undefined) p.forceLayout()
    }
    function nodes() {
        settle(group)
        const out = []
        function walk(p) {
            const kids = p.children
            for (let i = 0; i < kids.length; ++i) {
                const k = kids[i]
                if (!k.visible || k.opacity === 0) continue
                if (group.isNode(k)) { if (group.usable(k)) out.push(k) }
                else walk(k)
            }
        }
        walk(group)
        return out
    }

    function inDirection(s, d, key) {
        const sr = s.x + s.width, sb = s.y + s.height, dr = d.x + d.width, db = d.y + d.height
        switch (key) {
        case Qt.Key_Left:  return (sr > dr || s.x >= dr) && s.x > d.x
        case Qt.Key_Right: return (s.x < d.x || sr <= d.x) && sr < dr
        case Qt.Key_Up:    return (sb > db || s.y >= db) && s.y > d.y
        case Qt.Key_Down:  return (s.y < d.y || sb <= d.y) && sb < db
        }
        return false
    }
    function inLine(s, d, key) {
        if (key === Qt.Key_Left || key === Qt.Key_Right) return s.y + s.height > d.y && s.y < d.y + d.height
        return s.x + s.width > d.x && s.x < d.x + d.width
    }
    function score(s, d, key) {
        let along = 0, across = 0
        switch (key) {
        case Qt.Key_Left:  along = s.x - (d.x + d.width); break
        case Qt.Key_Right: along = d.x - (s.x + s.width); break
        case Qt.Key_Up:    along = s.y - (d.y + d.height); break
        case Qt.Key_Down:  along = d.y - (s.y + s.height); break
        }
        along = Math.max(0, along)
        if (key === Qt.Key_Left || key === Qt.Key_Right) across = Math.abs((s.y + s.height / 2) - (d.y + d.height / 2))
        else across = Math.abs((s.x + s.width / 2) - (d.x + d.width / 2))
        // In line, distance first: a small button right below beats a wide bar further down.
        if (inLine(s, d, key)) return along * 1e6 + across
        return 13 * along * along + across * across
    }
    function pick(candidates, from, key) {
        let best = null, bestLine = false, bestScore = 0
        for (let i = 0; i < candidates.length; ++i) {
            const d = rectOf(candidates[i])
            if (!inDirection(from, d, key)) continue
            const line = inLine(from, d, key), sc = score(from, d, key)
            if (!best || (line && !bestLine) || (line === bestLine && sc < bestScore)) {
                best = candidates[i]; bestLine = line; bestScore = sc
            }
        }
        return best
    }
    function first(list) {
        let best = null, br = null
        for (let i = 0; i < list.length; ++i) {
            const r = rectOf(list[i])
            if (!best || r.y < br.y || (r.y === br.y && r.x < br.x)) { best = list[i]; br = r }
        }
        return best
    }

    function focusNode(n, from, key) {
        if (n.isFocusGroup === true)
            return n.enter(from ? group.mapToItem(n, from.x, from.y, from.width, from.height) : null, key)
        n.forceActiveFocus()
        return true
    }
    function move(key) {
        const cur = group.Window.activeFocusItem
        if (!cur || !contains(group, cur)) return false
        const list = nodes()
        let src = null
        for (let i = 0; i < list.length; ++i) if (contains(list[i], cur)) { src = list[i]; break }
        const from = rectOf(cur)
        let rest = list.filter(function(n) { return n !== src })
        for (let best = pick(rest, from, key); best; best = pick(rest, from, key)) {
            if (focusNode(best, from, key)) return true
            rest = rest.filter(function(n) { return n !== best })
        }
        const exit = key === Qt.Key_Left ? leftExit : key === Qt.Key_Right ? rightExit : key === Qt.Key_Up ? upExit : downExit
        if (exit && exit.visible && exit.enabled) { exit.forceActiveFocus(); return true }
        return false
    }
    function enter(from, key) {
        if (restore && lastFocused && contains(group, lastFocused) && usable(lastFocused)) {
            lastFocused.forceActiveFocus()
            return true
        }
        if (entry && contains(group, entry) && usable(entry)) { entry.forceActiveFocus(); return true }
        const list = nodes()
        if (list.length === 0) return false
        const n = (from ? pick(list, from, key) : null) || first(list)
        return focusNode(n, from, key)
    }

    Keys.onPressed: (e) => {
        if (e.key !== Qt.Key_Left && e.key !== Qt.Key_Right && e.key !== Qt.Key_Up && e.key !== Qt.Key_Down) return
        if (move(e.key)) e.accepted = true
    }
    onActiveFocusChanged: if (activeFocus && Window.activeFocusItem === group) enter(null, 0)
    readonly property Connections tracker: Connections {
        target: group.Window.window
        function onActiveFocusItemChanged() {
            const it = group.Window.activeFocusItem
            if (it && it !== group && group.contains(group, it)) group.lastFocused = it
        }
    }
}
