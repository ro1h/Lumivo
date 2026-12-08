    // ---- export continues after a GPU reset (field report 2026-10-02: 8K NR export lost to a TDR) ----
    // Run with LUMIVO_TEST_EXPORT_REMOVE_DEVICE_AT=<frame> so the first worker loses its D3D12 device.
    Connections { target: lumivo; function onNotice(text, isError) { lumivo.logUi("uitest-notice", (isError ? "ERR " : "") + text) } }
    Timer { interval: 150; running: true; repeat: true; onTriggered: lumivo.logUi("uitest-tick", "") }
    Timer {
        interval: 1000; running: true; repeat: true
        property int ticks: 0
        property int finishedAt: 0
        onTriggered: {
            ++ticks
            if (ticks === 2) { lumivo.openUrl("@VIDEO@") }
            if (ticks === 4) { root.goPage("pro"); if (@NR@) { if (lumivo.nrLayers.length === 0) lumivo.addEffect("nr"); lumivo.setAllNrEnabled(true) } }
            if (ticks === 6) { root.goPage("exp"); lumivo.addExportFiles(["@VIDEO@"]) }
            if (ticks === 8) { lumivo.logUi("uitest", "UITEST_NOTE start target=" + lumivo.exportTarget); lumivo.startExport() }
            if (ticks > 8 && ticks % 2 === 0)
                lumivo.logUi("uitest", "UITEST_NOTE running=" + lumivo.exportRunning + " progress=" + lumivo.exportProgress.toFixed(3) + " status=" + lumivo.exportStatus)
            if (ticks > 12 && !lumivo.exportRunning && !finishedAt) {
                finishedAt = ticks
                lumivo.logUi("uitest", "UITEST_NOTE finished status=" + lumivo.exportStatus + " items=" + JSON.stringify(lumivo.exportItems.map(i => i.state + ":" + i.note)))
            }
            if (finishedAt && ticks === finishedAt + 2) { lumivo.logUi("uitest", "UITEST_DONE"); running = false }
            if (ticks === 250) { lumivo.logUi("uitest", "UITEST_FAIL export did not finish"); running = false }
        }
    }
