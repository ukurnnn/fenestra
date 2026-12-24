pragma ComponentBehavior: Bound
import QtQuick
import ".."

// Two image buffers, bounded decode size, with a monotonic crossfade.
// The previous frame survives until the requested image is actually ready.
Item {
    id: root
    property string uri: ""
    readonly property bool ready: activeIndex >= 0 && activeImage.requestUri === uri
    readonly property bool failed: pendingIndex >= 0 && pendingImage.requestUri === uri && pendingImage.status === Image.Error
    property int activeIndex: -1
    property int pendingIndex: -1
    readonly property Image activeImage: activeIndex === 0 ? first : second
    readonly property Image pendingImage: pendingIndex === 0 ? first : second
    clip: true

    function buffer(index) { return index === 0 ? first : second }
    function request() {
        if (!first || !second) return
        fade.stop()
        if (activeIndex >= 0) {
            activeImage.opacity = 1
            buffer(1 - activeIndex).opacity = 0
        }
        pendingIndex = -1
        if (!uri) {
            first.opacity = 0; second.opacity = 0
            activeIndex = -1
            first.requestUri = ""; second.requestUri = ""
            return
        }
        if (activeIndex >= 0 && activeImage.requestUri === uri && activeImage.status === Image.Ready) return
        pendingIndex = activeIndex === 0 ? 1 : 0
        const next = pendingImage
        next.opacity = 0
        next.z = 2
        if (activeIndex >= 0) activeImage.z = 1
        next.requestUri = uri
        if (next.status === Image.Ready) accept(next)
    }
    function accept(image) {
        if (pendingIndex < 0 || pendingImage !== image || image.status !== Image.Ready
                || image.requestUri !== uri) return
        activeIndex = pendingIndex
        pendingIndex = -1
        if (Theme.motionEnabled) {
            fade.target = image
            fade.start()
        } else {
            image.opacity = 1
            buffer(1 - activeIndex).opacity = 0
        }
    }

    onUriChanged: request()
    Component.onCompleted: request()
    Connections {
        target: Theme
        function onMotionEnabledChanged() {
            if (!Theme.motionEnabled && root.activeIndex >= 0) {
                fade.stop()
                root.activeImage.opacity = 1
                root.buffer(1 - root.activeIndex).opacity = 0
            }
        }
    }

    component Photo: Image {
        id: photoLayer
        property string requestUri: ""
        source: requestUri
        anchors.fill: parent
        opacity: 0
        asynchronous: true
        cache: false
        fillMode: Image.PreserveAspectCrop
        // Both dimensions bound landscape and portrait decoding. Allow HiDPI
        // without ever retaining wallpaper-sized textures in the picker.
        sourceSize: Qt.size(900, 600)
        smooth: true
        onStatusChanged: root.accept(photoLayer)
    }
    Photo { id: first }
    Photo { id: second }

    NumberAnimation {
        id: fade
        property: "opacity"
        from: 0; to: 1
        duration: Theme.motionEnabled ? 260 : 0
        easing.type: Easing.OutCubic
        onFinished: {
            if (root.activeIndex >= 0)
                root.buffer(1 - root.activeIndex).opacity = 0
        }
    }
}
