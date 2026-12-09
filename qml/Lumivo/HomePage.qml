// Home: a guided start screen in two numbered steps.
//
//   Header      the Lumivo mark, name and tagline; the quick tour and guide on the right.
//   Continue    a banner to resume the last live source, when there is one.
//   Step 1      "What do you want to watch?": three big tiles for the common sources
//               (file, capture card, screen) and slim tiles for the streaming sources.
//   Step 2      "How should it look?": the Quick setup presets (QuickPresets.qml).
//   Recent      recent files as a list, with Clear.
//
// Everything sits in one centred column that scrolls when the window is short.
// Main.qml's startup intro (LumivoIntro.qml) glides its mark and title onto
// classicLogoItem and classicTitleItem, which stay hidden while introHold is set.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

VPage {
    id: root
    signal requestPage(string page)
    signal requestOnboarding()
    signal requestGuide()
    // Kept for Main.qml's wiring; Lumivo shows no donation line yet.
    signal requestSponsor()
    readonly property Item onboardingEntry: guideEntry
    readonly property alias sourceViewport: homeScroll
    readonly property bool compact: height < 560
    readonly property bool narrow: homeContent.width < 640
    property real topChromeInset: 0
    function captureCard() {
        for (let i = 0; i < mainSources.count; ++i) {
            const slot = mainSources.itemAt(i)
            if (slot && slot.modelData.act === "capture") return slot.card
        }
        return null
    }
    property bool introHold: false
    readonly property Item wordmarkItem: logoImg
    readonly property Item classicLogoItem: logoImg
    readonly property Item classicTitleItem: classicTitle

    function openSource(act) {
        lumivo.logUi("ui-source", "home card act=" + act)
        switch (act) {
        case "file": lumivo.openFileDialog(); break
        case "capture": lumivo.openCaptureDialog(); break
        case "ps5": lumivo.openPs5Dialog(); break
        case "moonlight": lumivo.openMoonlightDialog(); break
        case "xbox": lumivo.openXboxDialog(); break
        case "screen": lumivo.openScreenCaptureDialog(); break
        }
    }
    // Only the subtitle follows the live state; the tiles are a fixed list so polling
    // (Xbox / PC sign-in) never rebuilds them under a click (field report 2026-10-02).
    function cardSub(act) {
        switch (act) {
        case "file": return qsTr("MP4 · MKV · images")
        case "capture": return lumivo.hasCaptureSession ? lumivo.captureSessionSummary.split(" · ")[0] : qsTr("HDMI capture device")
        case "ps5": return qsTr("PSN Remote / LAN")
        case "moonlight": return lumivo.moonlight && lumivo.moonlight.state.lastLabel ? lumivo.moonlight.state.lastLabel : qsTr("Sunshine host")
        case "xbox": return lumivo.xbox && lumivo.xbox.state.lastLabel ? lumivo.xbox.state.lastLabel : qsTr("Account sign-in · experimental")
        default: return qsTr("Window or display")
        }
    }
    function keepVisible(item) {
        const top = item.mapToItem(homeScroll.contentItem, 0, 0).y
        const bottom = top + item.height
        const offset = bottom > homeScroll.contentY + homeScroll.height
            ? bottom - homeScroll.height : Math.min(top, homeScroll.contentY)
        homeScroll.contentY = Math.max(0, Math.min(offset, homeScroll.contentHeight - homeScroll.height))
    }

    // A quiet accent wash from the top: no moving glows.
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: parent.height * 0.6
        z: -1
        visible: !Theme.light
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.07) }
            GradientStop { position: 1; color: "transparent" }
        }
    }

    Flickable {
        id: homeScroll
        objectName: "source-card-scroll"
        anchors.fill: parent
        anchors.topMargin: root.topChromeInset
        contentWidth: width
        contentHeight: homeContent.implicitHeight + (root.compact ? 24 : 56)
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: VScrollBar { }

        ColumnLayout {
            id: homeContent
            width: Math.min(980, homeScroll.width - (root.compact ? 32 : 64))
            x: Math.round((homeScroll.width - width) / 2)
            y: root.compact ? 12 : 28
            spacing: root.compact ? 16 : 26

            // --- header -------------------------------------------------------------
            RowLayout {
                id: header
                Layout.fillWidth: true
                spacing: 14
                Image {
                    id: logoImg
                    objectName: "home-logo"
                    Layout.preferredWidth: root.compact ? 40 : 52
                    Layout.preferredHeight: Layout.preferredWidth
                    source: Theme.markImage
                    sourceSize: Qt.size(256, 256)
                    fillMode: Image.PreserveAspectFit
                    smooth: true; mipmap: true
                    opacity: root.introHold ? 0 : 1
                }
                ColumnLayout {
                    spacing: 0
                    Text {
                        id: classicTitle
                        objectName: "home-title"
                        opacity: root.introHold ? 0 : 1
                        text: "Lumivo"
                        color: Theme.t1
                        font.family: Theme.fontDisplay
                        font.pixelSize: root.compact ? 24 : 30
                        font.weight: Font.Bold
                    }
                    Text {
                        id: tagline
                        text: "Beyond native resolution."
                        color: Qt.lighter(Theme.accent, 1.2)
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                    }
                }
                Item { Layout.fillWidth: true }
                VButton {
                    id: guideEntry
                    objectName: "home-onboarding"
                    text: qsTr("Quick tour")
                    iconName: "play"
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: text
                    onClicked: {
                        forceActiveFocus()
                        root.requestOnboarding()
                    }
                }
                VButton {
                    objectName: "home-guide"
                    ghost: true
                    visible: !root.narrow
                    text: qsTr("Help")
                    iconName: "info"
                    onClicked: root.requestGuide()
                }
            }

            // --- continue -----------------------------------------------------------
            Rectangle {
                id: resume
                objectName: "home-resume"
                Layout.fillWidth: true
                readonly property var last: lumivo.lastSource
                visible: last.kind !== undefined
                implicitHeight: 64
                radius: 14
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22) }
                    GradientStop { position: 1.0; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.06) }
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 12
                    spacing: 14
                    VIcon {
                        name: resume.last.kind === "screen" ? "monitor" : resume.last.kind === "capture" ? "video" : "gamepad"
                        size: 20
                        color: Theme.accent
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            text: qsTr("Continue where you left off")
                            color: Theme.t1
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fsBody
                            font.weight: Font.DemiBold
                        }
                        Text {
                            Layout.fillWidth: true
                            text: resume.last.summary || ""
                            color: Theme.t2
                            font.family: Theme.fontUi
                            font.pixelSize: 13
                            elide: Text.ElideRight
                        }
                    }
                    VButton {
                        text: qsTr("Start")
                        iconName: "play"
                        primary: true
                        onClicked: lumivo.resumeLastSource()
                    }
                }
            }

            // --- step 1: source -----------------------------------------------------
            ColumnLayout {
                id: step1
                Layout.fillWidth: true
                spacing: 12
                StepTitle { number: 1; text: qsTr("What do you want to watch?") }
                GridLayout {
                    Layout.fillWidth: true
                    columns: root.narrow ? 1 : 3
                    columnSpacing: 12
                    rowSpacing: 12
                    Repeater {
                        id: mainSources
                        model: [
                            { glyph: "folder", title: qsTr("A video file"), act: "file" },
                            { glyph: "video", title: qsTr("Capture card"), act: "capture" },
                            { glyph: "monitor", title: qsTr("My screen"), act: "screen" }
                        ]
                        delegate: Item {
                            id: slot
                            required property var modelData
                            readonly property alias card: bigTile
                            Layout.fillWidth: true
                            Layout.preferredWidth: 10
                            implicitHeight: bigTile.implicitHeight
                            SourceTile {
                                id: bigTile
                                objectName: "home-source-" + slot.modelData.act
                                width: slot.width
                                height: slot.height
                                big: !root.narrow
                                compact: root.compact
                                glyph: slot.modelData.glyph
                                title: slot.modelData.title
                                subtitle: root.cardSub(slot.modelData.act)
                                showTag: slot.modelData.act === "capture" && lumivo.ps5Control.enabled === true
                                tagText: qsTr("PS5 pad")
                                onActiveFocusChanged: if (activeFocus) root.keepVisible(this)
                                onActivated: root.openSource(slot.modelData.act)
                            }
                        }
                    }
                }
                GridLayout {
                    Layout.fillWidth: true
                    columns: root.narrow ? 1 : 3
                    columnSpacing: 12
                    rowSpacing: 8
                    Repeater {
                        model: [
                            { glyph: "gamepad", title: qsTr("PlayStation"), act: "ps5" },
                            { glyph: "cast", title: qsTr("PC streaming"), act: "moonlight" },
                            { glyph: "gamepad", title: qsTr("Xbox"), act: "xbox" }
                        ]
                        delegate: SourceTile {
                            id: smallTile
                            required property var modelData
                            objectName: "home-source-" + modelData.act
                            Layout.fillWidth: true
                            Layout.preferredWidth: 10
                            compact: root.compact
                            glyph: modelData.glyph
                            title: modelData.title
                            subtitle: root.cardSub(modelData.act)
                            onActiveFocusChanged: if (activeFocus) root.keepVisible(this)
                            onActivated: root.openSource(modelData.act)
                        }
                    }
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 8
                    VButton {
                        objectName: "home-network"
                        ghost: true
                        text: qsTr("Open a link"); iconName: "cast"
                        onClicked: lumivo.openNetworkDialog()
                    }
                    VButton {
                        objectName: "home-playlist"
                        ghost: true
                        text: qsTr("Playlist"); iconName: "list"
                        onClicked: lumivo.showPlaylist()
                    }
                }
            }

            // --- step 2: quality ----------------------------------------------------
            ColumnLayout {
                id: step2
                Layout.fillWidth: true
                spacing: 12
                StepTitle {
                    number: 2
                    text: qsTr("How should it look?")
                    hint: qsTr("Pick what fits your PC. You can change it any time.")
                }
                QuickPresets {
                    Layout.fillWidth: true
                    showHeader: false
                }
            }

            // --- recent -------------------------------------------------------------
            ColumnLayout {
                id: recentBlock
                Layout.fillWidth: true
                spacing: 6
                visible: lumivo.recentFiles.length > 0
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("Recently played")
                        color: Theme.t2
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                        font.weight: Font.DemiBold
                    }
                    VButton {
                        id: clearRecent
                        objectName: "home-clear-recent"
                        text: qsTr("Clear")
                        iconName: "trash"
                        ghost: true
                        tip: qsTr("Only clears this list; no file is deleted.")
                        onClicked: clearRecentConfirm.open()
                    }
                }
                Repeater {
                    model: lumivo.recentFiles.slice(0, 5)
                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        readonly property bool isImage: !modelData.network && /\.(png|jpe?g|bmp|webp|tiff?)$/i.test(modelData.path)
                        Layout.fillWidth: true
                        implicitHeight: 40
                        radius: 10
                        opacity: modelData.exists ? 1 : 0.45
                        color: rowHover.hovered && modelData.exists ? Theme.tint(0.07) : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.d(140) } }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 12
                            VIcon {
                                name: row.isImage ? "image" : "film"
                                size: 15
                                color: rowHover.hovered && row.modelData.exists ? Theme.accent : Theme.t3
                            }
                            Text {
                                id: rowText
                                Layout.fillWidth: true
                                elide: Text.ElideMiddle
                                text: row.modelData.label
                                color: Theme.t1
                                font.family: Theme.fontUi
                                font.pixelSize: 13
                            }
                            Text {
                                visible: !row.modelData.exists
                                text: qsTr("Missing")
                                color: Theme.t3
                                font.family: Theme.fontUi
                                font.pixelSize: 12
                            }
                            VIcon { visible: rowHover.hovered && row.modelData.exists; name: "play"; size: 13; color: Theme.accent }
                        }
                        ToolTip.visible: rowHover.hovered && (!row.modelData.exists || rowText.truncated)
                        ToolTip.text: row.modelData.exists ? row.modelData.label : qsTr("The file no longer exists")
                        HoverHandler { id: rowHover; cursorShape: row.modelData.exists ? Qt.PointingHandCursor : Qt.ArrowCursor }
                        TapHandler { onTapped: if (row.modelData.exists) lumivo.openPath(row.modelData.path) }
                    }
                }
            }
        }
    }

    // A numbered step heading: accent circle, title, optional hint on the right.
    component StepTitle: RowLayout {
        property int number: 1
        property alias text: stepText.text
        property string hint: ""
        Layout.fillWidth: true
        spacing: 10
        Rectangle {
            implicitWidth: 26; implicitHeight: 26; radius: 13
            color: Theme.accent
            Text {
                anchors.centerIn: parent
                text: parent.parent.number
                color: "#FFFFFF"
                font.family: Theme.fontUi
                font.pixelSize: 13
                font.weight: Font.Bold
            }
        }
        Text {
            id: stepText
            color: Theme.t1
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.fsH2
            font.weight: Font.DemiBold
        }
        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 6
            visible: text !== "" && !root.narrow
            text: parent.hint
            color: Theme.t3
            font.family: Theme.fontUi
            font.pixelSize: Theme.fsSmall
            elide: Text.ElideRight
        }
    }

    // Entrance order: header, continue, the two steps, then recent.
    VRise { target: header; d: 0 }
    VRise { target: resume; d: 1 }
    VRise { target: step1; d: 2 }
    VRise { target: step2; d: 3 }
    VRise { target: recentBlock; d: 4 }

    VConfirm {
        id: clearRecentConfirm
        objectName: "home-clear-recent-confirm"
        glyph: "film"
        title: qsTr("Clear recent playback history?")
        text: qsTr("Only clears this list; no file is deleted.")
        acceptText: qsTr("Clear")
        rejectText: qsTr("Cancel")
        onAccepted: lumivo.clearRecentFiles()
    }
}
