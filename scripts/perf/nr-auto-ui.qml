import QtQuick
Item {
    id: probe
    property string media: ""
    property string mode: "lifecycle"
    property int stage: 0
    property double began: Date.now()
    property double phaseAt: Date.now()
    property double pausePosition: 0
    function require(ok, why) {
        if (!ok) { console.log("AUTO_UI_FAIL", why, lumivo.diagnosticsReport()); Qt.exit(3); throw new Error(why) }
    }
    function mark(name) {
        console.log("AUTO_UI_PHASE", JSON.stringify({name:name, at:Date.now(), position:lumivo.position,
            nr:lumivo.nrActive, sr:lumivo.srActive, auto:lumivo.nrAutoActive, percent:lumivo.nrAutoPercent,
            status:lumivo.nrAutoStatus, layers:lumivo.nrLayers, detail:lumivo.runStatusDetail}))
        phaseAt = Date.now(); ++stage
    }
    NrLayerEditor { id: firstEditor; visible:false; layerData:lumivo.nrLayers[0]; layerCount:lumivo.nrLayers.length }
    NrLayerEditor { id: secondEditor; visible:false; layerData:lumivo.nrLayers.length>1?lumivo.nrLayers[1]:lumivo.nrLayers[0]; layerCount:lumivo.nrLayers.length }
    Timer {
        interval:200; running:true; repeat:true
        onTriggered: {
            probe.require(Date.now()-probe.began<180000,"timeout")
            probe.require(!lumivo.failed,"engine failure")
            if (probe.stage===0) {
                if(probe.mode==="persist") {
                    probe.require(lumivo.nrLayers.length===2&&lumivo.nrLayers[0].sizePolicy===6,"saved Auto lost")
                } else {
                    lumivo.muted=true; lumivo.lowLatency=false; lumivo.videoHdr=false; lumivo.colorEnabled=false
                    lumivo.fgEnabled=false; lumivo.srEnabled=false; lumivo.nrEnabled=true
                    probe.require(lumivo.setOpticalFlowChoice(0),"NVIDIA flow")
                    while(lumivo.nrLayers.length<2)probe.require(lumivo.duplicateNrLayer(lumivo.nrLayers[0].index)>=0,"duplicate")
                    for(let i=0;i<2;++i) {
                        probe.require(lumivo.setNrLayerParameter(lumivo.nrLayers[i].index,"runtime",0),"runtime")
                        probe.require(lumivo.setNrLayerParameter(lumivo.nrLayers[i].index,"temporal",0),"temporal")
                        probe.require(lumivo.setNrLayerParameter(lumivo.nrLayers[i].index,"sizePolicy",0),"fixed size")
                    }
                    probe.require(lumivo.nrAutoSelectionReason(lumivo.nrLayers[0].index)==="","first layer admission")
                    probe.require(!firstEditor.sizeChoices.find(o=>o.id==="6").disabled,"first layer choice")
                    probe.require(secondEditor.sizeChoices.find(o=>o.id==="6").disabled,"second layer must be gray")
                    probe.require(!lumivo.setNrLayerParameter(lumivo.nrLayers[1].index,"sizePolicy",6),"second Auto refused")
                    probe.require(lumivo.setNrLayerParameter(lumivo.nrLayers[0].index,"sizePolicy",6),"select actual Auto")
                }
                lumivo.openPath(probe.media); probe.mark("open"); return
            }
            if(probe.stage===1) {
                if(!lumivo.running||lumivo.applying||!lumivo.nrActive||lumivo.position<3)return
                if(probe.mode==="refuse") {
                    probe.require(!lumivo.nrAutoActive&&lumivo.nrAutoStatus.length>0,"pool refusal must preserve NR with fallback")
                    probe.mark("pool-refused-fixed-nr"); console.log("AUTO_UI_PASS",probe.mode); Qt.quit(); return
                }
                if(!lumivo.nrAutoActive||lumivo.nrAutoPercent>70)return
                probe.require(lumivo.nrAutoStatus.indexOf("70%")>=0||lumivo.nrAutoPercent<70,"actual percent status")
                probe.mark("auto-downshift")
                if(probe.mode==="persist") { console.log("AUTO_UI_PASS",probe.mode); Qt.quit(); return }
                lumivo.togglePlayPause(); return
            }
            if(probe.stage===2) {
                if(!lumivo.paused||Date.now()-probe.phaseAt<600)return
                probe.pausePosition=lumivo.position; probe.mark("paused"); return
            }
            if(probe.stage===3) {
                if(Date.now()-probe.phaseAt<1200)return
                probe.require(lumivo.paused&&Math.abs(lumivo.position-probe.pausePosition)<0.08,"paused position")
                lumivo.seekTo(12); probe.mark("seek-paused"); return
            }
            if(probe.stage===4) {
                if(Date.now()-probe.phaseAt<1000||lumivo.applying||Math.abs(lumivo.position-12)>0.3)return
                probe.require(lumivo.paused&&lumivo.nrAutoActive,"pause seek kept Auto")
                lumivo.playbackRate=0.5; lumivo.togglePlayPause(); probe.mark("resume-half-speed"); return
            }
            if(probe.stage===5) {
                if(lumivo.applying||lumivo.paused||!lumivo.nrActive||lumivo.nrAutoPercent!==100)return
                probe.mark("auto-upshift")
                probe.require(lumivo.setNrLayerParameter(lumivo.nrLayers[0].index,"intensity",0.7),"model uniform")
                probe.mark("model-edit"); return
            }
            if(probe.stage===7) {
                if(Date.now()-probe.phaseAt<2000||lumivo.applying)return
                probe.require(lumivo.nrAutoActive&&Math.abs(lumivo.nrLayers[0].intensity-0.7)<0.000001,"uniform retained")
                probe.require(lumivo.setNrLayerParameter(lumivo.nrLayers[0].index,"sizePolicy",0),"Auto off")
                probe.mark("select-fixed"); return
            }
            if(probe.stage===8) {
                if(lumivo.applying||lumivo.nrAutoActive||!lumivo.nrActive)return
                probe.mark("fixed-active")
                probe.require(lumivo.setNrLayerParameter(lumivo.nrLayers[0].index,"sizePolicy",6),"Auto reenable")
                return
            }
            if(probe.stage===9) {
                if(lumivo.applying||!lumivo.nrAutoActive||!lumivo.nrActive)return
                probe.mark("auto-reenabled"); lumivo.colorEnabled=true; return
            }
            if(probe.stage===10) {
                if(lumivo.applying||lumivo.nrAutoActive||!lumivo.nrActive||!lumivo.colorEnabled)return
                probe.require(lumivo.nrLayers[0].sizePolicy===6&&lumivo.nrAutoStatus.length>0,"unsupported saved Auto fallback")
                probe.require(firstEditor.sizeChoices.find(o=>o.id==="6").disabled,"color gray choice")
                probe.mark("color-fixed-fallback"); lumivo.colorEnabled=false; return
            }
            if(probe.stage===11) {
                if(lumivo.applying||!lumivo.nrAutoActive||!lumivo.nrActive)return
                probe.mark("color-off-auto-restored")
                probe.require(lumivo.setNrLayerParameter(lumivo.nrLayers[0].index,"temporal",1),"temporal on"); return
            }
            if(probe.stage===12) {
                if(lumivo.applying||lumivo.nrAutoActive||!lumivo.nrActive||!lumivo.nrLayers[0].temporal)return
                probe.require(firstEditor.sizeChoices.find(o=>o.id==="6").disabled,"temporal gray choice")
                probe.mark("temporal-fixed-fallback")
                probe.require(lumivo.setNrLayerParameter(lumivo.nrLayers[0].index,"temporal",0),"temporal off"); return
            }
            if(probe.stage===13) {
                if(lumivo.applying||!lumivo.nrAutoActive||!lumivo.nrActive)return
                probe.mark("temporal-off-auto-restored"); lumivo.playbackRate=1
                console.log("AUTO_UI_PASS",probe.mode); Qt.quit()
            }
        }
    }
}
