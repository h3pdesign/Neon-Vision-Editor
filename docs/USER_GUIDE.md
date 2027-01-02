# Neon Vision Editor User Guide

This guide is the complete reference for using Neon Vision Editor on macOS, iPhone, iPad, and Apple Vision Pro. The [README](../README.md) is the short overview with downloads and release status; [`CHANGELOG.md`](../CHANGELOG.md) has the full release history.

## Contents

- [Getting started](#getting-started)
- [Install and update](#install-and-update)
- [Features](#features) (including [Markdown](#markdown))
- [Platform availability](#platform-availability)
- [Keyboard shortcuts](#keyboard-shortcuts)
- [Settings](#settings)
- [Privacy and security](#privacy-and-security)
- [Troubleshooting](#troubleshooting)
- [FAQ](#faq)
- [Known limitations](#known-limitations)
- [Markdown syntax reference](MARKDOWN_REFERENCE.md) (separate page)

## Getting started

The first five minutes, on the Mac. iPhone, iPad, and Vision Pro have the same commands in the toolbar and menus; with a hardware keyboard the shortcuts below work there too.

1. **Pick a look.** The Welcome Tour opens on first launch and lets you choose a theme. You can open it again any time from **Help > Show Welcome Tour**, and change the theme, fonts, and Markdown preview style in **Settings** (`Cmd+,`).
2. **Open your work.** Open a single file with `Cmd+O`, or a whole folder with `Cmd+Shift+O` to get the project sidebar. Recent project folders are remembered for next time. Toggle the sidebar with `Cmd+Option+P`.
3. **Jump around.** `Cmd+P` is Quick Open for any file in the project, `Cmd+Shift+J` jumps to a symbol, `Cmd+L` goes to a line, and `Cmd+Shift+F` searches all files in the folder.
4. **Write Markdown.** In a Markdown file the formatting bar sits below the tabs; `Cmd+B`, `Cmd+I`, and `Cmd+K` make text bold, italic, or a link, and `Cmd+Shift+P` shows the live preview. The [Markdown syntax reference](MARKDOWN_REFERENCE.md) lists everything the preview renders.
5. **Run something.** On the Mac, the run console runs the current script and the sidebar terminal opens a shell in the project folder (both sandboxed in the App Store build).
6. **Learn the rest.** `Cmd+?` opens the toolbar help with every button and shortcut; the [Keyboard shortcuts](#keyboard-shortcuts) table and the [Features](#features) chapter below go into detail.

## Install and update

Neon Vision Editor is available as a direct, notarized macOS download from [GitHub Releases](https://github.com/h3pdesign/Neon-Vision-Editor/releases), from the [App Store](https://apps.apple.com/de/app/neon-vision-editor/id6758950965) for macOS, iPhone, iPad, and Apple Vision Pro, and as a [TestFlight](https://testflight.apple.com/join/YWB2fGAP) beta. The direct build updates itself through Sparkle with a signed appcast; App Store builds update through the App Store.

### Quick install (curl)

Install the latest release directly:

```bash
curl -fsSL https://raw.githubusercontent.com/h3pdesign/Neon-Vision-Editor/main/scripts/install.sh | sh
```

Install without admin password prompts (user-local app folder):

```bash
curl -fsSL https://raw.githubusercontent.com/h3pdesign/Neon-Vision-Editor/main/scripts/install.sh | sh -s -- --appdir "$HOME/Applications"
```

### Homebrew

Install the official Homebrew cask:

```bash
brew install neon-vision-editor
```

The explicit cask form is equivalent:

```bash
brew install --cask neon-vision-editor
```

Cask source: [Homebrew/homebrew-cask](https://github.com/Homebrew/homebrew-cask/blob/HEAD/Casks/n/neon-vision-editor.rb). The official cask is the recommended source; Homebrew updates it from published GitHub releases. The older `h3pdesign/tap` tap (`brew install --cask h3pdesign/tap/neon-vision-editor`) is still updated after releases, so existing tap installs keep working.

If Homebrew asks for an admin password, it is usually because casks install into `/Applications`.
Use this to avoid that:

```bash
brew install --cask --appdir="$HOME/Applications" neon-vision-editor
```

### GitHub macOS command line helper

The direct macOS build from GitHub bundles an optional `nve` helper for terminal workflows. It is not included in the Mac App Store build. Install it only when you want a shell command:

1. Open **Settings > Support**.
2. Copy the **Command Line Helper** install command.
3. Run it in Terminal to link the bundled helper into `$HOME/bin`.

```bash
nve README.md
nve --wait --new-window "Project/Sources/Neon Vision Editor/UI/ContentView.swift"
nve --line 42 "Project/Sources/Neon Vision Editor/UI/ContentView.swift" # validates the line flag; cursor placement is not yet supported
```

Development builds can also link the repository copy:

```bash
mkdir -p "$HOME/bin"
ln -sf "$PWD/scripts/nve" "$HOME/bin/nve"
```

Permission model: the helper is optional and user-linked. It calls macOS Launch Services through `/usr/bin/open` and does not read file contents itself. Neon Vision Editor handles the document-open request inside the sandbox with user-selected read/write file access and security-scoped file access. It does not require Full Disk Access, Accessibility access, administrator permission, background services, or telemetry. See [`CommandLineHelper.md`](CommandLineHelper.md).

## Features

Neon Vision Editor keeps the surface minimal and focuses on fast writing and coding workflows. Which platforms offer each feature is listed under [Platform availability](#platform-availability).

### Editing Core

- Fast loading for regular and large text files with tabbed editing.
- Supported text files below 100 MB remain editable; unsupported large-file encodings can fall back to a read-only preview. The app starts a lightweight file-loading profile at 2 MB and can enable Large File Mode earlier for documents with high character or line counts.
- Large File Mode favors responsive opening, scrolling, and typing: full-document syntax analysis, minimap, preview, symbols, word count, and diff can be deferred or temporarily unavailable. The active mode and file size are shown in the editor status UI.
- In Low Power Mode the editor uses the **Battery** performance preset: it enters Large File Mode earlier and updates the preview, minimap, and word count less often while you type. Turn this off with **Use Battery in Low Power Mode** in the Editor settings.
- Choose **Standard** for normal processing, **Responsive** for chunked installation and deferred work, or **Plain Text** when an unstyled editor is the safest choice for an unusually large document.
- Every editable macOS document uses the native AppKit/Core Text virtual renderer. It draws bounded visual rows, caches line layouts, and preserves caret and selection positions as the viewport moves. Eligible large local files use disk-backed storage with indexing prepared in the background before the editor takes ownership. iOS/iPadOS/visionOS use a separate `UITextView` input and rendering path over the shared tab/document model.
- Files at **100 MB or more** open as a clearly marked, read-only **Partial Open**. Neon reads only the first 4 MB, ending at a line boundary where possible; it never loads the full file into the editor buffer or permits saving the partial content over the source.
- Broad Swift 6-ready syntax highlighting (including TeX/LaTeX and Typst/CeTZ), official Emmet 2 abbreviation expansion for markup and stylesheets, inline completion with Tab-to-accept, and regex Find/Replace with Replace All.
- On macOS, clickable gutter swatches for HEX colors in CSS, HTML, XML, SVG, and JSON/JSONC/JSON5 open a native color picker. Changes update the source through the normal edit/undo path, preserving short and alpha forms when representable.
- On supported iPads and Apple Pencil hardware, hover previews the caret and Pencil dragging selects text. Double-tap/squeeze undo follows the system's Pencil preferences.
- Optional Code Minimap gives a compact file overview, click-to-jump navigation, and a draggable viewport marker without changing the default editor surface.
- Invisible-character markers on iPhone and iPad render in a lightweight overlay so spaces, tabs, and newlines stay aligned while scrolling.
- Scrolling the iPhone editor dismisses the software keyboard; iPad keeps the keyboard available while scrolling for its pointer and hardware-keyboard workflows.
- Trackpad pinch on macOS and touch pinch on iPhone, iPad, and Apple Vision Pro adjust editor font size while retaining the normal font controls.
- Optional Vim workflow support and starter templates for common languages.
- **Tabs:** unsaved tabs show their first line of text as the title, new documents are numbered Untitled 1, Untitled 2, and so on, and **File > Rename Tab…** (Mac) or the tab's menu (iPhone and iPad) names an unsaved tab without saving a file. Custom names come back with the session. On the Mac, **File > Reopen Closed Tab** (`Shift+Cmd+T`) brings back closed files, most recent first.
- **Bookmarks (macOS):** **Editor > Bookmarks** toggles a bookmark with `Cmd+F2`; `F2` and `Shift+F2` jump between bookmarks. Bookmarks move with their lines, and Clear Bookmarks removes them all.
- **Expand and Shrink Selection (macOS):** `Control+Shift+Cmd+Right Arrow` grows a selection from word to brackets, line, and document; `Control+Shift+Cmd+Left Arrow` steps back.
- **Column guide (macOS):** a guide at 80, 100, or 120 characters shows where long lines begin (**Settings > Editor**).
- **Transform menu:** convert text to Title Case, camelCase, snake_case, or kebab-case, encode or decode Base64 and URLs, and Reverse Lines, Remove Duplicate Lines, or Remove Blank Lines in the selection or, with nothing selected, the whole document. Convert Indentation to Spaces and Convert Indentation to Tabs rewrite leading whitespace with the indent width from **Settings > Editor**.
- Syntax colors in every built-in theme meet the WCAG AA contrast ratio in light and dark appearance; colors you picked yourself are kept.
- When a local save fails, the app offers a retry and recovery options and keeps the original document open.
- Line commands work on the current line or every selected line: Toggle Comment (`Cmd+/`) uses the document language's comment syntax, plus Duplicate Line, Delete Line, Move Line Up/Down, Join Lines, Sort Lines, case conversion, and Trim Trailing Whitespace (which keeps indentation and line endings).
- JSON (including JSONC, JSON5, GeoJSON, and notebooks) and XML-family files (XML, plist, SVG, XSD, XSLT) can fold their structure: use the gutter triangle on the Mac or the chevron on iPhone and iPad, or Fold, Unfold, Fold All, and Unfold All. VoiceOver exposes the fold actions in the Actions rotor on iPhone and iPad.
- Completion offers keywords, document words, and macOS Text Replacements in a word list (arrow keys pick, Tab or Right Arrow accepts, Escape closes). **Accept Suggestions with Return** is an opt-in setting. MeierScript (`.meierscript`) has highlighting and, on the Mac, function completion with parameters.

### Navigation & Workflow

- Quick Open (`Cmd+P`), project sidebar navigation, and recursive project tree rendering. The Files sidebar marks the active file as you switch tabs, and **Reveal Current File in Project** scrolls to it, even inside deeply nested or filtered folders.
- Focus Mode hides secondary panes, preview, minimap, and macOS toolbar chrome without changing the open document. Its enabled state belongs to the current scene.
- The macOS Project Sidebar uses a single Files/Search/Git/Terminal glass rail with clearer active and inactive states, visible Git change counts, compact file-status rows, and a 450 pt default width. The Terminal tab is in both the direct and the Mac App Store build.
- The Terminal tab keeps output while switching tabs, offers project/home working-directory choices, and provides clear/restart controls. Since 2.4.1 both Mac builds include it; the Mac App Store build omits the Python project template, the Python interpreter setting, and the `nve` helper. In both builds the shell runs inside the App Sandbox: it reaches only folders you opened, and its home folder is the app container.
- The terminal recalls earlier commands with Up and Down Arrow, and sending a command after the shell exited starts a new shell. It provides a persistent PTY shell with a bounded primary screen and scrollback: ANSI colors and styles, progress-line rewrites, cursor movement, and erase commands render in place, and output is parsed off the main actor. Full-screen (alternate-screen) programs such as `vim` or `top` are not supported.
- **Run console (macOS):** `Cmd+R` runs the current MeierScript, Python, JavaScript (Node.js), Ruby, Perl, PHP, Lua, R, Bash, Zsh, Fish, PowerShell, or Swift document as it is in the editor, with an interpreter installed on the Mac (for example from Homebrew or the Xcode Command Line Tools; MeierScript uses the `meierscript` tool inside an installed SidUI Editor or SidUI Viewer); nothing is bundled or downloaded. Output appears while the script runs, and Stop also ends processes the script started. `Shift+Cmd+R` and Auto-Check check syntax where the language offers a check, and clicking an error jumps to its line. Output and Errors appear in resizable panes, and the console shows the folder the script starts in (the file's folder, or the app's folder for an unsaved document). Python uses the interpreter set in **Settings > Python** (direct build) or a `.venv` next to the file. In the Mac App Store build, scripts run inside the App Sandbox. **Help > Run Scripts Help…** explains the details.
- Side by Side (`Option+Cmd+\`) shows two open tabs of one window next to each other, both editable. See [`Side-by-Side-Editor.md`](Side-by-Side-Editor.md).
- The Markdown table of contents sidebar can sit on either side of the Mac editor, has its own text size, and jumps to headings on all platforms.
- Nearby transfer sends a copy of the current text document to another nearby device after an explicit pairing code and receiver consent (encrypted, up to 4 MB). It creates an independent copy; it does not sync documents.
- The `nve` helper (direct GitHub build) opens files from the terminal and supports `--wait`, `--new-window`, and `--line` compatibility flags.
- Find in Files keeps results visible on Mac and iPad when a match opens, while replacement targets start unselected by default.
- Find in Files matches whole words or regular expressions when you turn them on. With Use Regex, `$1` in the replacement inserts the first captured group. Replacing keeps each file's text encoding and line endings.
- **Files to include** in Find in Files limits the search, which also makes it faster. Patterns work as in `.gitignore` and are separated by commas: `*.swift, !Tests` searches Swift files outside folders named Tests. Letter case doesn't matter.
- Go to Line (`Cmd+L`) accepts a line, or a line and a column such as `12:5`. Quick Open accepts the same after a name, such as `Editor.swift:12:5`, and `:12` for the current document.
- Find in Files respects project and nested `.gitignore` files. Use the project sidebar's **Ignored Folders** menu to exclude `node_modules`, `build`, `dist`, and other listed output folders; custom paths and patterns belong in `.gitignore`. Unknown text-file extensions remain searchable. Git global excludes and tracked-file exceptions are not applied.
- Remote Sessions are opt-in: macOS owns SSH-key login and can publish an attach code so iPhone, iPad, and Apple Vision Pro can browse, open, edit, and explicitly save supported remote text files through the Mac-hosted broker.
- Project quick actions (`Expand All` / `Collapse All`), recent project folders, file filters for All Files, Modified, Images, PNG, PDF, and Markdown, and default ignored heavy folders (`.git`, `.build`, `node_modules`, `DerivedData`).

### Settings & Sync

- Shared files stay synchronized in already-open tabs when iCloud Drive, a network folder, or another app delivers changes. Clean tabs refresh automatically; dirty tabs require **Keep Local**, **Reload from Disk**, or **Compare**, and the status area reports progress and files needing review.
- iCloud Drive or the network folder provides document transport; Neon Vision Editor observes, refreshes, and protects conflicts without uploading editor contents to its own service.
- Optional iCloud Appearance & Theme Sync keeps appearance, theme colors, custom theme data, formatting toggles, and Markdown preview theme behavior aligned across signed-in devices.
- Appearance-sync status includes the latest local iCloud result and timestamp. That settings service does not sync documents, API tokens, remote sessions, or editor contents.

### Compare & Save

- Native side-by-side diff view for Compare with Disk and Compare Open Tabs workflows, with change navigation. Compare and the Git panel can ignore whitespace-only changes.
- Compare two folders on any platform and open a changed file's diff in the editor.
- Cross-platform `Save As…` and Close All Tabs with confirmation.
- Remote saves are explicit and conflict-aware; if the remote revision changes, the app offers a compare-before-reload path instead of overwriting silently.

### AI Assistance

- Saved chat conversations support questions about an explicitly selected snippet, the current file, project structure, or no document context. Responses retain Markdown and code formatting; request cancellation and retry stay within the conversation.
- Whole-file chat context is currently unavailable for large disk-backed documents; selection and project-structure context remain separate options.
- Apple Intelligence is the default provider selection on supported systems. Other providers are opt-in, including OpenAI, Anthropic, Gemini, Grok, OpenCode Go, Cheaper Inference, API Route, and a configurable OpenAI-compatible endpoint. Availability depends on the selected provider and device; core editing works offline.
- Provider credentials stay in Keychain. Cloud-context disclosures and sensitive-content checks let you review what will be sent; restoring a saved chat does not silently attach fresh editor content.
- Plain-text-to-Markdown and plain-text-to-JSON actions produce proposals for review. JSON output must validate before it can be applied. These workflows and inline completion use the existing provider layer.

### Markdown

The [Markdown syntax reference](MARKDOWN_REFERENCE.md) lists everything the preview renders. The Markdown commands are in the formatting bar below the tabs. Its **More Markdown Commands** menu holds the table, paste, list, and link commands; on iPhone the same set opens from the compact `Aa` control.

- **Preview:** the Markdown preview uses Apple's swift-markdown parser and renders GitHub Flavored Markdown, so nested lists, quotes, indented code, and list items with several paragraphs look like on GitHub. Ordered lists keep their start number in the preview and in exports. Footnotes, GitHub alerts such as Note and Warning, and YAML front matter render too.
- **Links:** headings get GitHub-style ids, so `#heading` links scroll the preview. Links to local Markdown files open in a tab, and `guide.md#setup` also scrolls to that heading. Links to archives, videos, and other non-text files show the file in the Finder on the Mac instead of opening it as a document.
- **Tasks:** check a task by clicking its box in the preview, or with `Shift+Cmd+X` in the editor.
- **Images:** paste or drop an image into a saved Markdown document to store it in an assets folder next to the document and insert its link. Photos from iPhone and iPad stay JPEG and upright. If the Mac sandbox blocks the folder, the app asks for access to it. Local images up to 10 MB, including HEIC, show in the preview.
- **Tables:** **Format Table** aligns a table's columns. **Table Rows and Columns** inserts or deletes the row or column at the caret. **Paste as Table** turns cells copied from a spreadsheet, or comma, semicolon, or tab separated text, into a Markdown table. On the Mac, and on iPad with a hardware keyboard, Tab and Shift-Tab move between cells.
- **Paste as Markdown** converts rich text from a web page, Notes, Pages, or Word into Markdown headings, emphasis, code, links, and lists. Pasting a URL over selected text creates a link.
- **Lists:** Return in a numbered list renumbers the items below, and **Renumber List** fixes the numbers of a list you edited.
- **Check Links** lists links and images whose local file or `#heading` doesn't exist, by line. Web links aren't fetched.
- **Status bar:** selecting text shows its word count and reading time.
- **Export:** export the preview as an HTML file on the Mac, iPhone, and iPad, or as a paginated or one-page PDF.
- **Outline:** the sidebar outline ignores `#` lines inside code blocks and front matter.
- **Quick Look:** Finder previews show code blocks, nested and task lists, quotes, tables, and front matter.
- **Project Preview:** cards for the project's Markdown and PDF files appear left of the editor by default; **Settings > Editor > Markdown Project Preview > Cards position** also offers left or right of the Markdown preview. Cards are grouped by folder, the project folder and its top-level folders get bold headings, and cards of files open in a tab are tinted with an Open in Tab badge. See [`Markdown-Project-Preview-Feature.md`](Markdown-Project-Preview-Feature.md).

### Preview, Platform, and Safety

- Contextual Markdown formatting provides inline actions, five heading levels, lists, quote/code tools, and structural insertion; iPhone presents the full set from a compact `Aa` control.
- Markdown preview body text follows the editor's resolved base font size and zoom. Ordered lists continue with the next number, and an explicit language selection stays a tab-level override.
- One opt-in toolbar control opens and closes Markdown, HTML, and SVG previews. PDF and PNG documents open native previews automatically from toolbar, macOS context-menu/Launch Services, paste/drop, and restored tabs; macOS plus regular-width iPad and visionOS use inline panes while iPhone uses a preview sheet.
- PDF text highlighting stores lightweight page geometry and selected text separately from the source PDF. Notes use the existing editor on the left and may reuse the existing Markdown preview beside the PDF; note preview is off by default and empty notes create no file or Save As dialog.
- Markdown previews provide 21 templates, including GitHub, plus Editor Background (the default), which uses the editor's background and colors, and support GitHub Flavored Markdown on macOS, iPhone, and iPad. Apple Vision Pro uses dedicated System Glass, Paper, Slate, and Ink reader surfaces.
- Markdown math uses bundled KaTeX: `$...$` or `\(...\)` inline, and `$$...$$` or `\[...\]` for display equations (including multiline blocks). Preview, copied HTML, and PDF export work offline without enabling document JavaScript. Code spans and fenced code blocks remain literal; unsupported TeX appears as an error in place.
- `.svg` files support XML editing, bracket help, and rendered SVG Preview on all platforms.
- Markdown and Swift source exports declare their content types correctly on iOS and iPadOS.
- Markdown-to-PDF export offers paginated and one-page output. Finder Quick Look previews supported Markdown and source files on macOS.
- Unsupported-file open/import safety guards, remote text-file limits, and session restore for previously opened project folder.

### Customization & Diagnostics

- Choose from 30 built-in editor palettes plus Custom colors, including Neon Glow, Plasma Storm, AMOLED Neon, Dracula, Monokai, GitHub Dark, Nord, Tokyo Night, Gruvbox, and Mocha. The canonical palette list lives in [ThemeSettings.swift](../Project/Sources/Neon%20Vision%20Editor/UI/ThemeSettings.swift).
- Grouped settings include theme and formatting controls, optional iCloud appearance sync, shortcut customization, and platform-specific preview presentation.
- Code Snapshot exports styled editor captures; AI Activity Log diagnostics remain available on macOS.

### Languages, Extensions, and Companions

- The app is localized in English, German, Simplified Chinese, Danish, French, Spanish, and Japanese.
- **Quick Look (macOS):** Finder previews supported Markdown and source files with highlighting.
- **Share Extension (iPhone, iPad, Mac):** shared text, URLs, and files are handed to Neon Vision Editor, which asks where to place them.
- **App Clip (iPhone):** a quick, temporary text editor for typing or pasting a note without installing the full app.
- **Neon Pulse (Apple Watch and widgets):** shows the iPhone editor's document status, unsaved changes, and conflicts, and captures quick notes on the watch that the iPhone app delivers into `Neon Inbox.md`. Complications and widgets refresh when that status changes.

## Platform availability

Neon Vision Editor shares its editor core across macOS, iPhone, iPad, and Apple Vision Pro. Platform-specific controls adapt to available space and input rather than exposing desktop-only workflows on touch devices. macOS also has two distribution profiles: the direct GitHub build adds the `nve` helper, the Python settings and project template, and Sparkle updates; the Mac App Store build updates through the App Store.

> **Platform boundary:** Git review is available on macOS when a local repository and Git installation are present. The sidebar Terminal and the run console are in both Mac builds and run inside the App Sandbox. Python project creation, the Python interpreter setting, and the bundled `nve` command-line helper are direct-macOS-only. None of these are exposed on iPhone, iPad, or Apple Vision Pro. SSH-hosted Remote Sessions remain opt-in and use macOS as the host.

**Availability key:** ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) full native workflow · ![Adaptive](https://img.shields.io/badge/Adaptive-0A84FF?style=flat-square) layout adapts to space and input · ![Compact](https://img.shields.io/badge/Compact-7C3AED?style=flat-square) touch-first presentation · ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) local desktop capability

### Shared across all platforms

- Native text editing, syntax highlighting, line wrap controls, bracket helper, and large-file safeguards.
- Opt-in Preview for Markdown, HTML, and SVG documents; PDF and PNG previews open automatically. An attached Markdown note uses the existing editor and its optional preview is off by default.
- Markdown formatting that wraps selections or inserts paired markers without one; heading, list, quote, code, link, image, and table actions are available from an adaptive control surface.
- Platform-optimized toolbar presets: macOS and iPadOS use compact labels, while iPhone keeps the toolbar icon-first. Standard, focused, developer, review, complete, and custom configurations are available from Settings where the platform supports them.
- iPhone and iPad support double-tap tab closing while preserving unsaved-change confirmation; iOS retains its transparent status-bar and navigation-surface composition.
- Optional Code Minimap for supported languages, with viewport navigation and a draggable marker where space permits.
- Close All Tabs confirmation, unsupported-file safety alerts, and grouped Settings cards.

### Platform-specific differences

| Capability | macOS | iPhone | iPad | Apple Vision Pro | Notes |
|---|---|---|---|---|---|
| Emmet 2 | Native editor | Native editor | Native editor | Native editor | Local abbreviation expansion in supported markup/stylesheet contexts; uses configured indentation. |
| HEX color picker | Gutter swatch and native picker | -- | -- | -- | CSS/HTML/XML/SVG/JSON/JSONC/JSON5; source edits preserve representable short and alpha formats. |
| Apple Pencil editing | -- | -- | Hover caret, drag selection, preference-aware undo | -- | Requires compatible iPad/Pencil hardware and enabled system preferences. |
| Saved AI chats | Sidebar | Compact presentation | Sidebar | Adaptive presentation | Explicit context; optional providers; credentials in Keychain. |
| JSON/XML structure folding | Gutter triangle, Editor menu | Chevron, text menu | Chevron, text menu, keyboard | Shares the iPad editor; not separately verified | Fold All / Unfold All use `Option+Shift+Cmd+Left/Right` with a hardware keyboard. |
| Line commands | Editor menu | Command palette, hardware keyboard | Command palette, hardware keyboard | Command palette, hardware keyboard | Toggle Comment, Duplicate Line, Delete Line, and Move Line have default shortcuts. |
| Markdown tables, paste, lists, Check Links | Formatting bar | `Aa` control | Formatting bar | Formatting bar | Tab and Shift-Tab move between table cells on the Mac and on iPad with a hardware keyboard. |
| Markdown HTML export | Yes | Yes | Yes | Not documented | Exports the rendered preview as an HTML file. |
| Bookmarks, Reopen Closed Tab, Expand Selection, column guide | Editor and File menus | -- | -- | -- | Mac-only editor tools since 2.4.3. |
| Side by Side editor | View menu, toolbar | Toolbar | Toolbar | Not documented | Two editable panes from tabs of one window. |
| Run console | Yes (direct and App Store builds) | -- | -- | -- | Runs installed interpreters in the App Sandbox. |
| Terminal | Yes (direct and App Store builds) | -- | -- | -- | Runs inside the App Sandbox since 2.4.1. |
| `nve` helper | Direct GitHub build only | -- | -- | -- | Not part of App Store builds. |
| Updates | Sparkle (direct build) or Mac App Store | App Store | App Store | App Store | The direct build checks a signed appcast. |
| Quick Open<br><sub>`Cmd+P`</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Keyboard and menu</sub> | ![Compact](https://img.shields.io/badge/Compact-7C3AED?style=flat-square)<br><sub>Hardware keyboard</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Keyboard and menu</sub> | ![Adaptive](https://img.shields.io/badge/Adaptive-0A84FF?style=flat-square)<br><sub>Hardware keyboard</sub> | Keyboard-first navigation remains available whenever a hardware keyboard is connected. |
| Project workspace | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Files/Search/Git/Terminal rail</sub> | ![Compact](https://img.shields.io/badge/Compact-7C3AED?style=flat-square)<br><sub>File workflow</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Files/Search workflow</sub> | ![Adaptive](https://img.shields.io/badge/Adaptive-0A84FF?style=flat-square)<br><sub>Spatial workspace</sub> | Git review and the Terminal are macOS-only. |
| Find in Files | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Sidebar</sub> | ![Compact](https://img.shields.io/badge/Compact-7C3AED?style=flat-square)<br><sub>Sheet</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Sidebar</sub> | ![Adaptive](https://img.shields.io/badge/Adaptive-0A84FF?style=flat-square)<br><sub>Panel</sub> | On Mac and iPad, results remain visible while opening a match. |
| Markdown formatting | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Collapsible toolbar below tabs</sub> | ![Compact](https://img.shields.io/badge/Compact-7C3AED?style=flat-square)<br><sub>`Aa` status-row menu</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Collapsible toolbar below tabs</sub> | ![Adaptive](https://img.shields.io/badge/Adaptive-0A84FF?style=flat-square)<br><sub>Collapsible toolbar below tabs</sub> | Direct Bold, Italic, Link, Quote, and Code actions; structural actions and five heading levels remain available in menus. |
| Toolbar and workspace presets | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Compact labels; standard, focused, developer, review, complete, custom</sub> | ![Compact](https://img.shields.io/badge/Compact-7C3AED?style=flat-square)<br><sub>Icon-first toolbar; compact preset controls</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Compact labels and preset controls</sub> | ![Adaptive](https://img.shields.io/badge/Adaptive-0A84FF?style=flat-square)<br><sub>Spatial toolbar presentation</sub> | Presets are configured from Settings; labels and available controls adapt to space and input. |
| Tab closing | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Close controls and confirmation</sub> | ![Compact](https://img.shields.io/badge/Compact-7C3AED?style=flat-square)<br><sub>Double-tap tab</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Double-tap tab</sub> | ![Adaptive](https://img.shields.io/badge/Adaptive-0A84FF?style=flat-square)<br><sub>Spatial tab controls</sub> | Unsaved-change confirmation remains active on every platform. |
| Status-bar and navigation surface | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>macOS window chrome</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Transparent iOS composition</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>iPadOS surface composition</sub> | ![Adaptive](https://img.shields.io/badge/Adaptive-0A84FF?style=flat-square)<br><sub>Spatial chrome</sub> | v1.2.1 restores the transparent iOS status-bar composition without changing the editor or preview layout. |
| Preview<br><sub>Markdown, HTML, SVG, PDF, PNG</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Inline split pane</sub> | ![Compact](https://img.shields.io/badge/Compact-7C3AED?style=flat-square)<br><sub>Full-screen sheet</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Inline pane in regular width</sub> | ![Adaptive](https://img.shields.io/badge/Adaptive-0A84FF?style=flat-square)<br><sub>Inline pane</sub> | Markdown/HTML/SVG remain opt-in; PDF/PNG open automatically. PDF notes reuse the existing editor and optional Markdown preview. |
| Preview appearance | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Templates and backgrounds</sub> | ![Compact](https://img.shields.io/badge/Compact-7C3AED?style=flat-square)<br><sub>Templates and compact controls</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Templates and backgrounds</sub> | ![Adaptive](https://img.shields.io/badge/Adaptive-0A84FF?style=flat-square)<br><sub>System Glass, Paper, Slate, or Ink</sub> | visionOS intentionally uses its own reader surfaces instead of the full Markdown template collection. |
| Font-size gesture | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Trackpad pinch</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Touch pinch</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Touch pinch</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Touch pinch</sub> | Gestures adjust editor font size from 10 to 28 pt and retain the regular font-size controls. |
| Code Minimap | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Opt-in</sub> | ![Compact](https://img.shields.io/badge/Compact-7C3AED?style=flat-square)<br><sub>Opt-in</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Opt-in</sub> | ![Adaptive](https://img.shields.io/badge/Adaptive-0A84FF?style=flat-square)<br><sub>Opt-in</sub> | Available for supported languages; it stays hidden for document types where a minimap is not useful. |
| Diff workflows | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Inline</sub> | ![Compact](https://img.shields.io/badge/Compact-7C3AED?style=flat-square)<br><sub>Sheet</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Inline</sub> | ![Adaptive](https://img.shields.io/badge/Adaptive-0A84FF?style=flat-square)<br><sub>Panel</sub> | Compact presentations avoid taking over narrow touch layouts. |
| Git review | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Local repository history, changes, and diffs</sub> | -- | -- | -- | Requires a local Git repository and an installed Git executable on macOS. |
| Python workflow and `nve` | ![macOS only](https://img.shields.io/badge/direct_macOS_only-6B7280?style=flat-square)<br><sub>Python project template, interpreter setting, and `nve` helper</sub> | -- | -- | -- | Available in the direct GitHub macOS build; omitted from the Mac App Store build and all mobile/spatial builds. |
| Remote sessions | ![macOS host](https://img.shields.io/badge/macOS_host-6B7280?style=flat-square)<br><sub>SSH owner and broker host</sub> | ![Adaptive](https://img.shields.io/badge/Adaptive-0A84FF?style=flat-square)<br><sub>Broker attach client</sub> | ![Adaptive](https://img.shields.io/badge/Adaptive-0A84FF?style=flat-square)<br><sub>Broker attach client</sub> | ![Adaptive](https://img.shields.io/badge/Adaptive-0A84FF?style=flat-square)<br><sub>Broker attach client</sub> | Remote access is opt-in; iPhone, iPad, and visionOS explicitly save through a Mac-hosted session. |
| Save and export | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>Native Save As and export</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>System exporter</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>System exporter</sub> | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square)<br><sub>System exporter</sub> | iPhone and iPad export Markdown and Swift with their declared content types. |

## Keyboard shortcuts

Most shortcuts use `Cmd` (`⌘`). iPhone, iPad, and Apple Vision Pro require an external hardware keyboard. The tables show defaults; the file, find, navigation, sidebar, line-wrap, Join Lines, and Format JSON shortcuts can be customized in **Settings > Shortcuts**.

**Availability key:** ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) assigned shortcut · ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) external keyboard required · ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) desktop command

### File and Editing

| Shortcut | Action | macOS | iPhone | iPad | Apple Vision Pro |
|---|---|---|---|---|---|
| `Cmd+N` | New Window | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | -- | -- | -- |
| `Cmd+T` | New Tab | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+O` | Open File | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+Shift+O` | Open Folder | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+S` | Save | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+Shift+S` | Save As | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+W` | Close Tab | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+X`, `Cmd+C`, `Cmd+V`, `Cmd+A` | Cut, Copy, Paste, Select All | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+Z`, `Cmd+Shift+Z` | Undo, Redo | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+B`, `Cmd+I`, `Cmd+K` | Bold, Italic, Link in Markdown | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | -- | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | -- |
| `Shift+Cmd+X` | Toggle Markdown Task | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+/` | Toggle Comment | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Option+Shift+Cmd+Down` | Duplicate Line | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Shift+Cmd+K` | Delete Line | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Option+Up`, `Option+Down` | Move Line Up, Move Line Down | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+J` | Join Lines | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Option+Cmd+J` | Format JSON | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |

### Navigation and View

| Shortcut | Action | macOS | iPhone | iPad | Apple Vision Pro |
|---|---|---|---|---|---|
| `Cmd+F`, `Cmd+G` | Find, Find Next | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+Shift+F` | Find in Files | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+P` | Quick Open | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+L` | Go to Line | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+Shift+J` | Go to Symbol | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+Option+S` | Toggle Sidebar | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+Option+P` | Toggle Project Sidebar | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+Shift+L` | Search Languages | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Option+Cmd+Left`, `Option+Cmd+Right` | Fold, Unfold (JSON/XML) | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Option+Shift+Cmd+Left`, `Option+Shift+Cmd+Right` | Fold All, Unfold All (JSON/XML) | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+Option+L` | Toggle Line Wrap | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |
| `Cmd+Option+M` | Toggle Code Minimap | ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) | -- | -- | -- |
| `Cmd+,`, `Cmd+?` | Settings, Toolbar Help | ![Full](https://img.shields.io/badge/Full-22C55E?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) | ![Keyboard](https://img.shields.io/badge/Keyboard-F59E0B?style=flat-square) |

### macOS-Only Tools

| Shortcut | Action | Availability |
|---|---|---|
| `Cmd+D` | Add Next Match | ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) |
| `Cmd+Shift+D` | Brain Dump Mode | ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) |
| `Cmd+Shift+V` | Toggle Vim Mode | ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) |
| `Cmd+Shift+G` | Suggest Code | ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) |
| `Cmd+Option+Shift+L` | AI Activity Log | ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) |
| `Cmd+Shift+U` | Inspect whitespace at caret | ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) |
| `Cmd+Shift+N` | Focus Mode | ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) |
| `Cmd+Shift+P` | Toggle Document Preview | ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) |
| `Option+Cmd+\` | Toggle Side by Side Editor | ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) |
| `Option+Cmd+A` | Open AI Chat | ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) |
| `Cmd+Shift+W` | Close Window | ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) |
| `Cmd+R` | Run Script | ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) |
| `Shift+Cmd+T` | Reopen Closed Tab | ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) |
| `Cmd+F2` | Toggle Bookmark | ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) |
| `F2`, `Shift+F2` | Next Bookmark, Previous Bookmark | ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) |
| `Control+Shift+Cmd+Right`, `Control+Shift+Cmd+Left` | Expand Selection, Shrink Selection | ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) |
| `Cmd+Shift+R` | Check Script Syntax | ![macOS only](https://img.shields.io/badge/macOS_only-6B7280?style=flat-square) |

Vim navigation is also available on iPad with a hardware keyboard after enabling Vim mode; arrow keys and the standard Vim movement keys work in Normal mode.

## Settings

Settings tabs differ by platform. On the Mac (`Cmd+,`):

- **General:** window behavior, startup and session restore, file handling, and optional iCloud Appearance & Theme Sync (under Window).
- **Editor:** font, line height, wrapping, indentation, completion, layout and status bar (including table of contents placement and size), and Markdown preview.
- **Toolbar** and **Templates:** toolbar presets and starter templates.
- **Themes:** the 30 built-in palettes and Custom colors.
- **AI**, **Remote**, and **Shortcuts:** providers and credentials, opt-in Remote Sessions, and customizable editor shortcuts.
- **Support:** the optional support tip, privacy policy, and (direct build) the Command Line Helper install command.
- **Python** and **Updates:** direct GitHub build only.

On iPhone and iPad, Settings has **General**, **Editor**, **Tools** (toolbar, templates, and AI settings), **Themes**, and **Support**. Apple Vision Pro groups the same options as General, Editor, Appearance, Support, AI, Remote, and Shortcuts.

## Privacy and security

- Privacy policy: [`PRIVACY.md`](../PRIVACY.md).
- API keys are stored in Keychain (`SecureTokenStore`), not `UserDefaults`.
- Network traffic uses HTTPS.
- No telemetry.
- External AI requests use the configured provider for enabled completion or explicit chat/document-transform actions, with the applicable context disclosures.
- Remote Sessions are opt-in and user-triggered; when enabled, broker payloads are encrypted and SSH-key bookmarks stay in Keychain.
- Security policy and reporting details: [`SECURITY.md`](../SECURITY.md).
- New repository commits are SSH-signed; older historical commits may still predate commit signing.
- Local SSH-signature verification uses a private allowed-signers file outside the repository.

## Troubleshooting

1. Markdown/PDF/PNG preview not visible: use the preview action for Markdown, or reopen the PDF/PNG; PDF/PNG previews should activate automatically when opened.
2. A PDF note is not visible: choose Notes in the PDF preview; the attached `<pdf-name>.pdf.notes.md` opens in the existing editor on the left. Enable the optional Markdown preview explicitly to render it beside the PDF.
3. Shortcut not working on iOS: connect a hardware keyboard for shortcut-based flows like `Cmd+P`.
4. Sidebar/layout feels cramped on iPad: switch orientation or close side panels before preview.
5. Settings feel off after updates: quit/relaunch app and verify current release version in Settings.
6. Remote connection refused on a local Mac target: enable **System Settings > General > Sharing > Remote Login**, then start the Remote session again.
7. Terminal missing on the Mac: update to 2.4.1 or later. Both Mac builds include the sidebar terminal from 2.4.1 (the run console from 2.3.1); open it from the Terminal tab of the project sidebar.
8. Run console says no interpreter was found: install the language's interpreter (for example `brew install python node ruby`) or the Xcode Command Line Tools for Swift, then run again. For Python, set the interpreter in **Settings > Python** (direct build) or add a `.venv` next to the file.
9. Relative paths in a script fail: the run console starts scripts in the folder of their file. Save an untitled document first; unsaved documents start in the app's own folder.
10. A pasted image is not saved next to a Markdown document on the Mac: allow access to the document's folder when the app asks. Save an untitled document first; images go into an assets folder next to the saved file.
11. Check Links reports no file problems: when the sandbox can't list the document's folder, the check skips local files and shows a note. Open that folder with **Open Folder** (`Cmd+Shift+O`) to give the app access, then check again.

## FAQ

- **Can I use it offline?**  
  Yes for core editing. Network is only used for explicit actions such as selected AI providers, update checks, GitHub release downloads, or opt-in Remote Sessions.
- **Do I need AI enabled to use the editor?**  
  No. Core editing, navigation, and preview features work without AI.
- **Where are tokens stored?**  
  In Keychain via `SecureTokenStore`, not in `UserDefaults`.
- **What is different in the Mac App Store version?**  
  Both Mac builds have the sidebar terminal (from 2.4.1) and the run console (from 2.3.1), and both run them inside the App Sandbox. The direct GitHub build adds the `nve` helper, the Python settings and project template, and Sparkle updates.
- **Does Neon Vision Editor sync my documents?**  
  No. iCloud Drive or a network folder moves the files; the app watches open tabs, refreshes clean ones, and asks before replacing edited ones. Nearby transfer sends one-off copies.

## Known limitations

- Vim mode is intentionally lightweight, not full Vim emulation.
- iPhone and iPad workflows still offer a smaller feature set than macOS.
- Structure folding covers JSON and XML-family files only.
- The terminal does not support full-screen (alternate-screen) programs.
- `nve --line` is accepted but does not move the cursor yet.
- Nearby transfer moves one text document up to 4 MB per transfer.

Open reports are tracked under the [`known-issue` label](https://github.com/h3pdesign/Neon-Vision-Editor/issues?q=is%3Aissue%20is%3Aopen%20label%3Aknown-issue).
