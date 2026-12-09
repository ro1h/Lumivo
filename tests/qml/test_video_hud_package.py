#!/usr/bin/env python3
"""Exercise the real optional HUD loader with a separately packaged QML display."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from zipfile import ZipFile

os.environ.setdefault('QT_QPA_PLATFORM', 'offscreen')
os.environ.setdefault('QT_QUICK_BACKEND', 'software')
from PySide6.QtCore import QObject, QUrl, QRectF, QEventLoop, QTimer, qVersion
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine, QJSValue
from PySide6.QtQuick import QQuickWindow

ROOT = Path(__file__).resolve().parents[2]


def value(obj, name):
    result = obj.property(name)
    return result.toVariant() if isinstance(result, QJSValue) else result


def settle():
    loop = QEventLoop()
    QTimer.singleShot(80, loop.quit)
    loop.exec()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out-dir', type=Path, required=True)
    args = parser.parse_args()
    args.out_dir.mkdir(parents=True, exist_ok=True)
    app = QGuiApplication([])
    engine = QQmlApplicationEngine()
    warnings = []
    engine.warnings.connect(lambda ws: warnings.extend(str(w) for w in ws))
    checks = []

    def check(name, ok):
        if not ok:
            raise AssertionError(name)
        checks.append(name)

    with tempfile.TemporaryDirectory(prefix='hud-package-', dir=args.out_dir) as temp:
        work = Path(temp)
        archive = work / 'display.zip'
        subprocess.run([sys.executable, str(ROOT/'scripts/gamesub/package_hud.py'),
                        '--output', str(archive)], check=True, capture_output=True)
        with ZipFile(archive) as package:
            names = package.namelist()
            check('display ZIP contains only the independently installed ui directory',
                  len(names) == 7 and 'GameSub/ui/RadioLyricsOverlay.qml' in names
                  and all(n.startswith('GameSub/ui/') for n in names))
            package.extractall(work)
        modules = work / 'modules.zip'
        subprocess.run([sys.executable, str(ROOT/'scripts/gamesub/package_hud.py'),
                        '--with-backend', '--output', str(modules)], check=True, capture_output=True)
        with ZipFile(modules) as package:
            module_names = package.namelist()
            check('combined code update touches only display and backend sources',
                  all(n.startswith(('GameSub/ui/', 'GameSub/app/gamesub/')) for n in module_names)
                  and 'GameSub/app/gamesub/lumivo_worker.py' in module_names
                  and 'GameSub/app/gamesub/music.py' in module_names)
            check('combined code update contains the tested versioned worker',
                  package.read('GameSub/app/gamesub/lumivo_worker.py') ==
                  (ROOT/'scripts/gamesub/python/gamesub/lumivo_worker.py').read_bytes())
        ui = work / 'GameSub/ui'
        source = ui / 'Hud.qml'
        engine.loadData(b'''import QtQuick
Window { width:1920; height:1080; visible:true; color:"transparent"
    VideoHudHost { objectName:"host"; anchors.fill:parent }
}''', QUrl.fromLocalFile(str(ROOT/'qml/Lumivo/HudPackageHarness.qml')))
        check('base host loads without the optional package', bool(engine.rootObjects()))
        window = engine.rootObjects()[0]
        host = window.findChild(QObject, 'host')
        settle()
        check('disabled host is empty and has no missing-package error',
              not value(host, 'ready') and not value(host, 'hasContent') and not value(host, 'errorText'))
        host.setProperty('active', True)
        settle()
        check('missing package is reported without closing the player window',
              bool(value(host, 'errorText')) and not value(host, 'hasContent') and window.isVisible())
        host.setProperty('source', QUrl.fromLocalFile(str(source)))
        settle()
        check('standalone display ZIP loads through HUD interface 1', value(host, 'ready') and not value(host, 'errorText'))
        state = dict(active=True, reducedMotion=True, displayMode=2, size=1, position='belowOfficial',
                     layout=dict(videoRect=QRectF(0,0,1920,1080), captionRect=QRectF(192,942,1536,84), fontPx=27))
        for kind, label in [('radio', '\u7535\u53f0\uff1a'), ('podcast', '\u64ad\u5ba2\uff1a'), ('npc', '\u8def\u4eba\uff1a'), ('police', '')]:
            state['caption'] = dict(visible=True, source=kind, original='Actual source line.', translation='\u5b9e\u9645\u539f\u58f0\u5bf9\u5e94\u7684\u5b57\u5e55\u3002')
            host.setProperty('hudState', state.copy())
            settle()
            radio = window.findChild(QObject, 'gameSubCaption')
            police = window.findChild(QObject, 'policeOverlay')
            check(kind+' is drawn from the external package', value(host, 'hasContent'))
            if kind == 'police':
                check('police routes to faithful caption strip', value(police, 'captionDisplayPlain')=='\u5b9e\u9645\u539f\u58f0\u5bf9\u5e94\u7684\u5b57\u5e55\u3002')
            else:
                check(kind+' keeps text and existing source label', value(radio, 'primary')=='\u5b9e\u9645\u539f\u58f0\u5bf9\u5e94\u7684\u5b57\u5e55\u3002'
                      and value(radio, 'secondary')=='Actual source line.' and value(radio, 'prefix')==label)
        state['caption'] = dict(visible=True, source='music', original='Current lyric.', translation='\u5f53\u524d\u6f14\u5531\u53e5\u3002')
        state['music'] = dict(visible=True, audioId='song-01', title='Test Song', artist='Test Artist',
                             currentIndex=1, cues=[dict(index=i,original=f'Lyric {i}',translation=f'\u7b2c{i}\u53e5\u3002')
                                                   for i in range(3)])
        state['musicPosition'] = 'right'
        host.setProperty('hudState', state.copy())
        settle()
        lyrics = window.findChild(QObject, 'radioLyricsOverlay')
        check('packaged song HUD draws the selected lyric', value(lyrics, 'currentText')=='\u7b2c1\u53e5\u3002'
              and value(lyrics, 'metadataVisible') and value(host, 'hasContent'))
        check('packaged song HUD replaces the ordinary music caption',
              not value(window.findChild(QObject, 'gameSubCaption'), 'captionVisible'))
        state['musicPosition'] = 'top'
        host.setProperty('hudState', state.copy())
        settle()
        check('packaged top lyrics omit song and artist', value(lyrics, 'hasLyrics')
              and not value(lyrics, 'metadataVisible'))
        del state['music']
        state['caption'] = dict(visible=True, source='mixed', channels=[
            dict(visible=True, source='radio', original='Radio.', translation='\u7535\u53f0\u5b57\u5e55\u3002'),
            dict(visible=True, source='npc', original='Dialogue.', translation='\u8def\u4eba\u5bf9\u767d\u3002'),
            dict(visible=True, source='police', original='Air unit on scene.', translation='\u7a7a\u4e2d\u5355\u4f4d\u5df2\u5230\u573a\u3002')])
        state['timeSeconds'] = 20
        state['policeStatus'] = dict(visual=dict(state='lost', updatedAt=12),
                                     location=dict(place='\u6f14\u793a\u5730\u70b9', source='officer', updatedAt=12))
        host.setProperty('hudState', state.copy())
        settle()
        radio = window.findChild(QObject, 'gameSubCaption')
        police = window.findChild(QObject, 'policeOverlay')
        check('radio owns the shared subtitle renderer ahead of NPC', value(radio, 'primary')=='\u7535\u53f0\u5b57\u5e55\u3002'
              and value(radio, 'prefix')=='\u7535\u53f0\uff1a')
        check('HUD and police caption coexist with entertainment subtitles', value(police, 'hasAnyStatus') and value(police, 'captionVisible'))
        image = window.grabWindow()
        check('external display renders a transparent QA frame', not image.isNull() and image.pixelColor(960,540).alpha()==0
              and image.save(str(args.out_dir/'external-hud-and-subtitles.png')))
        state['active'] = False
        host.setProperty('hudState', state.copy())
        settle()
        check('inactive state clears both subtitles and HUD facts', not value(host, 'hasContent'))
        state['active'] = True
        state['caption'] = dict(visible=False)
        state['policeStatus'] = None
        host.setProperty('hudState', state.copy())
        settle()
        check('pause and source-clear leave no old caption', not value(host, 'hasContent'))
        host.setProperty('active', False)
        settle()
        check('turning enhancement off unloads its display instance', not value(host, 'ready') and not value(host, 'errorText'))
        incompatible = work / 'Incompatible.qml'
        incompatible.write_text('import QtQuick\nItem { readonly property int hudApiVersion:2; property var hudState:({}); readonly property bool hasContent:true }\n')
        missing_interface = work / 'NoInterface.qml'
        missing_interface.write_text('import QtQuick\nItem {}\n')
        host.setProperty('source', QUrl.fromLocalFile(str(incompatible)))
        host.setProperty('active', True)
        settle()
        check('unsupported display interface is hidden with a useful error', not value(host, 'ready')
              and not value(host, 'hasContent') and 'incompatible' in value(host, 'errorText') and window.isVisible())
        host.setProperty('source', QUrl.fromLocalFile(str(missing_interface)))
        settle()
        check('ordinary QML without the HUD contract is refused', not value(host, 'ready') and bool(value(host, 'errorText')))
        updated = work / 'updated-ui'
        shutil.copytree(ui, updated)
        text = (updated/'Hud.qml').read_text()
        (updated/'Hud.qml').write_text(text.replace('readonly property int hudApiVersion: 1',
            'readonly property int hudApiVersion: 1\n    readonly property string displayRevision: "independent-update"'))
        host.setProperty('source', QUrl.fromLocalFile(str(updated/'Hud.qml')))
        state['caption'] = dict(visible=True, source='npc', translation='\u66f4\u65b0\u540e\u7684\u72ec\u7acb\u663e\u793a\u5305\u3002')
        host.setProperty('hudState', state.copy())
        settle()
        loaded = host.findChild(QObject, 'videoHudLoader').property('item')
        check('display package can change without editing or rebuilding the host', value(host, 'ready')
              and value(loaded, 'displayRevision')=='independent-update' and value(host, 'hasContent'))
        check('valid and incompatible packages produce no QML warnings', not warnings)
        window.hide()
    result = dict(qt=qVersion(), checks=checks, passed=len(checks), qmlWarnings=warnings,
                  demoPoliceState=True, nativeWindowsD3DTested=False)
    (args.out_dir/'validation.json').write_text(json.dumps(result, ensure_ascii=False, indent=2)+'\n')
    print(f'Passed {len(checks)} external display/package checks; Qt {qVersion()}')


if __name__=='__main__':
    main()
