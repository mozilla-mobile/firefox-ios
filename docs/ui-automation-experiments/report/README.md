# Firefox iOS UI automation evidence review

Open `index.html` for the concise decision brief: problem statement, recommendations, priorities, and the six experiment outcomes with their limits.

## Report structure

- `index.html`: starting point for managers and senior technical reviewers.
- `technical-review.html`: complete audit, 14 reviewed examples, searchable source inventory, configuration/lifecycle and Fenix comparisons, Apple API analysis, historical research, and pinned source excerpts.
- `experiment-e01.html` through `experiment-e05.html` (including separate E02a and E02b pages): methods, controls, results, limitations, preserved code, screenshots, and reproduction links.

All eight HTML pages work offline. Keep them together. The landing page intentionally contains no source dumps or embedded screenshots; evidence remains on the linked pages.

For handoff, extract `report-source.zip` and open `index.html`. This bundle includes all pages, builders, frozen inputs, and compact evidence, but excludes ZIP archives. Optional `E01-original-evidence.zip`, `E02a-original-evidence.zip`, `E02b-original-evidence.zip`, `E03-original-evidence.zip`, `E04-original-evidence.zip`, and `E05-original-evidence.zip` must sit beside the HTML for their full-evidence download links to work. Raw logs retain original machine paths. Nothing has been published or pushed.

## Evidence boundaries

E01, E02a, E02b, E03, E04 and E05 are completed experiment parts. The original 14-test source sweep is frozen; later runtime evidence is labeled separately, including E02a's unchanged existing-test control and instrumented replay. The macOS XCTest semantic probes are separate. E04 lifecycle/configuration checks are recorded.

The recursive lexical inventory covers 206 Swift files, 614 test-method declarations and 1,996 selected API occurrences. Counts describe source exposure, not defects or executed tests. PerformanceTests.swift, SiteLoadTest.swift and DatabaseFixtureTest.swift are excluded from the new sweep. Earlier research on those subjects is retained in the technical references, with no new experiments in those areas.

## Rebuild the frozen report

Use a Python environment with the pinned dependencies in `requirements.txt`:

```sh
python3 -m pip install -r requirements.txt
python3 build_report.py
```

The renderer uses only this directory's frozen inputs; it does not need the repositories, a live simulator, Jira, or the network at build time. Installation of dependencies may require the network. The pinned repository revisions and raw archive checksum are in `source/report-metadata.json`.

## Extend after another experiment

1. Preserve the original run directory and patch. Give the new run its own directory and record the code revision, package revision, device/runtime, flags, selected tests and first-attempt outcomes.
2. Update `reproduction/experiment-register.json` and the per-experiment compact evidence. Distinguish proposed, source-confirmed and runtime-confirmed status.
3. Update reviewed test records in `reviewed-examples.json`, retaining exact code excerpts, file hashes, counter-evidence and the limited claim each experiment establishes.
4. Update the research text in `source/research/` and frozen citations in `source/source-references.json`. New local citation targets require corresponding frozen excerpts for offline review.
5. Rebuild, verify internal and companion links, and exercise the search/disclosure UI. Keep the raw evidence archive separate from normal source commits.

`tools/refresh_sweep.py /path/to/firefox-ios` can regenerate lexical discovery for another checkout. It deliberately does not reclassify findings or refresh manually reviewed excerpts. The scanner records the current HEAD; do not combine new-code inventory with old-code conclusions without review.

The isolated experiment checkout also retains the report under `docs/ui-automation-experiments/report/` for a future WIP branch. That source-tree copy omits large archives. The original checkout remains unchanged except for the user's pre-existing scheme edit.


## Presentation maintenance

`build_report.py` rebuilds the technical review, calls the focused experiment builders, and then calls `build_index_page.py` to render the short landing page. Keep the landing page at decision level; link detailed claims to the technical review or the relevant experiment. Changing presentation does not change the recorded experimental evidence.

After rebuilding, validate local links and fragment targets across all eight pages. Rebuild `report-source.zip` excluding ZIP archives and `__pycache__`, and verify that its extracted source generates byte-identical HTML. Sync the compact report copy in the isolated experiment checkout for the future WIP branch.
