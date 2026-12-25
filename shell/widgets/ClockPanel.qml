pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."
import "." as Parts
import "WidgetGeometry.js" as Geometry

PanelWindow {
    id: root

    readonly property string dockEdge: DockConfig.edgeOn(root.screen)
    readonly property int dockThickness: dockEdge ? Math.round(DockConfig.effectiveIconSize * 1.9) + 8 : 0
    readonly property var anchorReserves: Geometry.insets(width, height, BarConfig.edgeOn(root.screen),
        BarConfig.panelThickness, dockEdge, dockThickness)
    readonly property var reserves: placement.freePlacement ? ({left:0, top:0, right:0, bottom:0}) : anchorReserves
    readonly property int topReserve: reserves.top
    readonly property int bottomReserve: reserves.bottom
    readonly property int leftReserve: reserves.left
    readonly property int rightReserve: reserves.right
    readonly property rect anchorSafeRect: Qt.rect(anchorReserves.left, anchorReserves.top,
        Math.max(0, width - anchorReserves.left - anchorReserves.right),
        Math.max(0, height - anchorReserves.top - anchorReserves.bottom))
    readonly property rect safeRect: Qt.rect(0, 0, width, height)
    // Layout Studio edits the same placement transaction as desktop handles.
    readonly property var mapPlacement: placement
    readonly property bool manipulating: placement.dragging || placement.resizing
    property bool peerManipulating: false
    property bool editorCovered: false
    onEditorCoveredChanged: if (editorCovered) { placement.cancelDrag(); placement.cancelResize() }
    readonly property rect widgetRect: Qt.rect(surface.x, surface.y, surface.width, surface.height)
    property rect peerWidgetRect: Qt.rect(0, 0, 0, 0)
    property bool gridOwner: true
    readonly property bool gridActive: gridOwner && WidgetConfig.clocksEnabled && WidgetConfig.editMode && WidgetConfig.gridVisible
    readonly property bool gridInstantiated: !!editGrid.item

    readonly property bool minimal: WidgetConfig.clockStyle === "minimal"
    readonly property bool minimalRight: {
        var p = WidgetConfig.clockPosition
        if (p === "custom") return WidgetConfig.clockX > 0.5
        return p === "top-right" || p === "bottom-right"
    }
    readonly property bool analog: WidgetConfig.clockStyle === "analog"
    // Size the frame with the type, then fit that frame to this output. A 150%
    // font must not spill out of a plate designed around its 100% metrics.
    // Reserve the widest localized weekday/month and clock line for the
    // selected font, rather than following today's text and moving an anchored
    // widget at midnight. This also covers non-default Nerd Font metrics.
    FontMetrics {
        id: dateType
        font.family: FontConfig.family
        font.pixelSize: Math.round((root.minimal ? 17 : root.analog ? 13 : 14) * FontConfig.scale)
        font.weight: Font.Medium
    }
    FontMetrics {
        id: timeType
        font.family: FontConfig.family
        font.pixelSize: Math.round((root.minimal ? 76 : root.analog ? 38 : 54) * FontConfig.scale)
        font.weight: Font.DemiBold
        font.letterSpacing: -(root.minimal ? 3 : root.analog ? 1 : 2) * FontConfig.scale
        font.features: ({ "tnum": 1 })
    }
    FontMetrics {
        id: secondsType
        font.family: FontConfig.family
        font.pixelSize: Math.round((root.minimal ? 27 : 20) * FontConfig.scale)
        font.weight: Font.Medium
        font.features: ({ "tnum": 1 })
    }
    readonly property int cardWidth: {
        const nominal = (root.minimal ? 352 : root.analog ? 232 : 220) * FontConfig.scale
        // Read the metric fonts explicitly: advanceWidth() is an invokable,
        // so selecting a new FontConfig.family must invalidate this binding.
        if (!dateType.font.family || !timeType.font.family || !secondsType.font.family) return Math.ceil(nominal)
        const longest = words => Math.max(...words.map(word => dateType.advanceWidth(word)))
        const weekday = longest(I18n.weekdaysFull), month = longest(I18n.monthsGenitive)
        const dateWidth = weekday + dateType.advanceWidth(", 28 ") + month
        // Keep the frame width stable when seconds are toggled as well.
        const timeWidth = timeType.advanceWidth("22:22") + secondsType.advanceWidth(":22") + 3 * FontConfig.scale
        return Math.ceil(Math.max(nominal, (root.analog ? 124 * FontConfig.scale
            + Math.max(weekday, month, timeType.advanceWidth("28")) : Math.max(dateWidth, timeWidth)) + 2))
    }
    readonly property int cardHeight: Math.ceil(Math.max((root.minimal ? 132 : root.analog ? 104 : 84) * FontConfig.scale,
        timeType.height + dateType.height * (root.analog ? 2 : 1) + 2))
    readonly property int pad: Math.ceil((root.minimal ? 6 : 16) * FontConfig.scale)
    readonly property int baseSurfaceWidth: root.cardWidth + root.pad * 2
    readonly property int baseSurfaceHeight: root.cardHeight + root.pad * 2
    readonly property real maxFitScale: Geometry.fit(width, height, baseSurfaceWidth, baseSurfaceHeight, reserves)
    readonly property real effectiveScale: placement.effectiveScale
    readonly property int surfaceWidth: root.baseSurfaceWidth * root.effectiveScale
    readonly property int surfaceHeight: root.baseSurfaceHeight * root.effectiveScale

    WidgetPlacement {
        id: placement
        kind: "clock"
        safeRect: root.safeRect
        anchorRect: root.anchorSafeRect
        outputScreen: root.screen
        outputScale: root.devicePixelRatio
        outputWidth: root.width; outputHeight: root.height
        baseWidth: root.baseSurfaceWidth; baseHeight: root.baseSurfaceHeight
        surfaceWidth: root.surfaceWidth; surfaceHeight: root.surfaceHeight
        fitScale: root.maxFitScale
    }
    // Keep the panel's placement API for the mouse handlers and shell tests.
    function resolveX() { return placement.x }
    function resolveY() { return placement.y }
    function beginDrag(mx, my) { placement.beginDrag(mx, my) }
    function moveDrag(mx, my) { placement.moveDrag(mx, my) }
    function endDrag() { placement.endDrag() }
    function beginResize(corner, mx, my) { placement.beginResize(corner, mx, my) }
    function moveResize(mx, my) { placement.moveResize(mx, my) }
    function endResize() { placement.endResize() }

    anchors { top: true; bottom: true; left: true; right: true }
    implicitWidth: 0
    implicitHeight: 0

    readonly property bool shown: WidgetConfig.clocksEnabled
    onShownChanged: if (!shown) { placement.cancelDrag(); placement.cancelResize() }
    Parts.WidgetPresence { id: presence; host: root; shown: root.shown }

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    // A manually placed plate can be entirely inside the bar/dock footprint.
    // Expose its own hitbox during edit, including repeat grabs from the edge;
    // ordinary desktop widgets and ones behind an open shell dialog stay low.
    WlrLayershell.layer: WidgetConfig.editMode && !root.editorCovered && !root.peerManipulating
                         ? WlrLayer.Overlay : WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell-desktop-clock"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // В минимальном стиле ввод проходит сквозь всё, кроме самого текста.
    mask: Region {
        // Moving the input region out from under a pressed pointer cancels
        // the implicit grab on Hyprland. The stable region exists only while
        // this window owns an actual gesture; release/cancel restores pass-through.
        item: !root.shown ? null : placement.dragging || placement.resizing ? root.contentItem
            : root.minimal && !WidgetConfig.editMode && minimalLoader.item ? minimalLoader.item.maskArea : surface
    }

    readonly property bool showPlate: !root.minimal || WidgetConfig.editMode
    readonly property color inkReference: surface.inkReference

    BackgroundEffect.blurRegion: Region {
        radius: surface.radius
        item: Theme.glassEnabled && Theme.glassBlur && root.showPlate
              && root.shown ? surface : null
    }

    // Keep guides on the desktop even when Hyprland lifts a captured plate.
    LazyLoader {
        id: editGrid
        active: root.gridActive
        WidgetEditGrid {
            screen: root.screen
            safeRect: root.safeRect
            ownRect: root.widgetRect
            peerRect: root.peerWidgetRect
            step: WidgetConfig.gridSize
        }
    }

    Parts.WidgetPlate {
        id: surface
        opacity: presence.progress
        scale: root.minimal ? 1 : presence.spatialScale

        width: root.surfaceWidth
        height: root.surfaceHeight
        x: root.resolveX()
        y: root.resolveY()
        furnished: root.showPlate
        uiScale: root.effectiveScale

        Component {
            id: digitalClock
            DigitalClockWidget {
                width: root.cardWidth
                height: root.cardHeight
                showSeconds: WidgetConfig.clockShowSeconds
                readingFill: root.inkReference
                accentColor: surface.readableAccent(Theme.accent)
            }
        }

        Component {
            id: analogClock
            AnalogClockWidget {
                width: root.cardWidth
                height: root.cardHeight
                showSeconds: WidgetConfig.clockShowSeconds
                readingFill: root.inkReference
                accentColor: surface.readableAccent(Theme.accent)
            }
        }

        Component {
            id: minimalClock
            MinimalClockWidget {
                width: root.cardWidth
                height: root.cardHeight
                showSeconds: WidgetConfig.clockShowSeconds
                alignRight: root.minimalRight
                uiScale: root.effectiveScale
            }
        }

        Item {
            visible: !root.minimal
            width: root.baseSurfaceWidth
            height: root.baseSurfaceHeight
            scale: root.effectiveScale
            transformOrigin: Item.TopLeft

            Parts.WidgetFaceLoader {
                anchors.centerIn: parent
                transitionEnabled: Theme.materialMotion && !WidgetConfig.editMode && root.shown && presence.progress === 1
                active: !root.minimal && (root.shown || root.visible)
                sourceComponent: WidgetConfig.clockStyle === "analog" ? analogClock : digitalClock
            }
        }

        // Минимальные часы — без масштабируемой обёртки (иначе Region маски
        // не угнаться за трансформом): масштаб запечён в размеры шрифта.
        Parts.WidgetFaceLoader {
            id: minimalLoader
            transitionEnabled: Theme.materialMotion && !WidgetConfig.editMode && root.shown && presence.progress === 1
            active: root.minimal && (root.shown || root.visible)
            visible: root.minimal
            anchors.fill: parent
            anchors.margins: root.pad * root.effectiveScale
            sourceComponent: root.minimal ? minimalClock : null
        }

        MouseArea {
            id: moveArea
            preventStealing: true
            anchors.fill: parent
            enabled: WidgetConfig.editMode && root.shown
            z: 10
            cursorShape: Qt.SizeAllCursor
            onPressed: mouse => {
                const scene = moveArea.mapToItem(null, mouse.x, mouse.y)
                root.beginDrag(scene.x, scene.y)
            }
            onPositionChanged: mouse => {
                const scene = moveArea.mapToItem(null, mouse.x, mouse.y)
                root.moveDrag(scene.x, scene.y)
            }
            onReleased: root.endDrag()
            onCanceled: placement.cancelDrag()
        }

        Repeater {
            model: ["tl", "tr", "bl", "br"]
            Rectangle {
                id: resizeHandle
                required property var modelData
                width: 14
                height: 14
                radius: 4
                x: resizeHandle.modelData.indexOf("l") !== -1 ? 2 : parent.width - 16
                y: resizeHandle.modelData.indexOf("t") !== -1 ? 2 : parent.height - 16
                visible: WidgetConfig.editMode && root.shown
                color: handleMouse.containsMouse ? Theme.accent2 : Theme.accent
                border.color: Theme.bg
                border.width: 1
                z: 20

                MouseArea {
                    id: handleMouse
                    preventStealing: true
                    anchors.fill: parent
                    cursorShape: resizeHandle.modelData === "tl" || resizeHandle.modelData === "br"
                                ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor
                    onPressed: mouse => {
                        const scene = handleMouse.mapToItem(null, mouse.x, mouse.y)
                        root.beginResize(resizeHandle.modelData, scene.x, scene.y)
                    }
                    onPositionChanged: mouse => {
                        const scene = handleMouse.mapToItem(null, mouse.x, mouse.y)
                        root.moveResize(scene.x, scene.y)
                    }
                    onReleased: root.endResize()
                    onCanceled: placement.cancelResize()
                }
            }
        }
    }
}
