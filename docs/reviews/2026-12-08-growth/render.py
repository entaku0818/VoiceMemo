"""Review-only JA screenshot composition; never writes upload directories."""
from pathlib import Path
import sys,json,hashlib
from PIL import Image,ImageDraw,ImageFont
ROOT=Path(__file__).resolve().parents[3]
OUT=Path(__file__).resolve().parent
sys.path.insert(0,str(ROOT/'fastlane/hero_screenshot'))
import compose

compose.COPY['ja']['recorder']=('さっと録って、','あとで活かす')
hero=compose.v5('ja').convert('RGB')
hero.save(OUT/'01-record.png')
# Retain existing rendered app UI; replace only promotional heading/chips.
plans=[('02-listen.png','1_APP_IPHONE_67_1.png',('発声・プレゼン練習を','録って、聴き返す'),['速度を変えて確認','A-Bリピート','繰り返し練習']),('03-review.png','6_APP_IPHONE_67_6.png',('会話や会議の内容を','文字でも振り返る'),['文字起こし','内容を確認','テキスト共有'])]
for target,source,lines,chips in plans:
 im=Image.open(ROOT/'fastlane/screenshots/ja'/source).convert('RGB'); assert im.size==(1320,2868)
 # Background is horizontal uniform in this header region; preserve its vertical gradient.
 d=ImageDraw.Draw(im)
 for y in range(120,700):d.line((0,y,1319,y),fill=im.getpixel((0,y)))
 for y,line,color,size in [(245,lines[0],compose.INK,100),(390,lines[1],compose.PURPLE,110)]:
  font=compose.fit(d,line,compose.FONT_HEAVY,size,1180);assert d.textlength(line,font=font)<=1180
  compose.centered(d,y,line,font,color)
 font=ImageFont.truetype(compose.FONT_BOLD,32)
 label='　　'.join(chips);compose.centered(d,625,label,font,compose.PURPLE)
 if target=='03-review.png':
  compose.centered(d,720,'文字起こしの利用条件は説明欄・アプリ内をご確認ください',ImageFont.truetype(compose.FONT_BOLD,28),compose.INK)
 im.save(OUT/target)
files=['01-record.png','02-listen.png','03-review.png']
sheet=Image.new('RGB',(1050,810),'#efedf6')
for i,f in enumerate(files):
 im=Image.open(OUT/f);im.thumbnail((340,745));sheet.paste(im,(i*350+5,45))
sheet.save(OUT/'contact-sheet.jpg',quality=92)
manifest=[]
for f in files:
 p=OUT/f;im=Image.open(p);im.verify(); im=Image.open(p)
 assert im.size==(1320,2868) and im.mode=='RGB'
 manifest.append({'file':f,'size':list(im.size),'mode':im.mode,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()})
(OUT/'validation.json').write_text(json.dumps({'status':'passed','scope':'3 JA iPhone review PNGs; no upload','images':manifest},indent=2)+'\n')
print('PASS: 3 RGB PNGs, 1320x2868; contact sheet generated')
