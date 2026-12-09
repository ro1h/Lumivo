// A Font Awesome Free solid icon from IconData.js (640x640 viewBox), filled in the
// current colour and scaled to `size` (16 by default). Names without a Font Awesome
// glyph fall back to the older 24x24 stroked outline in IconData.paths.
import QtQuick
import QtQuick.Window
import QtQuick.Shapes
import "IconData.js" as IconData

Item {
    id: icon
    property string name
    property color color: Theme.t1
    property real size: 16
    property real strokeWidth: 1.7
    // .play svg: fill:currentColor; stroke:none (the filled play/pause glyphs).
    property bool filled: false
    readonly property bool fa: IconData.fa[name] !== undefined
    readonly property bool known: fa || IconData.paths[name] !== undefined
    readonly property real box: fa ? 640 : 24
    readonly property string pathData: fa ? IconData.fa[name] : (IconData.paths[name] || "")
    readonly property bool softwareRendering: (typeof vySoftwareUi !== "undefined" && vySoftwareUi)
        || GraphicsInfo.api === GraphicsInfo.Software
    // Bumped when the interface's graphics device was lost and recreated (GPU reset): Qt
    // 6.8.3's curve renderer then leaves the new nodes empty until the path changes.
    readonly property int deviceGeneration: (typeof lumivo !== "undefined" && lumivo) ? (lumivo.uiDeviceGeneration || 0) : 0

    implicitWidth: size
    implicitHeight: size

    function softwareSvg() {
        const paint = "rgb(" + Math.round(color.r * 255) + "," + Math.round(color.g * 255) + "," + Math.round(color.b * 255) + ")"
        const solid = fa || filled
        const svg = '<svg xmlns="http://www.w3.org/2000/svg" width="' + box + '" height="' + box + '" viewBox="0 0 ' + box + ' ' + box + '"'
            + ' fill="' + (solid ? paint : "none") + '" stroke="' + (solid ? "none" : paint)
            + '" opacity="' + color.a + '" stroke-width="' + strokeWidth + '" stroke-linecap="round" stroke-linejoin="round">'
            + '<path d="' + pathData + '"/></svg>'
        return "data:image/svg+xml;charset=utf-8," + encodeURIComponent(svg)
    }

    // Instantiate only ONE render node (Image for software UI, Shape for GPU UI)
    // to halve scene-graph node count across hundreds of icons.
    Loader {
        anchors.fill: parent
        active: icon.known
        sourceComponent: icon.softwareRendering ? swIconComp : gpuIconComp
    }
    Component {
        id: swIconComp
        Image {
            objectName: "software-icon-image"
            width: icon.size; height: icon.size
            source: icon.softwareSvg()
            sourceSize.width: Math.max(1, Math.ceil(icon.size * Screen.devicePixelRatio))
            sourceSize.height: Math.max(1, Math.ceil(icon.size * Screen.devicePixelRatio))
            cache: true
            smooth: true
        }
    }
    Component {
        id: gpuIconComp
        Shape {
            width: icon.box
            height: icon.box
            scale: icon.size / icon.box
            transformOrigin: Item.TopLeft
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: icon.fa || icon.filled ? icon.color : "transparent"
                strokeColor: icon.fa || icon.filled ? "transparent" : icon.color
                strokeWidth: icon.strokeWidth
                // Font Awesome paths use the SVG default, non-zero winding.
                fillRule: ShapePath.WindingFill
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: icon.known ? icon.pathData + (icon.deviceGeneration % 2 ? " " : "") : "" }
            }
        }
    }
}
