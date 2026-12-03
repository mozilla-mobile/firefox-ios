#!/usr/bin/env python3
"""Export E03 results and correlate bounded test/app clock intervals.
Usage: python3 collect-e03-results.py RESULT_DIRECTORY
No timing result is an internal XCTest snapshot timestamp or a frame-rate measurement.
"""
from pathlib import Path
import json,subprocess,sys,shutil,statistics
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
 observations=[]
 for a in groups.get(tid,{}).get('attachments',[]):
  src=out/'attachments'/a['exportedFileName'];human=a['suggestedHumanReadableName']
  if human.startswith('E03-') and src.suffix=='.json':observations.append(json.loads(src.read_text()))
  if human.startswith('E03-') and src.suffix=='.png':shutil.copy2(src,out/(human.split('_0_',1)[0]+'.png'))
 analysis={}
 if observations:
  o=observations[0];events=o['receipt'].get('events',[]);bounds=o['boundaries']
  taps=[x for x in events if x['kind']=='tap-handler'];configs=[x for x in events if x['kind']=='configure']
  try:old=int(o['capturedValue'].split(':')[1])
  except (ValueError,IndexError):old=None
  steps=[x for x in events if x['kind']=='burst-step'];gaps=[(b['appUptime']-a['appUptime'])*1000 for a,b in zip(steps,steps[1:])]
  after=next((x for x in events if x.get('command')=='after-observation'),None)
  requests=[b for b in bounds if 'testSend' in b]
  offset=None
  if requests:
   offset=[max(b['appUptime']-b['testReceive'] for b in requests),min(b['appUptime']-b['testSend'] for b in requests)]
   assert offset[0]<=offset[1], 'Inconsistent cross-process clock bracket'
  actionBegin=next(b['testUptime'] for b in bounds if b['name']=='action.begin');actionEnd=next(b['testUptime'] for b in bounds if b['name']=='action.returned')
  definitelyInside=[];possiblyInside=[]
  if offset:
   for x in events:
    if x['kind']!='replace-squares-begin':continue
    lo=x['appUptime']-offset[1];hi=x['appUptime']-offset[0]
    if lo>=actionBegin and hi<=actionEnd:definitelyInside.append(x['sequence'])
    elif hi>=actionBegin and lo<=actionEnd:possiblyInside.append(x['sequence'])
  firstTap=taps[0] if taps else None
  beforeTap=[x for x in events if after and firstTap and after['sequence']<x['sequence']<firstTap['sequence']]
  injectedEnds=[x for x in beforeTap if x['kind']=='injected-reload-end']
  analysis={'replacementPassesAfterObservationBeforeRecipient':sum(x['kind']=='replace-squares-begin' for x in beforeTap),
            'replacementPassesAfterRecipient':sum(x['kind']=='replace-squares-begin' and firstTap is not None and x['sequence']>firstTap['sequence'] for x in events),
            'capturedViewDetachedBeforeTap':any(x['kind']=='window-change' and x.get('generation')==old and x.get('attached')==False for x in beforeTap),
            'lastInjectedReloadEndToTapMs':(firstTap['appUptime']-injectedEnds[-1]['appUptime'])*1000 if firstTap and injectedEnds else None,
            'capturedGeneration' :old,'tapRecipients':taps,'tapUsedNewGeneration':bool(taps and old is not None and taps[0]['generation']!=old),'snapshotValueUnchanged':o['capturedValue']==o['capturedValueAfterAction'],'configuredObjectCount':len({x['generation'] for x in configs}),'replacementPasses':sum(x['kind']=='replace-squares-begin' for x in events),'menuStateCallbacks':sum(x['kind']=='menu-new-state' for x in events),'injectedReloads':sum(x['kind']=='injected-reload-begin' for x in events),'burstSteps':len(steps),'burstAllExecuted':bool(steps) and all(x['executed'] for x in steps),'actualBurstStepSpacingMs':gaps,'clockOffsetAppMinusTestSeconds':offset,'replacementPassesDefinitelyInsideAction':definitelyInside,'replacementPassesPossiblyInsideAction':possiblyInside,'actionCallElapsedMs':(actionEnd-actionBegin)*1000,'afterObservationMarkerToTapMs':(taps[0]['appUptime']-after['appUptime'])*1000 if taps and after else None}
  injectedCase=o['mode'] in ['named-replacement','captured-coordinate','burst']
  conditions=(not injectedCase or (analysis['capturedViewDetachedBeforeTap'] and
              analysis['replacementPassesAfterObservationBeforeRecipient']>=1 and analysis['tapUsedNewGeneration']))
  if o['mode']=='burst':conditions=conditions and analysis['burstSteps']==9 and analysis['burstAllExecuted']
  analysis['experimentalConditionsEstablished']=conditions
 results.append({'test':tid,'details':detail,'observations':observations,'analysis':analysis})
(out/'measurements.json').write_text(json.dumps({'experiment':'E03','version':1,'cases':sorted(results,key=lambda x:x['test'])},indent=2)+'\n')
for c in results:print(c['test'],c['details']['testResult'],json.dumps(c['analysis']))
