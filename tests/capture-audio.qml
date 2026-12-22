pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "../shell"
import "../shell/audio" as AudioWidgets

ShellRoot {
    id: harness
    QtObject {
        id: controller
        property bool visible: true
        property string currentPage: "capture"
        property string navZone: "content"
        property int contentFocusIndex: 0
        property Item activePage: captureLoader.item
        function openPage(id) { currentPage = id }
    }
    Item {
        width: 640; height: 480
        Loader {
            id: captureLoader
            anchors.fill: parent
            source: "controlcenter/CCCapturePage.qml"
            onLoaded: item.cc = controller
        }
    }
    // Real production popup and controls; confined to a private null-only PipeWire socket.
    AudioPopup { id: mixer }
    AudioWidgets.StreamControl {
        id: stream
        node: mixer.streamNodes().find(n => n.name === "fen-play") ?? null
        label: mixer.streamLabel(node)
    }
    DynamicActivities {
        id: activities
        active: false
        updatesModuleShown: true
        onOpenPageRequested: page => controller.openPage(page)
    }
    IpcHandler {
        target: "capturetest"
        function watch(enabled: bool, finalizing: bool): void {
            activities.active = enabled
            ScreenshotService.finalizing = finalizing
        }
        function activitiesStatus(): string {
            return JSON.stringify([activities.devicesShown, activities.deviceCount,
                                   activities.operationShown, activities.operationKind])
        }
        function activateActivity(name: string): void { activities.activate(name) }
        function ready(): bool { return captureLoader.item !== null }
        function press(i: int): bool {
            controller.visible = true
            const tile = captureLoader.item.gridNavigation.itemAt(i)
            if (!tile || !tile.enabled) return false
            tile.clicked()
            return true
        }
        function language(code: string): void { I18n.select(code) }
        function revealCapture(): bool { controller.visible = true; return controller.visible }
        function reopenDuringCountdown(): bool {
            if (!press(0)) return false
            // Synchronously emulate a user interrupt, not two qs CLI startup delays.
            controller.visible = true
            controller.visible = false
            return true
        }
        function state(): string {
            return JSON.stringify({kind: ScreenshotService.lastKind, path: ScreenshotService.lastPath,
                mode: ScreenshotService.lastMode, width: ScreenshotService.lastPixelWidth,
                height: ScreenshotService.lastPixelHeight, available: ScreenshotService.lastAvailable,
                message: ScreenshotService.message, previewReady: captureLoader.item?.previewReady ?? false, preview: ScreenshotService.lastPreview.slice(0, 27),
                recording: ScreenshotService.recording, finalizing: ScreenshotService.finalizing,
                visible: controller.visible, route: controller.currentPage})
        }
        function graph(): string {
            const names = ns => ns.map(n => n.name).sort()
            return JSON.stringify({outputs: names(mixer.outputNodes()), inputs: names(mixer.inputNodes()),
                streams: names(mixer.streamNodes()), defaultDevice: mixer.sink?.name ?? "",
                preferred: Pipewire.preferredDefaultAudioSink?.name ?? "",
                preferredMic: Pipewire.preferredDefaultAudioSource?.name ?? "",
                ready: stream.enabled && !!stream.audio, level: stream.level, muted: stream.muted})
        }
        function adjust(percent: int): void { stream.setFraction(percent / 150) }
        function mute(): void { stream.activate() }
        function defaults(): void {
            mixer.setDefaultSink(mixer.outputNodes().find(n => n.name === "fen-b"))
            mixer.setDefaultSource(mixer.inputNodes().find(n => n.name === "fen-mic"))
        }
    }
}
