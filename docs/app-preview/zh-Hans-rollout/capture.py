#!/usr/bin/env python3
import datetime,json,pathlib,signal,subprocess
ROOT=pathlib.Path(__file__).resolve().parent
UDID='01E26842-E3FE-4883-93EF-E3C6CD5C1A30'
OUT=ROOT/'work/capture-2';OUT.mkdir(parents=True,exist_ok=True)
run=next(pathlib.Path('/tmp/voilog-zh-harness-build/Build/Products').glob('*.xctestrun'))
with (OUT/'record.log').open('w') as rlog,(OUT/'test.log').open('w') as tlog:
 start=datetime.datetime.now(datetime.timezone.utc).isoformat()
 recorder=subprocess.Popen(['xcrun','simctl','io',UDID,'recordVideo','--codec=h264','--force',str(OUT/'raw.mov')],stdout=rlog,stderr=subprocess.STDOUT)
 try:
  test=subprocess.run(['xcodebuild','test-without-building','-xctestrun',str(run),'-destination','platform=iOS Simulator,id='+UDID,'-parallel-testing-enabled','NO','-only-testing:PreviewCaptureTests/CaptureTests/testCapture','-resultBundlePath',str(OUT/'capture.xcresult')],stdout=tlog,stderr=subprocess.STDOUT)
 finally:
  recorder.send_signal(signal.SIGINT);recorder.wait(timeout=30)
(OUT/'capture.json').write_text(json.dumps({'capture_start_utc':start,'simulator':UDID,'test_exit':test.returncode,'record_exit':recorder.returncode},indent=2)+'\n')
print(OUT)
raise SystemExit(test.returncode)
