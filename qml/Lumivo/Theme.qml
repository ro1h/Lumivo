// Design tokens, transcribed from the approved prototype's app.css.
//
// Three palettes under Settings → Appearance → Interface colours:
//   * "classic" (default): the approved black-grey design, values preserved verbatim;
//   * "light":   a calm, low-glare studio alabaster/paper theme with deep slate ink
//                and dedicated dithered backdrop (make-backdrop-light.py) + graphite
//                Lumivo mark (tools/branding/make-lumivo-brand.py);
//   * "dusk":    Lumivo "Midnight" (default): deep navy with a restrained blue -> violet
//                accent (VAccentFill.qml) and night backdrop (make-backdrop-dusk.py).
pragma Singleton
import QtQuick

QtObject {
    // --- palette ------------------------------------------------------------
    property string paletteName: "classic"
    readonly property bool light: paletteName === "light"
    readonly property bool dusk: paletteName === "dusk"
    readonly property bool classic: !light && !dusk
    readonly property bool dark: !light

    // --- surfaces (app.css .vy) -------------------------------------------
    readonly property color card: light ? "#FFFFFF" : dusk ? "#121726" : "#131317"
    readonly property color card2: light ? "#F3F5F9" : dusk ? "#171D2F" : "#19191E"
    readonly property color card3: light ? "#E5E9F0" : dusk ? "#20283F" : "#24242A"
    readonly property color popover: light ? "#FFFFFF" : dusk ? "#1A2034" : "#1B1B20"
    readonly property color dialog: light ? "#FAFBFD" : dusk ? "#141A2A" : "#141418"
    readonly property color stroke: light ? Qt.rgba(0.059, 0.090, 0.165, 0.09)
                                  : dusk ? Qt.rgba(0.84, 0.88, 1, 0.09) : Qt.rgba(1, 1, 1, 0.07)
    readonly property color stroke2: light ? Qt.rgba(0.059, 0.090, 0.165, 0.15)
                                   : dusk ? Qt.rgba(0.84, 0.88, 1, 0.16) : Qt.rgba(1, 1, 1, 0.13)
    // The app background: a radial gradient in the prototype, approximated here
    // with the three stops it interpolates between.
    readonly property color bgOuter: light ? "#E7EBF2" : dusk ? "#090B12" : "#070709"
    readonly property color bgMid: light ? "#F1F3F7" : dusk ? "#0D111C" : "#0C0C10"
    readonly property color bgInner: light ? "#F9FAFC" : dusk ? "#151B2C" : "#17171C"
    readonly property color videoBlack: "#000000"

    // Ink-tinted translucent overlay: replaces raw Qt.rgba(1,1,1,a) across controls
    // so hovers, tracks, dividers and selection rings stay crisp in light mode too.
    function tint(a) {
        return light ? Qt.rgba(0.059, 0.090, 0.165, a)
             : dusk  ? Qt.rgba(0.88, 0.91, 1.0, a)
                     : Qt.rgba(1, 1, 1, a)
    }

    // Neutral surfaces some components spell out (the node canvas, pills, overlays):
    // exact classic colour in classic, indigo-violet tinted in dusk, inverted to
    // calm cool-paper neutrals in light.
    function shade(r, g, b, a) {
        const alpha = a === undefined ? 1 : a
        if (light) {
            const avg = (r + g + b) / 3
            const v = Math.max(216, Math.min(252, Math.round(252 - avg * 0.55)))
            return Qt.rgba(Math.max(0, v - 3) / 255, Math.max(0, v - 1) / 255, Math.min(255, v + 2) / 255, alpha)
        }
        return dusk ? Qt.rgba(Math.max(0, r - 1) / 255, Math.min(255, g + 2) / 255, Math.min(255, b + 12) / 255, alpha)
                    : Qt.rgba(r / 255, g / 255, b / 255, alpha)
    }

    // --- top dock & floating playback bar tokens ----------------------------
    readonly property color dockBg: light ? "#FCFDFF" : dusk ? Qt.rgba(0.075, 0.09, 0.145, 0.96) : shade(0, 0, 0)
    readonly property color dockBorder: light ? "#D7DEE9" : dusk ? Qt.rgba(0.55, 0.50, 1.0, 0.28) : Qt.rgba(1, 1, 1, 0.1)
    readonly property color dockInd: light ? "#E4E8F1" : shade(38, 38, 45)
    readonly property color dockHover: light ? Qt.rgba(0.059, 0.090, 0.165, 0.07) : shade(26, 26, 31)
    readonly property color dockFg: light ? "#14171F" : "#FFFFFF"

    // Bar borders are pre-blended to high opacity against barBg because QML
    // Rectangle draws its border directly over the transparent window surface
    // rather than compositing over its fill (low-alpha dark borders produce a
    // dark halo around the outer perimeter).
    readonly property color barBg: light ? Qt.rgba(0.969, 0.976, 0.988, 0.96)
                                 : dusk ? Qt.rgba(0.071, 0.082, 0.122, 0.92)
                                        : Qt.rgba(0.082, 0.084, 0.102, 0.92)
    readonly property color barBorder: light ? Qt.rgba(0.835, 0.863, 0.906, 0.96)
                                     : dusk ? Qt.rgba(0.22, 0.25, 0.34, 0.94)
                                            : Qt.rgba(0.22, 0.23, 0.27, 0.94)
    readonly property color barPlayBg: light ? "#161922" : "#FFFFFF"
    readonly property color barPlayFg: light ? "#FFFFFF" : "#0A0A0C"
    readonly property color seekFill: light ? accent : "#FFFFFF"
    readonly property color seekThumb: "#FFFFFF"
    readonly property color seekThumbBorder: light ? accent : "transparent"

    // --- text -------------------------------------------------------------
    readonly property color t1: light ? "#14171F" : dusk ? "#EEF0F6" : "#F3F3F5"
    readonly property color t2: light ? Qt.rgba(0.078, 0.090, 0.122, 0.68)
                              : dusk ? Qt.rgba(0.933, 0.941, 0.965, 0.64) : Qt.rgba(0.953, 0.953, 0.961, 0.62)
    // Tertiary text (hints, notes, placeholders) at 11-12 px: 0.40/0.38 gave
    // 3.3-3.6:1 on card2 and popovers, under the 4.5:1 body-text minimum;
    // 0.50 reaches 4.6-4.9:1 on card, card2, card3, popover and dialog in dark
    // palettes and stays well below t2.
    readonly property color t3: light ? Qt.rgba(0.078, 0.090, 0.122, 0.46)
                              : dusk ? Qt.rgba(0.933, 0.941, 0.965, 0.50) : Qt.rgba(0.953, 0.953, 0.961, 0.50)

    // --- accent and state -------------------------------------------------
    // Settings → Accent colour: "orange" is the stored id of the Lumivo blue accent (blue -> violet in
    // Midnight, deep indigo in light), kept so saved settings stay valid; or
    // "white" (monochrome glow in dark; refined graphite ink in light).
    property string accentName: "orange"
    // Lumivo is always blue: the old white accent option was removed.
    readonly property bool accentWhite: false
    readonly property color accent: accentWhite ? (light ? "#1A1E28" : dusk ? "#F3F5FF" : "#F3F3F5")
                                  : (light ? "#4A5FE0" : dusk ? "#7C8CFF" : "#6B8CFF")
    readonly property color accentInk: accentWhite ? (light ? "#FFFFFF" : dusk ? "#0B0D1F" : "#0B0B0E")
                                     : (light ? "#FFFFFF" : dusk ? "#080B1E" : "#070A18")
    readonly property color accentSoft: accentWhite ? (light ? Qt.rgba(0.102, 0.118, 0.157, 0.10) : Qt.rgba(1, 1, 1, 0.1))
                                      : light ? Qt.rgba(0.290, 0.373, 0.878, 0.12)
                                      : dusk ? Qt.rgba(0.486, 0.549, 1.0, 0.15) : Qt.rgba(0.420, 0.549, 1.0, 0.14)
    readonly property color accentGlow: accentWhite ? (light ? Qt.rgba(0.102, 0.118, 0.157, 0.24) : dusk ? Qt.rgba(0.78, 0.82, 1.0, 0.40) : Qt.rgba(1, 1, 1, 0.35))
                                      : light ? Qt.rgba(0.290, 0.373, 0.878, 0.30)
                                      : dusk ? Qt.rgba(0.486, 0.549, 1.0, 0.36) : Qt.rgba(0.420, 0.549, 1.0, 0.35)
    // The Midnight accent fills as a restrained gradient (VAccentFill.qml): blue -> violet,
    // on to soft lavender along the seek bars.
    readonly property bool accentGradient: dusk && !accentWhite
    readonly property color accentFrom: "#5B8CFF"
    readonly property color accentTo: "#8B6CFF"
    readonly property color accentFar: "#A98BFF"
    // Settings → Background gradient strength: 0 none, 1 light (the design default), 2 medium.
    property int backdropLevel: 1
    readonly property string backdropImage: (dusk ? "backdrop-dusk" : light ? "backdrop-light" : "backdrop")
                                          + (backdropLevel === 2 ? "-strong" : "") + ".png"
    // The logo: the Lumivo mark - gradient in Midnight, graphite in light, white in classic.
    readonly property string logoImage: dusk ? "logo-dusk.png" : light ? "logo-light.png" : "logo.png"
    readonly property string markImage: dusk ? "mark-dusk.png" : light ? "mark-light.png" : "mark.png"
    readonly property color ok: light ? "#16A34A" : dusk ? "#5ED4B2" : "#3DDC84"
    readonly property color okGlow: light ? Qt.rgba(0.086, 0.639, 0.290, 0.14)
                                  : dusk ? Qt.rgba(0.369, 0.831, 0.698, 0.16) : Qt.rgba(0.239, 0.863, 0.518, 0.16)
    readonly property color warn: light ? "#D97706" : "#F5C84B"
    readonly property color warnGlow: light ? Qt.rgba(0.851, 0.467, 0.024, 0.14) : Qt.rgba(0.961, 0.784, 0.294, 0.16)
    readonly property color err: light ? "#DC2626" : "#FF5D5D"
    readonly property color errGlow: light ? Qt.rgba(0.863, 0.149, 0.149, 0.14) : Qt.rgba(1, 0.365, 0.365, 0.16)
    readonly property color exp: light ? "#7C3AED" : "#B79BFF"
    readonly property color expSoft: light ? Qt.rgba(0.486, 0.227, 0.929, 0.12) : Qt.rgba(0.718, 0.608, 1.0, 0.14)

    // Platform face-button accents are shared by the diagram and key reference.
    readonly property color padCross: "#6F9BE8"
    readonly property color padCircle: "#E86A6F"
    readonly property color padTriangle: "#4CC6A0"
    readonly property color padSquare: "#D58BD1"
    readonly property color padA: "#5CBF6A"
    readonly property color padB: "#E35B50"
    readonly property color padX: "#4C8DE6"
    readonly property color padY: "#E9C341"

    // --- geometry (--r-win / --r-card / --r-ctl) --------------------------
    readonly property int rWindow: 8
    readonly property int rCard: 12
    readonly property int rCtl: 8

    // --- motion (--spring / --spring-soft / --out) ------------------------
    property bool reduced: false
    function d(ms) { return reduced ? 0 : ms }

    readonly property int durFast: 150
    readonly property int durNormal: 240
    readonly property int durSlow: 450
    function linearEasing(stops) {
        var out = []
        for (var i = 1; i < stops.length; ++i) {
            var a = stops[i - 1], b = stops[i]
            out.push(a[0] + (b[0] - a[0]) / 3, a[1] + (b[1] - a[1]) / 3,
                     a[0] + (b[0] - a[0]) * 2 / 3, a[1] + (b[1] - a[1]) * 2 / 3,
                     b[0], b[1])
        }
        return out
    }
    readonly property var spring: linearEasing([
        [0, 0], [0.0105, 0.009], [0.021, 0.035], [0.044, 0.141], [0.129, 0.723],
        [0.167, 0.938], [0.202, 1.017], [0.24, 1.043],
        [0.441, 0.99], [0.607, 1.001], [1, 1]])
    readonly property var springSoft: linearEasing([
        [0, 0], [0.016, 0.02], [0.032, 0.08], [0.075, 0.3], [0.17, 0.84],
        [0.25, 1.01], [0.31, 1.025], [0.45, 1.004], [1, 1]])
    readonly property var easeOut: [0.2, 0.8, 0.2, 1.0, 1.0, 1.0]

    // --- type (--f-ui / --f-mono and the .h1/.h2/.h3 scale) ---------------
    // English is the source language; only Japanese and Korean need their own UI face.
    readonly property bool cjk: Qt.uiLanguage === "ja" || Qt.uiLanguage === "ko"
    // Body text uses the classic Segoe UI: it is hinted for small sizes and reads
    // crisply on every DPI. The variable face is kept for large display titles.
    // macOS has none of these Windows faces: it uses the system font (San Francisco).
    readonly property bool mac: Qt.platform.os === "osx"
    readonly property string fontUi: mac ? ".AppleSystemUIFont"
                                   : Qt.uiLanguage === "ja" ? "Yu Gothic UI"
                                   : Qt.uiLanguage === "ko" ? "Malgun Gothic"
                                   : "Segoe UI"
    readonly property string fontDisplay: mac || cjk ? fontUi : "Segoe UI Variable"
    readonly property var axesDemiBold: ({ "wght": 600 })
    readonly property var axesMedium: ({ "wght": 500 })
    readonly property string fontMono: mac ? "Menlo" : "Consolas"
    readonly property real fsEyebrow: 12
    readonly property real fsSmall: 13
    readonly property real fsBody: 14
    readonly property real fsH3: 16.5
    readonly property real fsH2: 21
    readonly property real fsH1: 29

    // --- component metrics from the CSS -----------------------------------
    readonly property int ctlHeight: 36
    readonly property int rowMinHeight: 38
    readonly property int switchWidth: 40
    readonly property int switchHeight: 22
    readonly property int switchKnob: 16
    readonly property int sliderKnob: 14
    readonly property int tagHeight: 20
    readonly property int dialogWidth: 640
    readonly property int popoverMinWidth: 220
}
