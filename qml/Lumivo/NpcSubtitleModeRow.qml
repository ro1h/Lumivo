import QtQuick

VRow {
    id: modeRow
    required property var bridge
    readonly property int npcMode: bridge.gameSubNpcMode ?? 1
    objectName: "npc-subtitle-mode-row"
    label: qsTr("NPC subtitle matching")
    hint: npcMode === 1
        ? qsTr("Standard: more responsive to quiet dialogue, and fills in brief replies once a conversation is confirmed.")
        : qsTr("Low false positives: more cautious about showing subtitles for quiet speech, while still filling in brief replies once a conversation is confirmed.")
    value: bridge.shortcuts.toggleNpcMode || ""
    VSeg {
        objectName: "set-gamesub-npc-mode"
        options: [{ id: "1", label: qsTr("Standard") },
                  { id: "0", label: qsTr("Low false positives") }]
        current: String(modeRow.npcMode)
        onPicked: id => modeRow.bridge.gameSubNpcMode = Number(id)
    }
}
