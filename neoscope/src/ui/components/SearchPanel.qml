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
    // "rainbow" = animated preset, "solid" = decorationColor frame.
    // decorationWidth 0 = unset
    // (theme default frame thickness, 3 units at uiScale 1).
    property string decorationBorder: ""
    property string decorationColor: ""
    property int decorationWidth: 0
    // When a plugin QML searchbar slot is loaded, suppress the
    // declarative frame so the slot provides the decoration (task C3).
    property bool decorationSuppressed: false

    readonly property bool rainbowActive: decorationBorder === "rainbow"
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

    // Opaque panel background. Hidden during the rainbow preset so the
    // animated gradient frame shows through; fades with the same timing as
    // the frame layers to keep the crossfade smooth.
    Rectangle {
        id: panelBackground
        anchors.fill: parent
        radius: root.radius
        color: root.decorationBorder === "none" ? Theme.fieldBg : Theme.panelBg
        opacity: root.rainbowActive ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
    }

    // Moving Google-color gradient border (the "rainbow" decoration preset).
    Item {
        id: rainbowFrame
        anchors.fill: parent
        visible: opacity > 0
        opacity: (root.rainbowActive && !root.decorationSuppressed) ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }

        property real offset: 0
        NumberAnimation on offset {
            running: root.rainbowActive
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
        radius: root.radius
        color: root.solidActive && root.decorationColor !== "" ? root.decorationColor
            : (queryInput.activeFocus ? Theme.accentColor : Theme.borderColor)
        opacity: (root.rainbowActive || root.decorationBorder === "none" || root.decorationSuppressed) ? 0 : 1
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
