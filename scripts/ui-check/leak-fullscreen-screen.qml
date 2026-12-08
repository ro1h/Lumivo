
    // ---- VRAM-leak run: capture with NR, then fullscreen for a while (field log: +3 GB/min) ----
    Timer { interval: 150; running: true; repeat: true; onTriggered: lumivo.logUi("uitest-tick", "") }
    Timer {
        interval: 1000; running: true; repeat: true
        property int ticks: 0
        onTriggered: {
            ++ticks
            if (ticks === 2) lumivo.openScreenCaptureDialog()
            if (ticks === 5) {
                lumivo.refreshCaptureTargets()
                const t = lumivo.screenTargets
                lumivo.logUi("uitest", "UITEST_NOTE targets=" + JSON.stringify(t).slice(0, 300))
                if (t.length) lumivo.screenTargetId = t[0].id
                lumivo.nrEnabled = true
                lumivo.logUi("uitest", "UITEST_NOTE screen=" + lumivo.startScreenCapture())
                dialogs.close()
            }
            if (ticks === 40) { lumivo.logUi("uitest", "UITEST_NOTE windowed phase done"); root.toggleFullscreen() }
            if (ticks === @END@) { root.toggleFullscreen(); lumivo.logUi("uitest", "UITEST_DONE"); running = false }
        }
    }
