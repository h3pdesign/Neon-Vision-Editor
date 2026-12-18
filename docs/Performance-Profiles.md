# Performance Profiles and Budgets

This is a dated engineering log, newest entries first. Build numbers and results describe the build named in each heading. The versioned budget contract is [`performance-baselines.json`](performance-baselines.json), checked by `scripts/ci/check_performance_budget.py`; the recording protocol and guardrails are near the end of this file. Older entries for builds 1104–1119 (October 2026) are in [`archive/Performance-Profiles-2026-10.md`](archive/Performance-Profiles-2026-10.md).

## iPhone Duo toolbar (#498) — build 1120, 2026-10-22

With the iOS 27.1 SDK, the phone editor toolbar moves into a vertical column on
the edge where the system presents vertical bars (`toolbarVerticalEdge`), below
the status bar and camera occlusions (`reservedRegions(kind: .occlusion)`).
Where the system presents horizontal bars, including the rotated open pose,
the existing bottom toolbar is kept; this follows the system signal rather than
detecting the device. Column geometry is covered by
`IOSVerticalToolbarPolicy` tests in `ContentViewLayoutTests`.

Verified on the Xcode 27.1 iPhone Duo simulator: closed (outer display), open
(inner display), partially folded, and rotated open; the user also checked the
device simulator. Not verified: closed and partially folded poses while
rotated, physical hardware. The editor text still spans the fold when partially
folded; fold-aware editor/preview splitting is separate work.

The `IOS_27_1_DUO_LAYOUT` condition is set for the `iphoneos`/`iphonesimulator`
27.1–27.9 SDKs (27.0 lacks the APIs). Xcode conditional settings accept `*`
but not character classes, and `project.pbxproj` gives overlapping conditions
no defined order, so the SDK list is explicit; extend it for SDK 28.

## Current development status: window-owned native editor surfaces

Build 1110 removes the measured warm-switch graph handoff. A fresh sample of
build 1109 (`/private/tmp/neon-instant-current.sample.txt`) attributed 856 main
thread samples to `NativeEditorSurfaceGroup.install` attaching the hosting view;
673 descended through `NSHostingView.viewDidMoveToWindow` into SwiftUI focus
traversal. This synchronously requested the changed document's view graph.
Changing attachment order alone did not improve the result (48–67 ms warm
draws in `/private/tmp/neon-instant-order-edit.log`), so that experiment was
discarded rather than shipped.

Each visited document now retains its editor attached to its own native window.
Unvisited restored windows still mount no editor until selected. Switching a
visited tab no longer reparents the full graph, substitutes its document
environment, or rereads its initial viewport. Native tabs remain the default;
the shared project-card session, file presenters, document bindings and
dirty-close validation retain their existing ownership. Closing a document
removes its rendering entry through the existing unregister path.

The macOS regression pass executed 286 tests: 285 passed, one opt-in benchmark
was skipped, none failed (`/private/tmp/neon-instant-regressions.xcresult`). The
updated regression asserts distinct document hosts/canvases, attachment stability
across repeated selection, filenames, independent content and inactive close
protection. No new SwiftUI publication or SceneStorage lifecycle warning was
observed in that pass. This change is macOS-only; the preceding shared-code
platform matrix remains separately documented below.

Three complete alternating release/candidate runs per mode then measured:

| Warm switching | Published 2.0 median / p95, ms | Build 1110 median / p95, ms |
| --- | ---: | ---: |
| Editor only | 99 / 496 | 10 / 23 |
| Markdown preview enabled | 124 / 581 | 9 / 18 |

Logs: `/private/tmp/neon-instant-{release,native}-{edit,preview}-{1,2,3}.log`.
These are optimized disposable-host measurements, not signed release archives or
an absolute zero-latency guarantee. The renderer must still draw the correct
loaded revision with a populated toolbar; no snapshot-only or placeholder draw
qualifies. Diagnostic warm-profile runs are explicitly rejected by the checker.

Both overall parity reports still fail:
`/private/tmp/neon-instant-edit-parity.json` and
`/private/tmp/neon-instant-preview-parity.json`. Small-file opening medians were
159/157 ms (editor/preview) versus 124/118 ms in 2.0, and twelve-file loading
314/375 ms versus 69/89 ms. Resident-growth medians were 209/246 MiB versus
92/123 MiB. The initial editor-only experiment's approximately 7 MiB growth did
not reproduce in the repeated runs and is not an accepted memory improvement.
Fast warm selection does not clear these remaining release blockers.

The separately identified build-1110 UI app verified Swift/Markdown filename
tabs, independent document/preview contents, restoring an already-focused
editor and its caret after returning to its tab, typing into that document,
and unsaved-close Cancel/Don't Save behavior using disposable fixtures. Native
tab and editor accessibility labels were present. Spoken VoiceOver and complete
keyboard focus-order acceptance were not performed. Further keyboard-navigation
automation stopped when the tool reported concurrent user interaction with the
test app. No normal editor or user documents were modified.

## Native tab activation regression harness

`VirtualEditorPerformanceTests.testTabSwitchActivationBenchmarkRecordsRealSwiftUIViewportAndDraw` attaches the actual SwiftUI representable to a disposable macOS window, switches between Markdown, Swift and single-line Unicode JSON, and waits for the renderer's real first-draw stage. It reports cold samples and warm median/tail samples. It does not manually mark viewport/draw events and does not open user documents.

Run the focused suite in **Release** with elevated Xcode access:

```bash
xcodebuild -project 'Neon Vision Editor.xcodeproj' -scheme 'Neon Vision Editor' \
  -configuration Release-GitHub ENABLE_TESTABILITY=YES DEAD_CODE_STRIPPING=NO \
  COPY_PHASE_STRIP=NO STRIP_INSTALLED_PRODUCT=NO CODE_SIGNING_ALLOWED=NO \
  -destination 'platform=macOS' \
  -only-testing:'Neon Vision EditorTests/VirtualEditorPerformanceTests' test
```

The test-only overrides enable `@testable` linking without changing shipping settings; Swift still uses Release optimization. The 100 ms warm median / 250 ms warm tail limits are regression ceilings, not an instant-switch claim. This harness isolates native editor activation; separately profile the complete application with preview on/off, cold file-provider reads, multiple windows, and iPhone/iPad hardware. Keep raw traces, median/p95, OS/toolchain, fixture sizes and build configuration with results. Do not equate fixture generation, simulator builds or the native harness with end-to-end device proof.

Initial macOS reads use immutable document snapshots and independent coordinated file handles. Captured indexes are validated against file identity and data generation, not size/mtime alone. Providers without supported version identifiers use a cancellable 256 KiB-chunk fingerprint check of the indexed source bytes; prepared indexes require a complete-source scan on that fallback path, so network/provider cold activation can remain slower. Fingerprints are accumulated during existing index passes without retaining the whole file. Completed reads install only for matching resource/document/activation/revisions. Warm render states are bounded to eight entries with a 16 MiB conservative retention-cost budget, keyed by revisions, caret, theme/font/wrapping and viewport width. This budget estimates retained text/attributed-line cost; use Allocations to measure actual Core Text heap residency. Markdown HTML has a separate six-entry / 8 MiB UTF-8 cache; local-image renders continue bypassing HTML reuse.

### Local optimized harness evidence — 2026-10-14

Xcode 27.0 (27A266a), macOS destination, development 1.9.4/build 1086. All runs used a disposable SwiftUI-hosted native editor window and the same Markdown/Swift/single-line Unicode JSON fixtures, with preview excluded from this native activation benchmark. Test-only linking overrides above were enabled; these are not bit-identical shipping binaries.

| Fresh test-host process | Cold first-draw samples, ms (Swift / JSON / Markdown) | Warm median, ms | Warm p95, ms |
| --- | --- | --- | --- |
| Full regression pass | 9 / 93 / 31 | 2 | 5 |
| Repeat 2 | 100 / 431 / 186 | 3 | 32 |
| Repeat 3 | 358 / 101 / 154 | 5 | 32 |

The full optimized regression pass ran 183 tests with zero failures, including actual WebKit in-place updates/fallback and focus retention, native keyboard/accessibility contracts, lazy snapshot ownership, same-resource document replacement and cancellation. Raw local results/logs are `/private/tmp/NeonOptimization20261014-complete.xcresult`, `/private/tmp/NeonOptimization20261014-perf2.xcresult`, `/private/tmp/NeonOptimization20261014-perf3.xcresult` and their `neon-optimization-*` logs. Temporary result locations are not durable CI artifacts; hosted CI uploads its own runtime results.

PR #772 follow-up (development build 1087): the same-size/preserved-timestamp snapshot regression failed all four rewrite cases before the fix. The final optimized document/layout/activation pass ran 142 tests with zero failures. Fresh-host warm medians were 7 ms (p95 38 ms), 4 ms (p95 32 ms), and 3 ms (p95 7 ms in the complete targeted pass). Two earlier combined passes exceeded the unchanged 100 ms warm ceiling at 113 and 122 ms; those timing failures are retained, not erased or treated as a proven source-validation regression. This benchmark uses in-memory documents, outside the file-validation path. It now logs per-activation UI/viewport/draw stages and window activation/visibility to diagnose scheduling variability. Results are `/private/tmp/nve-pr772-red-exact-20261014.xcresult`, `/private/tmp/nve-pr772-green-20261014.xcresult`, `/private/tmp/nve-pr772-final-20261014.xcresult`, `/private/tmp/nve-pr772-perf-repeat1-20261014.xcresult`, `/private/tmp/nve-pr772-stages-20261014.xcresult`, and `/private/tmp/nve-pr772-final-stages-20261014.xcresult`, with matching log files.

Recorded passing warm runs meet the regression budget, but timings vary across test processes. Cold activation varies considerably and is **not guaranteed instant**. This is not a before/after comparison against v1.9.3, nor proof of complete-app startup, preview-enabled switching, file-provider latency, hardware memory behavior or physical-device accessibility. Those remain separate profiling/sign-off tasks.

Compatible inert Markdown pages update only `main.content`, preserving equal nodes and relative scroll position. Document, base URL, script policy or HTML-shell changes, ambiguous markers, unsafe elements and JavaScript failures fall back to a full navigation. Content scripts remain disabled; no telemetry or new network requests are introduced.

Run `scripts/benchmark_large_file.sh` on a quiet machine before changing debounces, caches, or rendering paths. It creates deterministic Swift, TypeScript, JSON, NDJSON, CSV, and Markdown files plus separate 500-card Markdown and PDF project fixtures (override with `NVE_BENCHMARK_CARD_COUNT` and `NVE_BENCHMARK_PDF_CARD_COUNT`).

`docs/performance-baselines.json` is the versioned contract for fixture sizes and stable retained-data limits. `scripts/ci/check_performance_budget.py` verifies that the JSON contract still matches the runtime Git and draft-recovery bounds; it deliberately does not gate raw timings, which vary across hardware and simulator runtimes.

## Capture matrix

### Controller-owned native editor (development build 1116)

The current macOS source layout is owned by `MacDocumentContentController`,
with direct native canvas creation/update and separate lazy status, find,
minimap, structured-mode, sidebar, and preview hosts. Ordinary toolbar actions
use native buttons. The existing scene/document-state coordinator remains;
this architectural change alone is not a claim of full 2.0 performance parity.
The final controller/toolbar/native-window/native-layout regression pass executes
167 tests (166 passed, one existing skip), including direct-canvas identity, independent document ownership,
split-pane release, source/reading/source transitions, absent optional factories,
accessory layout, deferred geometry publication, and per-window action routing.

`bash scripts/ci/profile_native_document_tabs.sh OUTPUT_DIRECTORY edit` builds
only the current native implementation in a disposable source snapshot and runs
three optimized foreground workloads. Use `preview` for the preview-enabled
workload or `both` to compile once and run all six. Its generated app/source copy is removed automatically, and each run
has a 90-second process timeout. It never runs the old tab implementation. Logs
are evidence only when all workload metrics and a completion marker are present;
compare them with previously recorded matching release logs. Explicit foreground
activation and a process activity prevent background App Nap from being mistaken
for document activation latency. The normal app and shipping sources are not
modified by these harness adaptations.

### Native tabs versus the published release

Performance parity is a separate acceptance requirement from a passing build or
a fast warm-tab median. Do not publish 2.1 on the strength of a synthetic canvas
benchmark alone.

`scripts/tab_release_parity.swift` is an opt-in, disposable macOS app harness. It
uses the real `ContentView`, file loading, editor canvas, saves and native tab
coordinator. Compile identical harness copies in isolated source snapshots of
the latest published tag and development checkout, using the same Xcode, `-O`,
preferences and machine. `NVE_TAB_PARITY_APP` selects its app entry point;
`NVE_RELEASE_BASELINE` selects the released in-window tab model. Only the
disposable snapshots replace the normal app entry point and gate the canvas's
first-draw measurement through `canRecordDraw(tabID:contentRevision:)`. That
gate rejects loading placeholders and stale revisions. Never make those harness
adaptations in the shipping app. The bundle ID must start with
`h3p.NeonTabParity.` and execution requires `NVE_RUN_TAB_PARITY=1`.

Alternate release/native runs sequentially, without concurrent builds or UI
inspection. Record at least three complete runs for each preview setting via
`NVE_PARITY_PREVIEW_MODE=preview` and `edit`. Workloads cover initial editor
presentation, new small/source/Unicode JSON/large Markdown files, returning to
tabs, typing, resizing, scrolling, saving, closing, retained resident-memory
growth and loading twelve files. The batch case is **not** full bookmark,
provider, conflict-dialog or recovered-draft startup verification. Resident
growth excludes WebKit child processes and does not certify peak memory or
absence of leaks. Simulator/device, external sync, project-card scrolling and
spoken accessibility acceptance remain separate.

Compare each setting with:

```bash
python3 scripts/ci/check_tab_release_parity.py release-1.log release-2.log release-3.log \
  --native native-1.log native-2.log native-3.log
python3 scripts/ci/test_tab_release_parity.py
```

The checker rejects incomplete, mismatched or invalid evidence and reports a
regression if either median or p95 exceeds the release. It intentionally grants
no performance allowance: investigate noise with more paired runs rather than
raising the limits to accept a slowdown. This is an explicit local acceptance
check, not an automatically executed hosted-release gate or a universal speed
guarantee. Preserve failing results; a partial improvement is not parity.

#### 2026-10-21 acceptance result: NOT PASSED

Baseline: published `v2.0.0` (`08f70c6163d440deac80146e944e37f93fde80a9`).
Candidate: the native-tab working changes based on `7fd70c72`, including
document-event ownership filtering and hidden detached-preview work elimination.
Both use Xcode 27.1, macOS 27.0.1, arm64 and Debug with `-O`, not signed
distribution archives. Each setting has three complete alternating release/native
runs. The same loaded-revision draw guard is applied only to both harness copies.

Medians below describe the captured workloads, not a claim of parity; the checker
also tests p95. Units are milliseconds except resident growth.

| Workload | Release, preview | Native, preview | Release, editor only | Native, editor only |
| --- | ---: | ---: | ---: | ---: |
| Return to an open tab | 130 | 15 | 91 | 15 |
| Open small Swift | 101 | 277 | 99 | 275 |
| Open Unicode JSON | 170 | 306 | 189 | 285 |
| Open large Markdown | 243 | 312 | 159 | 283 |
| Open 100,000-line Swift | 1,131 | 333 | 1,127 | 347 |
| Load twelve small files | 97 | 370 | 88 | 340 |
| Retained-editor resident growth, MiB | 163 | 423 | 129 | 430 |

Both parity comparisons return exit status 1. Raw logs are
`/private/tmp/neon-parity-{release,native}-{preview,edit}-{1,2,3}.log`;
the complete median/p95 reports are
`/private/tmp/neon-tab-release-parity-{preview,edit}.json`.

Root causes fixed during this comparison:

- Global caret/selection notifications fell back to each other window's selected
  document. Every keystroke invalidated hidden editors and changed their cursor
  status. A repeated pre-fix native run measured small-file typing at about
  560–590 ms; ownership filtering restored it to about 12–15 ms.
- The installed-but-hidden detached-preview presenter projected and sanitized
  full document source on editor updates. A main-thread sample reached
  `detachedPreviewHTML → webPreviewHTML → webPreviewSourceWithCSP` for non-preview
  documents. The getter now exits before reading the document while hidden.

Remaining acceptance work: cold opening, batch loading, retained memory and
several tail-latency cases still regress. Investigate the per-document
`NSWindow`/`NSHostingView` construction and retained graphs with allocation/hitch
profiles before selecting a reuse architecture. Do not mask those costs with a
placeholder, accept higher limits, or call the native implementation release-ready.
Full recovered-session, external-provider, device and accessibility acceptance
is not covered by this harness. No 2.1 release was published by this check.

#### Build 1102 follow-up: native tabs remain default, parity NOT PASSED

The requested product direction is unchanged: native tabs stay the default.
The follow-up removes repeated native title/URL/dirty-state setter calls, uses
existing tab-group insertion for background windows without selecting them, and
populates the complete AppKit language menu only when it opens. Regression tests
assert unchanged metadata causes no setter writes, background insertion preserves
selection, and menu construction/sizing does not enumerate unopened language rows.

Three fresh paired runs per mode alternate baseline/candidate order. These runs
occurred with higher unrelated desktop activity; compare within each paired set,
not absolute times or RSS against the earlier quieter set. The checker still
compares both median and p95 without relaxing thresholds.

| Workload | Release, preview | Native, preview | Release, editor only | Native, editor only |
| --- | ---: | ---: | ---: | ---: |
| Startup editor draw, ms | 724 | 632 | 616 | 474 |
| Return to an open tab, ms | 190 | 17 | 129 | 14 |
| Open small Swift, ms | 164 | 317 | 151 | 338 |
| Open Unicode JSON, ms | 201 | 361 | 210 | 315 |
| Open large Markdown, ms | 337 | 421 | 238 | 295 |
| Open 100,000-line Swift, ms | 1,567 | 547 | 1,365 | 477 |
| Load twelve small files, ms | 135 | 484 | 135 | 453 |
| Retained-editor resident growth, MiB | 60.8 | 112.2 | 27.0 | 117.4 |

Both comparisons fail. Logs are
`/private/tmp/neon-tab-creation-{Release,Native}-{preview,edit}-{1,2,3}.log`;
reports are `/private/tmp/neon-tab-creation-{preview,edit}.json`.
RSS depends on system pressure and excludes WebKit child processes; it is not
peak memory or a complete accounting of memory cost.

Matched allocation snapshots also show a structural cost: about 49,545 versus
237,758 AttributeGraph nodes, 83 versus 140 MB of heap allocations, and 33.7 versus
119.2 MB of resident IOSurface backing in the captured baseline/native processes.
Each visited native window retains a full editor SwiftUI graph and backing
surfaces. A disposable shared-host prototype reduced retained growth but raised
warm activation from roughly 15 ms to 149 ms, so it was rejected. A separate
diagnostic omitting unopened dialog presenters did not establish a cold-opening
improvement and was not promoted to app code. Neither experiment is release
evidence or a supported app configuration.

Verification: 212 tests passed, one opt-in benchmark skipped, no failures or
xcresult runtime warnings; macOS, iPhone/iPad simulator and visionOS builds passed.
The four parity-checker tests and static performance-budget check passed. The
rendered language control exposed the complete menu and updated the owning
document's language without changing its contents. Concurrent desktop interaction
prevented reliable keyboard-menu acceptance; spoken VoiceOver remains pending.
Cold opening, batch loading, memory, and several tail-latency cases remain open.
Passing correctness tests does not certify 2.0 performance parity or authorize a
2.1 release.

#### Build 1103 research: native toolbar prototypes rejected

This investigation follows Apple's [SwiftUI performance guidance](https://developer.apple.com/documentation/Xcode/understanding-and-improving-swiftui-performance),
[Instruments session](https://developer.apple.com/videos/play/wwdc2025/306/),
[hosting-view sizing contract](https://developer.apple.com/documentation/swiftui/nshostingview/sizingoptions),
and [toolbar design guidance](https://developer.apple.com/design/human-interface-guidelines/toolbars).
These are architectural constraints, not proof that a particular change is faster.

The inspected applications are not interchangeable benchmarks:

- [CotEditor](https://github.com/coteditor/CotEditor/blob/3893947d296b1a8f578e23a9e81d0d28bc1d39d9/CotEditor/Sources/Document%20Window/DocumentWindowController.swift)
  owns its AppKit toolbar in the document window controller and uses narrowly
  scoped SwiftUI hosts rather than a SwiftUI-owned window toolbar bridge.
- [CodeEdit](https://github.com/CodeEditApp/CodeEdit/blob/fa2aebd86373211c78626074b53ab75010767575/CodeEdit/Features/Documents/Controllers/CodeEditWindowController%2BToolbar.swift)
  also owns its toolbar and hosts individual SwiftUI controls, with a unique
  toolbar identifier per window. Its workspace tabs are not native window tabs.
- [TextMate](https://github.com/textmate/textmate/blob/346b52b108b387462d4b3def481fb74983ae89f3/Frameworks/DocumentWindow/src/DocumentWindowController.mm)
  uses a custom workspace tab bar and document view. Its architecture does not
  demonstrate equal costs for one native window per document.

A cold-opening main-thread sample reached
`NativeDocumentContentHost.installIfSelected → NSHostingView.viewDidMoveToWindow
→ updateToolbarBridge → NSWindow.setToolbar → windowDidGainToolbar → layout`.
Approximately 700 samples followed the late toolbar insertion path in
`/private/tmp/neon-cold-baseline.sample.txt`. This identifies avoidable toolbar
attachment work; it does not explain all retained per-window editor graphs.

An isolated candidate created the physical toolbar before adding a document window to
its native group. Existing SwiftUI actions remain hosted leaf controls; the
editor host bridged its title, not the toolbar. Controls retained their hosts
when their item list was unchanged. Overflow menus were constructed on request
from the current owning document. Apple's [identifier contract](https://developer.apple.com/documentation/appkit/nstoolbar/identifier-swift.property)
requires distinct identifiers here: equal identifiers synchronize item lists
across windows even with configuration autosaving disabled.

An earlier isolated owned-toolbar prototype omitted required toolbar delegate
methods and rendered no controls. Its apparent timing improvement is invalid
and must not be used. Isolated correctness regressions asserted actual item inventory,
stable toolbar/control identity, independent window ownership, lazy overflow,
and disabled actions. Benchmark evidence version 2 records first draw only
when both the document revision and a visible, nonempty toolbar are installed. Older
logs remain historical evidence, not inputs for this stricter acceptance run.

The completed, control-qualified candidate passed 215 correctness tests, with
one opt-in benchmark skipped. Rendered checks confirmed controls, collapse/
expand, document-specific language/preview state, and the complete language
menu. These results apply to the rejected prototype, not a shipped feature.
Three paired runs per preview mode still failed performance acceptance:

| Median workload | 2.0 edit | Candidate edit | 2.0 preview | Candidate preview |
| --- | ---: | ---: | ---: | ---: |
| Warm switch (ms) | 90 | 11 | 159 | 13 |
| Small Swift open (ms) | 142 | 239 | 146 | 230 |
| Large Markdown open (ms) | 183 | 283 | 292 | 309 |
| Twelve-file load (ms) | 118 | 351 | 97 | 416 |
| Retained editor RSS growth (MiB) | 90.4 | 183.1 | 82.8 | 146.0 |

Raw logs: `/private/tmp/neon-qualified-{release,native}-{edit,preview}-{1,2,3}.log`.
Reports: `/private/tmp/neon-qualified-{edit,preview}.json`. A subsequent isolated
two-host toolbar variant improved some cold-open timings, but retained growth
rose to approximately 429–430 MiB in two repeated edit-mode runs
(`/private/tmp/neon-grouped-native-edit-{1,2,3}.log`). It was also rejected.
RSS is system-pressure dependent and does not include all WebKit child processes.

Neither toolbar replacement is retained in app source. No production toolbar,
file ownership, preview, or session behavior was changed by this research pass;
the pre-existing native-tab work remains intact. The stricter benchmark gate,
its tests, research record, and development build 1103 are retained. Full editor
graph duplication remains unresolved. A future reuse design must separate
per-document presentation/command state from the physical editor host and
prove dirty-close, conflict-dialog, preview, detached-group, keyboard/focus, and
accessibility behavior before replacing the current ownership boundary.
Native tabs remain default, performance parity remains NOT PASSED, and the 2.1
release remains on hold. Do not convert these rejected prototypes into release
notes or claim an instant-opening fix.

Final retained-source verification: all four platform-matrix builds passed;
212 focused tests passed, one opt-in benchmark skipped, and the result bundle
recorded no runtime warnings. The four parity-evidence tests and static
performance-budget check passed. An earlier concurrent-compilation run failed
the unchanged large-Markdown external-refresh test's ten-second deadline
(`/private/tmp/neon-research-final-regressions.xcresult`). The unchanged suite
then passed without compilation (`neon-research-final-regressions-quiet.xcresult`),
and that exact refresh test passed three additional iterations in 2.22, 2.13,
and 2.04 seconds (`neon-research-refresh-repeat.xcresult`). Preserve the failed
run: these quiet passes do not certify refresh responsiveness under load.

### Open issue acceptance — 2026-10-14

- #770: the SwiftUI/UIKit stale-caret regression rewound native position 12 to persisted position 5 before the fix. Persistence is now an observation, not a same-resource navigation command; resource activation/loading completion still restores bookmarks, while Find and explicit range/line navigation keep their separate command route. The iPhone simulator reproducer and mobile/layout suites passed; physical iOS 26.0.1 confirmation remains distinct.
- Second-pass #770 regressions exposed two loading-state defects: finishing a deferred, chunked load lost bookmark 150000 and left the caret at 0; the empty loading placeholder also emitted a persistable caret notification. The installer now owns bookmark restoration until the complete buffer exists, and loading/partial-buffer caret telemetry is suppressed. Red bundles are `nve-issues-recheck-red-20261014.xcresult` and `nve-issues-recheck-placeholder-red-20261014.xcresult` in `/private/tmp`.
- Second-pass verification: macOS 93 executions (one opt-in UI fixture skipped), iPhone 83, iPad 83 (four phone-only cases skipped), and six native activation/Markdown preview regressions passed with no failures. The existing wrap-transition fixture previously changed an unobserved reference captured by a binding; it now supplies explicit changed configuration and awaits SwiftUI's update. Native first-draw benchmark: cold 18/92/98 ms, warm median 5 ms, warm tail 8 ms in this run; this is a synthetic hosted-editor measurement, not an instant-switch guarantee for the full app or physical hardware. All four platform builds and localization checks passed. The expected red test assertions/logs were preserved; their stalled diagnostic collectors were terminated after the failures, so those bundles are not completed verification runs.
- #766: the AppKit regression reset a manually browsed tab-strip offset from 1936 to 0 during an unchanged-selection update. Only a changed selection now reveals its tab. Native overflow buttons provide pointer/assistive navigation without changing the document-tab architecture requested separately in excluded issue #621.
- The overflow controls were visually inspected in their actual on-screen window and exposed correct accessible button names/enabled states. Initial optional external tab-interaction runs could not reliably target the QA window while another editor instance had restored documents; their failed fixture bundles (`nve-issues-mac-tabs-live*`) are retained. After the user saved and quit the editor, live pointer navigation successfully moved right to hidden tabs and left back to the first page; `/private/tmp/nve-release-tabs-uiqa-20261014.xcresult` passed. Native key/focus regressions also passed; spoken VoiceOver remains a separate acceptance step.
- #738: the existing Settings → Editor → Basics checkbox was located through the actual external accessibility tree, turned off and on, and verified against isolated persisted preferences with unchanged synthetic document contents. Run the fixture with `TEST_RUNNER_NVE_SETTINGS_INTERACTIVE_QA=1` and `-only-testing:'Neon Vision EditorTests/EditorSettingsDefaultsTests/testCSVSettingIsAccessibleAndPersistsWithoutChangingDocuments'`; it deliberately skips without an external UI driver. The successful acceptance bundle is `/private/tmp/nve-issues-mac-uiqa-active-20261014.xcresult`. Spoken VoiceOver and system keyboard-navigation preferences were not changed or certified by this run.
- #498: compact phone toolbar selection now follows the actual horizontal layout class, rather than assuming every phone is compact; existing iPad presentation is retained. Follow Apple's [iPhone Duo preparation guidance](https://developer.apple.com/iphone-duo/prepare/). Full-screen opt-in and device poses require a build using Xcode/iOS 27.1, which is not installed here. Before closing: verify outer/inner displays, open/closed/partially folded poses, portrait/landscape, both Split View sides, asymmetric safe areas, software/hardware keyboards, project/preview splits, Settings, and accessibility text sizes. Existing SDK 27.0 tests are not Duo certification.

| Workload | Measure | Baseline and threshold |
| --- | --- | --- |
| Large Markdown typing and preview | Time to first stable preview, typing hitch count, peak resident memory | Record a baseline per supported OS; investigate a regression of more than 20% or any sustained input hitch |
| 500 project cards | Index completion time, visible-card count, peak resident memory | All cards appear; investigate repeated indexing or a retained-card count above the fixture size |
| Large Git diff | Diff preparation time and retained output bytes | Output remains bounded by the existing Git-service cap; investigate truncation bypasses |
| Sidebar/card toggling | Peak resident memory after 20 toggles and whether it returns near baseline | Investigate monotonic growth across toggles |
| Crash recovery | Serialized payload size and restoration duration | Payload stays within the existing recovery budget and restoration remains interactive |

## Recording protocol

1. Use `scripts/capture_performance_profile.sh macos|iphone|ipad` to create the fixture log, raw Allocations trace, and capture record. Provide `NVE_PERFORMANCE_APP_PATH` for macOS or the booted simulator UDID in `NVE_PERFORMANCE_DEVICE_ID` for iPhone/iPad.
2. Start from a fresh launch, keep the same theme and preview layout, and record device/OS/Xcode versions.
3. Repeat each case three times; use the median for time and the largest observed resident memory.
4. Attach the raw `.trace`, `capture.json`, and fixture log to the change that alters a budget. The capture runner deliberately retains raw traces instead of invoking Xcode 27 beta's unreliable command-line XML exporter; inspect those traces in Instruments rather than treating `Document Missing Template Error` as a missing capture.

## Guardrails

- Do not turn a profile result into a universal hard limit until it is stable on macOS, iPhone, and iPad.
- Keep bounded file reads, card excerpts, Git output, and recovery payloads as correctness limits, not only performance optimizations.
- Treat an increase over 20% from the recorded median as a regression requiring either remediation or an explicit documented trade-off.
- Run `python3 scripts/ci/check_performance_budget.py` in CI or release preflight whenever a retained-data limit changes.

## Large-document editing contract

The v1.4.0 large-file path is file-backed rather than a full-document compatibility copy on every edit:

- `FileBackedTextDocument` keeps the source representation on disk, records UTF-16 edits, preserves the detected encoding and line endings, and streams an atomic replacement on save.
- `FileBackedTextViewportAdapter` supplies bounded text windows to the native editor. Viewport generations reject edits against stale windows, while caret and selection state are translated when a window is replaced.
- The macOS virtual text renderer draws visible lines with Core Text in `VirtualEditorCanvas`, an `NSView` implementing `NSTextInputClient`. It requests bounded viewport replacements around the scroll anchor and limits syntax highlighting/minimap work to the visible range. Measure viewport installation and replacement as rendering operations, not as full-document open operations.
- Large editable documents remain editable below the 100 MB partial-open boundary. The 100 MB-and-above path is intentionally read-only and exposes only the first 4 MB for safe inspection.
- Performance investigations must measure viewport replacement, scrolling, typing, save, and external-change handling separately; a full-document allocation in the per-edit path is a regression.

## Swift 6.4 and OS 27 audit (2026-09-14)

The v1.8.0 performance pass keeps optimizations evidence-driven:

- Terminal ANSI parsing and display sanitization run outside the main actor. The UI receives coalesced incremental attributed chunks every 33 ms and appends them to a native `NSTextView`; it does not rebuild the complete 240,000 UTF-16-unit scrollback value on every publication.
- Git diff presentations precompute changed, inline, and side-by-side display rows once. SwiftUI renders those rows with stable identities instead of filtering and rebuilding arrays during body evaluation.
- The Data iteration benchmark in issue #507 measured `withUnsafeBytes` at 0.32 seconds, RawSpan at 0.59 seconds, and `Data.enumerated()` at 2.12 seconds for the benchmark workload. Keep `withUnsafeBytes`; RawSpan is both OS-27-only and slower for this path.
- Foundation's OS 27 implementations of `Data`, `NSData`, `URL`, `NSURL`, and `CFURL` are runtime replacements, so they require no source-level availability branch. Release and platform-matrix builds require Xcode 27 and the OS 27 SDK family; the project index stays on native `URL` and cached `URLResourceValues`, normalizes its root once per scan, and receives the newer runtime automatically on OS 27 while retaining older deployment targets.
- Keep Swift 6 default main-actor isolation for UI ownership, but explicitly move measured parsing and formatting work off the main actor. Do not enable approachable concurrency as a performance switch.
- Do not add yielding accessors, blanket `@inline(always)`, or `@specialized` attributes until an Instruments trace identifies a remaining copy or dispatch hotspot. These features can increase exclusivity complexity or binary size without improving the current workloads.

The optimized Release-GitHub build was exercised on a MacBook Pro M5 Pro with macOS 27.0 (26A428) and Xcode 27.0 (27A266a). A 16,000-line PTY workload reached its completion marker, retained bounded scrollback, and produced no Instruments hang over 250 ms in a 30-second Time Profiler capture. ANSI work appeared on the processing worker; the incremental text bridge appeared only sparsely in CPU samples.

Automated tab switching covered HTML, CSV, Markdown, Swift, and Ada documents. Full accessibility-tree capture itself produced main-thread stalls while serializing very large editor and WebKit accessibility values, so those stalls are automation overhead and are not accepted as tab-switch latency measurements. Use the deterministic tab-switch and virtual-editor XCTest benchmarks plus the existing `TabSwitch` signposts for regression decisions.

No OS 26 runtime is installed on this machine, so an OS 26 versus OS 27 timing comparison remains unmeasured. Record that comparison on identical hardware before attributing a performance change to OS 27 Foundation or Swift runtime behavior.

## Primary-screen terminal follow-up

The development terminal now incrementally decodes UTF-8 bytes and parses cursor/erase controls on its output worker. The native text bridge applies immutable changed-suffix patches at the existing 33 ms cadence; retained screen text remains capped at 240,000 UTF-16 units. Alternate-screen applications remain unsupported. The high-volume PTY regression checks completion and bounded output, but is not a substitute for Instruments timing or memory evidence. Re-capture the terminal profile after this screen-rendering change; the v1.8.0 trace above describes the previous append-only implementation.

The full three-run macOS/iPhone/iPad workload matrix was required before issue #318 could be completed. #318 was closed on 2026-09-30; this file does not record that matrix. Build success and unit-test results do not supply those profiling measurements.
