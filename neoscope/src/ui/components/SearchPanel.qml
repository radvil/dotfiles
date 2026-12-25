import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The search pill: leading icon (default glyph or plugin search-bar icon),
// the query field, and the clear button.
Rectangle {
    id: panel

    property string searchBarIcon: ""
    property bool rainbowBorder: false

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
    color: panel.rainbowBorder ? "transparent" : Theme.panelBg
    border.color: "transparent"
    border.width: 0

    // Moving Google-color gradient border (plugin-controlled via rainbowBorder).
    Item {
        id: rainbowFrame
        anchors.fill: parent
        visible: opacity > 0
        opacity: panel.rainbowBorder ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }

        property real offset: 0
        NumberAnimation on offset {
            running: panel.rainbowBorder
            from: 0
            to: 1
            duration: 8000
            loops: Animation.Infinite
        }

        Canvas {
            id: rainbowCanvas
            anchors.fill: parent
            onPaint: {
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                var r = height / 2
                // rounded clip
                ctx.beginPath()
                ctx.moveTo(r, 0)
                ctx.lineTo(width - r, 0)
                ctx.arcTo(width, 0, width, r, r)
                ctx.arcTo(width, height, width - r, height, r)
                ctx.lineTo(r, height)
                ctx.arcTo(0, height, 0, height - r, r)
                ctx.arcTo(0, 0, r, 0, r)
                ctx.closePath()
                ctx.clip()

                // Animate by exactly one cycle width so start/end frames match.
                var cycle = width
                var total = cycle * 2
                var x0 = -cycle * rainbowFrame.offset
                var grad = ctx.createLinearGradient(x0, 0, x0 + total, 0)
                var colors = ["#4285F4", "#EA4335", "#FBBC05", "#34A853", "#4285F4", "#EA4335", "#FBBC05", "#34A853", "#4285F4"]
                for (var i = 0; i < colors.length; i++) {
                    grad.addColorStop(i / (colors.length - 1), colors[i])
                }
                ctx.fillStyle = grad
                ctx.fillRect(0, 0, width, height)
            }
            Connections {
                target: rainbowFrame
                function onOffsetChanged() { rainbowCanvas.requestPaint() }
            }
            Component.onCompleted: requestPaint()
        }
    }

    // Normal border frame (same inset as rainbow to avoid layout shift).
    Rectangle {
        id: normalBorder
        anchors.fill: parent
        radius: panel.radius
        color: queryInput.activeFocus ? Theme.accentColor : Theme.borderColor
        opacity: panel.rainbowBorder ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
    }

    Rectangle {
        id: innerPanel
        anchors.fill: parent
        anchors.margins: Math.round(3 * Theme.uiScale)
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
                placeholderText: "Search…"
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
