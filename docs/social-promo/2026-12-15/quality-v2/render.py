#!/usr/bin/env python3
"""Real-footage crops only: no synthesized UI, masks or paid media."""
from pathlib import Path
import subprocess,json,hashlib
R=Path(__file__).resolve().parent
S=R.parents[2]/'app-preview/assets/voilog-app-preview-ja-iphone.mp4'
F='/System/Library/Fonts/ヒラギノ角ゴシック W6.ttc'
scenes=[
 dict(start=1,duration=3,crop=[0,1280,886,600],headline='忘れる前に、声でメモ。',step='01  録音'),
 dict(start=4,duration=4,crop=[0,250,886,650],headline='思いついたことを、話す。',step='01  録音'),
 dict(start=9.75,duration=1.5,crop=[0,350,886,650],headline='名前を付けて保存。',step='02  保存'),
 dict(start=12,duration=2.5,crop=[0,210,886,650],headline='録音は、一覧に。',step='02  保存'),
 dict(start=15,duration=5,crop=[0,1230,886,510],headline='あとから、聴き返す。',step='03  再生'),
 dict(start=None,duration=5,headline='そのアイデアを、声で残そう。',step='CTA')]
(R/'edit.json').write_text(json.dumps(scenes,ensure_ascii=False,indent=2))
def txt(s,y,size=56,col='white'):return f"drawtext=fontfile='{F}':text='{s}':fontcolor={col}:fontsize={size}:x=(w-tw)/2:y={y}"
def run(args):subprocess.run(['ffmpeg','-y','-v','error']+args,check=True)
parts=[]
for i,s in enumerate(scenes):
 out=R/f'part-{i}.mp4';parts.append(out)
 if s['start'] is None:
  args=['-f','lavfi','-i',f"color=c=0x101D30:s=1080x1920:r=30:d={s['duration']}"]
  vf=','.join([txt(s['headline'],420,52),txt('シンプル録音',720,90),txt('App Storeで',1020,50),txt('「シンプル録音」を検索',1100,58),txt('VoiLog  /  iPhone・iPad',1260,34,'0xB8CADB')])
 else:
  args=['-ss',str(s['start']),'-i',str(S)]
  x,y,w,h=s['crop'];scaledh=round(h*936/w/2)*2;top=(1920-scaledh)//2
  vf=','.join([f'fps=30:start_time=0,crop={w}:{h}:{x}:{y},scale=936:{scaledh}:flags=lanczos',f'pad=1080:1920:72:{top}:color=0x101D30','setsar=1',txt(s['step'],280,32,'0x8FB5D7'),txt(s['headline'],370,62),txt('実操作の一部を拡大表示',1530,30,'0xB8CADB'),txt('広告非表示はプレミアム',1590,32,'0xB8CADB')])
 run(args+['-t',str(s['duration']),'-vf',vf,'-an','-c:v','libx264','-threads','4','-crf','18','-pix_fmt','yuv420p',str(out)])
(R/'concat.txt').write_text(''.join(f"file '{p.name}'\n" for p in parts))
run(['-f','concat','-safe','0','-i',str(R/'concat.txt'),'-f','lavfi','-i','anullsrc=r=48000:cl=stereo','-t','21','-c:v','libx264','-threads','4','-crf','18','-pix_fmt','yuv420p','-profile:v','high','-level:v','4.1','-r','30','-c:a','aac','-b:a','128k','-movflags','+faststart',str(R/'voilog-social-ja-quality-v2.mp4')])
run(['-ss','0.5','-i',str(R/'voilog-social-ja-quality-v2.mp4'),'-frames:v','1',str(R/'poster.png')])
for p in parts:p.unlink()
(R/'concat.txt').unlink()
