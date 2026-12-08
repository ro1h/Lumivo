import QtQuick
Item {
    id: probe
    property string media: ""
    property string expectedSaved: "normal"
    property bool started: false
    property int cycle: 0
    property bool awaiting: false
    property double changedAt: 0
    property double startedAt: Date.now()
    property string target: "normal"
    function require(ok, why) { if (!ok) { console.log("PRIORITY_UI_FAIL",why); Qt.exit(3) } }
    Timer {
        interval: 200; repeat: true; running: true
        onTriggered: {
            require(Date.now()-probe.startedAt<100000,"timeout")
            require(!lumivo.failed,"engine failure")
            if (!probe.started) {
                probe.started=true
                require((lumivo.preferences.gpuPriority||"normal")===probe.expectedSaved,"saved preference")
                require(!lumivo.setPreference("gpuPriority","invalid"),"reject invalid priority")
                lumivo.muted=true;lumivo.lowLatency=false
                lumivo.nrEnabled=true;lumivo.srEnabled=false;lumivo.fgEnabled=false
                lumivo.videoHdr=false;lumivo.colorEnabled=false
                require(lumivo.setNrLayerParameter(lumivo.nrLayers[0].index,"temporal",0),"temporal")
                require(lumivo.setNrLayerParameter(lumivo.nrLayers[0].index,"sizePolicy",0),"size")
                lumivo.openPath(probe.media)
                return
            }
            if (!lumivo.running||lumivo.applying||lumivo.position<=0) return
            require(lumivo.nrActive,"NR remains active")
            if (probe.awaiting) {
                if (Date.now()-probe.changedAt<1000) return
                require((lumivo.preferences.gpuPriority||"normal")===probe.target,"accepted preference")
                console.log("PRIORITY_UI_EFFECTIVE",JSON.stringify({cycle:probe.cycle,target:probe.target,
                    status:lumivo.gpuPriorityStatus,position:lumivo.position,paused:lumivo.paused,nr:lumivo.nrActive}))
                probe.awaiting=false;++probe.cycle
                if (probe.cycle===20) { console.log("PRIORITY_UI_PASS",lumivo.gpuPriorityStatus);Qt.quit();return }
                probe.changedAt=Date.now();return
            }
            if (Date.now()-probe.changedAt<400) return
            if (probe.cycle===9&&!lumivo.paused)lumivo.togglePlayPause()
            if (probe.cycle===14&&lumivo.paused)lumivo.togglePlayPause()
            probe.target=probe.cycle===19?"realtime":["normal","high","realtime"][probe.cycle%3]
            require(lumivo.setPreference("gpuPriority",probe.target),"set priority")
            probe.changedAt=Date.now();probe.awaiting=true
            console.log("PRIORITY_UI_REQUEST",JSON.stringify({cycle:probe.cycle,target:probe.target}))
        }
    }
}
