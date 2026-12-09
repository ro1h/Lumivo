import QtQuick
import QtTest
import Lumivo

// Performance diagnostics dialog against a scripted lumivo.perfDiagnostics: start, recording,
// result with three findings, dismiss. Screenshots go to the working folder.
Item {
    id: root
    width: 720; height: 640
    QtObject {
        id: lumivo
        property var perfDiagnostics: QtObject {
            property string state: "idle"
            property int elapsedSeconds: 0
            property int durationSeconds: 0
            property int marks: 0
            property string message: ""
            property var findings: []
            property var scanoutSummary: ({})
            property string headline: ""
            property string folder: ""
            property string zipPath: ""
            property string outputRoot: "C:\\Users\\%USERNAME%\\Videos\\Lumivo\\Diagnostics"
            property bool analyzerAvailable: true
            property int startedMinutes: 0
            property int markCalls: 0
            property bool dismissed: false
            function start(minutes) { startedMinutes = minutes; state = "recording"; durationSeconds = minutes * 60; return true }
            function stop() { state = "analyzing" }
            function mark() { ++markCalls; ++marks }
            function openReport() { }
            function openFolder() { }
            function copyPath() { }
            function dismiss() { dismissed = true; state = "idle"; scanoutSummary = ({}) }
        }
        function logUi(category, text) { }
    }
    PerfDiagnosticsDialog { id: dialog }

    function byText(item, text) {
        if (!item) return null
        if (item.text === text && item.visible) return item
        for (const child of item.children || []) {
            const found = byText(child, text)
            if (found) return found
        }
        return null
    }
    function byObjectName(item, name) {
        if (!item) return null
        if (item.objectName === name) return item
        for (const child of item.children || []) {
            const found = byObjectName(child, name)
            if (found) return found
        }
        return null
    }
    function save(name) {
        // Long wrapped lines must not widen the dialog in any state.
        testCase.verify(Math.abs(dialog.contentItem.width - dialog.availableWidth) < 0.5 && dialog.width >= 400,
                        name + ": dialog " + dialog.width + ", content " + dialog.contentItem.width + " of " + dialog.availableWidth)
        const image = testCase.grabImage(dialog.contentItem)
        image.save("perf-diagnostics-" + name + ".png")
    }

    TestCase {
        id: testCase
        name: "PerfDiagnostics"
        when: windowShown
        function test_flow() {
            const d = lumivo.perfDiagnostics
            dialog.open()
            tryCompare(dialog, "opened", true)
            wait(300)
            const start = root.byText(dialog.contentItem, "Start diagnostics")
            verify(start !== null, "start button")
            verify(root.byText(dialog.contentItem, "5 min") !== null, "duration choices")
            root.save("idle")
            mouseClick(start, start.width / 2, start.height / 2)
            compare(d.startedMinutes, 5)
            tryCompare(dialog, "opened", false)

            d.elapsedSeconds = 65
            dialog.open()
            tryCompare(dialog, "opened", true)
            wait(300)
            verify(root.byText(dialog.contentItem, "Recording 01:05 / 05:00") !== null, "recording clock")
            const mark = root.byText(dialog.contentItem, "Mark")
            verify(mark !== null)
            mouseClick(mark, mark.width / 2, mark.height / 2)
            compare(d.markCalls, 1)
            root.save("recording")

            d.state = "done"
            d.headline = "Average 59.8 fps · slowest 1% average 57.1 fps · 3 stutters"
            d.zipPath = "C:\\Users\\%USERNAME%\\Videos\\Lumivo\\Diagnostics\\Lumivo-Diagnostics_2026-11-27_1530.zip"
            d.findings = [
                { id: "R1", severity: "high", title: "NVIDIA Smooth Motion is acting on Lumivo", advice: "In NVIDIA App, turn Smooth Motion off for Lumivo.", evidence: "NvPresent64.dll loaded" },
                { id: "R9", severity: "medium", title: "Frame generation exceeds the GPU budget", advice: "Lower the frame generation tier.", evidence: "Frame generation pairs rejected 126/771" },
                { id: "R14", severity: "info", title: "The picture is composed by the system (windowed)", advice: "Fullscreen saves about one frame of display latency.", evidence: "" }
            ]
            wait(300)
            verify(root.byText(dialog.contentItem, "Open report") !== null, "open report")
            verify(root.byText(dialog.contentItem, "Frame generation exceeds the GPU budget") !== null, "finding shown")
            const scanoutCard = root.byObjectName(dialog.contentItem, "perf-diagnostics-scanout-card")
            verify(scanoutCard !== null, "scanout card item exists")
            compare(scanoutCard.visible, false, "scanout card hidden when scanoutSummary is empty")
            root.save("done")
            const done = root.byText(dialog.contentItem, "Done")
            mouseClick(done, done.width / 2, done.height / 2)
            verify(d.dismissed)
            tryCompare(dialog, "opened", false)
        }

        function test_scanout_states() {
            const d = lumivo.perfDiagnostics
            d.state = "done"
            d.message = ""
            d.headline = "Average 60.0 fps · slowest 1% average 59.8 fps · 0 stutters"
            d.zipPath = "C:\\Users\\%USERNAME%\\Videos\\Lumivo\\Diagnostics\\Lumivo-Diagnostics_2026-12-04_1800.zip"
            d.findings = []
            d.scanoutSummary = { hasData: false, supported: false, verdict: "unsupported" }

            dialog.open()
            tryCompare(dialog, "opened", true)
            wait(200)
            const card = root.byObjectName(dialog.contentItem, "perf-diagnostics-scanout-card")
            const detailText = root.byObjectName(dialog.contentItem, "perf-diagnostics-scanout-detail")
            verify(card !== null, "scanout card exists")
            verify(detailText !== null, "scanout detail text exists")
            compare(card.visible, false, "scanout card hidden when hasData is false")
            verify(Math.abs(dialog.contentItem.width - dialog.availableWidth) < 0.5, "width contract when hidden")

            // Pass state (60 Hz fixed refresh with DisplayLockedPacing active)
            d.scanoutSummary = {
                hasData: true,
                supported: true,
                verdict: "pass",
                verdictText: "Pass · No drops",
                metricsText: "Display 60.0 fps · 1% low 60.0 · Drops 0 · Repeats 0",
                detail: "60 Hz fixed refresh · Display lock active",
                fps: 60.0,
                low1Fps: 60.0,
                drops: 0,
                repeats: 0,
                multiRepeats: 0,
                refreshHz: 60.0,
                displayLockActive: true,
                composed: false
            }
            wait(200)
            compare(card.visible, true, "scanout card visible on pass")
            compare(detailText.visible, true, "scanout detail visible on pass")
            verify(root.byText(dialog.contentItem, "True Display Scanout") !== null, "scanout title shown")
            verify(root.byText(dialog.contentItem, "Pass · No drops") !== null, "pass badge shown")
            verify(root.byText(dialog.contentItem, "Display 60.0 fps · 1% low 60.0 · Drops 0 · Repeats 0") !== null, "pass metrics shown")
            verify(root.byText(dialog.contentItem, "60 Hz fixed refresh · Display lock active") !== null, "pass detail shown")
            verify(dialog.height <= root.height, "dialog fits test window height on pass: " + dialog.height)
            root.save("scanout-pass")

            // Fail state alongside three findings (R21, R22, R14)
            d.findings = [
                {
                    id: "R21",
                    severity: "high",
                    title: "True display scanout dropped frames (104 steady, ~104.0/min)",
                    advice: "Windowed system composition easily overwrites generated frames; switch to fullscreen playback, keep Sync set to Auto, and avoid extra overlays.",
                    evidence: "Steady drops 104 · Repeats 104"
                },
                {
                    id: "R22",
                    severity: "high",
                    title: "True display 1% low is low (median 30.0 fps, target 55 fps)",
                    advice: "Submit-side 1% low looks high (59.5 fps), yet the screen still had noticeable long intervals; switch to fullscreen, confirm Sync is “Auto”, and reduce GPU load.",
                    evidence: "True display 1% low 30.0 fps"
                },
                {
                    id: "R14",
                    severity: "info",
                    title: "The picture is composed by the system (windowed)",
                    advice: "Fullscreen saves about one frame of display latency.",
                    evidence: ""
                }
            ]
            d.scanoutSummary = {
                hasData: true,
                supported: true,
                verdict: "fail",
                verdictText: "Scanout drops detected",
                metricsText: "Display 58.2 fps · 1% low 30.0 · Drops 104 · Repeats 104",
                detail: "System composition detected · Fullscreen avoids dropped frames",
                fps: 58.2,
                low1Fps: 30.0,
                drops: 104,
                repeats: 104,
                multiRepeats: 2,
                refreshHz: 60.0,
                displayLockActive: false,
                composed: true
            }
            wait(200)
            compare(card.visible, true, "scanout card visible on fail")
            compare(detailText.visible, true, "scanout detail visible on fail")
            verify(root.byText(dialog.contentItem, "Scanout drops detected") !== null, "fail badge shown")
            verify(root.byText(dialog.contentItem, "Display 58.2 fps · 1% low 30.0 · Drops 104 · Repeats 104") !== null, "fail metrics shown")
            verify(root.byText(dialog.contentItem, "System composition detected · Fullscreen avoids dropped frames") !== null, "fail detail shown")
            verify(dialog.height <= root.height, "dialog fits test window height on fail: " + dialog.height)
            root.save("scanout-fail")

            // Unsupported state (tearing mode)
            d.findings = []
            d.scanoutSummary = {
                hasData: true,
                supported: false,
                verdict: "unsupported",
                verdictText: "Not measured",
                metricsText: "",
                detail: "True display scanout cannot be measured in Allow tearing mode",
                fps: -1,
                low1Fps: -1,
                drops: 0,
                repeats: 0,
                multiRepeats: 0,
                refreshHz: 60.0,
                displayLockActive: false,
                composed: false
            }
            wait(200)
            compare(card.visible, true, "scanout card visible on unsupported")
            compare(detailText.visible, false, "secondary detail hidden when unsupported")
            verify(root.byText(dialog.contentItem, "Not measured") !== null, "unsupported badge shown")
            verify(root.byText(dialog.contentItem, "True display scanout cannot be measured in Allow tearing mode") !== null, "unsupported reason shown")
            verify(dialog.height <= root.height, "dialog fits test window height on unsupported: " + dialog.height)
            root.save("scanout-unsupported")

            dialog.close()
            tryCompare(dialog, "opened", false)
        }
    }
}
