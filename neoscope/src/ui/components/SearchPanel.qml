import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The search pill: leading icon (default glyph or plugin search-bar icon),
// the query field, and the clear button.
Item {
    id: root

    property string searchBarIcon: ""

    // Generic searchbar decoration from result.ui.searchBar (task B1):
    // decorationBorder "" = default theme frame, "none" = no frame,
    // "solid" = decorationColor frame. (Rainbow is provided by plugin
    // QML searchbar slot, not a core preset.)
    // decorationWidth 0 = unset
    // (theme default frame thickness, 3 units at uiScale 1).
    property string decorationBorder: ""
    property string decorationColor: ""
    property int decorationWidth: 0
    // When a plugin QML searchbar slot is loaded, suppress the
    // declarative frame so the slot provides the decoration (task C3).
    property bool decorationSuppressed: false

    readonly property bool solidActive: decorationBorder === "solid"
    readonly property int frameMargin: Math.round((decorationWidth > 0 ? decorationWidth : 3) * Theme.uiScale)
    property real radius: Math.round(height / 2)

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

    // Opaque panel background.
    Rectangle {
        id: panelBackground
        anchors.fill: parent
        radius: root.radius
        color: root.decorationBorder === "none" ? Theme.fieldBg : Theme.panelBg
    }

    // Border frame (same inset to avoid layout shift).
    Rectangle {
        id: normalBorder
        anchors.fill: parent
        radius: root.radius
        color: root.solidActive && root.decorationColor !== "" ? root.decorationColor
            : (queryInput.activeFocus ? Theme.accentColor : Theme.borderColor)
        opacity: (root.decorationBorder === "none" || root.decorationSuppressed) ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
    }

    Rectangle {
        id: innerPanel
        anchors.fill: parent
        anchors.margins: root.frameMargin
        radius: Math.round(height / 2)
        color: Theme.fieldBg
        border.color: "transparent"
        border.width: 0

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
                    opacity: root.searchBarIcon === "" ? 1 : 0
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
                    source: root.searchBarIcon !== ""
                        ? "image://theme/" + encodeURIComponent(root.searchBarIcon) : ""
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
                placeholderText: "Search…"
                color: Theme.fgColor
                placeholderTextColor: Theme.mutedColor
                selectedTextColor: Theme.fgColor
                selectionColor: Theme.itemActiveBg
                font.pixelSize: Math.round(30 * Theme.uiScale)
                background: Item {}

                onTextChanged: root.textEdited(text)
                Keys.onPressed: (event) => root.keyPressed(event)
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
                    onClicked: root.clearRequested()
                }
            }
        }
    }

}
