#!/usr/bin/env python3
from pathlib import Path
import subprocess,json,hashlib
R=Path(__file__).resolve().parent
src=R.parent/'quality-v2/voilog-social-ja-quality-v2.mp4'
out=R/'voilog-social-ja-quality-v3-icon.mp4'
def run(a):return subprocess.run(['ffmpeg','-y','-v','error']+a,check=True,capture_output=True)
# 16s = frame480. Icon appears only on CTA, with no shared boundary.
run(['-i',str(src),'-i',str(R/'app-icon.png'),'-filter_complex',"[1:v]scale=200:200:flags=lanczos[icon];[0:v][icon]overlay=440:490:enable='gte(n,480)':eof_action=repeat",'-map','0:a','-c:v','libx264','-threads','4','-crf','18','-pix_fmt','yuv420p','-profile:v','high','-level:v','4.1','-c:a','copy','-movflags','+faststart',str(out)])
run(['-ss','17','-i',str(out),'-frames:v','1',str(R/'poster.png')])
p=json.loads(subprocess.check_output(['ffprobe','-v','error','-show_streams','-show_format','-of','json',str(out)]));(R/'ffprobe.json').write_text(json.dumps(p,indent=2))
assert p['streams'][0]['nb_frames']=='630'
run(['-i',str(out),'-f','null','-'])
for n in [478,479,480,481,482,629]:run(['-i',str(out),'-vf',f'select=eq(n\\,{n})','-frames:v','1',str(R/f'frame-{n}.png')])
(R/'validation.json').write_text(json.dumps({'sha256':hashlib.sha256(out.read_bytes()).hexdigest(),'frames':630,'duration':21,'full_decode':'PASS','icon_frame_interval':'[480,630)','icon_source':'ios/VoiLog/Assets.xcassets/AppIcon.appiconset/1024.png'},indent=2))
