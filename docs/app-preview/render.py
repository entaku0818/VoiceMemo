#!/usr/bin/env python3
"""Render real simulator footage using edit.json; requires ffmpeg/ffprobe."""
import json, pathlib, subprocess, sys
ROOT = pathlib.Path(__file__).resolve().parent
cfg = json.loads((ROOT / 'edit.json').read_text())
source = pathlib.Path(sys.argv[1]) if len(sys.argv)>1 else ROOT / cfg['source']
font = '/System/Library/Fonts/ヒラギノ角ゴシック W6.ttc'
parts=[]
for i, scene in enumerate(cfg['scenes']):
    out=ROOT/'assets'/f'part-{i}.mp4'
    caption=ROOT/'assets'/f'caption-{i}.txt'
    caption.write_text(scene['caption'])
    vf=(f"fps=30:start_time=0,scale=886:1920:flags=lanczos,setsar=1,zscale=p=bt709:t=bt709:m=bt709,"
        f"drawbox=x=22:y={scene['caption_y']}:w=842:h={scene.get('caption_height',158)}:color=0x122135@0.94:t=fill,"
        f"drawtext=fontfile='{font}':textfile='{caption}':fontcolor=white:fontsize=42:"
        f"x=(w-tw)/2:y={scene['caption_y']+24},"
        f"drawtext=fontfile='{font}':text='広告非表示はプレミアム':fontcolor=0xD5DFEA:fontsize=26:x=(w-tw)/2:y={scene['caption_y']+105}")
    subprocess.run(['ffmpeg','-y','-v','warning','-ss',str(scene['start']),'-i',str(source),
        '-t',str(scene['duration']),'-vf',vf,'-an','-c:v','libx264','-threads','4','-preset','medium',
        '-profile:v','high','-level:v','4.0','-pix_fmt','yuv420p','-b:v','10500k',
        '-minrate','10500k','-maxrate','10500k','-bufsize','24000k','-x264-params','nal-hrd=cbr:force-cfr=1',str(out)],check=True)
    parts.append(out)
concat=ROOT/'assets/concat.txt'
concat.write_text(''.join(f"file '{p}'\n" for p in parts))
final=ROOT/'assets/voilog-app-preview-ja-iphone.mp4'
subprocess.run(['ffmpeg','-y','-v','warning','-f','concat','-safe','0','-i',str(concat),
    '-f','lavfi','-i','anullsrc=r=48000:cl=stereo','-map','0:v','-map','1:a',
    '-vf','setpts=N/(30*TB)', '-r','30','-fps_mode','cfr','-c:v','libx264','-threads','4','-preset','medium','-profile:v','high','-level:v','4.0','-pix_fmt','yuv420p','-b:v','11500k','-minrate','11500k','-maxrate','11500k','-bufsize','23000k','-x264-params','nal-hrd=cbr:force-cfr=1','-video_track_timescale','30000','-c:a','aac','-b:a','256k','-t',str(sum(s['duration'] for s in cfg['scenes'])),'-movflags','+faststart',str(final)],check=True)
subprocess.run(['ffmpeg','-y','-v','warning','-ss','5','-i',str(final),'-frames:v','1',str(ROOT/'assets/poster-5s.png')],check=True)
probe=subprocess.check_output(['ffprobe','-v','error','-show_format','-show_streams','-of','json',str(final)])
(ROOT/'evidence/ffprobe.json').write_bytes(probe)
print(final)
