"""Render E05 natural homepage update evidence from frozen measurements."""
from pathlib import Path
import html,json,base64
R=Path(__file__).resolve().parent;E=html.escape

def build(css,write):
 s=R/'source/E05'
 if not (s/'measurements.json').exists():return
 j=json.loads((s/'measurements.json').read_text());body=(s/'findings.html').read_text()
 results='<section id="results"><h2>Recorded cases</h2><div class="table-wrap"><table><tr><th>Case</th><th>XCTest</th><th>Cycles</th><th>Homepage state callbacks</th><th>Apply starts</th><th>Same section/item identifiers</th><th>Max outstanding applies</th></tr>'
 for c in j['cases']:
  a=c['analysis'];o=c['observations'][0] if c['observations'] else {};counts=a.get('eventCounts',{});vals=[c['test'].split('/')[-1],c['details']['testResult'],len(o.get('cycles',[])),counts.get('homepage-state','not recorded'),a.get('applyCount','not recorded'),a.get('sameSectionsAndItemsApplies','not recorded'),a.get('maximumOutstandingApplyCalls','not recorded')]
  results+='<tr>'+''.join('<td>'+E(str(v))+'</td>' for v in vals)+'</tr>'
 results+='</table></div><p>Each case has one fresh app launch and three ordinary edit/cancel cycles. Counts include startup and the entire recorded workflow. An apply is a UIKit data-source update request, not a displayed frame. Identical identifiers do not prove every layout input is unchanged.</p></section>'
 pos=body.index('<section id="method">');body=body[:pos]+results+body[pos:]
 body+='<section id="traces"><h2>Action windows and natural update traces</h2>'
 for c in j['cases']:
  if not c['observations'] or not c['analysis'].get('instrumented'):continue
  o=c['observations'][0];a=c['analysis'];events=o['receipt']['events'];origin=events[0]['appUptime']
  body+='<details><summary>'+E(c['test'])+'</summary><h3>Per-cycle boundaries</h3><pre>'+E(json.dumps(a['cycles'],indent=2))+'</pre><h3>Changed fields and triggering action context</h3><pre>'+E(json.dumps(a['statePatterns'],indent=2))+'</pre><h3>Causal event timeline</h3><div class="table-wrap"><table><tr><th>App time since first record (ms)</th><th>Event</th><th>Redux context</th><th>Details</th></tr>'
  for ev in events:
   if ev['kind'] not in ['homepage-state','apply-begin','apply-complete','overlay-enter','overlay-leave','test-marker','search-cell-window','search-cell-reuse']:continue
   detail={k:v for k,v in ev.items() if k not in ['appUptime','sequence','kind','action']}
   body+='<tr>'+''.join('<td>'+E(str(v))+'</td>' for v in [f'{(ev["appUptime"]-origin)*1000:.3f}',ev['kind'],ev['action'],json.dumps(detail)])+'</tr>'
  body+='</table></div><details><summary>Complete derived analysis</summary><pre>'+E(json.dumps(a,indent=2))+'</pre></details></details>'
 body+='</section><section id="code"><h2>Experiment and source evidence</h2>'
 for name in ['NaturalHomepageUpdateExperimentTests.swift','experiment.patch']:
  body+=f'<details><summary>{name}</summary><pre><code>{E((s/name).read_text())}</code></pre></details>'
 for x in json.loads((s/'source-evidence.json').read_text()):
  body+=f'<details><summary>{E(x["path"])}:{x["start"]}</summary><pre><code>'+E('\n'.join(f'{n:4}  {line}' for n,line in enumerate(x['code'].splitlines(),x['start'])))+'</code></pre></details>'
 body+='</section><section id="screenshots"><h2>Final homepage after three cycles</h2><div class="screens">'
 for name in ['test01ProbeDisabledControl','test02NaturalHomepageA']:
  p=s/(name+'.png')
  if p.exists():body+=f'<figure><img src="data:image/png;base64,{base64.b64encode(p.read_bytes()).decode()}" alt="{name} final homepage"><figcaption>{name}</figcaption></figure>'
 body+='</div></section><section id="downloads"><h2>Reproduce and inspect</h2><p><a href="E05-original-evidence.zip">Full E05 evidence archive</a> · <a href="report-source.zip">Editable report and compact evidence</a></p><p>Apply the standalone E05 patch to the pinned bootstrapped base, or use the combined WIP checkout without applying it again. The runner selects only these four cases and does not retry failures.</p><pre>bash reproduce-e05.sh /path/to/firefox-ios SIMULATOR_UDID /path/to/new-results\npython3 collect-e05-results.py /path/to/new-results</pre><p>'
 for name in ['experiment.patch','reproduce-e05.sh','collect-e05-results.py','measurements.json','provenance.json','attempts.json']:
  body+=f'<a download="{name}" href="data:application/octet-stream;base64,{base64.b64encode((s/name).read_bytes()).decode()}">{name}</a> · '
 body+='</p><p>Original xcresult, logs, screenshots, app events, XCTest activity trees, full working-tree diff and executed Swift files are preserved. Local paths remain in those artifacts. No publication or branch push has occurred.</p></section>'
 write('experiment-e05.html','E05 · Natural homepage state and UI updates',body,css)
