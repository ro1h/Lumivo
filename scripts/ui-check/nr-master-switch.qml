    // ---- list-mode NR master switch: all layers off at once, back to what was on ----
    Timer { interval: 150; running: true; repeat: true; onTriggered: lumivo.logUi("uitest-tick", "") }
    Timer {
        interval: 1000; running: true; repeat: true
        property int ticks: 0
        property string failure: ""
        function states() { return lumivo.nrLayers.map(l => l.enabled ? 1 : 0).join("") }
        function expect(what, want) {
            const got = states()
            lumivo.logUi("uitest", "UITEST_NOTE " + what + " layers=" + got + " any=" + lumivo.nrAnyEnabled)
            if (got !== want && !failure) failure = what + " got " + got + " want " + want
        }
        onTriggered: {
            ++ticks
            if (ticks === 2) lumivo.openUrl("@VIDEO@")
            if (ticks === 5) {
                root.goPage("pro")
                while (lumivo.nrLayers.length < 3) lumivo.addEffect("nr")
                const l = lumivo.nrLayers
                lumivo.setEffectEnabled(l[0].index, true); lumivo.setEffectEnabled(l[1].index, false); lumivo.setEffectEnabled(l[2].index, true)
                expect("start", "101")
            }
            if (ticks === 7) lumivo.logUi("uitest", "UITEST_SHOT on")
            if (ticks === 8) { lumivo.setAllNrEnabled(false); expect("master off", "000") }
            if (ticks === 10) lumivo.logUi("uitest", "UITEST_SHOT off")
            if (ticks === 11) { lumivo.setAllNrEnabled(true); expect("master on restores", "101") }
            if (ticks === 12) {
                lumivo.setAllNrEnabled(false); lumivo.setEffectEnabled(lumivo.nrLayers[1].index, true)
                // A layer switched on by hand while the master was off: master shows on.
                expect("one by hand", "010")
                lumivo.setAllNrEnabled(false); lumivo.setAllNrEnabled(true); expect("restore after hand edit", "010")
            }
            if (ticks === 13) {
                lumivo.setAllNrEnabled(false); lumivo.addEffect("nr")
                lumivo.setAllNrEnabled(true); expect("layer added while off: all on", "1111")
            }
            if (ticks === 14) { lumivo.logUi("uitest", failure ? "UITEST_FAIL " + failure : "UITEST_DONE"); running = false }
        }
    }
