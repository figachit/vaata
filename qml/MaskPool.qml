pragma Singleton
import QtQuick

// Rounded-corner masks for RoundedImage, one per size and radius, shared by
// every cover of that size: each cover used to render a mask texture of its
// own. Counted, so a size nobody uses any more (a window being resized)
// goes away. Main sets `holder`, an item in the window for them to live in.
QtObject {
    property Item holder: null
    property var pool: ({})
    property Component maskComp: Component {
        Item {
            property real radius: 0
            visible: false
            layer.enabled: true
            Rectangle { anchors.fill: parent; radius: parent.radius; antialiasing: true }
        }
    }

    function keyFor(w, h, r) { return Math.round(w) + "x" + Math.round(h) + "r" + r }
    // The mask for this size (null before Main has set the holder).
    function acquire(key, w, h, r) {
        if (!holder) return null
        var e = pool[key]
        if (!e) {
            e = { item: maskComp.createObject(holder, { width: Math.round(w), height: Math.round(h), radius: r }), uses: 0 }
            pool[key] = e
        }
        ++e.uses
        return e.item
    }
    function release(key) {
        var e = pool[key]
        if (e && --e.uses <= 0) {
            e.item.destroy()
            delete pool[key]
        }
    }
}
