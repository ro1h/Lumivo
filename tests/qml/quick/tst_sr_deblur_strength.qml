import QtQuick
import QtTest
import Lumivo
import LumivoTest 1.0

// Regression test: AI 1:1 Deblur ("rtx-db", videoSrQuality 12..15) keeps the
// RTX VSR ModelStrength slider visible while hiding upscaling-only controls.
Item {
    id: root
    width: 560; height: 720
    SrStageEditor {
        id: editor
        x: 10; y: 10; width: 520
        namePrefix: "t-sr"
    }
    TestCase {
        name: "SrDeblurStrength"
        when: windowShown
        property var savedCapabilities
        property int savedQuality
        property int savedStrength
        property bool savedDualSr
        function init() {
            savedCapabilities = lumivo.effectCapabilities
            savedQuality = lumivo.videoSrQuality
            savedStrength = lumivo.vsrStrength
            savedDualSr = lumivo.dualSrEnabled
            const caps = Object.assign({}, savedCapabilities)
            caps.sr = {available: true, reason: ""}
            for (const q of [2, 5, 12, 13, 14, 15]) caps["sr" + q] = {available: true, reason: ""}
            lumivo.effectCapabilities = caps
            lumivo.dualSrEnabled = false
            lumivo.vsrStrength = 100
        }
        function cleanup() {
            lumivo.dualSrEnabled = savedDualSr
            lumivo.vsrStrength = savedStrength
            lumivo.videoSrQuality = savedQuality
            lumivo.effectCapabilities = savedCapabilities
        }
        function child(name) {
            const c = findChild(editor, "t-sr-" + name)
            verify(c !== null, name)
            return c
        }
        function test_deblur_shows_vsr_strength_and_hides_upscale_rows() {
            for (const q of [12, 13, 14, 15]) {
                lumivo.videoSrQuality = q
                compare(editor.algorithm, "rtx-db")
                compare(editor.deblur, true)
                const slider = child("vsr-strength")
                verify(slider.visible, "vsr-strength visible for quality " + q)
                verify(slider.parent.visible, "vsr-strength row visible for quality " + q)
                compare(child("sr-target").visible, false)
                compare(child("dual-sr-toggle").visible, false)
            }
            child("vsr-strength").moved(65)
            compare(lumivo.vsrStrength, 65)
        }
        function test_non_rtx_sr_hides_vsr_strength() {
            lumivo.videoSrQuality = 5
            compare(editor.deblur, false)
            compare(child("vsr-strength").visible, false)
        }
    }
}
