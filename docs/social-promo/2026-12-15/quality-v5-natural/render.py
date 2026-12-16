#!/usr/bin/env python3
from pathlib import Path
import subprocess,json,hashlib
R=Path(__file__).resolve().parent
rows=json.loads((R/'narration.json').read_text())
def run(a):return subprocess.run(['ffmpeg','-y','-v','error']+a,check=True,capture_output=True)
tracks=[]
for i,row in enumerate(rows):
 # Preserve voice timing and pitch. Never trim spoken content to fit.
 lead=0.75 if i==0 else 0
 end=3.55 if i==0 else row['duration']
 active=end-lead
 assert active<=row['slot']-.08, f"Regenerate shorter sentence: {row}"
 out=R/f'aligned-{i}.wav'
 run(['-ss',str(lead),'-to',str(end),'-i',str(R/row['path']),'-af',f"highpass=f=65,afade=t=in:d=0.015,afade=t=out:st={max(0,active-.035)}:d=0.035,apad,atrim=duration={row['slot']}",'-ar','48000','-ac','2',str(out)])
 tracks.append(out)
args=[]
for p in tracks:args+=['-i',str(p)]
run(args+['-filter_complex',''.join(f'[{i}:a]' for i in range(5))+'concat=n=5:v=0:a=1,loudnorm=I=-16:TP=-1.5:LRA=7[a]','-map','[a]','-ar','48000',str(R/'narration.wav')])
out=R/'voilog-social-ja-quality-v5-natural.mp4'
run(['-i',str(R.parent/'quality-v3-icon/voilog-social-ja-quality-v3-icon.mp4'),'-i',str(R/'narration.wav'),'-map','0:v','-map','1:a','-c:v','copy','-c:a','aac','-b:a','256k','-t','21','-movflags','+faststart',str(out)])
run(['-i',str(out),'-f','null','-'])
p=json.loads(subprocess.check_output(['ffprobe','-v','error','-show_streams','-show_format','-of','json',str(out)]));(R/'ffprobe.json').write_text(json.dumps(p,indent=2));assert p['streams'][0]['nb_frames']=='630'
log=subprocess.run(['ffmpeg','-hide_banner','-i',str(out),'-af','loudnorm=I=-16:TP=-1.5:LRA=7:print_format=json','-f','null','-'],capture_output=True,check=True).stderr;(R/'loudness.log').write_bytes(log)
(R/'validation.json').write_text(json.dumps({'duration':21,'full_decode':'PASS','voice_timing':'all sentences fit slots without speed-up','video':'stream copied unchanged from v3','sha256':hashlib.sha256(out.read_bytes()).hexdigest()},indent=2))
