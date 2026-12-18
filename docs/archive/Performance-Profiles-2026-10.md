# Performance Profiles Archive: October 2026

Entries moved from [`../Performance-Profiles.md`](../Performance-Profiles.md) to keep the current log short. They describe development builds 1104–1119 of the native macOS editor surfaces and are kept as evidence for [`../ADR-0001-Native-macOS-Document-Windows.md`](../ADR-0001-Native-macOS-Document-Windows.md). Newest entries first.
## Inactive-tab content release — build 1119, 2026-10-22

AppKit orders out unselected tab windows but keeps their CoreAnimation backing
stores. `MacDocumentWindowTabs.updateInactiveTabContent(around:)` now hides the
content view of every registered, unselected window in a native tab group and
reveals the selected one from the existing selection observers (content host
and editor surface), before display. Unregistered windows are not touched; a
window leaving its group is revealed.

Three disposable apps were built once and run interleaved, three rounds per
mode, under one recorded display state (1800×1169 pt, 2×, EDR 16): v2.0.0 with
`NVE_RELEASE_BASELINE`, the native build with the two calls removed (control),
and the prototype. Median / p95:

| Workload | 2.0.0 edit / preview | Control edit / preview | Prototype edit / preview |
| --- | ---: | ---: | ---: |
| Retained growth (MiB) | 128 / 162 | 414 / 402 | 142 / 176 |
| Warm switch (ms) | 81 (478) / 124 (488) | 14 (25) / 13 (20) | 32 (37) / 30 (35) |
| Twelve-file loading (ms) | 83 / 85 | 259 / 272 | 248 / 254 |
| Small Swift open (ms) | 90 / 104 | 127 / 123 | 122 / 121 |
| Initial draw (ms) | 378 / 389 | 277 / 267 | 250 / 259 |

Resident growth drops by about 270 MiB and is within 14 MiB of 2.0. Warm
switching costs about 17 ms more because the revealed tab redraws, but it stays
below 2.0 at median and p95. Every warm switch still passed the harness's real
canvas-draw qualification, and the rendered pane, titlebar-parity and Markdown
live-preview checks passed with the prototype for small and large Markdown. The
strict gate still fails: twelve-file loading, small-file opening, resident
growth (+14 MiB), close dispatch (not like-for-like) and 1–3 ms scrolling
medians. Larger memory figures on this display than on the built-in one come
from EDR backing stores; the harness now logs `TAB_RELEASE_PARITY_ENV` so pairs
can be checked for matching display state. Not verified: on-screen clicking in
the tab bar and the macOS tab overview's thumbnails for hidden tabs (display
asleep during this pass).

## First-tab titlebar root cause and clean-state profile — build 1118, 2026-10-22

Root cause of the first-tab header mismatch: the scene-created primary window
laid `NativeEditorSurface` out inside SwiftUI's titlebar safe area, so its
editor backdrop started 88 pt below the window top, while AppKit-created tabs
install the editor host as `window.contentView` spanning the full-size content
area. The glass titlebar therefore showed a different backdrop only on the
first tab. Evidence: with `.ignoresSafeArea(.container)` removed from the
disposable copy, the primary backdrop frame was 1400×812 and the titlebar
band rendered transparent (alpha 0), while every child was 1400×900 with the
tinted backdrop (0.294/0.961). With it, all five tabs matched; titlebar views,
window properties and runtime chrome state were otherwise identical.
`testSceneHostedEditorSurfaceUsesTheSameFullWindowGeometryAsAppKitTabs` fails
without the line (448 vs 500 pt, inset 0 vs 52) and passes with it. The render
harness now asserts equal titlebar samples for every tab against the first.

The fixture previously stalled after aborted runs: its own defaults domain
restored stale sessions/drafts (replacing the anchor document) and persisted
window state left SwiftUI with no window. The harness now clears its disposable
domain and launches with `-ApplePersistenceIgnoreState YES`; records are written
unbuffered so watchdog exits keep evidence. Its primary scene mirrors the real
`PrimaryWindowContentView` modifiers.

Clean-state native results (three runs per mode, edit / preview median):
initial draw 260 / 252 ms, warm switch 14 / 14 ms (p95 28 / 19), small open
120 / 123 ms, large Markdown open 141 / 155 ms, twelve-file loading 263 /
267 ms, retained resident growth 414 / 402 MiB. The unchanged original harness
on the same clean state also recorded ~413 MiB, so earlier lower native memory
figures were measured on a polluted fixture domain and/or collapsed panes.
At the memory sample the footprint was 282 MB: CoreAnimation 90 MB dirty plus
169 MB reclaimable and IOSurface 34 + 36 MB — per-tab window backing stores
that a single 2.0 window never retained; the malloc heap was ~106 MB.
`testLargeMarkdownActivationKeepsMainActorResponsive` fails identically on
unmodified HEAD (359 ms gap versus a 250 ms budget).

Fresh paired gate, same machine and clean fixture state: the identical harness
compiled against v2.0.0 with `NVE_RELEASE_BASELINE` (disposable bundle
`h3p.NeonTabParity.ReleaseBaseline`), three complete runs per mode, then three
native runs per mode; `check_tab_release_parity.py` **fails** both modes.
Release → native median (edit / preview):

| Workload | 2.0.0 | Build 1118 |
| --- | ---: | ---: |
| Twelve-file loading (ms) | 81 / 73 | 223 / 270 |
| Retained resident growth (MiB) | 128 / 162 | 414 / 403 |
| Small Swift open (ms) | 103 / 103 | 124 / 124 |
| Close dispatch (ms) | 0.1 / 0.2 | 5.2 / 5.6 |
| Warm switch (ms, p95) | 87 (497) / 134 (507) | 15 (27) / 14 (19) |
| Large Swift open (ms) | 1173 / 1173 | 194 / 181 |
| Large Swift typing (ms) | 505 / 503 | 14 / 13 |
| Initial draw (ms) | 380 / 367 | 270 / 272 |

Large-file opening, typing, resizing, saving, warm switching and initial draw
are faster. Batch loading, resident growth and small-file opening are real
regressions. Close dispatch compares a native window close with 2.0's
model-only tab close, so it is not like-for-like. Scrolling and small-file
typing medians are 1–3 ms higher (13–14 ms native versus 10.5–13 ms), which
the strict gate also counts. Full 2.0 parity is not established.

## Pane-layout regression repair — build 1117, 2026-10-22

The controller migration exposed an AppKit sizing-contract defect: a horizontal
`NSStackView` supplies low-priority cross-axis alignment constraints, allowing a
SwiftUI host's 50-point intrinsic height to win over a 900-point document area.
The native layout now owns the required cross-axis edges. Saved sidebar/preview
widths, Markdown rendering, project-card design, and document ownership are not
replaced. The same helper also preserves full-width vertical editor accessories.

The regression failed four height assertions before the repair. Afterward,
195 selected tests passed with one existing opt-in benchmark skipped; the
additional WebKit split-pane geometry test passed separately. Sidebar/card
visibility toggles preserve the original native editor instance. The Level 2
matrix passed macOS, iPhone Simulator, iPad Simulator, and visionOS. Isolated
fixture windows confirmed full-height sidebar/cards, and WebKit DOM checks
confirmed initial Markdown rendering and live edits. DOM readiness alone is
not visual proof: compositor/visible-content acceptance is a separate check.

The build-1116 preview-enabled timings below predate discovery of the collapsed
panes and must **not** be treated as acceptance of preview functionality or
full design/performance parity. Full 2.0.0 parity and active-window titlebar
consistency remain open; no release-readiness claim follows from this repair.

The stronger rendered acceptance check was not green: the large-Markdown run
exceeded its 80-second watchdog before compositor acceptance, and a subsequent
run failed the qualified first-canvas-draw assertion. Neither run is valid
performance evidence. A blank screenshot despite a populated DOM is still an
open visible-preview failure, not a successful render. The checker continues to
reject failed/incomplete/diagnostic runs; these failures must not be hidden by
relaxing its gates. The screenshot runner captures only owned fixture windows,
and the geometry test also covers the real clipped/padded WebKit pane hierarchy.

## Controller-owned rendering — build 1116, 2026-10-22

The macOS source layout now uses AppKit content controllers, direct native
scroll views, native toolbar buttons, and separate lazy accessory/preview hosts.
The window layout attaches the source controller directly, without an additional
full-size SwiftUI wrapper. Document state, sheets, recovery, and command routing
remain in the retained compatibility coordinator; the whole scene layer has not
been rewritten. Native tabs remain the default.

Six complete optimized native-only runs (three per mode) exercised all 25
workload metrics. No old-tab application was run. Complete sample arrays and
aggregates are retained in [`native-controller-1116-profile.json`](../native-controller-1116-profile.json).
The final correctness pass executed 167 tests: 166 passed and the existing
opt-in in-process benchmark was skipped (the separate disposable workload ran
six times). Level 2 builds passed for macOS, iPhone Simulator, iPad Simulator,
and visionOS. Keyboard/text-input and accessibility contracts were automated;
manual VoiceOver/focus-order acceptance and rendered inspection of every
optional-pane combination remain pending. Generated apps, source snapshots,
and DerivedData were removed after verification; the sample archive is durable.

| Workload | Editor-only median / p95 | Preview-enabled median / p95 |
| --- | ---: | ---: |
| Initial draw (ms) | 277 / 529 | 289 / 296 |
| Warm switch (ms) | 15 / 22 | 16 / 24 |
| Small Swift open (ms) | 137 / 181 | 146 / 159 |
| Large Markdown open (ms) | 151 / 161 | 155 / 175 |
| Twelve-file loading (ms) | 274 / 284 | 320 / 344 |
| Retained resident growth (MiB) | 126.2 / 128.1 | 163.2 / 163.3 |
| Native close dispatch (ms) | 7.6 / 13.5 | 6.7 / 14.3 |

Compared with the recorded build-1115 editor-only reference, small-file opening
improved from 165 to 137 ms and resident growth from approximately 161 to 126 MiB.
Warm-switch results remain fast, but 15/22 ms is not zero latency or a guarantee
of meeting every display's frame budget. Against the recorded 2.0 reference,
twelve-file loading (274 versus 109 ms) and retained growth (126 versus 42 MiB)
still fail parity. No full-parity or release-readiness claim follows from this
rewrite. RSS is pressure-dependent and does not account for all WebKit child
processes; native close dispatch still includes AppKit window closure, unlike
the recorded old model-only close endpoint.

## New-tab-only follow-up — 2026-10-22

Three complete editor-only control pairs for build 1115 still failed the
unchanged release gate: warm switching 13/19 ms median/p95 versus 82/564 ms in
2.0.0; small Swift opening 165 versus 142 ms; twelve-file loading 278 versus
109 ms; retained resident growth approximately 161 versus 42 MiB. The user
then requested that old-tab runs stop; the remaining baseline loop was stopped.
Those baseline values are reference evidence, not a reason to rerun old tabs.

Only disposable native snapshots were changed in the subsequent diagnostics.
Coalescing queued window construction did not materially improve batch loading
(274 ms median across three runs) and was rejected. Hiding inactive editor
hosts failed the real draw check and was rejected. Pooling toolbar hosts did
not establish parity: its run stalled before initial drawing, then completed
after UI inspection with an invalid 1,261,274 ms startup sample. Its timing
and memory results are not acceptance evidence. None of these three snapshot
changes was applied to production sources.

The native heap diagnostic retained 76,381 SwiftUI PropertyList elements and
29,147 Core Text runs; window-owned graphs and render surfaces remain relevant
costs. Existing snapshots below already document the additional native-window
surface retention. No renderer redesign or successful full-parity result is
claimed. Temporary snapshots, apps and diagnostics from this follow-up were
removed; only this concise record remains. The harness now writes an explicit
error before its optimized-build assertion traps, avoiding silent failed draws.

## Toolbar transaction follow-up — development build 1115, 2026-10-22

The remaining cold-open trace identified native toolbar construction/layout.
`ToolbarCoordinator.bind` previously assigned empty identifiers before assigning
the complete toolbar. This discarded AppKit's existing-item diffing and forced
an unnecessary intermediate layout. The coordinator now publishes identifiers
once at initial construction, skips that publication when group identifiers are
unchanged, and updates actions in existing group/hosting views. Group removal,
reintroduction and overflow actions continue to use the owning coordinator.
Apple documents `NSToolbar.itemIdentifiers` as key-value observable and as
diffing against existing toolbar items; the change uses that existing behavior.

The primary-scene-only SwiftUI window/toolbar background modifiers were also
removed. All editor windows use `MacDocumentTabPolicy.configureWindowChrome`,
including translucency preference updates. The native surface integration
fixture and parity harness no longer refer to those deleted modifiers.

The new tests assert no explicit empty identifier publication on initial bind,
no further identifier publication for an unchanged update, retained group/host
identity when actions change, and correct removal/reintroduction. These are
operation-count and lifetime regressions, not full-app latency measurements.
No new paired 2.0/native acceptance run is claimed by this change. Cold-open,
batch-loading and resident-memory parity remain unproven, and 2.1 remains
blocked on the full release-parity gate. Earlier `/private/tmp` evidence paths
below are historical: those temporary artifacts were deleted at the user's request.

Focused macOS verification executed 72 window/toolbar tests: 71 passed, one
opt-in benchmark skipped, zero failures. The parity-checker unit tests also
passed (4 tests). The first test build exposed a missing explicit MainActor
annotation in the new recorder; the next run exposed an overstrict KVO-count
assertion. Both test defects were corrected before the final passing run.
The generated verification products were then removed. No new paired latency
or memory comparison, rendered titlebar acceptance, or spoken VoiceOver check
was performed; these results do not establish release readiness.

## Ownership follow-up — development build 1113, 2026-10-22

The retained-host design no longer swaps a document environment into a shared
`ContentView`. Its 262 local state properties now use normal `@State` again,
rather than each carrying the shared-host wrapper's environment lookup,
fallback, initial value, key and observable box. The host asserts permanent
document ownership. iOS/visionOS previously aliased that wrapper to `State`, so
their storage behavior is unchanged. Captured document models still use the
installed-model wrapper; file coordination and security scopes are unchanged.

Exploratory optimized runs reduced resident growth substantially versus build
1112, but still failed release parity. The completed editor-only exploratory
report recorded approximately 173 MiB growth versus 89 MiB in 2.0, small-file
opening 242 versus 152 ms, and warm switching 13/25 ms median/p95 versus
120/1212 ms. These runs overlapped separate UI work and are **not final acceptance**;
the later paired control experiment independently retained the lower-memory
direction. An additional modal-callback reference snapshot was rejected: three
paired runs did not improve overall results (control/variant small-file medians
196/202 ms, batch medians 411/434 ms, resident-growth medians 156/172 MiB).
That snapshot change is not in the source checkout.

New cold-profile mode repeats small-file opens after app startup and labels its
output `TAB_RELEASE_PARITY_DIAGNOSTIC_PAUSE`; the unchanged acceptance checker
rejects it. Sampling after the startup marker identifies synchronous toolbar
construction/layout in `MacDocumentToolbar.ToolbarCoordinator.bind`, including
the `itemIdentifiers` assignment, as a remaining contributor. This is not proof
that a speculative toolbar rewrite improves the application. Traces:
`/private/tmp/neon-cold-after-startup.sample.txt` and its diagnostic log.

All four required platform builds passed for the state change. Final macOS
window/loading/appearance tests executed 129 tests with 128 passing, one opt-in
benchmark skipped, zero failures. The enhanced integration test preserves two
different native caret positions, host identities and toolbar identities across
repeated tab selection. The first ten-test StoreKit pass in the newly named host
had five empty-fixture failures; re-registering that now-launched disposable
host resolved routing and the ten-test recheck passed. Results:
`/private/tmp/neon-owner-final-regressions.xcresult` and
`/private/tmp/neon-owner-storekit-recheck.xcresult`. Do not label the initial
combined test run a pass.

The full editor still reproduced the white/gray titlebar mismatch with a
background preference installed in both hosting contexts. The latest unverified
candidate removes scene bridging from the inner document host and keeps an
explicit, availability-guarded toolbar background at the primary scene boundary
only. Native toolbar identities are preserved by the integration tests. The Mac
locked before a rendered comparison of that final ownership change; no unlock,
normal-editor restart or user-document mutation was attempted. Final titlebar,
accessibility and repeated interactive performance acceptance remain blocked on
an unlocked desktop. Version 2.1 is **not release-ready**.

## Follow-up verification — development build 1112, 2026-10-22

The file-open path now submits its detached coordinated read before queuing
main-actor result installation, allowing I/O to overlap native-window setup.
The installer acquires its strong document owner only after the read completes.
A regression holds a coordinated writer open and verifies that closing the
pending document releases its owner before the provider becomes available.

AppKit-created tabs now install their editor hosting view at the window content
root, rather than below the temporary loading surface. Window presentation
bridges `.title`, but not SwiftUI toolbars; the physical native toolbar remains
unchanged across selection. A retained window controller owns the loading
surface's close protection and notifications after root replacement. Tests
cover close/unregister behavior and rejection of a foreign document/window pair.
This corrects a presentation-ownership difference found between the primary
SwiftUI scene and AppKit-created tabs, but it does not resolve their rendered
appearance mismatch. After explicit authorization, selecting the first and then
the second tab in the disposable build-1112 app still showed a white primary
titlebar versus a light-gray child titlebar under the same inactive-window
conditions. Appearance acceptance therefore fails; passing lifecycle tests is
not visual proof. No documents were edited, saved or closed during this comparison.

The final focused macOS pass executed 139 tests: 138 passed, one opt-in benchmark
was skipped, zero failed (`/private/tmp/neon-root-final-regressions.xcresult`).
This includes 59 file-open, 46 native-window, 10 StoreKit and 24 translucency tests.
The shared loader change passed the required macOS, iPhone, iPad and visionOS
build matrix with Xcode 27.1 (27A9275); the later macOS-only root/lifetime changes
passed their targeted macOS build/tests. No new Swift compiler, view-publication
or SceneStorage lifecycle warning was observed. Xcode's informational AppIntents
metadata-extraction warning remains unrelated.

Local StoreKit verification is now passing. The isolated, renamed test app had
not been registered with LaunchServices: storekitagent reported application-not-
found (-10814), so its Xcode test-session context could not route to that host.
Registering only the disposable app resolved the lookup. All ten support tests,
including actual local `displayPrice` and simulated consumable purchase, passed.
The tests use a bundled configuration, validate the fixture before suspending a
shared lookup, and test alert behavior instead of reading inaccessible source
files. This is local StoreKit Test evidence, not App Store pricing or purchase
acceptance; no production product IDs, pricing fallbacks or security settings changed.

Three complete alternating optimized release/candidate runs per preview mode
used the unchanged, correct-revision first-draw gate:

| Workload (median) | 2.0 editor / preview | Build 1112 editor / preview |
| --- | ---: | ---: |
| Warm switch, ms | 85 / 157 | 11 / 11 |
| Warm switch p95, ms | 586 / 1173 | 20 / 24 |
| Small Swift open, ms | 119 / 127 | 166 / 149 |
| Twelve-file loading, ms | 133 / 104 | 291 / 327 |
| Resident growth, MiB | 142 / 162 | 477 / 381 |

Both overall acceptance reports **fail**. Full retained per-document SwiftUI
graphs/rendering surfaces still carry a substantial memory cost, and cold/batch
opening is slower. Do not describe this candidate as release-ready or universally
instant. A single diagnostic root-host run is not substituted for these repeated
results. Logs: `/private/tmp/neon-root-final-{release,native}-{edit,preview}-{1,2,3}.log`;
reports: `/private/tmp/neon-root-final-{edit,preview}-parity.json`. Results from the
earlier inner-host build 1111 also failed and are retained under
`/private/tmp/neon-followup-{edit,preview}-parity.json`. These are disposable-host
optimized measurements, not signed distribution archives or physical-device proof.

## Earlier shared-surface prototype (builds 1104–1109)

Development builds 1104–1109 investigate sharing one editor hosting graph per
native tab group while retaining document-owned state, bindings, file presenters,
close validation and per-window toolbars. These are uncommitted development
changes, not a released performance improvement.

The first optimized editor-only run recorded 81 ms median warm activation,
243 ms small-Swift opening, 261 ms large-Markdown opening, 882 ms twelve-file
loading and 111.4 MiB resident growth. Evidence:
`/private/tmp/neon-shared-final-native-edit-1.log`. This is one run, not three
paired acceptance runs; it does **not** establish parity. In particular, batch
loading remains slower and must not be represented as fixed. The appearance-only
backing-layer correction in build 1106 was not part of that timing sample.

Build 1109 removes a measured contributor: repeated crash-report prefix
classification during the shared graph's view evaluation. Each document now
caches only the classification result, keyed by document identity, content
revision and external revision; the cache does not retain closed documents or
cache read failures. The status bar reuses the document's maintained line index
instead of scheduling a complete-text scan on the main actor. Its no-document
fallback counts an immutable snapshot in a detached utility task and rejects
cancelled results.

One optimized editor-only run before this change recorded 88–240 ms warm
activation (median 118 ms); the first run after it recorded 68–86 ms (median
81 ms). Logs: `/private/tmp/neon-ready-native-edit-1.log` and
`/private/tmp/neon-ready-cache-native-edit-1.log`. These are individual runs, not
repeated paired acceptance or a universal speedup claim. The sample trace
`/private/tmp/neon-ready-warm.sample.txt` identifies classification in
`ContentView.isAppleCrashReportDocument` and a line-count task on the main
thread. Native hosting/focus/layout work remains, so this does **not** establish
instant switching or release parity.

The final build-1109 regression pass executed 262 tests across document tabs,
file opening, toolbar selection, language detection and editor layout: 261
passed, one separately opt-in benchmark was skipped, and none failed. The five
new regressions cover positive/negative cache reuse, edits/external refreshes,
document replacement/revision reset, bounded reads/read failures and weak
document ownership. Results: `/private/tmp/neon-classification-regressions.xcresult`
and `/private/tmp/neon-classification-integration.xcresult`. The required build
matrix passed macOS, iPhone/iPad simulator and visionOS. No new cross-platform
build issue was found; this is not physical-device acceptance.

Three complete alternating release/candidate runs per preview setting were then
captured without simultaneous builds or UI automation. Warm-switch median/p95:

| Setting | Published 2.0, ms | Candidate, ms |
| --- | ---: | ---: |
| Editor only | 89 / 505 | 50 / 62 |
| Markdown preview enabled | 125 / 984 | 73 / 105 |

Raw logs: `/private/tmp/neon-classification-{release,native}-{edit,preview}-{1,2,3}.log`.
Both unchanged acceptance checks still **failed overall**. Editor-only small-file
opening was 186 ms versus 124 ms, twelve-file loading 701 ms versus 94 ms, and
resident growth 167.5 MiB versus 88.7 MiB (medians). With preview enabled,
small-file opening was 165 ms versus 119 ms, batch loading 659 ms versus 93 ms,
and resident growth 203.0 MiB versus 66.8 MiB. Reports:
`/private/tmp/neon-classification-edit-parity.json` and
`/private/tmp/neon-classification-preview-parity.json`. This removes measured
contributors but does not make switching instant or clear the release gate.

Release-workflow tests (64), the offline 2.1.0 preparation rehearsal and the
Xcode Cloud metadata/toolchain preflight passed. Missing localized timeline
entries and required Unreleased headings were supplied; published metadata was
not changed. These checks did not publish, sign, notarize or verify StoreKit
pricing, and do not override the failed performance/visual acceptance.

The focused candidate regression suite executed 239 tests: 238 passed and one
opt-in benchmark was skipped. Result:
`/private/tmp/neon-shared-surface-final-regressions.xcresult`. This covers state
and binding ownership, inactive dirty-close validation, filename metadata,
file loading, native layout and toolbar selection; it is not release timing,
full accessibility acceptance or physical-device proof.

The startup chrome regression initially exposed transparent titlebar drawing
and a clear window backing. AppKit toolbars use in-window blending;
the editor's behind-window visual effect cannot supply a missing native backing
above its content bounds. Native document windows now retain the system window
background before presentation and during appearance updates, while editor
content keeps its existing behind-window material. That was insufficient:
paired screenshots still showed a white SwiftUI primary-window header versus a
gray AppKit child-window header. The shared editor also emitted unconditional
SwiftUI toolbar background/visibility preferences, despite AppKit owning the
native toolbar. Build 1108 restricts those preferences to the legacy toolbar,
keeps native focus visibility on its physical NSToolbar, declares the SwiftUI
scene's native container background, and removes the competing per-activation
background assignment. Primary action hosts explicitly use 17-point symbols to
restore the released toolbar scale. The 24 appearance/toolbar tests passed;
the subsequent rendered dark-mode comparison still showed a darker first-tab
titlebar than the child tab. That visual regression remains open. Neither this
appearance change nor its performance impact has completed acceptance.

StoreKit verification remains separate and unresolved. The debug Run scheme
selects the correct configuration and product ID. Tests now load the bundled
configuration instead of an inaccessible source-checkout path. The isolated
local StoreKit lookup still returned no product; the full purchase suite did
not pass. One source-inspection test additionally cannot read checkout files
from the sandboxed test host. Do not represent this as successful price or
purchase verification.
