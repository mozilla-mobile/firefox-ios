"""Build focused experiment pages from the same frozen evidence as the main report."""
from pathlib import Path
from bs4 import BeautifulSoup
import base64,html,json
R=Path(__file__).resolve().parent
E=html.escape

def build(css):
 main=BeautifulSoup((R/'technical-review.html').read_text(),'html.parser')
 e01=main.select_one('#experiments')
 for summary in e01.select('#e02a-summary, #e02b-summary, #e03-summary, #e04-summary, #e05-summary'):summary.extract()
 # Retain E01 and the separate XCTest probes; follow-up status lives on the technical review.
 for h in list(e01.find_all('h3')):
  if 'Proposed follow-ups' in h.get_text():
   for sibling in list(h.next_siblings):sibling.extract()
   h.extract()
 # Cross-links to retained research and source excerpts resolve on the technical review.
 local={x['id'] for x in e01.find_all(id=True)}|{'experiments'}
 for a in e01.find_all('a',href=True):
  if a['href'].startswith('#') and a['href'][1:] not in local:a['href']='technical-review.html'+a['href']
 write('experiment-e01.html','E01 · Navigation arrival',str(e01),css)
 source=R/'source/E02a'
 if not source.exists():return
 body=(source/'findings.html').read_text()
 sourcecode=(source/'ModeStateExperimentTests.swift').read_text()
 body+='<section id="test-code"><h2>Preserved experiment code</h2><p>Appended to PrivateBrowsingTest.swift so no Xcode project-file changes are required. The original class remains unchanged.</p><details><summary>Read the complete experiment test class</summary><pre><code>'+E(sourcecode)+'</code></pre></details></section>'
 excerpts=json.loads((source/'source-evidence.json').read_text())
 body+='<section id="source-evidence"><h2>Relevant source at the tested revision</h2>'
 for x in excerpts:
  code='\n'.join(f'{n:4}  {line}' for n,line in enumerate(x['code'].splitlines(),x['start']))
  body+=f'<details><summary>{E(x["repository"])} · {E(x["path"])}:{x["start"]}</summary><pre><code>{E(code)}</code></pre></details>'
 body+='</section>'
 shots=json.loads((source/'screenshots.json').read_text())
 body+='<section id="screenshots"><h2>Selected screenshots</h2><div class="screens">'
 for shot in shots:
  data=base64.b64encode((source/shot['file']).read_bytes()).decode()
  body+=f'<figure><img src="data:image/png;base64,{data}" alt="{E(shot["caption"])}"><figcaption>{E(shot["caption"])}</figcaption></figure>'
 body+='</div></section>'
 body+='<section id="downloads"><h2>Evidence and reproduction</h2><p><a href="E02a-original-evidence.zip">Download full E02a evidence archive</a> · <a href="report-source.zip">Download editable report and compact evidence</a></p><p>Apply experiment.patch to the pinned, bootstrapped checkout. Run the script with repository, simulator UDID and a new output directory. The reproduction script selects only these five cases; inspect the result identities and failure locations, not merely exit code 65.</p><pre>bash reproduce-e02a.sh /path/to/firefox-ios SIMULATOR_UDID /path/to/new-results</pre><p>'
 for name in ['experiment.patch','reproduce-e02a.sh','measurements.json','summary.json','provenance.json']:
  data=base64.b64encode((source/name).read_bytes()).decode()
  body+=f'<a download="{name}" href="data:application/octet-stream;base64,{data}">{name}</a> · '
 body+='</p><p>Build and test logs, xcresult, per-test activity trees, attachments and file hashes are in the full archive. Original artifacts retain local machine paths. No publishing or branch push has been performed.</p></section>'
 write('experiment-e02a.html','E02a · Requested mode versus observed state',body,css)
 from build_e02b_page import build as build_e02b
 build_e02b(css,write)
 from build_e03_page import build as build_e03
 build_e03(css,write)
 from build_e04_page import build as build_e04
 build_e04(css,write)
 from build_e05_page import build as build_e05
 build_e05(css,write)

def write(filename,title,body,css):
 # Frozen findings keep their original prose; route moved detail links at render time.
 for anchor in ("comparison", "configuration"):
  body=body.replace("index.html#"+anchor, "technical-review.html#"+anchor)
 extra='main{max-width:1150px;margin:auto}header{padding:32px max(24px,calc((100vw - 1090px)/2))}header a{color:#dceaff}.screens{grid-template-columns:repeat(auto-fit,minmax(240px,1fr))}.screens img{max-height:580px}section{scroll-margin-top:16px}'
 page=f'<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>{E(title)}</title><style>{css}{extra}</style></head><body><header><div class="kicker">Firefox iOS UI automation · recorded experiment</div><h1>{E(title)}</h1><p><a href="index.html">Decision brief</a> · <a href="technical-review.html">Technical review</a> · <a href="experiment-e01.html">E01</a> · <a href="experiment-e02a.html">E02a</a> · <a href="experiment-e02b.html">E02b</a> · <a href="experiment-e03.html">E03</a> · <a href="experiment-e04.html">E04</a> · <a href="experiment-e05.html">E05</a></p></header><main>{body}</main><footer>Scoped observations at pinned revisions; planned experiments are not completed evidence.</footer></body></html>'
 (R/filename).write_text(page)
