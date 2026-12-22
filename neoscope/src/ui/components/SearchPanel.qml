import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The search pill: leading icon (default glyph or plugin search-bar icon),
// the query field, and the clear button.
Rectangle {
    id: panel

    property string searchBarIcon: ""

    property alias text: queryInput.text
    property alias cursorPosition: queryInput.cursorPosition

    signal keyPressed(var event)
    signal textEdited(string text)
    signal clearRequested()

    function forceInputFocus() {
        queryInput.forceActiveFocus()
    }

    x: 0
    width: parent ? parent.width : 0
    height: Math.round(90 * Theme.uiScale)
    radius: Math.round(height / 2)
    color: Theme.panelBg
    border.color: Theme.borderColor
    border.width: 2

    Rectangle {
        anchors.fill: parent
        radius: Math.round(height / 2)
        color: Theme.fieldBg
        border.color: queryInput.activeFocus ? Theme.accentColor : Theme.borderColor
        border.width: queryInput.activeFocus ? 3 : 2

        Behavior on border.color {
            ColorAnimation {
                duration: 150
                easing.type: Easing.OutCubic
            }
        }

        Behavior on border.width {
            NumberAnimation {
                duration: 150
                easing.type: Easing.OutCubic
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Math.round(32 * Theme.uiScale)
            anchors.rightMargin: Math.round(24 * Theme.uiScale)
            spacing: Math.round(20 * Theme.uiScale)

            Item {
                width: Math.round(56 * Theme.uiScale)
                height: Math.round(56 * Theme.uiScale)

                Text {
                    anchors.centerIn: parent
                    text: "⌕"
                    color: queryInput.activeFocus ? Theme.accentColor : Theme.mutedColor
                    font.pixelSize: Math.round(56 * Theme.uiScale)
                    opacity: panel.searchBarIcon === "" ? 1 : 0
                    visible: opacity > 0

                    Behavior on color {
                        ColorAnimation {
                            duration: 150
                            easing.type: Easing.OutCubic
                        }
                    }

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 150
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                Image {
                    anchors.centerIn: parent
                    width: Math.round(44 * Theme.uiScale)
                    height: Math.round(44 * Theme.uiScale)
                    source: panel.searchBarIcon !== ""
                        ? "image://theme/" + encodeURIComponent(panel.searchBarIcon) : ""
                    asynchronous: false
                    opacity: status === Image.Ready ? 1 : 0
                    visible: opacity > 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 150
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            TextField {
                id: queryInput
                Layout.fillWidth: true
                placeholderText: "Search apps…"
                color: Theme.fgColor
                placeholderTextColor: Theme.mutedColor
                selectedTextColor: Theme.fgColor
                selectionColor: Theme.itemActiveBg
                font.pixelSize: Math.round(30 * Theme.uiScale)
                background: Item {}

                onTextChanged: panel.textEdited(text)
                Keys.onPressed: (event) => panel.keyPressed(event)
            }

            Rectangle {
                opacity: queryInput.text.length > 0 ? 1 : 0
                visible: opacity > 0
                width: Math.round(48 * Theme.uiScale)
                height: Math.round(48 * Theme.uiScale)
                radius: Math.round(24 * Theme.uiScale)
                color: clearArea.containsMouse ? Theme.itemHoverBg : "transparent"

                Behavior on opacity {
                    NumberAnimation {
                        duration: 120
                        easing.type: Easing.OutCubic
                    }
                }

                Text {
                    anchors.centerIn: parent
                    text: "×"
                    color: Theme.mutedColor
                    font.pixelSize: Math.round(28 * Theme.uiScale)
                }

                MouseArea {
                    id: clearArea
                    anchors.fill: parent
                    enabled: queryInput.text.length > 0
                    hoverEnabled: true
                    onClicked: panel.clearRequested()
                }
            }
        }
    }
}
