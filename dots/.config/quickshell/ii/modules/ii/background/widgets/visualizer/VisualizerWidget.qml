import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets

AbstractBackgroundWidget {
    id: root

    configEntryName: "visualizer"

    readonly property MprisPlayer activePlayer: MprisController.activePlayer
    readonly property bool isPlaying: activePlayer?.isPlaying ?? false
    // Nothing ever filled GlobalStates.visualizerPoints, so this widget sat on the desktop
    // drawing flat bars. Read the shell's shared cava stream instead; it only runs while
    // something is actually playing.
    readonly property list<real> points: Cava.points
    readonly property string cavaKey: "visualizer:" + (root.bgRoot?.screen?.name ?? "default")
    // While a tiled window covers the desktop the bars are behind it, so capturing
    // audio and repainting them would both be wasted. They come back as soon as the
    // desktop is visible again.
    readonly property bool wantsCava: root.isPlaying && !(root.bgRoot?.isCovered ?? false)
    onWantsCavaChanged: Cava.setDemand(root.cavaKey, root.wantsCava)
    Component.onCompleted: Cava.setDemand(root.cavaKey, root.wantsCava)
    Component.onDestruction: Cava.setDemand(root.cavaKey, false)

    property real barWidth: 4
    property real barSpacing: 8
    property real maxBarHeight: 220
    property real maxVisualizerValue: 1000
    property real smoothingDuration: 150

    readonly property int barCount: Math.max(1, Math.floor(screenWidth / (barWidth + barSpacing)))

    readonly property var smoothedPoints: {
        let raw = points
        if (!raw || raw.length === 0) return Array(barCount).fill(0)
        let count = barCount
        let mapped = new Array(count)
        let rawLenM1 = raw.length - 1

        for (let i = 0; i < count; i++) {
            let progress = i / (count - 1 || 1)
            let relPos = progress * rawLenM1
            let low = Math.floor(relPos)
            let high = Math.ceil(relPos)
            let mix = relPos - low
            mapped[i] = (raw[low] * (1 - mix)) + (raw[high] * (high < raw.length ? mix : 0))
        }

        let smoothed = new Array(count)
        let sW = 0.2
        for (let j = 0; j < count; j++) {
            let p = mapped[Math.max(0, j - 1)]
            let n = mapped[Math.min(count - 1, j + 1)]
            smoothed[j] = (p * sW) + (mapped[j] * (1.0 - 2 * sW)) + (n * sW)
        }
        return smoothed
    }

    // Bars ease toward the smoothed cava values on one 16 ms timer. The previous
    // Row/Repeater gave every bar its own 150 ms height animation, so a playing
    // track retargeted ~160 scene-graph items 60 times a second.
    property var displayedPoints: []
    property real lastEaseStep: 0

    function easeToTargets() {
        const target = root.smoothedPoints
        if (!target || target.length === 0) {
            root.displayedPoints = []
            return
        }
        const now = Date.now()
        const elapsed = root.lastEaseStep > 0 ? Math.min(100, now - root.lastEaseStep) : 16
        root.lastEaseStep = now
        const alpha = Math.min(1, elapsed / Math.max(1, root.smoothingDuration))
        const current = root.displayedPoints
        const next = new Array(target.length)
        for (let i = 0; i < target.length; i++) {
            const from = current[i] ?? 0
            next[i] = from + (target[i] - from) * alpha
        }
        root.displayedPoints = next
        visualizerCanvas.requestPaint()
    }

    property real activityOpacity: 0
    Behavior on activityOpacity {
        NumberAnimation { duration: 500; easing.type: Easing.OutCubic }
    }

    Timer {
        id: silenceTimer
        interval: 1000
        onTriggered: root.activityOpacity = 0
    }

    onPointsChanged: {
        if (points.some(p => p > 0)) {
            root.activityOpacity = 1.0
            silenceTimer.restart()
        }
        root.easeToTargets()
    }

    implicitWidth: screenWidth
    implicitHeight: maxBarHeight + 20

    x: 0
    y: screenHeight - implicitHeight
    draggable: false
    // Pure decoration, and it spans the full screen width: as a live MouseArea it would
    // swallow every click meant for the cards sharing its band. Stay inert so input falls
    // through to them.
    enabled: false

    Timer {
        interval: 16
        repeat: true
        running: root.activityOpacity > 0
        onTriggered: root.easeToTargets()
    }

    Canvas {
        id: visualizerCanvas
        anchors.fill: parent
        opacity: root.activityOpacity

        Behavior on opacity {
            NumberAnimation { duration: 400; easing.type: Easing.OutCubic }
        }

        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            const n = root.barCount
            const values = root.displayedPoints
            if (!values || values.length === 0 || n < 1) return

            const barW = root.barWidth
            const gap = root.barSpacing
            const total = n * barW + (n - 1) * gap
            const originX = (width - total) / 2
            const bottom = height
            const maxH = root.maxBarHeight
            const radius = barW / 2
            const primary = Appearance.colors.colPrimary
            const container = Appearance.colors.colPrimaryContainer

            for (let i = 0; i < n; i++) {
                const value = values[i] ?? 0
                const h = Math.max(barW, (value / root.maxVisualizerValue) * maxH)
                const intensity = h / maxH
                const x = originX + i * (barW + gap)
                const y = bottom - h
                ctx.fillStyle = Qt.rgba(
                    primary.r * intensity + container.r * (1 - intensity),
                    primary.g * intensity + container.g * (1 - intensity),
                    primary.b * intensity + container.b * (1 - intensity),
                    1
                )
                ctx.beginPath()
                ctx.moveTo(x, bottom)
                ctx.lineTo(x, y + radius)
                ctx.arcTo(x, y, x + radius, y, radius)
                ctx.lineTo(x + barW - radius, y)
                ctx.arcTo(x + barW, y, x + barW, y + radius, radius)
                ctx.lineTo(x + barW, bottom)
                ctx.closePath()
                ctx.fill()
            }
        }
    }
}
