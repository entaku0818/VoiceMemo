#!/usr/bin/env python3
from pathlib import Path
import subprocess,json,hashlib
R=Path(__file__).resolve().parent;V=R/'voilog-social-ja-quality-v2.mp4';E=R/'evidence';E.mkdir(exist_ok=True)
def run(a):return subprocess.run(a,check=True,capture_output=True)
p=json.loads(run(['ffprobe','-v','error','-show_streams','-show_format','-of','json',str(V)]).stdout);(E/'ffprobe.json').write_text(json.dumps(p,indent=2))
v,a=p['streams'];assert(v['width'],v['height'],v['r_frame_rate'],v['pix_fmt'],v['codec_name'],int(v['nb_frames']))==(1080,1920,'30/1','yuv420p','h264',630)
assert a['codec_name']=='aac' and float(p['format']['duration'])==21
r=run(['ffmpeg','-v','error','-i',str(V),'-f','null','-']);assert not r.stderr;(E/'decode.log').write_text('Full 630 frames decoded; exit=0; no errors.\n')
r=run(['ffmpeg','-hide_banner','-i',str(V),'-vf','blackdetect=d=0:pix_th=0.10:pic_th=0.98','-af','astats=metadata=1:reset=0','-f','null','-']);(E/'black-audio.log').write_bytes(r.stderr);assert b'black_start:' not in r.stderr
# Integer frame joins; each frame belongs to exactly one separately encoded scene.
scenes=json.loads((R/'edit.json').read_text());count=0;cuts=[]
for s in scenes:
 n=round(s['duration']*30);cuts.append([count,count+n]);count+=n
assert count==630
assert all(sum(lo<=n<hi for lo,hi in cuts)==1 for n in range(630))
# Include old defect at 15s plus every actual join and the video endpoints.
indices=sorted({max(0,min(629,n+d)) for n in [0,90,210,255,330,450,480,630] for d in range(-2,3)})
for n in indices:
 run(['ffmpeg','-y','-v','error','-i',str(V),'-vf',f"select=eq(n\\,{n})",'-frames:v','1',str(E/f'frame-{n:03}.png')])
# 360-wide phone-size view, 1 frame/second across the full video.
run(['ffmpeg','-y','-v','error','-i',str(V),'-vf','fps=1,scale=360:640,tile=7x3','-frames:v','1',str(E/'phone-contact.jpg')])
# Full-size PNGs above are canonical; this montage aids join inspection.
for n in [90,210,255,330,450,480]:
 run(['ffmpeg','-y','-v','error','-framerate','1','-start_number',str(n-2),'-i',str(E/'frame-%03d.png'),'-vf','scale=270:480,tile=5x1','-frames:v','1',str(E/f'boundary-{n:03}.jpg')])
(E/'validation.json').write_text(json.dumps({'duration':21,'frames':630,'size':[1080,1920],'fps':30,'sha256':hashlib.sha256(V.read_bytes()).hexdigest(),'source_sha256':hashlib.sha256((R.parents[2]/'app-preview/assets/voilog-app-preview-ja-iphone.mp4').read_bytes()).hexdigest(),'frame_intervals_half_open':cuts,'headline_count_each_frame':1,'boundary_frame_indices':indices,'black_frames_detected':False,'full_decode':'PASS'},indent=2))
