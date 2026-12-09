    // ---- export: closes playback at start, VBR 8 Mbps default, ETA holds while paused ----
    function uitestFind(item, name) {
        if (!item) return null
        if (item.objectName === name) return item
        const kids = item.children || []
        for (let k = 0; k < kids.length; ++k) { const f = uitestFind(kids[k], name); if (f) return f }
        return null
    }
    Connections { target: lumivo; function onNotice(text, isError) { lumivo.logUi("uitest-notice", (isError ? "ERR " : "") + text) } }
    Timer { interval: 150; running: true; repeat: true; onTriggered: lumivo.logUi("uitest-tick", "") }
    Timer {
        interval: 1000; running: true; repeat: true
        property int ticks: 0
        property string failure: ""
        property real etaPaused: 0
        function fail(why) { if (!failure) failure = why }
        function eta() { const n = uitestFind(root.contentItem, "export-eta"); return n ? n.text : "(none)" }
        onTriggered: {
            ++ticks
            if (ticks === 2) {
                lumivo.logUi("uitest", "UITEST_NOTE default rate=" + lumivo.exportRateControl + " bitrate=" + lumivo.exportBitrateMbps)
                if (lumivo.exportRateControl !== 1 || lumivo.exportBitrateMbps !== 8) fail("default not VBR 8")
                lumivo.openUrl("@VIDEO@")
            }
            if (ticks === 5) {
                root.goPage("exp")

                lumivo.addExportFiles(["@VIDEO@"])
            }
            if (ticks === 8) { lumivo.logUi("uitest", "UITEST_NOTE before start hasSource=" + lumivo.hasSource + " ready=" + lumivo.exportReadyCount + " target=" + lumivo.exportTarget + " items=" + JSON.stringify(lumivo.exportItems.map(i => i.state + ":" + i.note))); lumivo.startExport() }
            if (ticks === 10) {
                lumivo.logUi("uitest", "UITEST_NOTE after start hasSource=" + lumivo.hasSource + " running=" + lumivo.exportRunning)
                if (lumivo.hasSource) fail("playback still open after export start")
            }
            if (ticks === 16) { lumivo.logUi("uitest", "UITEST_NOTE running eta=" + lumivo.exportEtaSeconds.toFixed(1) + " text=" + eta()); lumivo.pauseExport(true) }
            if (ticks === 18) { etaPaused = lumivo.exportEtaSeconds; lumivo.logUi("uitest", "UITEST_NOTE paused eta=" + etaPaused.toFixed(1) + " text=" + eta()); lumivo.logUi("uitest", "UITEST_SHOT paused") }
            if (ticks === 24) {
                const later = lumivo.exportEtaSeconds
                lumivo.logUi("uitest", "UITEST_NOTE paused 6s later eta=" + later.toFixed(1) + " paused=" + lumivo.exportPaused)
                if (Math.abs(later - etaPaused) > 1.0) fail("eta moved while paused " + etaPaused.toFixed(1) + " -> " + later.toFixed(1))
                // Chinese "paused" status text (escaped).
                if (eta().indexOf("\u5df2\u6682\u505c") < 0) fail("paused text missing: " + eta())
                lumivo.pauseExport(false)
            }
            if (ticks === 28) { lumivo.logUi("uitest", "UITEST_NOTE resumed eta=" + lumivo.exportEtaSeconds.toFixed(1) + " text=" + eta()); lumivo.cancelExport() }
            if (ticks === 32) { lumivo.logUi("uitest", failure ? "UITEST_FAIL " + failure : "UITEST_DONE"); running = false }
        }
    }
