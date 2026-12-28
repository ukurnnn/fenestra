pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import "dock-config.js" as DockConfigJs
import "."

PanelWindow {
    id: root

    readonly property string normalizedEdge: DockConfigJs.normalizePosition(DockConfig.effectivePosition)
    readonly property bool vertical: normalizedEdge === "left" || normalizedEdge === "right"
    readonly property bool topEdge: normalizedEdge === "top"
    // The bar is a normal exclusive-zone surface; the dock is an auto-hiding
    // overlay, so it keeps exclusiveZone 0 and positions itself below the bar
    // instead of reserving screen space while hidden.
    property var statusBarPanel: null
    readonly property int barReserve: statusBarPanel?.visible && BarConfig.edgeOn(root.screen) !== "" ? BarConfig.panelThickness : 0
    readonly property int barOffset: root.normalizedEdge === BarConfig.effectivePosition ? root.barReserve : 0
    readonly property int topReserve: BarConfig.effectivePosition === "top" ? root.barReserve : 0
    readonly property int bottomReserve: BarConfig.effectivePosition === "bottom" ? root.barReserve : 0
    readonly property int leftReserve: BarConfig.effectivePosition === "left" ? root.barReserve : 0
    readonly property int rightReserve: BarConfig.effectivePosition === "right" ? root.barReserve : 0
    readonly property int iconCellSize: DockConfig.effectiveIconSize
    readonly property real iconFill: 0.76
    readonly property int iconGap: Math.round(iconCellSize * 0.11)
    readonly property int iconInset: Math.round(iconCellSize * (1 - root.iconFill))
    readonly property int dockPadding: Math.round(iconCellSize * 0.22)
    // One continuous lens around the whole dock. Icons remain an inset
    // layer, not a row of separate glass effects.
    readonly property int dockRadius: Theme.glassEnabled
        ? Math.round((iconCellSize + 2 * dockPadding) * 0.36)
        : Math.round(iconCellSize * 0.3)
    readonly property int hiddenDirection: root.normalizedEdge === "bottom" || root.normalizedEdge === "right" ? 1 : -1
    // Bound the long axis to this output's usable extent, not the number of pins.
    // The short dock retains its original icon size and centered footprint.
    readonly property int dockW: root.vertical ? root.iconCellSize + root.dockPadding * 2
        : Math.min(Math.max(0, width - leftReserve - rightReserve), dockRow.implicitWidth + root.dockPadding * 2)
    readonly property int dockH: !root.vertical ? root.iconCellSize + root.dockPadding * 2
        : Math.min(Math.max(0, height - topReserve - bottomReserve), dockRow.implicitHeight + root.dockPadding * 2)
    readonly property real verticalDockY: root.topReserve + Math.max(0, (root.height - root.topReserve - root.bottomReserve - root.dockH) / 2)
    readonly property real horizontalDockX: root.leftReserve + Math.max(0, (root.width - root.leftReserve - root.rightReserve - root.dockW) / 2)
    // The Studio projects the revealed surface even during auto-hide.
    readonly property real restingX: !vertical ? horizontalDockX : normalizedEdge === "left"
        ? barOffset + stripHeight : width - barOffset - stripHeight - dockW
    readonly property real restingY: vertical ? verticalDockY : topEdge
        ? barOffset + stripHeight : height - barOffset - stripHeight - dockH

    anchors { top: true; bottom: true; left: true; right: true }
    property int stripHeight: 12
    readonly property int stripExtra: 24
    implicitWidth: 0
    implicitHeight: 0
    color: "transparent"
    screen: DockConfig.placement.screen
    visible: !!DockConfig.placement.screen && !DockConfig.placement.remapping && DockConfig.effectiveEnabled && !DockConfig.presentation.suppressed
    signal launcherRequested()
    readonly property bool launcherOnly: DockConfig.resolvedPins.length === 0
    // Protect just the local monochrome glyph in Manual Clear; the rest
    // of the dock keeps the requested film opacity.
    readonly property color glyphReadingFace: dockSurface.glassFace
    readonly property real manualGlyphCoverage: Theme.glassManual
        ? Theme.glassMinimumCoverage(glyphReadingFace, Theme.fg, Theme.fg, Theme.glassBarContrastCoverage) : 0
    readonly property real manualGlyphAlpha: !Theme.glassManual || glyphReadingFace.a >= 1 ? 0
        : Math.max(0, Math.min(1, (manualGlyphCoverage - glyphReadingFace.a) / (1 - glyphReadingFace.a)))
    readonly property color fallbackGlyphInk: Theme.glassManual
        ? Theme.glassSafeInk(Theme.fg, glyphReadingFace, manualGlyphCoverage)
        : Theme.glassEnabled ? Theme.barStatusInk(Theme.fg) : Theme.fg
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "quickshell-dock"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region {
        Region { item: stripMouse }
        Region { item: root.revealed ? dockMouse : null }
        Region { item: root.revealed ? dockSurface : null }
        Region { item: actions.visible ? actions : null }
    }

    BackgroundEffect.blurRegion: Region {
        Region {
            // Retain the backdrop until the last exiting frame disappears.
            // Input still detaches immediately when revealed becomes false.
            item: Theme.glassEnabled && Theme.glassBlur && root.revealProgress > 0 && dockSurface.visible ? dockSurface : null
            radius: dockSurface.effectiveRadius
        }
    }

    property bool revealed: false
    // Animate presentation, never the geometry inputs. A bar/dock edge
    // change or a pin count change must not leave the hitbox travelling.
    property real revealProgress: 0
    readonly property bool revealMotion: Theme.motionEnabled && !root.dragging && root.visible
    function syncReveal(withMotion) {
        revealAnimation.stop()
        const target = revealed ? 1 : 0
        const duration = revealed ? (Theme.materialMotion ? Theme.materialSpatial : Theme.motionEnter) : Theme.motionExit
        if (!withMotion || !revealMotion || duration <= 0 || Math.abs(target-revealProgress) < 0.001) {
            revealProgress = target
            return
        }
        revealAnimation.from = revealProgress
        revealAnimation.to = target
        revealAnimation.duration = Math.max(1, Math.round(duration * Math.abs(target-revealProgress)))
        revealAnimation.easing.type = revealed ? Easing.OutCubic : Easing.InCubic
        revealAnimation.start()
    }
    onRevealedChanged: {
        if (!revealed) menuPin = null
        syncReveal(true)
    }
    onRevealMotionChanged: if (!revealMotion) syncReveal(false)
    NumberAnimation { id: revealAnimation; target: root; property: "revealProgress" }
    readonly property var runningIds: {
        const ids = Object.create(null)
        if (root.visible) {
            for (const win of CompositorService.windows) {
                if (!win.app_id) continue
                const key = DockConfig.canonicalPin(win.app_id)
                if (!ids[key]) ids[key] = []
                ids[key].push(win)
            }
        }
        return ids
    }

    function activate(entry, newInstance) {
        if (root.launcherOnly) {
            root.launcherRequested()
            return
        }
        const windows = root.runningIds[DockConfig.canonicalPin(entry.id)]
        if (!newInstance && windows?.length) {
            const next = (windows.findIndex(w => w.is_focused) + 1) % windows.length
            const command = CompositorService.focusWindowCommand(windows[next].id)
            if (command.length) Quickshell.execDetached(command)
        } else {
            entry.execute()
        }
    }
    property bool dragging: false
    property Item menuPin: null
    onNormalizedEdgeChanged: menuPin = null
    readonly property bool hovered: stripMouse.containsMouse || dockMouse.containsMouse || dockHover.hovered || menuHover.hovered
    readonly property bool zoomEnabled: visible && revealed && !dragging && Theme.motionEnabled && DockConfig.magnification
    readonly property bool tracking: zoomEnabled && dockHover.hovered && !menuPin && !pinsView.moving
    readonly property real pitch: iconCellSize + iconGap
    readonly property real pointerAxis: vertical ? dockHover.point.position.y - pinsView.y + pinsView.contentY
                                               : dockHover.point.position.x - pinsView.x + pinsView.contentX
    readonly property int zoomDuration: Theme.motionDuration(10500 / DockConfig.zoomSpeed)
    readonly property real gain: Math.min(1, DockConfig.zoomPercent * Theme.motionIntensity / 100)
    readonly property int visualOrigin: vertical ? (hiddenDirection > 0 ? Item.Right : Item.Left)
                                               : (topEdge ? Item.Top : Item.Bottom)

    function cancelHide() { hideTimer.stop() }
    function scheduleHide() { hideTimer.restart() }
    function syncHover() {
        if (root.dragging) return
        if (root.hovered) {
            root.cancelHide()
            root.revealed = true
        } else {
            root.scheduleHide()
        }
    }

    // Keep focus with the client. Only the menu rectangle accepts extra
    // input, and only while a user has explicitly opened it.
    GlassSurface {
        id: actions
        visible: root.revealed && !!root.menuPin
        z: 20
        readingSurface: true
        radius: Theme.tileRadius
        readonly property var pin: root.menuPin
        readonly property var windows: pin ? root.runningIds[pin.normalizedId] ?? [] : []
        readonly property real center: pin ? pin.axis - pinsView.offset + (root.vertical
            ? dockSurface.y + pinsView.y : dockSurface.x + pinsView.x) : 0
        readonly property real gap: 6
        width: Math.min(290 * FontConfig.scale, Math.max(0, root.width-root.leftReserve-root.rightReserve-12))
        height: Math.min(list.contentHeight + 16, Math.max(0, root.height-root.topReserve-root.bottomReserve-12))
        x: Math.max(root.leftReserve, Math.min(root.width - width - root.rightReserve,
            root.vertical ? (root.hiddenDirection > 0 ? dockSurface.x-width-gap : dockSurface.x+dockSurface.width+gap) : center-width/2))
        y: Math.max(root.topReserve, Math.min(root.height - height - root.bottomReserve,
            !root.vertical ? (root.topEdge ? dockSurface.y+dockSurface.height+gap : dockSurface.y-height-gap) : center-height/2))
        HoverHandler {
            id: menuHover
            onHoveredChanged: root.syncHover()
        }
        ListView {
            id: list
            anchors.fill: parent
            anchors.margins: 8
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: !actions.pin ? [] : [
                {label:I18n.t("Новое окно", "New window") + " · " + actions.pin.entry.name, action:"launch"},
                ...actions.windows.map(w => ({label:w.title || w.app_id, win:w, action:"focus"})),
                {label:I18n.t("Убрать из дока", "Unpin from dock"), action:"unpin"}
            ]
            delegate: Rectangle {
                id: choice
                required property var modelData
                width: list.width
                height: Math.round(38 * FontConfig.scale)
                radius: Math.min(height / 2, Theme.tileRadius)
                color: Theme.tileFill(!!modelData.win?.is_focused, tap.containsMouse)
                Accessible.role: Accessible.MenuItem
                Accessible.name: modelData.label
                function choose() {
                    if (!actions.pin) return
                    const app = actions.pin.entry
                    const row = modelData
                    root.menuPin = null
                    if (row.action === "launch") root.activate(app, true)
                    else if (row.action === "unpin") DockConfig.togglePin(app.id)
                    else {
                        const command = CompositorService.focusWindowCommand(row.win.id)
                        if (command.length) Quickshell.execDetached(command)
                    }
                    root.syncHover()
                }
                Accessible.onPressAction: choose()
                Text {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: preview.item?.hasContent ? preview.width + 12 : 10
                    verticalAlignment: Text.AlignVCenter
                    text: choice.modelData.label
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.tileInk(!!choice.modelData.win?.is_focused, tap.containsMouse, tap.pressed, choice.color)
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(12 * FontConfig.scale)
                }
                Loader {
                    id: preview
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 52 * FontConfig.scale
                    height: parent.height - 4
                    readonly property var window: choice.modelData.win
                    readonly property var sourceWindow: {
                        if (!actions.visible || !tap.containsMouse || !window?.title || !window.app_id) return null
                        const matches = ToplevelManager.toplevels.values.filter(t =>
                            t.appId === window.app_id && t.title === window.title)
                        return matches.length === 1 && actions.windows.filter(w => w.title === window.title).length === 1
                            ? matches[0] : null
                    }
                    active: !!sourceWindow
                    sourceComponent: ScreencopyView {
                        captureSource: preview.sourceWindow
                        live: false
                        paintCursor: false
                        constraintSize: Qt.size(preview.width, preview.height)
                    }
                }
                MouseArea {
                    id: tap
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: choice.choose()
                }
            }
        }
    }

    Timer {
        id: hideTimer
        interval: 300
        repeat: false
        onTriggered: if (!root.dragging && !root.hovered) root.revealed = false
    }

    onVisibleChanged: if (!visible) root.revealed = false

    // Qt sends `entered` to the new MouseArea before `exited` to the old one,
    // so both handlers defer the decision until the hover state has settled.
    // Зона показа дока — только у его собственной позиции, а не по всему краю.
    MouseArea {
        id: stripMouse
        x: {
            if (root.normalizedEdge === "left") return root.barOffset
            if (root.normalizedEdge === "right") return parent.width - root.barOffset - root.stripHeight
            return Math.max(root.leftReserve, root.horizontalDockX - root.stripExtra)
        }
        y: {
            if (root.vertical) return Math.max(root.topReserve, root.verticalDockY - root.stripExtra)
            return root.topEdge ? root.barOffset : parent.height - root.barOffset - root.stripHeight
        }
        width: root.vertical ? root.stripHeight
                             : Math.min(Math.max(0, parent.width - root.leftReserve - root.rightReserve), root.dockW + root.stripExtra * 2)
        height: root.vertical
                    ? Math.min(Math.max(0, parent.height - root.topReserve - root.bottomReserve), root.dockH + root.stripExtra * 2)
                    : root.stripHeight
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        onEntered: Qt.callLater(root.syncHover)
        onExited: Qt.callLater(root.syncHover)
    }

    MouseArea {
        id: dockMouse
        x: {
            if (root.vertical) return root.normalizedEdge === "left" ? root.barOffset : parent.width - root.barOffset - root.dockW - root.stripHeight
            return root.horizontalDockX
        }
        y: {
            if (root.vertical) return root.verticalDockY
            return root.topEdge ? root.barOffset : parent.height - root.barOffset - root.stripHeight - root.dockH
        }
        width: root.vertical ? root.dockW + root.stripHeight : root.dockW
        height: root.vertical ? root.dockH : root.dockH + root.stripHeight
        enabled: root.revealed
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        onEntered: Qt.callLater(root.syncHover)
        onExited: Qt.callLater(root.syncHover)
    }

    GlassSurface {
        id: dockSurface
        x: root.restingX + (root.vertical ? root.hiddenDirection * (1-root.revealProgress) * (root.dockW + root.stripHeight + 4) : 0)
        y: root.restingY + (root.vertical ? 0 : root.hiddenDirection * (1-root.revealProgress) * (root.dockH + root.stripHeight + 4))
        width: root.dockW
        height: root.dockH
        radius: root.dockRadius
        materialKind: "chrome"
        base: Theme.glassPanel
        edge: Theme.glassBorder
        borderWidth: 1
        highlight: true
        sheen: false
        opacity: root.revealProgress
        scale: Theme.motionEnabled ? 1 - (Theme.materialMotion ? 0.075 : 0.04)
            * (Theme.motionIntensity ?? 1) * (1 - root.revealProgress) : 1

        HoverHandler {
            id: dockHover
            onHoveredChanged: {
                if (hovered) root.cancelHide()
                else root.scheduleHide()
            }
        }


        // Reserve stable space at both ends only if the un-guttered pin
        // strip would already overflow. The indicator cannot cover a pin,
        // change its hitbox, or cause a scroll/relayout feedback loop.
        readonly property real longExtent: root.vertical ? height : width
        readonly property real pinsExtent: root.vertical ? dockRow.implicitHeight : dockRow.implicitWidth
        readonly property bool needsScroll: pinsExtent > Math.max(0, longExtent - 2 * root.dockPadding) + 0.5
        readonly property real cueGutter: needsScroll ? Math.max(0, Math.min(
            Math.round(root.iconCellSize * 0.28),
            Math.floor((longExtent - 2 * root.dockPadding - root.iconCellSize) / 2))) : 0

        Flickable {
            id: pinsView
            anchors.fill: parent
            anchors.topMargin: root.dockPadding + (root.vertical ? dockSurface.cueGutter : 0)
            anchors.bottomMargin: anchors.topMargin
            anchors.leftMargin: root.dockPadding + (root.vertical ? 0 : dockSurface.cueGutter)
            anchors.rightMargin: anchors.leftMargin
            contentWidth: Math.max(width, dockRow.implicitWidth)
            contentHeight: Math.max(height, dockRow.implicitHeight)
            readonly property bool crowded: root.vertical ? contentHeight > height : contentWidth > width
            readonly property real offset: root.vertical ? contentY : contentX
            readonly property real maxOffset: Math.max(0, root.vertical ? contentHeight - height : contentWidth - width)
            readonly property bool hasPrevious: crowded && offset > 0.5
            readonly property bool hasNext: crowded && offset < maxOffset - 0.5
            interactive: crowded
            clip: crowded
            flickableDirection: root.vertical ? Flickable.VerticalFlick : Flickable.HorizontalFlick
            boundsBehavior: Flickable.StopAtBounds
        }

        // A lightweight, purely visual cue in a dedicated margin. It
        // follows the scroll position, but deliberately does not own hover,
        // clicks, or drag input (including during reveal/hide).
        component ScrollCue: Item {
            id: cue
            required property bool leading
            width: root.vertical ? pinsView.width : dockSurface.cueGutter
            height: root.vertical ? dockSurface.cueGutter : pinsView.height
            x: root.vertical ? pinsView.x : (leading ? pinsView.x - width : pinsView.x + pinsView.width)
            y: root.vertical ? (leading ? pinsView.y - height : pinsView.y + pinsView.height) : pinsView.y
            visible: dockSurface.cueGutter >= 8 && (leading ? pinsView.hasPrevious : pinsView.hasNext)
            enabled: false
            Accessible.ignored: true
            Rectangle {
                id: cueBacking
                anchors.centerIn: parent
                width: root.vertical ? Math.min(parent.width, 24) : parent.width
                height: root.vertical ? parent.height : Math.min(parent.height, 24)
                radius: Math.min(width, height) / 2
                color: Theme.barSurfaceTint(Theme.glassCardHover)
            }
            Text {
                anchors.centerIn: parent
                text: cue.leading ? "‹" : "›"
                rotation: root.vertical ? 90 : 0
                color: Theme.readableInk(Theme.fgMuted, cueBacking.color)
                font.family: FontConfig.family
                font.pixelSize: Math.min(20, Math.max(12, Math.round(dockSurface.cueGutter + 3)))
                font.weight: Font.DemiBold
            }
        }
        ScrollCue { id: previousCue; leading: true }
        ScrollCue { id: nextCue; leading: false }

        // Ordinary mouse wheels only produce vertical deltas, even over a
        // horizontal dock. Touchpads can provide pixel deltas in either axis.
        MouseArea {
            anchors.fill: parent
            enabled: pinsView.crowded
            acceptedButtons: Qt.NoButton
            onWheel: wheel => {
                const axis = p => root.vertical ? (p.y || p.x) : (p.x || p.y)
                const delta = axis(wheel.pixelDelta) || axis(wheel.angleDelta) / 120 * (root.iconCellSize + root.iconGap)
                if (!delta) { wheel.accepted = false; return }
                pinsView.cancelFlick()
                if (root.vertical) {
                    pinsView.contentY = Math.max(0, Math.min(pinsView.contentHeight - pinsView.height, pinsView.contentY - delta))
                } else {
                    pinsView.contentX = Math.max(0, Math.min(pinsView.contentWidth - pinsView.width, pinsView.contentX - delta))
                }
            }
        }
        GridLayout {
            id: dockRow
            parent: pinsView.contentItem
            anchors.centerIn: parent
            columns: root.vertical ? 1 : Math.max(1, dockIcons.count)
            rows: root.vertical ? Math.max(1, dockIcons.count) : 1
            flow: root.vertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
            rowSpacing: root.iconGap
            columnSpacing: root.iconGap

            Repeater {
                id: dockIcons
                model: root.launcherOnly ? [{id: "", icon: ""}] : DockConfig.resolvedPins

                delegate: Item {
                    id: iconDelegate
                    required property var modelData
                    required property int index
                    property var entry: modelData
                    property bool dragged: false
                    readonly property bool hovered: iconMouse.containsMouse
                    readonly property bool running: !!root.runningIds[normalizedId]
                    readonly property bool focusedApp: root.runningIds[normalizedId]?.some(w => w.is_focused) ?? false
                    readonly property real axis: (root.vertical ? y : x) + root.iconCellSize / 2
                    readonly property bool inViewport: !pinsView.crowded || (along >= 0
                        && along <= (root.vertical ? pinsView.height : pinsView.width))
                    readonly property bool followsPointer: inViewport && root.tracking
                    readonly property real distance: followsPointer ? (axis - root.pointerAxis) / root.pitch : 0
                    readonly property real phase: Math.min(1, Math.abs(distance) / DockConfig.zoomRadius)
                    // Integrate the cosine kernel away from the pointer. The
                    // resulting displacement is odd and flat at the boundary.
                    readonly property real weight: (1 + Math.cos(Math.PI * phase)) / 2
                    readonly property real spread: Math.sign(distance) * root.gain * root.iconCellSize
                        * (phase + Math.sin(Math.PI * phase) / Math.PI) * Math.min(1.2, DockConfig.zoomRadius * 0.30)
                    readonly property real along: axis - pinsView.offset
                    readonly property real clearance: Math.max(0, Math.min(along,
                        (root.vertical ? pinsView.height : pinsView.width) - along) - root.iconCellSize / 2)
                    readonly property real room: root.vertical ? Math.max(0, root.verticalDockY - root.topReserve)
                        : Math.max(0, root.horizontalDockX - root.leftReserve)
                    readonly property real available: room + clearance + root.dockPadding + dockSurface.cueGutter
                    property real expansion: followsPointer ? Math.min(root.gain * weight, Math.max(0,
                        (available * 2 + root.iconInset) / (root.iconCellSize - root.iconInset))) : 0
                    property real push: followsPointer ? Math.sign(spread) * Math.min(Math.abs(spread),
                        Math.max(0, available - root.gain * weight * root.iconCellSize / 2)) : 0
                    Behavior on expansion {
                        enabled: root.zoomEnabled && iconDelegate.inViewport
                        NumberAnimation { duration: root.zoomDuration; easing.type: Easing.OutCubic }
                    }
                    Behavior on push {
                        enabled: root.zoomEnabled && iconDelegate.inViewport
                        NumberAnimation { duration: root.zoomDuration; easing.type: Easing.OutCubic }
                    }
                    readonly property bool feedbackMotion: Theme.materialMotion && !root.dragging && root.revealed
                    z: iconMouse.drag.active ? 2 : 0
                    opacity: iconMouse.drag.active ? 0.8 : 1
                    property string iconName: String(entry.icon || "")
                    property string iconSource: {
                        if (iconName === "") return ""
                        if (iconName.indexOf("/") !== -1 || iconName.indexOf("file://") === 0)
                            return iconName.indexOf("file://") === 0 ? iconName : ("file://" + iconName)
                        return Quickshell.iconPath(iconName, "application-x-executable")
                    }
                    property string normalizedId: DockConfig.canonicalPin(entry.id)
                    readonly property bool fallbackGlyphShown: root.launcherOnly
                        || iconSource === "" || dockIcon.status === Image.Error

                    width: root.iconCellSize
                    height: root.iconCellSize
                    Layout.preferredWidth: root.iconCellSize
                    Layout.preferredHeight: root.iconCellSize
                    Layout.maximumWidth: root.iconCellSize
                    Layout.maximumHeight: root.iconCellSize
                    Layout.alignment: Qt.AlignCenter

                    Rectangle {
                        anchors.fill: parent
                        radius: Math.round(root.iconCellSize * (Theme.glassEnabled ? 0.33 : 0.28))
                        // A recessed, local highlight instead of a shader/backdrop
                        // for each app. The lens belongs to dockSurface alone.
                        color: Theme.glassManual && iconDelegate.fallbackGlyphShown ? "transparent"
                            : Theme.glassEnabled
                            ? Theme.glassTint(Theme.fg, iconMouse.pressed && !root.dragging ? 0.20 : iconDelegate.hovered ? 0.11 : 0)
                            : iconMouse.pressed && Theme.materialActive && !root.dragging ? Theme.primaryContainer
                            : iconDelegate.hovered ? Theme.glassCardHover : "transparent"
                        border.width: Theme.glassEnabled && iconDelegate.hovered ? 1 : 0
                        border.color: Theme.glassTint(Theme.fg, iconMouse.pressed ? 0.24 : 0.13)
                        Behavior on color {
                            enabled: iconDelegate.feedbackMotion
                            ColorAnimation { duration: Theme.motionFeedback }
                        }
                    }

                    Item {
                        id: artwork
                        objectName: "dockArtwork"
                        // Overflow clips input and plates only. Present the
                        // artwork on the same surface outside that clip.
                        parent: pinsView.crowded && root.zoomEnabled ? dockSurface : iconDelegate
                        readonly property bool lifted: parent === dockSurface
                        visible: !lifted || iconDelegate.inViewport
                        width: root.iconCellSize - root.iconInset
                        height: width
                        x: root.iconInset / 2 + (lifted ? pinsView.x + dockRow.x + iconDelegate.x - pinsView.contentX : 0)
                        y: root.iconInset / 2 + (lifted ? pinsView.y + dockRow.y + iconDelegate.y - pinsView.contentY : 0)
                        z: 1 + iconDelegate.expansion
                        scale: root.zoomEnabled ? 1 + iconDelegate.expansion : 1
                        transformOrigin: root.visualOrigin
                        transform: Translate {
                            x: root.zoomEnabled && !root.vertical ? iconDelegate.push : 0
                            y: root.zoomEnabled && root.vertical ? iconDelegate.push : 0
                        }

                        // Fallback glyphs are text, unlike app artwork. A
                        // small local reading plate keeps them legible even
                        // when the dock is over an opposing bright window.
                        Rectangle {
                            objectName: "dockFallbackPlate"
                            anchors.fill: parent
                            radius: Math.round(width * 0.30)
                            visible: Theme.glassEnabled && iconDelegate.fallbackGlyphShown
                            // Manual hover/press reinforces the same pigment
                            // rather than adding an opposing highlight.
                            color: Theme.glassManual
                                ? Theme.glassTint(root.glyphReadingFace,
                                    Math.min(1, Math.max(0.16, root.manualGlyphAlpha
                                        + (iconMouse.pressed && !root.dragging ? 0.06 : iconDelegate.hovered ? 0.035 : 0))))
                                : Theme.barSurfaceTint(Theme.glassPanel)
                        }

                        Image {
                            id: dockIcon
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectFit
                            sourceSize: Qt.size(width * 2, height * 2)
                            source: iconDelegate.iconSource
                            visible: iconDelegate.iconSource !== "" && status !== Image.Error
                            asynchronous: true
                            mipmap: true
                            smooth: true
                        }

                        Grid {
                            anchors.centerIn: parent
                            columns: 3
                            spacing: Math.max(2, Math.round(root.iconCellSize / 12))
                            Repeater {
                                model: root.launcherOnly ? 9 : 0
                                Rectangle {
                                    objectName: "dockLauncherDot"
                                    width: Math.round(root.iconCellSize / 7)
                                    height: width
                                    radius: width / 2
                                    color: root.fallbackGlyphInk
                                }
                            }
                        }

                        Text {
                            objectName: "dockFallbackGlyph"
                            anchors.centerIn: parent
                            visible: !root.launcherOnly && iconDelegate.fallbackGlyphShown
                            text: "󰣆"
                            color: root.fallbackGlyphInk
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((Math.round(root.iconCellSize * root.iconFill * 0.82)) * FontConfig.scale)}
                    }

                    Grid {
                        id: indicators
                        readonly property int count: Math.min(3, root.runningIds[iconDelegate.normalizedId]?.length || 0)
                        readonly property real dot: Math.round(root.iconCellSize * 0.11)
                        columns: root.vertical ? 1 : 3
                        spacing: 2
                        x: root.vertical ? (root.hiddenDirection > 0 ? parent.width - dot : 0) : (parent.width-width)/2
                        y: root.vertical ? (parent.height-height)/2 : (root.topEdge ? 0 : parent.height - dot)
                        Repeater {
                            model: indicators.count
                            Rectangle {
                                required property int index
                                readonly property real size: indicators?.dot ?? 0
                                readonly property bool focused: iconDelegate?.focusedApp ?? false
                                readonly property real length: focused && index === 0 ? size * 2 : size
                                width: root.vertical ? size : length
                                height: root.vertical ? length : size
                                radius: size / 2
                                color: focused ? Theme.accent : Theme.fg
                            }
                        }
                    }

                    MouseArea {
                        id: iconMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                        // A pin drag reorders it; viewport motion must not steal it.
                        preventStealing: !root.launcherOnly
                        drag.target: root.launcherOnly || pressedButtons & Qt.RightButton ? null : iconDelegate
                        drag.axis: root.vertical ? Drag.YAxis : Drag.XAxis
                        drag.threshold: 8
                        drag.onActiveChanged: {
                            root.dragging = drag.active
                            if (drag.active) {
                                iconDelegate.dragged = true
                                root.cancelHide()
                            }
                        }
                        onPressed: e => {
                            iconDelegate.dragged = false
                            if (e.button !== Qt.RightButton) root.menuPin = null
                        }
                        onPositionChanged: if (drag.active) iconDelegate.dragged = true
                        onReleased: {
                            var step = root.iconCellSize + root.iconGap
                            var pos = root.vertical ? iconDelegate.y : iconDelegate.x
                            var target = Math.round(pos / step)
                            if (target < 0) target = 0
                            if (target > dockIcons.count - 1) target = dockIcons.count - 1
                            var sourceIndex = iconDelegate.index
                            var wasDragged = iconDelegate.dragged
                            if (wasDragged && target !== sourceIndex) {
                                DockConfig.movePinnedApp(sourceIndex, target)
                            } else {
                                if (root.vertical) iconDelegate.y = sourceIndex * step
                                else iconDelegate.x = sourceIndex * step
                            }
                            root.dragging = false
                            if (!root.hovered) root.scheduleHide()
                        }
                        onCanceled: {
                            root.dragging = false
                            if (root.vertical) iconDelegate.y = iconDelegate.index * (root.iconCellSize + root.iconGap)
                            else iconDelegate.x = iconDelegate.index * (root.iconCellSize + root.iconGap)
                            root.syncHover()
                        }
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton && !root.launcherOnly) {
                                root.menuPin = root.menuPin === iconDelegate ? null : iconDelegate
                            } else if (!iconDelegate.dragged)
                                root.activate(iconDelegate.entry, mouse.button === Qt.MiddleButton)
                        }
                    }
                }
            }
        }
    }
}
