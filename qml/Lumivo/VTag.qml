import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
Rectangle {
    id: tag
    property string text: ""
    property string kind: ""   // "" | "exp" | "acc" | "warn" | "ok" | "err"
    property bool elideText: false
    readonly property bool truncated: tagText.truncated
    // Ceil the fractional font advance so RowLayout's integer rounding never
    // allocates a width 0.01-0.49 px narrower than tagText.implicitWidth and
    // triggers spurious Text.ElideRight truncation (e.g. "2160p25 · S...").
    implicitWidth: Math.ceil(tagText.implicitWidth) + 16
    implicitHeight: Theme.tagHeight
    // A small soft rectangle, not a pill.
    radius: 6
    color: kind === "exp" ? Theme.expSoft
         : kind === "acc" ? Theme.accentSoft
         : kind === "warn" ? Qt.alpha(Theme.warn, 0.12)
         : kind === "ok" ? Qt.alpha(Theme.ok, 0.12)
         : kind === "err" ? Qt.alpha(Theme.err, 0.12)
         : Theme.tint(0.06)
    Text {
        id: tagText
        anchors.centerIn: parent
        text: tag.text
        width: tag.elideText ? Math.max(0, Math.min(Math.ceil(implicitWidth), tag.width - 14)) : implicitWidth
        elide: tag.elideText ? Text.ElideRight : Text.ElideNone
        color: tag.kind === "exp" ? Theme.exp
             : tag.kind === "acc" ? Theme.accent
             : tag.kind === "warn" ? Theme.warn
             : tag.kind === "ok" ? Theme.ok
             : tag.kind === "err" ? Theme.err
             : Theme.t2
        font.family: Theme.fontUi
        font.pixelSize: 12
        font.weight: Font.Medium; font.variableAxes: Theme.axesMedium
    }
}
