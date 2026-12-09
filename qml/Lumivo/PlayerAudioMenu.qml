import QtQuick

VMenu {
    id: menu
    required property var backend
    signal settingsRequested()

    readonly property bool captureSource: backend.sourceKind === "capture"
    readonly property bool monitorOff: captureSource && backend.preferences.captureAudioMonitor === false
    readonly property string buttonLabel: captureSource
        ? (monitorOff ? qsTr("Local audio monitoring") + " · " + qsTr("Off") : qsTr("Local audio monitoring"))
        : qsTr("Audio tracks")

    title: captureSource ? qsTr("Audio") : qsTr("Audio tracks")
    items: {
        const settings = { label: qsTr("Audio settings…"), note: qsTr("Output device, audio/video sync, offset"), icon: "music", act: "settings" }
        if (captureSource) {
            return [
                { label: qsTr("Local audio monitoring"), tag: monitorOff ? qsTr("Off") : "", icon: "vol",
                  checked: !monitorOff, gold: monitorOff, act: "monitor", enabledValue: monitorOff },
                { sep: true }, settings
            ]
        }
        const tracks = backend.audioTracks
        if (tracks.length === 0)
            return [{ label: qsTr("The source has no audio tracks or is not open yet"), disabled: true }]
        return tracks.map(t => ({ label: t.label, index: t.index,
            note: t.channels > 0 ? t.channels + qsTr(" ch") : "",
            checked: t.index === backend.selectedAudioTrack })).concat([{ sep: true }, settings])
    }

    onPicked: (index, item) => {
        if (!item) return
        if (item.act === "settings") {
            settingsRequested()
        } else if (item.act === "monitor") {
            if (captureSource) backend.setPreference("captureAudioMonitor", item.enabledValue)
        } else if (item.index !== undefined) {
            backend.selectedAudioTrack = item.index
        }
    }
}
