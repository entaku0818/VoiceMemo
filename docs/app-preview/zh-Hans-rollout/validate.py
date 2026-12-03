#!/usr/bin/env python3
import json, pathlib, subprocess, hashlib
root=pathlib.Path(__file__).resolve().parent
video=root/'assets/voilog-zh-Hans-lecture-iphone.mp4'
p=json.loads(subprocess.check_output(['ffprobe','-v','error','-show_streams','-show_format','-of','json',str(video)]))
v=next(s for s in p['streams'] if s['codec_type']=='video')
a=next(s for s in p['streams'] if s['codec_type']=='audio')
checks={
'duration_24_seconds':float(p['format']['duration'])==24,
'under_500MB':int(p['format']['size'])<500000000,
'accepted_portrait_resolution':(v['width'],v['height'])==(886,1920),
'h264_high_level4':v['codec_name']=='h264' and v['profile']=='High' and v['level']<=40,
'progressive':v['field_order']=='progressive',
'30fps_720frames':v['r_frame_rate']=='30/1' and v['avg_frame_rate']=='30/1' and v['nb_frames']=='720',
'yuv420p':v['pix_fmt']=='yuv420p',
'video_10_to_12_Mbps':10000000<=int(v['bit_rate'])<=12000000,
'aac_stereo_48k':a['codec_name']=='aac' and a['channels']==2 and a['sample_rate']=='48000',
'enabled_tracks':all(s['disposition']['default']==1 for s in (v,a)),
}
decode=subprocess.run(['ffmpeg','-v','error','-i',str(video),'-f','null','-'],capture_output=True,text=True)
checks['full_decode']=decode.returncode==0 and not decode.stderr
result={'checks':checks,'passed':all(checks.values()),'sha256':hashlib.sha256(video.read_bytes()).hexdigest(), 'decode_stderr':decode.stderr,'audio_note':'意図した無音。AACの指定は256kbpsだが、無音フレームの実ビットレートは下がる。'}
(root/'evidence/validation.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
print(json.dumps(result,ensure_ascii=False,indent=2))
assert result['passed']
