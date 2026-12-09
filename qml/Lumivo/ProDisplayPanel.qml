// Professional-view displayCol controls; settings remain in the shared bridge.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Effects

ColumnLayout {
    id: displayCol
    readonly property bool hdrMeterObserved: visible && hdrCurveAccordion.open && hdrReadAccordion.open && lumivo.hdrCurve
    Layout.fillWidth: true
    spacing: 6
    VGroup {
        ProPresentationRows { }
        VRow {
            label: qsTr("Original / enhanced comparison")
            hint: (lumivo.compareMode === 2 ? qsTr("Hold the left button on the picture and drag the divider: original on the left, enhanced on the right.") : "") + (lumivo.compareMode !== 0 ? qsTr("Frame generation pauses while comparing and resumes when comparison is off") : "")
            VSeg {
                objectName: "display-compare"
                options: [{ id: "0", label: qsTr("Off", "off") }, { id: "2", label: qsTr("Split") }, { id: "1", label: qsTr("Original only") }]
                current: String(lumivo.compareMode)
                onPicked: id => lumivo.compareMode = Number(id)
            }
        }
        VRow {
            label: qsTr("Reference base")
            hint: qsTr("With low-latency NR first, \"before enhancement\" is the original scaled up, not a separate super-resolution reference")
            visible: lumivo.compareMode !== 0
            VSeg {
                objectName: "display-compare-base"
                options: [{ id: "0", label: qsTr("Input original") }, { id: "1", label: qsTr("Before enhancement") }]
                current: lumivo.compareBase ? "1" : "0"
                onPicked: id => lumivo.compareBase = id === "1"
            }
        }
        VRow {
            label: qsTr("Hold V to see the original")
            hint: qsTr("Keys can be changed under Settings → Shortcuts")
            VSwitch {
                objectName: "display-hold-compare"
                checked: lumivo.preferences.holdCompare !== false
                onToggled: checked => lumivo.setPreference("holdCompare", checked)
            }
        }
        VRow {
            label: qsTr("Aspect ratio")
            hint: lumivo.aspectMode === 1 ? qsTr("Native = one output pixel per screen pixel") : lumivo.aspectMode === 2 ? qsTr("Fill the window and crop what overflows") : ""
            VSelect {
                objectName: "display-aspect"
                options: [{ id: "0", label: qsTr("Fit") }, { id: "1", label: qsTr("Native pixels") }, { id: "2", label: qsTr("Fill and crop") }, { id: "3", label: qsTr("Stretch to fill") }, { id: "4", label: "16:9" }, { id: "5", label: "4:3" }, { id: "6", label: "21:9" }, { id: "7", label: qsTr("Adaptive ultrawide") }]
                value: options[lumivo.aspectMode]?.label ?? options[0].label
                onPicked: id => lumivo.aspectMode = Number(id)
            }
        }
        VRow {
            visible: lumivo.aspectMode === 7
            label: qsTr("Center shape preservation")
            hint: qsTr("When the window is wider than the source, stretch the edges more than the center.")
            value: lumivo.adaptivePreservation + "%"
            VSlider {
                objectName: "adaptive-preservation"
                implicitWidth: 120
                valueFromModel: true
                resettable: true
                defaultValue: 87
                from: 0
                to: 100
                stepSize: 1
                value: lumivo.adaptivePreservation
                onMoved: value => lumivo.adaptivePreservation = Math.round(value)
            }
        }
        VRow {
            visible: lumivo.aspectMode === 7
            label: qsTr("Ultrawide zoom")
            value: lumivo.adaptiveZoom + "%"
            VSlider {
                objectName: "adaptive-zoom"
                implicitWidth: 120
                valueFromModel: true
                resettable: true
                defaultValue: 0
                from: 0
                to: 15
                stepSize: 1
                value: lumivo.adaptiveZoom
                onMoved: value => lumivo.adaptiveZoom = Math.round(value)
            }
        }
        VRow {
            label: qsTr("Display Output Scaling")
            hint: qsTr("High Quality default (Lanczos-2 AA) keeps fullscreen and scaled video crisp; switch to 'Fast' (bilinear) if GPU headroom is tight")
            hintBelow: true
            VSeg {
                objectName: "display-present-scaling"
                options: [{ id: "high", label: qsTr("High Quality (Default)") }, { id: "fast", label: qsTr("Fast (Lower GPU)") }]
                current: (lumivo.preferences.presentScaling || "high") === "fast" ? "fast" : "high"
                onPicked: id => lumivo.setPreference("presentScaling", id)
            }
        }
        VRow {
            label: qsTr("Zoom & Black-Bar Crop")
            hint: qsTr("Quickly crop capture overscan or cinema bars, or fine-tune zoom and pan below")
            hintBelow: true
            Flow {
                Layout.fillWidth: true
                spacing: 6
                VButton { text: qsTr("Reset"); ghost: true; onClicked: lumivo.applyQuickCropPreset("reset") }
                VButton { text: qsTr("Crop 2%"); ghost: true; onClicked: lumivo.applyQuickCropPreset("overscan2") }
                VButton { text: qsTr("Crop 5%"); ghost: true; onClicked: lumivo.applyQuickCropPreset("overscan5") }
                VButton { text: qsTr("16:9 Fill"); ghost: true; onClicked: lumivo.applyQuickCropPreset("fill16x9") }
                VButton { text: qsTr("21:9 Fill"); ghost: true; onClicked: lumivo.applyQuickCropPreset("fill21x9") }
            }
        }
        VRow {
            label: qsTr("Zoom Level")
            value: Math.round((lumivo.viewZoom || 1) * 100) + "%"
            VSlider {
                objectName: "display-view-zoom"
                implicitWidth: 120
                valueFromModel: true
                resettable: true
                defaultValue: 1.0
                from: 0.5; to: 3.0; stepSize: 0.01
                value: lumivo.viewZoom || 1.0
                onMoved: value => lumivo.viewZoom = value
            }
        }
        VRow {
            visible: Math.abs((lumivo.viewZoom || 1.0) - 1.0) > 0.005
            label: qsTr("Horizontal / Vertical Pan")
            value: Math.round((lumivo.viewPanX ?? 0.5) * 100) + "% / " + Math.round((lumivo.viewPanY ?? 0.5) * 100) + "%"
            RowLayout {
                spacing: 6
                VSlider {
                    objectName: "display-view-panx"
                    implicitWidth: 62
                    valueFromModel: true; resettable: true; defaultValue: 0.5
                    from: 0.0; to: 1.0; stepSize: 0.01
                    value: lumivo.viewPanX ?? 0.5
                    onMoved: value => lumivo.viewPanX = value
                }
                VSlider {
                    objectName: "display-view-pany"
                    implicitWidth: 62
                    valueFromModel: true; resettable: true; defaultValue: 0.5
                    from: 0.0; to: 1.0; stepSize: 0.01
                    value: lumivo.viewPanY ?? 0.5
                    onMoved: value => lumivo.viewPanY = value
                }
            }
        }
        VRow {
            label: qsTr("Force SDR preview")
            hint: qsTr("HDR sources are shown as SDR too; the same setting as the capture card's \"Show as SDR\"")
            VSwitch {
                objectName: "display-force-sdr"
                checked: lumivo.captureForceSdr
                onToggled: checked => lumivo.captureForceSdr = checked
            }
        }
        VRow {
            label: qsTr("HDR output format")
            hint: qsTr("HDR10 (recommended, works with all FG backends); High-precision float is for fine color grading without FG. Both require Windows HDR.")
            VSeg { objectName: "display-hdr-output"; options: [{id:"0",label:"HDR10"},{id:"1",label:qsTr("High-Precision Float")}]; current: String(lumivo.hdrOutputMode); onPicked: id => lumivo.hdrOutputMode = Number(id) }
        }
        VRow {
            label: qsTr("Auto-enable system HDR in fullscreen")
            hint: qsTr("Automatically enables Windows HDR when playing HDR sources (or with RTX Video HDR on) in fullscreen, and restores it upon exiting fullscreen")
            VSwitch {
                objectName: "display-auto-windows-hdr"
                checked: lumivo.preferences.autoWindowsHdr === true
                onToggled: checked => lumivo.setPreference("autoWindowsHdr", checked)
            }
        }
        // HLG auto-detect (off by default, issue #350).
        VRow {
            objectName: "display-iptv-hlg"
            label: qsTr("HLG Auto-Detect")
            hint: qsTr("Some 4K IPTV channels carry HLG without declaring it. \"On\" treats undeclared 10-bit+ streams as HLG (if an SDR source darkens, turn it off); \"Extended\" also accepts 8-bit carrier transcodes (the washed-out ones), though shadows may band slightly. Reopen the source after changing.")
            hintBelow: true
            VSeg {
                objectName: "iptv-hlg-mode"
                options: [{ id: "0", label: qsTr("Off", "off") },
                          { id: "1", label: qsTr("On", "on") },
                          { id: "2", label: qsTr("Extended") }]
                current: String(lumivo.iptvHlgMode)
                onPicked: id => lumivo.iptvHlgMode = Number(id)
            }
        }
        // Read-only: what the running source resolved to.
        VRow {
            objectName: "display-color-source"
            visible: lumivo.fileColorSource !== "unknown" && lumivo.fileColorSource !== ""
            label: qsTr("Current color detection source")
            hint: {
                var src = lumivo.fileColorSource
                return src === "vui" ? qsTr("Stream metadata (VUI), the most reliable source, no need to change the toggle")
                     : src === "iptv-hlg" ? qsTr("Unflagged; inferred as HLG per the toggle on this page")
                     : src === "manual" ? qsTr("Manual override")
                     : src === "sei" ? qsTr("SEI Signaled")
                     : qsTr("Unflagged; defaulted to SDR, if this is an IPTV HLG channel, turn on the switch above")
            }
            hintBelow: true
        }

                // HDR brightness curve: a static curve. Unlike a plain exposure the
                // highlights are protected by construction.
                VAccordion {
                    id: hdrCurveAccordion
                    objectName: "list-hdr-curve"
                    Layout.fillWidth: true
                    glyph: "sun"
                    hue: "#F5C84B"
                    title: qsTr("HDR brightness curve")
                    summary: lumivo.hdrCurve ? qsTr("On") : qsTr("Off")
                    on: lumivo.hdrCurve
                    onToggled: on => lumivo.hdrCurve = on
                    // Curve graph (custom): sampled by C++ with the same formula as the shader;
                    // the dashed line is the "no processing" reference, the orange line the current curve.

                        VAccordion {
                            id: hdrReadAccordion
                            objectName: "list-hdr-readgroup"
                            Layout.fillWidth: true
                            glyph: "activity"
                            hue: "#F5C84B"
                            Layout.topMargin: 8
                            enabledSwitch: false
                            open: true
                            title: qsTr("Curve, readings and guidance")
                            summary: qsTr("2 items")
                    // GPU sampling stats: at most 4 times a second while this card is visible and the output curve is active.
                    VRow {
                        hintBelow: true
                        objectName: "list-hdrcurve-live"
                        label: qsTr("Image sample statistics")
                        hint: !lumivo.hdrCurveCoverage.valid
                            ? qsTr("Expand this card during HDR playback to sample, up to 4 times per second")
                            : lumivo.hdrPeakWarning.capNits === 0
                                ? qsTr("No peak cap; no hard clipping. Highlight compression %1% · shadow lift %2%")
                                    .arg(Number(lumivo.hdrCurveCoverage.rollOff).toFixed(1))
                                    .arg(Number(lumivo.hdrCurveCoverage.lift).toFixed(1))
                            : lumivo.hdrCurveCoverage.aboveCeiling <= 0.0
                                ? qsTr("Cap %1 nit not reached (highlight compression %2% · shadow lift %3%)")
                                    .arg(lumivo.hdrPeakWarning.capNits)
                                    .arg(Number(lumivo.hdrCurveCoverage.rollOff).toFixed(1))
                                    .arg(Number(lumivo.hdrCurveCoverage.lift).toFixed(1))
                            : qsTr("At hard cap %1% · highlight compression %2% · shadow lift %3%")
                                .arg(Number(lumivo.hdrCurveCoverage.aboveCeiling).toFixed(1))
                                .arg(Number(lumivo.hdrCurveCoverage.rollOff).toFixed(1))
                                .arg(Number(lumivo.hdrCurveCoverage.lift).toFixed(1))
                        value: !lumivo.hdrCurveCoverage.valid ? qsTr("–")
                            : lumivo.hdrPeakWarning.capNits === 0 ? qsTr("No cap")
                            : lumivo.hdrCurveCoverage.aboveCeiling > 5 ? qsTr("High")
                            : lumivo.hdrCurveCoverage.aboveCeiling > 0 ? qsTr("Slight") : qsTr("Not reached")
                    }
                    // Highlight warning (custom): source peak vs the hard ceiling after the curve.
                    VRow {
                        objectName: "list-hdrcurve-peakwarning"
                        label: qsTr("Highlight guidance")
                        hint: !lumivo.hdrSourceInfo.valid ? qsTr("No luminance metadata in the source")
                            : !lumivo.hdrPeakWarning.valid ? qsTr("Curve is off")
                            : lumivo.hdrPeakWarning.capNits === 0 ? qsTr("No hard cap is set on the curve")
                            : qsTr("Declared source peak %1 nit, curve cap %2 nit: %3")
                                .arg(lumivo.hdrPeakWarning.sourcePeakNits)
                                .arg(lumivo.hdrPeakWarning.capNits)
                                .arg(lumivo.hdrPeakWarning.clipped
                                     ? qsTr("Brightness beyond the cap needs compression; use the sample reading to check hard clipping")
                                     : qsTr("The cap covers the declared source peak; check the sample reading for the processed image"))
                        value: !lumivo.hdrSourceInfo.valid || !lumivo.hdrPeakWarning.valid ? qsTr("–")
                            : lumivo.hdrPeakWarning.clipped ? qsTr("Compression needed") : qsTr("Within range")
                    }
                    Canvas {
                        id: hdrCurveCanvas
                        Layout.fillWidth: true
                        Layout.preferredHeight: 92
                        onWidthChanged: requestPaint()
                        Component.onCompleted: requestPaint()
                        Connections {
                            target: lumivo
                            function onSettingsChanged() { hdrCurveCanvas.requestPaint() }
                        }
                        onPaint: {
                            var ctx = getContext("2d");
                            var w = width, h = height;
                            ctx.clearRect(0, 0, w, h);
                            var g = lumivo.hdrCurveGraph;
                            if (!g || !g.inputs || g.inputs.length < 2) return;
                            var minN = g.minNits, maxN = g.maxNits;
                            function px(n) {
                                var v = Math.max(n, minN) / minN;
                                return Math.log(v) / Math.log(maxN / minN);
                            }
                            // Reference line: the curve coincides with it when no adjustment is on
                            ctx.strokeStyle = Theme.t3;
                            ctx.lineWidth = 1;
                            ctx.beginPath();
                            ctx.moveTo(0, h); ctx.lineTo(w, 0); ctx.stroke();
                            // Current curve
                            ctx.strokeStyle = g.enabled ? "#F5C84B" : Theme.t3;
                            ctx.lineWidth = 2;
                            ctx.beginPath();
                            for (var i = 0; i < g.inputs.length; ++i) {
                                var X = px(g.inputs[i]) * w;
                                var Y = h - px(g.outputs[i]) * h;
                                if (i === 0) ctx.moveTo(X, Y); else ctx.lineTo(X, Y);
                            }
                            ctx.stroke();
                        }
                    }
                    // One-click step from the source (custom): the source's own peak / average brightness
                    // decides step and strength; the interface only explains why and measures nothing.
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("Applies to HDR10 or scRGB output, including RTX Video HDR conversion. Dim images may not reach the highlight thresholds.")
                        wrapMode: Text.WordWrap
                        color: Theme.t3
                        font.family: Theme.fontUi; font.pixelSize: 11
                    }
                        }
                    VAccordion {
                        objectName: "list-hdr-pickgroup"
                        Layout.fillWidth: true
                        glyph: "wand"
                        hue: "#A78BFA"
                        Layout.topMargin: 8
                        enabledSwitch: false
                        open: true
                        title: qsTr("Quick presets")
                        summary: qsTr("4 items")
                    // Step mode (custom): whole presets / free combination. Both write the same curve,
                    // so switching affects only the interface, not the saved settings or the picture.
                    VRow {
                        hintBelow: true
                        label: qsTr("Select from source")
                        hint: {
                            if (!lumivo.hdrRecommendation.available)
                                return lumivo.sourceIsSdr
                                    ? qsTr("SDR sources have no HDR luminance metadata. Choose a preset manually; it applies to HDR output.")
                                    : qsTr("No luminance metadata (capture/stream); automatic selection is unavailable");
                            var r = lumivo.hdrRecommendation.reason;
                            var why = r === "dark-content" ? qsTr("Mostly dark with a few bright highlights")
                                : r === "bright-content" ? qsTr("Many strong highlights")
                                : r === "narrow-range" ? qsTr("Low mastering peak (older or converted title)")
                                : r === "beyond-display" ? qsTr("Content brightness far exceeds the display capability")
                                : r === "dark-and-bright" ? qsTr("Mostly dark with highlights beyond the display capability")
                                : qsTr("Balanced brightness");
                            var axes = lumivo.hdrPresetMode === "axes";
                            var pick = axes
                                ? (r === "dark-content" ? qsTr("Content: mostly dark")
                                    : r === "bright-content" ? qsTr("Content: strong highlights")
                                    : r === "beyond-display" ? qsTr("Content: strong highlights")
                                    : r === "dark-and-bright" ? qsTr("Content: dark and bright")
                                    : r === "narrow-range" ? qsTr("Content: flat older transfer")
                                    : qsTr("Content: standard"))
                                : (r === "dark-content" ? qsTr("Lift dark scenes")
                                    : r === "bright-content" ? qsTr("Highlight protection")
                                    : r === "beyond-display" ? qsTr("Highlight protection")
                                    : r === "dark-and-bright" ? qsTr("Shadows and highlights")
                                    : r === "narrow-range" ? qsTr("Punch") : qsTr("Standard"));
                            return why + qsTr(" → Suggested: ") + pick
                                + qsTr("(Source peak %1 nit, maximum frame average %2 nit)")
                                    .arg(lumivo.hdrRecommendation.cllNits)
                                    .arg(lumivo.hdrRecommendation.fallNits);
                        }
                        VButton {


                            objectName: "list-hdrcurve-auto"
                            text: qsTr("Recommend")
                            ghost: true
                            enabled: lumivo.hdrRecommendation.available
                            onClicked: lumivo.applyRecommendedHdrTuning()
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: true
                        text: qsTr("Both selection modes edit the same curve; switching changes only how it is shown")
                        wrapMode: Text.WordWrap
                        color: Theme.t3
                        font.family: Theme.fontUi; font.pixelSize: 11
                    }
                    Flow {
                        objectName: "list-hdrcurve-mode"
                        Layout.fillWidth: true
                        visible: true
                        Layout.preferredHeight: implicitHeight
                        spacing: 6
                        Repeater {
                            model: [{id:"legacy",label:qsTr("Full presets")}, {id:"axes",label:qsTr("Combine content and room")}]
                            delegate: VButton {
                                required property var modelData
                                text: modelData.label
                                ghost: true
                                primary: lumivo.hdrPresetMode === modelData.id
                                onClicked: lumivo.hdrPresetMode = modelData.id
                            }
                        }
                    }

                    // One-click presets: pick the one that matches the film.
                    Flow {
                        visible: lumivo.hdrPresetMode === "legacy"
                        Layout.fillWidth: true
                        Layout.preferredHeight: implicitHeight
                        spacing: 6
                        Repeater {
                            model: [{id:"standard",label:qsTr("Standard")},
                                    {id:"darkLift",label:qsTr("Lift dark scenes")},
                                    {id:"highlightGuard",label:qsTr("Highlight protection")},
                                    {id:"darkAndBright",label:qsTr("Shadows and highlights")},
                                    {id:"brightRoom",label:qsTr("Bright room")},
                                    {id:"darkRoom",label:qsTr("Dark room")},
                                    {id:"punch",label:qsTr("Punch")}]
                            delegate: VButton {
                                required property var modelData
                                text: modelData.label
                                ghost: true
                                // Both preset sets write the same curve, so both can match numerically (with no compensation the free combination equals a whole preset).
                                // Light only the current mode's row so it does not look as if both modes are active.
                                primary: lumivo.hdrAppliedFrom !== "axes" && lumivo.hdrTuningPreset === modelData.id
                                onClicked: { lumivo.hdrPresetMode = "legacy"; lumivo.applyHdrTuningPreset(modelData.id) }
                            }
                        }
                    }
                    Text {
                        visible: lumivo.hdrPresetMode === "legacy"
                        Layout.fillWidth: true
                        text: lumivo.hdrTuningPreset === "darkLift" ? qsTr("Lifts shadows and midtones while keeping the highlight peak.")
                            : lumivo.hdrTuningPreset === "highlightGuard" ? qsTr("Films with very bright highlights (snow, explosions, concerts): rolls off the top end and leaves the shadows alone.")
                            : lumivo.hdrTuningPreset === "darkAndBright" ? qsTr("For content with deep shadows and bright highlights.")
                            : lumivo.hdrTuningPreset === "brightRoom" ? qsTr("Raises overall brightness for a bright viewing environment.")
                            : lumivo.hdrTuningPreset === "darkRoom" ? qsTr("Softer viewing in a dark room while retaining shadow detail.")
                            : lumivo.hdrTuningPreset === "punch" ? qsTr("Adds contrast to flat or faded transfers.")
                            : lumivo.hdrTuningPreset === "standard" ? qsTr("Keeps the original curve and follows source HDR10 metadata.")
                            : qsTr("Custom: adjusted with the sliders below.")
                        wrapMode: Text.WordWrap
                        color: Theme.t3
                        font.family: Theme.fontUi; font.pixelSize: 11
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: lumivo.hdrPresetMode === "axes"
                        text: qsTr("Content: what kind of film is this?")
                        wrapMode: Text.WordWrap
                        color: Theme.t3
                        font.family: Theme.fontUi; font.pixelSize: 11
                    }
                    Flow {
                        objectName: "list-hdrcurve-content"
                        Layout.fillWidth: true
                        visible: lumivo.hdrPresetMode === "axes"
                        Layout.preferredHeight: implicitHeight
                        spacing: 6
                        Repeater {
                            model: [{id:"standard",label:qsTr("Standard")}, {id:"dark",label:qsTr("Mostly dark")}, {id:"highlight",label:qsTr("Strong highlights")}, {id:"darkAndBright",label:qsTr("Dark and bright")}, {id:"punch",label:qsTr("Flat older transfer")}]
                            delegate: VButton {
                                required property var modelData
                                text: modelData.label
                                ghost: true
                                // Light only the combination the curve actually equals: with a whole preset (or manual tweaks) none is lit,
    // matching how whole presets show "Custom".
    primary: lumivo.hdrAppliedFrom === "axes" && lumivo.hdrAxesMatch.content === modelData.id
                                onClicked: { lumivo.hdrPresetMode = "axes"; lumivo.applyHdrAxesPreset(modelData.id, lumivo.hdrAxes.environment !== "" ? lumivo.hdrAxes.environment : "compensate"); }
                            }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: lumivo.hdrPresetMode === "axes"
                        text: qsTr("Ambient compensation: add some in a bright room; use none in a dark room")
                        wrapMode: Text.WordWrap
                        color: Theme.t3
                        font.family: Theme.fontUi; font.pixelSize: 11
                    }
                    Flow {
                        objectName: "list-hdrcurve-environment"
                        Layout.fillWidth: true
                        visible: lumivo.hdrPresetMode === "axes"
                        Layout.preferredHeight: implicitHeight
                        spacing: 6
                        Repeater {
                            model: [{id:"compensate",label:qsTr("Bright-room compensation")}, {id:"plain",label:qsTr("No compensation")}]
                            delegate: VButton {
                                required property var modelData
                                text: modelData.label
                                ghost: true
                                primary: lumivo.hdrAppliedFrom === "axes" && lumivo.hdrAxesMatch.environment === modelData.id
                                onClicked: { lumivo.hdrPresetMode = "axes"; lumivo.applyHdrAxesPreset(lumivo.hdrAxesMatch.content !== "" ? lumivo.hdrAxesMatch.content : (lumivo.hdrAxes.content !== "" ? lumivo.hdrAxes.content : "standard"), modelData.id); }
                            }
                        }
                    }
                    // Active state (custom): in whole-preset mode, says which step is active; after manual tweaks
                    // (matching no whole preset) it says "Custom" so it does not look inactive.
                    Text {
                        Layout.fillWidth: true
                        visible: lumivo.hdrPresetMode !== "axes"
                        objectName: "list-hdrcurve-active-preset"
                        text: lumivo.hdrTuningPreset !== "custom"
                            ? qsTr("Active preset: %1").arg(
                                lumivo.hdrTuningPreset === "darkLift" ? qsTr("Lift dark scenes")
                                : lumivo.hdrTuningPreset === "highlightGuard" ? qsTr("Highlight protection")
                                : lumivo.hdrTuningPreset === "darkAndBright" ? qsTr("Shadows and highlights")
                                : lumivo.hdrTuningPreset === "brightRoom" ? qsTr("Bright room")
                                : lumivo.hdrTuningPreset === "darkRoom" ? qsTr("Dark room")
                                : lumivo.hdrTuningPreset === "punch" ? qsTr("Punch")
                                : qsTr("Standard"))
                            : qsTr("Active: custom adjustments (no matching preset)")
                        wrapMode: Text.WordWrap
                        color: Theme.t3
                        font.family: Theme.fontUi; font.pixelSize: 11
                    }
                    // Current combination (custom): in free-combination mode, names the two chosen items. After manual
                    // tweaks nothing matches, but the row stays so it does not look "inactive".
                    Text {
                        Layout.fillWidth: true
                        visible: lumivo.hdrPresetMode === "axes"
                        text: qsTr("Current combination: content %1 · environment %2").arg(
                                lumivo.hdrAxes.content === "dark" ? qsTr("Mostly dark")
                                : lumivo.hdrAxes.content === "highlight" ? qsTr("Strong highlights")
                                : lumivo.hdrAxes.content === "darkAndBright" ? qsTr("Dark and bright")
                                : lumivo.hdrAxes.content === "punch" ? qsTr("Flat older transfer")
                                : qsTr("Standard")).arg(
                                lumivo.hdrAxes.environment === "compensate" ? qsTr("Bright-room compensation")
                                : qsTr("No compensation"))
                        wrapMode: Text.WordWrap
                        color: Theme.t3
                        font.family: Theme.fontUi; font.pixelSize: 11
                    }
                    // Equivalence note (custom): both preset sets write the same curve; with no compensation the two-axis
                    // combination equals a whole preset exactly, so the equivalence is stated here rather than looking as if
                    // both modes were active. A manually tweaked curve matches no whole preset and the note disappears.
                    Text {
                        Layout.fillWidth: true
                        objectName: "list-hdrcurve-equivalent"
                        visible: lumivo.hdrPresetMode === "axes" && lumivo.hdrTuningPreset !== "custom"
                        text: qsTr("This curve also matches the full preset %1").arg(
                            lumivo.hdrTuningPreset === "darkLift" ? qsTr("Lift dark scenes")
                            : lumivo.hdrTuningPreset === "highlightGuard" ? qsTr("Highlight protection")
                            : lumivo.hdrTuningPreset === "darkAndBright" ? qsTr("Shadows and highlights")
                            : lumivo.hdrTuningPreset === "brightRoom" ? qsTr("Bright room")
                            : lumivo.hdrTuningPreset === "darkRoom" ? qsTr("Dark room")
                            : lumivo.hdrTuningPreset === "punch" ? qsTr("Punch")
                            : qsTr("Standard"))
                        wrapMode: Text.WordWrap
                        color: Theme.t3
                        font.family: Theme.fontUi; font.pixelSize: 11
                    }
                    }
                            VAccordion {
                                objectName: "list-hdr-basegroup"
                                Layout.fillWidth: true
                                glyph: "sliders"
                                hue: "#4F7BFF"
                                Layout.topMargin: 8
                                enabledSwitch: false
                                open: true
                                title: qsTr("Basic controls")
                                summary: qsTr("5 items")
                    VRow {
                        hintBelow: true
                        label: qsTr("Overall strength")
                        hint: qsTr("Adjustment amount; 0% disables the curve")
                        value: lumivo.hdrCurveStrength + "%"
                        VSlider {
                            objectName: "list-hdrcurve-strength"
                            implicitWidth: 120
                            valueFromModel: true
                            resettable: true; defaultValue: 100
                            from: 0; to: 200
                            value: lumivo.hdrCurveStrength
                            onMoved: value => lumivo.hdrCurveStrength = Math.round(value)
                        }
                    }

                    // Plain-language sliders (custom): technical parameters as three easy sliders,
                    // with the exact parameters still under "Advanced" below.
                    VRow {
                        hintBelow: true
                        label: qsTr("Shadow brightness")
                        hint: qsTr("Lift shadows")
                        // Steps are only shortcuts: the real value is shown too, so a touch never seems to jump.
                        value: (Number(lumivo.hdrCurveParams.shadowLiftEv100 ?? 0) / 100).toFixed(2) + " EV"
                        VSlider {
                            objectName: "list-hdrcurve-dial-lift"
                            implicitWidth: 120
                            valueFromModel: true
                            resettable: true; defaultValue: 0
                            from: 0; to: 10
                            value: lumivo.hdrDials.shadowLift
                            onMoved: value => lumivo.setHdrDial("shadowLift", Math.round(value))
                        }
                    }
                    VRow {
                        hintBelow: true
                        label: qsTr("Brightness balance")
                        hint: qsTr("Overall brightness")
                        value: (lumivo.hdrCurveParams.midGrayNits ?? "–") + " nit"
                        VSlider {
                            objectName: "list-hdrcurve-dial-brightness"
                            implicitWidth: 120
                            valueFromModel: true
                            resettable: true; defaultValue: 3
                            from: 0; to: 10
                            value: lumivo.hdrDials.brightness
                            onMoved: value => lumivo.setHdrDial("brightness", Math.round(value))
                        }
                    }
                    VRow {
                        hintBelow: true
                        label: qsTr("Highlight protection")
                        hint: qsTr("Protect highlights")
                        value: [qsTr("Off"),qsTr("Weak"),qsTr("Medium"),qsTr("Strong")][Math.max(0,Math.min(3,lumivo.hdrDials.highlight))]
                        VSlider {
                            objectName: "list-hdrcurve-dial-highlight"
                            implicitWidth: 120
                            valueFromModel: true
                            resettable: true; defaultValue: 0
                            from: 0; to: 3
                            value: lumivo.hdrDials.highlight
                            onMoved: value => lumivo.setHdrDial("highlight", Math.round(value))
                        }
                    }
                    VRow {
                        hintBelow: true
                        label: qsTr("Display peak")
                        hint: qsTr("Display peak in nits; 0 = automatic")
                        value: lumivo.hdrDisplayPeakNits > 0
                            ? (lumivo.hdrDisplayPeakNits + " nit") : qsTr("Auto")
                        VSlider {
                            objectName: "list-hdrcurve-displaypeak"
                            implicitWidth: 120
                            valueFromModel: true
                            resettable: true; defaultValue: 0
                            from: 0; to: 4000
                            value: lumivo.hdrDisplayPeakNits
                            onMoved: value => lumivo.hdrDisplayPeakNits = Math.round(value)
                        }
                    }

                                // The display's own report, kept at the card's foot like the author's section notes.
                                Text {
                                    Layout.fillWidth: true
                                    visible: lumivo.hdrDisplayInfo.valid
                                    text: qsTr("System report: peak %1, full frame %2, black %3 nit")
                                            .arg(lumivo.hdrDisplayInfo.peakNits)
                                            .arg(lumivo.hdrDisplayInfo.fullFrameNits)
                                            .arg(Number(lumivo.hdrDisplayInfo.minNits).toFixed(3))
                                        + " · " + qsTr("System values are not measurements; enter a peak manually if needed")
                                    wrapMode: Text.WordWrap
                                    color: Theme.t3
                                    font.family: Theme.fontUi; font.pixelSize: 11
                                }
                                Text {
                                    Layout.fillWidth: true
                                    visible: lumivo.hdrDisplayInfo.valid && !lumivo.hdrDisplayInfo.plausible
                                    text: qsTr("This figure is the display's ceiling declaration, not a measurement, so the curve is not scaled by it.")
                                    wrapMode: Text.WordWrap
                                    color: Theme.t3
                                    font.family: Theme.fontUi; font.pixelSize: 11
                                }
                            }

                    // The two dials. Both scale the baseline the sliders below
                    // edit, which is why moving either of them keeps the preset
                    // above selected instead of falling back to "Custom".
                    // Advanced technical parameters (custom): the exact values behind the three
                    // dials above. Collapsed by default so the panel stays readable.
                    // Advanced parameters (custom): the exact values behind the three dials above,
                    // in the author's own collapsible-group style (label + chevron, no switch).
                    VAccordion {
                        objectName: "list-hdr-advanced"
                        Layout.fillWidth: true
                        glyph: "settings"
                        hue: "#8A93A6"
                        Layout.topMargin: 8
                        enabledSwitch: false
                        open: false
                        title: qsTr("Advanced: precise parameters")
                        summary: qsTr("6 items")
                        Text {
                            Layout.fillWidth: true
                            text: qsTr("Exact values for the three basic controls: shadows, brightness balance and highlight protection. Overall strength and display peak are already direct controls.")
                            wrapMode: Text.WordWrap
                            color: Theme.t3
                            font.family: Theme.fontUi; font.pixelSize: 11
                        }
                                                    Repeater {
                                                        model: [{key:"shadowLiftEv100",label:qsTr("Shadow lift"),from:-200,to:200,def:0,hint:qsTr("Units of 0.01 EV: positive lifts shadows, negative darkens them")},
                                                                {key:"shadowRangeNits",label:qsTr("Lift range (nit)"),from:1,to:100,def:10,hint:qsTr("Only shadows below this level are lifted")},
                                                                {key:"midGrayNits",label:qsTr("Mid-gray (nit)"),from:100,to:500,def:203,hint:qsTr("203 = neutral; higher brightens the picture with the peak unchanged")},
                                                                {key:"highlightStartNits",label:qsTr("Highlight start (nit)"),from:0,to:2000,def:0,hint:qsTr("0 = no highlight roll-off")},
                                                                {key:"rollOffPercent",label:qsTr("Roll-off strength (%)"),from:10,to:200,def:100,hint:qsTr("Higher values give a gentler highlight transition")},
                                                                {key:"peakCapNits",label:qsTr("Peak cap (nit)"),from:0,to:4000,def:0,hint:qsTr("0 = no limit")}]
                                                        delegate: VRow {
                                                            hintBelow: true
                                                            required property var modelData
                                                            label: modelData.label
                                                            hint: modelData.hint || ""
                                                            value: String(lumivo.hdrCurveParams[modelData.key] ?? "–")
                                                            VSlider {
                                                                objectName: "list-hdrcurve-" + modelData.key
                                                                implicitWidth: 120
                                                                valueFromModel: true
                                                                resettable: true; defaultValue: modelData.def
                                                                from: modelData.from; to: modelData.to
                                                                value: lumivo.hdrCurveParams[modelData.key] ?? modelData.def
                                                                onMoved: value => lumivo.setHdrCurveParameter(modelData.key, Math.round(value))
                                                            }
                                                        }
                                                    }
                    }
                    VAccordion {
                        objectName: "list-hdr-memory-group"
                        Layout.fillWidth: true
                        glyph: "clock"
                        hue: "#4FD1A5"
                        Layout.topMargin: 8
                        enabledSwitch: false
                        open: false
                        title: qsTr("Memory and automation")
                        summary: qsTr("4 items")
                    // Memory and automation (custom)
                    // One configuration per display (custom): the curve is remembered per display identity,
                    // and switching devices (projector / TV) applies that device's settings automatically.
                    VRow {
                        hintBelow: true
                        label: qsTr("Remember per display")
                        hint: lumivo.hdrDisplayProfileCount > 0
                            ? qsTr("Curves saved for %1 displays; restored when switching displays")
                                .arg(lumivo.hdrDisplayProfileCount)
                            : qsTr("Curve edits are saved for this display and restored when you switch back")
                        value: lumivo.hdrDisplayProfileCount > 0 ? qsTr("Enabled") : qsTr("–")
                        VButton {
                            objectName: "list-hdrcurve-forget"
                            text: qsTr("Clear memory")
                            ghost: true
                            enabled: lumivo.hdrDisplayProfileCount > 0
                            onClicked: hdrForgetConfirm.ask(qsTr("Forget the curves of %1 displays?").arg(lumivo.hdrDisplayProfileCount),
                                qsTr("The remembered curve settings are deleted. This cannot be undone."), qsTr("Clear"), () => lumivo.forgetHdrDisplayProfiles())
                        }
                    }
                    VRow {
                        hintBelow: true
                        label: qsTr("Remember each film")
                        hint: lumivo.hdrTitleCount > 0
                            ? qsTr("Curves saved for %1 films; restored on next playback").arg(lumivo.hdrTitleCount)
                            : qsTr("Curve edits are saved for the film and restored next time")
                        value: lumivo.hdrTitleMemory ? qsTr("On") : qsTr("Off")
                        VSwitch {
                            objectName: "list-hdrcurve-titlememory"
                            checked: lumivo.hdrTitleMemory
                            onToggled: checked => lumivo.hdrTitleMemory = checked
                        }
                    }
                    VRow {
                        hintBelow: true
                        label: qsTr("Auto-select on playback")
                        hint: qsTr("Select once when a film opens; remembered film settings take priority")
                        value: lumivo.hdrAutoRecommend ? qsTr("On") : qsTr("Off")
                        VSwitch {
                            objectName: "list-hdrcurve-autorecommend"
                            checked: lumivo.hdrAutoRecommend
                            onToggled: checked => lumivo.hdrAutoRecommend = checked
                        }
                    }
                    VRow {
                        hintBelow: true
                        label: qsTr("Clear film memory")
                        hint: qsTr("Clear film memory; keep display memory")
                        VButton {
                            objectName: "list-hdrcurve-forget-titles"
                            text: qsTr("Clear")
                            ghost: true
                            enabled: lumivo.hdrTitleCount > 0
                            onClicked: hdrForgetConfirm.ask(qsTr("Forget the curves of %1 titles?").arg(lumivo.hdrTitleCount),
                                qsTr("The remembered curve settings are deleted. This cannot be undone."), qsTr("Clear"), () => lumivo.forgetHdrTitles())
                        }
                    }
                    // The hidden holder keeps the box out of this layout until it
                    // is reparented over the whole window.
                    Item {
                        visible: false
                        VConfirm {
                            id: hdrForgetConfirm
                            objectName: "hdr-forget-confirm"
                            parent: displayCol.Window.window ? displayCol.Window.window.contentItem : null
                            glyph: "trash"
                        }
                    }
                    }
                }

                // Dolby Vision: its own card, kept out of the basic HDR curve settings.
                VAccordion {
                    objectName: "list-hdr-dovi"
                    Layout.fillWidth: true
                    Layout.topMargin: 12
                    glyph: "sun"
                    hue: "#A88BF0"
                    enabledSwitch: false
                    title: qsTr("Dolby Vision / HDR10+ settings")
                    summary: {
                        const d = lumivo.hdrSourceInfo;
                        // The follow switch below serves HDR10+ as well, so a
                        // Dolby-only summary said "no Dolby Vision source" on a
                        // stream that does have dynamic metadata.
                        if(d && d.hdr10Plus) return qsTr("HDR10+ source (per-frame following available)");
                        if(!d || !d.doviProfile) return qsTr("No source with dynamic metadata detected");
                        const kind = d.doviProfile === 5 ? qsTr("Single layer")
                            : d.doviProfile === 7 ? qsTr("Dual layer")
                            : d.doviProfile === 8 ? qsTr("Compatible layer") : qsTr("Other");
                        const peak = d.doviMaxNits > 0
                            ? qsTr(" · peak %1 nit").arg(d.doviMaxNits) : "";
                        return qsTr("Profile %1\uff08%2\uff09%3").arg(d.doviProfile).arg(kind).arg(peak); // full-width parentheses
                    }
                    VRow {
                        hintBelow: true
                        label: qsTr("Recommendation for this source")
                        hint: {
                            if (!(lumivo.hdrSourceInfo && lumivo.hdrSourceInfo.doviProfile > 0))
                                return qsTr("this source is not Dolby Vision; use the recommendation button under the curve settings");
                            if (!lumivo.hdrRecommendation.available) {
                                // Profile 5 keeps its brightness inside the RPU, so the
                                // HDR10 static-metadata recommendation cannot run even
                                // though the follow switch still works. Say which case
                                // this is instead of implying the source has no data.
                                const prof = lumivo.hdrSourceInfo
                                    ? lumivo.hdrSourceInfo.doviProfile : 0;
                                if (lumivo.sourceIsSdr)
                                    return qsTr("SDR sources carry no HDR brightness metadata; pick a preset manually");
                                if (prof === 5)
                                    return qsTr("Profile 5 brightness is in the RPU, not HDR10 metadata; automatic preset recommendations are unavailable. Dynamic metadata following below still works");
                                return qsTr("no brightness metadata in this source; cannot pick automatically");
                            }
                            var r = lumivo.hdrRecommendation.reason;
                            var why = r === "dark-content" ? qsTr("the film is mostly dark")
                                : r === "bright-content" ? qsTr("Many strong highlights")
                                : r === "narrow-range" ? qsTr("low mastering peak (older transfer)")
                                : r === "beyond-display" ? qsTr("Source brightness exceeds display capability")
                                : r === "dark-and-bright" ? qsTr("dim, and brighter than the screen can show")
                                : qsTr("Balanced brightness");
                            var pick = r === "dark-content" ? qsTr("Lift dark scenes")
                                : r === "bright-content" ? qsTr("Highlight protection")
                                : r === "beyond-display" ? qsTr("Highlight protection")
                                : r === "dark-and-bright" ? qsTr("Shadows and highlights")
                                : r === "narrow-range" ? qsTr("Punch") : qsTr("Standard");
                            return why + qsTr(" → Suggested: ") + pick
                                + qsTr("(source peak %1 nit)").arg(lumivo.hdrRecommendation.cllNits);
                        }
                        VButton {
                            objectName: "list-hdr-dovi-recommend"
                            text: qsTr("Apply recommendation")
                            ghost: true
                            enabled: lumivo.hdrRecommendation.available
                                && lumivo.hdrSourceInfo
                                && lumivo.hdrSourceInfo.doviProfile > 0
                            onClicked: lumivo.applyRecommendedHdrTuning()
                        }
                    }
                    VRow {
                        hintBelow: true
                        // The follow only moves where the curve's roll-off starts,
                        // so with the curve off there is nothing for it to move.
                        enabled: lumivo.hdrCurve
                        opacity: enabled ? 1 : 0.5
                        label: qsTr("Follow dynamic metadata")
                        hint: lumivo.hdrCurve
                            ? qsTr("Dolby Vision L1 and HDR10+ scene metadata both use this path: highlights follow each frame's brightness; shadows and midtones retain your settings")
                            : qsTr("Turn the HDR curve on first; without it there is no roll-off to move")
                        value: lumivo.doviFollow ? qsTr("On") : qsTr("Off")
                        VSwitch {
                            objectName: "list-hdr-dovi-follow"
                            checked: lumivo.doviFollow
                            onToggled: checked => lumivo.doviFollow = checked
                        }
                    }
                    VRow {
                        hintBelow: true
                        visible: lumivo.doviFollow
                        enabled: lumivo.hdrCurve
                        opacity: enabled ? 1 : 0.5
                        label: qsTr("Use average brightness")
                        hint: qsTr("When on, the highlight start also considers each frame’s average brightness: dark films compress earlier, bright ones keep more highlights. Off uses the peak only.")
                        VSwitch {
                            objectName: "list-hdr-dovi-follow-average"
                            checked: lumivo.doviFollowAverage
                            onToggled: checked => lumivo.doviFollowAverage = checked
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: lumivo.doviFollow && !lumivo.hdrCurve
                        text: qsTr("The curve is off, so following does not change the picture yet.")
                        wrapMode: Text.WordWrap
                        color: Theme.t3
                        font.family: Theme.fontUi; font.pixelSize: 11
                    }
                    VRow {
                        hintBelow: true
                        label: qsTr("Merge enhancement layer (experimental)")
                        hint: qsTr("Experimental: applies to Profile 7 dual-layer sources only, and most frames fall back to the base layer because the enhancement layer fails to decode. Turning it off forces base-layer-only playback (applies after reopening the file).")
                        value: {
                            const d = lumivo.hdrSourceInfo;
                            if(!d || !d.doviEnhancement) return qsTr("No enhancement layer");
                            return lumivo.doviP7Compose ? qsTr("On") : qsTr("Off");
                        }
                        VSwitch {
                            objectName: "list-hdr-dovi-p7"
                            checked: lumivo.doviP7Compose
                            onToggled: checked => lumivo.doviP7Compose = checked
                        }
                    }
                }
                }
    VGroup {
        VRow {
            label: qsTr("Submit rate")
            value: lumivo.submitFpsKnown ? lumivo.submitFps.toFixed(2) : qsTr("Not measured")
        }
        VRow {
            label: qsTr("True display rate")
            hint: lumivo.scanoutFpsHint
            value: lumivo.scanoutFpsKnown ? lumivo.scanoutFps.toFixed(2) : "–"
        }
        VRow {
            label: qsTr("1% low")
            hint: lumivo.scanoutLowFpsHint
            value: lumivo.scanoutLowFpsKnown ? lumivo.scanoutLowFps.toFixed(2) : "–"
        }
        VRow {
            visible: lumivo.scanoutStatsActive
            label: qsTr("Scanout drops / repeats")
            value: lumivo.scanoutDrops >= 0 && lumivo.scanoutRepeats >= 0
                ? qsTr("Dropped %1 · Repeated %2").arg(Math.round(lumivo.scanoutDrops)).arg(Math.round(lumivo.scanoutRepeats))
                : qsTr("Not measured")
        }
        VRow {
            label: qsTr("Late P95")
            // Both start at 0 with no flag of their own: without measured
            // submissions "0.00 ms" read as a perfect result.
            value: lumivo.submitFpsKnown ? lumivo.lateP95Ms.toFixed(2) + " ms" : qsTr("Not measured")
        }
        VRow {
            label: qsTr("Scheduling wait P95")
            value: lumivo.submitFpsKnown ? lumivo.scheduleP95Ms.toFixed(2) + " ms" : qsTr("Not measured")
        }
    }
}
