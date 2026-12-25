import QtQuick

// Google rainbow searchbar slot: animated gradient border frame.
// Display-only; context injected by core (result/payload/themePal/uiScale).
// Draws a gradient ring (transparent center) so the search field shows through.
Item {
    id: root

    property var result: ({})
    property var payload: ({})
    property var themePal: ({})
    property real uiScale: 1

    readonly property int frameMargin: Math.round(3 * uiScale)

    anchors.fill: parent

    Item {
        id: rainbowFrame

        property real offset: 0

        anchors.fill: parent

        NumberAnimation on offset {
            running: root.visible
            from: 0
            to: 1
            duration: 8000
            loops: Animation.Infinite
        }

        Canvas {
            id: rainbowCanvas
            anchors.fill: parent
            onPaint: {
                const ctx = getContext("2d")
                const w = width
                const h = height
                ctx.clearRect(0, 0, w, h)
                const r = h / 2
                const m = root.frameMargin
                const ir = Math.max(0, r - m)

                // Fill outer rounded rect with animated gradient.
                ctx.save()
                ctx.beginPath()
                ctx.moveTo(r, 0)
                ctx.lineTo(w - r, 0)
                ctx.arcTo(w, 0, w, r, r)
                ctx.arcTo(w, h, w - r, h, r)
                ctx.lineTo(r, h)
                ctx.arcTo(0, h, 0, h - r, r)
                ctx.arcTo(0, 0, r, 0, r)
                ctx.closePath()
                ctx.clip()

                const cycle = w
                const total = cycle * 2
                const x0 = -cycle * rainbowFrame.offset
                const grad = ctx.createLinearGradient(x0, 0, x0 + total, 0)
                const colors = ["#4285F4", "#EA4335", "#FBBC05", "#34A853", "#4285F4", "#EA4335", "#FBBC05", "#34A853", "#4285F4"]
                for (let i = 0; i < colors.length; i++)
                    grad.addColorStop(i / (colors.length - 1), colors[i])
                ctx.fillStyle = grad
                ctx.fillRect(0, 0, w, h)
                ctx.restore()

                // Punch transparent hole for the search field.
                ctx.save()
                ctx.globalCompositeOperation = "destination-out"
                ctx.beginPath()
                ctx.moveTo(m + ir, m)
                ctx.lineTo(w - m - ir, m)
                ctx.arcTo(w - m, m, w - m, m + ir, ir)
                ctx.arcTo(w - m, h - m, w - m - ir, h - m, ir)
                ctx.lineTo(m + ir, h - m)
                ctx.arcTo(m, h - m, m, h - m - ir, ir)
                ctx.arcTo(m, m, m + ir, m, ir)
                ctx.closePath()
                ctx.fillStyle = "#ffffff"
                ctx.fill()
                ctx.restore()
            }

            Component.onCompleted: requestPaint()

            Connections {
                target: rainbowFrame
                function onOffsetChanged() { rainbowCanvas.requestPaint() }
            }
        }
    }
}
