import QtQuick

// Example searchbar slot (api 3). Overlays the search pill; display-only.
// Context injected by core: result, payload, themePal, uiScale.
Item {
    id: root

    property var result: ({})
    property var payload: ({})
    property var themePal: ({})
    property real uiScale: 1

    anchors.fill: parent

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: "#00000000"
        border.width: Math.round(4 * root.uiScale)
        border.color: root.themePal && root.themePal.accent ? root.themePal.accent : "#7aa2f7"
    }
}
