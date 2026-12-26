import QtQuick

Row {
    id: pp
    property string site
    property Item below
    property alias typeButton: ppBtn
    signal typeIt()
    // The app can't see a firewall, only that no phone came.
    property int hintAfter: 20000
    property bool late: false
    readonly property string status: phoneEntry.opened ? qsTr("Phone connected. Waiting for the key…")
        : late ? qsTr("Page not opening on your phone? Check it's on the same Wi-Fi. A firewall on this device may also be blocking port %1.").arg(phoneEntry.port)
        : waiting.text
    onVisibleChanged: late = false
    Timer { interval: pp.hintAfter; running: pp.visible && phoneEntry.listening && !phoneEntry.opened; onTriggered: pp.late = true }
    spacing: Theme.gap(24)
    // Both bind to the same address: only the one on screen builds its code.
    QrView { id: pqr; path: pp.visible ? qr.pathData(phoneEntry.url) : ""; modules: pp.visible ? qr.modules(phoneEntry.url) : 0 }
    Item {
        width: Math.max(psteps.implicitWidth, ppBtn.implicitWidth)
        height: Math.max(pqr.height, psteps.implicitHeight + Theme.gap(16) + ppBtn.height)
        Column {
            id: psteps
            spacing: Theme.pad(8)
            Repeater {
                model: [qsTr("1. Scan the code with your phone"), qsTr("2. Paste the key from %1").arg(pp.site), qsTr("3. Send. It appears here")]
                Label { required property string modelData; text: modelData; color: Theme.text; role: "body"; font.features: { "tnum": 1 } }
            }
            Row {
                spacing: Theme.pad(10)
                // As wide as the first text, so the code doesn't move under a phone when the text gets longer.
                TextMetrics { id: waiting; font: pstatus.font; text: qsTr("Waiting for your phone, on the same Wi-Fi…") }
                Rectangle { y: Math.round((pstatus.height / pstatus.lineCount - height) / 2); width: Theme.even(Theme.px(10)); height: width; radius: width / 2; color: phoneEntry.opened ? Theme.good : Theme.accent }
                Label { id: pstatus; width: Theme.even(waiting.advanceWidth + 2); wrapMode: Text.Wrap; text: pp.status; color: Theme.textDim; role: "caption" }
            }
        }
        Button { id: ppBtn; anchors.bottom: parent.bottom; text: qsTr("Type it here instead"); onActivated: pp.typeIt(); KeyNavigation.down: pp.below }
    }
}
