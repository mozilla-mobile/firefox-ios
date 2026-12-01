#!/usr/bin/env python3
"""Export E02b per-test results and compact measurements from a completed runner output.
Usage: python3 collect-results.py /path/to/result-directory
The runner already exports attachments and summary; this adds inspectable activity trees.
"""
from pathlib import Path
import json, subprocess, sys, shutil
out=Path(sys.argv[1]).resolve();bundle=out/'results.xcresult'
def export(kind,name,test=None):
 args=['xcrun','xcresulttool','get','test-results',kind,'--path',str(bundle)]
 if test: args+=['--test-id',test]
 raw=subprocess.check_output(args);(out/name).write_bytes(raw);return json.loads(raw)
def cases(node):
 if isinstance(node,dict):
  if node.get('nodeType')=='Test Case':yield node
  for value in node.values():yield from cases(value)
 elif isinstance(node,list):
  for value in node:yield from cases(value)
groups={x['testIdentifier']:x for x in json.loads((out/'attachments/manifest.json').read_text())}
results=[]
for node in cases(export('tests','tests.json')):
 tid=node['nodeIdentifier'];name=tid.split('/')[-1].replace('()','')
 detail=export('test-details',name+'-details.json',tid)
 export('activities',name+'-activities.json',tid)
 observations=[]
 for attachment in groups.get(tid,{}).get('attachments',[]):
  src=out/'attachments'/attachment['exportedFileName'];human=attachment['suggestedHumanReadableName']
  if human.startswith('E02b-') and src.suffix=='.json':observations.append(json.loads(src.read_text()))
  if human.startswith('E02b-') and src.suffix=='.png':shutil.copy2(src,out/(human.split('_0_',1)[0]+'.png'))
 observations.sort(key=lambda x:0 if x['phase']=='baseline-no-override' else 1)
 results.append({'test':tid,'details':detail,'observations':observations})
(out/'measurements.json').write_text(json.dumps({'experiment':'E02b','version':3,'cases':sorted(results,key=lambda x:x['test'])},indent=2)+'\n')
print('\n'.join(f"{c['test']}: {c['details']['testResult']}" for c in results))
