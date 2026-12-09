# End-to-End UI Test Plan

Status: planned. As of v2.2.7 the project has no XCUITest target; `Project/Tests/Neon Vision EditorTests` holds in-process unit and integration tests only. Issue #318, which tracked this work, was closed without the UI-test target.

This plan defines the UI-test contract for Neon Vision Editor. It is intentionally separate from in-process unit tests: each UI case launches the built app and drives it only through accessibility identifiers.

## Test contract

- Use `XCUIApplication` with a fresh temporary project directory per test.
- Use stable `accessibilityIdentifier` values; never address controls by localized text.
- Use `waitForExistence` and predicate expectations. Fixed sleeps are prohibited.
- Capture a screenshot and the accessibility hierarchy on failure.
- Each destructive action must cover both confirm and cancel paths.

## macOS suite

| Flow | Success proof | Safe path |
| --- | --- | --- |
| Open, edit, save, restore | Saved document reopens with edited content | Cancel unsaved-close keeps the tab open |
| External conflict | Compare/reload decision is reachable | Cancel retains in-memory edits |
| Large document editing | The virtual text renderer scrolls through bounded windows, accepts an edit, preserves selection across viewport replacement, and saves successfully | A 100 MB-and-above file is labeled Partial Open, remains read-only, and cannot overwrite its source |
| Git | Stage, unstage, commit, and diff can be reached for filenames containing spaces and quotes | Cancel commit leaves the index unchanged |
| Terminal | A command produces output and stops cleanly | Stop terminates a spawned child process |
| Markdown/PDF | Markdown navigation reaches the selected heading and PDF export completes | Cancel export writes no destination file |

## iPhone and iPad suite

| Flow | Success proof | Safe path |
| --- | --- | --- |
| Toolbar presets | Every enabled preset action is reachable directly or in More | Switching presets preserves the active document |
| Accessibility | VoiceOver labels and focus order expose each toolbar action exactly once | Dynamic Type keeps More and language controls reachable |
| Keyboard | External keyboard shortcuts invoke their declared actions | No shortcut changes the inactive window/document |
| External import | Imported content opens in a new tab | Cancel leaves the existing tab unchanged |

## Manual text input and accessibility checks

- On a Mac with Dictation enabled, use the same shortcut and microphone in TextEdit and Neon. Start in the middle of a document, dictate a short phrase, revise it, then undo. Repeat with selected text and record which process quits if Dictation fails during activation.
- With Japanese and Chinese input sources, revise and commit marked text at the caret and over a selection. Cancel a composition and verify the source text stays intact. Repeat with an accent entered by a dead key.
- In a temporary project, open a file from a deeply nested folder and use View > Reveal Current File in Project after scrolling away. Verify the Files sidebar reveals the file and stays put while you browse without changing documents.
- At the narrowest supported Project Previews width, check the title and Layout and Files options in each supported language. With keyboard navigation and VoiceOver, confirm the controls remain reachable and announce their selected values. On iPhone and iPad, repeat with larger text.
- On a disposable external document, trigger a save failure and verify Retry, the Mac Save a Copy action, and access to an existing mobile recovery copy. Confirm the original tab keeps its unsaved text.

## CI execution

Run the suite as separate macOS, iPhone Simulator, and iPad Simulator jobs. The jobs must select the relevant test plan, retain `.xcresult` bundles on failure, and run the suite without network dependencies. The platform build matrix remains the compile gate; these are runtime gates.

## Rollout order

1. Add the dedicated XCUITest target and shared launch/temporary-project helpers.
2. Land the macOS open/edit/save/restore and terminal-child cases.
3. Land iPhone/iPad toolbar, More-menu, Dynamic Type, and import cases.
4. Add Git, conflict, Markdown navigation, and PDF-export coverage as the corresponding UI surfaces gain identifiers.
