import QtQuick
import QtTest
import Lumivo

Item {
    width: 400; height: 200
    QtObject {
        id: lumivo
        property bool hasSource: true
        property int previewRotation: 0
        function rotatePictureClockwise() { previewRotation = (previewRotation + 90) % 360 }
    }
    RotateButton { id: pro; x: 50; y: 60 }
    RotateButton { id: cine; x: 150; y: 60 }
    TestCase {
        name: "PictureRotation"
        when: windowShown
        function init() { lumivo.hasSource = true; lumivo.previewRotation = 0 }
        function test_sharedAndWrap() {
            for (let n = 1; n <= 12; ++n) {
                const button = n % 2 ? pro : cine
                mouseClick(button, button.width / 2, button.height / 2)
                compare(lumivo.previewRotation, (n % 4) * 90)
                verify(pro.tip.indexOf(String(lumivo.previewRotation) + "°") >= 0)
                compare(pro.tip, cine.tip)
            }
        }
        function test_noSource() {
            lumivo.hasSource = false
            mouseClick(pro, 14, 14)
            mouseClick(cine, 14, 14)
            compare(lumivo.previewRotation, 0)
            compare(pro.enabled, false)
        }
    }
}
