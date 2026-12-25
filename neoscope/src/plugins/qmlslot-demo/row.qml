import QtQuick

// Example row slot (api 3). Small display-only chip inside the row.
// Context injected by core: result, payload, themePal, uiScale.
Rectangle {
    id: root

    property var result: ({})
    property var payload: ({})
    property var themePal: ({})
    property real uiScale: 1

    radius: height / 2
    color: "#00000000"
    border.width: 1
    border.color: root.themePal && root.themePal.accent ? root.themePal.accent : "#7aa2f7"

    Text {
        anchors.centerIn: parent
        text: "slot"
        color: root.themePal && root.themePal.accent ? root.themePal.accent : "#7aa2f7"
        font.pixelSize: Math.round(12 * root.uiScale)
    }
}
