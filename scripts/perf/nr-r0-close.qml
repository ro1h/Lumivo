import QtQuick
Item {
    id: probe
    property var appWindow: Window.window
    property string media: ""
    property string action: ""
    property int phase: 0
    property double phaseAt: 0
    property double started: Date.now()
    function require(ok, why) { if (!ok) { console.log("CLOSE_UI_FAIL", why); Qt.exit(3); throw new Error(why) } }
    Timer {
        interval: 100; running: true; repeat: true
        onTriggered: {
            const now = Date.now()
            probe.require(now-probe.started < 55000, "timeout")
            if (!probe.media) return
            if (probe.phase === 0) {
                lumivo.muted = true; lumivo.lowLatency = false
                lumivo.videoHdr = false; lumivo.colorEnabled = false
                lumivo.nrEnabled = true; lumivo.srEnabled = false; lumivo.fgEnabled = false
                probe.require(lumivo.duplicateNrLayer(lumivo.nrLayers[0].index) >= 0, "duplicate")
                for (let layer of lumivo.nrLayers) {
                    probe.require(lumivo.setNrLayerParameter(layer.index,"runtime",0), "runtime")
                    probe.require(lumivo.setNrLayerParameter(layer.index,"sizePolicy",0), "1080 cap")
                    probe.require(lumivo.setNrLayerParameter(layer.index,"temporal",0), "temporal")
                }
                lumivo.videoSrQuality = 0; lumivo.srTargetIndex = 2; lumivo.srEnabled = true
                lumivo.fgBackendName = "dlss"; lumivo.fgMultiplier = 2; lumivo.fgEnabled = true
                lumivo.openPath(probe.media); probe.phase = 1; return
            }
            probe.require(!lumivo.failed, "engine failure")
            if (probe.phase === 1) {
                if (!lumivo.nrActive || !lumivo.srActive || !lumivo.fgActive || lumivo.position < 2) return
                if (probe.action === "fsr3" || probe.action === "xess" || probe.action === "vfg") lumivo.fgBackendName = probe.action
                else if (probe.action === "nr-runtime") probe.require(lumivo.setNrLayerParameter(lumivo.nrLayers[0].index,"runtime",2), "SF-v2 switch")
                else if (probe.action === "nr-size") probe.require(lumivo.setNrLayerParameter(lumivo.nrLayers[0].index,"sizePolicy",3), "size switch")
                else if (probe.action === "nr-layer") probe.require(lumivo.duplicateNrLayer(lumivo.nrLayers[0].index) >= 0, "third layer")
                else if (probe.action === "stop") lumivo.stopPlayback()
                else probe.require(false,"unknown action")
                probe.phaseAt = now; probe.phase = 2; return
            }
            if (probe.phase === 2 && now-probe.phaseAt >= 200) {
                console.log("CLOSE_UI_QUIT", probe.action, "applying="+lumivo.applying, lumivo.runStatusDetail)
                console.log("CLOSE_UI_PASS"); Qt.quit(); probe.phase = 3
            }
        }
    }
}
