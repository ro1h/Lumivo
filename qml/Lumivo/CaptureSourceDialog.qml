// capture dialog: source/settings logic is owned by this component.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

DialogLayer {
    required property var legacyPicker
    signal guideRequested()
    id: captureDialog
    property bool onboardingActive: false
    instantTransition: onboardingActive
    objectName: "capture-dialog"
    key: "capture"
    glyph: "video"
    title: qsTr("采集卡")
    sub: qsTr("连接设备后，先关闭增强确认基础画面，再按需开启")
    dialogWidth: 660
    foot: qsTr("关闭其他占用同一采集卡的软件")
    actions: [
        { label: captureDialog.live ? qsTr("断开") : qsTr("取消") },
        { label: qsTr("连接并开始"), primary: true, icon: "play" }
    ]
    onActionTriggered: label => {
        if (onboardingActive) return
        if (label === qsTr("断开")) { lumivo.stopPlayback(); return }
        if (label !== qsTr("连接并开始")) { dialogHost.close(); return }
        if (lumivo.startCaptureSession()) dialogHost.close()
    }
    onOpened: {
        if (captureDialog.onboardingActive) return
        lumivo.refreshCaptureDevices()
        // The PS5 手柄控制 host list is the PS5 dialog's saved pairings.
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
        case "connected": return qsTr("已连接")
        case "starting": return qsTr("连接中")
        case "recovering": case "retry": return qsTr("重连中")
        case "pin": return qsTr("需要 PIN")
        case "failed": return qsTr("连接失败")
        case "nopair": return qsTr("未配对")
        case "signin": return qsTr("请先登录 Xbox 账号。")
        case "host": return qsTr("请选择 Xbox 主机。")
        case "full": case "ps5": return qsTr("主机被占用")
        default: return controller.enabled ? qsTr("待连接") : qsTr("未开启")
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
            text: qsTr("一键适配")
            enabled: !captureDialog.onboardingActive
            onClicked: autoAdapt.open = !autoAdapt.open
        }
        VButton {
            objectName: "capture-guide-open"
            text: qsTr("如何选择采集格式？")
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
                text: captureDialog.live ? qsTr("画面在主窗口播放") : qsTr("连接后在主窗口显示画面")
                color: Theme.t3
                font.family: Theme.fontUi
                font.pixelSize: 12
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
                      : lumivo.captureQueryTimedOut ? qsTr("设备查询超时")
                      : lumivo.captureDeviceId.length > 0 ? qsTr("待连接")
                      : lumivo.captureSignalText
                kind: lumivo.captureSignalLevel === "ok" ? "ok"
                      : lumivo.captureSignalLevel === "warn" || lumivo.captureQueryTimedOut ? "warn" : ""
            }
            Text {
                Layout.fillWidth: true
                text: captureDialog.live
                      ? lumivo.sourceSummary.replace("x", "×") + " · " + lumivo.captureFps.toFixed(2) + " fps"
                        + (lumivo.sourceFormatText.split(" · ").length > 2 ? " · " + lumivo.sourceFormatText.split(" · ")[1] : "")
                      : (lumivo.captureFormatLabel.length ? lumivo.captureFormatLabel : qsTr("选择设备和格式后连接"))
                color: Theme.t2
                font.family: Theme.fontMono
                font.pixelSize: 11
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
                text: qsTr("手柄控制")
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
                        ? qsTr("键鼠映射") : qsTr("实体手柄"))
                    .arg(captureDialog.controllerStatus)
                kind: captureDialog.controller.state === "connected" ? "ok"
                    : ["pin", "failed", "nopair", "signin", "host", "full", "ps5"].indexOf(captureDialog.controller.state) >= 0 ? "warn" : ""
            }
            ControllerPanelButton {
                objectName: "controller-panel-capture-entry"
                text: qsTr("手柄映射")
                trailingIcon: "chevronRight"
                onClicked: dialogHost.openPs5Mapping(captureDialog.xboxControllerSelected)
            }
        }
        DialogNote { text: qsTr("用键盘鼠标或电脑手柄玩主机，画面仍来自采集卡。") }
    }

    DialogSection { text: qsTr("设备") }
    DialogGroup {
        VRow {
            id: videoDeviceRow
            label: qsTr("视频输入设备")
            hint: lumivo.captureQueryTimedOut ? lumivo.captureStatus
                  : lumivo.captureQueryBusy ? qsTr("正在查询…当前播放继续")
                  : (lumivo.captureDevices.length === 0 ? qsTr("未检测到采集设备") : "")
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
                        icon: true; ghost: true; iconName: "refresh"; tip: qsTr("刷新设备")
                        onClicked: lumivo.refreshCaptureDevices()
                    }
                    VSpinner { anchors.centerIn: parent; visible: lumivo.captureQueryBusy && !lumivo.captureQueryTimedOut }
                }
            }
        }
        VRow {
            id: resolutionRow
            label: qsTr("分辨率")
            hint: qsTr("先选择分辨率，再选择该分辨率支持的帧率和像素格式")
            VSelect {
                objectName: "capture-resolution"
                enabled: !lumivo.captureQueryBusy
                opacity: enabled ? 1 : 0.5
                implicitWidth: 180
                value: captureDialog.labelOf(lumivo.captureResolutionOptions, lumivo.captureResolutionId, lumivo.captureResolutionOptions.length ? qsTr("请选择分辨率") : "–")
                options: lumivo.captureResolutionOptions
                onPicked: id => lumivo.captureResolutionId = id
            }
        }
        VRow {
            label: qsTr("自定义分辨率")
            hint: qsTr("仅接受驱动尺寸范围与步进支持的值；连接时核对实际格式")
            RowLayout {
                spacing: 6
                enabled: !lumivo.captureQueryBusy && lumivo.captureDeviceId.length > 0
                DialogTextField { id: customCaptureResolution; objectName: "capture-custom-resolution"; implicitWidth: 140; text: "1920x1080" }
                VButton { text: qsTr("检查并选择"); onClicked: lumivo.captureResolutionId = customCaptureResolution.text }
            }
        }
        VRow {
            id: captureRateRow
            label: qsTr("帧率")
            hint: qsTr("列出离散帧率及驱动范围内的候选；设备帧率填 0 时沿用此选择，连接时验证实际值")
            VSelect {
                objectName: "capture-frame-rate"
                enabled: !lumivo.captureQueryBusy && lumivo.captureResolutionId.length > 0
                opacity: enabled ? 1 : 0.5
                implicitWidth: 280
                value: captureDialog.labelOf(lumivo.captureFrameRateOptions, lumivo.captureFrameRateId, lumivo.captureFrameRateOptions.length ? qsTr("请选择帧率") : "–")
                options: lumivo.captureFrameRateOptions
                onPicked: id => lumivo.captureFrameRateId = id
            }
        }
        VRow {
            // Some cards list every rate from 1 to 120 fps (logs(18)). The frame-rate menu
            // shows the common rates the card offers; this lists the rest too.
            objectName: "capture-all-rates-row"
            visible: lumivo.captureHiddenFrameRates > 0
            label: qsTr("显示全部可用帧率")
            hint: qsTr("默认只列常用帧率：24、25、30、50、60、100、120、144、165、240（含 59.94 这类非整数帧率）。这张卡另外上报了 %1 个帧率").arg(lumivo.captureHiddenFrameRates)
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
            label: qsTr("像素格式")
            // Never search lumivo.captureFormats here: a card can list 15000+ (logs(18)).
            hint: lumivo.captureFormatCostHint
                ? qsTr("该格式需额外解码转换（延迟更高、更吃 CPU）；建议优先选 NV12（最省带宽）、YUY2（文字更锐利）或 P010（HDR 专用）")
                : qsTr("推荐 NV12（最省带宽 · 通用）或 YUY2（文字更锐利）；HDR 请选 P010")
            VSelect {
                objectName: "capture-format"
                enabled: !lumivo.captureQueryBusy && lumivo.captureResolutionId.length > 0 && lumivo.captureFrameRateId.length > 0
                opacity: enabled ? 1 : 0.5
                implicitWidth: 220
                value: captureDialog.labelOf(lumivo.capturePixelOptions, lumivo.capturePixelId, lumivo.captureResolutionId.length ? qsTr("请选择像素格式") : qsTr("请先选择分辨率"))
                options: lumivo.capturePixelOptions
                onPicked: id => lumivo.capturePixelId = id
            }
        }
        VRow {
            objectName: "capture-legacy-entry"
            label: qsTr("旧版格式选择")
            hint: qsTr("直接查看完整格式列表，包含被常用帧率筛选隐藏的模式")
            VButton {
                objectName: "capture-legacy-open"
                text: qsTr("打开旧版格式列表")
                enabled: !lumivo.captureQueryBusy && lumivo.captureDeviceId.length > 0
                onClicked: legacyPicker.open()
            }
        }
        VRow {
            objectName: "capture-driver-settings-row"
            visible: lumivo.captureDeviceId.length > 0
            label: qsTr("驱动设置")
            hint: captureDialog.live ? qsTr("先断开采集，再配置驱动")
                  : lumivo.captureBlackmagicDevice
                    ? (lumivo.preferences.blackmagicNativeCapture === true
                       ? qsTr("请在设备列表选择对应的 HDMI/SDI 输入口；Driver 保留驱动当前输入。支持自动检测的卡建议选择自动，信号未锁定时会明确提示。")
                       : qsTr("Blackmagic 两个条目可能属于同一张卡。DirectShow 黑屏可尝试下方原生采集开关；手动格式须匹配实际信号。"))
                    : qsTr("配置驱动公开的输入与视频属性；其他采集应用占用设备时请先关闭")
            RowLayout {
                spacing: 6
                VButton {
                    objectName: "capture-driver-properties"
                    text: qsTr("设备属性"); ghost: true
                    enabled: !lumivo.captureQueryBusy && !captureDialog.live && !lumivo.liveOpeningText.length
                    onClicked: lumivo.openCaptureDriverSettings(false)
                }
                VButton {
                    objectName: "capture-driver-input"
                    visible: lumivo.captureBlackmagicDevice
                    text: qsTr("输入选择"); ghost: true
                    enabled: !lumivo.captureQueryBusy && !captureDialog.live && !lumivo.liveOpeningText.length
                    onClicked: lumivo.openCaptureDriverSettings(true)
                }
            }
        }
        VRow {
            objectName: "capture-blackmagic-native-row"
            label: qsTr("Blackmagic 原生采集")
            hint: qsTr("默认关闭。开启使用 DeckLink 原生接口，关闭使用 DirectShow。需安装 Desktop Video 驱动；切换后重新选择设备和格式并连接，不写入驱动永久配置。")
            VSwitch {
                objectName: "capture-blackmagic-native"
                enabled: !lumivo.captureQueryBusy && (lumivo.captureBlackmagicDevice || lumivo.preferences.blackmagicNativeCapture === true)
                opacity: enabled ? 1 : 0.35
                checked: lumivo.preferences.blackmagicNativeCapture === true
                onToggled: checked => lumivo.setPreference("blackmagicNativeCapture", checked)
            }
        }
        VRow {
            objectName: "capture-magewell-row"
            label: qsTr("美乐威低延迟模式")
            hint: !lumivo.captureMagewellDevice
                  ? qsTr("仅美乐威 Pro Capture（PCIe 内置卡）可用；USB Capture 系列不支持")
                  : (lumivo.captureMagewellStatus.length > 0 ? lumivo.captureMagewellStatus + " · " : "")
                    + qsTr("画面未收齐即可开始传输。持续丢帧时按原格式切回普通采集。重新连接后生效。")
            VSwitch {
                objectName: "capture-magewell"
                enabled: lumivo.captureMagewellDevice
                opacity: enabled ? 1 : 0.35
                checked: lumivo.captureMagewellDevice && lumivo.preferences.magewellLowLatency === true
                onToggled: checked => lumivo.setPreference("magewellLowLatency", checked)
            }
        }
        VRow {
            label: qsTr("设备帧率 FPS")
            hint: qsTr("0 = 沿用所选格式；设备返回其他帧率会报错，不在软件中偷偷丢帧")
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
    DialogSection { text: qsTr("音频") }
    DialogGroup {
        VRow {
            label: qsTr("音频输入")
            hint: captureDialog.pcmOnlyInput ? qsTr("在主机上选择线性 PCM 7.1。重新连接采集后生效。")
                                            : qsTr("录制采集卡声音需选择输入；本机监听可独立关闭")
            VSelect {
                objectName: "capture-audio"
                implicitWidth: 260
                value: captureDialog.labelOf(lumivo.captureAudioInputs, lumivo.captureAudioChoice, qsTr("不采集音频"))
                options: lumivo.captureAudioInputs
                onPicked: id => lumivo.captureAudioChoice = Number(id)
            }
        }
        VRow {
            visible: lumivo.captureAudioLayouts.length > 0
            label: qsTr("PCM 输入声道")
            hint: qsTr("选择与主机一致的声道布局。重新连接采集后生效。")
            VSeg {
                objectName: "capture-audio-pcm-layout"
                options: lumivo.captureAudioLayouts
                current: String(lumivo.captureAudioChannels)
                onPicked: id => lumivo.captureAudioChannels = Number(id)
            }
        }
        VRow {
            label: qsTr("本机音频监听")
            hint: qsTr("关闭后仍可录制和保存回放；本机不播放采集声音")
            VSwitch {
                objectName: "capture-audio-monitor"
                checked: lumivo.preferences.captureAudioMonitor !== false
                onToggled: v => lumivo.setPreference("captureAudioMonitor", v)
            }
        }
        VRow {
            label: qsTr("Lumivo 虚拟扬声器")
            hint: lumivo.captureVirtualAudioBusy ? qsTr("正在处理 VB-CABLE 安装器…")
                : lumivo.captureVirtualAudioInstalled ? qsTr("已检测到 VB-CABLE · 用于转接 Windows 侦听")
                : qsTr("可选 · 采集卡直采无声时使用")
            RowLayout {
                spacing: 6
                VButton {
                    objectName: "capture-virtual-audio-setup"
                    text: lumivo.captureVirtualAudioInstalled ? qsTr("已安装") : qsTr("安装…")
                    ghost: true
                    enabled: !lumivo.captureVirtualAudioBusy && !lumivo.captureVirtualAudioInstalled
                    onClicked: virtualAudioGuide.showFor(1)
                }
                VButton {
                    objectName: "capture-virtual-audio-instructions"
                    text: qsTr("使用说明")
                    ghost: true
                    enabled: !lumivo.captureVirtualAudioBusy
                    onClicked: virtualAudioGuide.showFor(0)
                }
                VButton {
                    objectName: "capture-virtual-audio-remove"
                    visible: lumivo.captureVirtualAudioInstalled
                    text: qsTr("卸载…")
                    ghost: true
                    enabled: !lumivo.captureVirtualAudioBusy
                    onClicked: virtualAudioGuide.showFor(2)
                }
            }
        }
        VRow {
            visible: !captureDialog.pcmOnlyInput && lumivo.captureAudioChannels === 0
            label: qsTr("Dolby / DTS 位流")
            VSeg {
                objectName: "capture-audio-ingress"
                options: [{ id: "0", label: qsTr("自动") }, { id: "1", label: qsTr("强制 PCM") }, { id: "2", label: qsTr("位流优先") }]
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
        title: operation === 2 ? qsTr("卸载 Lumivo 虚拟扬声器")
            : operation === 1 ? qsTr("安装 Lumivo 虚拟扬声器") : qsTr("Lumivo 虚拟扬声器使用说明")
        text: operation === 2
            ? qsTr("先在 Windows 中关闭采集卡的“侦听此设备”，或把目标改回原设备。确认后打开 VB-Audio 安装器，选择 Remove Driver 并按提示重启。其他使用 VB-CABLE 的软件也会失去这条音频通路。")
            : qsTr("此功能使用 VB-Audio 的 VB-CABLE（捐赠软件），可从内置安装包离线安装。首次安装需管理员确认，完成后按提示重启。\n\n1. 在 Windows“录制”里打开采集卡音频的属性，勾选“侦听此设备”，播放目标选 CABLE Input。如果已改名，请选择改后的名称。")
        acceptText: operation === 2 ? qsTr("确认卸载") : operation === 1 ? qsTr("确认安装") : qsTr("完成")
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
                text: qsTr("打开 Windows 录制设置")
                ghost: true
                onClicked: lumivo.openCaptureWindowsListen()
            }
            VButton {
                text: qsTr("VB-Audio 官网")
                ghost: true
                onClicked: lumivo.openCaptureVirtualAudioVendor()
            }
        }
        RowLayout {
            visible: virtualAudioGuide.removalBlocked
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: qsTr("请先断开采集并等待连接结束")
                color: Theme.t2
                font.family: Theme.fontUi
                font.pixelSize: Theme.fsBody
                wrapMode: Text.WordWrap
            }
            VButton {
                objectName: "capture-virtual-audio-disconnect"
                visible: captureDialog.live
                text: qsTr("断开采集")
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
            text: qsTr("2. 回到 Lumivo，在“音频输入”选“Lumivo 虚拟扬声器”，再连接采集。音频输出选真实耳机或音箱，即可使用音画同步。\n\n可选改名：在 Windows 声音的“播放”页打开 CABLE Input 的属性，在“常规”里改成“Lumivo 采集音频”。")
            color: Theme.t2
            font.family: Theme.fontUi
            font.pixelSize: Theme.fsBody
            wrapMode: Text.WordWrap
            lineHeight: 1.3
        }
    }
    DialogSection { text: qsTr("格式与画面") }
    DialogGroup {
        VRow {
            id: inputColorRow
            visible: lumivo.captureMjpegSelected !== true
            label: qsTr("输入色彩（SDR / HDR）")
            hint: qsTr("不确定就选「自动」。HDR10 选「HDR · PQ」，可使用采集卡驱动提供的 P010、Y210 或 P210。「HDR · HLG」用于广播信号。「SDR · 709」用于普通画面。修改后需重新连接。")
            VSeg {
                objectName: "capture-color-space"
                options: [{ id: "0", label: qsTr("自动") }, { id: "1", label: "HDR · PQ" }, { id: "2", label: "HDR · HLG" }, { id: "3", label: "SDR · 709" }]
                current: String(lumivo.captureColorSpace)
                onPicked: id => lumivo.captureColorSpace = Number(id)
            }
        }
        DialogNote {
            visible: lumivo.captureMjpegSelected === true
            text: qsTr("MJPEG 采集的输入色彩跟随码流，可在下方单独调整色彩范围。")
        }
        VRow {
            label: qsTr("输入范围")
            hint: qsTr("Limited = 16–235，Full = 0–255。画面发灰选「有限」，暗部全黑、亮部过曝选「完全」")
            VSeg {
                objectName: "capture-color-range"
                options: [{ id: "0", label: qsTr("自动") }, { id: "1", label: qsTr("有限 · Limited") }, { id: "2", label: qsTr("完全 · Full") }]
                current: String(lumivo.captureColorRange)
                onPicked: id => lumivo.captureColorRange = Number(id)
            }
        }
        VRow {
            label: qsTr("设备缓冲")
            hint: qsTr("自动：1080p 及以下 2 帧，更高 3 帧；最小 1 帧延迟最低但可能丢帧")
            VSeg {
                objectName: "capture-buffer-mode"
                options: [{ id: "0", label: qsTr("自动") }, { id: "1", label: qsTr("最小") }, { id: "2", label: qsTr("驱动默认") }]
                current: String(lumivo.captureBufferMode)
                onPicked: id => lumivo.captureBufferMode = Number(id)
            }
        }
        VRow {
            label: qsTr("转为 SDR 显示")
            hint: qsTr("收到 HDR 也按 SDR 预览，立即生效")
            VSwitch {
                objectName: "capture-force-sdr"
                checked: lumivo.captureForceSdr
                onToggled: checked => lumivo.captureForceSdr = checked
            }
        }
        VRow {
            label: qsTr("画面上下翻转")
            hint: qsTr("采集画面倒置时开启，立即生效")
            VSwitch {
                objectName: "capture-flip-vertical"
                checked: lumivo.captureFlipVertical
                onToggled: checked => lumivo.captureFlipVertical = checked
            }
        }
    }
    DialogNote { visible: lumivo.captureStatus.length > 0 && !lumivo.captureQueryTimedOut; text: lumivo.captureStatus }
}
