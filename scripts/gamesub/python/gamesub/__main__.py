import argparse,json
from pathlib import Path
from dataclasses import asdict
from .config import Config
from .audio import device_id

def main(argv=None):
    p=argparse.ArgumentParser(prog='GameSub')
    p.add_argument('--db',default='library.sqlite'); p.add_argument('--config')
    p.add_argument('--resources',help='Independent recognition-resource manifest')
    p.add_argument('--language',default='zh-Hans',choices=('zh-Hans','zh-Hant'))
    sub=p.add_subparsers(dest='cmd',required=True)
    sub.add_parser('devices'); sub.add_parser('list')
    sub.add_parser('lumivo-worker', help='Read PCM from the Lumivo pipe and emit subtitle state')
    listen=sub.add_parser('listen', help='Recognise audio input live and show subtitles')
    listen.add_argument('--device',type=device_id,required=True,help='Recording device number from devices, or speaker loopback ID (loopback:N)')
    replay=sub.add_parser('replay', help='Read a recording at real-time speed and show subtitles')
    replay.add_argument('--file',required=True,help='Recording containing the game mix or a test signal')
    for cmd in (listen,replay):
        cmd.add_argument('--offset-ms',type=int,default=0,help='Subtitle sync offset in milliseconds; positive shows earlier')
        cmd.add_argument('--captions',choices=('bilingual','zh','source'),default='bilingual',
                         help='Bilingual (default), prefer translation, or source only; shows the source while no translation exists')
        cmd.add_argument('--host',default='127.0.0.1',help='OBS browser source listen address')
        cmd.add_argument('--port',type=int,default=8765,help='OBS browser source port; 0 picks a free port')
        cmd.add_argument('--no-web',action='store_true',help='Do not start the local browser source')
        cmd.add_argument('--json',action='store_true',help='Write state and subtitles to stdout as NDJSON')
    s=sub.add_parser('add'); s.add_argument('file'); s.add_argument('--id',required=True); s.add_argument('--title')
    s=sub.add_parser('cues'); s.add_argument('id'); s.add_argument('file'); s.add_argument('--role',choices=('auto','source','translation'),default='auto')
    s=sub.add_parser('identify'); s.add_argument('file'); s.add_argument('--at',type=float,default=0); s.add_argument('--length',type=float)
    s=sub.add_parser('evaluate'); s.add_argument('audio'); s.add_argument('labels'); s.add_argument('--trace')
    s=sub.add_parser('config'); s.add_argument('output')
    a=p.parse_args(argv)
    if a.cmd=='lumivo-worker':
        from .lumivo_worker import run
        return run(a.db,a.config,a.resources,a.language)
    if a.resources:
        p.error('--resources is currently supported by lumivo-worker')
    c=Config.load(a.config)
    if a.cmd in ('listen','replay'):
        if not 0<=a.port<=65535: p.error('--port must be 0-65535')
        from .headless import run
        return run(a.db,c,device=getattr(a,'device',None),file=getattr(a,'file',None),
                   host=a.host,port=None if a.no_web else a.port,json_output=a.json,
                   offset_ms=a.offset_ms,captions=a.captions)
    if a.cmd=='config': c.save(a.output); return 0
    if a.cmd=='devices':
        from .live import devices
        value=devices()
    else:
        from .fingerprint import Library,mono
        lib=Library(a.db,c,a.cmd not in ('add','cues'))
        try:
            if a.cmd=='list': value=list(lib.tracks.values())
            elif a.cmd=='add': lib.add(a.file,a.id,a.title); value={'audio_id':a.id}
            elif a.cmd=='cues':
                from .subtitles import install
                value={'count':install(lib,a.id,a.file,a.role)}
            elif a.cmd=='identify':
                import soundfile as sf
                with sf.SoundFile(a.file) as f:
                    if not 0<=a.at<f.frames/f.samplerate or (a.length is not None and a.length<=0): raise ValueError('Invalid query range')
                    f.seek(round(f.samplerate*a.at))
                    y=f.read(round((a.length or c.window)*f.samplerate),dtype='float32',always_2d=True)
                    m=lib.match(mono(y,f.samplerate,c.rate),f.tell()/f.samplerate)
                    value=asdict(m) if m else None
            else:
                from .benchmark import evaluate
                value=evaluate(lib,a.audio,a.labels,a.trace)
        finally: lib.db.close()
    print(json.dumps(value,ensure_ascii=False,indent=2))
    return 0

if __name__=='__main__': raise SystemExit(main())
