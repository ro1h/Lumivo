"""Full-frame RGBA identity and numerical changes; no automatic quality approval."""
from pathlib import Path
import csv,hashlib,json,math,statistics,sys
import numpy as np
from PIL import Image
# The project folder name in this path is Chinese ("project"), written with escapes.
BASE=Path('E:/\u9879\u76ee/Lumivo/logs/perf-nr-20261004');label=sys.argv[1];assert label.replace('-','').isalnum()
source=json.loads((BASE/(label+'-summary.json')).read_text(encoding='utf-8'));comparisons=[]
for group in [c['group'] for c in source['comparisons']]:
 off,on=[r for r in source['results'] if r['group']==group];rows=[]
 for ref,test in zip(off['frames'],on['frames']):
  assert all(ref[k]==test[k] for k in ('frame','pts100ns','width','height','nrDelta'))
  images=[]
  for run,row in ((off,ref),(on,test)):
   with Image.open(BASE/run['name']/('frame-'+row['frame']+'.png')) as image:rgba=np.array(image.convert('RGBA'),dtype=np.uint8)
   assert hashlib.sha256(rgba.tobytes()).hexdigest()==row['sha256'].lower(),'PNG changed native RGBA pixels';images.append(rgba)
  a,b=images;delta=np.abs(a[:,:,:3].astype(np.float32)-b[:,:,:3].astype(np.float32));mse=float(np.mean(delta*delta));changed=np.max(delta,axis=2)>0
  protected_differences=0
  if group=='protected':
   height,width=changed.shape;protected_differences=int(np.count_nonzero(changed[int(height*.25):int(height*.75),int(width*.25):int(width*.75)]));assert protected_differences==0,'Protected interior changed'
  rows.append({'frame':int(ref['frame']),'changedRgbPixelsPercent':float(np.mean(changed)*100),'meanAbsoluteRgb8':float(np.mean(delta)),'rmseRgb8':math.sqrt(mse),'psnrRgb8Db':10*math.log10(255*255/mse) if mse else None,'maxRgb8':float(delta.max()),'alphaDifferentPixels':int(np.count_nonzero(a[:,:,3]!=b[:,:,3])),'protectedInteriorDifferentPixels':protected_differences})
 active=bool(on['metrics']['active'])
 if not active:assert all(r['changedRgbPixelsPercent']==0 for r in rows)
 assert all(r['alphaDifferentPixels']==0 for r in rows),'Alpha changed'
 result={'group':group,'active':active,'frames':rows,'medianChangedRgbPixelsPercent':statistics.median(r['changedRgbPixelsPercent'] for r in rows),'medianPsnrRgb8Db':statistics.median([r['psnrRgb8Db'] for r in rows if r['psnrRgb8Db'] is not None]) if any(r['psnrRgb8Db'] is not None for r in rows) else None,'maxRgb8':max(r['maxRgb8'] for r in rows),'alphaDifferentPixels':0}
 comparisons.append(result);print('LOW_CHAIN_PIXELS',json.dumps({k:v for k,v in result.items() if k!='frames'}),flush=True)
folder=BASE/(label+'-quality');folder.mkdir(parents=True,exist_ok=False)
(folder/'comparison.json').write_text(json.dumps({'comparisons':comparisons,'measurement':'Difference from former per-layer full-resolution composites, not ground-truth fidelity or human approval; full PNG/native SHA and alpha verified'},ensure_ascii=False,indent=2),encoding='utf-8')
# The HTML report labels are Chinese, written with escapes.
html=['<!doctype html><html lang="zh-CN"><meta charset="utf-8"><title>4a\u5b8c\u6574\u8f93\u51fa\u5bf9\u7167</title><style>body{background:#18191c;color:#eee;font-family:system-ui;margin:32px}article{margin:32px 0}.pair{display:flex;gap:12px}figure{margin:0;flex:1}img{width:100%;cursor:zoom-in}p{color:#bbc1ca}a{color:#9abaff}</style><h1>\u591a\u5c42NR\u4f4e\u5206\u8fa8\u7387\u94fe · \u5b8c\u6574\u8f93\u51fa\u5bf9\u7167</h1><p>\u5de6\uff1a\u539f\u6bcf\u5c42\u5168\u5c3a\u5bf8\u53e0\u56de\uff1b\u53f3\uff1a\u4f4e\u5206\u8fa8\u7387\u9010\u5c42\u4fdd\u7559\u6b8b\u5dee\uff0c\u51fa\u53e3\u4e00\u6b21\u53e0\u56de\u3002\u70b9\u51fb\u6253\u5f00\u5b8c\u6574PNG\u3002PSNR\u53ea\u63cf\u8ff0\u53d8\u5316\uff0c\u4e0d\u80fd\u8bc1\u660e\u753b\u8d28\u66f4\u597d\u3002\u9ed8\u8ba4\u5173\u95ed\uff0c\u672a\u83b7\u4eba\u5de5\u753b\u8d28\u786e\u8ba4\u3002</p>']
for comp in comparisons:
 if not comp['active']:continue
 off,on=[r for r in source['results'] if r['group']==comp['group']]
 for frame in (0,10,20,39):
  row=comp['frames'][frame];psnr=f'{row["psnrRgb8Db"]:.2f}dB' if row['psnrRgb8Db'] is not None else '\u5b8c\u5168\u4e00\u81f4'
  html.append(f'<article><h2>{comp["group"]} · \u6e90\u5e27{frame}</h2><p>\u53d8\u5316\u50cf\u7d20{row["changedRgbPixelsPercent"]:.2f}% · PSNR {psnr} · \u6700\u5927RGB8\u5dee{row["maxRgb8"]:.0f}</p><div class="pair">')
  for run,caption in ((off,'\u539f\u94fe'),(on,'\u4f4e\u5206\u8fa8\u7387\u94fe')):
   uri=(BASE/run['name']/f'frame-{frame}.png').as_uri();html.append(f'<figure><figcaption>{caption}</figcaption><a href="{uri}"><img src="{uri}"></a></figure>')
  html.append('</div></article>')
html.append('</html>');(folder/'review.html').write_text('\n'.join(html),encoding='utf-8');print('LOW_CHAIN_QUALITY_REPORT',folder,flush=True)
