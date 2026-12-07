import QtQuick
import QtTest
import KinazalaUnderTest

// QrView: the tile is a whole number of even-sized modules, the code plus a 4 module border on each side.
TestCase {
    id: tc
    name: "QrView"
    width: 400
    height: 400
    visible: true
    when: windowShown

    Component { id: qrComp; QrView { path: "M0 0h1v1h-1z"; modules: 21 } }

    function test_sizeIsWholeEvenModules() {
        for (const s of [1.0, 1.25, 1.5]) {
            Theme.scale = s
            const q = createTemporaryObject(qrComp, tc)
            verify(q.cell % 2 === 0, "cell " + q.cell)
            compare(q.implicitWidth, (21 + 8) * q.cell)
            compare(q.implicitHeight, q.implicitWidth)
        }
        Theme.scale = 1.0
    }

    function test_noCodeTakesNoRoom() {
        const q = createTemporaryObject(qrComp, tc, { modules: 0, path: "" })
        compare(q.implicitWidth, 0)
    }
}
