#!/usr/bin/env python3
"""Local macOS Kyoko voice-over. No paid service or external audio."""
from pathlib import Path
import subprocess,json,hashlib
R=Path(__file__).resolve().parent
lines=[(0,3,'忘れる前に、声でメモ。'),(3,4,'思いついたことを、話して残す。'),(7,4,'名前を付けて保存。'),(11,5,'あとから、すぐに聴き返せます。'),(16,5,'シンプル録音。アップストアで検索。')]
def call(a):return subprocess.run(a,check=True,capture_output=True)
tracks=[];records=[]
for i,(start,slot,text) in enumerate(lines):
 raw=R/f'voice-{i}.aiff';out=R/f'voice-{i}.wav'
 call(['say','-v','Kyoko','-r','210','-o',str(raw),text])
 dur=float(call(['ffprobe','-v','error','-show_entries','format=duration','-of','csv=p=0',str(raw)]).stdout)
 tempo=max(1,dur/(slot-.20))
 call(['ffmpeg','-y','-v','error','-i',str(raw),'-af',f'atempo={tempo},apad,atrim=duration={slot},afade=t=in:d=0.025','-ar','48000','-ac','2',str(out)])
 tracks.append(out);records.append(dict(start=start,slot=slot,text=text,raw_duration=dur,tempo=tempo))
(R/'narration.json').write_text(json.dumps(records,ensure_ascii=False,indent=2))
args=['ffmpeg','-y','-v','error']
for p in tracks:args+=['-i',str(p)]
call(args+['-filter_complex',''.join(f'[{i}:a]' for i in range(5))+'concat=n=5:v=0:a=1,loudnorm=I=-16:TP=-1.5:LRA=7[a]','-map','[a]','-ar','48000',str(R/'narration.wav')])
out=R/'voilog-social-ja-quality-v4-voice.mp4'
call(['ffmpeg','-y','-v','error','-i',str(R.parent/'quality-v3-icon/voilog-social-ja-quality-v3-icon.mp4'),'-i',str(R/'narration.wav'),'-map','0:v','-map','1:a','-c:v','copy','-c:a','aac','-b:a','192k','-t','21','-movflags','+faststart',str(out)])
call(['ffmpeg','-v','error','-i',str(out),'-f','null','-'])
p=call(['ffprobe','-v','error','-show_streams','-show_format','-of','json',str(out)]).stdout;(R/'ffprobe.json').write_bytes(p)
call(['ffmpeg','-y','-v','error','-i',str(out),'-af','loudnorm=I=-16:TP=-1.5:LRA=7:print_format=json','-f','null','-'])
(R/'validation.json').write_text(json.dumps({'duration':21,'full_decode':'PASS','video':'stream copied unchanged from quality-v3-icon','sha256':hashlib.sha256(out.read_bytes()).hexdigest()},indent=2))
