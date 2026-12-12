// Lumivo on macOS: the same Lumivo components and theme, around the Metal
// pipeline (src/mac). Picture on the left, settings on the right, a start
// screen when nothing is open. Every control here changes something real in
// MacVideoItem; settings the Mac engine cannot do are not shown.
import QtCore
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import QtQuick.Window
import Lumivo
import LumivoMacEngine

Window {
    id: root
    width: 1280
    height: 800
    minimumWidth: 900
    minimumHeight: 560
    visible: true
    color: Theme.bgOuter
    title: video.hasSource ? video.title + " — Lumivo" : "Lumivo"

    // Hides every control so OBS window capture (or a second display) shows only the picture.
    property bool cleanOutput: false
    readonly property bool fullscreen: visibility === Window.FullScreen
    readonly property bool panelShown: !cleanOutput && !fullscreen && settings.panelOpen

    Settings {
        id: settings
        category: "mac"
        property int engine: 0
        property int quality: 1
        property real sharpness: 0.35
        property string output: "fit"
        property int customWidth: 2560
        property int customHeight: 1440
        property bool adaptive: true
        property bool overlay: false
        property bool panelOpen: true
        property real volume: 1.0
        property var recent: []
    }

    // Output resolution: a fixed box (1080p / 1440p / 4K / custom) or a factor of the input.
    readonly property var outputChoices: [
        { id: "fit", label: qsTr("Fit the window") },
        { id: "1080", label: "1080p (1920 × 1080)" },
        { id: "1440", label: "1440p (2560 × 1440)" },
        { id: "2160", label: "4K (3840 × 2160)" },
        { id: "x1.5", label: qsTr("1.5× the input") },
        { id: "x2", label: qsTr("2× the input") },
        { id: "x3", label: qsTr("3× the input") },
        { id: "x4", label: qsTr("4× the input") },
        { id: "custom", label: qsTr("Custom…") }
    ]
    function targetSize() {
        const o = settings.output
        const inW = video.stats.inputWidth || 0, inH = video.stats.inputHeight || 0
        if (o === "1080") return [1920, 1080]
        if (o === "1440") return [2560, 1440]
        if (o === "2160") return [3840, 2160]
        if (o === "custom") return [settings.customWidth, settings.customHeight]
        if (o.startsWith("x") && inW > 0) {
            const f = Number(o.substring(1))
            return [Math.round(inW * f), Math.round(inH * f)]
        }
        return [0, 0]
    }

    // Automated smoke test (apps/lumivo-mac/main.mm): fixed engine and output size.
    // Assigning here replaces the bindings without touching the saved settings.
    function applySmokeSettings(engineIndex, width, height, compare) {
        if (engineIndex >= 0) video.engine = engineIndex
        if (width > 0 && height > 0) { video.targetWidth = width; video.targetHeight = height }
        if (compare) video.compare = true
    }

    function openUrl(url) {
        if (!video.openFile(url)) return
        const s = String(url)
        settings.recent = [s].concat((settings.recent || []).filter(r => r !== s)).slice(0, 6)
    }
    function fileName(url) {
        const s = decodeURIComponent(String(url))
        return s.substring(s.lastIndexOf("/") + 1)
    }
    function clock(seconds) {
        const t = Math.max(0, Math.floor(seconds || 0))
        const h = Math.floor(t / 3600), m = Math.floor(t / 60) % 60, s = t % 60
        return (h > 0 ? h + ":" + String(m).padStart(2, "0") : String(m)) + ":" + String(s).padStart(2, "0")
    }

    FileDialog {
        id: fileDialog
        title: qsTr("Open a video")
        nameFilters: [qsTr("Videos (*.mp4 *.mov *.m4v *.mkv *.avi *.webm *.ts *.mts)"), qsTr("All files (*)")]
        onAccepted: root.openUrl(selectedFile)
    }

    Shortcut { sequence: "Space"; enabled: video.hasSource && !video.live; onActivated: video.togglePause() }
    Shortcut { sequence: "F"; onActivated: root.visibility = root.fullscreen ? Window.Windowed : Window.FullScreen }
    Shortcut { sequence: "Esc"; enabled: root.fullscreen || root.cleanOutput; onActivated: { root.cleanOutput = false; root.visibility = Window.Windowed } }
    Shortcut { sequence: "H"; onActivated: root.cleanOutput = !root.cleanOutput }
    Shortcut { sequence: "C"; enabled: video.hasSource; onActivated: video.compare = !video.compare }
    Shortcut { sequence: "I"; onActivated: settings.overlay = !settings.overlay }
    Shortcut { sequence: StandardKey.Open; onActivated: fileDialog.open() }

    // --- picture ---------------------------------------------------------------
    Rectangle {
        id: stage
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: panel.visible ? panel.left : parent.right
        color: Theme.videoBlack

        MacVideoItem {
            id: video
            objectName: "mac-video"
            anchors.fill: parent
            anchors.bottomMargin: transport.visible ? transport.height : 0
            engine: settings.engine
            quality: settings.quality
            sharpness: settings.sharpness
            adaptive: settings.adaptive
            targetWidth: root.targetSize()[0]
            targetHeight: root.targetSize()[1]
            Component.onCompleted: setVolume(settings.volume)

            // Drag the before/after divider.
            MouseArea {
                anchors.fill: parent
                enabled: video.compare
                cursorShape: video.compare ? Qt.SplitHCursor : Qt.ArrowCursor
                onPressed: mouse => video.comparePosition = mouse.x / width
                onPositionChanged: mouse => { if (pressed) video.comparePosition = mouse.x / width }
                onDoubleClicked: root.visibility = root.fullscreen ? Window.Windowed : Window.FullScreen
            }
            Text {
                visible: video.compare && !root.cleanOutput
                anchors.left: parent.left; anchors.top: parent.top; anchors.margins: 14
                text: qsTr("Before: bilinear")
                color: "white"; style: Text.Outline; styleColor: "#80000000"
                font.family: Theme.fontUi; font.pixelSize: Theme.fsSmall; font.weight: Font.DemiBold
            }
            Text {
                visible: video.compare && !root.cleanOutput
                anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 14
                text: qsTr("After: %1").arg(video.stats.engine || "")
                color: "white"; style: Text.Outline; styleColor: "#80000000"
                font.family: Theme.fontUi; font.pixelSize: Theme.fsSmall; font.weight: Font.DemiBold
            }
        }

        DropArea {
            anchors.fill: parent
            onDropped: drop => { if (drop.hasUrls) root.openUrl(drop.urls[0]) }
        }

        // Live performance overlay: measured values only.
        Rectangle {
            id: overlay
            objectName: "mac-overlay"
            visible: settings.overlay && video.hasSource
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.margins: 12
            anchors.topMargin: video.compare ? 40 : 12
            width: overlayCol.implicitWidth + 24
            height: overlayCol.implicitHeight + 18
            radius: 10
            color: Qt.rgba(0, 0, 0, 0.66)
            Column {
                id: overlayCol
                anchors.centerIn: parent
                spacing: 3
                Repeater {
                    model: [
                        [qsTr("Engine"), video.stats.engine || "—"],
                        [qsTr("Input"), (video.stats.inputWidth || 0) + " × " + (video.stats.inputHeight || 0) + "  ·  " + Number(video.stats.inputFps || 0).toFixed(1) + " fps"],
                        [qsTr("Output"), (video.stats.outputWidth || 0) + " × " + (video.stats.outputHeight || 0) + "  ·  " + Number(video.stats.outputFps || 0).toFixed(1) + " fps"],
                        [qsTr("Upscaled"), Number(video.stats.processedFps || 0).toFixed(1) + " fps"],
                        [qsTr("GPU time"), Number(video.stats.gpuMs || 0).toFixed(2) + " ms"],
                        [qsTr("Latency"), Number(video.stats.latencyMs || 0).toFixed(1) + " ms " + qsTr("(frame pickup → GPU done)")],
                        [qsTr("Dropped"), String(video.stats.droppedFrames || 0)],
                        [qsTr("Memory"), Number(video.stats.memoryMB || 0).toFixed(0) + " MB"],
                        [qsTr("Thermal"), video.stats.thermal || "—"]
                    ]
                    delegate: Row {
                        required property var modelData
                        spacing: 10
                        Text { width: 78; text: modelData[0]; color: "#A0A6B8"; font.family: Theme.fontMono; font.pixelSize: 11 }
                        Text { text: modelData[1]; color: "white"; font.family: Theme.fontMono; font.pixelSize: 11 }
                    }
                }
            }
        }

        // Start screen.
        Flickable {
            id: start
            objectName: "mac-start"
            visible: !video.hasSource
            anchors.fill: parent
            contentHeight: startCol.implicitHeight + 80
            clip: true
            ColumnLayout {
                id: startCol
                width: Math.min(parent.width - 64, 720)
                x: (parent.width - width) / 2
                y: 48
                spacing: 18
                Text {
                    text: "Lumivo"
                    color: Theme.t1; font.family: Theme.fontDisplay; font.pixelSize: 34; font.weight: Font.Bold
                }
                Text {
                    Layout.fillWidth: true
                    text: qsTr("Beyond native resolution. Open a video or pick a capture card; Lumivo upscales it on this Mac's GPU in real time.")
                    color: Theme.t2; font.family: Theme.fontUi; font.pixelSize: Theme.fsBody; wrapMode: Text.WordWrap
                }
                Text {
                    visible: (video.error || "").length > 0
                    Layout.fillWidth: true
                    text: video.error
                    color: Theme.err; font.family: Theme.fontUi; font.pixelSize: Theme.fsBody; wrapMode: Text.WordWrap
                }
                RowLayout {
                    spacing: 10
                    VButton { objectName: "mac-open-file"; primary: true; iconName: "film"; text: qsTr("Open a video…"); onClicked: fileDialog.open() }
                    VButton { iconName: "refresh"; text: qsTr("Refresh devices"); onClicked: devices.model = video.captureDevices() }
                }
                Text {
                    text: qsTr("Capture devices")
                    color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: Theme.fsH3; font.weight: Font.DemiBold
                }
                Text {
                    visible: devices.count === 0
                    Layout.fillWidth: true
                    text: qsTr("No capture device found. Connect a UVC capture card (for PS5, Xbox or a camera) and press Refresh devices.")
                    color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: Theme.fsBody; wrapMode: Text.WordWrap
                }
                Repeater {
                    id: devices
                    model: video.captureDevices()
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 58
                        radius: Theme.rCard
                        color: deviceHover.hovered ? Theme.card2 : Theme.card
                        border.width: 1; border.color: Theme.stroke
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16; anchors.rightMargin: 16
                            spacing: 12
                            VIcon { name: modelData.external ? "tv" : "camera"; size: 20; color: Theme.accent }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text { Layout.fillWidth: true; text: modelData.name; elide: Text.ElideRight; color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: Theme.fsBody; font.weight: Font.DemiBold }
                                Text { text: (modelData.external ? qsTr("Capture device") : qsTr("Camera")) + (modelData.format ? " · " + qsTr("up to %1").arg(modelData.format) : ""); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: Theme.fsSmall }
                            }
                            VIcon { name: "right"; color: Theme.t3 }
                        }
                        HoverHandler { id: deviceHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: video.openCapture(modelData.id) }
                    }
                }
                Text {
                    visible: (settings.recent || []).length > 0
                    text: qsTr("Recent")
                    color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: Theme.fsH3; font.weight: Font.DemiBold
                }
                Repeater {
                    model: settings.recent || []
                    delegate: VButton {
                        required property var modelData
                        ghost: true; iconName: "film"
                        text: root.fileName(modelData)
                        maxTextWidth: 520
                        onClicked: root.openUrl(modelData)
                    }
                }
            }
        }

        // File transport.
        Rectangle {
            id: transport
            objectName: "mac-transport"
            visible: video.hasSource && !video.live && !root.cleanOutput
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            height: 52
            color: Theme.card
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12; anchors.rightMargin: 12
                spacing: 10
                VButton { iconName: video.paused ? "play" : "pause"; tip: video.paused ? qsTr("Play (Space)") : qsTr("Pause (Space)"); onClicked: video.togglePause() }
                Text { text: root.clock(video.position); color: Theme.t2; font.family: Theme.fontMono; font.pixelSize: 12 }
                VSlider {
                    Layout.fillWidth: true
                    from: 0; to: Math.max(1, video.duration)
                    value: video.position
                    onMoved: value => video.seek(value)
                }
                Text { text: root.clock(video.duration); color: Theme.t2; font.family: Theme.fontMono; font.pixelSize: 12 }
                VIcon { name: settings.volume > 0 ? "vol" : "volx"; color: Theme.t2 }
                VSlider {
                    Layout.preferredWidth: 90
                    from: 0; to: 1
                    value: settings.volume
                    onMoved: value => { settings.volume = value; video.setVolume(value) }
                }
            }
        }

        // Live sources and files: close, fullscreen, panel.
        Row {
            visible: video.hasSource && !root.cleanOutput
            anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
            spacing: 6
            VButton { iconName: "x"; tip: qsTr("Close source"); onClicked: video.close() }
            VButton { iconName: "max"; tip: qsTr("Fullscreen (F)"); onClicked: root.visibility = root.fullscreen ? Window.Windowed : Window.FullScreen }
            VButton { visible: !root.panelShown; iconName: "sliders"; tip: qsTr("Show settings"); onClicked: settings.panelOpen = true }
        }
    }

    // --- settings panel -------------------------------------------------------
    Rectangle {
        id: panel
        objectName: "mac-panel"
        visible: root.panelShown
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 360
        color: Theme.card
        Rectangle { width: 1; height: parent.height; color: Theme.stroke }

        Flickable {
            anchors.fill: parent
            anchors.leftMargin: 1
            contentHeight: panelCol.implicitHeight + 32
            clip: true
            ScrollBar.vertical: VScrollBar { }
            ColumnLayout {
                id: panelCol
                width: parent.width - 32
                x: 16; y: 16
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    Text { Layout.fillWidth: true; text: qsTr("Upscaling"); color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: Theme.fsH3; font.weight: Font.DemiBold }
                    VButton { ghost: true; iconName: "x"; tip: qsTr("Hide settings"); onClicked: settings.panelOpen = false }
                }

                VRow {
                    Layout.fillWidth: true
                    label: qsTr("Engine")
                    hint: settings.engine === 1 && !video.metalFxAvailable ? qsTr("MetalFX is not available on this Mac: Metal is used.")
                        : (video.note || "")
                    VSelect {
                        objectName: "mac-engine"
                        implicitWidth: 170
                        // AI (Core ML) is listed only when this build carries the model.
                        options: [
                            { id: "0", label: qsTr("Automatic") },
                            { id: "1", label: qsTr("MetalFX"), disabled: !video.metalFxAvailable },
                            { id: "2", label: qsTr("Metal") }
                        ].concat(video.aiAvailable ? [{ id: "3", label: qsTr("AI (Core ML)"), note: qsTr("Real-ESRGAN") }] : [])
                        value: (options.find(o => Number(o.id) === settings.engine) || options[0]).label
                        onPicked: id => settings.engine = Number(id)
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: settings.engine === 0 ? qsTr("Automatic uses MetalFX when this Mac has it, otherwise Metal, and lowers the quality preset when the GPU runs out of time.")
                        : settings.engine === 1 ? qsTr("MetalFX spatial: Apple's GPU upscaler. Fastest; lowest latency for games and capture cards.")
                        : settings.engine === 3 && video.aiAvailable ? qsTr("AI: Real-ESRGAN on the Neural Engine restores detail in soft or compressed video. Much slower than the GPU engines: for films and clips more than for games. The preset sets how much of the picture the model sees.")
                        : qsTr("Metal: Lumivo's own GPU filters. Pick speed or sharpness with the preset below.")
                    color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: Theme.fsSmall; wrapMode: Text.WordWrap
                }

                // MetalFX has no presets; the preset applies to the Metal filters.
                VRow {
                    readonly property bool metalFxActive: String(video.stats.engine || "").startsWith("MetalFX")
                    visible: !metalFxActive || settings.engine === 2
                    Layout.fillWidth: true
                    label: qsTr("Quality preset")
                    hint: video.hasSource && video.stats.effectiveQuality !== undefined && video.stats.effectiveQuality < settings.quality
                        ? qsTr("Lowered to %1 to keep up (adaptive performance).").arg(["Performance", "Balanced", "Quality", "Ultra"][video.stats.effectiveQuality]) : ""
                    VSelect {
                        objectName: "mac-quality"
                        implicitWidth: 170
                        readonly property bool ai: settings.engine === 3 && video.aiAvailable
                        options: ai ? [
                            { id: "0", label: qsTr("Performance"), note: qsTr("model at 480 × 270") },
                            { id: "1", label: qsTr("Balanced"), note: qsTr("model at 640 × 360") },
                            { id: "2", label: qsTr("Quality"), note: qsTr("model at 960 × 540") },
                            { id: "3", label: qsTr("Ultra"), note: qsTr("model at 1280 × 720 · slowest") }
                        ] : [
                            { id: "0", label: qsTr("Performance"), note: qsTr("Catmull-Rom · fastest") },
                            { id: "1", label: qsTr("Balanced"), note: qsTr("Lanczos-2") },
                            { id: "2", label: qsTr("Quality"), note: qsTr("Lanczos-3, anti-ringing") }
                        ]
                        value: options[Math.min(settings.quality, options.length - 1)].label
                        onPicked: id => settings.quality = Number(id)
                    }
                }

                VRow {
                    Layout.fillWidth: true
                    label: qsTr("Output resolution")
                    hint: video.hasSource ? qsTr("Now %1 × %2 → %3 × %4").arg(video.stats.inputWidth || 0).arg(video.stats.inputHeight || 0)
                        .arg(video.stats.outputWidth || 0).arg(video.stats.outputHeight || 0) : ""
                    VSelect {
                        objectName: "mac-output"
                        implicitWidth: 170
                        options: root.outputChoices
                        value: (root.outputChoices.find(o => o.id === settings.output) || root.outputChoices[0]).label
                        onPicked: id => settings.output = id
                    }
                }
                RowLayout {
                    visible: settings.output === "custom"
                    Layout.fillWidth: true
                    spacing: 8
                    Text { text: qsTr("Width"); color: Theme.t2; font.family: Theme.fontUi; font.pixelSize: Theme.fsBody }
                    SpinBox { from: 320; to: 7680; stepSize: 2; editable: true; value: settings.customWidth; onValueModified: settings.customWidth = value }
                    Text { text: qsTr("Height"); color: Theme.t2; font.family: Theme.fontUi; font.pixelSize: Theme.fsBody }
                    SpinBox { from: 240; to: 4320; stepSize: 2; editable: true; value: settings.customHeight; onValueModified: settings.customHeight = value }
                }

                VRow {
                    Layout.fillWidth: true
                    label: qsTr("Sharpening")
                    hint: qsTr("Adaptive: soft detail gets more, hard edges and flat areas less.")
                    value: Math.round(settings.sharpness * 100) + "%"
                }
                VSlider {
                    objectName: "mac-sharpness"
                    Layout.fillWidth: true
                    from: 0; to: 1
                    value: settings.sharpness
                    defaultValue: 0.35
                    onMoved: value => settings.sharpness = value
                }

                VRow {
                    Layout.fillWidth: true
                    label: qsTr("Adaptive performance")
                    hint: qsTr("Steps the preset down when the GPU needs more than 75% of a frame or the Mac runs hot, and back up when there is room.")
                    VSwitch { objectName: "mac-adaptive"; checked: settings.adaptive; onToggled: checked => settings.adaptive = checked }
                }
                VRow {
                    Layout.fillWidth: true
                    label: qsTr("Before / after")
                    hint: qsTr("Left of the line: plain bilinear stretch. Drag the line. Shortcut C.")
                    VSwitch { objectName: "mac-compare"; checked: video.compare; onToggled: checked => video.compare = checked }
                }
                VRow {
                    Layout.fillWidth: true
                    label: qsTr("Performance overlay")
                    hint: qsTr("Measured values only. Shortcut I.")
                    VSwitch { objectName: "mac-overlay-switch"; checked: settings.overlay; onToggled: checked => settings.overlay = checked }
                }
                VRow {
                    Layout.fillWidth: true
                    label: qsTr("Clean output")
                    hint: qsTr("Hides all controls for OBS window capture. H or Esc brings them back.")
                    VSwitch { checked: root.cleanOutput; onToggled: checked => root.cleanOutput = checked }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: Theme.stroke }
                Text { text: qsTr("This Mac"); color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: Theme.fsH3; font.weight: Font.DemiBold }
                Repeater {
                    model: [
                        [qsTr("Chip"), video.hardware.chip || "—"],
                        [qsTr("GPU"), video.hardware.gpu || "—"],
                        [qsTr("Memory"), Number(video.hardware.memoryGB || 0).toFixed(0) + " GB" + (video.hardware.unifiedMemory ? " " + qsTr("unified") : "")],
                        [qsTr("macOS"), (video.hardware.macos || "—") + (video.hardware.osSupported === false ? " " + qsTr("(needs 14 or later)") : "")],
                        [qsTr("MetalFX"), video.hardware.metalFx ? qsTr("Available") : qsTr("Not available")],
                        [qsTr("Native"), video.hardware.rosetta ? qsTr("No: running under Rosetta") : qsTr("Yes, Apple Silicon")]
                    ]
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        Text { Layout.preferredWidth: 80; text: modelData[0]; color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: Theme.fsSmall }
                        Text { Layout.fillWidth: true; text: modelData[1]; color: Theme.t1; elide: Text.ElideRight; font.family: Theme.fontUi; font.pixelSize: Theme.fsSmall }
                    }
                }
            }
        }
    }
}
