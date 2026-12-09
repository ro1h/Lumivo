
    // ---- Minimal pill: the Load icon opens the sources menu; picking Capture card opens its dialog ----
    function uitestFind(item, test) {
        if (!item) return null
        if (test(item)) return item
        const kids = item.children || []
        for (let k = 0; k < kids.length; ++k) { const f = uitestFind(kids[k], test); if (f) return f }
        return null
    }
    Timer { interval: 150; running: true; repeat: true; onTriggered: lumivo.logUi("uitest-tick", "") }
    Timer {
        interval: 1000; running: true; repeat: true
        property int ticks: 0
        onTriggered: {
            ++ticks
            if (ticks === 2) lumivo.openUrl("@VIDEO@")
            if (ticks === 6) {
                const b = uitestFind(fullBar.contentItem, it => it.objectName === "cine-load")
                if (!b) { lumivo.logUi("uitest", "UITEST_FAIL no load button"); running = false; return }
                const p = b.mapToGlobal(b.width / 2, b.height / 2)
                lumivo.logUi("uitest", "UITEST_CLICK " + p.x + " " + p.y)
            }
            if (ticks === 8) lumivo.logUi("uitest", "UITEST_SHOT menu")
            if (ticks === 9) {
                const t = uitestFind(fullBar.contentItem, it => it.text === "\u91c7\u96c6\u5361" && it.visible)  // Chinese "Capture card" (escaped)
                if (!t) { lumivo.logUi("uitest", "UITEST_FAIL menu item not found"); running = false; return }
                const p = t.mapToGlobal(t.width / 2, t.height / 2)
                lumivo.logUi("uitest", "UITEST_CLICK " + p.x + " " + p.y)
            }
            if (ticks === 11) lumivo.logUi("uitest", "UITEST_SHOT dialog")
            if (ticks === 12) {
                lumivo.logUi("uitest", dialogs.dialog === "capture" ? "UITEST_DONE" : "UITEST_FAIL dialog=" + dialogs.dialog)
                running = false
            }
        }
    }
