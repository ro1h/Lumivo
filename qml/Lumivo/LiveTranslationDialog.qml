import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

DialogLayer {
    id: root
    objectName: "live-translation-dialog"
    key: "translation"
    title: qsTr("Live translation")
    glyph: "type"
    dialogWidth: 580
    actions: root.supported
        ? [{ label: qsTr("Subtitle style") }, { label: qsTr("Done"), primary: true }]
        : [{ label: qsTr("Done"), primary: true }]
    onActionTriggered: label => {
        if (label !== qsTr("Subtitle style")) {
            dialogHost.close()
            return
        }
        bodyViewport.contentY = Math.min(styleSection.y,
            Math.max(0, bodyViewport.contentHeight - bodyViewport.height))
    }

    readonly property var translation: lumivo.liveTranslation || null
    readonly property bool supported: translation !== null && translation.supported
    readonly property int provider: translation ? translation.provider : 0
    readonly property int source: translation ? translation.recognitionSource : 0
    readonly property bool screenSource: source === 2
    readonly property int region: translation ? translation.screenRegion : 0
    readonly property rect customRegion: translation ? translation.customRegion : Qt.rect(0.08, 0.70, 0.84, 0.27)

    readonly property bool useLumivoAudio: translation !== null && translation.recognitionSource === 0
    readonly property bool englishOnly: useLumivoAudio && translation.recognitionModel === 0
    property bool showRecognitionFiles: false
    property bool recognitionDirectoryOpenFailed: false
    readonly property var recognitionSources: [
        {id: "0", label: qsTr("Lumivo audio")},
        {id: "1", label: qsTr("Windows Live Captions (legacy)"), disabled: !translation || !translation.windowsCaptionsSupported},
        {id: "2", label: qsTr("On-screen text (capture card / PS5 subtitles)"), disabled: !translation || !translation.screenTextSupported}
    ]
    readonly property var recognitionModels: [
        {id: "0", label: qsTr("Parakeet TDT · English")},
        {id: "1", label: qsTr("Whisper Turbo · multilingual")}
    ]
    readonly property var recognitionThreadOptions: [
        {id: "0", label: qsTr("Auto")}, {id: "1", label: "1"}, {id: "2", label: "2"}, {id: "3", label: "3"},
        {id: "4", label: "4"}, {id: "5", label: "5"}, {id: "6", label: "6"}, {id: "7", label: "7"}, {id: "8", label: "8"}
    ]
    readonly property var subtitleLineOptions: [{id: "1", label: "1"}, {id: "2", label: "2"}, {id: "3", label: "3"}]
    readonly property int subtitleSize: lumivo.preferences.liveSubtitleSize || lumivo.preferences.subtitleSize || 22
    readonly property color subtitleColor: lumivo.preferences.liveSubtitleColor || "#ffffff"
    readonly property real subtitleShadow: (lumivo.preferences.liveSubtitleShadow ?? -1) >= 0
        ? lumivo.preferences.liveSubtitleShadow : ((lumivo.preferences.subtitleOutline ?? 2) > 0 ? 1.8 : 0)
    readonly property int subtitleLines: Math.min(3, Math.max(1,
        lumivo.preferences.liveSubtitleLines || (lumivo.preferences.subtitleLines ?? 2)))
    property bool editingColor: false
    readonly property int positionMode: lumivo.preferences.liveSubtitlePosition ?? 0
    readonly property int positionX: lumivo.preferences.liveSubtitleX ?? 50
    readonly property int positionY: lumivo.preferences.liveSubtitleY ?? 20
    readonly property var positionOptions: [{id:"0",label:qsTr("Auto")},{id:"1",label:qsTr("Custom position")}]
    function setChannel(channel, value) {
        const rgb = [subtitleColor.r, subtitleColor.g, subtitleColor.b]
        rgb[channel] = Math.round(value) / 255
        lumivo.setPreference("liveSubtitleColor", Qt.rgba(rgb[0], rgb[1], rgb[2], 1).toString())
    }
    readonly property var regions: [
        {id: "0", label: qsTr("Bottom subtitles")},
        {id: "1", label: qsTr("Bottom, full width")},
        {id: "2", label: qsTr("Top subtitles")},
        {id: "3", label: qsTr("Whole picture")},
        {id: "4", label: qsTr("Custom area")}
    ]
    function setRegion(x, y, w, h) {
        if (root.translation) root.translation.customRegion = Qt.rect(x, y, w, h)
    }
    readonly property var providers: [
        {id: "0", label: qsTr("Local model")},
        {id: "1", label: qsTr("Custom API (OpenAI compatible)")},
        {id: "2", label: "MyMemory"}
    ]
    readonly property var languages: [
        {id: "zh-CN", label: qsTr("\u7b80\u4f53\u4e2d\u6587")}, {id: "zh-TW", label: qsTr("\u7e41\u9ad4\u4e2d\u6587")}, // language self-names: Simplified Chinese, Traditional Chinese
        {id: "en", label: "English"}, {id: "ja", label: "\u65e5\u672c\u8a9e"}, {id: "ko", label: "\ud55c\uad6d\uc5b4"}, // language self-names: Japanese, Korean
        {id: "fr", label: "Français"}, {id: "de", label: "Deutsch"}, {id: "es", label: "Español"},
        {id: "pt-BR", label: "Português (Brasil)"}, {id: "ru", label: "Русский"}, {id: "tr", label: "Türkçe"},
        {id: "it", label: "Italiano"}, {id: "ar", label: "العربية"},
        {id: "th", label: "ไทย"}, {id: "vi", label: "Tiếng Việt"}
    ]
    readonly property var sourceLanguages: provider === 2 ? languages :
        [{id: "", label: qsTr("Detect source language") }].concat(languages)
    function languageLabel(options, value) {
        return options.find(option => option.id === value)?.label || value
    }

    DialogGroup {
        VRow {
            visible: root.translation !== null
            label: qsTr("Caption source")
            hintBelow: true
            hint: root.screenSource
                ? qsTr("Reads the subtitles on the picture with Windows text recognition (OCR): capture card, PS5 Remote Play, Xbox/PC streaming or video.")
                : root.useLumivoAudio ? qsTr("Recognize speech during playback and show translated captions in the Lumivo preview.")
                                     : qsTr("Transcribes the sound the system plays.")
            VSelect {
                objectName: "live-translation-source"
                implicitWidth: 248
                options: root.recognitionSources
                value: root.languageLabel(options, String(root.source))
                onPicked: id => { root.translation.recognitionSource = Number(id) }
            }
        }
        VRow {
            label: qsTr("Show live translation on video")
            hintBelow: true
            hint: root.useLumivoAudio
                ? qsTr("Recognize speech during playback and show translated captions in the Lumivo preview.")
                : root.supported
                ? (root.screenSource
                    ? qsTr("Reads English subtitles and other text on the picture and translates them. Translations appear in the Lumivo preview.")
                    : qsTr("Windows Live Captions transcribes system audio. Translations appear in the Lumivo preview."))
                : (root.screenSource ? qsTr("On-screen text recognition needs Windows 10 or later")
                                     : qsTr("Live translation requires Windows 11 22H2 or later"))
            VSwitch {
                objectName: "live-translation-enabled"
                enabled: root.supported
                checked: root.translation ? root.translation.enabled : false
                onToggled: value => { root.translation.enabled = value }
            }
        }
        VRow {
            visible: root.supported && root.source === 1
            label: qsTr("Speech recognition")
            hintBelow: true
            hint: qsTr("Download a speech pack in Windows on first use and keep the Live Captions window open.")
            VButton {
                objectName: "live-translation-windows"
                text: qsTr("Open Windows Live Captions")
                onClicked: root.translation.openWindowsCaptions()
            }
        }
        VRow {
            visible: root.supported && root.screenSource
            label: qsTr("Area to read")
            hintBelow: true
            hint: root.region === 0 || root.region === 2
                ? qsTr("Only this part of the picture is read, and only the centred subtitle is kept; interface text at the sides is ignored.")
                : qsTr("Only this part of the picture is read. A smaller area is read faster and more accurately.")
            VSelect {
                objectName: "live-translation-region"
                implicitWidth: 224
                options: root.regions
                value: root.regions[Math.max(0, Math.min(root.regions.length - 1, root.region))].label
                onPicked: id => { root.translation.screenRegion = Number(id) }
            }
        }
        // What the last read found, so it is visible whether the area holds the subtitles.
        Text {
            objectName: "live-translation-reading"
            Layout.fillWidth: true
            visible: root.supported && root.screenSource && root.translation !== null && root.translation.enabled
            readonly property string reading: root.translation && root.translation.screenReading ? root.translation.screenReading : ""
            readonly property int words: root.translation && root.translation.screenWords ? root.translation.screenWords : 0
            text: reading.length ? qsTr("Reading now: %1").arg(reading)
                : words > 0 ? qsTr("Read %1 words, but they don’t look like a centred subtitle").arg(words)
                : qsTr("No text in the area right now")
            color: reading.length ? Theme.t2 : Theme.t3
            font.family: Theme.fontUi
            font.pixelSize: 12
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
        }
        VRow {
            visible: root.supported && root.screenSource && root.region === 4
            label: qsTr("Area left edge")
            VSlider {
                objectName: "live-translation-region-left"
                implicitWidth: 170
                from: 0; to: 0.95; inputScale: 100
                valueFromModel: true // the model clamps the region; the knob follows it
                value: root.customRegion.x
                onMoved: value => root.setRegion(value, root.customRegion.y, root.customRegion.width, root.customRegion.height)
            }
        }
        VRow {
            visible: root.supported && root.screenSource && root.region === 4
            label: qsTr("Area width")
            VSlider {
                implicitWidth: 170
                from: 0.05; to: 1; inputScale: 100
                valueFromModel: true
                value: root.customRegion.width
                onMoved: value => root.setRegion(root.customRegion.x, root.customRegion.y, value, root.customRegion.height)
            }
        }
        VRow {
            visible: root.supported && root.screenSource && root.region === 4
            label: qsTr("Area top edge")
            VSlider {
                implicitWidth: 170
                from: 0; to: 0.95; inputScale: 100
                valueFromModel: true // the model clamps the region; the knob follows it
                value: root.customRegion.y
                onMoved: value => root.setRegion(root.customRegion.x, value, root.customRegion.width, root.customRegion.height)
            }
        }
        VRow {
            visible: root.supported && root.screenSource && root.region === 4
            label: qsTr("Area height")
            VSlider {
                implicitWidth: 170
                from: 0.05; to: 1; inputScale: 100
                valueFromModel: true
                value: root.customRegion.height
                onMoved: value => root.setRegion(root.customRegion.x, root.customRegion.y, root.customRegion.width, value)
            }
        }
        VRow {
            visible: root.supported
            label: qsTr("Translation engine")
            hintBelow: true
            hint: root.provider === 0
                ? qsTr("Runs on this device. Caption text stays on this device.")
                : qsTr("When enabled, recognized captions are sent to the selected service.")
            VSelect {
                objectName: "live-translation-provider"
                implicitWidth: 224
                options: root.providers
                value: root.providers[root.provider].label
                onPicked: id => { root.translation.provider = Number(id) }
            }
        }
        VRow {
            visible: root.supported
            label: qsTr("Source language")
            hintBelow: root.screenSource
            hint: root.screenSource ? qsTr("On-screen text is read in this language; “Detect source language” reads English. Other languages must be installed in Windows.") : ""
            VSelect {
                enabled: !root.englishOnly
                options: root.sourceLanguages
                value: root.translation ? root.languageLabel(options, root.translation.sourceLanguage) : ""
                onPicked: id => { root.translation.sourceLanguage = id }
            }
        }
        VRow {
            visible: root.supported
            label: qsTr("Translate to")
            VSelect {
                objectName: "live-translation-target"
                options: root.languages
                value: root.translation ? root.languageLabel(options, root.translation.targetLanguage) : ""
                onPicked: id => { root.translation.targetLanguage = id }
            }
        }
        VRow {
            visible: root.supported
            label: qsTr("Show original text")
            VSwitch {
                checked: root.translation ? root.translation.showOriginal : true
                onToggled: value => { root.translation.showOriginal = value }
            }
        }
    }

    DialogGroup {
        visible: root.useLumivoAudio
        VRow {
            label: qsTr("Speech recognition model")
            VSelect {
                objectName: "live-translation-recognition-model"
                implicitWidth: 248
                options: root.recognitionModels
                value: root.translation ? root.languageLabel(options, String(root.translation.recognitionModel)) : ""
                enabled: root.translation && !root.translation.recognitionDownloading
                onPicked: id => { root.translation.recognitionModel = Number(id) }
            }
        }
        VRow {
            label: root.translation && root.translation.recognitionInstalled ? qsTr("Speech model ready") : qsTr("Speech model download")
            hintBelow: true
            hint: (root.englishOnly
                ? qsTr("NVIDIA Parakeet · English speech only · CC BY 4.0")
                : qsTr("OpenAI Whisper · MIT · Faster CPU recommended"))
                + qsTr(" · Initial download %1 MB").arg(root.translation ? Math.ceil(root.translation.recognitionBytes / 1000000) : 0)
            RowLayout {
                VButton {
                    objectName: "live-translation-recognition-download"
                    text: root.translation && root.translation.recognitionDownloading ? qsTr("Cancel download")
                          : root.translation && root.translation.recognitionRuntimeUpdateAvailable ? qsTr("Update components") : qsTr("Download model")
                    enabled: root.translation && (root.translation.recognitionDownloading
                        || !root.translation.recognitionInstalled
                        || (root.translation.recognitionRuntimeUpdateAvailable && !root.translation.enabled))
                    onClicked: {
                        if (root.translation.recognitionDownloading) root.translation.cancelRecognitionDownload()
                        else root.translation.downloadRecognitionModel()
                    }
                }
                VButton {
                    objectName: "live-translation-recognition-delete"
                    visible: root.translation && root.translation.recognitionInstalled
                    enabled: root.translation && !root.translation.enabled && !root.translation.recognitionDownloading
                    text: qsTr("Delete model")
                    onClicked: root.translation.deleteRecognitionModel()
                }
            }
        }
        VRow {
            objectName: "live-translation-recognition-install"
            label: qsTr("Manual installation")
            hintBelow: true
            hint: root.showRecognitionFiles && root.translation
                ? qsTr("Place the files as shown, then select Download Model to check them.") + "\n"
                    + root.translation.recognitionDirectory + "\n" + root.translation.recognitionInstallLayout
                : ""
            RowLayout {
                VButton {
                    objectName: "live-translation-recognition-install-toggle"
                    text: root.showRecognitionFiles ? qsTr("Collapse") : qsTr("Display")
                    onClicked: root.showRecognitionFiles = !root.showRecognitionFiles
                }
                VButton {
                    objectName: "live-translation-recognition-install-open"
                    visible: root.showRecognitionFiles
                    text: qsTr("Open folder")
                    onClicked: root.recognitionDirectoryOpenFailed = !root.translation.openRecognitionDirectory()
                }
            }
        }
        Text {
            visible: root.showRecognitionFiles && root.recognitionDirectoryOpenFailed
            Layout.fillWidth: true
            color: Theme.t2
            wrapMode: Text.Wrap
            text: root.translation ? qsTr("Could not open the folder: %1").arg(root.translation.recognitionDirectory) : ""
        }
        ProgressBar {
            objectName: "live-translation-recognition-progress"
            Layout.fillWidth: true
            visible: root.translation !== null && root.translation.recognitionDownloading
            value: root.translation ? root.translation.recognitionProgress : 0
        }
        VRow {
            objectName: "live-translation-recognition-threads"
            label: qsTr("Recognition threads")
            hintBelow: true
            hint: root.translation && root.translation.recognitionEffectiveThreads > 0
                && root.translation.recognitionEffectiveThreads !== root.translation.recognitionThreads
                ? qsTr("Using %1 threads").arg(root.translation.recognitionEffectiveThreads) : ""
            VSelect {
                options: root.recognitionThreadOptions
                value: root.translation ? root.languageLabel(options, String(root.translation.recognitionThreads)) : ""
                onPicked: id => { root.translation.recognitionThreads = Number(id) }
            }
        }
        Text {
            objectName: "live-translation-recognition-status"
            Layout.fillWidth: true
            text: root.translation ? root.translation.recognitionStatus : ""
            visible: text.length > 0
            color: Theme.t2
            font.family: Theme.fontUi
            font.pixelSize: Theme.fsBody
            wrapMode: Text.Wrap
        }
    }

    DialogGroup {
        visible: root.supported && root.provider === 0
        VRow {
            label: root.translation && root.translation.modelInstalled ? qsTr("Local model ready") : qsTr("Local model")
            hintBelow: true
            hint: qsTr("Qwen2.5 1.5B Q4 and GPU/CPU runtime · %1 GB on demand")
                .arg(root.translation ? (root.translation.downloadBytes / 1000000000).toFixed(2) : "")
            RowLayout {
                VButton {
                    objectName: "live-translation-download"
                    text: root.translation && root.translation.downloading ? qsTr("Cancel download")
                        : root.translation && root.translation.modelInstalled ? qsTr("Verify runtime") : qsTr("Download model")
                    enabled: root.translation !== null && (!root.translation.enabled || root.translation.downloading
                        || !root.translation.modelInstalled)
                    onClicked: {
                        if (root.translation.downloading) root.translation.cancelModelDownload()
                        else root.translation.downloadModel()
                    }
                }
            }
        }
        VRow {
            label: qsTr("Run the local model on the graphics card")
            hintBelow: true
            hint: qsTr("Translates on the graphics card (Vulkan) in under a second per line; falls back to the CPU when no card is usable.")
            VSwitch {
                objectName: "live-translation-gpu"
                checked: root.translation && root.translation.useGpu !== undefined ? root.translation.useGpu : true
                onToggled: value => { root.translation.useGpu = value }
            }
        }
        ProgressBar {
            objectName: "live-translation-progress"
            Layout.fillWidth: true
            visible: root.translation !== null && root.translation.downloading
            value: root.translation ? root.translation.downloadProgress : 0
        }
    }

    DialogGroup {
        visible: root.supported && root.provider === 1
        VRow {
            label: qsTr("API endpoint")
            DialogTextField {
                objectName: "live-translation-api-base"
                implicitWidth: 248
                placeholder: "https://example.com/v1"
                text: root.translation ? root.translation.apiBase : ""
                onTyped: value => { root.translation.apiBase = value }
            }
        }
        VRow {
            label: qsTr("API model name")
            DialogTextField {
                implicitWidth: 248
                text: root.translation ? root.translation.apiModel : ""
                onTyped: value => { root.translation.apiModel = value }
            }
        }
        VRow {
            label: "API Key"
            hint: qsTr("For this session")
            DialogTextField {
                implicitWidth: 248
                echoMode: TextInput.Password
                onTyped: value => { if (root.translation) root.translation.setApiKey(value) }
            }
        }
    }
    Text {
        objectName: "live-translation-status"
        Layout.fillWidth: true
        visible: text.length > 0
        text: root.translation ? root.translation.status : ""
        color: Theme.t2
        font.family: Theme.fontUi
        font.pixelSize: Theme.fsBody
        wrapMode: Text.Wrap
    }
    Text {
        Layout.fillWidth: true
        visible: root.translation && root.translation.enabled &&
            (root.translation.recognitionRtf > 0 || root.translation.averageTranslationMs > 0 || root.translation.skippedSentences > 0)
        text: !root.translation ? "" : qsTr("Recognition real-time factor %1 · Translation mean %2 ms · Skipped sentences %3")
            .arg(Number(root.translation.recognitionRtf ?? 0).toFixed(2))
            .arg(Math.round(root.translation.averageTranslationMs ?? 0))
            .arg(root.translation.skippedSentences ?? 0)
        color: Theme.t2
        font.family: Theme.fontUi
        font.pixelSize: Theme.fsBody
        wrapMode: Text.Wrap
    }

    DialogSection { id: styleSection; visible: root.supported; text: qsTr("Subtitle style") }
    DialogGroup {
        visible: root.supported
        Rectangle {
            objectName: "live-subtitle-preview"
            Layout.fillWidth: true
            implicitHeight: Math.max(92, sample.contentHeight + 22)
            radius: 10
            color: Theme.videoBlack
            border.width: 1
            border.color: Theme.stroke
            clip: true
            Text {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: root.subtitleShadow
                anchors.verticalCenterOffset: root.subtitleShadow
                visible: root.subtitleShadow > 0
                width: sample.width
                text: sample.text
                font: sample.font
                color: Qt.rgba(0, 0, 0, 0.59)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
            }
            // A lighter sample background makes both the dark shadow and the
            // foreground colour visible while editing.
            gradient: Gradient {
                GradientStop { position: 0; color: "#6c7685" }
                GradientStop { position: 1; color: "#404b60" }
            }
            Text {
                id: sample
                objectName: "live-subtitle-sample"
                anchors.centerIn: parent
                width: parent.width - 32
                text: qsTr("Subtitle preview")
                color: root.subtitleColor
                font.family: "Microsoft YaHei UI"
                font.pixelSize: Math.round(root.subtitleSize * 24 / 22)
                style: (lumivo.preferences.subtitleOutline ?? 2) > 0 ? Text.Outline : Text.Normal
                styleColor: "#c0000000"
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
            }
        }
        VRow {
            label: qsTr("Font size")
            value: root.subtitleSize + " px"
            VSlider {
                objectName: "live-subtitle-size"
                from: 16; to: 56; stepSize: 1
                value: root.subtitleSize
                valueFromModel: true
                onMoved: value => lumivo.setPreference("liveSubtitleSize", Math.round(value))
            }
        }
        VRow {
            label: qsTr("Text colour")
            RowLayout {
                Rectangle {
                    width: 18; height: 18; radius: 4
                    color: root.subtitleColor
                    border.width: 1
                    border.color: Theme.stroke2
                }
                VButton {
                    objectName: "live-subtitle-color"
                    text: root.subtitleColor.toString().toUpperCase()
                    onClicked: root.editingColor = !root.editingColor
                }
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            visible: root.editingColor
            Flow {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: ["#ffffff", "#ffe05c", "#8cf798", "#6edfff", "#ff9bcb", "#ff866e", "#000000"]
                    delegate: Rectangle {
                        required property string modelData
                        width: 28; height: 28; radius: 4
                        color: modelData
                        border.color: Theme.t2
                        TapHandler { onTapped: lumivo.setPreference("liveSubtitleColor", modelData) }
                    }
                }
            }
            Repeater {
                model: [qsTr("Red"), qsTr("Green"), qsTr("Blue")]
                delegate: VRow {
                    required property int index
                    required property string modelData
                    id: channelRow
                    label: modelData
                    readonly property int level: Math.round([root.subtitleColor.r, root.subtitleColor.g, root.subtitleColor.b][index] * 255)
                    value: String(level)
                    VSlider {
                        objectName: "live-subtitle-rgb-" + channelRow.index
                        from: 0; to: 255; stepSize: 1
                        value: channelRow.level
                        valueFromModel: true
                        onMoved: n => root.setChannel(channelRow.index, n)
                    }
                }
            }
        }
        VRow {
            label: qsTr("Translation position")
            VSelect {
                objectName: "live-subtitle-position"
                options: root.positionOptions
                value: options[root.positionMode].label
                onPicked: id => lumivo.setPreference("liveSubtitlePosition", Number(id))
            }
        }
        VRow {
            visible: root.positionMode === 1
            label: qsTr("Horizontal position")
            value: root.positionX + "%"
            VSlider {
                objectName: "live-subtitle-x"
                from: 0; to: 100; stepSize: 1
                valueFromModel: true
                value: root.positionX
                onMoved: n => lumivo.setPreference("liveSubtitleX", Math.round(n))
            }
        }
        VRow {
            visible: root.positionMode === 1
            label: qsTr("Vertical position")
            value: root.positionY + "%"
            VSlider {
                objectName: "live-subtitle-y"
                from: 0; to: 100; stepSize: 1
                valueFromModel: true
                value: root.positionY
                onMoved: n => lumivo.setPreference("liveSubtitleY", Math.round(n))
            }
        }
        VRow {
            label: qsTr("Shadow offset")
            value: root.subtitleShadow + " px"
            VSlider {
                objectName: "live-subtitle-shadow"
                from: 0; to: 8; stepSize: 1
                value: root.subtitleShadow
                valueFromModel: true
                onMoved: value => lumivo.setPreference("liveSubtitleShadow", Math.round(value))
            }
        }
        VRow {
            label: qsTr("Maximum translated lines")
            VSelect {
                options: root.subtitleLineOptions
                value: String(root.subtitleLines)
                onPicked: id => lumivo.setPreference("liveSubtitleLines", Number(id))
            }
        }
        VButton {
            objectName: "live-subtitle-reset"
            Layout.alignment: Qt.AlignRight
            text: qsTr("Reset to default")
            ghost: true
            onClicked: {
                lumivo.setPreference("liveSubtitlePosition", 0)
                lumivo.setPreference("liveSubtitleX", 50)
                lumivo.setPreference("liveSubtitleY", 20)
                lumivo.setPreference("liveSubtitleSize", 0)
                lumivo.setPreference("liveSubtitleColor", "#ffffff")
                lumivo.setPreference("liveSubtitleShadow", -1)
                lumivo.setPreference("liveSubtitleLines", 0)
            }
        }
    }

}
