#!/usr/bin/env python3
from PIL import Image, ImageDraw, ImageFont
from pathlib import Path
ROOT=Path(__file__).resolve().parent
font=ImageFont.truetype('/System/Library/Fonts/Hiragino Sans GB.ttc',22)
shots=[(1,'准备录音'),(4,'开始录音'),(8,'命名保存'),(11,'保存到列表'),(16,'设置A-B'),(21,'0.5倍复习')]
s=Image.new('RGB',(960,1470),'#edf1f7');d=ImageDraw.Draw(s)
for i,(t,label) in enumerate(shots):
 x=i%3*320+10;y=i//3*735+46
 s.paste(Image.open(ROOT/'work'/f'story-{t}.png'),(x,y))
 d.text((x,y-35),f'{t}s  {label}',font=font,fill='#142438')
s.save(ROOT/'assets/storyboard.jpg',quality=94)

# Compare actual stable frames; avoid the speed-button crossfade.
import subprocess
subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-ss','21','-i',str(ROOT/'assets/voilog-zh-Hans-lecture-iphone.mp4'),'-frames:v','1',str(ROOT/'work/compare-21.png')],check=True)
canvas=Image.new('RGB',(1080,840),'#edf1f7');draw=ImageDraw.Draw(canvas)
items=[(ROOT.parent/'assets/poster-5s.png','JA / existing - unchanged'),(ROOT/'assets/poster-5s.png','zh-Hans / recording'),(ROOT/'work/compare-21.png','zh-Hans / A-B + 0.5x')]
for i,(path,label) in enumerate(items):
 im=Image.open(path).convert('RGB');im.thumbnail((340,737))
 canvas.paste(im,(i*360+10,58));draw.text((i*360+14,18),label,font=font,fill='#142438')
canvas.save(ROOT/'assets/comparison.jpg',quality=94)
