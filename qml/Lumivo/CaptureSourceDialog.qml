// capture dialog: source/settings logic is owned by this component.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

DialogLayer {
    required property var legacyPicker
    signal guideRequested()
    id: captureDialog
    property bool onboardingActive: false
    // Everyday setup shows the device, resolution, frame rate and pixel format;
    // everything else waits behind "Advanced options" (remembered).
    readonly property bool showAdvanced: onboardingActive || lumivo.preferences.captureShowAdvanced === true
    instantTransition: onboardingActive
    objectName: "capture-dialog"
    key: "capture"
    glyph: "video"
    title: qsTr("Capture card")
    sub: qsTr("Pick your device, check the format and connect.")
    dialogWidth: 660
    foot: qsTr("Close other software using the same capture card")
    actions: [
        { label: captureDialog.live ? qsTr("Disconnect") : qsTr("Cancel") },
        { label: qsTr("Connect and start"), primary: true, icon: "play" }
    ]
    onActionTriggered: label => {
        if (onboardingActive) return
        if (label === qsTr("Disconnect")) { lumivo.stopPlayback(); return }
        if (label !== qsTr("Connect and start")) { dialogHost.close(); return }
        if (lumivo.startCaptureSession()) dialogHost.close()
    }
    onOpened: {
        if (captureDialog.onboardingActive) return
        lumivo.refreshCaptureDevices()
        // The PS5 controller control host list is the PS5 dialog's saved pairings.
        if (lumivo.ps5Control.available === true) lumivo.ps5Load()
    }
    function onboardingTarget(key) {
        const rows = {
            "device": videoDeviceRow,
            "resolution": resolutionRow,
            "capture-rate": captureRateRow,
            "format": pixelFormatRow,
            "input-color": inputColorRow
        }
        return key === "connect" ? { item: primaryAction }
                                 : { item: rows[key], viewport: bodyViewport }
    }
    function labelOf(list, id, fallback) { const f = list.find(x => String(x.id) === String(id)); return f ? f.label : fallback }
    readonly property bool live: lumivo.captureSignalLevel !== "idle"
    readonly property bool pcmOnlyInput: lumivo.captureAudioInputs.some(input => input.id === lumivo.captureAudioChoice && input.pcmOnly === true)
    readonly property var pc: lumivo.ps5Control
    readonly property var xc: lumivo.xboxControl ?? ({})
    readonly property bool xboxControllerSelected: xc.available === true && (
        xc.state === "connected" || pc.available !== true || (xc.enabled === true && pc.enabled !== true))
    readonly property var controller: xboxControllerSelected ? xc : pc
    readonly property string controllerStatus: {
        switch (controller.state) {
        case "connected": return qsTr("Connected")
        case "starting": return qsTr("Connecting")
        case "recovering": case "retry": return qsTr("Reconnecting")
        case "pin": return qsTr("PIN needed")
        case "failed": return qsTr("Connection failed")
        case "nopair": return qsTr("Not paired")
        case "signin": return qsTr("Sign in to your Xbox account first.")
        case "host": return qsTr("Select an Xbox console.")
        case "full": case "ps5": return qsTr("Console is busy")
        default: return controller.enabled ? qsTr("Ready to connect") : qsTr("Off")
        }
    }

    RowLayout {
        Layout.alignment: Qt.AlignLeft
        Layout.bottomMargin: 4
        spacing: 8
        VButton {
            objectName: "capture-auto-adapt-open"
            primary: !autoAdapt.open
            iconName: "sparkles"
            text: qsTr("One-click setup")
            enabled: !captureDialog.onboardingActive
            onClicked: autoAdapt.open = !autoAdapt.open
        }
        VButton {
            objectName: "capture-guide-open"
            text: qsTr("How do I choose a capture format?")
            onClicked: captureDialog.guideRequested()
        }
    }
    CaptureAutoAdaptPanel {
        id: autoAdapt
        Layout.bottomMargin: 4
    }
    Connections {
        target: dialogHost
        function onDialogChanged() { if (dialogHost.dialog !== "capture") autoAdapt.open = false }
    }

    // dialogs.js .cap-prev: compact single-row status bar when idle so device,
    // resolution, frame-rate, pixel-format and audio pickers stay above the fold;
    // expands to the poster frame once connected or a preview still is ready.
    Rectangle {
        id: capturePreviewCard
        objectName: "capture-preview"
        readonly property bool showPoster: captureDialog.live || capturePoster.status === Image.Ready
        Layout.fillWidth: true
        Layout.topMargin: 4
        implicitHeight: showPoster ? (180 + 34) : 38
        radius: 10
        color: showPoster ? Theme.videoBlack : Theme.card2
        border.width: 1
        border.color: Theme.stroke
        clip: true
        Image {
            id: capturePoster
            objectName: "capture-preview-image"
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.margins: 1
            height: 180
            fillMode: Image.PreserveAspectCrop
            source: captureDialog.live ? lumivo.capturePreviewUrl : ""
            visible: status === Image.Ready
        }
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 90 - height / 2
            spacing: 8
            visible: capturePreviewCard.showPoster && !capturePoster.visible
            VIcon { anchors.horizontalCenter: parent.horizontalCenter; name: "video"; size: 22; color: Theme.t3 }
            Text {
                text: captureDialog.live ? qsTr("The picture plays in the main window") : qsTr("Shows the picture in the main window once connected")
                color: Theme.t3
                font.family: Theme.fontUi
                font.pixelSize: 13
            }
        }
        RowLayout {
            anchors.left: parent.left; anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: capturePreviewCard.showPoster ? 34 : parent.height
            anchors.leftMargin: 10; anchors.rightMargin: 10
            spacing: 8
            VTag {
                objectName: "capture-signal"
                text: captureDialog.live ? lumivo.captureSignalText
                      : lumivo.captureQueryTimedOut ? qsTr("Device scan timed out")
                      : lumivo.captureDeviceId.length > 0 ? qsTr("Ready to connect")
                      : lumivo.captureSignalText
                kind: lumivo.captureSignalLevel === "ok" ? "ok"
                      : lumivo.captureSignalLevel === "warn" || lumivo.captureQueryTimedOut ? "warn" : ""
            }
            Text {
                Layout.fillWidth: true
                text: captureDialog.live
                      ? lumivo.sourceSummary.replace("x", "×") + " · " + lumivo.captureFps.toFixed(2) + " fps"
                        + (lumivo.sourceFormatText.split(" · ").length > 2 ? " · " + lumivo.sourceFormatText.split(" · ")[1] : "")
                      : (lumivo.captureFormatLabel.length ? lumivo.captureFormatLabel : qsTr("Choose a device and format, then connect"))
                color: Theme.t2
                font.family: Theme.fontMono
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }
    }

    DialogGroup {
        objectName: "controller-panel-capture-summary"
        visible: !!lumivo.ps5Input && (captureDialog.pc.available === true || captureDialog.xc.available === true)
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            VIcon { name: "gamepad"; size: 18; color: Theme.accent }
            Text {
                text: qsTr("Controller control")
                font.family: Theme.fontUi
                font.pixelSize: Theme.fsBody
                font.weight: Font.DemiBold
                color: Theme.t1
            }
            VTag {
                objectName: "controller-panel-capture-status"
                Layout.fillWidth: true
                elideText: true
                text: qsTr("%1 · %2 · %3")
                    .arg(captureDialog.xboxControllerSelected ? "Xbox" : "PS5")
                    .arg((captureDialog.xboxControllerSelected ? lumivo.ps5Input?.xboxKeyboardEnabled : lumivo.ps5Input?.ps5KeyboardEnabled)
                        ? qsTr("Keyboard & mouse mapping") : qsTr("Physical controller"))
                    .arg(captureDialog.controllerStatus)
                kind: captureDialog.controller.state === "connected" ? "ok"
                    : ["pin", "failed", "nopair", "signin", "host", "full", "ps5"].indexOf(captureDialog.controller.state) >= 0 ? "warn" : ""
            }
            ControllerPanelButton {
                objectName: "controller-panel-capture-entry"
                text: qsTr("Controller mapping")
                trailingIcon: "chevronRight"
                onClicked: dialogHost.openPs5Mapping(captureDialog.xboxControllerSelected)
            }
        }
        DialogNote { text: qsTr("Play with a keyboard and mouse or a PC controller while the capture card provides the picture.") }
    }

    DialogSection { text: qsTr("Device") }
    DialogGroup {
        VRow {
            id: videoDeviceRow
            label: qsTr("Video input device")
            hint: lumivo.captureQueryTimedOut ? lumivo.captureStatus
                  : lumivo.captureQueryBusy ? qsTr("Checking… playback continues")
                  : (lumivo.captureDevices.length === 0 ? qsTr("No capture device detected") : "")
            RowLayout {
                spacing: 6
                VSelect {
                    objectName: "capture-device"
                    implicitWidth: 220
                    value: lumivo.captureDeviceLabel
                    options: lumivo.captureDevices
                    onPicked: id => lumivo.captureDeviceId = id
                }
                // M38: the refresh icon becomes a spinner while the query runs.
                Item {
                    implicitWidth: Theme.ctlHeight; implicitHeight: Theme.ctlHeight
                    VButton {
                        objectName: "capture-refresh"
                        anchors.fill: parent
                        visible: !lumivo.captureQueryBusy || lumivo.captureQueryTimedOut
                        enabled: !lumivo.captureQueryBusy
                        icon: true; ghost: true; iconName: "refresh"; tip: qsTr("Refresh devices")
                        onClicked: lumivo.refreshCaptureDevices()
                    }
                    VSpinner { anchors.centerIn: parent; visible: lumivo.captureQueryBusy && !lumivo.captureQueryTimedOut }
                }
            }
        }
        VRow {
            id: resolutionRow
            label: qsTr("Resolution")
            hint: qsTr("Use the resolution your console or camera sends.")
            VSelect {
                objectName: "capture-resolution"
                enabled: !lumivo.captureQueryBusy
                opacity: enabled ? 1 : 0.5
                implicitWidth: 180
                value: captureDialog.labelOf(lumivo.captureResolutionOptions, lumivo.captureResolutionId, lumivo.captureResolutionOptions.length ? qsTr("Choose a resolution") : "–")
                options: lumivo.captureResolutionOptions
                onPicked: id => lumivo.captureResolutionId = id
            }
        }
        VRow {
            visible: captureDialog.showAdvanced
            label: qsTr("Custom resolution")
            hint: qsTr("Only sizes within driver bounds and granularity are accepted; the actual format is checked on connection")
            RowLayout {
                spacing: 6
                enabled: !lumivo.captureQueryBusy && lumivo.captureDeviceId.length > 0
                DialogTextField { id: customCaptureResolution; objectName: "capture-custom-resolution"; implicitWidth: 140; text: "1920x1080" }
                VButton { text: qsTr("Check and select"); onClicked: lumivo.captureResolutionId = customCaptureResolution.text }
            }
        }
        VRow {
            id: captureRateRow
            label: qsTr("Frame rate")
            hint: qsTr("Match the refresh rate of the source.")
            VSelect {
                objectName: "capture-frame-rate"
                enabled: !lumivo.captureQueryBusy && lumivo.captureResolutionId.length > 0
                opacity: enabled ? 1 : 0.5
                implicitWidth: 280
                value: captureDialog.labelOf(lumivo.captureFrameRateOptions, lumivo.captureFrameRateId, lumivo.captureFrameRateOptions.length ? qsTr("Choose a frame rate") : "–")
                options: lumivo.captureFrameRateOptions
                onPicked: id => lumivo.captureFrameRateId = id
            }
        }
        VRow {
            // 4K on many cards (HD60 X, for example) tops out at 30 fps. Offer the two
            // ways to a 60 fps picture: a lower capture size, or frame generation.
            objectName: "capture-sixty-hint"
            readonly property real fps: parseFloat(captureDialog.labelOf(lumivo.captureFrameRateOptions, lumivo.captureFrameRateId, "0"))
            visible: fps > 0 && fps < 50
            label: qsTr("Want 60 fps?")
            hint: lumivo.fgEnabled
                ? qsTr("Frame generation is on: Lumivo doubles this to about %1 fps.").arg(Math.round(fps * 2))
                : qsTr("Turn on frame generation to double %1 fps to about %2 fps, or pick a lower resolution where the card captures at 60 fps.").arg(Math.round(fps)).arg(Math.round(fps * 2))
            VButton {
                objectName: "capture-sixty-fg"
                visible: !lumivo.fgEnabled
                iconName: "zap"
                text: qsTr("Turn on frame generation")
                onClicked: lumivo.fgEnabled = true
            }
        }
        VRow {
            // Some cards list every rate from 1 to 120 fps (logs(18)). The frame-rate menu
            // shows the common rates the card offers; this lists the rest too.
            objectName: "capture-all-rates-row"
            visible: captureDialog.showAdvanced && (lumivo.captureHiddenFrameRates > 0)
            label: qsTr("Show all available frame rates")
            hint: qsTr("Only common frame rates are listed by default: 24, 25, 30, 50, 60, 100, 120, 144, 165, 240 (including non-integer rates such as 59.94). This card reports %1 more").arg(lumivo.captureHiddenFrameRates)
            VSwitch {
                objectName: "capture-all-rates"
                enabled: !lumivo.captureQueryBusy
                opacity: enabled ? 1 : 0.35
                checked: lumivo.preferences.captureShowAllFrameRates === true
                onToggled: checked => lumivo.setPreference("captureShowAllFrameRates", checked)
            }
        }
        VRow {
            id: pixelFormatRow
            label: qsTr("Pixel format")
            // Never search lumivo.captureFormats here: a card can list 15000+ (logs(18)).
            hint: lumivo.captureFormatCostHint
                ? qsTr("This format needs extra decoding/conversion (higher latency & CPU use). Prefer NV12 (lowest bandwidth), YUY2 (sharper text), or P010 (HDR).")
                : qsTr("NV12 works everywhere. Use P010 for HDR.")
            VSelect {
                objectName: "capture-format"
                enabled: !lumivo.captureQueryBusy && lumivo.captureResolutionId.length > 0 && lumivo.captureFrameRateId.length > 0
                opacity: enabled ? 1 : 0.5
                implicitWidth: 220
                value: captureDialog.labelOf(lumivo.capturePixelOptions, lumivo.capturePixelId, lumivo.captureResolutionId.length ? qsTr("Choose a pixel format") : qsTr("Choose a resolution first"))
                options: lumivo.capturePixelOptions
                onPicked: id => lumivo.capturePixelId = id
            }
        }
        VRow {
            visible: captureDialog.showAdvanced
            objectName: "capture-legacy-entry"
            label: qsTr("Legacy format selection")
            hint: qsTr("View the full list, including modes hidden by the common frame rate filter")
            VButton {
                objectName: "capture-legacy-open"
                text: qsTr("Open legacy format list")
                enabled: !lumivo.captureQueryBusy && lumivo.captureDeviceId.length > 0
                onClicked: legacyPicker.open()
            }
        }
        VRow {
            objectName: "capture-driver-settings-row"
            visible: captureDialog.showAdvanced && (lumivo.captureDeviceId.length > 0)
            label: qsTr("Driver settings")
            hint: captureDialog.live ? qsTr("Disconnect capture before configuring the driver")
                  : lumivo.captureBlackmagicDevice
                    ? (lumivo.preferences.blackmagicNativeCapture === true
                       ? qsTr("Select the matching HDMI/SDI connector in the device list. Driver keeps the current driver input. Use Auto on cards supporting signal detection; an unlocked signal is reported explicitly.")
                       : qsTr("Both Blackmagic entries may refer to one card. If DirectShow is black, try native capture below. Manual formats must match the input signal."))
                    : qsTr("Configure the input and video properties exposed by the driver. Close other capture applications using the device first.")
            RowLayout {
                spacing: 6
                VButton {
                    objectName: "capture-driver-properties"
                    text: qsTr("Device properties"); ghost: true
                    enabled: !lumivo.captureQueryBusy && !captureDialog.live && !lumivo.liveOpeningText.length
                    onClicked: lumivo.openCaptureDriverSettings(false)
                }
                VButton {
                    objectName: "capture-driver-input"
                    visible: lumivo.captureBlackmagicDevice
                    text: qsTr("Select input"); ghost: true
                    enabled: !lumivo.captureQueryBusy && !captureDialog.live && !lumivo.liveOpeningText.length
                    onClicked: lumivo.openCaptureDriverSettings(true)
                }
            }
        }
        VRow {
            visible: captureDialog.showAdvanced
            objectName: "capture-blackmagic-native-row"
            label: qsTr("Blackmagic native capture")
            hint: qsTr("Off by default. On uses DeckLink; off uses DirectShow. Requires Desktop Video. Reselect the device and format, then reconnect. Driver preferences are not changed.")
            VSwitch {
                objectName: "capture-blackmagic-native"
                enabled: !lumivo.captureQueryBusy && (lumivo.captureBlackmagicDevice || lumivo.preferences.blackmagicNativeCapture === true)
                opacity: enabled ? 1 : 0.35
                checked: lumivo.preferences.blackmagicNativeCapture === true
                onToggled: checked => lumivo.setPreference("blackmagicNativeCapture", checked)
            }
        }
        VRow {
            visible: captureDialog.showAdvanced
            objectName: "capture-magewell-row"
            label: qsTr("Magewell low-latency mode")
            hint: !lumivo.captureMagewellDevice
                  ? qsTr("Magewell Pro Capture (PCIe) only; the USB Capture series is not supported")
                  : (lumivo.captureMagewellStatus.length > 0 ? lumivo.captureMagewellStatus + " · " : "")
                    + qsTr("Transfer starts before the full frame arrives. Sustained drops switch back to normal capture in the same format. Reconnect to apply.")
            VSwitch {
                objectName: "capture-magewell"
                enabled: lumivo.captureMagewellDevice
                opacity: enabled ? 1 : 0.35
                checked: lumivo.captureMagewellDevice && lumivo.preferences.magewellLowLatency === true
                onToggled: checked => lumivo.setPreference("magewellLowLatency", checked)
            }
        }
        VRow {
            visible: captureDialog.showAdvanced
            label: qsTr("Device frame rate (FPS)")
            hint: qsTr("0 = use the selected format; a device that returns another frame rate reports an error instead of frames being dropped silently")
            DialogTextField {
                objectName: "capture-fps"
                implicitWidth: 100
                text: String(lumivo.captureRequestedFps)
                onEdited: text => lumivo.captureRequestedFps = Number(text)
                // Take a valid rate as it is typed. Only a canonical number ("59.94", not
                // "59.") so the field's binding never rewrites what is still being typed.
                onTyped: text => {
                    const n = Number(text.trim())
                    if (text.trim().length > 0 && String(n) === text.trim() && (n === 0 || (n >= 1 && n <= 1000)))
                        lumivo.captureRequestedFps = n
                }
            }
        }
    }
    VButton {
        objectName: "capture-advanced-toggle"
        Layout.alignment: Qt.AlignLeft
        ghost: true
        iconName: captureDialog.showAdvanced ? "down" : "right"
        text: captureDialog.showAdvanced ? qsTr("Hide advanced options") : qsTr("Advanced options")
        onClicked: lumivo.setPreference("captureShowAdvanced", !captureDialog.showAdvanced)
    }
    DialogSection { text: qsTr("Audio") }
    DialogGroup {
        VRow {
            label: qsTr("Audio input")
            hint: captureDialog.pcmOnlyInput ? qsTr("Select Linear PCM 7.1 on the console. Applies when capture reconnects.")
                                            : qsTr("Select an audio input to record capture-card sound. Local monitoring can be turned off independently.")
            VSelect {
                objectName: "capture-audio"
                implicitWidth: 260
                value: captureDialog.labelOf(lumivo.captureAudioInputs, lumivo.captureAudioChoice, qsTr("No audio input"))
                options: lumivo.captureAudioInputs
                onPicked: id => lumivo.captureAudioChoice = Number(id)
            }
        }
        VRow {
            visible: captureDialog.showAdvanced && (lumivo.captureAudioLayouts.length > 0)
            label: qsTr("PCM input channels")
            hint: qsTr("Match the console’s speaker layout. Applies when capture reconnects.")
            VSeg {
                objectName: "capture-audio-pcm-layout"
                options: lumivo.captureAudioLayouts
                current: String(lumivo.captureAudioChannels)
                onPicked: id => lumivo.captureAudioChannels = Number(id)
            }
        }
        VRow {
            label: qsTr("Local audio monitoring")
            hint: qsTr("When off, recording and replay still receive audio; capture sound is not played locally.")
            VSwitch {
                objectName: "capture-audio-monitor"
                checked: lumivo.preferences.captureAudioMonitor !== false
                onToggled: v => lumivo.setPreference("captureAudioMonitor", v)
            }
        }
        VRow {
            label: qsTr("Lumivo Virtual Speaker")
            hint: lumivo.captureVirtualAudioBusy ? qsTr("Working with VB-CABLE Setup…")
                : lumivo.captureVirtualAudioInstalled ? qsTr("VB-CABLE detected · Receives Windows monitoring audio")
                : qsTr("Optional · For capture cards with silent direct audio")
            RowLayout {
                spacing: 6
                VButton {
                    objectName: "capture-virtual-audio-setup"
                    text: lumivo.captureVirtualAudioInstalled ? qsTr("Installed") : qsTr("Install…")
                    ghost: true
                    enabled: !lumivo.captureVirtualAudioBusy && !lumivo.captureVirtualAudioInstalled
                    onClicked: virtualAudioGuide.showFor(1)
                }
                VButton {
                    objectName: "capture-virtual-audio-instructions"
                    text: qsTr("Instructions")
                    ghost: true
                    enabled: !lumivo.captureVirtualAudioBusy
                    onClicked: virtualAudioGuide.showFor(0)
                }
                VButton {
                    objectName: "capture-virtual-audio-remove"
                    visible: lumivo.captureVirtualAudioInstalled
                    text: qsTr("Uninstall…")
                    ghost: true
                    enabled: !lumivo.captureVirtualAudioBusy
                    onClicked: virtualAudioGuide.showFor(2)
                }
            }
        }
        VRow {
            visible: captureDialog.showAdvanced && (!captureDialog.pcmOnlyInput && lumivo.captureAudioChannels === 0)
            label: qsTr("Dolby / DTS bitstream")
            VSeg {
                objectName: "capture-audio-ingress"
                options: [{ id: "0", label: qsTr("Auto") }, { id: "1", label: qsTr("Force PCM") }, { id: "2", label: qsTr("Bitstream first") }]
                current: String(lumivo.captureAudioIngress)
                onPicked: id => lumivo.captureAudioIngress = Number(id)
            }
        }
    }
    VConfirm {
        id: virtualAudioGuide
        parent: captureDialog.dialogHost
        objectName: "capture-virtual-audio-confirm"
        cardWidth: 510
        property int operation: 0
        property bool disconnectRequested: false
        readonly property bool removalBlocked: shown && operation === 2 && lumivo.captureVirtualAudioRemovalBlocked
        function showFor(value) {
            operation = value
            disconnectRequested = false
            open()
        }
        title: operation === 2 ? qsTr("Uninstall Lumivo Virtual Speaker")
            : operation === 1 ? qsTr("Install Lumivo Virtual Speaker") : qsTr("Lumivo Virtual Speaker instructions")
        text: operation === 2
            ? qsTr("First turn off Listen to this device for the capture card in Windows, or restore its previous playback target. After confirming, choose Remove Driver in VB-Audio Setup and restart if prompted. Other software using VB-CABLE will lose this audio route.")
            : qsTr("This feature uses VB-CABLE by VB-Audio (donationware). Install it offline from the bundled package. First-time installation requires administrator approval. Restart Windows if prompted.\n\n1. In Windows Recording settings, open the capture card’s audio properties, enable Listen to this device, and select CABLE Input. If you renamed it, select the new name.")
        acceptText: operation === 2 ? qsTr("Confirm uninstall") : operation === 1 ? qsTr("Confirm installation") : qsTr("Done")
        acceptEnabled: !lumivo.captureVirtualAudioBusy && !removalBlocked
        onAccepted: { if (operation !== 0) lumivo.setupCaptureVirtualAudio(operation === 2) }
        Connections {
            target: captureDialog.dialogHost
            function onDialogChanged() { if (!captureDialog.shown) virtualAudioGuide.close() }
        }
        RowLayout {
            Layout.fillWidth: true
            VButton {
                objectName: "capture-virtual-audio-windows-listen"
                text: qsTr("Open Windows recording settings")
                ghost: true
                onClicked: lumivo.openCaptureWindowsListen()
            }
            VButton {
                text: qsTr("VB-Audio website")
                ghost: true
                onClicked: lumivo.openCaptureVirtualAudioVendor()
            }
        }
        RowLayout {
            visible: virtualAudioGuide.removalBlocked
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: qsTr("Disconnect capture and wait for the connection to close.")
                color: Theme.t2
                font.family: Theme.fontUi
                font.pixelSize: Theme.fsBody
                wrapMode: Text.WordWrap
            }
            VButton {
                objectName: "capture-virtual-audio-disconnect"
                visible: captureDialog.live
                text: qsTr("Disconnect capture")
                ghost: true
                enabled: !virtualAudioGuide.disconnectRequested
                onClicked: {
                    virtualAudioGuide.disconnectRequested = true
                    lumivo.stopPlayback()
                }
            }
        }
        Text {
            objectName: "capture-virtual-audio-follow-up"
            visible: virtualAudioGuide.operation !== 2
            Layout.fillWidth: true
            text: qsTr("2. In Lumivo, select Lumivo virtual speaker under Audio input, then connect capture. Select real headphones or speakers as the audio output to use A/V sync.\n\nOptional: rename CABLE Input to Lumivo capture audio in Windows Sound → Playback → Properties → General.")
            color: Theme.t2
            font.family: Theme.fontUi
            font.pixelSize: Theme.fsBody
            wrapMode: Text.WordWrap
            lineHeight: 1.3
        }
    }
    DialogSection { text: qsTr("Format and picture"); visible: captureDialog.showAdvanced }
    DialogGroup {
        visible: captureDialog.showAdvanced
        VRow {
            id: inputColorRow
            visible: lumivo.captureMjpegSelected !== true
            label: qsTr("Input color (SDR / HDR)")
            hint: qsTr("Choose Auto if unsure. For HDR10, select HDR · PQ and use a format offered by the capture card driver, such as P010, Y210, or P210. Use HDR · HLG for broadcast signals and SDR · 709 for SDR. Reconnect after making changes.")
            VSeg {
                objectName: "capture-color-space"
                options: [{ id: "0", label: qsTr("Auto") }, { id: "1", label: "HDR · PQ" }, { id: "2", label: "HDR · HLG" }, { id: "3", label: "SDR · 709" }]
                current: String(lumivo.captureColorSpace)
                onPicked: id => lumivo.captureColorSpace = Number(id)
            }
        }
        DialogNote {
            visible: lumivo.captureMjpegSelected === true
            text: qsTr("MJPEG uses the stream’s color metadata. You can adjust the color range below.")
        }
        VRow {
            label: qsTr("Input range")
            hint: qsTr("Limited = 16–235, Full = 0–255. If the picture looks washed out choose Limited; if shadows crush to black and highlights blow out choose Full")
            VSeg {
                objectName: "capture-color-range"
                options: [{ id: "0", label: qsTr("Auto") }, { id: "1", label: qsTr("Limited") }, { id: "2", label: qsTr("Full") }]
                current: String(lumivo.captureColorRange)
                onPicked: id => lumivo.captureColorRange = Number(id)
            }
        }
        VRow {
            label: qsTr("Device buffers")
            hint: qsTr("Auto: 2 frames at 1080p and below, 3 above; 1 frame has the lowest latency but may drop frames")
            VSeg {
                objectName: "capture-buffer-mode"
                options: [{ id: "0", label: qsTr("Auto") }, { id: "1", label: qsTr("Minimum") }, { id: "2", label: qsTr("Driver default") }]
                current: String(lumivo.captureBufferMode)
                onPicked: id => lumivo.captureBufferMode = Number(id)
            }
        }
        VRow {
            label: qsTr("Show as SDR")
            hint: qsTr("Preview HDR as SDR too; takes effect immediately")
            VSwitch {
                objectName: "capture-force-sdr"
                checked: lumivo.captureForceSdr
                onToggled: checked => lumivo.captureForceSdr = checked
            }
        }
        VRow {
            label: qsTr("Flip vertically")
            hint: qsTr("Turn on when the captured picture is upside down; takes effect immediately")
            VSwitch {
                objectName: "capture-flip-vertical"
                checked: lumivo.captureFlipVertical
                onToggled: checked => lumivo.captureFlipVertical = checked
            }
        }
    }
    DialogNote { visible: lumivo.captureStatus.length > 0 && !lumivo.captureQueryTimedOut; text: lumivo.captureStatus }
}
