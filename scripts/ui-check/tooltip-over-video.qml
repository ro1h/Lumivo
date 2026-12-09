    // ---- hover tips over the picture: pro page bar (main window) and the Minimal pill window ----
    function uitestFind(item, name) {
        if (!item) return null
        if (item.objectName === name) return item
        const kids = item.children || []
        for (let k = 0; k < kids.length; ++k) { const f = uitestFind(kids[k], name); if (f) return f }
        return null
    }
    Timer { interval: 150; running: true; repeat: true; onTriggered: lumivo.logUi("uitest-tick", "") }
    Timer {
        interval: 1000; running: true; repeat: true
        property int ticks: 0
        onTriggered: {
            ++ticks
            if (ticks === 2) lumivo.openUrl("@VIDEO@")
            if (ticks === 6) root.goPage("pro")
            if (ticks === 8) {
                const b = uitestFind(root.contentItem, "pro-fullscreen")
                if (!b) { lumivo.logUi("uitest", "UITEST_FAIL no fullscreen button"); running = false; return }
                const p = b.mapToGlobal(b.width / 2, b.height / 2)
                lumivo.logUi("uitest", "UITEST_HOVER " + p.x + " " + p.y)
            }
            if (ticks === 10) lumivo.logUi("uitest", "UITEST_SHOT pro-tip")
            if (ticks === 11) root.goPage("min")
            if (ticks === 14) {
                const b = uitestFind(fullBar.contentItem, "cine-load")
                if (!b) { lumivo.logUi("uitest", "UITEST_FAIL no load button"); running = false; return }
                const p = b.mapToGlobal(b.width / 2, b.height / 2)
                lumivo.logUi("uitest", "UITEST_HOVER " + p.x + " " + p.y)
            }
            if (ticks === 16) { lumivo.logUi("uitest", "UITEST_NOTE pill hovered=" + fullBar.hovered + " hit=" + fullBar.hitRect); lumivo.logUi("uitest", "UITEST_SHOT pill-tip") }
            if (ticks === 17) { lumivo.logUi("uitest", "UITEST_DONE"); running = false }
        }
    }
