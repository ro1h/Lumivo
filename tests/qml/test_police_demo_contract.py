"""Replay the approved dual-corner demo states in the production police HUD."""
import argparse
import json
import os
import time
from pathlib import Path

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_BACKEND", "software")
from PySide6.QtCore import QObject, QUrl
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine, QJSValue
from PySide6.QtQuick import QQuickItem, QQuickWindow
from PySide6.QtTest import QTest


def value(obj, key):
    result = obj.property(key)
    return result.toVariant() if isinstance(result, QJSValue) else result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--qml-root", type=Path, default=Path(__file__).resolve().parents[2]/"qml/Lumivo")
    parser.add_argument("--out-dir", required=True, type=Path)
    parser.add_argument("--measure-only", action="store_true")
    args = parser.parse_args()
    args.out_dir.mkdir(parents=True, exist_ok=True)
    app = QGuiApplication([])
    engine = QQmlApplicationEngine()
    warnings, checks, failures = [], [], []
    engine.warnings.connect(lambda rows: warnings.extend(str(row) for row in rows))
    engine.loadData(b'''import QtQuick
import "overlay" as Display
Window { width:1920; height:1080; visible:true; color:"transparent"
    Display.PoliceChannelOverlay { anchors.fill:parent; currentTimeSec:100; reducedMotion:true }
}''', QUrl.fromLocalFile(str(args.qml_root/"PoliceDemoContract.qml")))
    assert engine.rootObjects(), warnings
    win = engine.rootObjects()[0]
    hud = win.findChild(QObject, "policeOverlay")
    card = win.findChild(QQuickItem, "policeStatusCard")
    panel = win.findChild(QQuickItem, "policeStatusPanel")

    def check(name, result):
        (checks if result else failures).append(name)

    def apply(state):
        hud.setProperty("status", state)
        QTest.qWait(35)

    visual_labels = dict(visual="\u62a5\u544a\u76ee\u89c6", regained="\u6062\u590d\u76ee\u89c6", lost="\u5931\u53bb\u76ee\u89c6", reported="\u63a5\u5230\u62a5\u6848", suspected="\u7591\u4f3c\u53d1\u73b0")
    palette = dict(reported=("#ffffff", True), responding=("#999999", False),
                   pursuit=("#ffffff", False), visual_lost=("#999999", False),
                   heat_known=("#ed2939", False), heat_unknown=("#ed2939", True),
                   inactive=("#3b3b3b", False))
    support = dict(requested="\u7a7a\u4e2d\u5355\u4f4d\u5728\u9014", ordered="\u7a7a\u4e2d\u5355\u4f4d\u5728\u9014", authorized="\u7a7a\u4e2d\u5355\u4f4d\u5728\u9014",
                   dispatched="\u7a7a\u4e2d\u5355\u4f4d\u5728\u9014", expected="\u7a7a\u4e2d\u5355\u4f4d\u5728\u9014", en_route="\u7a7a\u4e2d\u5355\u4f4d\u5728\u9014",
                   arriving="\u7a7a\u4e2d\u5355\u4f4d\u5728\u9014", on_scene="\u7a7a\u4e2d\u5355\u4f4d\u5df2\u5230\u573a", withdrawing="\u7a7a\u4e2d\u5355\u4f4d\u64a4\u79bb\u4e2d",
                   returning="\u7a7a\u4e2d\u5355\u4f4d\u64a4\u79bb\u4e2d", withdrawn="\u7a7a\u4e2d\u5355\u4f4d\u5df2\u64a4\u79bb", refueling="\u7a7a\u4e2d\u5355\u4f4d\u4e0d\u53ef\u7528",
                   unavailable="\u7a7a\u4e2d\u5355\u4f4d\u4e0d\u53ef\u7528", reported="")
    for corner in ("topLeft", "bottomRight"):
        hud.setProperty("position", corner)
        for state, label in visual_labels.items():
            apply(dict(visual=dict(state=state, updatedAt=99)))
            check(corner+" "+state+" label", value(hud,"headerLabel")==label)
            divider = win.findChild(QQuickItem,"policeStatusDivider")
            check(corner+" "+state+" single-row has no divider", not divider.isVisible())
        apply(dict(visual=dict(state="lost",updatedAt=99),search=dict(state="active",updatedAt=99)))
        check(corner+" lost and search share approved headline", value(hud,"headerLabel")=="\u5931\u53bb\u76ee\u89c6 · \u7ee7\u7eed\u641c\u7d22")
        for state, label in dict(ordered="\u5df2\u4e0b\u8fbe\u641c\u7d22\u6307\u4ee4", standdown="\u5df2\u4e0b\u8fbe\u64a4\u56de\u6307\u4ee4").items():
            apply(dict(search=dict(state=state,updatedAt=99)))
            check(corner+" search "+state+" remains visible", value(hud,"hasAnyStatus") and value(hud,"searchLabel")==label)
        for state,(tone,dashed) in palette.items():
            apply(dict(wantedStyle=dict(state=state,updatedAt=99)))
            check(corner+" wanted "+state, value(hud,"wantedDisplayState")==state
                  and value(hud,"wantedTone").name()==tone and value(hud,"wantedOutline")==dashed)
        for stage, label in support.items():
            check(corner+" support "+stage, hud.stageLabel(dict(unit="\u7a7a\u4e2d\u5355\u4f4d",stage=stage))==label)
        for stage,label in dict(ordered="\u8def\u969c\u5f85\u90e8\u7f72",deploying="\u8def\u969c\u5df2\u8bbe\u7f6e",on_scene="\u8def\u969c\u5df2\u8bbe\u7f6e").items():
            check(corner+" roadblock "+stage,hud.stageLabel(dict(unit="\u8def\u969c",stage=stage))==label)
        # Fresh search activity keeps the card active while individual old
        # facts retain their original age and dimming.
        old = dict(visual=dict(state="lost",updatedAt=10),search=dict(state="active",updatedAt=99),
                   mobility=dict(mode="car",description="\u7ea2\u8272\u8dd1\u8f66",updatedAt=10))
        apply(old)
        check(corner+" old information dims without deleting the state",value(hud,"hasAnyStatus") and value(hud,"visualStale"))

    # Measure the real Qt frame path, rather than sampling with a test timer.
    hud.setProperty("position","topLeft")
    apply(dict(visual=dict(state="regained",updatedAt=99)))
    hud.setProperty("reducedMotion",False)
    QTest.qWait(50)
    samples=[]
    start=time.monotonic()
    def frame():
        samples.append(dict(ms=(time.monotonic()-start)*1000,width=card.width(),height=card.height(),panel=panel.width()))
    win.frameSwapped.connect(frame)
    full=dict(visual=dict(state="regained",updatedAt=99),
              mobility=dict(mode="car",description="\u7ea2\u8272\u8dd1\u8f66",updatedAt=99),
              location=dict(place="\u6ee8\u6d77\u5927\u9053\u5317\u6bb5\uff0c\u9c8d\u5a01\u5c14\u5efa\u6750\u4ed3\u5e93\u4ee5\u5317",updatedAt=99),
              clothing=[dict(subjectId="suspect_a",parts={k:dict(type=v,description=v,updatedAt=99) for k,v in
                        dict(headgear="\u68d2\u7403\u5e3d",top="\u77ed\u8896\u4e0a\u8863",bottom="\u957f\u88e4").items()})],
              deployments=[dict(unit="\u7a7a\u4e2d\u5355\u4f4d",stage="en_route",updatedAt=99),dict(unit="\u6218\u672f\u5355\u4f4d",stage="on_scene",updatedAt=99)])
    hud.setProperty("status",full)
    for _ in range(180):
        QTest.qWait(5)
    win.frameSwapped.disconnect(frame)
    moving=[row for row in samples if row["ms"]<400]
    fractional=[row for row in moving if abs(row["height"]-round(row["height"]))>.001]
    if not args.measure_only:
        check("animated geometry preserves subpixel intermediate positions",len(fractional)>=5)
    intervals=[b["ms"]-a["ms"] for a,b in zip(moving,moving[1:])]
    measurement=dict(frames=len(moving),fractional_height_frames=len(fractional),
                     median_frame_ms=sorted(intervals)[len(intervals)//2] if intervals else None)
    check("no QML warnings",not warnings)
    result=dict(checks=checks,failures=failures,warnings=warnings,motion=measurement,samples=samples)
    (args.out_dir/"result.json").write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding="utf-8")
    print(json.dumps(dict(checks=len(checks),failures=failures,motion=measurement),ensure_ascii=False))
    engine.deleteLater()
    QTest.qWait(20)
    assert not failures, failures


if __name__=="__main__":
    main()
