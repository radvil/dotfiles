import QtQuick

// Color plugin searchbar-slot demo (task C3): a thick frame around the
// search pill in the selected format's color. Display-only; context
// props are injected by Main.qml (result/payload/themePal/uiScale)
// per the QML-slot ADR. Non-hex payloads fall back to the theme border.
Item {
    id: root

    property var result: ({})
    property var payload: ({})
    property var themePal: ({})
    property real uiScale: 1

    readonly property string colorValue: payload && payload.value ? String(payload.value) : ""
    readonly property bool isHex: colorValue.charAt(0) === "#"
    readonly property color frameColor: root.isHex ? root.colorValue
        : (root.themePal && root.themePal.border ? root.themePal.border : "#45475a")

    anchors.fill: parent

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: "#00000000"
        border.width: Math.round(6 * root.uiScale)
        border.color: root.frameColor
        visible: root.colorValue !== ""
    }
}
