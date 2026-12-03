#!/usr/bin/env python3
"""Local-only Simplified Chinese preview from actual Chinese UI capture."""
import json,pathlib,subprocess
ROOT=pathlib.Path(__file__).resolve().parent; cfg=json.loads((ROOT/'edit.json').read_text())
OUT=ROOT/'assets';OUT.mkdir(exist_ok=True);WORK=ROOT/'work';WORK.mkdir(exist_ok=True)
font='/System/Library/Fonts/Hiragino Sans GB.ttc'
for i,s in enumerate(cfg['scenes']):
 text=WORK/f'caption-{i}.txt';text.write_text(s['caption'])
 vf=(f"fps=30:start_time=0,scale=886:1920:flags=lanczos,setsar=1,zscale=p=bt709:t=bt709:m=bt709,"
 f"drawbox=x=22:y={s['y']}:w=842:h={s.get('height',158)}:color=0x122135@0.94:t=fill,"
 f"drawtext=fontfile='{font}':textfile='{text}':fontcolor=white:fontsize=42:x=(w-tw)/2:y={s['y']+24},"
 f"drawtext=fontfile='{font}':text='无广告界面需高级版':fontcolor=0xD5DFEA:fontsize=26:x=(w-tw)/2:y={s['y']+105},tpad=stop_mode=clone:stop_duration=30")
 subprocess.run(['ffmpeg','-y','-v','error','-ss',str(s['start']),'-i',str(ROOT/cfg['source']),'-vf',vf,'-frames:v',str(round(s['duration']*30)),'-an','-c:v','libx264','-threads','2','-preset','veryfast','-crf','16','-pix_fmt','yuv420p',str(WORK/f'part-{i}.mp4')],check=True)
concat=WORK/'concat.txt';concat.write_text(''.join(f"file '{WORK/f'part-{i}.mp4'}'\n" for i in range(len(cfg['scenes']))))
final=OUT/'voilog-zh-Hans-lecture-iphone.mp4'
subprocess.run(['ffmpeg','-y','-v','error','-f','concat','-safe','0','-i',str(concat),'-f','lavfi','-i','anullsrc=r=48000:cl=stereo','-map','0:v','-map','1:a','-vf','setpts=N/(30*TB)','-r','30','-fps_mode','cfr','-c:v','libx264','-threads','2','-preset','medium','-profile:v','high','-level:v','4.0','-pix_fmt','yuv420p','-b:v','11500k','-minrate','11500k','-maxrate','11500k','-bufsize','23000k','-x264-params','nal-hrd=cbr:force-cfr=1','-video_track_timescale','30000','-c:a','aac','-b:a','256k','-t','24','-movflags','+faststart',str(final)],check=True)
for t in [5,18]:
 subprocess.run(['ffmpeg','-y','-v','error','-ss',str(t),'-i',str(final),'-frames:v','1','-update','1',str(OUT/f'poster-{t}s.png')],check=True)
print(final)
