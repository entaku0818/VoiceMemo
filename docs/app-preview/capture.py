#!/usr/bin/env python3
"""Run opt-in XCTest against a dedicated simulator while capturing actual pixels."""
import argparse, datetime, json, pathlib, plistlib, signal, subprocess
p=argparse.ArgumentParser()
p.add_argument('--udid',required=True)
p.add_argument('--products',default='/tmp/voilog-icon-build/Build/Products')
p.add_argument('--output',default='/tmp/voilog-app-preview-capture')
a=p.parse_args()
products=pathlib.Path(a.products)
out=pathlib.Path(a.output); out.mkdir(parents=True,exist_ok=True)
xctest=next(products.glob('VoiLog_*.xctestrun'))
config=plistlib.loads(xctest.read_bytes())
for c in config['TestConfigurations']:
 for t in c['TestTargets']:
  if t.get('IsUITestBundle'):
   t.setdefault('EnvironmentVariables',{})['VOILOG_CAPTURE_PREVIEW']='1'
run=products/'Preview.xctestrun'; run.write_bytes(plistlib.dumps(config))
raw=out/'raw.mov'
with (out/'record.log').open('w') as recordlog, (out/'test.log').open('w') as testlog:
 start=datetime.datetime.now(datetime.timezone.utc).isoformat()
 record=subprocess.Popen(['xcrun','simctl','io',a.udid,'recordVideo','--codec=h264','--force',str(raw)],stdout=recordlog,stderr=subprocess.STDOUT)
 try:
  test=subprocess.run(['xcodebuild','test-without-building','-xctestrun',str(run),'-destination',f'platform=iOS Simulator,id={a.udid}',
   '-parallel-testing-enabled','NO','-only-testing:VoiLogUITests/AppPreviewCaptureUITests','-resultBundlePath',str(out/'capture.xcresult')],stdout=testlog,stderr=subprocess.STDOUT)
 finally:
  record.send_signal(signal.SIGINT)
  record.wait(timeout=30)
(out/'capture.json').write_text(json.dumps({'capture_start_utc':start,'simulator':a.udid,'test_exit':test.returncode,'record_exit':record.returncode,'raw':str(raw)},indent=2))
print(raw)
raise SystemExit(test.returncode)
