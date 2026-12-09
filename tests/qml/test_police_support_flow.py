"""Native Qt regression for synchronized support exit/entry and three radios."""
import argparse
import copy
import json
import os
from pathlib import Path

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_BACKEND", "software")
from PySide6.QtCore import QObject, QPointF, QRectF, QUrl
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine, QJSValue
from PySide6.QtQuick import QQuickItem
from PySide6.QtTest import QTest

ROOT = Path(__file__).resolve().parents[2]


def val(obj, key):
    result = obj.property(key)
    return result.toVariant() if isinstance(result, QJSValue) else result


def items(parent):
    for child in parent.childItems():
        yield child
        yield from items(child)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", required=True, type=Path)
    args = parser.parse_args()
    args.out_dir.mkdir(parents=True, exist_ok=True)
    app = QGuiApplication([])
    engine = QQmlApplicationEngine()
    warnings, checks, traces = [], [], []
    engine.warnings.connect(lambda rows: warnings.extend(str(row) for row in rows))
    engine.loadData(b'''import QtQuick
import "overlay" as Display
Window { width:1920; height:1080; visible:true; color:"#465363"
Display.Hud { objectName:"hud"; anchors.fill:parent }
}''', QUrl.fromLocalFile(str(ROOT / "qml/Lumivo/PoliceSupportFlowTest.qml")))
    assert engine.rootObjects(), warnings
    win = engine.rootObjects()[0]
    host = win.findChild(QObject, "hud")
    hud = win.findChild(QQuickItem, "policeOverlay")
    panel = win.findChild(QQuickItem, "policeStatusPanel")
    banner = win.findChild(QQuickItem, "policeMajorEvent")
    notice_frame = win.findChild(QQuickItem, "policeSupportNoticeFrame")
    state = dict(active=True, timeSeconds=100, reducedMotion=True, policeDisplayMode=1, displayMode=2)

    def apply(report=None, wait=70, **options):
        state.update(options)
        state["policeStatus"] = copy.deepcopy(report)
        host.setProperty("hudState", copy.deepcopy(state))
        QTest.qWait(wait)

    def check(name, ok):
        if not ok:
            (args.out_dir / "failure.json").write_text(json.dumps(dict(check=name, warnings=warnings,
                support=val(hud,"settledDeployments"),notice=val(hud,"supportNotice"),traces=traces),ensure_ascii=False,indent=2))
        assert ok, name
        checks.append(name)

    def center(item):
        return item.mapToItem(panel, QPointF(item.width()/2,item.height()/2))

    def rect(item):
        return item.mapRectToScene(QRectF(0,0,item.width(),item.height()))

    def save(name):
        content = win.contentItem()
        grab = content.grabToImage()
        QTest.qWait(40)
        grab.image().save(str(args.out_dir / name))

    radios = [dict(visible=True,source="police",channel="police_officers",presentationId="flow-"+str(i),
        audioId="flow-"+str(i),speakerRole="dispatcher" if i == 0 else "officer",
        translation="\u5730\u9762\u5355\u4f4d\u524d\u5f80\u8def\u53e3\u652f\u63f4\u3002"+str(i),original="Ground units, proceed to the junction. "+str(i)) for i in range(3)]
    caption = dict(visible=True,source="mixed",channels=radios)
    full = dict(visual=dict(state="lost",updatedAt=99),search=dict(state="active",updatedAt=99),
        mobility=dict(mode="car",description="\u5192\u9669\u5bb6\u5973\u5996",updatedAt=99),
        displayLocation=dict(kind="known",place="\u6d77\u6ee9\u505c\u8f66\u573a",updatedAt=99),
        threat=dict(label="\u786e\u8ba4\u6301\u68b0",certainty="confirmed",updatedAt=99),
        clothing=[dict(subjectId="unattributed",parts=dict(top=dict(type="\u5939\u514b",description="\u5939\u514b",updatedAt=99)))])
    for corner in ("topLeft", "bottomRight"):
        apply(None,policePosition=corner,caption=None,reducedMotion=True)
        apply(full)
        headline = win.findChild(QQuickItem,"policeVisualHeadline")
        appearance = win.findChild(QQuickItem,"policeAppearanceHeading")
        check(corner+" headline centered on card",abs(center(headline).x()-panel.width()/2)<0.75)
        check(corner+" appearance title centered independently of armed badge",abs(center(appearance).x()-panel.width()/2)<0.75)
        mobility = win.findChild(QQuickItem,"policeMobilityValue")
        location = win.findChild(QQuickItem,"policeLocationValue")
        check(corner+" fact value columns share a center",abs(center(mobility).x()-center(location).x())<0.75)
        check(corner+" unknown ownership writes no placeholder",all(val(x,"text") not in ("\u672a\u5f52\u5c5e","\u8863\u7269\u5f52\u5c5e\u4e0d\u660e")
            for x in win.findChildren(QQuickItem) if x.property("text") is not None and x.isVisible()))
        check(corner+" unknown ownership retains the generic suspect heading",any(x.objectName()=="policeAppearanceSubject"
            and val(x,"text")=="\u5acc\u7591\u4eba" and x.isVisible() for x in items(hud)))
        tracked = copy.deepcopy(full)
        tracked["visual"] = dict(state="visual",updatedAt=100)
        apply(tracked)
        check(corner+" direct sight animates known location away",val(hud,"locationObj") is None)
        tracked["displayLocation"] = dict(kind="deployment",place="\u8def\u53e3",updatedAt=100)
        apply(tracked)
        check(corner+" deployment point survives direct sight",val(hud,"locationLabel")=="\u8b66\u529b\u90e8\u7f72\u70b9" and val(hud,"locationObj")["place"]=="\u8def\u53e3")
        apply(full)
        check(corner+" lost sight restores known location",val(hud,"locationLabel")=="\u5df2\u77e5\u4f4d\u7f6e")
        save(corner+"-alignment.png")

        apply(None,caption=None)
        live = dict(visual=dict(state="lost",updatedAt=99),deployments=[dict(unit="\u7a7a\u4e2d\u5355\u4f4d",stage="requested",updatedAt=100)])
        apply(live,caption=caption,reducedMotion=False,wait=850)
        check(corner+" support uses separate notice before chip",val(hud,"supportNotice") is not None and not val(hud,"deploymentItems") and banner.isVisible())
        save(corner+"-notice.png")
        live["deployments"][0]["stage"] = "en_route"
        apply(live,wait=200)
        check(corner+" merged phase does not queue duplicate notice",not val(hud,"supportQueue"))
        plates = [x for x in win.findChildren(QQuickItem,"policeCaptionPlate") if val(x,"active")]
        check(corner+" three independent bilingual radios survive the notice",len(plates)==3)
        for i in range(22):
            QTest.qWait(65)
            transitioning = val(hud,"supportTransitionActive")
            if transitioning:
                progress = val(hud,"supportTransitionProgress")
                chip = next(x for x in items(hud) if x.objectName()=="policeDeploymentChip" and val(x,"modelData")["unit"]=="\u7a7a\u4e2d\u5355\u4f4d")
                traces.append(dict(corner=corner,progress=progress,notice=val(notice_frame,"revealProgress"),chip=chip.opacity()))
                check(corner+f" shared frame {i} synchronizes notice exit and chip entry",
                      abs(val(notice_frame,"revealProgress")-(1-progress))<0.001 and abs(chip.opacity()-progress)<0.001)
            bounds = sorted([rect(x) for x in plates],key=lambda r:r.y())
            check(corner+f" radio {i} stays separated",all(bounds[k+1].top()>=bounds[k].bottom()+7.0 for k in range(2)))
        QTest.qWait(450)
        check(corner+" notice transfers once into main card",len(val(hud,"deploymentItems"))==1 and val(hud,"supportNotice") is None)
        corner_traces = [x for x in traces if x["corner"]==corner]
        check(corner+" exit and entry share intermediate animation frames",len(corner_traces)>=3
            and corner_traces[0]["progress"]<corner_traces[-1]["progress"])
        save(corner+"-settled.png")
        # New, different units queue independently; 3 radios retain all slots.
        live["deployments"] += [dict(unit="\u6218\u672f\u5355\u4f4d",stage="on_scene",updatedAt=100),dict(unit="\u8def\u969c",stage="deploying",updatedAt=100)]
        apply(live)
        check(corner+" simultaneous units queue instead of overwriting",val(hud,"supportNotice") is not None and len(val(hud,"supportQueue"))==1)
        QTest.qWait(5100)
        check(corner+" both queued notices reach the main card",len(val(hud,"deploymentItems"))==3 and val(hud,"supportNotice") is None)
        unit_chips = {val(x,"modelData")["unit"]:x for x in items(hud) if x.objectName()=="policeDeploymentChip"}
        check(corner+" air and tactical retain the first row with roadblock below",
              abs(unit_chips["\u7a7a\u4e2d\u5355\u4f4d"].y()-unit_chips["\u6218\u672f\u5355\u4f4d"].y())<0.75
              and unit_chips["\u8def\u969c"].y()>unit_chips["\u7a7a\u4e2d\u5355\u4f4d"].y())
        check(corner+" tactical arrival and roadblock simplified labels",hud.stageLabel(dict(unit="\u6218\u672f\u5355\u4f4d",stage="on_scene"))=="\u6218\u672f\u5355\u4f4d\u5df2\u5230\u573a"
            and hud.stageLabel(dict(unit="\u8def\u969c",stage="deploying"))=="\u8def\u969c\u5df2\u8bbe\u7f6e")
        save(corner+"-three-radios.png")
        # Compact mode hides support, retaining all three independent radios.
        apply(live,policeDisplayMode=0,reducedMotion=True)
        check(corner+" compact mode keeps three captions and no support notice",len(val(hud,"visibleCaptionInputs"))==3 and val(hud,"supportNotice") is None)
        apply(None,policeDisplayMode=1,caption=None,reducedMotion=True)
    check("no QML warnings",not warnings)
    (args.out_dir/"result.json").write_text(json.dumps(dict(checks=len(checks),warnings=warnings,traces=traces),ensure_ascii=False,indent=2))
    print(json.dumps(dict(checks=len(checks),warnings=warnings)))
    engine.deleteLater()
    QTest.qWait(30)


if __name__ == "__main__":
    main()
