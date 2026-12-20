import QtQuick

// A part of a screen that the D-pad moves around in on its own, as Flutter's focus traversal groups do: ◀▶▲▼ go to the
// nearest focusable item in that direction, so a screen declares groups instead of wiring every neighbour.
//
// What it moves between (its nodes): visible, enabled items with a size that take the focus by Tab (`activeFocusOnTab`:
// every Control sets it from its focusPolicy; set it on a ListView or an Item that should be one stop), and nested
// FocusGroups, each one stop. It does not look inside a node, so a list moves through its own rows and lets a key it
// can't use (▲ on its first row) come out to the group. An item clipped out of view (scrolled away) is no target.
//
// The nearest item is chosen as Android's FocusFinder does: only items that lie in the direction count, those in line
// with the focused item (overlapping it across the direction) come first, then the least 13·along² + across².
// A key with no item that way is not taken: it goes on to the group around this one, then to the screen.
//
// Coming back into a group (from another group, or focusing the group itself) returns to the item last focused in
// it; with `restore: false` it enters at the item nearest to where the focus came from.
FocusScope {
    id: group
    readonly property bool isFocusGroup: true
    property bool restore: true
    property Item lastFocused: null
    // Where the group is entered when it has no memory (first time, or `restore: false`), while it can take the focus;
    // like Flutter's autofocus. The Continue of a bar, say.
    property Item entry: null
    // Where a key goes when nothing in the group lies that way (instead of passing the key on), as KeyNavigation does.
    property Item leftExit: null
    property Item rightExit: null
    property Item upExit: null
    property Item downExit: null

    // ── The nodes ──
    function isNode(it) { return it.isFocusGroup === true || it.activeFocusOnTab === true }
    function contains(outer, it) {
        for (let p = it; p; p = p.parent) if (p === outer) return true
        return false
    }
    function rectOf(it) { return it.mapToItem(group, 0, 0, it.width, it.height) }
    // Visible after every clipping parent, inside the group or above it (a scrolled-away row is not). The window's edge
    // is not a clip: on a page that does not clip, ▼ must still reach the row below the fold so the page scrolls to it.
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
    function nodes() {
        const out = []
        function walk(p) {
            const kids = p.children
            for (let i = 0; i < kids.length; ++i) {
                const k = kids[i]
                if (!k.visible || k.opacity === 0) continue   // faded out: seen as gone
                if (group.isNode(k)) { if (group.usable(k)) out.push(k) }
                else walk(k)
            }
        }
        walk(group)
        return out
    }

    // ── Choosing ──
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
        // In line the centre only breaks a tie: a small button right under a wide row beats a wide bar further down
        // whose centre lines up better (as Flutter's directional traversal sorts by distance first).
        if (inLine(s, d, key)) return along * 1e6 + across
        return 13 * along * along + across * across
    }
    // The best of `candidates` from rect `from` (in the group's coordinates) towards `key`, or null.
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

    // ── Moving ──
    function focusNode(n, from, key) {
        if (n.isFocusGroup === true)
            return n.enter(from ? group.mapToItem(n, from.x, from.y, from.width, from.height) : null, key)
        n.forceActiveFocus()
        return true
    }
    // ◀▶▲▼ from the focused item; false when there is nothing that way (the key goes on).
    function move(key) {
        const cur = group.Window.activeFocusItem
        if (!cur || !contains(group, cur)) return false
        const list = nodes()
        let src = null
        for (let i = 0; i < list.length; ++i) if (contains(list[i], cur)) { src = list[i]; break }
        const from = rectOf(cur)
        // A nested group with nothing usable takes nothing: try the next best, then the exit.
        let rest = list.filter(function(n) { return n !== src })
        for (let best = pick(rest, from, key); best; best = pick(rest, from, key)) {
            if (focusNode(best, from, key)) return true
            rest = rest.filter(function(n) { return n !== best })
        }
        const exit = key === Qt.Key_Left ? leftExit : key === Qt.Key_Right ? rightExit : key === Qt.Key_Up ? upExit : downExit
        if (exit && exit.visible && exit.enabled) { exit.forceActiveFocus(); return true }
        return false
    }
    // Comes into the group: the item last focused here, or the nearest to `from` (in this group's coordinates), or the
    // first (top left).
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
    // Focus given to the group itself (nothing inside had it yet) goes on to an item.
    onActiveFocusChanged: if (activeFocus && Window.activeFocusItem === group) enter(null, 0)
    readonly property Connections tracker: Connections {
        target: group.Window.window
        function onActiveFocusItemChanged() {
            const it = group.Window.activeFocusItem
            if (it && it !== group && group.contains(group, it)) group.lastFocused = it
        }
    }
}
