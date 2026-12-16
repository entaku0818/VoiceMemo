#!/usr/bin/env python3
"""Requires the existing local VoiceYourText VoxCPM2 MLX runtime, offline."""
import sys,json,os
from pathlib import Path
R=Path(__file__).resolve().parent
sys.path.insert(0,'/Users/entaku/repository/VoiceYourText/tools/voice-design-lab')
from voice_lab import VoiceLab
lab=VoiceLab()
lines=[(0,3,'忘れる前に、声でメモ。'),(3,4,'思いついたことを、話して残す。'),(7,4,'名前を付けて、保存。'),(11,5,'あとから、すぐに聴き返せます。'),(16,5,'アップストアで、シンプル録音と検索。')]
records=[]
for i,(start,slot,text) in enumerate(lines):
 p=R/f'natural-{i}.wav'
 dur,elapsed=lab.render(text,p,reference=R/'synthetic-reference.wav',seed=71)
 records.append(dict(start=start,slot=slot,text=text,duration=dur,generation_seconds=elapsed,path=p.name))
 print(json.dumps(records[-1],ensure_ascii=False),flush=True)
(R/'narration.json').write_text(json.dumps(records,ensure_ascii=False,indent=2))
