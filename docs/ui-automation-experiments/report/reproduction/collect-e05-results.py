#!/usr/bin/env python3
"""Export E05 natural update traces; counts describe app callbacks, never rendered frames.
Usage: python3 collect-e05-results.py RESULT_DIRECTORY
"""
from pathlib import Path
import json,subprocess,sys,shutil,collections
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
def intersect(a,b):
 x,y,w,h=a;xx,yy,ww,hh=b
 return max(0,min(x+w,xx+ww)-max(x,xx))*max(0,min(y+h,yy+hh)-max(y,yy))
def analyze(o):
 events=o.get('receipt',{}).get('events',[])
 if not o.get('instrumented'):return {'instrumented':False}
 counts=collections.Counter(e['kind'] for e in events);states=[e for e in events if e['kind']=='homepage-state'];applies=[e for e in events if e['kind']=='apply-begin'];complete={e['applyID']:e for e in events if e['kind']=='apply-complete'}
 requests=[b for b in o['boundaries'] if 'testSend' in b]
 offset=[max(b['appUptime']-b['testReceive'] for b in requests),min(b['appUptime']-b['testSend'] for b in requests)] if requests else None
 if offset:assert offset[0]<=offset[1], 'Clock bounds inconsistent'
 statePatterns=collections.Counter((e['action'],','.join(e['changedFields'])) for e in states)
 overlaps=[];generations=collections.defaultdict(set)
 for e in events:
  if e['kind']!='view-inventory':continue
  visible=[v for v in e['views'] if v['attached'] and not v['hiddenByAncestor'] and v['effectiveAlpha']>0.01 and v['frame'][2]>0 and v['frame'][3]>0]
  for v in visible:generations[v['identifier']].add(v['generation'])
  for i,a in enumerate(visible):
   for b in visible[i+1:]:
    if a['identifier']==b['identifier'] and a['generation']!=b['generation'] and intersect(a['frame'],b['frame'])>0:
     overlaps.append({'sequence':e['sequence'],'reason':e['reason'],'identifier':a['identifier'],'generations':[a['generation'],b['generation']],'intersectionArea':intersect(a['frame'],b['frame'])})
 markers=[e for e in events if e['kind']=='test-marker'];cycleMetrics=[]
 for n,c in enumerate(o['cycles']):
  ms=markers[n*4:n*4+4]
  if len(ms)<4:continue
  before,observed,after,cancel=ms
  assert [m['marker'] for m in ms]==['before-observation','after-observation','after-action','after-cancel']
  handler=next((e for e in events if observed['sequence']<e['sequence']<after['sequence'] and e['kind']=='overlay-enter'),None)
  begin=next(b['testUptime'] for b in o['boundaries'] if b['cycle']==c['cycle'] and b['name']=='action.begin');end=next(b['testUptime'] for b in o['boundaries'] if b['cycle']==c['cycle'] and b['name']=='action.returned')
  inside=[e['applyID'] for e in applies if offset and e['appUptime']-offset[1]>=begin and e['appUptime']-offset[0]<=end]
  pre=[e for e in applies if handler and observed['sequence']<e['sequence']<handler['sequence']]
  inventories=[e for e in events if before['sequence']<e['sequence']<cancel['sequence'] and e['kind']=='view-inventory']
  cycleMetrics.append({'cycle':c['cycle'],'contractHolds':c['contractHolds'],'overlayEntriesDuringAction':sum(observed['sequence']<e['sequence']<after['sequence'] and e['kind']=='overlay-enter' for e in events),'outstandingAppliesAtCompletedObservation':sum(e['sequence']<observed['sequence'] and (e['applyID'] not in complete or complete[e['applyID']]['sequence']>observed['sequence']) for e in applies),'applyStartsBeforeOverlayHandler':len(pre),'applyStartsDefinitelyInsideWholeActionCall':inside,'applyStartsDuringCycle':sum(before['sequence']<e['sequence']<cancel['sequence'] for e in applies),'homepageLayoutsDuringCycle':sum(before['sequence']<e['sequence']<cancel['sequence'] and e['kind']=='homepage-layout' for e in events),'afterObservationToOverlayHandlerMs':(handler['appUptime']-observed['appUptime'])*1000 if handler else None,'actionElapsedMs':(end-begin)*1000,'markerSequences':[m['sequence'] for m in ms],'overlayHandlerSequence':handler['sequence'] if handler else None})
 firstMarker=markers[0]['sequence'] if markers else len(events)
 return {'instrumented':True,'eventCounts':dict(counts),'changedNotifications':sum(e['guardAllowsUpdate'] for e in states),'guardBlockedNotifications':sum(not e['guardAllowsUpdate'] for e in states),'statePatterns':[{'action':a,'changedFields':fields.split(',') if fields else [],'count':n} for (a,fields),n in statePatterns.items()],'applyCount':len(applies),'sameSectionsAndItemsApplies':sum(e['sameSections'] and e['sameItems'] for e in applies),'maximumOutstandingApplyCalls':max([e['outstanding'] for e in applies],default=0),'completedApplyCount':len(complete),'incompleteApplyIDs':[e['applyID'] for e in applies if e['applyID'] not in complete],'startupApplyStarts':sum(e['sequence']<firstMarker for e in applies),'firstFiveApplyStartSpanMs':(applies[4]['appUptime']-applies[0]['appUptime'])*1000 if len(applies)>=5 else None,'lastStartupCompletionToFirstObservationMs':(markers[0]['appUptime']-max(e['appUptime'] for e in complete.values() if e['sequence']<firstMarker))*1000 if markers and any(e['sequence']<firstMarker for e in complete.values()) else None,'applyStartIntervalsMs':[(b['appUptime']-a['appUptime'])*1000 for a,b in zip(applies,applies[1:])],'applyIntervals':[{'applyID':e['applyID'],'action':e['action'],'sameSectionsAndItems':e['sameSections'] and e['sameItems'],'beginSequence':e['sequence'],'completionSequence':complete.get(e['applyID'],{}).get('sequence'),'elapsedMs':(complete[e['applyID']]['appUptime']-e['appUptime'])*1000 if e['applyID'] in complete else None} for e in applies],'unhiddenAttachedGenerationsByIdentifier':{k:sorted(v) for k,v in generations.items()},'sameIdentifierOverlapCandidates':overlaps,'clockOffsetAppMinusTestSeconds':offset,'cycles':cycleMetrics,'dropped':o['receipt']['dropped']}
groups={x['testIdentifier']:x for x in json.loads((out/'attachments/manifest.json').read_text())};results=[]
for node in cases(export('tests','tests.json')):
 tid=node['nodeIdentifier'];name=tid.split('/')[-1].replace('()','');detail=export('test-details',name+'-details.json',tid);export('activities',name+'-activities.json',tid);observations=[]
 for a in groups.get(tid,{}).get('attachments',[]):
  src=out/'attachments'/a['exportedFileName'];human=a['suggestedHumanReadableName']
  if human.startswith('E05-') and src.suffix=='.json':observations.append(json.loads(src.read_text()))
  if human.startswith('E05-') and src.suffix=='.png':shutil.copy2(src,out/(name+'.png'))
 results.append({'test':tid,'details':detail,'observations':observations,'analysis':analyze(observations[0]) if observations else {}})
j={'experiment':'E05','summary':json.loads((out/'summary.json').read_text()),'cases':results};(out/'measurements.json').write_text(json.dumps(j,indent=2)+'\n')
for c in results:
 a=c['analysis'];print(c['test'],c['details']['testResult'],json.dumps({k:a.get(k) for k in ['eventCounts','applyCount','sameSectionsAndItemsApplies','maximumOutstandingApplyCalls','startupApplyStarts','unhiddenAttachedGenerationsByIdentifier','cycles','dropped']}))
