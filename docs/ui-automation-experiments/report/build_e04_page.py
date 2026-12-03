"""Render E04 configuration/lifecycle evidence without changing recorded measurements."""
from pathlib import Path
import html,json,base64
R=Path(__file__).resolve().parent;E=html.escape

def build(css,write):
 s=R/'source/E04'
 if not (s/'measurements.json').exists():return
 j=json.loads((s/'measurements.json').read_text());body=(s/'findings.html').read_text()
 results='<section id="results"><h2>Recorded cases and phase observations</h2><table><tr><th>Case</th><th>Final XCTest result</th><th>Actual teardown stopped app</th></tr>'
 for c in j['cases']:
  results+='<tr>'+''.join('<td>'+E(str(v))+'</td>' for v in [c['test'],c['details']['testResult'],c['lifecycle'][0]['notRunningAfterSuper'] if c['lifecycle'] else 'missing receipt'])+'</tr>'
 results+='</table><p>The first failure is deliberately injected after its feature/UI contract passed. Only the final replay phase violates the added configuration contract. Final statuses come from xcresult, not the early testSucceeded diagnostic.</p><table><tr><th>Phase</th><th>Expected enabled</th><th>Nimbus / provider / layout</th><th>Custom UI / legacy title</th><th>Contract</th></tr>'
 observations={o['phase']:o for c in j['cases'] for o in c['observations']}
 order=['A-before-body-failure','B-fresh-after-failure','A-fresh-after-B','reuse-A','reuse-B-before-replay','reuse-B-after-replay']
 for name in order:
  o=observations[name];a=o['receipt'];u=o['uiBeforeProbe'];vals=[name,o['expectedEnabled'],' / '.join(str(a[k]) for k in ['nimbusEnabled','providerEnabled','displayExperimentUI']),f'{u["customRegularExists"]} / {u["legacyTitleExists"]}',o['contractHolds']]
  results+='<tr>'+''.join('<td>'+E(str(v))+'</td>' for v in vals)+'</tr>'
 results+='</table><details><summary>Execution order and lifecycle checks</summary><pre>'+E(json.dumps(j['checks'],indent=2))+'</pre></details>'
 for name in order:
  results+='<details><summary>'+E(name)+' · arguments, effective values and UI</summary><pre>'+E(json.dumps(observations[name],indent=2))+'</pre></details>'
 results+='</section>'
 # Keep the outcome and measured data adjacent before the detailed mechanism/comparison.
 pos=body.index('<section id="design">');body=body[:pos]+results+body[pos:]
 body+='<section id="code"><h2>Code and pinned source excerpts</h2>'
 for name in ['ConfigurationLifecycleExperimentTests.swift','experiment.patch']:
  body+=f'<details><summary>{name}</summary><pre><code>{E((s/name).read_text())}</code></pre></details>'
 for name in ['source-evidence.json','fenix-source-evidence.json']:
  for x in json.loads((s/name).read_text()):
   body+=f'<details><summary>{E(x["path"])}:{x["start"]}</summary><pre><code>'+E('\n'.join(f'{n:4}  {line}' for n,line in enumerate(x['code'].splitlines(),x['start'])))+'</code></pre></details>'
 body+='<details><summary>Bounded existing-caller sweep</summary><pre>'+E((s/'caller-sweep.json').read_text())+'</pre></details></section>'
 body+='<section id="screenshots"><h2>Before and after setup replay</h2><div class="screens">'
 for phase in ['reuse-B-before-replay','reuse-B-after-replay']:
  p=s/f'E04-{phase}.png';data=base64.b64encode(p.read_bytes()).decode()
  body+=f'<figure><img src="data:image/png;base64,{data}" alt="{phase} tab tray"><figcaption>{phase}: '+('disabled legacy layout' if 'before' in phase else 'enabled custom layout; violates the requested disabled state')+'</figcaption></figure>'
 body+='</div></section><section id="downloads"><h2>Reproduction and original evidence</h2><p><a href="E04-original-evidence.zip">Full E04 evidence archive</a> · <a href="report-source.zip">Editable report and compact evidence</a></p><p>Apply the standalone patch to the pinned bootstrapped checkout. It includes the reused E02b feature probe. Do not apply it over an already combined experiment checkout. The explicit functional test plan and serial execution select only these four cases; verify the collected actual order before claiming A/B/A recovery.</p><pre>bash reproduce-e04.sh /path/to/firefox-ios SIMULATOR_UDID /path/to/new-results\npython3 collect-e04-results.py /path/to/new-results</pre><p>'
 for name in ['experiment.patch','reproduce-e04.sh','collect-e04-results.py','measurements.json','provenance.json','attempts.json']:
  data=base64.b64encode((s/name).read_bytes()).decode();body+=f'<a download="{name}" href="data:application/octet-stream;base64,{data}">{name}</a> · '
 body+='</p><p>Exit 65 alone is not reproduction. Confirm the intentional-body marker, successful on/off controls, configuration replay failure location, effective-state receipts, and actual teardown records. Full evidence retains build/test logs, xcresult, screenshots, activity trees, source hashes and the executed working-tree diff. It contains local machine paths. No push or publication has occurred.</p></section>'
 write('experiment-e04.html','E04 · Configuration and lifecycle carryover',body,css)
