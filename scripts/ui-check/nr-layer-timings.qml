
    // ---- pro list stage timings show every NR layer when two or more run ----
    Timer { interval: 150; running: true; repeat: true; onTriggered: lumivo.logUi("uitest-tick", "") }
    Timer {
        interval: 1000; running: true; repeat: true
        property int ticks: 0
        onTriggered: {
            ++ticks
            if (ticks === 2) { lumivo.openUrl("@VIDEO@"); lumivo.nrEnabled = true }
            if (ticks === 8) lumivo.logUi("uitest", "UITEST_NOTE one layer: " + lumivo.stageTimings.map(r => r.label + "=" + r.ms.toFixed(2)).join(", "))
            if (ticks === 9) { const i = lumivo.addEffect("nr"); lumivo.setEffectEnabled(i, true); lumivo.logUi("uitest", "UITEST_NOTE addEffect nr -> " + i + " enabled=" + lumivo.nrLayers.map(l => l.enabled).join(",")) }
            if (ticks === 16) {
                const rows = lumivo.stageTimings
                lumivo.logUi("uitest", "UITEST_NOTE two layers: " + rows.map(r => r.label + "=" + r.ms.toFixed(2)).join(", "))
                root.goPage("pro")
            }
            if (ticks === 18) lumivo.logUi("uitest", "UITEST_SHOT pro")
            if (ticks === 19) {
                const labels = lumivo.stageTimings.map(r => r.label)
                // Chinese "NR layer 1" / "NR layer 2" labels (escaped).
                const ok = labels.indexOf("NR \u7b2c1\u5c42") >= 0 && labels.indexOf("NR \u7b2c2\u5c42") >= 0
                lumivo.logUi("uitest", ok ? "UITEST_DONE" : "UITEST_FAIL " + labels.join(","))
                running = false
            }
        }
    }
