import QtQuick

ListView {
    id: formList
    signal back()
    signal upFromTop()
    property bool onRemove: false
    // A new model resets the list to the top.
    property int keepIndex: 0

    onCurrentIndexChanged: onRemove = false
    onActiveFocusChanged: if (!activeFocus) onRemove = false
    property bool selecting: false
    onModelChanged: {
        onRemove = false
        // An open list goes with its row: take the keys back.
        if (selecting) { selecting = false; Qt.callLater(function() { formList.forceActiveFocus() }) }
        Qt.callLater(function() {
            formList.currentIndex = Math.max(0, Math.min(formList.keepIndex, formList.count - 1))
            formList.positionViewAtIndex(formList.currentIndex, ListView.Contain)
        })
    }

    delegate: FormRow {
        Keys.onSpacePressed: (e) => formList.spacePressed(e)
        Keys.onReleased: (e) => formList.released(e)
        onSelectOpenChanged: if (ListView.isCurrentItem) formList.selecting = selectOpen
        onPicked: formList.select(index)
        onActivated: { formList.select(index); formList.activate() }
    }

    function row() { return formList.model ? formList.model[formList.currentIndex] : undefined }
    function select(i) { forceActiveFocus(); onRemove = false; currentIndex = keepIndex = i }
    function activate() {
        const r = row()
        if (!r || r.enabled === false) return
        if (onRemove) r.remove()
        else if ((currentItem as FormRow)?.hasSelect) (currentItem as FormRow).openSelect()
        else if (r.action) r.action()
        else if (r.adjust) r.adjust(1)
    }
    function goBack() { onRemove = false; back() }

    Keys.onUpPressed: if (currentIndex > 0) currentIndex = keepIndex = currentIndex - 1; else upFromTop()
    Keys.onDownPressed: if (currentIndex < count - 1) currentIndex = keepIndex = currentIndex + 1
    // A closed select is not stepped: it opens first.
    readonly property bool onSelect: !!(currentItem as FormRow)?.hasSelect
    Keys.onLeftPressed: {
        const r = row()
        if (onRemove) goBack()
        else if (r && r.enabled === false) goBack()
        else if (!onSelect && r && r.adjust && r.adjust(-1)) return
        else if (r && r.remove) onRemove = true
        else goBack()
    }
    Keys.onRightPressed: {
        const r = row()
        if (onRemove) onRemove = false
        else if (!onSelect && r && r.adjust && r.enabled !== false) r.adjust(1)
    }
    Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) activate() }
    Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) activate() }
    // Space acts on release: a held one must not press a button of the dialog it opens. The row would take it as a
    // click, so it passes Space here.
    property bool spaceDown: false
    function spacePressed(e) { if (!e.isAutoRepeat) spaceDown = true; e.accepted = true }
    function released(e) {
        if (e.key !== Qt.Key_Space) return
        e.accepted = true
        if (!e.isAutoRepeat && spaceDown) { spaceDown = false; activate() }
    }
    Keys.onSpacePressed: (e) => spacePressed(e)
    Keys.onReleased: (e) => released(e)
    Keys.onEscapePressed: goBack()
    Keys.onPressed: (e) => {
        const r = row()
        if (e.key === Qt.Key_F2 && r && r.remove) { r.remove(); e.accepted = true }
    }
}
