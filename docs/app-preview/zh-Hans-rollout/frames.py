#!/usr/bin/env python3
"""Extract 4fps timeline sheets and selected full-size frames for visual QA."""
import pathlib, subprocess
from PIL import Image, ImageDraw, ImageFont
r=pathlib.Path(__file__).resolve().parent
frames=r/'work/qa-frames'; frames.mkdir(exist_ok=True)
v=r/'assets/voilog-zh-Hans-lecture-iphone.mp4'
subprocess.run(['ffmpeg','-y','-v','error','-i',str(v),'-vf','fps=4,scale=222:480','-vsync','vfr',str(frames/'%03d.jpg')],check=True)
shots=sorted(frames.glob('*.jpg'))
font=ImageFont.truetype('/System/Library/Fonts/ヒラギノ角ゴシック W4.ttc',14)
for page in range((len(shots)+19)//20):
 sheet=Image.new('RGB',(5*242,4*520),'#e5eaf0'); d=ImageDraw.Draw(sheet)
 for j,p in enumerate(shots[page*20:(page+1)*20]):
  x=(j%5)*242+10;y=(j//5)*520+10
  sheet.paste(Image.open(p),(x,y));d.text((x,y+484),f'{(page*20+j)/4:.2f}s',font=font,fill='#122135')
 sheet.save(r/'evidence'/f'timeline-{page+1}.jpg',quality=92)
for t in [0,3,5,8,10,12,14,16,18,20,22,23.75]:
 subprocess.run(['ffmpeg','-y','-v','error','-ss',str(t),'-i',str(v),'-frames:v','1',str(r/'evidence'/f'frame-{t:05.2f}.png')],check=True)
print(f'{len(shots)} timeline frames extracted')
