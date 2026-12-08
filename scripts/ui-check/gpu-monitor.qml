    // ---- GPU usage orb measures one adapter, chosen in settings (default: high-performance) ----
    Timer { interval: 150; running: true; repeat: true; onTriggered: lumivo.logUi("uitest-tick", "") }
    Timer {
        interval: 1000; running: true; repeat: true
        property int ticks: 0
        property var choices: []
        onTriggered: {
            ++ticks
            if (ticks === 1) {
                choices = lumivo.gpuMonitorChoices
                lumivo.logUi("uitest", "UITEST_NOTE choices " + choices.map(c => (c.id || "auto") + "=" + c.label).join(" | ") + " monitor=" + lumivo.gpuMonitorName)
                lumivo.openUrl("@VIDEO@")
            }
            if (ticks >= 5 && ticks <= 9) lumivo.logUi("uitest", "UITEST_NOTE auto gpu=" + lumivo.gpuUtilization.toFixed(1) + " known=" + lumivo.gpuUtilizationKnown)
            if (ticks === 10) {
                const other = choices.length > 2 ? choices[2].id : (choices.length > 1 ? choices[1].id : "")
                lumivo.logUi("uitest", "UITEST_NOTE switch to " + other + " ok=" + lumivo.setPreference("monitorGpu", other) + " monitor=" + lumivo.gpuMonitorName)
            }
            if (ticks >= 13 && ticks <= 16) lumivo.logUi("uitest", "UITEST_NOTE chosen gpu=" + lumivo.gpuUtilization.toFixed(1))
            if (ticks === 17) {
                const bad = lumivo.setPreference("monitorGpu", "dead:beef:00000000")
                lumivo.setPreference("monitorGpu", "")
                root.goPage("set")
                lumivo.logUi("uitest", "UITEST_NOTE unknown id accepted=" + bad + " back to auto monitor=" + lumivo.gpuMonitorName)
            }
            if (ticks === 19) lumivo.logUi("uitest", "UITEST_SHOT settings")
            if (ticks === 20) { lumivo.logUi("uitest", "UITEST_DONE"); running = false }
        }
    }
