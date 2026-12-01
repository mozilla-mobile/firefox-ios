"""Render E02b from frozen measurements, source, and all attempt outcomes."""
from pathlib import Path
import base64,html,json
R=Path(__file__).resolve().parent
E=html.escape

def build(css,write):
 s=R/'source/E02b'
 if not (s/'measurements.json').exists(): return
 data=json.loads((s/'measurements.json').read_text())
 body=(s/'findings.html').read_text()
 rows=[]
 for c in data['cases']:
  for o in c['observations']:
   r=o['receipt']
   rows.append('<tr>'+''.join('<td>'+E(str(v))+'</td>' for v in [o['phase'],o['expectedEnabled'],r['injectedFeatureNames'],r['nimbusEnabled'],r['providerEnabled'],r['displayExperimentUI'],o['uiMatchesRequest'],o['contractHolds']])+'</tr>')
 body+='<section id="measurements"><h2>Recorded phase measurements</h2><div class="table-wrap"><table><tr><th>Phase</th><th>Requested enabled</th><th>Injected keys</th><th>Nimbus</th><th>Provider</th><th>Layout decision</th><th>UI matches</th><th>Contract holds</th></tr>'+''.join(rows)+'</table></div><p>The no-override baseline belongs to the missing-resource case. Each launch resets the arguments; the experiment does not depend on test method ordering. Values are sequential observations, not an atomic transaction.</p></section>'
 body+='<section id="test-code"><h2>Preserved test and probe</h2><p>The new test class is appended to SearchTest.swift. The patch also adds the opt-in read-only app probe; it does not repair the loader.</p>'
 for name in ['FeatureConfigurationExperimentTests.swift','experiment.patch']:
  body+=f'<details><summary>{name}</summary><pre><code>{E((s/name).read_text())}</code></pre></details>'
 body+='</section><section id="source"><h2>Source and concrete callers</h2><p>Frozen excerpts from the pinned iOS revision. Five active callsites reference two resources absent from the repository and built app bundle. Their full test outcomes were not measured in E02b.</p>'
 for x in json.loads((s/'source-evidence.json').read_text()):
  code='\n'.join(f'{n:4}  {line}' for n,line in enumerate(x['code'].splitlines(),x['start']))
  body+=f'<details><summary>{E(x["path"])}:{x["start"]}</summary><pre><code>{E(code)}</code></pre></details>'
 body+='</section><section id="screenshots"><h2>Observed layouts</h2><div class="screens">'
 for phase,caption in [('valid-enabled','Valid enabled resource: custom Private / Tabs / Sync controls.'),('valid-disabled','Valid disabled resource: Open Tabs title and legacy layout.'),('missing-disabled','Missing disabled resource: enabled layout remains, despite requested off configuration.')]:
  image=base64.b64encode((s/f'E02b-{phase}.png').read_bytes()).decode()
  body+=f'<figure><img src="data:image/png;base64,{image}" alt="{caption}"><figcaption>{caption}</figcaption></figure>'
 body+='</div></section><section id="downloads"><h2>Reproduction and all evidence</h2><p><a href="E02b-original-evidence.zip">Full E02b evidence, including incomplete and calibration attempts</a> · <a href="report-source.zip">Editable report with compact evidence</a></p><p>Apply experiment.patch to the pinned bootstrapped checkout, then run the script below. Expected reproduction is two passing controls and one failure at the added missing-disabled assertion. Exit 65 alone is insufficient: inspect all case results and failure locations.</p><pre>bash reproduce-e02b.sh /path/to/firefox-ios SIMULATOR_UDID /path/to/new-results</pre><p>'
 for name in ['experiment.patch','reproduce-e02b.sh','measurements.json','summary.json','provenance.json','resource-callsite-sweep.json','attempts.json','collect-e02b-results.py']:
  encoded=base64.b64encode((s/name).read_bytes()).decode()
  body+=f'<a download="{name}" href="data:application/octet-stream;base64,{encoded}">{name}</a> · '
 body+='</p><p>Every attempt retains its exact patch and test code. The full archive includes xcresult bundles, logs, attachments, app-hierarchy captures and the initial stalled-run sample. Files retain local machine paths. No branch has been pushed or report published.</p></section>'
 write('experiment-e02b.html','E02b · Requested feature versus effective configuration',body,css)
