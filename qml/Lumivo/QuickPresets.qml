// Quick setup: four one-click presets for people who do not want to tune anything.
// Each preset only switches on what this PC can actually run (EffectSupport), so a
// click never asks for a feature the GPU or package lacks. The preset that fits the
// detected hardware best carries a "Recommended" tag.
import QtQuick
import QtQuick.Layouts
import "EffectSupport.js" as Support

ColumnLayout {
    id: qp
    objectName: "home-quick-presets"
    spacing: 8
    property bool showHeader: true

    // A preset is possible when any backend works, not only the one picked now:
    // apply() switches to the first working one (in the order the lists give).
    function firstUsable(choices, skip) {
        for (const c of choices || []) {
            if (!c.disabled && !c.download && !c.danger && (skip || []).indexOf(c.id) < 0) return c.id
        }
        return ""
    }
    readonly property string fgPick: Support.available(lumivo, "frame-generation") ? lumivo.fgBackendName
                                   : firstUsable(lumivo.fgBackendChoices)
    readonly property string srPick: firstUsable(lumivo.srBackendChoices)
    readonly property bool canSr: Support.available(lumivo, "super-resolution") || srPick !== ""
    readonly property bool canNr: Support.available(lumivo, "nr-enhance")
    readonly property bool canFg: fgPick !== ""
    readonly property bool canHdr: Support.available(lumivo, "video-hdr") && lumivo.displayHdr > 0

    // Which preset matches what is switched on right now ("" when it is a custom mix).
    readonly property string activeId: {
        const sr = lumivo.srEnabled, nr = lumivo.nrEnabled, fg = lumivo.fgEnabled
        if (!sr && !nr && !fg) return "light"
        if (sr && !nr && !fg) return "sharp"
        if (!sr && !nr && fg) return "smooth"
        if (sr && fg) return "max"
        return ""
    }
    readonly property string recommendedId: canSr && canFg && canNr ? "max"
                                          : canFg ? "smooth"
                                          : canSr ? "sharp" : "light"

    readonly property var presets: [
        { id: "light", icon: "play", title: qsTr("Light"),
          who: qsTr("Laptops, older GPUs, 8 GB RAM"),
          what: qsTr("Plays the source as it is. Lowest load."),
          ok: true },
        { id: "sharp", icon: "sparkles", title: qsTr("Sharp"),
          who: qsTr("Most GPUs from the last few years"),
          what: qsTr("Upscales the picture to your screen."),
          ok: canSr },
        { id: "smooth", icon: "zap", title: qsTr("Smooth 60 fps"),
          who: qsTr("Capture cards and 30 fps games"),
          what: qsTr("Doubles the frame rate for fluid motion."),
          ok: canFg },
        { id: "max", icon: "gauge", title: qsTr("Maximum"),
          who: qsTr("RTX 40/50, RX 9000, Arc B-series"),
          what: qsTr("Upscaling, clean-up and double frame rate."),
          ok: canSr && canFg }
    ]

    function apply(id) {
        lumivo.logUi("ui-preset", "quick preset " + id)
        const sr = (id === "sharp" || id === "max") && canSr
        const fg = (id === "smooth" || id === "max") && canFg
        const nr = id === "max" && canNr
        if (sr && !Support.available(lumivo, "super-resolution") && srPick !== "")
            lumivo.videoSrQuality = lumivo.srQualityFor(srPick, lumivo.srTierOf(lumivo.videoSrQuality))
        if (fg && fgPick !== "" && lumivo.fgBackendName !== fgPick) lumivo.fgBackendName = fgPick
        lumivo.srEnabled = sr
        lumivo.nrEnabled = nr
        if (fg && lumivo.fgMultiplier < 2) lumivo.fgMultiplier = 2
        lumivo.fgEnabled = fg
        if (id === "max" && canHdr) lumivo.videoHdr = true
        if (id === "light") lumivo.videoHdr = false
    }

    RowLayout {
        Layout.fillWidth: true
        visible: qp.showHeader
        spacing: 8
        VIcon { name: "sparkles"; size: 15; color: Theme.accent }
        Text {
            text: qsTr("Quick setup")
            color: Theme.t1
            font.family: Theme.fontUi
            font.pixelSize: Theme.fsH3
            font.weight: Font.DemiBold
        }
        Text {
            Layout.fillWidth: true
            text: qsTr("Pick what fits your PC. You can change it any time.")
            color: Theme.t3
            font.family: Theme.fontUi
            font.pixelSize: Theme.fsSmall
            elide: Text.ElideRight
        }
    }

    GridLayout {
        Layout.fillWidth: true
        columns: qp.width >= 560 ? 4 : 2
        columnSpacing: 8
        rowSpacing: 8
        Repeater {
            model: qp.presets
            delegate: Rectangle {
                id: card
                required property var modelData
                readonly property bool active: qp.activeId === modelData.id
                readonly property bool recommended: qp.recommendedId === modelData.id
                objectName: "home-preset-" + modelData.id
                Layout.fillWidth: true
                Layout.preferredWidth: 10
                Layout.fillHeight: true
                implicitHeight: col.implicitHeight + 24
                radius: 12
                opacity: modelData.ok ? 1 : 0.45
                color: active ? Theme.accentSoft : hover.hovered && modelData.ok ? Theme.tint(0.07) : Theme.tint(0.04)
                border.width: 1
                border.color: active ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.6) : Theme.tint(0.06)
                Behavior on color { ColorAnimation { duration: Theme.d(160) } }
                scale: tap.pressed && modelData.ok ? 0.97 : 1
                Behavior on scale { NumberAnimation { duration: Theme.d(160); easing.type: Easing.OutCubic } }

                ColumnLayout {
                    id: col
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    spacing: 4
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        VIcon { name: card.modelData.icon; size: 16; color: card.active ? Theme.accent : Theme.t2 }
                        Text {
                            Layout.fillWidth: true
                            text: card.modelData.title
                            color: Theme.t1
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fsBody
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        VIcon { visible: card.active; name: "check"; size: 14; color: Theme.accent }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: card.modelData.ok ? card.modelData.what : qsTr("Not available on this PC")
                        color: Theme.t2
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsSmall
                        wrapMode: Text.WordWrap
                    }
                    Text {
                        Layout.fillWidth: true
                        text: card.modelData.who
                        color: Theme.t3
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                    Rectangle {
                        visible: card.recommended
                        Layout.topMargin: 4
                        implicitWidth: recText.implicitWidth + 14
                        implicitHeight: 20
                        radius: 6
                        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                        Text {
                            id: recText
                            anchors.centerIn: parent
                            text: qsTr("Recommended for this PC")
                            color: Theme.accent
                            font.family: Theme.fontUi
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                    }
                }
                HoverHandler { id: hover; cursorShape: card.modelData.ok ? Qt.PointingHandCursor : Qt.ArrowCursor }
                TapHandler { id: tap; enabled: card.modelData.ok; onTapped: qp.apply(card.modelData.id) }
                Accessible.role: Accessible.Button
                Accessible.name: card.modelData.title
            }
        }
    }
}
