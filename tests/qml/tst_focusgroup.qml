import QtQuick
import QtTest
import KinazalaUnderTest

// FocusGroup: ◀▶▲▼ move to the nearest focusable item in that direction, groups nest and remember, and a key the group
// can't use goes on to the screen.
TestCase {
    id: tc
    name: "FocusGroup"
    width: 800
    height: 600
    visible: true
    when: windowShown

    // A focusable box, as a Control would be (activeFocusOnTab is what a Control's focusPolicy sets).
    component Box: Rectangle {
        width: 100; height: 40
        activeFocusOnTab: true
        color: activeFocus ? "white" : "grey"
    }

    // A 3 × 2 grid: a b c / d e f.
    Component {
        id: gridComp
        Item {
            property alias group: g
            property alias a: a; property alias b: b; property alias c: c
            property alias d: d; property alias e: e; property alias f: f
            property int missed: 0
            width: 800; height: 600
            Keys.onPressed: (ev) => { missed++; ev.accepted = true }
            FocusGroup {
                id: g
                width: 400; height: 200
                Box { id: a; x: 0;   y: 0 }
                Box { id: b; x: 150; y: 0 }
                Box { id: c; x: 300; y: 0 }
                Box { id: d; x: 0;   y: 100 }
                Box { id: e; x: 150; y: 100 }
                Box { id: f; x: 300; y: 100 }
            }
        }
    }

    function test_arrowsMoveToTheNeighbour() {
        const o = createTemporaryObject(gridComp, tc)
        o.a.forceActiveFocus()
        keyClick(Qt.Key_Right); verify(o.b.activeFocus)
        keyClick(Qt.Key_Down);  verify(o.e.activeFocus)
        keyClick(Qt.Key_Left);  verify(o.d.activeFocus)
        keyClick(Qt.Key_Up);    verify(o.a.activeFocus)
        compare(o.missed, 0)
    }

    function test_noNeighbourPassesTheKeyOn() {
        const o = createTemporaryObject(gridComp, tc)
        o.a.forceActiveFocus()
        keyClick(Qt.Key_Left)
        verify(o.a.activeFocus)
        compare(o.missed, 1)
        keyClick(Qt.Key_Up)
        compare(o.missed, 2)
    }

    function test_autoRepeatMovesToo() {
        const o = createTemporaryObject(gridComp, tc)
        o.a.forceActiveFocus()
        keyPress(Qt.Key_Right)          // a real press
        keyPress(Qt.Key_Right, Qt.NoModifier, -1)   // (QtTest has no repeat flag: a second press while held)
        keyRelease(Qt.Key_Right)
        verify(o.c.activeFocus)
    }

    function test_hiddenDisabledAndEmptyItemsAreSkipped() {
        const o = createTemporaryObject(gridComp, tc)
        o.b.visible = false
        o.c.enabled = false
        o.a.forceActiveFocus()
        keyClick(Qt.Key_Right)
        verify(o.e.activeFocus, "nothing usable in the row: the nearest the other way round, below right")
        o.a.forceActiveFocus()
        o.e.width = 0
        o.f.visible = false
        keyClick(Qt.Key_Right)
        verify(o.a.activeFocus, "a zero-size, a hidden and a disabled item are no targets")
        compare(o.missed, 1)
    }

    function test_focusingTheGroupFocusesItsFirstThenItsLast() {
        const o = createTemporaryObject(gridComp, tc)
        o.group.forceActiveFocus()
        verify(o.a.activeFocus, "first, top left")
        keyClick(Qt.Key_Right); keyClick(Qt.Key_Down)
        verify(o.e.activeFocus)
        compare(o.group.lastFocused, o.e)
    }

    // The neighbour in the same row wins over a nearer item that is only diagonal.
    Component {
        id: beamComp
        FocusGroup {
            property alias a: a; property alias near: near; property alias inRow: inRow
            width: 800; height: 400
            Box { id: a; x: 0; y: 100 }
            Box { id: near; x: 120; y: 160 }    // closer, but below the row
            Box { id: inRow; x: 400; y: 100 }
        }
    }
    function test_theRowNeighbourBeatsANearerDiagonal() {
        const o = createTemporaryObject(beamComp, tc)
        o.a.forceActiveFocus()
        keyClick(Qt.Key_Right)
        verify(o.inRow.activeFocus)
    }

    // Two groups side by side: going right enters the other group, which remembers where it was left.
    Component {
        id: nestedComp
        FocusGroup {
            property alias leftGroup: lg; property alias rightGroup: rg
            property alias l1: l1; property alias l2: l2
            property alias r1: r1; property alias r2: r2; property alias r3: r3
            width: 800; height: 600
            FocusGroup {
                id: lg
                width: 200; height: 400
                Box { id: l1; x: 0; y: 0 }
                Box { id: l2; x: 0; y: 200 }
            }
            FocusGroup {
                id: rg
                x: 400; width: 200; height: 400
                Box { id: r1; x: 0; y: 0 }
                Box { id: r2; x: 0; y: 100 }
                Box { id: r3; x: 0; y: 200 }
            }
        }
    }
    function test_movingIntoAGroupRestoresItsLastItem() {
        const o = createTemporaryObject(nestedComp, tc)
        o.r1.forceActiveFocus()
        keyClick(Qt.Key_Down); keyClick(Qt.Key_Down)
        verify(o.r3.activeFocus)
        keyClick(Qt.Key_Left)
        verify(o.l1.activeFocus || o.l2.activeFocus)
        keyClick(Qt.Key_Right)
        verify(o.r3.activeFocus, "back where it was")
    }
    function test_withoutRestoreAGroupIsEnteredAtTheNearest() {
        const o = createTemporaryObject(nestedComp, tc)
        o.rightGroup.restore = false
        o.r3.forceActiveFocus()
        keyClick(Qt.Key_Left)              // from r3 (y 200) to l2 (y 200)
        verify(o.l2.activeFocus)
        o.l1.forceActiveFocus()
        keyClick(Qt.Key_Right)             // from l1 (y 0): the nearest is r1
        verify(o.r1.activeFocus)
    }
    function test_itemsInsideAPlainItemAreFound() {
        const o = createTemporaryObject(wrappedComp, tc)
        o.a.forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(o.deep.activeFocus)
    }
    Component {
        id: wrappedComp
        FocusGroup {
            property alias a: a; property alias deep: deep
            width: 400; height: 400
            Box { id: a }
            Item { y: 100; width: 300; height: 200; Column { Item { width: 1; height: 20 } Box { id: deep } } }
        }
    }

    // A list with activeFocusOnTab is one stop: it moves inside itself, and ▲ at its top goes on to the group.
    Component {
        id: listComp
        FocusGroup {
            property alias topBox: topBox; property alias list: lv
            width: 400; height: 500
            Box { id: topBox }
            ListView {
                id: lv
                y: 100; width: 200; height: 300
                activeFocusOnTab: true
                model: 5
                delegate: Rectangle { width: 200; height: 40; color: ListView.isCurrentItem ? "white" : "grey" }
            }
        }
    }
    function test_aListIsOneStop() {
        const o = createTemporaryObject(listComp, tc)
        o.topBox.forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(o.list.activeFocus)
        compare(o.list.currentIndex, 0)
        keyClick(Qt.Key_Down)
        compare(o.list.currentIndex, 1, "the list moves itself")
        keyClick(Qt.Key_Up)
        keyClick(Qt.Key_Up)
        verify(o.topBox.activeFocus, "▲ at the list's top leaves it")
    }

    // An item scrolled out of a clipping view is no target while a visible one is.
    Component {
        id: clipComp
        FocusGroup {
            property alias a: a; property alias hidden: hid; property alias shown: shown
            width: 600; height: 400
            Box { id: a; y: 0 }
            Item {
                y: 100; width: 300; height: 100; clip: true
                Box { id: hid; x: 0; y: -80 }    // scrolled up, out of the clip
            }
            Box { id: shown; y: 300 }
        }
    }
    function test_anItemClippedOutOfViewIsSkipped() {
        const o = createTemporaryObject(clipComp, tc)
        o.a.forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(o.shown.activeFocus)
    }

    // The same when the clip is above the group: a group laid out in a scrolled, clipping view (a Flickable page).
    Component {
        id: outerClipComp
        Item {
            property alias a: oa; property alias hidden: ohid; property alias shown: oshown
            width: 600; height: 400
            Item {
                y: 100; width: 600; height: 300; clip: true
                FocusGroup {
                    y: -200; width: 600; height: 500   // scrolled down by 200: its first row is above the clip
                    Box { id: ohid; x: 0; y: 0 }
                    Box { id: oshown; x: 300; y: 230 }
                    Box { id: oa; x: 0; y: 400 }
                }
            }
        }
    }
    function test_anItemClippedAboveTheGroupIsSkipped() {
        const o = createTemporaryObject(outerClipComp, tc)
        o.a.forceActiveFocus()
        keyClick(Qt.Key_Up)
        verify(o.shown.activeFocus, "the visible one, not the one in line but scrolled away")
    }

    // A bar under a page: entering it goes to its `entry` item, and ▲ with nothing above in the bar goes to `upExit`.
    Component {
        id: barComp
        FocusGroup {
            property alias pageA: pa; property alias pageB: pb
            property alias bar: bar; property alias back: back; property alias next: next
            width: 800; height: 600
            Box { id: pa; x: 0; y: 0 }
            Box { id: pb; x: 600; y: 0 }
            FocusGroup {
                id: bar
                y: 300; width: 800; height: 40
                entry: next
                upExit: pb
                Box { id: back; x: 0 }
                Box { id: next; x: 700 }
            }
        }
    }
    function test_entryIsWhereAGroupIsEnteredFirst() {
        const o = createTemporaryObject(barComp, tc)
        o.pageA.forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(o.next.activeFocus, "the entry, not the nearest (Back)")
    }
    function test_entryIsSkippedWhenDisabled() {
        const o = createTemporaryObject(barComp, tc)
        o.next.enabled = false
        o.pageA.forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(o.back.activeFocus)
    }
    function test_anExitIsUsedWhenNothingLiesThatWay() {
        const o = createTemporaryObject(barComp, tc)
        o.back.forceActiveFocus()
        keyClick(Qt.Key_Up)
        verify(o.pageB.activeFocus, "upExit, not the nearest above (pageA)")
    }

    // A wide row over a small button, then a wide bar further down: ▼ takes the button right below (the nearest in line),
    // not the bar whose centre lines up better.
    Component {
        id: wideComp
        FocusGroup {
            property alias row: wrow; property alias small: wsmall; property alias bar: wbar
            width: 800; height: 600
            Box { id: wrow; x: 0; y: 0; width: 800; height: 40 }
            Box { id: wsmall; x: 0; y: 46; width: 80; height: 40 }
            Box { id: wbar; x: 0; y: 140; width: 800; height: 40 }
        }
    }
    function test_theNearestInLineWinsOverABetterCentredOne() {
        const o = createTemporaryObject(wideComp, tc)
        o.row.forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(o.small.activeFocus)
        keyClick(Qt.Key_Down)
        verify(o.bar.activeFocus)
        keyClick(Qt.Key_Up)
        verify(o.small.activeFocus)
    }

    // Two in line at the same distance: the one more under the focused item wins.
    Component {
        id: tieComp
        FocusGroup {
            property alias src: tsrc; property alias leftOne: tl; property alias rightOne: tr
            width: 800; height: 600
            Box { id: tsrc; x: 300; y: 0; width: 500; height: 40 }
            Box { id: tl; x: 0; y: 60; width: 380; height: 40 }
            Box { id: tr; x: 420; y: 60; width: 380; height: 40 }
        }
    }
    function test_aTieInLineGoesToTheBetterCentred() {
        const o = createTemporaryObject(tieComp, tc)
        o.src.forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(o.rightOne.activeFocus)
    }

    // The wizard's bar: real Buttons, the main one in a right-to-left Row. ▲ from either leaves by `upExit`.
    Component {
        id: realBarComp
        FocusGroup {
            property alias card: rcard; property alias go: rgo; property alias back: rback
            width: 800; height: 600
            Box { id: rcard; x: 0; y: 0 }
            FocusGroup {
                y: 300; width: 800; height: rgo.height
                entry: rgo
                restore: false
                upExit: rcard
                Row {
                    anchors.right: parent.right
                    layoutDirection: Qt.RightToLeft
                    Button { id: rgo; text: "Continue" }
                }
                Button { id: rback; anchors.left: parent.left; text: "Back" }
            }
        }
    }
    function test_upLeavesARealBarFromEitherButton() {
        const o = createTemporaryObject(realBarComp, tc)
        o.go.forceActiveFocus()
        keyClick(Qt.Key_Up)
        verify(o.card.activeFocus, "from the main button")
        o.back.forceActiveFocus()
        keyClick(Qt.Key_Up)
        verify(o.card.activeFocus, "from Back")
    }

    // The wizard's key step: a button above, a field, the bar below. ▼ from the top reaches the field's own button
    // (a FieldAction takes no focus by itself), not the bar.
    Component {
        id: fieldComp
        FocusGroup {
            property alias upper: ftop; property alias field: ffield; property alias go: fgo
            width: 800; height: 600
            Box { id: ftop; x: 0; y: 0 }
            OnScreenKeyboard { id: fkb; visible: false }
            EntryField { id: ffield; y: 150; width: 500; board: fkb; placeholder: "Key" }
            Button { id: fgo; y: 400; x: 600; text: "Continue" }
        }
    }
    function test_downReachesAFieldsButton() {
        const o = createTemporaryObject(fieldComp, tc)
        o.upper.forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(o.field.button.activeFocus, "the field's button, not " + o.go.activeFocus)
    }

    // A nested group with nothing usable in it is passed over: the move goes on to the next candidate.
    Component {
        id: emptyNestedComp
        FocusGroup {
            property alias a: ea; property alias far: efar
            width: 800; height: 600
            Box { id: ea; y: 0 }
            FocusGroup { y: 150; width: 200; height: 100; Box { visible: false } }
            Box { id: efar; y: 400 }
        }
    }
    function test_anEmptyNestedGroupIsPassedOver() {
        const o = createTemporaryObject(emptyNestedComp, tc)
        o.a.forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(o.far.activeFocus)
    }
    // An empty nested group as the only candidate: the move leaves by the exit.
    Component {
        id: emptyExitComp
        Item {
            property alias a: xa; property alias out: xout
            width: 800; height: 600
            Box { id: xout; x: 600; y: 500 }
            FocusGroup {
                width: 400; height: 400; downExit: xout
                Box { id: xa; y: 0 }
                FocusGroup { y: 150; width: 200; height: 100; Box { enabled: false } }
            }
        }
    }
    function test_anEmptyNestedGroupFallsBackToTheExit() {
        const o = createTemporaryObject(emptyExitComp, tc)
        o.a.forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(o.out.activeFocus)
    }

    // A control faded out (opacity 0, or inside something faded out) takes no focus.
    Component {
        id: fadedComp
        FocusGroup {
            property alias a: fa; property alias far: ffar
            width: 800; height: 600
            Box { id: fa; y: 0 }
            Box { y: 150; opacity: 0 }
            Item { y: 250; width: 200; height: 100; opacity: 0; Box { } }
            Box { id: ffar; y: 400 }
        }
    }
    function test_aFadedOutItemIsSkipped() {
        const o = createTemporaryObject(fadedComp, tc)
        o.a.forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(o.far.activeFocus)
    }
}
