"""Build a focused observation/action experiment page from frozen E03 evidence."""
from pathlib import Path
import html,json,base64
R=Path(__file__).resolve().parent;E=html.escape

def build(css,write):
 s=R/'source/E03'
 if not (s/'measurements.json').exists():return
 j=json.loads((s/'measurements.json').read_text());body=(s/'findings.html').read_text()
 body+='<section id="results"><h2>Recorded results</h2><div class="table-wrap"><table><tr><th>Case</th><th>XCTest result</th><th>Captured generation</th><th>Actual recipient</th><th>Destination</th><th>Replacements after observation, before handler</th></tr>'
 for c in j['cases']:
  a=c['analysis'];o=c['observations'][0] if c['observations'] else {};taps=a.get('tapRecipients',[])
  recipient=', '.join(f'{t["identifier"]} (generation {t["generation"]})' for t in taps) or 'Not instrumented / not observed'
  dest='Bookmarks' if o.get('bookmarksVisible') else 'History' if o.get('historyVisible') else 'Neither observed'
  vals=[o.get('mode',c['test']),c['details']['testResult'],a.get('capturedGeneration') if o.get('instrumented') else 'Not observed',recipient,dest,a.get('replacementPassesAfterObservationBeforeRecipient') if o.get('instrumented') else 'Not observed']
  body+='<tr>'+''.join('<td>'+E(str(v))+'</td>' for v in vals)+'</tr>'
 body+='</table></div><p>Replacement passes count calls to the real square-control reconstruction path, not displayed frames. Generation identifies a UIView instance. The probe-disabled control has no app journal and uses the same compiled binary with instrumentation disabled.</p></section>'
 body+='<section id="timelines"><h2>App-side causal timelines and timing bounds</h2>'
 for c in j['cases']:
  if not c['observations']:continue
  o=c['observations'][0];a=c['analysis'];events=o['receipt'].get('events',[])
  if not events:continue
  origin=events[0]['appUptime'];body+=f'<details><summary>{E(o["mode"])} · {len(events)} recorded events</summary><p>Captured snapshot value: <code>{E(o["capturedValue"])}</code>; value read again after action: <code>{E(o["capturedValueAfterAction"])}</code>.</p>'
  body+=f'<p>{a["configuredObjectCount"]} distinct configured objects; {a["menuStateCallbacks"]} menu-state callbacks; {a["injectedReloads"]} injected reloads. {a["replacementPassesAfterObservationBeforeRecipient"]} reconstruction passes occur after the observation marker and before the recipient; {a["replacementPassesAfterRecipient"]} occur after the recipient. {len(a["replacementPassesDefinitelyInsideAction"])} total passes fall inside the entire action call, which includes post-tap activity.</p>'
  body+='<div class="table-wrap"><table><tr><th>App time since first record (ms)</th><th>Event</th><th>Details</th></tr>'
  for event in events:
   if event['kind'] not in ['command','menu-new-state','replace-squares-begin','burst-step','burst-complete','tap-handler']:continue
   detail={k:v for k,v in event.items() if k not in ['kind','sequence','appUptime']}
   body+=f'<tr><td>{(event["appUptime"]-origin)*1000:.2f}</td><td>{E(event["kind"])}</td><td><code>{E(json.dumps(detail))}</code></td></tr>'
  body+='</table></div><details><summary>Derived timing diagnostics and alignment bounds</summary><pre>'+E(json.dumps(a,indent=2))+'</pre></details></details>'
 body+='</section><section id="code"><h2>Reproducible code and exact source</h2><p>The standalone E03 patch excludes earlier experiments. Actual compiled source and the full working-tree diff are also retained, because the executed checkout contains dormant E01/E02 instrumentation.</p>'
 for name in ['UIReplacementExperimentTests.swift','experiment.patch']:
  body+=f'<details><summary>{name}</summary><pre><code>{E((s/name).read_text())}</code></pre></details>'
 for x in json.loads((s/'source-evidence.json').read_text()):
  body+=f'<details><summary>{E(x["path"])}:{x["start"]}</summary><pre><code>'+E('\n'.join(f'{n:4}  {line}' for n,line in enumerate(x['code'].splitlines(),x['start'])))+'</code></pre></details>'
 body+='</section><section id="screenshots"><h2>Selected final destinations</h2><div class="screens">'
 for phase in ['natural','named-replacement','captured-coordinate']:
  p=s/f'E03-{phase}.png'
  if not p.exists():continue
  data=base64.b64encode(p.read_bytes()).decode();body+=f'<figure><img src="data:image/png;base64,{data}" alt="{phase} final destination"><figcaption>{phase}: final UI after the action.</figcaption></figure>'
 body+='</div></section><section id="downloads"><h2>Evidence and reproduction</h2><p><a href="E03-original-evidence.zip">Full E03 evidence archive</a> · <a href="report-source.zip">Editable report and compact evidence</a></p><p>Use the pinned bootstrapped iOS checkout and apply the standalone experiment.patch. The script selects only UIReplacementExperimentTests. Inspect the individual case identities, receipts and assertion locations; exit 65 alone is not reproduction.</p><pre>bash reproduce-e03.sh /path/to/firefox-ios SIMULATOR_UDID /path/to/new-results\npython3 collect-e03-results.py /path/to/new-results</pre><p>'
 for name in ['experiment.patch','reproduce-e03.sh','collect-e03-results.py','measurements.json','provenance.json','attempts.json']:
  data=base64.b64encode((s/name).read_bytes()).decode();body+=f'<a download="{name}" href="data:application/octet-stream;base64,{data}">{name}</a> · '
 body+='</p><p>Full evidence retains build attempts, runtime logs, xcresult, attachments, app events and XCTest activity trees. Files retain local machine paths. No branch push or publication has occurred.</p></section>'
 write('experiment-e03.html','E03 · UI replacement between observation and action',body,css)
