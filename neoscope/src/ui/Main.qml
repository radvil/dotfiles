import QtQuick

import "components"

Window {
    id: root

    // === Screen & scale ===
    readonly property int screenW: (root.screen && root.screen.width > 0) ? root.screen.width : 2560
    readonly property int screenH: (root.screen && root.screen.height > 0) ? root.screen.height : 1440

    // Layout was designed at 2560x1440 (uiScale == 1 there, so sizes are
    // unchanged at that resolution); other screens shrink/grow to fit,
    // clamped so the overlay stays usable on very small/large displays.
    readonly property real uiScale: Math.max(0.6, Math.min(1.4, Math.min(screenW / 2560, screenH / 1440)))

    // === Search bar position ===
    // "top" | "center" (default) | "bottom", from config.json,
    // refreshed on reload_config (paletteChanged).
    property string searchPosition: backend.searchPosition()
    // "top"/"center" sit a little above their nominal anchor points.
    readonly property int searchY: searchPosition === "top"
        ? Math.max(Math.round(80 * uiScale), Math.round(screenH * 0.20))
        : searchPosition === "bottom"
            ? screenH - searchHeight - Math.round(80 * uiScale)
            : Math.round(screenH * 0.42 - searchHeight / 2)

    // === Layout metrics ===
    // Equal block & inline padding around the search pill
    readonly property int panelPad: 0
    readonly property int searchHeight: Math.round(90 * uiScale)
    readonly property int searchRadius: Math.round((searchHeight + panelPad * 2) / 2)

    readonly property int rowHeight: Math.round(80 * uiScale)
    readonly property int rowSpacing: Math.round(8 * uiScale)
    readonly property int listPad: Math.round(16 * uiScale)
    readonly property int maxVisibleRows: 6

    readonly property int maxListHeight: maxVisibleRows * rowHeight + (maxVisibleRows - 1) * rowSpacing + listPad
    readonly property int visibleRowCount: Math.min(results.length, maxVisibleRows)
    readonly property int activeListHeight: results.length === 0
        ? 0
        : Math.min(maxListHeight, visibleRowCount * rowHeight + Math.max(0, visibleRowCount - 1) * rowSpacing + listPad)

    readonly property int listGap: Math.round(16 * uiScale)

    // Results grow downward, unless that would overflow the screen
    // (always upward for "bottom", where there is no room below).
    readonly property bool listAbove: {
        if (searchPosition === "bottom")
            return true
        if (searchPosition !== "center")
            return false
        const belowSpace = screenH - (searchY + searchHeight + listGap)
        const aboveSpace = searchY - listGap
        return belowSpace < activeListHeight && aboveSpace > belowSpace
    }

    // Full-height, pinned window: geometry never changes while
    // searching, so the compositor cannot reposition the window and
    // the search pill stays put at its anchor. All motion (entrance,
    // list growth, flip) happens inside.
    width: Math.round(960 * uiScale)
    height: screenH
    // Pin top-center (honored on X11; Wayland may ignore, where the
    // constant size above still guarantees no repositioning).
    x: Math.round((screenW - width) / 2)
    y: 0
    visible: false
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"

    // === State ===
    property var pal: backend.currentPalette()
    property var results: []
    property int selectedIndex: 0
    property bool dropdownShown: false

    readonly property int panelBaseY: searchPanel.y + searchPanel.height + listGap
    readonly property int resultsY: listAbove ? searchY - listGap - activeListHeight : panelBaseY
    readonly property int slideOffset: Math.round(18 * uiScale)

    // Search-bar icon API: when the selected/hovered result comes from
    // a plugin declaring a searchBarIcon, the leading icon swaps to it.
    readonly property var selectedResult: (results.length > 0 && selectedIndex >= 0 && selectedIndex < results.length)
        ? results[selectedIndex] : null
    readonly property string searchBarIcon: selectedResult && selectedResult.searchBarIcon
        ? selectedResult.searchBarIcon : ""

    // Preview/details slot data for the selected result (recomputed only
    // when the selection changes); empty shapes keep the panel hidden.
    readonly property var selectedPreview: selectedResult
        ? backend.previewForResult(selectedResult)
        : ({ visible: false, title: "", body: "", lines: [], kv: [], image: "", format: "" })
    readonly property var selectedActions: selectedResult
        ? backend.actionsForResult(selectedResult) : []

    // Push palette/scale into the shared Theme singleton (components
    // read it from there instead of receiving them as properties).
    onPalChanged: Theme.pal = pal
    onUiScaleChanged: Theme.uiScale = uiScale
    Component.onCompleted: {
        Theme.pal = pal
        Theme.uiScale = uiScale
    }

    // === Functions ===
    function refreshTheme() {
        root.pal = backend.currentPalette()
        root.searchPosition = backend.searchPosition()
    }

    function resetToEmpty() {
        resultsPanel.collapse()
        searchPanel.text = ""
        root.results = []
        root.selectedIndex = 0
        root.dropdownShown = false
    }

    function syncResults(nextResults) {
        const hadResults = root.results.length > 0
        root.results = nextResults
        root.selectedIndex = 0

        if (nextResults.length === 0) {
            resultsPanel.collapse()
        } else if (!hadResults && !root.dropdownShown) {
            root.dropdownShown = true
            resultsPanel.reveal()
        } else {
            resultsPanel.snapOpen()
        }
    }

    // QML has no Qt.keyToString (that is a C++ QKeySequence helper):
    // build "Ctrl+Alt+Shift+Meta+<key>" ourselves. Returns "" for keys
    // without a name, so they can never match a plugin binding.
    function keyCombo(modifiers, key) {
        let name = ""
        if (key >= Qt.Key_A && key <= Qt.Key_Z)
            name = String.fromCharCode(key)
        else if (key >= Qt.Key_0 && key <= Qt.Key_9)
            name = String.fromCharCode(key)
        else if (key === Qt.Key_Space)
            name = "Space"
        else if (key === Qt.Key_Escape)
            name = "Escape"
        else if (key === Qt.Key_Return || key === Qt.Key_Enter)
            name = "Return"
        else if (key === Qt.Key_Backspace)
            name = "Backspace"
        else if (key === Qt.Key_Delete)
            name = "Delete"
        else if (key === Qt.Key_Down)
            name = "Down"
        else if (key === Qt.Key_Up)
            name = "Up"
        else if (key === Qt.Key_Left)
            name = "Left"
        else if (key === Qt.Key_Right)
            name = "Right"
        else if (key === Qt.Key_BracketLeft)
            name = "["
        else if (key === Qt.Key_BracketRight)
            name = "]"
        if (name === "")
            return ""
        const parts = []
        if ((modifiers & Qt.ControlModifier) !== 0) parts.push("Ctrl")
        if ((modifiers & Qt.AltModifier) !== 0) parts.push("Alt")
        if ((modifiers & Qt.ShiftModifier) !== 0) parts.push("Shift")
        if ((modifiers & Qt.MetaModifier) !== 0) parts.push("Meta")
        parts.push(name)
        return parts.join("+")
    }

    // After a plugin-handled custom action (e.g. delete): re-query
    // and keep the selection index (clamped), overlay stays open.
    function refreshResultsPreservingSelection() {
        const idx = root.selectedIndex
        const nextResults = backend.search(searchPanel.text)
        root.results = nextResults
        if (nextResults.length === 0) {
            root.selectedIndex = 0
            root.dropdownShown = false
            resultsPanel.collapse()
        } else {
            root.selectedIndex = Math.min(idx, nextResults.length - 1)
            root.dropdownShown = true
            resultsPanel.snapOpen()
        }
    }

    // Preview-panel action chip clicked: activate/launch go through
    // launchResult; plugin actions go through activateAction (overlay
    // stays open, selection preserved) exactly like their keybinding.
    function activatePreviewAction(action) {
        if (!root.selectedResult || !action || !action.id)
            return
        const actionId = String(action.id)
        if (actionId === "activate" || actionId === "launch") {
            backend.launchResult(root.selectedResult, false)
        } else if (actionId === "activate-secondary") {
            backend.launchResult(root.selectedResult, true)
        } else if (backend.activateAction(root.selectedResult, actionId)) {
            root.refreshResultsPreservingSelection()
        }
    }

    // === Keyboard ===
    function handleKey(event) {
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0

        // Per-plugin keybindings (e.g. clipboard Ctrl+D delete):
        // only for the selected result's plugin.
        const combo = root.keyCombo(event.modifiers, event.key)
        const pluginAction = (combo !== "" && root.results.length > 0)
            ? backend.keybindingAction(root.results[root.selectedIndex], combo) : ""

        if (pluginAction) {
            if (backend.activateAction(root.results[root.selectedIndex], pluginAction))
                root.refreshResultsPreservingSelection()
            event.accepted = true
        } else if (event.key === Qt.Key_Escape || (ctrl && event.key === Qt.Key_BracketLeft)) {
            hideDebounce.stop()
            root.visible = false
            root.resetToEmpty()
            backend.notifyHidden()
            event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (root.results.length > 0)
                backend.launchResult(root.results[root.selectedIndex], (event.modifiers & Qt.AltModifier) !== 0)
            event.accepted = true
        } else if (event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_N)) {
            if (root.results.length > 0)
                root.selectedIndex = (root.selectedIndex + 1) % root.results.length
            event.accepted = true
        } else if (event.key === Qt.Key_Up || (ctrl && event.key === Qt.Key_P)) {
            if (root.results.length > 0)
                root.selectedIndex = (root.selectedIndex - 1 + root.results.length) % root.results.length
            event.accepted = true
        } else if (ctrl && event.key === Qt.Key_H) {
            backend.cycleColorscheme(-1)
            event.accepted = true
        } else if (ctrl && event.key === Qt.Key_L) {
            backend.cycleColorscheme(1)
            event.accepted = true
        }
    }

    // === Backend events ===
    Connections {
        target: backend
        function onPaletteChanged() {
            root.refreshTheme()
        }
        function onVisibilityChanged(vis) {
            root.visible = vis
            if (vis) {
                root.refreshTheme()
                root.resetToEmpty()
                content.opacity = 0
                content.scale = 0.97
                entranceAnim.restart()
                searchPanel.forceInputFocus()
            } else {
                hideDebounce.stop()
                root.resetToEmpty()
            }
        }
        function onQueryInjected(text, submit) {
            searchPanel.text = text
            searchPanel.cursorPosition = text.length
            root.syncResults(backend.search(text))
            if (submit && root.results.length > 0) {
                backend.launchResult(root.results[0], false)
            }
        }
    }

    // Auto-hide when the overlay loses focus.
    Timer {
        id: hideDebounce
        interval: 100
        repeat: false
        onTriggered: {
            if (!root.active && root.visible) {
                root.visible = false
                root.resetToEmpty()
                backend.notifyHidden()
            }
        }
    }

    onActiveChanged: {
        if (!active && visible) {
            hideDebounce.restart()
        } else {
            hideDebounce.stop()
        }
    }

    // === Entrance motion ===
    // Quick fade + slight scale-up from the anchor edge.
    ParallelAnimation {
        id: entranceAnim

        NumberAnimation {
            target: content
            property: "opacity"
            from: 0
            to: 1
            duration: 160
            easing.type: Easing.OutCubic
        }

        NumberAnimation {
            target: content
            property: "scale"
            from: 0.97
            to: 1.0
            duration: 220
            easing.type: Easing.OutCubic
        }
    }

    Item {
        id: content
        anchors.fill: parent
        transformOrigin: root.searchPosition === "bottom" ? Item.Bottom : Item.Top

        SearchPanel {
            id: searchPanel
            y: root.searchY
            height: root.searchHeight
            radius: root.searchRadius
            searchBarIcon: root.searchBarIcon
            rainbowBorder: !!(root.selectedResult && root.selectedResult.ui && root.selectedResult.ui.border === "rainbow")

            onTextEdited: (text) => root.syncResults(backend.search(text))
            onClearRequested: {
                root.resetToEmpty()
                searchPanel.forceInputFocus()
            }
            onKeyPressed: (event) => root.handleKey(event)
        }

        ResultsPanel {
            id: resultsPanel
            panelY: root.resultsY
            listHeight: root.activeListHeight
            slideOffset: root.slideOffset
            rowHeight: root.rowHeight
            rowSpacing: root.rowSpacing
            rowRadius: root.searchRadius
            results: root.results
            selectedIndex: root.selectedIndex

            onEntryActivated: (entry) => backend.launchResult(entry, false)
            onEntryHovered: (index) => root.selectedIndex = index
        }

        // Preview/details panel for the selected result: below the results
        // list, or above it when the list flips up (listAbove). Height is 0
        // whenever the panel hides itself, so no layout shift when absent.
        PreviewPanel {
            id: previewPanel
            y: root.listAbove
                ? resultsPanel.y - previewPanel.height - root.listGap
                : resultsPanel.y + resultsPanel.height + root.listGap
            rowRadius: root.searchRadius
            preview: root.selectedPreview
            actions: root.selectedActions

            onActionActivated: (action) => root.activatePreviewAction(action)
        }

    }
}
