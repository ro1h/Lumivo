// Home: a two-column launch screen.
//
// Left, the hero: the Lumivo mark (floating gently, with a breathing glow), the
// title, the tagline, one line on what Lumivo does and the main actions. Right, the
// sources as wide tiles (SourceTile.qml) in a 2-column grid. Below, spanning both:
// "continue last session" and recent files. A narrow window stacks the hero above
// the grid; a short one shrinks everything (compact).
// Behind it all, HomeAurora drifts two soft accent glows.
// Main.qml's startup intro (LumivoIntro.qml) glides its mark and title onto
// classicLogoItem and classicTitleItem, which stay hidden while introHold is set.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects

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
    readonly property bool wide: width >= 1080 && !compact
    function captureCard() {
        for (let i = 0; i < sourceCards.count; ++i) {
            const slot = sourceCards.itemAt(i)
            if (slot && slot.modelData.act === "capture") return slot.card
        }
        return null
    }
    property bool introHold: false
    readonly property Item wordmarkItem: logoImg
    readonly property Item classicLogoItem: logoImg
    readonly property Item classicTitleItem: classicTitle

    HomeAurora {
        anchors.fill: parent
        z: -1
        active: root.current && !root.introHold
    }

    Flickable {
        id: homeScroll
        objectName: "source-card-scroll"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: guideRow.top
        anchors.bottomMargin: 8
        contentWidth: width
        contentHeight: Math.max(height, homeContent.implicitHeight + 24)
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: VScrollBar { }
    }

    ColumnLayout {
        id: homeContent
        parent: homeScroll.contentItem
        width: Math.min(1120, root.width - (root.compact ? 32 : 80))
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(root.compact ? 8 : 16, Math.round((homeScroll.height - height) / 2))
        spacing: root.compact ? 12 : 28

        GridLayout {
            id: heroGrid
            Layout.fillWidth: true
            columns: root.wide ? 2 : 1
            columnSpacing: 56
            rowSpacing: root.compact ? 12 : 28

            // --- hero ---------------------------------------------------------------
            ColumnLayout {
                id: hero
                Layout.alignment: root.wide ? (Qt.AlignLeft | Qt.AlignVCenter) : Qt.AlignHCenter
                Layout.preferredWidth: root.wide ? Math.max(420, actionsRow.implicitWidth) : Math.min(600, homeContent.width)
                Layout.maximumWidth: Layout.preferredWidth
                spacing: root.compact ? 6 : 12

                // The mark: floats 4 px on a 6 s loop, its glow breathes with it.
                Item {
                    id: mark
                    Layout.alignment: root.wide ? Qt.AlignLeft : Qt.AlignHCenter
                    implicitWidth: logoImg.width
                    implicitHeight: logoImg.height
                    property real breath: 0
                    SequentialAnimation on breath {
                        running: !Theme.reduced && root.current && !root.introHold && !(typeof vySoftwareUi !== "undefined" && vySoftwareUi)
                        loops: Animation.Infinite
                        NumberAnimation { to: 1; duration: Theme.d(3000); easing.type: Easing.InOutSine }
                        NumberAnimation { to: 0; duration: Theme.d(3000); easing.type: Easing.InOutSine }
                    }
                    // A sibling MultiEffect, not layer.effect: a layer's effect item was
                    // recreated on a DPI change and crashed (field 2026-10-01).
                    MultiEffect {
                        source: logoImg
                        anchors.fill: logoImg
                        visible: !root.introHold && !Theme.light
                        shadowEnabled: true
                        shadowColor: Theme.accentWhite ? "#FFFFFF" : Theme.accentTo
                        shadowHorizontalOffset: 0
                        shadowVerticalOffset: 6
                        blurMax: 48
                        shadowBlur: 0.7 + 0.2 * mark.breath
                        shadowOpacity: 0.32 + 0.18 * mark.breath
                        transform: Translate { y: -4 * mark.breath }
                    }
                    Image {
                        id: logoImg
                        objectName: "home-logo"
                        width: root.compact ? 44 : 64
                        height: width
                        source: Theme.markImage
                        sourceSize: Qt.size(256, 256)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        opacity: root.introHold ? 0 : 1
                        transform: Translate { y: -4 * mark.breath }
                    }
                }

                Text {
                    id: classicTitle
                    objectName: "home-title"
                    Layout.alignment: root.wide ? Qt.AlignLeft : Qt.AlignHCenter
                    Layout.topMargin: root.compact ? 0 : 6
                    opacity: root.introHold ? 0 : 1
                    text: "Lumivo"
                    color: Theme.t1
                    font.family: Theme.fontDisplay
                    font.pixelSize: root.compact ? 32 : 52
                    font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
                }

                Text {
                    id: tagline
                    Layout.alignment: root.wide ? Qt.AlignLeft : Qt.AlignHCenter
                    text: "Beyond native resolution."
                    color: Theme.accentWhite ? Theme.t2 : Qt.lighter(Theme.accent, 1.25)
                    font.family: Theme.fontDisplay
                    font.pixelSize: root.compact ? 16 : 20
                    font.weight: Font.Light
                }

                Text {
                    id: blurb
                    visible: !root.compact
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    horizontalAlignment: root.wide ? Text.AlignLeft : Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: qsTr("Real-time GPU upscaling, AI frame generation and video enhancement for any source.")
                    color: Theme.t2
                    font.family: Theme.fontUi
                    font.pixelSize: 14
                    lineHeight: 1.25
                }

                Flow {
                    id: actions
                    Layout.fillWidth: true
                    Layout.topMargin: root.compact ? 4 : 12
                    spacing: 8
                    layoutDirection: Qt.LeftToRight
                    // Centred in the stacked layout: pad the row by half the free space.
                    leftPadding: root.wide ? 0 : Math.max(0, (width - actionsRow.implicitWidth) / 2)
                    Row {
                        id: actionsRow
                        spacing: 8
                        VButton {
                            objectName: "home-open"
                            primary: true
                            text: qsTr("Open video"); iconName: "folder"
                            implicitHeight: 38
                            onClicked: {
                                lumivo.logUi("ui-source", "home hero act=file")
                                lumivo.openFileDialog()
                            }
                        }
                        VButton {
                            objectName: "home-network"
                            text: qsTr("Open media URL…"); iconName: "cast"
                            implicitHeight: 38
                            onClicked: lumivo.openNetworkDialog()
                        }
                        VButton {
                            objectName: "home-playlist"
                            ghost: true
                            text: qsTr("Playlist · Import folder"); iconName: "list"
                            implicitHeight: 38
                            onClicked: lumivo.showPlaylist()
                        }
                    }
                }
            }

            // --- sources ---------------------------------------------------------------
            ColumnLayout {
                id: sources
                Layout.fillWidth: true
                spacing: 10

                GridLayout {
                    id: srcGrid
                    Layout.fillWidth: true
                    columns: root.wide ? 2 : (homeContent.width >= 760 ? 3 : 2)
                    columnSpacing: root.compact ? 8 : 12
                    rowSpacing: root.compact ? 8 : 12
                    // Only the subtitle follows the live state; the tiles are a fixed list
                    // so polling (Xbox / PC sign-in) never rebuilds them under a click
                    // (field report 2026-10-02).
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
                    Repeater {
                        id: sourceCards
                        model: [
                            { glyph: "folder", title: qsTr("Open video"), act: "file" },
                            { glyph: "video", title: qsTr("Capture card"), act: "capture" },
                            { glyph: "monitor", title: qsTr("Screen capture"), act: "screen" },
                            { glyph: "gamepad", title: qsTr("PS5 / PS4 Streaming"), act: "ps5" },
                            { glyph: "cast", title: qsTr("PC streaming"), act: "moonlight" },
                            { glyph: "gamepad", title: qsTr("Xbox streaming"), act: "xbox" }
                        ]
                        // The slot owns the grid cell and the entrance rise; the tile inside
                        // keeps its own transform for the hover lift.
                        delegate: Item {
                            id: slot
                            required property var modelData
                            required property int index
                            readonly property alias card: srcCard
                            Layout.fillWidth: true
                            Layout.preferredWidth: 10
                            implicitHeight: srcCard.implicitHeight
                            VRise { page: root; target: slot; d: 3 + slot.index }
                            SourceTile {
                                id: srcCard
                                objectName: "home-source-" + slot.modelData.act
                                readonly property var modelData: slot.modelData
                                width: slot.width
                                height: slot.height
                                compact: root.compact
                                glyph: slot.modelData.glyph
                                title: slot.modelData.title
                                subtitle: srcGrid.cardSub(slot.modelData.act)
                                // PS5 controller control is switched on for the capture card.
                                showTag: slot.modelData.act === "capture" && lumivo.ps5Control.enabled === true
                                tagText: qsTr("PS5 pad")
                                onActiveFocusChanged: {
                                    if (!activeFocus) return
                                    const top = mapToItem(homeScroll.contentItem, 0, 0).y
                                    const bottom = top + height
                                    const offset = bottom > homeScroll.contentY + homeScroll.height
                                        ? bottom - homeScroll.height : Math.min(top, homeScroll.contentY)
                                    homeScroll.contentY = Math.max(0, Math.min(offset, homeScroll.contentHeight - homeScroll.height))
                                }
                                onActivated: {
                                    lumivo.logUi("ui-source", "home card act=" + modelData.act)
                                    switch (modelData.act) {
                                    case "file": lumivo.openFileDialog(); break
                                    case "capture": lumivo.openCaptureDialog(); break
                                    case "ps5": lumivo.openPs5Dialog(); break
                                    case "moonlight": lumivo.openMoonlightDialog(); break
                                    case "xbox": lumivo.openXboxDialog(); break
                                    case "screen": lumivo.openScreenCaptureDialog(); break
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // One-click presets so nobody has to work out GPU settings by hand.
        QuickPresets {
            Layout.fillWidth: true
            Layout.topMargin: 6
        }

        // Continue the last source actually used (capture card, PS5 or screen capture).
        // Nothing invented: the text is the recorded session; absent when there is none.
        Rectangle {
            id: resume
            objectName: "home-resume"
            Layout.fillWidth: true
            readonly property var last: lumivo.lastSource
            visible: last.kind !== undefined
            implicitHeight: 58
            radius: Theme.rCard
            border.width: 1
            border.color: Theme.stroke
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Theme.accentSoft }
                GradientStop { position: 0.6; color: Theme.tint(0.03) }
                GradientStop { position: 1.0; color: Theme.tint(0.02) }
            }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 10
                spacing: 14
                Rectangle {
                    implicitWidth: 36; implicitHeight: 36; radius: 11
                    color: Theme.accentSoft
                    VIcon {
                        anchors.centerIn: parent
                        name: resume.last.kind === "screen" ? "monitor" : resume.last.kind === "capture" ? "video" : "gamepad"
                        color: Theme.accent
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: qsTr("Continue last")
                        color: Theme.t1
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                        font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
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

        // Recent files: "Recent" then chips; a chip whose file is gone is dimmed and inert.
        // "Clear" sits at the right edge in line with Continue's "Start" and confirms first.
        Item {
            id: recentBlock
            Layout.fillWidth: true
            implicitHeight: recent.height
            Layout.preferredHeight: implicitHeight
            visible: lumivo.recentFiles.length > 0
            Flow {
                id: recent
                anchors.left: parent.left
                anchors.right: clearRecent.left
                anchors.rightMargin: 12
                anchors.top: parent.top
                spacing: 8
                Text {
                    height: 28
                    verticalAlignment: Text.AlignVCenter
                    text: qsTr("Recent")
                    color: Theme.t3
                    font.family: Theme.fontUi
                    font.pixelSize: 13
                }
                Repeater {
                    model: lumivo.recentFiles
                    delegate: Rectangle {
                        id: chip
                        required property var modelData
                        readonly property bool isImage: !modelData.network && /\.(png|jpe?g|bmp|webp|tiff?)$/i.test(modelData.path)
                        width: Math.min(recent.width, chipRow.implicitWidth + 22)
                        height: 28
                        radius: 99
                        opacity: modelData.exists ? 1 : 0.45
                        color: chipHover.hovered && modelData.exists ? Theme.tint(0.08) : Theme.tint(0.04)
                        Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
                        border.width: 1
                        border.color: chipHover.hovered && modelData.exists ? Theme.stroke2 : Theme.stroke
                        RowLayout {
                            id: chipRow
                            anchors.fill: parent
                            anchors.leftMargin: 11
                            anchors.rightMargin: 11
                            spacing: 7
                            VIcon {
                                name: chip.isImage ? "image" : "film"
                                size: 14
                                color: chipHover.hovered && modelData.exists ? Theme.accent : chipText.color
                            }
                            Text {
                                id: chipText
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                elide: Text.ElideMiddle
                                text: modelData.label
                                color: chipHover.hovered && modelData.exists ? Theme.t1 : Theme.t2
                                font.family: Theme.fontUi
                                font.pixelSize: 13
                            }
                        }
                        ToolTip.visible: chipHover.hovered && (!modelData.exists || chipText.truncated)
                        ToolTip.text: modelData.exists ? modelData.label : qsTr("The file no longer exists")
                        HoverHandler { id: chipHover; cursorShape: modelData.exists ? Qt.PointingHandCursor : Qt.ArrowCursor }
                        TapHandler { onTapped: if (modelData.exists) lumivo.openPath(modelData.path) }
                    }
                }
            }
            VButton {
                id: clearRecent
                objectName: "home-clear-recent"
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.top: parent.top
                text: qsTr("Clear")
                iconName: "trash"
                ghost: true
                tip: qsTr("Only clears this list; no file is deleted.")
                onClicked: clearRecentConfirm.open()
            }
        }
    }

    Row {
        id: guideRow
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 16
        spacing: 4
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("First time here?")
            color: Theme.t2
            font.family: Theme.fontUi
            font.pixelSize: Theme.fsBody
        }
        VButton {
            id: guideEntry
            objectName: "home-onboarding"
            text: qsTr("Open the quick tour")
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: text
            border.width: activeFocus ? 2 : 1
            border.color: activeFocus ? Theme.accent : Theme.stroke2
            onClicked: {
                forceActiveFocus()
                root.requestOnboarding()
            }
        }
        VButton {
            objectName: "home-guide"
            ghost: true
            text: qsTr("Picture & Capture Quick Guide")
            onClicked: root.requestGuide()
        }
    }

    // Entrance order: hero pieces first, then the sources (from their delegates), then the rest.
    VRise { target: mark; d: 0 }
    VRise { target: tagline; d: 1 }
    VRise { target: blurb; d: 2 }
    VRise { target: actions; d: 3 }
    VRise { target: resume; d: 9 }
    VRise { target: recentBlock; d: 10 }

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
