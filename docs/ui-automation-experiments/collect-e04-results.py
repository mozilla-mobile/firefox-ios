#!/usr/bin/env python3
"""Collect E04 actual XCTest order, phase contracts and real teardown receipts.
Usage: python3 collect-e04-results.py RESULT_DIRECTORY
A deliberately failed body is expected evidence, not a passing test or cleanup defect.
"""
from pathlib import Path
import json,subprocess,sys,shutil,re
out=Path(sys.argv[1]).resolve();bundle=out/'results.xcresult'
def export(kind,name,test=None):
 args=['xcrun','xcresulttool','get','test-results',kind,'--path',str(bundle)]
 if test:args+=['--test-id',test]
 raw=subprocess.check_output(args);(out/name).write_bytes(raw);return json.loads(raw)
def cases(node):
 if isinstance(node,dict):
  if node.get('nodeType')=='Test Case':yield node
  for value in node.values():yield from cases(value)
 elif isinstance(node,list):
  for value in node:yield from cases(value)
groups={x['testIdentifier']:x for x in json.loads((out/'attachments/manifest.json').read_text())};results=[]
for node in cases(export('tests','tests.json')):
 tid=node['nodeIdentifier'];name=tid.split('/')[-1].replace('()','')
 detail=export('test-details',name+'-details.json',tid);export('activities',name+'-activities.json',tid)
 observations=[];lifecycle=[]
 for a in groups.get(tid,{}).get('attachments',[]):
  src=out/'attachments'/a['exportedFileName'];human=a['suggestedHumanReadableName']
  if human.startswith('E04-') and src.suffix=='.json':
   item=json.loads(src.read_text())
   (observations if 'phase' in item else lifecycle).append(item)
  if human.startswith('E04-') and src.suffix=='.png':shutil.copy2(src,out/(human.split('_0_',1)[0]+'.png'))
 results.append({'test':tid,'details':detail,'observations':observations,'lifecycle':lifecycle})
# XCTest event lines provide execution order, not the alphabetic result tree's display order.
log=(out/'run.log').read_text();order=re.findall(r"Test Case '-\[XCUITests.ConfigurationLifecycleExperimentTests (test\w+)\]' started",log)
entries=[entry for c in results for entry in c['lifecycle']]
phase=[o for c in results for o in c['observations']]
checks={'actualOrder':order,'orderedABAEstablished':order[:3]==['test01EnabledThenBodyFailure','test02DisabledFreshInstance','test03EnabledFreshInstance'],
 'distinctTestInstances':len({e['instanceID'] for e in entries})==4,'sameRunnerProcess':len({e['runnerPID'] for e in entries})==1,
 'allFourTeardownsObserved':len(entries)==4,'allObservedTeardownsStoppedApp':len(entries)==4 and all(e['notRunningAfterSuper'] for e in entries),
 'phaseCount':len(phase),'phaseContracts':{o['phase']:o['contractHolds'] for o in phase}}
measurement={'experiment':'E04','runtimeRuns':1,'summary':json.loads((out/'summary.json').read_text()),'checks':checks,'cases':results}
(out/'measurements.json').write_text(json.dumps(measurement,indent=2)+'\n')
print(json.dumps(checks,indent=2))
