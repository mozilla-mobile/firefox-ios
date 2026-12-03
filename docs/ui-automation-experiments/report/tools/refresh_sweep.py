from pathlib import Path
import re,json,hashlib,collections,argparse,subprocess
parser=argparse.ArgumentParser(description='Refresh lexical discovery only; manually re-review findings after source changes.')
parser.add_argument('repository', type=Path)
root=parser.parse_args().repository.resolve()
source=root/'firefox-ios/firefox-ios-tests/Tests/XCUITests'
out=Path(__file__).resolve().parents[1]
excluded={'PerformanceTests.swift','SiteLoadTest.swift','DatabaseFixtureTest.swift'}
def mask_swift(s):
 # Preserve offsets/newlines while excluding comments and string literals from lexical discovery.
 # This is a source inventory, not a Swift parser or call-graph analysis.
 a=list(s);i=0
 def blank(start,end):
  for k in range(start,end):
   if a[k]!='\n':a[k]=' '
 while i<len(s):
  start=i
  if s.startswith('//',i):
   j=s.find('\n',i);j=len(s) if j<0 else j;blank(i,j);i=j
  elif s.startswith('/*',i):
   depth=1;i+=2
   while i<len(s) and depth:
    if s.startswith('/*',i):depth+=1;i+=2
    elif s.startswith('*/',i):depth-=1;i+=2
    else:i+=1
   blank(start,i)
  elif s[i]=='"':
   q='"""' if s.startswith('"""',i) else '"';i+=len(q)
   while i<len(s):
    if s[i]=='\\':i+=2
    elif s.startswith(q,i):i+=len(q);break
    else:i+=1
   blank(start,min(i,len(s)))
  else:i+=1
 return ''.join(a)
files=[];calls=[];methods=[]
patterns=[('navigator',r'\bnavigator\.(goto|nowAt|openURL|performAction|toggleOn|toggleOff|synchronizeWithUserState)\s*\('),('helper',r'\b(addLaunchArgument|waitUntilPageLoad|waitForElementsToExist|waitForFrameToSettle|generateAndAttachReport)\s*\(')]
for p in sorted(source.rglob('*.swift')):
 if p.name in excluded:continue
 text=p.read_text();mask=mask_swift(text);rel=p.relative_to(root).as_posix();spans=[]
 for m in re.finditer(r'\bfunc\s+(\w+)\s*\(',mask):
  a=mask.find('{',m.end());depth=1;b=a+1
  if a<0:continue
  while b<len(mask) and depth:
   depth+=(mask[b]=='{')-(mask[b]=='}');b+=1
  spans.append((m.start(),b,m.group(1)))
  if m.group(1).startswith('test'):
   methods.append({'path':rel,'name':m.group(1),'start':text.count('\n',0,m.start())+1,'end':text.count('\n',0,b)+1,'containsXCTSkip':bool(re.search(r'\bXCTSkip\b',mask[a:b]))})
 for owner,pattern in patterns:
  for m in re.finditer(pattern,mask):
   if owner=='helper' and re.search(r'\bfunc\s+$',mask[max(0,m.start()-15):m.start()]):continue
   containing=[x for x in spans if x[0]<=m.start()<x[1]]
   fn=min(containing,key=lambda x:x[1]-x[0])[2] if containing else None
   line=text.count('\n',0,m.start())+1
   calls.append({'path':rel,'line':line,'function':fn,'api':('navigator.' if owner=='navigator' else '')+m.group(1),'code':text.splitlines()[line-1].strip()})
 files.append({'path':rel,'sha256':hashlib.sha256(text.encode()).hexdigest()})
data={'schemaVersion':1,'revision':subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip(),'methodology':'Recursive Swift lexical scan, comments/string literals excluded. Heuristic function attribution. No compiler/type resolution, conditional-compilation evaluation, test-plan eligibility analysis, or whole-program helper expansion. Occurrences are not defects or executed tests. containsXCTSkip does not mean always skipped.','excludedFiles':sorted(excluded),'files':files,'testMethods':methods,'occurrences':calls,'counts':{'swiftFiles':len(files),'testMethodDeclarations':len(methods),'occurrences':len(calls),'byAPI':dict(collections.Counter(x['api'] for x in calls))}}
(out/'sweep-inventory.json').write_text(json.dumps(data,indent=2)+'\n')
print(json.dumps(data['counts'],indent=2))
