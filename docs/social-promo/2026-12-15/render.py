#!/usr/bin/env python3
"""Re-edit the retained real capture; ffmpeg + macOS Japanese font required."""
from pathlib import Path
import subprocess,json,hashlib
R=Path(__file__).resolve().parent
S=R.parents[1]/'app-preview/assets/voilog-app-preview-ja-iphone.mp4'
F='/System/Library/Fonts/ヒラギノ角ゴシック W6.ttc'
def text(s,y,size=48,color='white',enable=None):
    # Fixed editorial text, no external interpolation.
    return f"drawtext=fontfile='{F}':text='{s}':fontcolor={color}:fontsize={size}:x=(w-tw)/2:y={y}"+(f":enable='{enable}'" if enable else '')
def run(args): subprocess.run(['ffmpeg','-y','-v','error']+args,check=True)
filters=['scale=700:1516:flags=lanczos','pad=1080:1920:190:210:color=0x101D30','setsar=1',
text('思いついたこと、忘れる前に。',80,54,enable='lt(t,2.5)'),
text('声のメモで、残しておこう。',80,54,enable='between(t,2.5,8.5)'),
text('名前を付ければ、あとで探せる。',80,50,enable='between(t,8.5,15)'),
text('保存した声を、すぐ聴き返す。',80,52,enable='gte(t,15)'),
text('シンプル録音  /  VoiLog',1765,43),text('実操作デモ • 広告非表示はプレミアム',1830,29,'0xBCCBDD')]
run(['-i',str(S),'-t','20','-vf',','.join(filters),'-an','-r','30','-c:v','libx264','-pix_fmt','yuv420p','-crf','20',str(R/'body.mp4')])
end=[text('そのアイデアを、声で残そう。',540,54),text('シンプル録音',760,88),text('ボイスレコーダー・文字起こし',890,44),text('App Storeで「シンプル録音」を検索',1140,44),text('VoiLog  /  iPhone・iPad',1240,35,'0xBCCBDD')]
run(['-f','lavfi','-i','color=c=0x101D30:s=1080x1920:r=30:d=4','-vf',','.join(end),'-an','-c:v','libx264','-pix_fmt','yuv420p','-crf','20',str(R/'end.mp4')])
(R/'concat.txt').write_text("file 'body.mp4'\nfile 'end.mp4'\n")
run(['-f','concat','-safe','0','-i',str(R/'concat.txt'),'-f','lavfi','-i','anullsrc=r=48000:cl=stereo','-t','24','-c:v','libx264','-profile:v','high','-level:v','4.1','-pix_fmt','yuv420p','-crf','20','-r','30','-c:a','aac','-b:a','128k','-movflags','+faststart',str(R/'voilog-social-ja.mp4')])
run(['-ss','3','-i',str(R/'voilog-social-ja.mp4'),'-frames:v','1',str(R/'poster.png')])
probe=subprocess.check_output(['ffprobe','-v','error','-show_streams','-show_format','-of','json',str(R/'voilog-social-ja.mp4')]);(R/'ffprobe.json').write_bytes(probe)
for name in ['body.mp4','end.mp4','concat.txt']: (R/name).unlink()
print(hashlib.sha256(S.read_bytes()).hexdigest())
