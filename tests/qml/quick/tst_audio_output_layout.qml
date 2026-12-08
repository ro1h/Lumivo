import QtQuick
import QtTest
import Lumivo

Item {
    id: host
    width: 680; height: 680
    property string dialog: "audio"
    property real motionScale: 1
    function close() { dialog = "" }

    AudioSettingsDialog { id: audio; dialogHost: host; instantTransition: true }

    TestCase {
        name: "AudioOutputLayout"
        when: windowShown

        function cleanup() { lumivo.setPreference("audioForceStereo", false) }

        function test_existing_stereo_preference_and_auto_output() {
            const selector = findChild(audio, "audio-output-layout")
            verify(selector !== null)
            compare(selector.current, "auto")
            lumivo.setPreference("audioForceStereo", true)
            compare(selector.current, "stereo")
            selector.picked("auto")
            compare(lumivo.preferences.audioForceStereo, false)
            compare(selector.current, "auto")
            selector.picked("stereo")
            compare(lumivo.preferences.audioForceStereo, true)
        }
    }
}
