# Changelog

All notable changes to **Neon Vision Editor** are documented in this file.

The format follows *Keep a Changelog*. Versions use semantic versioning with prerelease tags.

## [Unreleased]

## [v2.7.0] - 2027-01-02

### Why Upgrade

- Trim Trailing Whitespace on save no longer removes the indentation of your lines.
- Find in Files can match whole words and regular expressions, and Replace is available on the Mac.
- Type 12:5 in Go to Line to reach a line and column, or add :12 to a file name in Quick Open.

### Highlights

- Replace in Find in Files keeps each file's text encoding and line endings, and $1 inserts a captured regex group.
- Files to include in Find in Files limits a search to patterns such as *.swift, and skips the other files.
- In Low Power Mode the editor updates the preview, minimap and word count less often while you type.
- Convert Indentation to Spaces or Tabs changes the selected lines or the whole document.
- On the Mac, the Git panel compares a changed file with its staged version or the last commit.
- The Mac's Find in Files has the Replace with field it was missing.
- Go to Line accepts a line and a column, such as 12:5.
- Quick Open accepts a place after the name, such as Editor.swift:12 or Editor.swift:12:5, and :12 for the current document.
- Files to include takes several patterns separated by commas, and !Tests leaves a folder out.
- The Battery preset updates the preview, minimap and word count less often. Settings > Editor > Use Battery in Low Power Mode turns the automatic switch off.
- Convert Indentation is in the Editor > Transform menu and in the command palette.

### Fixes

- Saving with Trim Trailing Whitespace on removes spaces and tabs only at the end of each line. It used to remove the indentation too.
- Replace in Find in Files skips a file it can't write back exactly, and a match whose line changed since the search.
- Replace in Find in Files changes the right text in files with accented letters, emoji or Windows line endings, and finds every match in a line.
- Opening a match from Find in Files on the Mac selects it in the file's own tab, also when the file wasn't open yet.
- Canceling a replace in Find in Files no longer leaves the Replace button blocked, and the result of a replace stays visible.
- Return in Find in Files searches again after you change the text or an option, instead of opening an old result.
- Replace and Replace All handle regular expressions that look at the text around a match, such as (?<=a)b.
- Comparisons show files with Windows line endings line by line, and files in other text encodings are no longer empty.
- The Git panel no longer compares changed files with an empty file, and handles renamed files and names with accented letters.
- The minimap no longer disappears for a moment with each typed character.
- Pinned and recent files on a disk that isn't connected return when you connect it, instead of being forgotten.

### Performance

- The minimap waits for a pause in typing before it is rebuilt, and draws only its visible lines while you scroll.
- Quick Open rules out files that can't match before ranking them, so typing stays fast in large projects.
- Find in Files skips plain text files that can't contain the text without decoding them.
- Pasting very long text checks only its start to recognize Markdown.
- Find in Files reads several files at a time, stops a search you replaced with a new one, and checks each folder's .gitignore rules once.
- Find in Files shortens very long lines in its results, as in minified files.
- Comparing large files with many changes no longer rescans the whole file for each line.

### Breaking changes

- None.

### Migration

- None.

### Improved

- iPhone in landscape uses its height better: tabs and toolbar share one row (Markdown preview, Undo, both sidebars, More, and the Aa formatting control), the gap above the tabs is gone, the project sidebar takes about a third of the width with a shorter header, and the status shows line and column until you tap it. Portrait, iPad and the unfolded iPhone Duo are unchanged.

### Maintenance

- Development version 2.6.2 (build 1245): iPhone landscape layout for the App Store resubmission of iOS 2.6.2.

## [v2.6.2] - 2026-12-22

### Why Upgrade

- On the Mac the sidebars stay with every new tab and file, and a new tab shows the project and its Markdown cards at once.
- The project sidebar no longer keeps the Mac busy while it sits idle.
- On iPhone in landscape each sidebar can be closed again, and you can switch between them.

### Highlights

- Opening a folder in the project sidebar also opens its subfolders, so two levels show at once.
- With Line Wrap on, Up and Down Arrow move to the next numbered line. Settings > Editor can change it back.
- Stacked Markdown cards start narrower, and the Mac editor's first line sits a little lower.
- Settings > Updates now controls the Mac updater: the automatic check and its interval take effect, and a new option downloads and installs updates automatically.
- The Mac editor scrolls as far per mouse wheel step as the Markdown preview.
- Pasting into a new, empty tab leaves the cursor and the view at the top of the pasted text.

### Fixes

- On the Mac, opening a new tab or a file no longer hides the sidebars. A file opened from the project sidebar or a Markdown card shows its tab with toolbar and sidebars at once, instead of a blank window while it loads.
- The Mac title bar, toolbar and tab row have the same background as the content below them, in the editor and in Settings, with Translucent Window on or off.
- Switching Appearance on the Mac from Dark straight to System no longer leaves windows dark.
- Undo on the Mac reverts a paste longer than a few hundred lines.
- The project sidebar no longer re-reads open folders in a loop, which kept the Mac at full load while idle.
- On iPhone in landscape, opening a sidebar closes the others, so each one can be closed and you can switch between them. In portrait the project sidebar no longer covers the editor.
- Inactive iPhone and iPad tabs are easier to tell apart from the selected tab.
- On iPhone Duo's outer display the toolbar sits beside the clock, and the tabs keep a gap to the top edge.
- The iPad project list keeps clear of the status pill.
- On the Mac, the tab row at the top of Settings is no longer see-through when the window is translucent.

### Breaking changes

- None.

### Migration

- None.

## [v2.6.0] - 2026-12-22

### Why Upgrade

- Tabs on iPhone and iPad look like the Mac's, and the iPad toolbar sits at the top in Liquid Glass.
- The Mac keeps earlier versions of each file you save, so you can compare or restore them.
- A path bar above the Mac editor shows the project folders, the file and the symbol at the caret.

### Highlights

- The Mac Services menu can open selected text from any app in a new tab, and open selected files and folders from Finder.
- Shortcuts, Spotlight and Siri can format JSON, and on the Mac open files or text in a new tab.
- Settings > Shortcuts on the Mac covers 13 more menu commands, and a Record button sets a shortcut by pressing it.
- Tools > Browse File History… compares an earlier version with the current text, restores it, or opens it in a new tab. The Mac keeps up to 50 versions of each file.
- Click a folder in the path bar to open its files, or the symbol to jump to another one. View > Show Path Bar turns it off.
- Window > Merge All Windows gathers every editor window into one window with tabs.
- On iPad the tab bar collapses while you scroll, and the toolbar is a Liquid Glass capsule beside the tabs until you expand it.
- Vibrant color intensity also brightens custom themes and syntax colors that you changed.
- An unfolded iPhone Duo uses the iPad layout.

### Fixes

- On iPhone Duo's outer display the toolbar sits in the right-hand column under the clock, and the tabs keep a gap to the top edge.
- On the Mac, an editor window with several tabs opens at the size you last gave it, so its toolbar no longer collapses into the overflow menu after a restart (#1328).
- On iPad with a hardware keyboard, the editor no longer leaves an empty band at the bottom of the window.
- iPad tabs and the New Tab button keep clear of the window controls.

### Breaking changes

- None.

### Migration

- The iPad toolbar now starts at the top. Settings > Toolbar > iPad Toolbar Position puts it back at the bottom.

## [v2.5.4] - 2026-12-19

### Why Upgrade

- Changing one color of a custom theme keeps its background and text colors.
- Double-click selects the whole word on the Mac, and the text stays in place while you type and delete.
- Files with one very long line open on iPhone and iPad without crashing the app.

### Highlights

- Theme settings have a Color Intensity option: Dimmed is the familiar look, Vibrant shows colors at full strength.
- The Mac editor has the Apple spell checker in Edit > Spelling and Grammar.
- The system font picker on iPhone and iPad can offer fonts that you installed with other apps.

### Fixes

- Changing one color of a custom theme no longer turns the background and text into dark mode colors. Each color you pick is saved on its own.
- Colors you pick yourself appear as picked in the editor, and the color settings show the colors the editor really uses.
- Double-clicking a word in the Mac editor selects the whole word, also when the pointer moves a little or sits near the edge of the line. Dragging after a double click extends the selection word by word (#1312).
- The text in the Mac editor stays in place while you type or delete, also in files with long wrapped lines (#1310).
- Opening a file with one very long line no longer crashes the app on iPhone and iPad.
- Saving a copy of a theme keeps all of its colors.
- On iPhone and iPad, the system font picker can offer fonts that you installed with other apps, and the app asks for the chosen font again after a restart (#1315).
- Check Document Now is in the same menu (Command-;), and Show Spelling and Grammar opens the panel (Shift-Command-;) (#1309).

### Breaking changes

- None.

### Migration

- A custom theme that already turned dark gets its colors back with Reset to Defaults in the theme settings.

## [v2.5.3] - 2026-12-18

### Why Upgrade

- Project cards no longer slow the app down while they prepare previews for a large project, for example at launch.
- The editor stays responsive while project cards load, even in a project with over 1,500 Markdown files.
- The project card grid fills in without redrawing the editor window every few moments.

### Highlights

- Project cards are sorted and grouped into folder sections in the background, not on the main thread.
- While a large project loads, card list updates come further apart the longer preparation takes, up to 2 seconds.
- The first project cards still appear right away, and the full list shows as soon as preparation finishes.

### Fixes

- Preparing project card previews no longer re-sorts the whole card list on the main thread and re-renders the editor window every 150 ms.

### Breaking changes

- None.

### Migration

- None.

### Maintenance

- Development version 2.5.3 (build 1225): project card preparation sorts and groups cards in the background and spaces out list updates (up to every 2 seconds), so a project with over 1,500 Markdown files no longer stalls the window at launch.

## [v2.5.2] - 2026-12-18

### Why Upgrade

- On the Mac, Editor > Transform has Convert to Uppercase and Convert to Lowercase, for the selection or the caret line.
- On the Mac, the end of a document stays reachable after pasting text that wraps over several lines.
- On the Mac, dictation and input-method text appear at the insertion point, not a line higher behind the text above.

### Highlights

- On the Mac, MeierScript and run-console scripts in the GitHub build can write to /tmp again.
- On the Mac, a Markdown Formatting menu in the window toolbar holds the formatting commands for Markdown documents.
- On the Mac, the floating Markdown formatting bar is off by default; turn it on from the toolbar menu or in Settings.
- In the App Store build, scripts still write only to the script's folder or another folder opened in the editor; its sandbox doesn't allow `/tmp`.

### Fixes

- On the Mac, the scroll area grows to every wrapped row instead of stopping a few lines short of the document end (#1269).
- On the Mac, composed dictation and input-method text are drawn on the caret line over the editor background, so the text after the insertion point no longer shows through (#1268).
- On the Mac, the floating Markdown formatting bar keeps its full width after expanding instead of showing only Bold and Italic, and the collapsed bar sits at the editor's trailing edge again.
- On iPad, the app no longer crashes at launch, as the first 2.5.1 build (1219) did.

### Breaking changes

- None.

### Migration

- None.

### Maintenance

- Development version 2.5.2 (build 1223): Mac scroll extent reaches the last wrapped row after pastes (#1269), dictation text drawn on the caret line (#1268), Uppercase and Lowercase in the Transform menu (#1267).
- Development version 2.5.1 (build 1222): the GitHub build's sandbox allows reading and writing `/private/tmp`, so MeierScript and run-console scripts can use `/tmp`.
- Development version 2.5.1 (build 1221): Markdown Formatting menu in the Mac window toolbar, floating bar opt-in, and it resizes when it expands or collapses.
- Development version 2.5.1 (build 1220): fixes a launch crash on iPad from 2.5.1 (build 1219), where the Markdown formatting bar's new menu made the main window's view type too deep for the device stack.

## [v2.5.1] - 2026-12-17

### Why Upgrade

- The Markdown preview uses Apple's swift-markdown parser, so nested lists, quotes and code render like on GitHub.
- The Markdown preview renders footnotes, GitHub alerts such as Note and Warning, and YAML front matter.
- Links in the Markdown preview work: #heading links scroll, and links to local Markdown files open in a tab.
- Check a task by clicking its box in the Markdown preview, or with Shift-Command-X in the editor.
- Paste or drop an image into a saved Markdown document to store it in an assets folder and insert its link.
- Markdown > Format Table aligns a table's columns, and on the Mac, Tab and Shift-Tab move between its cells.

### Highlights

- Export the Markdown preview as an HTML file, on the Mac and on iPhone and iPad.
- Pasting a URL over selected text in Markdown creates a link.
- Selecting text in a Markdown document shows its word count and reading time in the status bar.
- Quick Look for Markdown shows code blocks, nested and task lists, quotes, tables and front matter instead of plain paragraphs.
- Headings in the Markdown preview get GitHub-style ids, so links to them match GitHub.
- Project Preview cards appear left of the editor by default. A Cards position you picked before is kept, and Settings > Editor > Markdown Project Preview > Cards position still offers left of the editor, left of the Markdown preview and right of the Markdown preview.
- Project Preview cards of files that are open in a tab are tinted and show an Open in Tab badge, for Markdown and PDF cards alike.
- Project Preview shows the project folder and its top-level folders in a larger, bold heading, with a divider and extra space before each one.
- On iPad with a hardware keyboard, Tab and Shift-Tab move between Markdown table cells too.
- On the Mac, when the sandbox blocks saving a pasted image next to its document, the app asks for access to that folder instead of only showing an error.
- Markdown > Table Rows and Columns inserts or deletes the row or column at the caret and re-aligns the table.
- Markdown > Paste as Table turns cells copied from a spreadsheet, or comma, semicolon or tab separated text, into a Markdown table.
- Markdown > Paste as Markdown converts rich text from a web page, Notes, Pages or Word into Markdown headings, emphasis, code, links and lists.
- Return in a numbered list renumbers the items below, and Markdown > Renumber List fixes the numbers of a list you edited.
- Markdown > Check Links lists links and images whose local file or #heading doesn't exist, by line. Web links aren't fetched.
- The Markdown formatting bar has a More Markdown Commands menu with the table, paste, list and link commands.
- On the Mac, the AI suggestion bubble goes after the text of its own line when there is room, or to a neighboring line whose text ends before it, so it covers less of your document.

### Fixes

- The Markdown preview no longer flattens indented lines, so nested lists, indented code, nested quotes and list items with several paragraphs keep their structure.
- Ordered lists keep their start number in the Markdown preview and in exports.
- The Markdown outline in the sidebar no longer lists `#` lines inside code blocks or front matter as headings.
- Photos pasted on iPhone and iPad stay JPEG and upright, instead of turning into large PNG files that could be saved sideways.
- On iPad with several windows, a pasted image goes only into the document you pasted into.
- Local images up to 10 MB, and HEIC images, show in the Markdown preview, and documents with many images no longer reload them on every change.
- Pasting or dropping large images no longer pauses the editor while they are saved.
- Preview links to archives, videos and other non-text files no longer open them as a document; on the Mac they show the file in the Finder.
- A preview link such as `guide.md#setup` opens the document and scrolls its preview to that heading.
- Footnotes whose names differ only in case, such as `[^Note]` and `[^note]`, each link to their own text.
- Task checkboxes inside footnotes no longer toggle a task elsewhere in the document.
- Image names with brackets no longer break the inserted image link.
- With several Mac windows, a Markdown formatting shortcut applies only to the window you typed in.
- On iPhone and iPad, moving the caret next to a bracket no longer lays out and redraws the whole document to highlight its match, which kept long documents from scrolling smoothly.
- The live Markdown preview loads local images by reference instead of embedding them, so typing in a document with large images stays fast.

### Breaking changes

- None.

### Migration

- None.

### Maintenance

- Development version 2.5.0 (build 1215): adds the swift-markdown 0.9.0 package.
- Development version 2.5.0 (build 1216): Project Preview marks cards of open tabs.
- Development version 2.5.0 (build 1217): the Welcome Tour shows the 2.5.0 release page, for the early iOS App Store release.
- Development version 2.5.1 (build 1218): 2.5.0 went to the App Store for iPhone and iPad only; GitHub, Mac and Apple Vision Pro get these changes as 2.5.1, with fixes from a review of the new Markdown features.
- The `-Werror NoUseUnstructuredThrowingTask` check moved from the CI command lines into the project's Debug settings, so it no longer reaches Swift package targets (it conflicts with their `-suppress-warnings`).

## [v2.4.3] - 2026-12-15

### Why Upgrade

- On the Mac, File > Reopen Closed Tab (Shift-Command-T) brings back the files you closed, most recent first.
- On the Mac, Editor > Bookmarks marks lines with Command-F2, and F2 and Shift-F2 jump between them.
- On the Mac, Expand Selection (Control-Shift-Command-Right Arrow) grows a selection from word to brackets, line and document.
- On the Mac, a column guide at 80, 100 or 120 characters shows where long lines begin (Settings > Editor).
- Unsaved tabs show their first line of text as the title, so scratch tabs for SQL, scripts and notes are easy to tell apart.
- Rename an unsaved tab without saving a file, with File > Rename Tab… on the Mac or the tab's menu on iPhone and iPad.
- On the Mac, a selection over several lines is highlighted as one continuous block, blank lines included.

### Highlights

- Custom tab names are restored with their unsaved documents when the app reopens your session.
- New untitled documents get distinct numbers, such as Untitled 1 and Untitled 2, instead of all being called Untitled 1.
- Shrink Selection (Control-Shift-Command-Left Arrow) steps back through the selections that Expand Selection made.
- Bookmarks move with their lines while you type, and Clear Bookmarks removes them all.
- Project Previews group their cards by folder: files in the project folder come first, then each subfolder under its path relative to the project.
- Project Preview cards can be placed left of the editor, as a new Cards position next to left and right of the Markdown preview.

### Fixes

- On the Mac, Command-Down Arrow reaches the end of long Markdown documents every time (#1228).
- On the Mac, blank lines and line ends inside a selection are highlighted too, so the selection no longer looks broken (#1230).
- Unsaved tabs keep a name you give them while you edit their first line, and renaming never creates a file or opens a Save dialog (#1232).
- File > Rename did nothing. It is now File > Rename Tab… and works for unsaved tabs.
- After a Project Preview card opens its file in a new tab, the card list scrolls back to that card.

### Breaking changes

- None.

### Migration

- None.

### Maintenance

- Development version 2.4.3 (build 1212).

## [v2.4.2] - 2026-12-13

### Why Upgrade

- Syntax colors stay readable in every theme, in light and dark appearance.
- Code inside Markdown fenced blocks is highlighted as code, not as headings and lists.
- Save errors, the menu bar status and counts appear in your language, and VoiceOver names the toolbar buttons.

### Highlights

- Hard-to-read theme colors, such as Neon Glow's blue strings, now meet the WCAG AA contrast ratio. Colors you picked are kept.
- In Markdown, list items color only their bullet, and plain prose is no longer colored like front matter.

### Fixes

- On the Mac, the minimap's viewport marker follows the editor when you resize the window or move it to another display.
- In Markdown, lines between ``` or ~~~ fences keep code colors on Mac, iPhone and iPad.
- On iPhone, iPad and Apple Vision Pro, Choose and Reorder Icons is available in every toolbar preset. It switches to Custom, starting from the icons the current preset shows.
- VoiceOver reads the Project Sidebar, Clear Editor, Insert Template, Welcome Tour and More Actions toolbar buttons by name on iPhone and iPad.
- The Couldn't Save Document alert, its messages and its buttons, the Mac menu bar document status, Find in Files hit counts, PDF page counts in Project Previews, and the Terminal output and color well labels are translated.
- The diff and folder compare views say "1 change" instead of "1 changes".
- A custom property color in a theme is used for properties instead of the string color.

### Breaking changes

- None.

### Migration

- None.

### Maintenance

- Development version 2.4.2 (build 1208).

## [v2.4.1] - 2026-12-11

### Why Upgrade

- Pasting text copied from Terminal always inserts it, and the editor keeps accepting typing.
- The Mac App Store version now includes the sidebar terminal, running inside the app sandbox.
- The run console shows a script's output while it runs, and Stop also ends processes the script started.

### Highlights

- On the Mac, the sidebar terminal recalls earlier commands with Up and Down Arrow.
- Sending a command after the shell exited starts a new shell, with no Restart needed.

### Added

- On the Mac, the sidebar terminal recalls earlier commands with Up and Down Arrow in the command field.
- The run console shows a script's output while it runs, instead of only after it ends.
- The Mac App Store build now includes the sidebar terminal. Like the run console, it runs inside the App Sandbox: it reaches only folders you opened, its home folder is the app container, and it says so below the command field.

### Fixes

- On the Mac, Return in an empty terminal command field sends a blank line, so prompts waiting for Return can be answered.
- On the Mac, pasting a path copied from Terminal inserts the text instead of trying to open it. Copied files from Finder still open as documents.
- Stop in the run console now also ends processes the script started, such as a background `sleep` or a server, instead of leaving them running.
- On the Mac, the sidebar terminal measures its width from the output font, so command output wraps at the panel edge instead of several columns early.
- Stopping a script in the run console keeps the output it printed and shows Stopped. Command-Period stops it too.
- On the Mac, the sidebar terminal no longer needs Restart after the shell exits: sending a command starts a new shell.
- On the Mac, the sidebar terminal shows underlined and reverse-video text, such as zsh's end-of-line marker.
- On the Mac, the sidebar terminal prepares its shell environment before starting the shell, so a busy app can't stall the new shell.
- The German name of the Sidebar Terminal menu item is now "Seitenleisten-Terminal".

### Breaking changes

- None.

### Migration

- None.

### Maintenance

- Development version 2.4.1 (build 1206).

## [v2.4.0] - 2026-12-09

### Why Upgrade

- Markdown project cards show titles and excerpts before loading thumbnails.
- Markdown previews use Editor Background until you choose another template.
- Failed local saves offer a retry and recovery options while keeping the original document open.

### Highlights

- On the Mac, the toolbar has the Editor menu, and the menu bar shows when a document needs attention.
- Reveal Current File in Project opens the Files sidebar and scrolls to the selected document.

### Changed

- Markdown previews use Editor Background by default on Mac, iPhone, and iPad when no theme has been selected.
- The Welcome Tour includes Markdown preview appearance settings.
- On the Mac, Reveal Current File in Project opens the Files sidebar and scrolls to the selected document.
- Failed local saves offer a retry. On Mac you can save a separate copy, and on mobile you can open a recovery copy when one exists.
- The Mac menu bar distinguishes unsaved changes and conflicts from save failures, and shows the save error in the menu.
- Project Previews show Markdown titles and excerpts before loading artwork for visible cards.
- Large Project Previews scan Markdown faster and reuse card text for unchanged files during automatic refreshes.

### Fixes

- Opening a project file centers its row in the Project sidebar when there is room.
- On the Mac, the Layout and Files pickers in Project Previews get their own row so their selected values stay readable.
- On the Mac, Dictation and other text input methods keep interim text anchored at the original insertion point or selection.

### Breaking changes

- None.

### Migration

- Existing Markdown preview selections are preserved.

### Maintenance

- Development version 2.4.0 (build 1201).

## [v2.3.5] - 2026-12-08

### Why Upgrade

- See which project file is active as you switch between editor tabs.
- Jump straight to an open file inside deeply nested project folders.
- Keep the active file visible even when the sidebar's current filter would hide it.

### Highlights

- Opening a file in a project brings its row into view and marks it as selected in the Project sidebar.

### Fixes

- The active file remains visible when it does not match the current sidebar filter.

### Breaking changes

- None.

### Migration

- No migration required.

## [v2.3.4] - 2026-12-07

### Why Upgrade

- Typing after a search keeps the caret in place while match highlights update.
- Move selected lines without losing the selection at the end of a file.
- Choose an editor theme during the first-run welcome tour.

### Highlights

- Search results refresh as you edit without jumping to another match.
- The first-run theme chooser previews editor colors before you start editing.

### Fixes

- Moving selected lines preserves selection bounds at EOF, complete LF/CRLF endings, and Unicode text.
- Refreshing search results after an edit updates highlights and replacement targets without moving the caret or scrolling to a match. Explicit Next and Previous commands still navigate matches.

### Breaking changes

- None.

### Migration

- No migration required. Existing documents and preferences are preserved.

### Maintenance

- Development version 2.3.4 (build 1194).
- The localization audit covers both optional and standard welcome-tour pages.

## [v2.3.2] - 2026-12-06

### Why Upgrade

- On the Mac, a new tab accepts typing and pasting without a click in the editor first.
- Pasting paragraphs with commas keeps them in the text editor.
- Pasting copied files opens them in the window where you pasted them.

### Highlights

- CSV detection recognizes quoted cells with commas and rows with Windows line endings.

### Fixes

- Focus returns to the editor when an unfocused native tab becomes active. An already focused field keeps focus.
- Clipboard file and text actions stay in the window where they started.
- Automatic CSV detection distinguishes ordinary comma-separated prose from tabular rows and recognizes common quoted fields and Windows line endings.

### Breaking changes

- None.

### Migration

- No migration required.

### Maintenance

- Development version 2.3.2 (build 1192).

## [v2.3.1] - 2026-12-06

### Why Upgrade

- The Mac App Store version now has the run console, so Cmd+R runs your scripts with interpreters installed on the Mac.
- A new Editor Background theme lets the Markdown preview use the same background and colors as your editor.
- On the Mac, Home and End move to the start and end of the line, and Shift-Home and Shift-End extend the selection.

### Highlights

- Reverse Lines, Remove Duplicate Lines and Remove Blank Lines change the whole document when nothing is selected.
- OpenCode Go completions work again, and AI Chat shows the provider's error message when a request fails.
- Sort Lines keeps Windows (CRLF) line endings when it sorts a whole document.

### Added

- The Mac App Store version now has the run console. `Cmd+R` runs the current MeierScript, Python, JavaScript, Ruby, Perl, PHP, Lua, R, shell, PowerShell or Swift document with an interpreter installed on the Mac, inside the App Sandbox. Nothing is bundled or downloaded. The terminal in the project sidebar stays in the GitHub version only.
- A new Editor Background theme for the Markdown preview on Mac, iPhone and iPad. It has no background of its own, so the preview shows the same window background as the editor, including translucency, and uses the text and syntax colors of your editor theme. PDF export still prints on white.

### Fixes

- Reverse Lines, Remove Duplicate Lines and Remove Blank Lines in the Editor > Transform menu now change the whole document when nothing is selected, as in the command palette, and the change can be undone. Before, they did nothing without a selection. Selecting the whole document with Cmd+A also works in long files.
- Remove Duplicate Lines keeps blank lines, so paragraphs in Markdown and other text stay separated.
- OpenCode Go completions work again. The app now sends the session header that OpenCode Go requires and uses `deepseek-v4.1-flash` as the default model, because `deepseek-v4-flash` is no longer offered. A saved `deepseek-v4-flash` setting switches to the new default. When an OpenAI-compatible provider rejects a request, AI Chat shows the provider's error message instead of "returned no response" (#1146).
- On the Mac, Home and End move to the start and end of the line, and Shift-Home and Shift-End extend the selection. Before, the keys did nothing in the editor. Key binding files that map Home and End to the paragraph or left/right line-end commands work too.
- Sort Lines and Sort and Deduplicate Lines keep Windows (CRLF) and classic Mac (CR) line endings when they sort a whole document. Before, a CRLF file gained a blank line after every line and CR files were converted to LF.
- The OpenCode Go provider name is no longer translated in the Danish, French and Spanish settings.

### Breaking changes

- None.

### Migration

- No migration required. Existing documents, sessions, and preferences are preserved.

### Maintenance

- Development version 2.3.1 (build 1190).

## [v2.3.0] - 2026-12-03

### Why Upgrade

- A new Transform menu converts text to Title Case, camelCase, snake_case or kebab-case and encodes or decodes Base64 and URLs.
- On the Mac, the Toggle Sidebar button in the toolbar opens the table of contents while the sidebar is hidden.
- On the Mac, an AI suggestion in the middle of a line shows in a bubble below it instead of covering your text.

### Highlights

- Reverse Lines, Remove Duplicate Lines and Remove Blank Lines clean up the selected lines or the whole document.
- On the Mac, HEX colors in JSON, JSONC and JSON5 files show clickable color swatches in the gutter.
- A large file changed by another app reloads even while the Mac is busy.

### Added

- A Transform submenu in the Mac Editor menu and new command palette commands convert the selection to Title Case, camelCase, snake_case or kebab-case. Without a selection, the case styles change the word at the caret.
- Base64 Encode and Decode and URL Encode and Decode work on the selection or the current line. Text that is not valid Base64 stays unchanged.
- Reverse Lines, Remove Duplicate Lines and Remove Blank Lines work on the selected lines, or on the whole document from the command palette when nothing is selected. Remove Duplicate Lines keeps the first occurrence of each line in its place.
- On the Mac, the Toggle Sidebar toolbar button has a menu with the table of contents, so you can jump to a heading while the sidebar is hidden ([#1117](https://github.com/h3pdesign/Neon-Vision-Editor/issues/1117)).
- On the Mac, HEX colors in JSON, JSONC and JSON5 files show clickable gutter swatches that open the native color picker, as in CSS, HTML, XML and SVG ([#1118](https://github.com/h3pdesign/Neon-Vision-Editor/issues/1118)).

### Fixes

- Check MeierScript Syntax accepts a shebang such as `#!/usr/bin/env meierscript` on the first line. Before, it reported the `#` as an error.
- A file without the `.meierscript` extension opens as MeierScript when its first line is a MeierScript shebang.
- A language chosen in the Language menu stays when the file is reloaded after a change on disk. Before, a MeierScript file without the extension could fall back to Plain Text.
- Switching back to the app no longer reports "File changed on disk" for a document with unsaved edits when another app only rewrote the file with the same content.
- Duplicate Line, Delete Line, Move Line Up or Down and Sort Lines keep Windows (CRLF) line endings on the last line of a file that does not end with a line break. Before, they could leave a bare line feed or a stray carriage return.
- Toggle Comment works in ExpressionEngine templates with `{!-- --}` and in COBOL with `*>`.
- The minimap shows comments and to-do, FIXME and MARK markers in PHP, Vim, Perl, R, fish, Dockerfiles, Makefiles, nginx, `.env`, GraphQL, HCL, Lua, Ada, INI, TeX, COBOL and ExpressionEngine files. Before, it only knew the comment syntax of a few languages.
- A large file changed by another app reloads even while the Mac is busy. Before, repeated file notifications could keep cancelling the reload, so the editor kept showing the old text.
- On the Mac, an AI suggestion in the middle of a line appears in a small bubble below the line, so it no longer covers the text after the caret ([#1116](https://github.com/h3pdesign/Neon-Vision-Editor/issues/1116)). At the end of a line it still appears inline.

### Breaking changes

- None.

### Migration

- No migration required. Existing documents, sessions, and preferences are preserved.

### Maintenance

- Development version 2.3.0 (build 1183).

## [v2.2.7] - 2026-11-24

### Why Upgrade

- Line commands such as Join Lines, Delete Line, Toggle Comment and Sort Lines change only the lines you selected. Before, they could rewrite the whole document.
- The Copy button on Markdown preview code blocks works, and single quotes in those code blocks show correctly.
- On the Mac, closing restored tabs no longer quits the app, and folders you expanded in the project sidebar stay expanded when you open a file.

### Highlights

- Toggle Comment (⌘/), Duplicate Line (⌥⇧⌘↓) and Delete Line (⇧⌘K) in the Mac Editor menu and on the iPad keyboard.
- The table of contents sidebar can sit on the right of the editor on the Mac, and its text size can be changed.

### Added

- On the Mac, Settings > Layout & Status Bar can place the table of contents sidebar on the right of the editor ([#1087](https://github.com/h3pdesign/Neon-Vision-Editor/issues/1087)).
- Settings > Layout can make the table of contents text smaller or larger, separately from the project navigator, so more of long headings fits ([#1086](https://github.com/h3pdesign/Neon-Vision-Editor/issues/1086)).
- Toggle Comment is in the Mac Editor menu and on the iPad keyboard with ⌘/. It uses the comment syntax of the document's language, such as `#` in Python or `<!-- -->` in HTML.
- Duplicate Line (⌥⇧⌘↓) and Delete Line (⇧⌘K) are in the Mac Editor menu and on the iPad keyboard. They work on the current line or every selected line.
- More files open with the right syntax highlighting: SCSS and Less, `.cxx` and `.hxx`, JSON Lines and GeoJSON, Xcode storyboards, XIBs and entitlements, and Gemfile, Podfile, Brewfile, Fastfile, Containerfile, Pipfile, `.zshenv` and `.editorconfig`.

### Fixes

- The Copy button on a code block in the Markdown preview copies the code to the clipboard. Before, it did nothing ([#1081](https://github.com/h3pdesign/Neon-Vision-Editor/issues/1081)).
- A single quote in a Markdown preview code block shows as `'`, not `&#39;` ([#1082](https://github.com/h3pdesign/Neon-Vision-Editor/issues/1082)).
- On the Mac, closing restored tabs one after another no longer quits the app, and closing the last window keeps its documents from reopening at the next launch ([#1085](https://github.com/h3pdesign/Neon-Vision-Editor/issues/1085)).
- On the Mac, folders you expanded in the project sidebar stay expanded when you open a file from it. Before, the file opened in a new tab whose sidebar showed every folder collapsed except the one holding the file.
- Join Lines joins the selected lines, or the current line with the next one. Before, it joined the whole document into one line and dropped blank lines.
- Duplicate Line, Delete Line, Toggle Comment, Convert to Uppercase or Lowercase and Sort Lines in the command palette change only the selected lines or the current line. Before, they changed the whole document.
- Trim Trailing Whitespace keeps indentation and Windows line endings. Before, it also removed spaces at the start of each line.
- The minimap marks only comments as section markers. Before, code lines such as `let sectionCount = 3` or a string containing a marker word such as FIXME showed up as section markers. Trailing comments such as `value = 1 // FIXME: check` still count.
- The minimap ignores comment markers inside strings, so a URL such as `"https://example.com/FIXME:"` or a Python string `'# FIXME:'` no longer shows up as a section marker.

### Breaking changes

- None.

### Migration

- No migration required. Existing documents, sessions, and preferences are preserved. On the Mac, the project sidebar starts with its folders collapsed once after the update.

### Maintenance

- Development version 2.2.7 (build 1173).
- develop now includes the v2.2.6 release commit from main, so the next release branch merges cleanly.

## [v2.2.6] - 2026-11-19

### Why Upgrade

- On the Mac, the app no longer quits when a narrow window moves toolbar buttons into the overflow menu.
- On iPhone and iPad, Choose… next to the editor font opens the system font picker, with previews and search.
- On iPhone and iPad, any face of an installed font, such as a bold or a light weight, can be the editor font.

### Highlights

- On iPhone and iPad, the system font picker opens on the editor font you use now.

### Added

- On iPhone and iPad, Settings > Editor > Font has a Choose… button that opens the system font picker, with fonts grouped by family, a preview of each and search. Pick any face, such as a bold or a Retina weight, and the editor uses it.

### Fixes

- On the Mac, the app no longer quits when you make a window narrow enough that toolbar buttons move into the overflow menu. This happened on macOS 26 when resizing a window ([#1055](https://github.com/h3pdesign/Neon-Vision-Editor/issues/1055)).
- On the Mac, MeierScript completion offers your own functions and their parameters, even when declared far above the caret. Before, only functions within about 1,200 characters above the caret were found.

### Breaking changes

- None.

### Migration

- No migration required. Existing documents, sessions, and preferences are preserved.

### Maintenance

- Development version 2.2.6 (build 1166).
- Release preparation now updates the README roadmap's Now entry, which still described v1.4.0.

## [v2.2.5] - 2026-11-18

### Why Upgrade

- On iPhone and iPad, JSON objects and arrays and XML elements can be folded with a tap next to the line number.
- Compare and the Git panel can ignore whitespace, so changes in indentation or spacing alone stay hidden.
- On macOS 14 Sonoma, the app opens again instead of crashing at launch.

### Highlights

- On iPhone and iPad, placing the cursor no longer scrolls the text under your finger.
- With VoiceOver on iPhone and iPad, Fold, Unfold, Fold All and Unfold All are in the Actions rotor.
- On an iPad keyboard, Fold All (⌥⇧⌘←) and Unfold All (⌥⇧⌘→) work as on the Mac.

### Added

- On iPhone and iPad, JSON and XML files can fold their structure: tap the chevron next to a line number to fold or unfold a block, or tap the ⋯ marker after a folded line to open it. Fold, Fold All and Unfold All are in the text menu, and on an iPad keyboard Fold (⌥⌘←), Unfold (⌥⌘→), Fold All (⌥⇧⌘←) and Unfold All (⌥⇧⌘→) work as on the Mac. With VoiceOver, the same commands are in the Actions rotor. Folding only hides lines: saving, copying across a fold and undo keep the whole document, and Find or Go to Line open the fold they land in.
- Compare can ignore whitespace: turn on Ignore Whitespace in the compare panel, and lines that differ only in indentation or spacing count as unchanged. JSON exported by two tools with different indentation now highlights only the values that changed. The setting is remembered and works for Compare with Tab, Compare with Disk and the Git panel's change and commit diffs on Mac, iPhone and iPad.

### Fixes

- On the Mac, the integrated terminal starts without a stray `%` line and without a wrapped banner: zsh now gets the panel's real width, and the banner is a short "zsh in <folder>" line with the home folder shown as `~`. iCloud Drive folders show by name instead of their Mobile Documents path.
- On iPhone and iPad, tapping or dragging to place the cursor no longer scrolls the text under your finger, so a second tap on the same line lands where you aim instead of jumping elsewhere ([#1036](https://github.com/h3pdesign/Neon-Vision-Editor/issues/1036), [#770](https://github.com/h3pdesign/Neon-Vision-Editor/issues/770)).
- On macOS 14 Sonoma, the app no longer crashes as soon as it opens ([#1042](https://github.com/h3pdesign/Neon-Vision-Editor/issues/1042)).
- MeierScript completion finds functions declared after a comment in a file with CR-only (classic Mac) line breaks, after a string line ending in a backslash, and after an escaped quote inside a `"""` string, so their calls complete with the right parameters.

### Breaking changes

- None.

### Migration

- No migration required. Existing documents, sessions, and preferences are preserved.

### Maintenance

- Development version 2.2.5 (build 1162).

## [v2.2.4] - 2026-11-14

### Why Upgrade

- On the Mac, JSON objects and arrays and XML elements can be folded, so large files read as an outline.
- Large files stay responsive while you edit and scroll after the first change.
- Find and Go to Line open the folds they land in, and copying across a fold includes the hidden lines.

### Highlights

- In the Mac version from GitHub, the run console shows the folder a script starts in.
- On the Mac, Fold All and Unfold All work from the Editor menu, and a folded block opens with a click on its ⋯ marker.
- On the Mac, JSON5 files with single-quoted strings and XML tags that span several lines fold correctly.

### Added

- On the Mac, JSON and XML files can fold their structure: click the triangle next to a line number, or use Editor › Fold (⌥⌘←), Unfold (⌥⌘→), Fold All (⌥⇧⌘←) and Unfold All (⌥⇧⌘→). A folded block keeps its first and closing lines visible with a ⋯ marker you can click to open it. Fold All folds everything below the top level, and opening a block shows its children still folded. Find, Go to Line and other jumps open the folds they land in, and copying a selection across a fold copies the hidden lines too.
- In the Mac version from GitHub, the run console shows the folder a script starts in, so relative paths such as `data.csv` are easy to check. Scripts start in the folder of their file; a document that was never saved starts in the app's own folder. Run Scripts Help explains it.

### Fixes

- Editing a large file no longer makes later scrolling, clicking and typing slower: after the first edit, the editor found positions in the file by reading it from the start each time, and now starts from the nearest of evenly spaced markers instead.

### Breaking changes

- None.

### Migration

- No migration required. Existing documents, sessions, and preferences are preserved.

### Maintenance

- Development version 2.2.4 (build 1156).

## [v2.2.3] - 2026-11-13

### Why Upgrade

- MeierScript functions complete as calls with their parameters, such as print(string), with the first parameter selected.
- An optional setting lets Return accept the selected suggestion from the completion list, as in Xcode.
- On the Mac, pasting a long text shows it right away instead of an empty editor until you scroll.

### Highlights

- In the Mac version from GitHub, the run console's Output and Errors panes can be resized by dragging the divider between them.
- Console output stays scrolled to the start of its lines after each run instead of jumping to the middle.
- On the Mac, Text Replacements with punctuation shortcuts or several lines now appear in the word list.

### Added

- MeierScript completion inserts a function as a call with its required parameters, as Xcode does: `getCommands` completes to `getCommands()` and `print` to `print(string)` with the parameter selected, so typing replaces it. Functions declared in the script complete with their parameter names, and keywords such as `let` stay plain words.
- Settings › Editor › Completion › Accept Suggestions with Return makes Return insert the selected suggestion from the list, as in Xcode. It is off by default, so Return still ends the line unless you chose a suggestion with the arrow keys.
- In the Mac version from GitHub, the divider between the run console's Output and Errors panes can be dragged to resize them; a double-click splits them evenly again. The console keeps its height and split.

### Fixes

- In the Mac version from GitHub, the run console's Output and Errors panes stay scrolled to the start of their lines after each run instead of jumping to the middle of long lines.
- On the Mac, pasting or dropping text longer than the window now shows the pasted lines at the caret right away instead of an empty editor until you scroll.
- On the Mac, Text Replacement shortcuts that contain punctuation, such as “:beta:” or “=>”, now list their phrase like other shortcuts do (#994).
- On the Mac, Text Replacements whose phrase spans several lines now appear in the completion list with a one-line preview, and accepting one inserts every line (#994).
- A function signature inside a MeierScript comment no longer changes the parameters that completion inserts for that function.

### Breaking changes

- None.

### Migration

- No migration required. Existing documents, sessions, and preferences are preserved.

### Maintenance

- Development version 2.2.3 (build 1154).

## [v2.2.2] - 2026-11-13

### Why Upgrade

- MeierScript files get syntax highlighting and, on the Mac, suggestions for keywords, built-in functions and names.
- In the Mac version from GitHub, a run console runs MeierScript, Python, JavaScript, Ruby, PHP, Lua, R, shell and Swift files.
- On iPhone, a Hide Keyboard button above the keyboard closes it without scrolling the document.

### Highlights

- On iPhone and iPad, tapping a table of contents entry jumps to that heading, even far down a long document.
- Code completion stays quiet inside comments in more languages and keeps suggestions such as #include or $variable.
- On the Mac, text inside multi-line strings and MeierScript comments keeps its string or comment color.

### Added

- MeierScript support: `.meierscript` files get syntax highlighting and, on the Mac, suggestions for keywords, built-in functions and names from the document while you type.
- In the Mac version downloaded from GitHub (not the Mac App Store version), a MeierScript console runs the script with the `meierscript` command-line tool from an installed SidUI Editor or SidUI Viewer and shows output and errors in separate panes. Run is ⌘R, Check Syntax is ⇧⌘R, and Auto-Check and opt-in Auto-Run react to each edit.
- Help › MeierScript Help… and the ? button in the MeierScript console open a MeierScript section in the editor help.
- In the Mac version downloaded from GitHub, the run console also runs Python, JavaScript (Node.js), Ruby, Perl, PHP, Lua, R, Bash, Zsh, Fish, PowerShell and Swift files with an interpreter installed on the Mac, such as from Homebrew or the Xcode Command Line Tools. ⌘R runs the script as it is in the editor and opens the console; ⇧⌘R and Auto-Check check the syntax where the language offers a check, and a click on the error jumps to its line. Python uses the interpreter set in Settings or a `.venv` next to the file. The console stays hidden for these languages until you run a script, and Help › Run Scripts Help… explains it.

### Fixes

- On the Mac, text inside multi-line `"""` strings in MeierScript, Swift, Kotlin, Python and TOML (and `'''` strings in Python and TOML) is colored as a string on every line, instead of picking up keyword and type colors from the second line on.
- In MeierScript, keywords, numbers, `nil`, `true` and `false` inside comments and strings keep the comment or string color, and `/* … */` comments that span lines are colored on every line.
- On iPhone, including iPhone Duo, a Hide Keyboard button sits above the keyboard, so you can close the keyboard and get back to the toolbar without scrolling the document. With the Keyboard Snippet Bar turned off, the button still appears on its own.
- On iPhone and iPad, tapping a table of contents entry scrolls the editor to that heading, even far down a long document, and marks its line.
- On the Mac, AI code completion no longer stops after a URL in JSON, CSS, INI, .env, Dockerfile, nginx, CSV and log files, after `${#name}` in shell scripts, or after an apostrophe or Rust lifetime in TeX, Typst and Rust code.
- Code completion recognizes the comment syntax of SQL, Lua, Ada, Perl, R, Makefile, Dockerfile, INI, COBOL, GraphQL, XML and ExpressionEngine, so it stays quiet inside comments.
- Code suggestions that use `#`, `$`, `@`, `\`, `^` or `~`, such as `#include`, `$variable`, `@Override` or `\section`, are no longer discarded.

### Breaking changes

- None.

### Migration

- No migration required. Existing documents, sessions, and preferences are preserved.

### Maintenance

- Development version 2.2.2 (build 1151).

## [v2.2.0] - 2026-11-09

### Why Upgrade

- On iPhone Duo, a preview next to the editor starts at the fold, so the document and preview each get one half.
- The iPhone app updates Apple Watch only when your status changes, and network files aren't checked in the background.
- API Route is available as an optional AI provider.

### Highlights

- On the Mac, a Text Replacement shortcut such as “omw” lists its phrase first, and Tab or Return replaces it.
- With Reopen Last Session, Mac tabs come back in the order you left them.
- The Neon Pulse inbox complication on Apple Watch updates as soon as you capture a note.

### Fixes

- On iPhone Duo, a Markdown, JSON, YAML, web, image or PDF preview next to the editor starts at the fold. Without a reported fold, the split stays as before.
- API Route uses claude-haiku-4-5 by default, keeps its API key in the Keychain, and lets you set your own model id (#957).
- On the Mac, typing a Text Replacement shortcut such as "omw" lists its phrase first in the word list. Tab, Right Arrow or Return replaces the shortcut with the phrase (#959).
- With "Reopen Last Session", Mac tabs reopen in the order you left them instead of reversed (#940).
- The Neon Pulse inbox complication on Apple Watch updates as soon as you capture a note, instead of up to 30 minutes later.
- The iPhone app sends status to Apple Watch only when the document, unsaved changes, conflicts or last save change, not after every pause in typing, and Neon Pulse complications refresh only when their data changes.
- Documents on network and SMB volumes are no longer checked every 3 seconds while the app is in the background. They are checked as soon as you return, and every 10 seconds in Low Power Mode.

### Breaking changes

- None.

### Migration

- No migration required. Existing documents, sessions, and preferences are preserved.

### Maintenance

- Development version 2.2.0 (build 1143).

## [v2.1.7] - 2026-11-07

### Why Upgrade

- On the Mac, words from the macOS dictionary and your Text Replacements appear in a list below the caret as you type.
- Markdown previews and PDF exports show TeX formulas offline, using a bundled copy of KaTeX.
- Typing in large documents on iPhone and iPad is faster, with far less delay per keystroke in files over 1 MB.
- Quitting the Mac app with several tabs open no longer crashes.
- Right Arrow accepts inline suggestions as the setting describes, and Tab also works with Caps Lock on.
- Cheaper Inference is available as an optional AI provider.

### Highlights

- In the word list, Up and Down Arrow pick a word, Tab or Right Arrow accepts it, and Escape closes the list.
- Clicking a word in the list inserts it, and Return accepts a word you picked with the arrow keys.
- Cheaper Inference uses gpt-5.4-mini by default, keeps its API token in the Keychain, and lets you set your own model id.
- Markdown previews and PDF exports render inline and display TeX formulas offline with bundled KaTeX. Formula underscores are preserved, and document JavaScript remains disabled (#942).

### Fixes

- Typing in large documents on iPhone and iPad is faster, with far less delay per keystroke in files over 1 MB.
- "Suggest Words from System Dictionary" on the Mac shows a list of matching words below the caret while you type. Up and Down Arrow pick a word, and Tab or Right Arrow accepts it. Return accepts it once you have picked a word with the arrow keys. Clicking a word inserts it, and Escape closes the list. Right Arrow now accepts inline suggestions as the setting describes, and Tab also works with Caps Lock on (#926).
- Quitting with several tabs open on the Mac no longer crashes when a tab's editor finishes opening while its window is closing (#875).

### Breaking changes

- None.

### Migration

- No migration required. Existing documents, sessions, and preferences are preserved.

### Maintenance

- Development version 2.1.7 (build 1140).

## [v2.1.6] - 2026-11-01

### Why Upgrade

- On smaller Mac screens, every Settings page fits above the Dock again, and taller pages scroll.
- Typing and moving the caret on iPhone and iPad copies the document once per change instead of up to four times.
- On iPhone Duo's unfolded display, the editor toolbar no longer covers the clock and status icons.

### Highlights

- Completion options have their own section in Mac Settings under Editor.
- Notes in Mac Settings wrap onto more lines instead of being cut off.
- Where iPhone Duo doesn't report the status bar's position, the editor toolbar moves to the bottom of the screen.

### Fixes

- On iPhone Duo's unfolded display, the editor toolbar no longer covers the vertical status bar. Where the system doesn't report the status bar's position on that edge, the toolbar returns to the bottom of the screen (#891).
- Typing and moving the caret on iPhone and iPad copies the document once per change instead of up to four times, which keeps large files more responsive.
- On smaller Mac screens, Settings no longer extends behind the Dock. A Settings page taller than the screen now scrolls, and Editor › Completion has its own section so Editor › Behavior fits again (#898).

### Breaking changes

- None.

### Migration

- No migration required. Existing documents, sessions, and preferences are preserved.

### Maintenance

- Development version 2.1.6 (build 1138).

## [v2.1.5] - 2026-10-26

### Why Upgrade

- Finish words on the Mac from the macOS dictionary and your Text Replacements by pressing Tab.
- Quick Open, Go to Symbol, and the outline no longer rescan your project or document on every keystroke.
- Compare two folders on iPhone and iPad, and open a changed file's diff in the editor.

### Highlights

- The Mac table of contents sidebar reopens the way you left it after quitting.
- Settings on iPhone and iPad has a Close button, including on iPhone Duo's outer display.
- On iPhone, the editor status stays above the keyboard shortcut bar again.

### Fixes

- Settings on iPhone and iPad has a Close button in its top-right corner. On iPhone Duo's outer display the sheet could not be closed (#867).
- With Translucent Window turned on, the iPhone and iPad tab bar no longer turns into one solid grey bar; only the active tab is highlighted (#868).
- On iPhone, the editor status (line, column) sits above the keyboard shortcut bar again instead of covering it while the software keyboard is open.
- Quick Open stays responsive in large projects: deduplicating indexed files and ranking by recency no longer slow down with every file in the index.
- Go to Symbol filters the symbols captured when it opens instead of rescanning the whole document on every keystroke.
- The status bar's line and word counts are computed off the main thread, so pausing while typing in larger documents no longer stalls the editor.
- Markdown preview and log summary reuse compiled regular expressions instead of recompiling them per code block, table row, or line.
- Folder Compare works on iPhone and iPad: Browse opens the Files folder picker, and tapping a changed file shows its diff in the editor.
- The Folder Compare clear-folder button has a VoiceOver label and tooltip.
- The Mac toolbar symbols have more room between them.
- The outline sidebar builds its table of contents on a background thread, so pausing while typing in larger code files no longer stalls the editor.
- Quick Open loads recent files once when it opens instead of rereading them and resolving their bookmarks on every keystroke.
- The Mac table of contents sidebar reopens in the state you left it after quitting, in every restored document tab, instead of always starting closed (#876).
- New Mac setting, Suggest Words from System Dictionary: while typing plain text or Markdown, the editor suggests words from the macOS dictionary and your Text Replacements. Press Tab or Right Arrow to accept (#877).

### Breaking changes

- None.

### Migration

- No migration required. Existing documents, sessions, and preferences are preserved.

### Maintenance

- Development version 2.1.5 (build 1135).

## [v2.1.3] - 2026-10-25

### Why Upgrade

- Select long, unwrapped lines on the Mac by dragging: the editor now scrolls sideways to follow the selection.
- The Mac Markdown formatting bar is back in the editor's top-right corner with all its buttons.
- Scroll the editor from the Mac minimap with the mouse wheel or trackpad.

### Highlights

- Scrolling with the mouse wheel or trackpad while the pointer is over the Mac minimap scrolls the editor.

### Fixes

- Dragging a selection past the left or right edge of a long unwrapped line on the Mac scrolls the editor sideways, so the text being selected stays visible (#854).
- The Mac Markdown formatting bar sits in the editor's top-right corner again, shows all its buttons when there is room, and no longer covers the first lines of text.

### Breaking changes

- None.

### Migration

- No migration required. Existing documents, sessions, and preferences are preserved.

### Maintenance

- Development version 2.1.3 (build 1129).

## [v2.1.2] - 2026-10-24

### Why Upgrade

- Edit two open Mac documents side by side again, now that every document opens in its own native tab.
- Compare any two open Mac tabs in the diff view again.
- Move a native Mac tab into its own window from the Window menu.

### Highlights

- Side by Side is back on the Mac: choose Toggle Side by Side Editor (⌥⌘\) in the View menu or the Side by Side toolbar button, then pick which open tab to show next to the current one. Both panes are editable, and the Side by Side button is now part of the standard toolbar.
- Adds Move Tab to New Window to the Window menu.

### Fixes

- Side by Side and Compare Open Tabs find the other documents open in the same Mac window's tabs instead of reporting that no other tab is open.
- Save and Save As apply to the Side by Side pane you are editing, and a file conflict or save error on that document brings its tab forward so you can resolve it.
- The second Side by Side pane shows its own minimap, line navigation and cursor position.
- Undo keeps your own edits after saving a new document, and starts fresh when the document changes elsewhere.

### Breaking changes

- None.

### Migration

- No migration required. Existing documents, sessions, and preferences are preserved.

### Maintenance

- Development version 2.1.2 (build 1126).

## [v2.1.1] - 2026-10-23

### Why Upgrade

- Type or paste into a new Mac tab right away, without clicking into the editor first.
- Mac tabs you return to always show their content, even after the window's first tab was closed.
- Closed Mac tabs stop their background work and no longer reopen on the next launch.

### Highlights

- New native Mac tabs and newly opened documents put the cursor in the editor immediately.

### Fixes

- New native Mac tabs accept typing and paste immediately, without clicking into the editor first.
- Returning to a native Mac tab always shows its content, including after the first tab of a window has been closed.
- Closing a native Mac tab stops its background work and shared-import watcher, and a closed tab no longer reopens after its window's first tab was closed.
- "Open files on current desktop" finds a file that is already open in a background tab instead of opening it twice.

### Breaking changes

- None.

### Migration

- No migration required. Existing documents, sessions, and preferences are preserved.

### Maintenance

- Avoids rewriting unchanged toolbar labels on every document update.
- Tab switching no longer rescans every window once per tab.
- Development version 2.1.1 (build 1123).

## [v2.1.0] - 2026-10-23

### Why Upgrade

- Use native Mac document tabs with filenames, active-tab highlighting, and double-click closing.
- Keep the iPhone Duo editor toolbar clear of your document when the phone is closed, open, or partially folded.
- Preserve unsaved edits during external-file refreshes and exact JSON values when formatting.

### Highlights

- Double-click a native Mac document tab to close it, with the existing unsaved-change confirmation.
- Makes native document tabs standard for macOS, replacing the previous in-editor tab strip. Native tabs show filenames, highlight the active document, and share the project sidebar without sharing document contents or preview state.
- On iPhone Duo, moves the editor toolbar into a vertical column on the right edge, below the status bar, when the phone is closed, open, or partially folded, so it no longer covers the bottom of your document (#498).

### Fixes

- Rechecks document revisions before applying external file refreshes, so edits made while a refresh is pending are not replaced by stale content.
- Preserves JSON object member order, repeated keys, exact number tokens, and escaped strings when formatting or combining lines (#802).

### Breaking changes

- The previous Mac in-editor tab strip is replaced by native document tabs. iPhone, iPad, and visionOS retain their existing platform-specific tab experiences.

### Migration

- No document conversion is required. Existing saved sessions use the native document-tab layout on macOS.

### Maintenance

- Hides the content of unselected native Mac tabs so their rendering surfaces can be released; in the paired benchmark this kept retained memory close to 2.0.0 while tab switching stayed faster than 2.0.0.
- Removes the retired in-window Mac tab code paths and the unused "Open in Tabs" setting.
- Builds native Mac toolbars once per document, starts file loading before window setup, and defers inline Markdown preview and the language menu until needed.
- Adds a disposable native-tab benchmark harness with display-state logging, titlebar parity, pane-height, and Markdown rendering checks.

## [v2.0.0] - 2026-10-15

### Why Upgrade

- Switch between open Mac documents with less waiting, including large Markdown and source files.
- Place the cursor more reliably on iPhone and iPad, and return to saved positions after large documents load.
- Browse overflowing Mac tabs with visible left and right controls.

### Highlights

- Keeps compatible Markdown previews up to date without reloading unchanged content or losing your scroll position.
- Stops obsolete folder scans when you cancel project indexing.
- Adapts the phone toolbar when the available layout changes between compact and regular width.

### Fixes

- Detects external file rewrites even when file size and modification time are unchanged, preventing stale text indexes during background tab activation.
- Keeps precise iPhone/iPad cursor placement from being overwritten by delayed saved-position updates (#770).
- Restores saved cursor positions after deferred large-file loading completes, without saving temporary placeholder positions (#770).
- Preserves manual scrolling through overflowing Mac tabs and adds accessible left/right navigation controls (#766).

### Breaking changes

- None.

### Migration

- No migration required. Existing documents, preferences, and optional AI provider settings are preserved.

### Maintenance

- Adds real SwiftUI-to-first-draw tab activation benchmarks and regressions for snapshot ownership, stale results, typing during activation, cancellation, and preview reuse.
- Loads the macOS editor's initial text window in the background and reuses bounded render caches when returning to unchanged tabs.
- Verifies the existing CSV/TSV Settings switch through a disposable, externally driven UI acceptance fixture without modifying user preferences or document contents (#738).
- Completes loading/error translations and overflow-tab control labels across all seven app languages.
- Full iPhone Duo pose validation remains pending the Xcode/iOS 27.1 toolchain (#498); this release does not claim verified Duo support.

## [v1.9.3] - 2026-10-13

### Why Upgrade

- Choose plain-text editing instead of CSV/TSV tables on macOS.
- Keep long font names from overlapping controls or widening Settings on Mac, iPhone, and iPad.
- Find Markdown preview and AI provider options in dedicated macOS Settings sections.

### Highlights

- Adds Settings → Editor → Basics → Show CSV/TSV Table View on macOS. Turn it off to edit CSV/TSV as text and stop automatic table detection in new notes without changing file contents (#738).
- Moves project Markdown preview options to Settings → Editor → Markdown Preview on macOS.
- Separates macOS AI settings into provider/model and custom-provider sections, preserving existing credentials and saved values.

### Fixes

- Prevents ordinary multiline notes containing commas from opening as CSV tables (#738).
- Keeps long selected font names inside their dropdown on macOS, iPhone, and iPad without overlapping nearby controls or widening the page. The complete name remains available in the font menu.
- Restores the released native macOS Settings sizing and background behavior, keeping controls accessible above the Dock (#714).

### Breaking changes

- None.

### Migration

- No migration required. CSV/TSV table views remain enabled by default; existing font choices and AI provider settings are preserved.

### Maintenance

- Adds regression coverage for bounded dropdown sizing, accessibility-sized text, delimited-text detection, table-view preference changes, and Settings layout.

## [v1.9.2] - 2026-10-06

### Why Upgrade

- Delete the previous word with Option-Delete on macOS, including Unicode text.
- Keep mobile editor actions and AI settings accessible from the first layout.
- Optionally rank external AI chat context with explicit TypeSafe consent and conservative fallback.

### Highlights

- Adds configurable Join Lines (Command-J) and Format JSON (Command-Option-J) shortcuts on supported hardware keyboards (#713).
- Allows custom macOS toolbar actions to be reordered in the chooser, including optional preset and AI-provider controls (#715).
- Adds experimental, opt-in Jev ranking of optional context for external AI chat, with TypeSafe disclosure, Keychain storage, conservative fallback, and per-request usage information. Apple Intelligence, Agent Mode, selections, and follow-up context remain outside classification.

### Fixes

- Handles macOS Option-Delete through the existing document edit path, recognizes Unicode letters and combining marks, and leaves read-only preview selections unchanged (#696).

- Restore access to AI provider and Jev settings on iPhone and iPad, and improve Jev disclosure text and Done button contrast.
- Sizes the mobile bottom toolbar from its actual container on first layout, keeping editor actions and Settings visible when the observed editor width has not been populated.

### Breaking changes

- None.

### Migration

- No migration required. Jev ranking remains disabled unless explicitly enabled and configured.

### Maintenance

- Aligns App Store review audits and privacy/reviewer documentation with optional AI chat and TypeSafe ranking, and corrects the support tip description to consumable.

## [v1.9.1] - 2026-10-01

### Why Upgrade

- Open and save Japanese Shift-JIS files using Apple's native text encodings.
- Keep the iPad status bar and toolbar separated, with less unused toolbar space.
- Jump to the beginning or end of long macOS documents with Command-Up/Down.

### Highlights

- Exposes Apple’s available text encodings in the existing encoding picker, including Shift-JIS, with persisted encoding choices and non-lossy saving (#674).
- Allows the always-available Settings action to be reordered in custom mobile toolbars (#676).

### Fixes

- Reveals the destination of macOS Command-Up/Down document navigation even when it lies outside the loaded editor viewport, including Shift-selection (#660).
- Loads the destination inside oversized single-line files using a bounded offset-aware window, preserving edit offsets, column reporting and repeated boundary navigation.
- Arranges the mobile status pill and bottom toolbar in one measured stack instead of independent fixed offsets, avoiding touching bars and double keyboard-accessory spacing (#672, #673).
- Fits the iPad bottom toolbar to its visible controls while retaining its window-width limit and horizontal scrolling (#675).
- Detects Shift-JIS KiriKiri text without the CP1251 punctuation corruption, preserving Cyrillic and Western fixtures (#674).

### Breaking changes

- None.

### Migration

- No migration required. Existing encoding choices remain compatible; ambiguous files can be reopened with an explicit encoding.

## [v1.9.0] - 2026-09-30

### Why Upgrade

- Use the app in seven languages, including Danish, French, Spanish, and Japanese.
- Close What’s New directly and see the current release highlights.
- Transfer a text-document copy to a nearby device through an explicit pairing and consent flow.

### Highlights

- Adds Danish, French, Spanish, and Japanese app localization alongside English, German, and Simplified Chinese, including Settings, editor actions, accessibility text, and companion surfaces.
- Adds opt-in nearby text-document transfer with an ephemeral pairing code, encrypted transport, receiver consent, a 4 MB payload limit, and independently staged received copies.

### Fixes

- Adds a visible Close control to What’s New, preserves Escape dismissal, and refreshes its latest release card during release preparation ([#659](https://github.com/h3pdesign/Neon-Vision-Editor/issues/659)).

- Expands localization coverage for dynamic search, toolbar, Git status, and share-import messages.
- Processes macOS terminal output as a bounded primary screen, preserving fragmented UTF-8, progress-line rewrites, cursor movement, erase commands, and text styles while publishing coalesced changed-text patches.

### Breaking changes

- None.

### Migration

- No document migration is required. Nearby transfers create independent copies rather than synchronizing documents. Physical-device transfer acceptance remains tracked in #164; terminal, UI-test, and profiling acceptance remains tracked in #318.

### Maintenance

- Keeps the Help-sheet release cards aligned with the changelog during release preparation.

## [v1.8.6] - 2026-09-27

### Why Upgrade

- Edit unusually long generated lines on iPhone and iPad without changing the saved text.
- Work with Markdown source and rendered preview side by side again.
- Rearrange macOS document tabs without opening the dragged document first.

### Highlights

- Restores side-by-side Markdown editing and preview as the default; full-window reading remains a Settings option.

### Fixes

- Keeps pathological single-line files editable on iPhone and iPad with display-only segmented wrapping, including when No Wrap is selected. The saved text and copied selections retain their original bytes; ordinary formatted documents retain their chosen layout ([#595](https://github.com/h3pdesign/Neon-Vision-Editor/issues/595)).

- Keeps the Markdown formatting toolbar with the editor instead of overlaying full-window reading.

- Defers macOS document-tab activation until a click completes, allowing a drag to start without switching editors; accepts reorder drops across tab gaps and strip edges ([#632](https://github.com/h3pdesign/Neon-Vision-Editor/issues/632)). Native macOS window tabs remain a separate, future change ([#621](https://github.com/h3pdesign/Neon-Vision-Editor/issues/621)).

### Breaking changes

- None.

### Migration

- No document migration is required. Full-window Markdown reading remains available in Settings.

### Maintenance

- Advances the development build to 1061; release preparation allocates the final build from the live Xcode Cloud counter.

## [v1.8.5] - 2026-09-26

### Why Upgrade

- Choose whether Markdown opens for editing or full-window reading, and switch modes from the toolbar or keyboard.
- Arrange preferred iPhone and iPad toolbar actions and use configured app shortcuts while the editor has hardware-keyboard focus.
- Navigate line and document boundaries with standard Command-arrow keys on macOS.

### Highlights

- Adds a default Markdown opening mode for editing or full-window reading, with toolbar or Command-Shift-P switching ([#617](https://github.com/h3pdesign/Neon-Vision-Editor/issues/617)).

### Fixes

- Makes configured app shortcuts available while the mobile editor has hardware-keyboard focus; restores the documented Save As, Line Wrap, and Language Search keys, reserves editor-owned editing keys, resolves a macOS shortcut collision, and removes duplicate mobile Settings and Help bindings.
- Fixes the custom iPhone and iPad toolbar icon limit so it matches the selected action count, and lets users reorder their chosen icons ([#615](https://github.com/h3pdesign/Neon-Vision-Editor/issues/615)).
- Restores the standard macOS Command-arrow and Command-Shift-arrow navigation for line and document boundaries ([#622](https://github.com/h3pdesign/Neon-Vision-Editor/issues/622)).

### Breaking changes

- None.

### Migration

- No document migration is required. Large single-line Unicode JSON responsiveness on iPhone and iPad remains tracked in #595; native macOS tab behavior remains tracked in #621.

### Maintenance

- Advances the 1.8.5 development build to 1058; release preparation allocates the final build from the live Xcode Cloud counter.

## [v1.8.4] - 2026-09-21

### Why Upgrade

- Browse JSON in a structured preview and read YAML with syntax colors.
- Choose how macOS opens files across desktops and handles the last tab.
- Keep space below the cursor when placing it on iPhone and iPad.

### Highlights

- Adds opt-in macOS settings to open files on the current desktop and keep an empty window after closing its last tab.
- Adds structured JSON previews and syntax-colored YAML previews for large documents.

### Fixes

- Uses the same window routing for new and already-open files across macOS Spaces (#583, #584).
- Keeps an empty macOS editor available without creating an unwanted untitled tab; Close Window remains available with Command-Shift-W (#586).
- Reveals space below the cursor after placing it on iPhone and iPad, as well as while typing.
- Preserves YAML string colors across preview pages and restores keyword formatting in previews.

### Breaking changes

- None.

### Migration

- No document migration is required. Very large single-line Unicode JSON can still stall mobile editing; this remains tracked in #595.

### Maintenance

- Enables non-contiguous UIKit layout before large-text installation and adds complete-opening responsiveness tests. Physical-device verification for #595 remains outstanding.
- Advances the development version to 1.8.4; release preparation allocates the build number from the live Xcode Cloud counter.

## [v1.8.3] - 2026-09-19

### Why Upgrade

- Edit complete text documents below 100 MB without entering the excessive-file preview mode.
- Read long lines on iPhone and iPad without losing text when line wrap is disabled.
- Apply themes and formatting consistently, with less repeated work when using Settings.

### Highlights

- Refines mobile toolbars with system-adaptive glass, complete action slots, and an optional larger-symbol setting.

### Fixes

- Fixes clipped unwrapped text on iPhone and iPad by keeping the drawing canvas and horizontal scrolling geometry aligned, including cursor reveal, keyboard transitions, and large-document installs.
- Restores native macOS Settings pane sizing and titlebar material, removes repeated window repositioning, and keeps Settings navigation separate from editor-wide preference refreshes.
- Makes the custom mobile toolbar action-count setting include persistent controls and keeps Settings and Help available.
- Coalesces startup session observations and caches ordinary in-memory document text to avoid repeated materialization during view updates.

- Keeps macOS Settings controls responsive by eliminating the duplicate editor recoloring and layout pass that followed every theme, formatting, or palette change.

- Refreshes the visible macOS editor immediately when themes change, preserves the loaded viewport during recoloring, applies bold keywords and Markdown headings plus italic comments and underlined links in the virtual renderer, and restores framework-type and function-call highlighting across supported programming languages without splitting existing comments, strings, attributes, or declarations or expanding work beyond the existing visible range.

- Keeps the iPhone and iPad editor toolbar at the standard compact height, adds optional larger symbols, restores colored preset icons with a distinct All Actions symbol, uses one-line abbreviated captions without sacrificing full accessibility labels, removes empty context-action slots, presents five complete iPhone actions before horizontal scrolling, switches the auto-minimized scrolling toolbar to icons only, and applies the same system-adaptive Liquid Glass setting to the toolbar, status pill, and keyboard bar.

- Keeps syntax highlighting synchronized with the visible viewport while scrolling large programming files on iPhone and iPad, consistently honors the Large File Syntax setting, and applies responsive editor optimizations from existing document metadata without rescanning or copying text. Files below 100 MB remain normal complete editable documents.

- Opens CSV, HTML, JSON, Markdown, source code, and other supported text files below 100 MB as complete editable documents on every platform, while keeping the excessive-file preview boundary at 100 MB.
- Restores syntax highlighting for large untitled or extensionless documents on iPhone, iPad, and macOS by detecting their language from a bounded content sample.
- Replaces the hard-coded clear iPhone and iPad bottom toolbar glass that distorted underlying editor text with readable system-adaptive Liquid Glass and adds enabled-by-default button captions with a Settings toggle.

### Breaking changes

- macOS builds now target Apple Silicon only; Intel Macs are no longer supported.

### Migration

- Intel Mac users must remain on an earlier compatible release. No document migration is required.

### Maintenance

- Advances the post-v1.8.2 development version to 1.8.3 (1053).

## [v1.8.2] - 2026-09-18

### Why Upgrade

- View large Markdown documents as rendered Markdown instead of a truncated source preview.
- Open files from Finder even when no editor window is currently open.
- Keep long-document scrolling focused on visible editor rows.

### Highlights

- Renders complete Markdown previews for documents up to 8 MB, including file-backed editor documents.

### Fixes

- Opens an editor window when files or project folders are sent from Finder while no editor window is open.
- Keeps the editor's scroll redraw focused on visible rows and avoids an unnecessary localization override during system-language startup.
- Removes the 180 KB Markdown preview cutoff that showed a truncated raw-text fallback for ordinary large documents.

### Breaking changes

- None.

### Migration

- None.

### Maintenance

- Requires hosted release runtime checks and reports unsuccessful post-release documentation merges as failures.

## [v1.8.1] - 2026-09-16

### Why Upgrade

- Gives iPhone and iPad a compact bottom editor toolbar with easier access to tools while keeping more code visible.
- Makes editor controls, status, and keyboard shortcuts easier to read in light and dark appearances.
- Brings preview and terminal surfaces into line with the selected editor theme.

### Highlights

- Adds a horizontally scrollable iPhone toolbar and an adaptive-width iPad toolbar; compact controls appear while scrolling.
- Keeps the mobile editor keyboard toolbar visible by default and adds a setting to control it.
- Uses system Liquid Glass for supported controls and respects system glass and accessibility appearance settings.
- Adds Markdown theme selection to the iPad preview menu.

### Fixes

- Keeps the mobile keyboard toolbar clear of the editor and on-screen keyboard, with a frosted surface in light and dark mode.
- Centers and collapses the mobile editor status above the bottom toolbar, then hides it while scrolling.
- Aligns preview headers and uses the editor theme for project cards and terminal surfaces.
- Improves filename readability in iPhone tabs and unifies toolbar icon color.

### Breaking changes

- None.

### Migration

- None.

## [v1.8.0] - 2026-09-14

### Why Upgrade

- Opens files from Finder by dropping them anywhere in the macOS workspace, with each file placed in its own editor tab.
- Keeps large terminal output, Git diffs, project indexing, and long-document tab switching responsive under sustained workloads.
- Uses Swift 6.4 and OS 27 Foundation improvements while preserving the existing deployment targets.
- Adapts editor panes, project tools, settings, previews, and native tabs to the space available on compact, regular, split, and foldable iPhone layouts.

### Highlights

- Adds native macOS file drag and drop with modern DropSession handling and a compatible path for older supported macOS releases.
- Adds a compact five-step macOS window-surface slider that moves from dense native frosted glass to a lighter frosted surface while preserving background blur.
- Streams terminal output incrementally into a native text view and precomputes stable Git diff rows.
- Reduces repeated URL normalization during project scans and uses the measured faster byte-iteration path for large files.
- Uses measured size classes, flexible pane widths, scaled tab typography, and safe-area-aware margins instead of assuming a specific iPhone or iPad shape.

### Fixes

- Keeps a newly selected long document's complete content visible instead of applying a stale scroll position from the previous tab.

### Breaking changes

- None.

### Migration

- None.

### Maintenance

- Adds incremental Swift Testing interoperability and makes ignored throwing-task diagnostics a platform-matrix failure.
- Keeps stateful AppKit, WebKit, StoreKit, and PTY XCTest suites serial while independent Swift Testing cases remain parallel-capable.

## [v1.7.6] - 2026-09-12

### Why Upgrade

- Keeps macOS editor text intact while scrolling long or wrapped documents.
- Restores reliable line rendering when scrolling with the Markdown preview and sidebars open.
- Preserves the virtual editor's bounded layout and redraw behavior while repairing ordinary scroll updates.

### Highlights

- Repaints only the visible Core Text canvas region during ordinary scrolling, preserving the fast virtualized layout path.

### Fixes

- Prevents stale AppKit backing pixels from covering or clipping editor lines during macOS scrolling.

### Breaking changes

- None.

### Migration

- None.

### Maintenance

- Removes official Homebrew Cask branch and pull-request generation from release automation. Releases continue updating `h3pdesign/homebrew-tap`, while the official cask relies on Homebrew's upstream livecheck process.

## [v1.7.5] - 2026-09-11

### Why Upgrade

- Restores reliable drag-to-reorder behavior for native macOS document tabs.
- Makes large-document scrolling smoother by keeping ordinary scroll events on AppKit's composited path.
- Keeps the editor and minimap synchronized without repeating imperceptible viewport updates.

### Highlights

- Reuses prepared Core Text rows across fine-grained scrolling while retaining an ahead-of-viewport render window.

### Fixes

- Prevents native tab items from being treated as draggable window background instead of receiving their own reorder gesture.
- Stops ordinary macOS editor scrolling from invalidating the complete canvas and rebuilding visual rows for subpoint movement.
- Coalesces editor viewport publications and avoids duplicate SwiftUI minimap state updates.

### Breaking changes

- None.

### Migration

- None.

## [v1.7.4] - 2026-09-11

### Why Upgrade

- Keeps Markdown and PDF project browsing responsive while large preview collections are prepared.
- Reduces avoidable SwiftUI panel invalidations as indexed project files finish loading.
- Preserves progressive preview feedback while publishing UI changes in bounded batches.

### Highlights

- Updates project-preview cards and progress in bounded batches instead of invalidating the complete panel for every indexed file.

### Fixes

- Prevents per-file loading-status publications from triggering redundant SwiftUI project-preview refreshes.

### Breaking changes

- None.

### Migration

- None.

## [v1.7.3] - 2026-09-11

### Why Upgrade

- Completes macOS 27 release readiness while keeping existing deployment targets and runtime availability checks for older systems.
- Makes macOS theme changes, settings updates, and document-tab activation more responsive by avoiding redundant preference and window-composition work.
- Restores a coherent system-glass appearance across visionOS themes and reading surfaces.

### Highlights

- Enables the macOS 27 Agent Mode sources in Xcode 27 App Store and notarized builds while preserving runtime availability checks and older-OS compatibility.
- Validates the application with the macOS, iOS/iPadOS, and visionOS 27 SDKs accepted by App Store Connect.

### Fixes

- Prevents a theme selection from publishing ten process-wide preference changes and removes unrelated full-window composition work from theme updates.
- Avoids unnecessary editor highlighting and window-chrome refreshes during macOS settings changes and tab activation.
- Keeps visionOS System Glass light in light mode and prevents mixed light and dark surfaces in Paper and other appearance themes.

### Breaking changes

- None.

### Migration

- None.

### Maintenance

- Moves hosted platform, release-validation, and notarized-release jobs to GitHub's `xcode-27` runner and verifies the macOS, iOS/iPadOS, and visionOS 27 SDK paths before compiling them in CI; production archives continue to reject beta Xcode builds.
- Centralizes Xcode and SDK validation across CI and release workflows and correctly rejects both `Xcode-beta.app` and underscored beta installation names from production archives.

## [v1.7.2] - 2026-09-09

### Why Upgrade

- Keeps editor chrome responsive and visually consistent across macOS, iOS, and iPadOS.
- Reduces the visible delay before syntax highlighting appears when switching documents.
- Keeps the AI assistant, Markdown controls, and Find & Replace surfaces readable in opaque and translucent themes.

### Highlights

- Refines mobile tab transitions, tab spacing, toolbar placement, and theme-aware translucent surfaces.
- Aligns the AI assistant panel, Markdown controls, and Find & Replace surfaces with the active sidebar and editor themes.

### Fixes

- Prevents mobile tabs and toolbar controls from clipping at the edges during selection and scrolling.
- Prevents interrupted macOS window drags from extending editor text selection.
- Starts macOS syntax highlighting as soon as the selected tab viewport is available.

### Breaking changes

- None.

### Migration

- None.

## [v1.7.1] - 2026-09-09

### Why Upgrade

- Keeps native document tabs, sidebars, editor surfaces, and Settings visually consistent across macOS, iOS, and iPadOS window modes.
- Applies appearance and layout changes immediately when switching Light, Dark, or System mode.
- Makes tab switching and Settings navigation feel immediate while preserving the native platform controls.

### Highlights

- Replaces the remaining legacy tab-bar paths with native platform tab implementations.
- Preserves complete tab borders, spacing, and translucent surfaces across hover, selection, and appearance changes.

### Fixes

- Aligns tab, TOC sidebar, project sidebar, line-number, and editor backgrounds in opaque and translucent modes.
- Prevents tab borders from clipping, flashing, or disappearing during hover and theme transitions.
- Keeps Settings content sized to the selected tab and opens the Settings window in a stable editor-relative position.
- Restores drag-to-move behavior across the macOS top bar without applying window-drag handling to the editor surface.
- Keeps cursor-based text selection available on iPhone, iPad, and visionOS.
- Makes the Welcome Tour follow the configured Light, Dark, or System appearance and carries the major release highlights forward.
- Prevents iOS App Store packaging from failing when the export environment rejects Xcode's symbol-copy flag.

### Breaking changes

- None.

### Migration

- None.

## [v1.6.4] - 2026-09-08

### Why Upgrade

- Keeps macOS typing visually stable while preserving the native editor viewport.
- Makes empty native titlebar space usable for window movement without sacrificing toolbar actions.
- Keeps the editor’s native tab and viewport lifecycle intact while these macOS chrome fixes are applied.

### Highlights

- Adds native macOS window dragging from unused titlebar and toolbar space with no visible drag handle.

### Fixes

- Stops per-character document length and dirty-state changes from rebuilding the macOS editor configuration.
- Preserves toolbar button hit-testing while supporting window dragging in the middle of the native toolbar.

### Breaking changes

- None.

### Migration

- None.

## [v1.6.3] - 2026-09-07

### Why Upgrade

- Switch between open documents with less visible delay, including when changing between Markdown and source files.
- Keep local development builds usable without requiring a Developer ID certificate for Quick Look.
- Preserve a responsive first frame while deferred rendering catches up in the background.

### Highlights

- The selected editor publishes its first frame before deferred layout and preview work begins.

### Fixes

- Makes macOS tab switching responsive by publishing the selected editor before deferred Core Text layout and Markdown preview work runs.
- Avoids synchronous large-file inspection and preview parsing while selecting a tab, including when switching between Markdown and source files.
- Fixes Markdown PDF export clipping, removes interactive code controls from exports, preserves A4 page dimensions, and uses content and code-line boundaries for pagination without blank trailing pages.
- Find in Files now applies root and nested .gitignore rules and the sidebar's Ignored Folders settings consistently, pruning excluded directories while retaining text files with unknown extensions.
- Corrects mobile line-number updates while typing and scrolling, and removes the fixed width ceiling that clipped long unwrapped lines.
- Adds three lines of bottom editing space and keeps context below the active caret on iOS/iPadOS and visionOS.
- Adds triple-tap logical-line selection and an accessible Select Line action in the mobile editor.
- Displays Markdown bold and italic source text using font styling while preserving markup, escapes, and code blocks.

### Breaking changes

- None.

### Migration

- None.

## [v1.6.2] - 2026-09-05

### Why Upgrade

- Detects external edits on network volumes even when filesystem change notifications are missed.
- Lets you disable the automatic Welcome Tour and opens Finder documents without interrupting them with a tour.
- Keeps purchase feedback stable while Settings updates and product information refreshes.
- Improves external-document save safety and opens text files with unknown extensions or no extension.

### Highlights

- Adds a background metadata polling fallback for open network-volume files, reusing the existing external-change conflict handling.
- Adds an automatic Welcome Tour preference; Finder file launches suppress the tour, including after app updates.
- Presents purchase alerts using local SwiftUI presentation state and preserves the latest queued purchase message.
- Retains a complete local recovery copy of external-document save payloads on iOS/iPadOS and visionOS.

### Fixes

- Avoids duplicate network-file checks and skips tabs that are still loading or already reviewing an external change.
- Rechecks launch intent before presenting a delayed Welcome Tour.
- Prevents purchase-alert state publication during SwiftUI view updates and stops successful product metadata refreshes from clearing purchase feedback.
- Coordinates external file access and saves large-file snapshots in the background without discarding newer edits.
- Preserves queued encoding changes and refreshes cached metadata after atomic replacement to avoid false save conflicts.
- Preserves ANSI escape sequences, tabs, and Unicode formatting when loading text instead of treating them as pasted display markers.
- Keeps failed-open placeholders read-only and retains unsaved buffers when files become unavailable or conflict.
- Waits for saves before closing tabs or projects; failed or conflicted documents remain open.

### Maintenance

- Isolates release preparation from develop, reuses allocated build numbers, and verifies generated documentation in a disposable dry run.
- Keeps public download references on the published version until release verification succeeds.
- Distinguishes proven historical TestFlight distribution-only actions from active Xcode Cloud builds during release-number preflight.

### Breaking changes

- None.

### Migration

- None.

## [v1.6.1] - 2026-09-04

### Why Upgrade

- Brings official Emmet 2 abbreviation expansion to markup and stylesheet editing across the native editors.
- Restores the established macOS editor commands and interactions after the move to bounded virtual rendering.
- Improves large-document responsiveness while correcting HTML/CSS colors and App Store support-purchase handling.

### Highlights

- Expands complex HTML, JSX, CSS, SCSS, Less, Sass, and related Emmet abbreviations with configured indentation.
- Restores Tab-to-accept inline completion, Vim navigation, Markdown shortcuts, drag and drop, rich-text paste, code snapshots, and whitespace inspection in the macOS virtual editor.
- Caches generation-safe bounded viewports and enforces median latency budgets for typing, scrolling, selection, and viewport reloads.

### Fixes

- Colors HTML tags, attributes, strings, embedded CSS properties, and numbers as separate syntax tokens instead of treating complete attribute or style values as one string.
- Reads offscreen selections and edits through bounded UTF-16 document ranges instead of materializing an entire file-backed document.
- Preserves tab selection, preview, structured-data, AI completion, toolbar, and persistence behavior when switching to the virtual editor.
- Uses the correct StoreKit purchase action on visionOS and recovers product loading cleanly during App Review-style sessions.
- Keeps Emmet and inline-completion work limited to the active viewport so large files do not regress to full-document processing.

### Breaking changes

- None.

### Migration

- None.

## [v1.6.0] - 2026-09-03

### Why Upgrade

- Opens and edits large Markdown and source files with less blocking work and bounded viewport rendering.
- Keeps scrolling, rapid typing, Unicode edits, and saving reliable in large documents.
- Adds native macOS HEX color previews and a color picker directly in the source editor.

### Highlights

- Prepares large-file indexes in the background and limits rendering to visible rows and bounded document windows.
- Shows color swatches for supported HEX literals and preserves their format when editing colors.
- Coalesces recent-file and performance-history persistence so repeated editor actions do not queue obsolete preference writes.

### Fixes

- Prevents blank scrolling after editor-width changes and preserves forward content in bounded viewports.
- Refreshes edit coordinates before consecutive keystrokes, preserving typed text and accurate caret positions.
- Keeps independent document views valid until the underlying content changes.
- Uses exact document positions for navigation across uneven line lengths and offscreen accessibility reporting.
- Preserves UTF-8 and UTF-16 boundaries, byte-order marks, surrogate pairs, and precise line counts.
- Saves user-selected files through the system replacement directory while retaining atomic replacement and external-change protection.
- Avoids full-document work for hidden editor confirmation messages and restores accessibility exposure of the source canvas.

### Breaking changes

- None.

### Migration

- None.

## [v1.5.6] - 2026-08-29

### Why Upgrade

- Makes the iPhone and iPad editor toolbar more compact and language-aware without hiding full menu names or accessibility context.
- Restores predictable Markdown list continuation and native text-selection commands across mobile and macOS editors.
- Keeps collapsed and expanded Markdown formatting controls readable without wasting editor space or covering actions.

### Highlights

- Uses icon-only mobile toolbar presets and language-specific symbols or initials for the current document language.
- Adds a horizontally scrollable mobile Markdown formatting row while keeping the collapsed control in a compact opaque pill over a transparent surrounding area.
- Treats explicit language choices as tab-level overrides so automatic detection does not immediately replace the user's selection.

### Fixes

- Makes Settings and Help toolbar visibility follow their configured switches in standard, all-actions, and custom presets.
- Increments ordered Markdown markers such as `1.` to `2.` and `9)` to `10)` when continuing lists, including in the macOS virtual editor.
- Restores the system edit menu for caret-only interactions so Select and Select All remain available while preserving snapshot actions for selected ranges.
- Prevents editor characters from bleeding through the collapsed Markdown formatting pill and keeps the expanded action row reachable by horizontal scrolling.

### Breaking changes

- None.

### Migration

- None.

## [v1.5.5] - 2026-08-29

### Why Upgrade

- Prevents AppKit and Core Text drawing from leaking text state between macOS virtual-editor rows and producing mirrored or upside-down glyphs.
- Makes Apple Pencil a precision iPad editing input with hover caret preview and direct range selection.
- Keeps Markdown live-preview text at the exact resolved editor font size on every supported platform.
- Makes the release regression suite more reliable while parallel performance, filesystem, and PTY tests compete for resources.

### Highlights

- Draws every virtual-editor line through an isolated Core Text boundary that derives coordinates from the canvas and restores inherited text state.
- Uses Pencil-only hover and drag recognizers for caret preview and range selection, with side tap or squeeze undo that respects system shortcut preferences.
- Strengthens cross-platform preview-size coverage and asynchronous release-test deadlines.

### Fixes

- Stops line-number, wrapped-row, and marked-text drawing from contaminating subsequent Core Text matrix and position state.
- Removes the stale macOS regression expectation for the retired `0.96` Markdown preview scale.
- Prevents false external-refresh and terminal-session failures during heavily parallelized test runs.

### Breaking changes

- None.

### Migration

- None.

## [v1.5.4] - 2026-08-27

### Why Upgrade

- Restores access to every wrapped source row in the macOS editor after project-sidebar or preview width changes.
- Keeps the final document lines reachable at both narrow and wide editor widths.
- Preserves responsive virtual-editor layout without performing unbounded full-document measurement.

### Highlights

- Measures a bounded, distributed sample of wrapped rows when calculating the virtual canvas scroll extent.
- Uses exact row accounting for fully loaded documents and immediate expansion when wrapping increases.

### Fixes

- Prevents the macOS editor from stopping before the document's final lines when the project sidebar or preview narrows the source pane.
- Recalculates cached row geometry after sidebar width transitions without reintroducing unbounded layout work.

### Breaking changes

- None.

### Migration

- None.

## [v1.5.3] - 2026-08-26

### Why Upgrade

- Makes large-file editing and scrolling more responsive across macOS, iOS, and iPadOS.
- Reduces unnecessary editor, project, preview, and session-state refreshes during routine interaction.
- Adds a distraction-free focus mode while improving editor selection, project-row clarity, and accessibility context.

### Highlights

- Caches macOS viewport render snapshots and incrementally prepares syntax-highlighted lines outside the draw path.
- Adds revision-aware iOS line metadata, no-wrap width caching, and bounded formatting for large documents.
- Adds focused SwiftUI observation snapshots, preview reload measurements, and CI-exported performance results.
- Adds Focus Mode to hide secondary editor chrome without changing the open document or workspace state.

### Fixes

- Prevents the editor canvas from taking focus merely because it moved into a window.
- Improves editor accessibility with document, line, column, selection, and read-only context.
- Splits the root observer composition so supported public Xcode releases can type-check it reliably.
- Makes release appcast publication track its pull request by number and delays release-branch creation until metadata validation succeeds.

### Breaking changes

- None.

### Migration

- None.

## [v1.5.2] - 2026-08-22

### Why Upgrade

- Keeps Markdown preview body text at the same effective base size as the editor while font zoom changes.
- Adds measurable large-document performance coverage before further virtual-renderer changes.
- Improves editor rendering efficiency by caching resolved syntax colors for each configured theme.

### Highlights

- Adds 100,000-line benchmarks for typing, scrolling, selection, and viewport reload latency.
- Adds Time Profiler and Animation Hitches capture support with readable baseline trace bundles.
- Adds visual regression coverage for light and dark translucent and opaque editor surfaces.

### Fixes

- Removes the macOS preview's hidden 0.96 font-size reduction so preview text no longer drifts smaller than the editor.
- Removes an unreachable duplicate Warm Sepia toolbar theme mapping that produced a compiler warning.

### Breaking changes

- None.

### Migration

- None.

## [v1.5.1] - 2026-08-21

### Why Upgrade

- Makes Markdown preview themes more vivid, differentiated, and reliable in both light and dark mode.
- Improves project-folder opening and stabilizes the Sparkle update dependency.
- Keeps live preview and exported Markdown styling aligned across supported appearances.

### Highlights

- Adds distinct Plasma and Deep Ocean palettes and strengthens High Contrast, Warm Sepia, Nordic Light, Article, Notebook, Terminal Notes, and Developer Slate.
- Adds Ember Glow, Forest Canopy, Ultraviolet, Cobalt, and Mint Paper for a broader set of vivid, differentiated preview styles.
- Adds theme-specific heading accents, semantic color tokens, richer Markdown component styling, and live-preview/export CSS parity.
- Keeps legacy theme identifiers compatible while preventing visible theme palette collisions.

### Fixes

- Separates Neon Editorial and Nordic Light from default palette fallbacks in the affected appearance modes.
- Adds regression coverage for theme uniqueness, vivid component styling, image captions, and export parity.
- Pins Sparkle to a reproducible `2.9.5` package version to avoid missing package-product resolution.

### Breaking changes

- None.

### Migration

- None.

## [v1.5.0] - 2026-08-20

### Why Upgrade

- Makes the macOS virtual editor more dependable for selection, keyboard navigation, and tab closing.
- Restores complete editor theme customization, including canvas, text, cursor, selection, and gutter colors.
- Adds a polished code-snapshot workflow with more themes and export sizes for sharing source excerpts.

### Highlights

- Adds ten code-snapshot themes, gradient and transparent backgrounds, configurable window details, typography, padding, corners, and responsive export sizes.
- Adds an opaque editor canvas option for true theme backgrounds while retaining translucent sidebars and window chrome.
- Keeps the Markdown formatting toolbar available as a compact translucent control directly below the macOS tab bar.

### Fixes

- Aligns line numbers to the first visual row of wrapped content at every supported editor font size and line height.
- Makes Up and Down arrow navigation move the caret between visual rows, including wrapped text and viewport transitions.
- Routes Command-W from the editor to the selected tab and preserves the unsaved-changes confirmation instead of closing the window.
- Applies selected theme colors consistently to editor text, canvas, line numbers, caret, selection, marked text, and input-method text.
- Restores complete multi-line selection rendering in the virtual editor without sacrificing row virtualization performance.

### Breaking changes

- None.

### Migration

- None.

## [v1.4.6] - 2026-08-16

### Why Upgrade

- Gives Finder Quick Look previews meaningful syntax colors across more supported languages and file types.
- Keeps compact Finder previews focused on content while retaining navigation controls in the full Quick Look window.
- Makes Markdown preview controls clearer, consistently aligned, and easier to identify.

### Highlights

- Adds dedicated Quick Look highlighting for SQL, TeX, configuration files, strings files, delimited data, logs, notebooks, Dockerfiles, and Makefiles.
- Adds a post-release documentation workflow that waits for publication to settle, repairs release drift, validates the result, and creates a signed update when needed.

### Fixes

- Prevents supported Quick Look languages from falling back to mostly one-color plain text.
- Preserves correct token ranges for Unicode text containing embedded CSS or JavaScript.
- Hides Markdown controls and branding in compact Finder previews without removing them from the expanded Quick Look experience.
- Replaces loosely aligned icon-only Markdown actions with an aligned Preview, Source, and Contents control group.

### Breaking changes

- None.

### Migration

- None.

## [v1.4.5] - 2026-08-16

### Why Upgrade

- Keeps the macOS virtual editor writable across its full width after changing sidebars or Markdown preview.
- Restores line wrapping immediately when the editor viewport changes.
- Preserves fast tab switching while correcting viewport reflow.

### Highlights

- Makes the active editor viewport width authoritative for virtual-row layout and fragment caching.

### Fixes

- Prevents virtual rows from being cached using the canvas's previous width during preview and sidebar transitions.
- Stops overlay scrollbars from reserving an uneditable strip inside the editor viewport.
- Invalidates cached row fragments when their wrapping width or wrap mode no longer matches the active viewport.

### Breaking changes

- None.

### Migration

- None.

## [v1.4.4] - 2026-08-15

### Why Upgrade

- Makes the on-screen keyboard accessory reliable for touch editing on iPhone and iPad.
- Adds small editor commands that make sharing locations and cleaning lists faster.
- Preserves line wrapping through preview and sidebar layout transitions.

### Highlights

- Adds configurable Save, Find, Undo, and Redo actions before bracket tokens above the on-screen keyboard.
- Adds Copy Current Editor Reference and Sort & Deduplicate Lines commands.

### Fixes

- Restores the keyboard accessory when the software keyboard is visible, including Simulator sessions where a keyboard controller is also present.
- Prevents macOS virtual-editor width measurements from disabling line wrapping after preview or sidebar transitions.
- Keeps the table-of-contents sidebar layout transition from leaving the editor at a stale width.

### Breaking changes

- None.

### Migration

- None.

## [v1.4.3] - 2026-08-15

### Why Upgrade

- Keeps macOS editing stable while changing workspace and Brain Dump layouts.
- Makes Markdown preview actions easier to reach without crowding the main toolbar.
- Preserves full-width line wrapping while sidebars and split previews change.

### Highlights

- Moves Markdown preview export and style actions into the split preview header.
- Adds a dedicated Markdown Cards button to the Standard and Writing toolbar presets.

### Fixes

- Prevents preview-divider resizing from feeding geometry changes back into the editor while dragging.
- Restores the virtual editor's usable width after sidebar, preview, and workspace changes.
- Prevents the first editor row from drawing beneath the tab bar.
- Prevents Brain Dump from collapsing open-document text into one-character columns.

### Breaking changes
- None.

### Migration
- None.

## [v1.4.2] - 2026-08-15

### Why Upgrade

- Makes detached Markdown previews easier to read over the desktop while preserving a transparent glass appearance.
- Keeps macOS editor, sidebar, and preview surfaces visually consistent when translucency is enabled or disabled.
- Aligns build metadata across every app target for reliable Xcode Cloud archives.

### Highlights

- Adds a light frosted-glass layer to detached Markdown previews and Finder Quick Look Markdown previews.
- Uses the selected translucent window mode consistently across editor-related macOS surfaces.
- Uses ultra-thin material for macOS sidebars when window translucency is disabled.

### Fixes

- Prevents the editor canvas from reverting to a white background when translucency is disabled.
- Prevents vertical seams between editor panes in translucent mode and restores reliable line wrapping after tab or preview changes.
- Keeps app, extension, widget, App Clip, and Watch targets on one build number.

### Breaking changes
- None.

### Migration
- None.

## [v1.4.1] - 2026-08-14

### Why Upgrade

- Makes compact iPhone editor controls and document outlines easier to scan.
- Improves project navigation, structured-text workflows, and Quick Look reliability.
- Keeps every named mobile-toolbar action within reach on iPhone and iPad.

### Highlights

- Adds project-sidebar expansion persistence, lazy directory loading, adjustable text size, and improved overlay scrollers.
- Adds Typst templates and a safe plain-text-to-JSON structuring workflow.
- Keeps every named iPhone and iPad toolbar-preset action directly reachable in the horizontal toolbar.
- Adds pinch-to-zoom sizing for project-sidebar file items.

### Fixes

- Shows concise language labels such as `MD`, `JS`, and `TS` in the iPhone toolbar while preserving full picker and VoiceOver names.
- Adds subtle spacing between compact table-of-contents entries without loosening their indentation or content layout.
- Preserves document-specific outline navigation and improves Quick Look preview refresh behavior.
- Prevents WatchConnectivity background callbacks from crossing into main-actor Watch or phone state before an explicit handoff.
- Prevents iPhone toolbar construction from overflowing the Swift generic-metadata stack on device.

### Breaking changes
- None.

### Migration
- None.

## [v1.4.0] - 2026-08-12

### Why Upgrade

- Reworks macOS large-document editing around a file-backed document model and bounded live-editor virtualization.
- Removes full-document compatibility work from the per-edit path for responsive large-file editing.
- Restores reliable content installation when opening ordinary files such as the changelog.

### Highlights

- Adds a bounded virtual viewport that keeps the active editing region, scrolling, selection, and caret state responsive for large files.
- Applies UTF-16 editor mutations directly through the active document viewport instead of copying the whole document for each edit.
- Preserves encoding, line-ending, external-change, and atomic-save behavior across file-backed edits.

### Fixes

- Fixes ordinary documents opening with an empty macOS editor while the outline still showed their content.
- Prevents bounded viewport scrolling from double-counting the absolute document position.
- Preserves selections and caret positions when a live viewport is replaced.

### Breaking changes
- None.

### Migration
- None.

## [v1.3.6] - 2026-08-12

### Why Upgrade

- Restores abbreviated toolbar preset labels alongside their symbols on macOS.
- Gives the macOS Settings header an opaque, readable native appearance.
- Adds a dedicated Quick Look build scheme and hardens release metadata synchronization.

### Highlights

- Quick Look is now independently buildable and verifiable through the shared Xcode scheme.
- Release documentation tracks the current five-release timeline across localized Pages content.

### Fixes

- Prevents AppKit from collapsing toolbar preset controls to symbol-only presentation.
- Prevents Settings-window toolbar icons from blending into the content behind a transparent titlebar.

### Breaking changes
- None.

### Migration
- None.

## [v1.3.5] - 2026-08-11

### Why Upgrade

- Refines Quick Look behavior and macOS Settings sizing after the v1.3.4 appearance correction.
- Keeps release metadata, download documentation, and platform version references synchronized for the next direct-download release.
- Includes the latest post-release polish without changing the supported workflow or migration path.

### Highlights

- Improves Quick Look and Settings-window sizing behavior on macOS.
- Refreshes release documentation, download metrics, Sparkle metadata, and App Store version references.

### Fixes

- Reduces layout movement and sizing friction when working with Quick Look previews and macOS Settings.
- Keeps the release-facing documentation and published-version references aligned with v1.3.5.

### Breaking changes
- None.

### Migration
- None.

## [v1.3.4] - 2026-08-11

### Why Upgrade

- Makes Quick Look previews follow the active macOS light or dark appearance.
- Restores readable syntax contrast instead of pairing light backgrounds with white text or dark backgrounds with dark text.
- Rebuilds preview text attributes when the system appearance changes while Quick Look is open.

### Highlights

- Adds a balanced light syntax palette alongside the existing dark Neon palette.
- Keeps line numbers, headers, and source tokens in the same appearance mode as the preview surface.

### Fixes

- Removes the fixed black Quick Look controller background.
- Stops forcing the dark editor theme for every Quick Look preview.

### Breaking changes

- None.

### Migration

- None.

## [v1.3.3] - 2026-08-11

### Why Upgrade

- Restores a readable, centered syntax-language status in the macOS toolbar.
- Keeps the selected toolbar preset visible as an icon plus a concise state label instead of an icon alone.
- Uses v1.3.1 as the documented viable fallback for users comparing this correction line with an earlier release.

### Highlights

- Shows concise preset state values such as Std, Write, Dev, Git, Focus, and All directly in the toolbar.
- Keeps the full preset names and icons in the selection menu while preserving the existing keyboard and accessibility semantics.

### Fixes

- Prevents macOS from collapsing the toolbar preset control to an unlabeled symbol.
- Centers the full active language name within its sufficiently wide toolbar picker.

### Breaking changes

- None.

### Migration

- None.

## [v1.3.2] - 2026-08-11

### Why Upgrade

- Delivers the complete v1.3.1 toolbar and iPad correction set together with the final macOS Settings-window stabilization.
- Keeps the active syntax language readable as a persistent toolbar status instead of compressing it to an abbreviation.
- Removes the remaining macOS preference-window chrome movement when switching Settings tabs.

### Highlights

- Carries forward v1.3.1's visible toolbar state controls, direct preview action, and transparent iPad Markdown toolbar.
- Keeps the macOS Settings window at a fixed width while each tab uses its measured content height.

### Fixes

- Prevents macOS Settings traffic-light controls from being relaid out on every tab update.
- Centers the full active language name within its sufficiently wide macOS, iPad, and iPhone toolbar pickers.

### Breaking changes

- None.

### Migration

- None.

## [v1.3.1] - 2026-08-11

### Why Upgrade

- Corrects the toolbar and settings regressions introduced around the v1.3.0 release.
- Keeps the active language and preview state visible while separating immediate actions from option menus on macOS.
- Restores a usable, transparent Markdown formatting toolbar on iPad.

### Highlights

- Organizes macOS toolbar presets into adjacent action and state/menu zones, with a direct preview toggle alongside visible language and preview controls.
- Aligns the iPad Markdown toolbar with the iPhone interaction and Liquid Glass presentation while keeping it on the trailing editor edge.

### Fixes

- Prevents the iPad Markdown toolbar from disappearing or being placed on the wrong side of the editor.
- Removes the opaque toolbar background so editor content remains visible beneath its glass surface.
- Prevents macOS General settings cards from overlapping at narrower window widths.
- Restores the macOS language picker’s visible active-language label.

### Breaking changes

- None.

### Migration

- None.

## [v1.3.0] - 2026-08-11

### Why Upgrade

- Adds a real macOS Quick Look preview for HTML, CSS, Markdown, and source files.
- Keeps HTML and CSS syntax coloring vibrant, including CSS embedded in HTML style blocks.
- Makes Quick Look previews wrap to the available screen width and prevents macOS settings columns from overlapping.

### Highlights

- Embeds the macOS Quick Look extension in the direct app while keeping iOS and iPadOS builds platform-safe.
- Adds HTML/CSS-aware Quick Look highlighting with responsive line wrapping.
- Hardens release packaging, extension signing, and localized release documentation.

### Improvements

- Narrows Quick Look layout sizing to the available viewport so long lines do not force horizontal scrolling.
- Constrains macOS settings controls and flexible columns to avoid left/right panel overlap.

### Fixes

- Prevents the TestFlight support purchase action from reporting StoreKit as unavailable while the initial product and payment-capability check is still loading.

### Breaking changes

- None.

### Migration

- None.

## [Unreleased]

## [v1.2.6] - 2026-08-09

### Why Upgrade

- Makes everyday editor navigation faster and clearer on iPhone and iPad.
- Reduces unnecessary work while editing and saving larger documents.
- Gives assistive technologies clearer state information for toolbar controls.

### Highlights

- Adds configurable timeout controls for custom AI providers.
- Dismisses the iPhone table of contents after selecting an entry and jumps directly to its line.
- Adds viewport-scoped syntax highlighting for large programming documents.

### Improvements

- Caches Markdown list detection instead of recompiling its regular expression on every Return key press.
- Limits glyph-artifact inspection to the edited range during normal text changes.
- Applies the trailing-whitespace setting during local and remote saves.
- Exposes on/off state and contextual hints for performance, completion, wrapping, minimap, indentation, and toolbar controls.
- Refines the Liquid Glass app icon gradient.

### Fixes

- Keeps the iPhone TOC sheet from covering the destination after a heading or symbol is selected.
- Preserves line-ending normalization and file fingerprints while applying optional whitespace cleanup.

### Breaking changes

- None.

### Migration

- None.

## [v1.2.5] - 2026-08-07

### Why Upgrade

- Keeps generated and minified source files responsive by avoiding unnecessary full-document regex highlighting.
- Preserves fast, viewport-scoped syntax coloring for large JSON, HTML, and CSV documents.
- Makes large-file behavior easier to control with clear generated-file highlighting options.

### Highlights

- Adds Automatic, Full, and Off generated-file syntax highlighting modes.
- Detects common generated-source markers and very long minified lines with a bounded prefix scan.
- Extends the large-file benchmark and performance contract with HTML and minified JavaScript fixtures.
- Updates the app icon for the iOS, iPadOS, and macOS 27 Liquid Glass appearance, including the revised iOS 26 shared presentation. Thanks to [@LegalizeNukes](https://github.com/LegalizeNukes) for the new icon design.

### Fixes

- Stops stale or expensive syntax passes from being scheduled for likely generated JavaScript and similar source files.
- Keeps macOS and iOS syntax-highlight caches stable when generated-file highlighting is intentionally suppressed.

### Breaking changes

- None.

### Migration

- None.

## [v1.2.4] - 2026-08-06

### Why Upgrade
- Publishes an immutable v1.2.4 build so Sparkle and Homebrew can verify one stable release asset.
- Carries the completed macOS, iPhone Simulator, and iPad Simulator Xcode 27 build verification into the release record.
- Keeps the large-file, Markdown preview, undo, and mobile-toolbar guardrails covered by the release test suite.

### Highlights
- Adds a release-only stabilization pass with the performance budget contract and cross-platform build matrix recorded as release gates.

### Fixes
- Corrects the distribution path after the v1.2.3 asset/checksum replacement, using a new immutable release asset for updater and Homebrew validation.

### Breaking changes
- None.

### Migration
- None.

## [v1.2.3] - 2026-08-05

### Why Upgrade
- Restores Markdown document previews for saved files after the preview-navigation hardening.
- Keeps Replace All reversible without discarding the preceding edit.
- Keeps HTML editing responsive for documents around 5 MB.
- Uses the available iPhone and iPad landscape width more effectively and keeps toolbar presets aligned.
- Adds release performance-budget checks to catch regressions before shipping.

### Highlights
- Adds repeatable performance-profile capture and baseline validation to release preparation.
- Adds consequential-change previews for Replace All, AI replacements, project-wide replacements, editor clearing, and Git commits.
- Keeps the complete mobile toolbar action set reachable through presets and overflow actions.

### Fixes
- Allows the preview WebView to load its saved-document base directory while keeping navigation restricted to local preview content.
- Routes macOS Replace All through AppKit's undo-aware text-view replacement path.
- Raises the responsive HTML syntax-highlighting budget to 8 million UTF-16 code units and avoids repeating fallback updates for large documents.
- Extends iPhone and iPad landscape toolbar/content layout to the available screen width and preserves the requested iPad toolbar inset.
- Keeps Replace All and related confirmation dialogs compatible with the public Xcode release compiler.

### Issue status
- Fixed and closed: consequential-change previews (#185), Replace All undo (#182), and large HTML responsiveness (#188).
- Addressed but not fully confirmed: italic-comment alternation (#181) remains font- and platform-sensitive and should not be considered conclusively resolved without reporter confirmation.

### Breaking changes
- None.

### Migration
- None.

## [v1.2.2] - 2026-08-04

### Why Upgrade
- Keeps project previews and syntax styling stable while working in the editor.
- Makes the active toolbar preset easier to identify without adding fragmented controls.

### Highlights
- Shows the selected toolbar preset with its icon, compact name, and a matching visual tint on macOS and iPadOS.
- Groups related toolbar actions more consistently and removes redundant automatic-toolbar copies.

### Fixes
- Stops Markdown project cards from rebuilding when toolbar preset or layout changes reattach the card view.
- Prevents italic comments from alternating between regular and italic while typing on macOS.

### Breaking changes
- None.

### Migration
- None.

## [v1.2.1] - 2026-08-02

### Why Upgrade
- Adds platform-optimized toolbar presets with compact symbols and consistent controls across macOS, iPadOS, and iOS.
- Makes toolbar and project workflows easier to configure from settings, including standard, focused, developer, review, and complete presets.
- Restores the transparent iOS status-bar composition while preserving the existing editor and preview layout.

### Highlights
- Adds compact preset labels on macOS and iPadOS while keeping iPhone toolbar space icon-first.
- Adds clearer toolbar customization and project-sidebar actions for everyday editing workflows.

### Fixes
- Removes the verbose “Toolbar Preset” label from the compact toolbar surface without removing its accessibility label or help text.
- Repairs the iOS status-bar/navigation-surface regression introduced after v1.1.1.

### Breaking changes
- None.

### Migration
- None.

## [v1.2.0] - 2026-07-31

### Hero Screenshot
- ![v1.2.0 hero screenshot](docs/images/readme-hero-macos-light.png)

### Why Upgrade

- Keeps the editor responsive while projects with large PDF and PNG collections are indexed.
- Makes PDF project cards appear quickly and loads expensive thumbnails only for visible cards.
- Reduces unnecessary project-preview and sidebar work when those surfaces are not shown.

### Highlights

- Adds automatic PDF and PNG preview workflows with persistent PDF highlights and attached Markdown notes.
- Adds Markdown and PDF project card previews with lazy PDF artwork and responsive iPhone/iPad controls.
- Adds iPhone/iPad double-tap tab closing while preserving unsaved-change confirmation.

### Fixes

- Moves PDF card metadata and artwork work off the main actor with bounded background concurrency.
- Prevents hidden card previews from rebuilding when the project index changes.
- Avoids repeated large project-tree and preview-signature allocations during sidebar updates.

### Breaking changes

- None.

### Migration

- None.

## [v1.1.1] - 2026-07-30

### Why Upgrade
- Keeps the Markdown project card overview stable until a Markdown file is actually saved or changed on disk.

### Fixes
- Stops unrelated project-folder events from rebuilding every Markdown preview card.

### Breaking changes
- None.

### Migration
- None.

## [v1.1.0] - 2026-07-29

### Why Upgrade
- Makes tab switching and first syntax feedback responsive in large workspaces.
- Adds a project-wide Markdown overview for finding documents without opening each file.
- Polishes preview, layout, AI, and cross-platform editor workflows for the 1.1 release.

### Highlights
- Adds Markdown card grid/stack previews with excerpts, headings, images, file status, sorting, and the active-document indicator.
- Adds reusable Writing, Code, Markdown, and Review editor presets with preview controls and separate-window support.
- Adds saved AI chat improvements, structured Markdown responses, and clearer context and activity states.

### Fixes
- Keeps tab selection persistence lightweight by avoiding security-scoped bookmark generation on the interaction path.
- Prioritizes visible-range programming-language highlighting while coalescing expensive full-document passes.
- Invalidates formatting changes synchronously so bold/italic and Markdown heading emphasis remain stable while editing.

### Breaking changes
- None.

### Migration
- None.

## [v1.0.2] - 2026-07-28

### Why Upgrade
- Makes pane resizing easier to discover and control across the editor, previews, table of contents, and project sidebar.
- Keeps Markdown previews readable as their window width changes, including long lines and code blocks.
- Delivers a more consistent translucent editing surface across split panes and resize affordances.

### Highlights
- Adds a consistent 11-point resize hit target with cursor feedback and accessible adjustment actions across macOS panes.

### Fixes
- Removes persistent resize overlays and divider artifacts after a drag ends, and aligns translucent resize surfaces with the editor background.
- Prevents Markdown preview content from overflowing its pane by wrapping long lines and fenced code without changing the source document.

### Breaking changes
- None.

### Migration
- None.

## [v1.0.1] - 2026-07-27

### Why Upgrade
- Improves the AI assistant, saved chat workflow, and cross-platform status surfaces for a more dependable 1.0 experience.

### Highlights
- Adds persistent saved AI chat sessions with restore, delete, and new-chat controls while keeping credentials and editor content private.
- Adds German and Simplified Chinese localization for the current editor, AI, updater, menu-bar, and Apple Watch surfaces.
- Adds localized Neon Pulse Watch status and delivery feedback, including retry and inbox states.

### Fixes
- Prevents stale asynchronous AI and Watch state updates from replacing newer UI state during transitions.
- Keeps release metadata, localized resources, and the GitHub-hosted distribution path aligned for patch releases.

### Breaking changes
- None.

### Migration
- None.

## [v1.0] - 2026-07-27

### Why Upgrade
- Delivers a stable 1.0 editor and preview experience for everyday documents as well as large HTML files, without sacrificing responsive tab, preview, or Markdown workflows.

### Highlights
- Adds independently resizable macOS Markdown, HTML, and SVG preview panes that open at a useful reading width and retain their chosen size per window.
- Makes HTML previews adapt legacy fixed-width tables, images, and inline dimensions to the available preview width while preserving the source document.
- Makes plain-text-to-Markdown conversion report section progress, use a size-aware time allowance, and request bounded Apple Intelligence conversion plans for reliable completion.

### Fixes
- Removes the persistent dark preview-divider artifact and aligns translucent line-number surfaces with the editor pane.
- Keeps large HTML documents responsive by avoiding expensive full-document syntax/layout work, current-line overlays, and line-number rendering when Responsive mode is active.
- Keeps Markdown conversion feedback below the tab bar, with cancellation and clear timeout or incomplete-response errors.

### Breaking changes
- None.

### Migration
- None.

## [v0.9.9] - 2026-07-26

### Why Upgrade
- Keeps the Neon Pulse watchOS bundle compatible with current Xcode and watchOS simulator validation.
- Makes the GitHub-hosted macOS archive select the installed Developer ID provisioning profile deterministically.
- Keeps release metadata and the signed release path aligned for repeatable notarized distribution.

### Highlights
- Removes an obsolete duplicate watch app icon asset that could be reported as an unassigned child during watchOS builds and device installation.

### Fixes
- Cleans the watch app asset catalog so the paired iPhone and Apple Watch release products use a valid icon payload.

### Breaking changes
- None.

### Migration
- None.

## [v0.9.8] - 2026-07-25

### Why Upgrade
- Makes advanced editing workflows dependable again across document sizes: syntax highlighting, previews, the minimap, the table of contents, and project navigation now remain available together without persistent oversized scrollbars.
- Turns external-change and text-encoding status into actionable controls, with recent sync activity, timestamps, encoding, byte-order-mark, and line-ending choices available directly from the status bar.
- Replaces placeholder starter snippets with a shared catalog of practical, language-specific templates that can be customized once and used consistently from the editor and Settings.

### Highlights
- Adds stronger code-editing assistance with completion controls, built-in snippets, automatic bracket, quote, tag, and Markdown-list continuation, expanded theme customization, and clearer keyboard-driven actions.
- Expands Markdown conversion into a source-preserving review flow for selections or complete documents, including emphasis, links, autolinks, tables, cancellation, malformed-output handling, and multilingual or large input.
- Makes encoding changes explicit and recoverable with immediate Save Using transcoding, BOM-aware session persistence, and Save, Compare, or Cancel choices when an externally changed document still has local edits.
- Shows Markdown table-of-contents hierarchy through indentation and typographic weight instead of source-level `#` prefixes.

### Fixes
- Restores timely HTML syntax highlighting on macOS Sequoia and keeps viewport-based highlighting responsive for large HTML documents.
- Restores Markdown, HTML, and SVG preview availability together with reliable minimap and table-of-contents updates after document, tab, toolbar, and sidebar transitions.
- Uses the same thin, automatically fading overlay scrollbars in the editor, previews, table of contents, and project sidebar on macOS.
- Separates shared-file sync history from Git state and keeps the ten latest external changes available without mislabeling them as repository changes.
- Hardens release preparation, GitHub-hosted notarization, asset verification, Sparkle publication, and Homebrew handoff against moving `main`, authentication delays, and transient GitHub API failures.

### Breaking changes
- None.

### Migration
- None.

## [v0.9.7] - 2026-07-24

### Why Upgrade
- Makes macOS document opening, session restoration, preview changes, and external refreshes safer on current macOS releases by avoiding synchronous TextKit and AppKit layout work during a document transition.
- Preserves the editor context after a document transition—line numbers, minimap, caret position, scroll position, and visible source—without asking AppKit to lay out the editor while it is already tracking a layout pass.

### Highlights
- Coalesces the final editor refresh into one post-layout operation, keeping document changes responsive while the source pane, preview, sidebar, line numbers, and minimap settle together.

### Fixes
- Prevents the macOS AppKit layout-observation crash reported during document installation and restoration on macOS 27 beta.
- Cancels stale display refresh work from an earlier document transition so it cannot update the active editor after a newer document has taken its place.
- Aligns the macOS Settings content translucency with the editor's chrome-and-pane surface composition, keeping controls readable in every translucency mode.

### Breaking changes
- None.

### Migration
- None.

## [v0.9.6] - 2026-07-23

### Why Upgrade
- Restores each macOS editor window at its own last-used size and position without briefly showing the smaller fallback window first.
- Makes the larger first-launch window size a fallback only; once you resize a window, that exact visible frame is retained for the next launch.

### Highlights
- When several editor windows were open, macOS now restores their individual frames after you choose whether to reopen all windows or only the first.

### Fixes
- Saves editor-window frames directly from AppKit move and resize notifications instead of relying on a replaceable SwiftUI window delegate.
- Ignores frames that no longer intersect an attached display, so a disconnected monitor cannot reopen the editor off-screen.

### Breaking changes
- None.

### Migration
- None.

## [v0.9.5] - 2026-07-23

### Why Upgrade
- Converts plain text to a reviewable, source-preserving Markdown proposal using Apple Intelligence or an explicitly configured AI provider, with cancellation and a 30-second safety limit.
- Makes text encoding a deliberate document setting: detect, reopen, and save UTF-8/BOM, UTF-16, common Windows, ISO, and Mac encodings without silently changing the file format.
- Polishes the editor across windows and devices with independent window state, natural-language completion for Markdown and text, and clearer Markdown and snapshot workflows.

### Highlights
- Adds the focused Welcome Tour and professional What’s New page, including shared-file sync guidance, essential editor setup, and expandable advanced settings.
- Adds a compact Code Snapshot workspace with adaptive, full-image previews on iPhone and iPad, translucent surfaces, and explicit `.png` export names.
- Makes Markdown formatting controls stay below document tabs and within the editor pane, while preserving preview and sidebar boundaries.

### Fixes
- Keeps separate editor windows independent so cursor, selection, tabs, and document state do not follow activity in another window.
- Completes a window close after choosing Don’t Save, preserves restored macOS window sizes, and keeps text selection usable after switching tabs.
- Improves HTML highlighting on supported macOS versions and hardens Markdown conversion feedback when Apple Intelligence or a configured provider is unavailable, slow, or returns an invalid response.

### Breaking changes
- None.

### Migration
- None.

## [v0.9.4] - 2026-07-22

### Why Upgrade
- Adds a lightweight shared-file sync experience: when iCloud Drive, a network folder, or another app updates an open file, clean tabs refresh automatically while unsaved edits remain protected by the existing review flow.
- Keeps tab switching and minimap scrolling responsive, and automatically reveals a newly opened or selected tab when the tab strip is crowded.
- Separates Sparkle from App Store builds and strengthens the GitHub release path for reliable package resolution and Homebrew Cask delivery.

### Highlights
- Open documents now use event-driven file presentation with coalesced metadata checks instead of selection-time polling, so changes delivered from another device through iCloud Drive or network storage can appear without reopening the tab.
- External sync progress, completion, and review-needed states appear in the editor status area for one or multiple tabs; the shared storage remains the transport and Neon Vision Editor supplies open-tab refresh and conflict protection.
- GitHub-hosted releases can prepare the Homebrew Cask update branch with a GitHub App token and provide a direct pull-request link in the workflow summary.

### Fixes
- Preserves cursor, selection, source viewport, and minimap state when a clean document refreshes in place, including inactive tabs and Markdown preview sources.
- Never replaces a dirty buffer after an external change; the existing Keep Local, Reload from Disk, and Compare actions remain authoritative.
- Removes broad tab-state publication and filesystem checks from ordinary tab selection, and reduces minimap work during editor scrolling.
- Gives file tabs stable scroll targets so hidden selected tabs are revealed with only the minimum required horizontal movement.
- Adds visible project-sidebar refresh feedback on macOS, iOS, and iPadOS.
- Gives the direct and App Store app targets independent build phases so only direct GitHub macOS builds link Sparkle, while App Store Connect builds remain updater-free on macOS, iOS/iPadOS, and visionOS.
- Commits the shared Swift package resolution required when Xcode Cloud automatic dependency resolution is disabled.

### Breaking changes
- None.

### Migration
- None.

## [v0.9.3] - 2026-07-21

### Why Upgrade
- Fixes macOS wrapped source text being clipped at the preview boundary after tab, sidebar, or preview changes.
- Restores native AppKit source-pane reflow without horizontal movement while Line Wrap is enabled.
- Removes updater code paths that produced unreachable-code diagnostics in current Xcode builds.

### Highlights
- Wrapped macOS editors now let TextKit follow the width allocated by the SwiftUI split layout.

### Fixes
- Removes transition-time text-view width and frame overrides that could retain a stale source-pane width.
- Keeps Sparkle isolated to macOS while preserving the non-macOS updater branch.
- Updates the macOS wrap regression test to verify native viewport width tracking instead of forced document geometry.

### Breaking changes
- None.

### Migration
- None.

## [v0.9.2] - 2026-07-21

### Why Upgrade
- Makes macOS editor scrolling responsive again by removing unnecessary TextKit layout and display work from ordinary scroll updates.
- Keeps editor display refreshes focused on actual geometry changes, preserving reliable text rendering after tab and Markdown preview changes.

### Highlights
- Retains the existing per-tab cursor, viewport, minimap, and iPad keyboard-restoration behavior from v0.9.1.

### Fixes
- Avoids forcing full TextKit layout while publishing minimap viewport updates during macOS scrolling.
- Avoids invalidating the editor display on every scroll-position change while continuing to refresh after size changes and document installation.

### Breaking changes
- None.

### Migration
- None.

## [v0.9.1] - 2026-07-21

### Why Upgrade
- Makes file opening and tab switching on macOS stable again: text, line numbers, cursor, and minimap no longer jump to an incorrect position.
- Restores each document at its own saved cursor location without carrying selection or viewport state into another file.
- Keeps iPad tab changes passive, so the keyboard appears only after deliberately entering the editor.

### Highlights
- The editor now distinguishes a tab from the document resource it currently represents, including when an empty tab is reused for a project-sidebar file.

### Fixes
- Preserves AppKit's ruler-aware horizontal origin instead of resetting it to zero, preventing content from rendering beneath line numbers after a transition.
- Cancels stale large-file installation work when a tab is repurposed, and removes delayed selection restoration that could race with the active document.
- Removes Swift concurrency diagnostics from the lock and deferred UI callbacks used by session restoration and the macOS editor.

### Breaking changes
- None.

### Migration
- None.

## [v0.9.0] - 2026-07-20

### Why Upgrade
- Restores reliable raw HTML syntax highlighting on macOS Sequoia and adds focused Sequoia regression coverage for HTML and representative editor languages.
- Adds recognition and structured inspection for Apple crash reports and common plain-text crash and log files, making causes, exceptions, and termination details easier to identify.
- Improves preview and editor reliability across current Apple platforms, including dark HTML previews and iOS builds with newer Xcode toolchains.

### Highlights
- Added a structured crash-report summary with emphasized exception, termination, signal, and faulting-thread details while preserving the original report text.
- Detects common crash and log content in `.txt` files as well as dedicated crash-report extensions, with dedicated syntax highlighting and parsing support.
- HTML preview now keeps author-provided CSS, colors, backgrounds, and local assets while supplying readable defaults when a document does not define them.

### Fixes
- Fixed raw HTML source highlighting initialization on macOS Sequoia and guarded syntax attribute ranges during live edits.
- Extracted complex SwiftUI status and file-drop overlays so iOS Simulator builds do not exceed the compiler type-checking limit on current Xcode runners.
- Added portable build-matrix failure reporting and expanded lightweight Sequoia syntax checks for Swift, HTML, JSON, Markdown, TypeScript, Python, YAML, CSS, XML, and crash logs.

### Breaking changes
- None.

### Migration
- None.

## [v0.8.9] - 2026-07-18

### Why Upgrade
- Delivers a major Project Sidebar redesign with a clearer Files/Search/Git/Terminal rail, a visible Git change count, and compact, scannable change rows.
- Reworks Markdown presentation across macOS, iPhone, iPad, and visionOS with a contextual formatting toolbar, compact phone control, improved preview controls, and more reliable rendered content.
- Makes unusually large documents predictable: responsive loading begins early, while files at or above 100 MB open as a safe, read-only partial preview instead of exhausting editor memory.

### Highlights
- Redesigned the Project Sidebar navigation as a single glass rail and upgraded Git changes with status icons, state chips, path context, and focused per-file actions.
- Added a Markdown formatting surface with direct inline controls, heading selection, lists, quote/code tools, structural actions, and platform-appropriate compact presentation.
- Improved Markdown, HTML, and SVG preview workflows, including explicit preview visibility controls, more resilient local image handling, richer Markdown styling, and compact iPhone preview settings.
- Added pinch-to-zoom font sizing for touch devices and the macOS trackpad, while retaining the existing editor font-size controls.

### Fixes
- Keeps the Markdown formatting control below tabs while overlaying the actual editor surface rather than creating a separate opaque host row.
- Improves minimap activation, viewport synchronization, and draggable marker behavior after tab switches and on large documents.
- Avoids full-file allocation for 100 MB or larger documents; partial previews are clearly labeled and cannot overwrite their original source.
- Reduces preview refresh churn and hardens intermediate Markdown formatting changes so toolbar actions do not destabilize syntax presentation or preview state.
- Makes updater staging retries use a fresh temporary directory after a partial copy, avoiding duplicate-app failures during an update.
- Fixes a macOS AppKit layout crash while typing in a new document and prevents identical unsaved drafts from being restored as duplicate tabs after a crash.

### Breaking changes
- Files at or above 100 MB now open as a read-only partial preview containing the first 4 MB. Split or reduce the source file before editing it in Neon Vision Editor.

### Migration
- None.

## [v0.8.8] - 2026-07-17

### Why Upgrade
- Makes the code minimap populate reliably after switching tabs and shows a draggable viewport marker without waiting for a scroll.
- Reduces unnecessary session and draft writes while editing, helping larger workspaces stay responsive.
- Adds a focused editor setup step and clear release-session guidance in the Welcome Tour.

### Highlights
- Added aligned, commonly used editor controls to the Welcome Tour: line wrap, line numbers, current-line highlighting, and matching-bracket highlighting.

### Fixes
- Prevented empty loading snapshots from being reused by the minimap, and publishes an initial estimated viewport before full TextKit layout completes on macOS.
- Uses descriptive headings for individual What’s New items instead of generic numbered update labels.

### Breaking changes
- None.

### Migration
- None.

## [v0.8.7] - 2026-07-15

### Why Upgrade
- Restores reliable macOS editor rendering, mouse placement, and selection after loading a document or changing sidebar and window geometry.
- Adds drag-to-reorder tabs on macOS, including clear before/after placement feedback.
- Upgrades the macOS sidebar terminal to a real PTY-backed shell for interactive command-line workflows.
- Makes tab switching and reordering more responsive, with a persistent blue marker for the active tab and a yellow marker for the previously selected tab.

### Highlights
- Added native macOS PTY sessions with terminal resize, Ctrl-C, Ctrl-D, restart, bounded scrollback, and project-directory support. ANSI/VT rendering remains tracked separately.
- Added Copy Diagnostics details for OS version and safe editor performance settings, without exposing document content or paths.
- Added a macOS preference to show or hide the Welcome Tour menu-bar shortcut.

### Fixes
- Kept normal documents on contiguous TextKit layout and refreshes their display after document transitions, preventing blank editor content and failed mouse hit testing.
- Limits full TextKit invalidation to small documents; larger files refresh only the visible range to protect editor responsiveness.
- Added before/after tab drop handling with an insertion marker, and regression coverage for tab ordering and selection preservation.
- Defers session bookmarks, dirty-draft snapshots, and dirty-file conflict checks until after the selected editor is visible; adjacent no-op drops no longer invalidate tab state.
- Improved TypeScript syntax highlighting for user-defined types, typed arrow functions, and function calls.
- Keeps support prompts usable in compact windows by scrolling their content while keeping actions available.
- Ensures updater, settings, help, and support commands dismiss conflicting transient sheets before presenting.

### Breaking changes
- None.

### Migration
- None.

## [v0.8.5] - 2026-07-08

### Why Upgrade
- Fixes TestFlight crash reports tied to macOS window restoration callbacks and AppKit delegate forwarding during close/restore flows.
- Restores reliable macOS editor text rendering after file load, sidebar toggles, window focus changes, and older macOS layout refreshes.
- Expands TypeScript syntax highlighting so modern TypeScript files keep imports, decorators, utility types, async arrows, and property access readable.

### Highlights
- Hardened the macOS editor and window lifecycle paths while keeping iOS and iPadOS builds unchanged.
- Added broader TypeScript highlighting coverage with regression tests for decorators, type utilities, async functions, readonly properties, and property access.

### Fixes
- Removed unsafe generic `NSWindowDelegate` forwarding from the macOS close-confirmation bridge and explicitly forwards restoration callbacks instead.
- Coalesced macOS text-view display refreshes onto the next main-runloop turn so layout invalidation does not run inside AppKit layout observation.
- Refreshed visible editor glyph display after geometry and app/window activation changes to avoid blank text after sidebar or focus transitions.

### Breaking changes
- None.

### Migration
- None.

## [v0.8.4] - 2026-07-06

### Why Upgrade
- Improves day-to-day editor interaction with toolbar hover labels, stronger find-panel focus, VIM arrow-key navigation, and a more useful macOS sidebar terminal.
- Hardens Markdown preview, custom AI endpoint validation, and GitHub Pages deployment so common user workflows are less likely to fail during active editing or release updates.
- Stabilizes macOS compatibility follow-up for tab hit testing, release metadata, and post-0.8.3 App Store review cleanup.

### Highlights
- Added hover labels for toolbar buttons, improved find-panel typing focus and contrast, and expanded VIM normal-mode movement to physical arrow keys.
- Upgraded the macOS sidebar terminal from single-command execution to a persistent sidebar shell session for common git, npm, node, and docker-style commands.
- Serialized GitHub Pages deployments so fast successive pushes do not cancel or race active Pages publishes.

### Fixes
- Fixed custom AI provider validation so localhost endpoints can be used intentionally while public remote endpoints still require HTTPS.
- Coalesced Markdown preview reloads to reduce redundant refreshes during active typing and avoid avoidable WebView churn.
- Stabilized the sidebar terminal shell startup by avoiding interactive-shell assumptions in the pipe-backed implementation.
- Restored reliable macOS 15 tab mouse hit testing and kept release/download metadata fresh for the 0.8.4 release line.

### Breaking changes
- None.

### Migration
- None.

## [v0.8.3] - 2026-07-02

### Why Upgrade
- Fixes the Apple Vision Pro Settings entry path reported during App Store review and hardens settings presentation on first launch.
- Expands Markdown preview compatibility with GitHub Flavored Markdown, safer re-rendering, and syntax-colored code blocks.
- Polishes macOS Settings sizing, translucency, and theme controls while keeping iPad editor and preview text sizes aligned.

### Highlights
- Added GitHub Flavored Markdown as the default preview mode while keeping CommonMark compatibility available.
- Added Markdown code-block language controls and syntax highlighting with theme-aware, higher-contrast colors.
- Enabled line wrap by default for new installs across supported platforms while preserving existing user preferences.
- Reduced editor/preview update overhead so Markdown edits and preview refreshes stay responsive during active typing.
- Required HTTPS for custom AI provider endpoints to keep user-configured network integrations on secure transports.

### Fixes
- Fixed Markdown preview crashes when editing heading markers, changing fenced-code language state, or re-rendering malformed intermediate Markdown.
- Fixed Markdown preview text sizing on iPad so preview text tracks the editor font size instead of rendering noticeably larger.
- Fixed first-open Settings placement and macOS Settings window sizing so theme controls, preview cards, and Markdown Preview settings fit without clipping.
- Restored translucent Settings surfaces in translucent mode and kept vibrant syntax colors distinct from code-block backgrounds.

### Breaking changes
- None.

### Migration
- None.

## [v0.8.2] - 2026-06-29

### Why Upgrade
- Improves visionOS settings with a compact two-pane layout, clearer categories, and less wasted space.
- Fixes visionOS toolbar placement and spacing so actions use the available window width more predictably.
- Refines macOS translucent sidebars and resize handling so editor chrome feels cleaner while preserving usable resize hit areas.

### Highlights
- Reworked visionOS Settings into a narrow category rail and detailed form sections for General, Editor, Appearance, Toolbar, AI, Remote, Shortcuts, and Diagnostics.
- Added compact toolbar settings outside General so long toggle lists no longer create large gaps in the main settings view.
- Tuned macOS sidebar/tab transitions and translucent backgrounds for a smoother editor/sidebar boundary.

### Fixes
- Fixed clipped visionOS welcome controls, blank visionOS app icon metadata, toolbar alignment, and settings backgrounds.
- Fixed macOS sidebar resize cursor behavior by keeping the resize hit zone usable while hiding visible divider rails.
- Fixed right-sidebar tab bar transition behavior so the fade is only active when a sidebar is visible.

### Breaking changes
- None.

### Migration
- None.

## [v0.8.1] - 2026-06-27

### Why Upgrade
- Hardens iPadOS App Store builds by keeping terminal and shell-execution entry points macOS-only, so iPadOS remains a text editor and previewer without code execution.
- Adds a GitHub-only release workflow that can create and publish the release tag, ZIP, DMG, checksums, and release notes from GitHub without local release commands.
- Fixes iPad editor layout issues so the toolbar uses the available editor width and no-wrap Markdown editing can scroll horizontally beside the preview.

### Highlights
- Added a manual GitHub release workflow with dry-run support, secret preflight checks, draft-before-publish release handling, asset verification, SHA256 checksums, and post-release workflow dispatches.
- Added release metadata gates so release docs, README status, project version metadata, and the Welcome Tour What's New page are checked before GitHub release builds.
- Added dedicated SVG and HTML preview panes, including passive HTML rendering inside Markdown preview, with preview coordination moved out of the main content view.
- Split file preview coordination into dedicated preview files and added SVG and HTML web previews beside the source editor.
- Refined iPad top chrome so the editor toolbar fills the available width dynamically while keeping compact controls usable.
- Hardened iPadOS App Store builds by keeping terminal and shell-execution entry points macOS-only.

### Fixes
- Fixed SVG preview rendering so previews fit the pane without adding an extra dark background block.
- Fixed Markdown preview split mode on iPad so no-wrap editor text is horizontally scrollable instead of clipped.
- Fixed iPad toolbar spacing so actions use the full editor toolbar area instead of staying compressed.
- Fixed HTML and SVG preview split visibility so supported preview files can render beside the original source.
- Removed iPadOS-visible terminal affordances from toolbar/help surfaces so the iPad app remains a text editor and previewer without code execution.

### Breaking changes
- None.

### Migration
- None.

### Issues
- None.

## [v0.8.0] - 2026-06-23

### Why Upgrade
- Restores macOS 15 tab bar mouse hit-testing so tabs can be selected and closed normally.
- Fixes macOS translucent editor startup rendering so line numbers no longer appear on a white strip.
- Improves the Welcome Tour release page layout and reduces lightweight completion-trigger allocation while typing.

### Highlights
- Added Xcode Cloud/App Store release runbook and preflight checks for the 0.8.0 release path.
- Kept macOS 26+ tab strip edge fades while skipping the SwiftUI mask on pre-26 macOS where it can intercept tab clicks.
- Updated the Welcome Tour release summary for current App Store-facing changes.

### Fixes
- Fixed macOS 15 tab switching and close-button clicks by avoiding the tab strip fade mask on pre-26 macOS.
- Fixed translucent macOS line-number ruler startup rendering so the ruler stays transparent when the editor background is transparent.
- Fixed the macOS Welcome Tour "What's New" layout so release cards no longer clip or leave stale content at the left edge.
- Reduced completion-trigger scan allocation by checking UTF-16 code units instead of creating one-character substrings.

### Breaking changes
- None.

### Migration
- None.

### Issues
- [#150](https://github.com/h3pdesign/Neon-Vision-Editor/issues/150) `[Bug]: Cannot switch between or close tabs with mouse`

## [v0.7.9] - 2026-06-17

### Why Upgrade
- Adds OpenCode Go as an optional AI completion provider with secure Keychain token storage and a configurable model id.
- Adds a custom OpenAI-compatible provider so compatible hosted or local endpoints can be used for completion.
- Reduces unnecessary completion work by skipping model-backed suggestions in obvious comment and string contexts.
- Makes caret status updates cheaper across macOS, iOS, and iPadOS by avoiding temporary prefix-string allocation while preserving UTF-16 editor offsets.
- Updates Xcode project metadata for current Xcode Cloud and release signing expectations.

### Highlights
- Added OpenCode Go (OpenCode Zen) using the shared OpenAI-compatible chat completions client and the deepseek-v4-flash default model.
- Added Settings controls for selecting OpenCode Go, storing its API token, and configuring the OpenCode model id.
- Added a custom OpenAI-compatible provider with user-configured base URL, model, and optional API key, grouped in its own Settings section.
- Added AI Activity Log diagnostics for failed or empty provider responses, including HTTP status and finish reason, so silent fallbacks are now visible.
- Added shared completion heuristics for comment/string detection and regression coverage for local completions and caret position calculations.
- Added Xcode Cloud manifest metadata and aligned project/scheme upgrade metadata with Xcode 27.
- Enabled recommended deployment target build settings and App Group registration across release-related targets.

### Fixes
- Fixed avoidable AI completion requests when the caret is inside comments or unfinished string literals.
- Fixed caret status calculation paths doing extra string allocation during frequent selection and edit updates.
- Fixed OpenCode Go token lookup so inline completion can use saved Keychain credentials even when Settings state has not been loaded in the active window.
- Fixed release project metadata so App Clip, test, app, and share-extension targets use recommended platform deployment targets consistently.

### Breaking changes
- None.

### Migration
- None. Existing provider selection and stored API keys are unchanged; OpenCode Go and custom providers are opt-in.

### Issues
- [#151](https://github.com/h3pdesign/Neon-Vision-Editor/issues/151) `[Feature]: Support OpenCode Go for an AI Provider`

## [v0.7.8] - 2026-06-11

### Why Upgrade
- Fixes iPhone and iPad editor behavior when line wrap is disabled so long lines continue horizontally instead of clipping at the right edge.
- Makes line wrap the default on fresh iPhone installs while preserving existing user preferences and keeping iPad/macOS defaults unchanged.
- Restores live cursor position updates in the status bar when editing, moving the caret, or jumping between lines.
- Prevents macOS Settings content from scrolling underneath the native preference toolbar.
- Makes GitHub release builds more deterministic by preserving the selected Xcode toolchain and preferring stable Xcode installations.

### Highlights
- Enforced horizontal scrollable content width for the iOS/iPadOS native editor in no-wrap mode.
- Added iOS/iPadOS caret position publishing for edit, selection, large-file install, and programmatic navigation paths.
- Aligned macOS cursor column reporting with the existing 1-based status bar display.
- Hardened local and GitHub release workflows so the selected Xcode installation persists through build and notarization steps.

### Fixes
- Fixed no-wrap text being cut off on iPhone and iPad instead of allowing horizontal scrolling.
- Fixed the cursor status staying at `Ln 1, Col 1` on iPhone after caret movement.
- Fixed programmatic line jumps not always refreshing the cursor status immediately.
- Fixed macOS Settings content scrolling underneath the native preference toolbar icons.
- Fixed release scripts losing `DEVELOPER_DIR` after Xcode selection and added bounded retries for Xcode asset-compiler transients.

### Breaking changes
- None.

### Migration
- None. Existing line wrap preferences remain respected.

## [v0.7.7] - 2026-06-08

### Why Upgrade
- Improves iPad Welcome Tour spacing so the What's New cards, page dots, and navigation buttons sit closer together in compact form sheets.
- Makes iPad Find & Replace more compact and visually consistent by removing redundant inner panel surfaces and tightening field, option, and action spacing.
- Cleans up iPhone sidebar density and translucent sheet presentation for table-of-contents and project navigation.

### Highlights
- Rebalanced Welcome Tour form-sheet geometry on iPad with smaller footer controls, iPad-specific sheet heights, and a lighter bottom fade.
- Tightened iPad Find & Replace sheet width, height, internal padding, picker width, and action button typography.
- Made compact iOS table-of-contents rows narrower with reduced marker, indent, horizontal padding, and row inset values.
- Switched compact iOS table-of-contents and project sidebar sheets to translucent backgrounds with hidden navigation bar backgrounds.

### Fixes
- Fixed excessive empty space between Welcome Tour cards and footer buttons on iPad form sheets.
- Fixed iPad Find & Replace showing stacked inner and outer panel backgrounds instead of a single translucent sheet surface.
- Fixed iPad Find & Replace wasting space around fields, toggles, scope selection, and action buttons.
- Fixed compact iPhone table-of-contents rows being too wide and visually heavy.
- Fixed compact iOS sidebar sheet headers appearing as solid white bars over translucent sidebar content.

### Breaking changes
- None.

### Migration
- None. Existing sidebar, search, and Welcome Tour state is reused.

## [v0.7.6] - 2026-06-07

### Why Upgrade
- Fixes Markdown preview clipping on iPhone by tightening compact preview controls and adding regression coverage for constrained preview widths.
- Stabilizes Swift editor scrolling when bold keywords, current-line highlighting, matching-bracket highlighting, and line wrapping settings interact.
- Improves macOS Settings by making the window user-resizable and reorganizing dense editor/theme controls into cleaner, scroll-safe sections.

### Highlights
- Added configurable status bar items for cursor position, line count, word count, encoding, line endings, indentation, selection size, file size, Git branch/changes, and Markdown preview theme.
- Reworked the macOS Themes settings tab into balanced cards with integrated theme preview, theme selection, theme colors, formatting, and Markdown preview controls.
- Added Markdown preview theme audit coverage and compact clipping fixtures for iPhone-sized layouts.
- Added localization audit coverage for settings/status bar strings.
- Added a manual release QA checklist covering Markdown preview themes, editor overlays, Settings resize behavior, status bar density, and project sidebar spacing.

### Fixes
- Fixed iPhone Markdown preview theme content and control cards being clipped in compact layouts.
- Fixed macOS editor flicker and disappearing text while scrolling Swift code with bold keywords, current-line highlighting, matching-bracket highlighting, and line wrap combinations.
- Fixed macOS Settings layout overflow by enabling resize behavior and using scroll-safe content when the user reduces the window size.
- Fixed project sidebar disclosure icon alignment and nested row spacing so outer and inner project items use consistent gaps.
- Fixed release preflight behavior so older release tags are not blocked by newer README metric expectations.
- Tightened Markdown PDF/export guardrails and regression coverage for compact preview rendering.

### Breaking changes
- None.

### Migration
- None. Existing editor, status bar, theme, and Markdown preview preferences are reused.

## [v0.7.5] - 2026-06-04

### Why Upgrade
- Improves toolbar customization on iPhone and iPad by making custom icon slots match the selected visible toolbar action count.
- Adds a 7-action toolbar density option for iPhone layouts that have room for more than five actions without forcing the 8-action scroll-heavy layout.
- Restores iPad toolbar settings behavior so visible actions respond to the configured toolbar count and custom icon selection.

### Highlights
- Added dynamic custom toolbar icon selection for 4, 5, 6, 7, 8, 10, or all visible actions.
- Added focused regression coverage for toolbar action limits, custom action ordering, and iPad-style custom filtering.
- Added release performance smoke measurements for 100k-line and 250k-line large-file sample generation.
- Added a draggable code minimap viewport marker so dragging the marker scrolls the editor to the matching document position.
- Improved current-line and matching-bracket visibility on macOS with draw-time overlays that stay synced with caret movement.

### Fixes
- Fixed custom toolbar icon selection being capped at 5 even when more visible actions were configured.
- Fixed iPad toolbar customization settings not affecting the visible toolbar action row.
- Fixed the macOS minimap marker appearing as a native scrollbar by hiding the editor scrollbar while the minimap is visible.
- Fixed iPhone and iPad toolbar spacing by removing the extra separator before the three-dot menu and tightening the first iPad tab leading gap.
- Fixed iPhone current-line highlighting so it spans the active editor line and uses a vibrant translucent accent instead of gray.
- Fixed macOS matching-bracket highlighting so it no longer depends on syntax-highlight refreshes and no longer leaves stale bracket backgrounds.
- Optimized macOS current-line and bracket overlay drawing by caching bracket highlight rectangles and respecting dirty-rect repaint bounds.

### Issues
- [#145](https://github.com/h3pdesign/Neon-Vision-Editor/issues/145) `[Feature]: add option to add more custom toolbar icons`
- [#146](https://github.com/h3pdesign/Neon-Vision-Editor/issues/146) `[Bug]: Toolbar options doesent work on iPads`

### Breaking changes
- None.

### Migration
- None. Existing custom toolbar preferences are reused.

## [v0.7.4] - 2026-06-03

### Why Upgrade
- Improves launch stability on macOS 26.x beta systems by deferring startup diagnostics and window chrome work until the first editor window has settled.
- Adds release preflight coverage for App Clip metadata, App Clip card assets, privacy-sensitive logging, and remote Markdown preview guardrails.
- Refines Settings and Safe Mode behavior across macOS, iOS, and iPadOS while preserving the lightweight editor workflow.

### Highlights
- Added App Clip release validation for `CFBundleIconName`, associated App Clip domains, parent app entitlements, and 1800 x 1200 RGB card assets.
- Added automated Markdown preview remote-content checks so HTTP/HTTPS images stay clickable placeholders and the preview WebView remains non-persistent with JavaScript disabled.
- Added privacy log auditing to release preflight so tab contents, prompts, tokens, and local file paths are not introduced into release logging paths.
- Improved Safe Mode messaging and behavior by pausing heavier startup features, Markdown preview, and code minimap during recovery launches.
- Made iPad Settings prefer the largest available sheet size and tuned macOS Settings sizing to avoid scrolling when the screen can fit the full window.

### Fixes
- Fixed a macOS startup crash risk by moving launch completion marking, AI health checks, updater checks, and window tabbing policy out of the earliest layout phase.
- Fixed sensitive AI activity log output by redacting bearer tokens, API-key-like strings, user paths, and file URLs.
- Fixed remote Markdown preview privacy by using a non-persistent WebKit data store and blocking automatic HTTP/HTTPS resource navigation.
- Fixed App Clip App Store validation issues by wiring the App Clip icon asset catalog and parent associated App Clip entitlement.

### Breaking changes
- None.

### Migration
- None.

## [v0.7.3] - 2026-05-29

### Why Upgrade
- Hardens remote editing for shared-network workflows by encrypting broker request and response payloads and moving SSH key bookmarks into Keychain storage.
- Keeps API tokens in Keychain for both Debug and Release builds while migrating legacy UserDefaults token values out of plain preferences.
- Improves editor responsiveness across Git history, Markdown preview, line numbers, invisible-character rendering, syntax highlighting, and large-file workflows.

### Highlights
- Added AES-GCM encryption for Remote Broker transport payloads, with attach-token-derived keys and versioned envelopes.
- Replaced remote Markdown image loads with clickable placeholders so Preview no longer fetches external image resources automatically.
- Improved Git history loading by batching commit metadata and shortstat parsing instead of issuing per-commit status work.
- Reduced Markdown preview churn by keying render cache entries to stable tab revisions and avoiding stale debounced content captures.
- Added App Clip project scaffolding for lightweight launch surface validation ahead of wider release testing.

### Fixes
- Fixed iOS Markdown list Return handling so keyboard replacement ranges no longer delete already typed list text.
- Fixed DEBUG API token persistence so provider keys no longer remain in UserDefaults.
- Fixed remote target persistence so SSH security-scoped bookmark payloads are migrated to Keychain and removed from saved target metadata.
- Fixed Markdown Preview resource handling so remote `http` and `https` image URLs remain user-triggered links instead of automatic network requests.
- Fixed avoidable editor invalidation paths in iOS line numbers, macOS invisible-character drawing, and syntax/minimap updates.

### Breaking changes
- None.

### Migration
- None.

## [v0.7.2] - 2026-05-26

### Why Upgrade
- Keeps editor wrapping and no-wrap scrolling more stable when switching modes across macOS, iOS, and iPadOS.
- Improves Markdown list editing by continuing the active list marker after pressing Return on populated list items.
- Adds optional indentation guides as a separate, off-by-default editor visibility feature for users who want clearer nesting cues.

### Highlights
- Added optional indentation guides with toolbar and settings controls while keeping the default editor appearance unchanged.
- Improved wrap/no-wrap mode changes so scroll position is preserved and horizontal scrolling is restored where expected.
- Improved iOS editor inset handling so line numbers, content, and scroll indicators stay aligned after layout changes.
- Improved Markdown list continuation for unordered and numbered list markers using the configured indentation style.

### Features
- Added off-by-default indentation guide rendering for macOS, iOS, and iPadOS editors.
- Added an Indentation Guides action to the appearance toolbar menus and editor settings.

### Fixes
- Fixed wrap mode updates so toggling line wrap no longer leaves stale text container sizing or loses the visible scroll position.
- Fixed no-wrap editor sizing so long lines can use horizontal scrolling on macOS and iOS/iPadOS.
- Fixed iOS editor inset synchronization to avoid drift between the text area, line numbers, and scroll indicators.
- Fixed Return handling in Markdown lists so populated list items continue with the current marker and normalized indentation.

### Breaking changes
- None.

### Migration
- None.

## [v0.7.1] - 2026-05-20

### Why Upgrade
- Delivers a focused UI overhaul for the editor chrome, project sidebar, TOC sidebar, Markdown preview, minimap, and document tab bar.
- Makes sidebar terminal access more direct: the toolbar and menu now open the Terminal tab in the project sidebar instead of a separate terminal sheet.
- Tightens Apple Foundation Models completion behavior so Apple AI completion uses the real Foundation Models path and never returns simulated placeholder text.

### Highlights
- Refined the project/sidebar visual system with more pronounced rounded containers, cleaner tab cards, stronger outlines, clearer project path presentation, and tighter iPhone/iPad row spacing.
- Improved TOC presentation with more distinct symbols, markers, line badges, language-aware items, rounded sidebar chrome, and cleaner spacing across macOS, iOS, and iPadOS.
- Polished Markdown preview and document tab transitions with rounded preview chrome, softer split transitions, and tab fades only where the UI actually needs them.
- Cleaned up minimap/editor/sidebar edges by removing conflicting divider lines, reducing visual noise, and improving translucent pane backgrounds.

### Fixes
- Fixed the macOS toolbar Terminal button so it selects the existing sidebar Terminal tab and preserves that sidebar terminal session while switching tabs.
- Removed the old integrated terminal sheet path that opened a separate terminal window.
- Removed simulated Apple Intelligence completion output and stopped returning unavailable-message text as a completion.
- Fixed Apple Foundation Models health checks and explicit Apple AI calls so they are gated by real system availability instead of a global completion-toggle flag.
- Removed the horizontal separator under document tabs on iOS and iPadOS.
- Reduced overly transparent macOS inter-pane gaps in all translucency modes.
- Reduced iPhone/iPad TOC and project file row gaps for denser, cleaner sidebar navigation.

### Breaking changes
- None.

### Migration
- None.

## [v0.7.0] - 2026-05-19

### Why Upgrade
- Adds a lightweight integrated terminal tab in the sidebar while preserving the current terminal session when switching tabs.
- Improves large-editor navigation with a wider, scroll-synced, color-coded code minimap for supported code files.
- Tightens editor performance, markdown preview/export behavior, sidebar ergonomics, and project tree refresh behavior across macOS, iOS, and iPadOS.

### Highlights
- Added optional code minimap support with section, declaration, import, property, control-flow, comment, and code markers.
- Added an in-app command-line helper section and optional bundled `nve` helper flow that remains user-initiated and sandbox-friendly.
- Added sidebar terminal integration, markdown preview theme refinements, project tree ignored-folder handling, and more reusable ContentView/sidebar structure.

### Fixes
- Fixed minimap scroll sync by deriving viewport fractions from the actual editor viewport and shared minimap offset math.
- Improved minimap readability by widening the strip and avoiding an all-blue accent block.
- Reduced repeated large-file work in folder compare, diff filtering, markdown export, theme resolution, and project-tree refresh paths.
- Improved settings dropdown sizing/alignment and sidebar tab hit targets.

### Breaking changes
- None.

### Migration
- None.

## [v0.6.9] - 2026-05-15

### Why Upgrade
- Invisible-character rendering on iPhone and iPad is more responsive and stays aligned while scrolling.
- Syntax highlighting, completion, Find in Files, and folder compare now avoid several repeated main-thread or allocation-heavy paths.
- Sidebar navigation is easier to tap across macOS, iOS, and iPadOS with larger card-style tab targets.

### Highlights
- Improved project sidebar tab affordance across macOS, iOS, and iPadOS with larger card-style Files/Search/Diff/Git targets and visible grey inactive states.
- Tightened Swift 6 syntax-highlight data flow by marking highlight value types as `Sendable` where they cross background highlight closures.
- Updated architecture and release documentation for the current Swift 6, cross-platform editor structure.

### Fixes
- Fixed iOS invisible-character rendering so space, tab, and newline markers stay aligned while scrolling instead of drifting with reused text content.
- Reduced iOS invisible-character overhead by drawing markers in a non-interactive viewport overlay and avoiding full TextKit invalidation when the preference is unchanged.
- Improved syntax-highlighting responsiveness by compiling regexes outside the shared cache lock and bounding fallback bracket-scope searches near the caret.
- Reduced large JSON fast-highlight allocation churn by comparing JSON literals directly instead of creating temporary substrings.
- Improved local completion responsiveness by reusing the shared document-word regex cache.
- Improved Find in Files result positioning by caching line-start offsets instead of repeatedly rescanning file prefixes.
- Moved Folder Compare file reads and diff construction off the main actor before presenting the diff UI.

### GitHub Issues
**Closed:**
- #131 `[Bug]: Invisible Character Display Option Nearly Unusable`

### Breaking changes
- None.

### Migration
- None.

## [v0.6.8] - 2026-05-14

### Why Upgrade
- App Store uploads now use a valid three-component marketing version after the v0.6.7 train closed.
- iPhone sidebar workflows are more reliable for Find in Files and tab/file diff presentation on compact screens.
- Release metadata validation now catches malformed marketing versions instead of accepting partial matches.

### Highlights
- Bumped the release train to `v0.6.8` while keeping hotfix differentiation in `CURRENT_PROJECT_VERSION`.
- Moved compact iPhone Git/file/tab diff presentation into the project sidebar instead of presenting clipped standalone diff windows.
- Kept iPhone Find in Files result groups compact by showing each file's match count once, in the blue hit badge.
- Preserved v0.6.7 feature work while making the hotfix distributable through App Store Connect.

### Fixes
- Fixed App Store Connect rejection caused by invalid `CFBundleShortVersionString` values such as `0.6.7.1`.
- Fixed release-prep and release-metadata validation so malformed marketing versions like extra numeric components or suffixes are not treated as valid stable versions.
- Fixed compact iPhone Find in Files result headers so the match count is not duplicated above the grouped result.
- Fixed compact iPhone diff presentation clipping by keeping sidebar-hosted diff views inside the project sidebar.

### Breaking changes
- None.

### Migration
- None.

## [v0.6.7] - 2026-05-13

### Why Upgrade
- Swift 6 migration work is now substantially safer across macOS, iOS, and iPadOS with stricter actor isolation fixes and cross-platform build coverage.
- Git workflows are more useful inside the editor with working-tree status, branch history, commit diff viewing, and a visual graph tab.
- Find in Files now lives in the project sidebar on compact devices, making iPhone search navigation and selection more consistent.
- Release automation now validates changelog, README, marketing version, and build-number consistency with short actionable fix guidance before release.

### Highlights
- Migrated project build settings toward Swift 6 language mode and fixed related Sendable/main-actor diagnostics across editor, settings, AI, markdown preview, and remote-session code.
- Added Git service/view-model infrastructure for sandbox-aware repository status, fetch/pull/push actions, history, branch graph data, and commit diff presentation.
- Added Git sidebar tabs for Changes, History, and Graph, including per-commit insertion/deletion summaries and a visual graph canvas for branch history.
- Added structured Git diff presentation using the existing editor diff UI, including translucent styling when enabled.
- Added Find in Files as a project-sidebar tab on macOS/iOS/iPadOS, with compact iPhone layout tuning, sidebar activation from toolbar search, and result selection that opens files and highlights matches.
- Added project sidebar polish for Git/search workflows, including wider graph/history presentation, translucent sidebar surfaces, and compact heading adjustments.
- Added split-editor support for opening two tabs at once and comparing active tabs with sidebar-hosted diff output.
- Added shared release metadata validation used by local prep and CI preflight.
- Updated Neon Glow and Neon Flow built-in palettes with stronger, more readable accent colors across light and dark appearances.

### Fixes
- Fixed macOS project-sidebar file taps so opening files from the sidebar is routed through a main-actor action.
- Fixed iPhone project-sidebar file taps so the compact sidebar dismisses before opening the selected file.
- Fixed iPhone Find in Files keyboard/layout clipping and button wrapping in compact layouts.
- Fixed iPhone file-sidebar behavior so selecting a file opens it and closes the sidebar.
- Fixed remaining Swift 6 test actor-isolation failures in completion, syntax highlighting, release policy, shortcut, recent-file, theme, and translucency tests.
- Fixed release-preflight failures so missing changelog/README/version/build-number requirements now report exact recovery commands.
- Fixed compact iPhone Settings > General ordering so Toolbar settings sit at the bottom.

### Milestone Issues
**Closed:**
- #120 [Feature] Structured plist editor with collapsible sections and type-aware rendering
- #122 [Enhancement] Release automation guardrails for build number and changelog sync

### Breaking changes
- None.

### Migration
- None.

## [v0.6.6] - 2026-05-09

### Why Upgrade
- File opening from Finder/system dialogs is now more robust: existing windows are brought back to the foreground instead of staying in the background.
- Empty startup tabs are now cleanly reused when opening a file, preventing unnecessary extra tabs.
- Large UI monoliths were further modularized, making follow-up fixes significantly lower risk.
- iPad hardware shortcuts can now be configured directly in Settings and keyboard editing is fully reliable (text selection, copy/cut/paste, undo/redo, close tab).
- Toolbar customization on iPhone/iPad is more practical with visibility controls for primary icons and an optional compact custom 5-icon mode.
- `plist` files can now be shown in a structured, collapsible tree view alongside raw text.
- Welcome Tour and support prompt flows now share a consistent modern visual style, with improved spacing and button ergonomics on iPhone, iPad, and macOS.
- Release gating now runs as a single script step that combines the platform matrix build and release preflight checks.

### Highlights
- Improved external file-open routing on macOS: after opening, the target editor window is brought to foreground and activated.
- Added clean untitled tab replacement flow in `EditorViewModel.openFile(url:)` when only a single untouched placeholder tab exists.
- Continued structural split of oversized UI files:
  - `EditorTextView` in shared/macOS/iOS files
  - `ContentView` responsibilities split into focused extensions (session persistence, AI completion, quick switcher/find, markdown preview UI, tab/status chrome)
- Added self-assignable editor shortcuts in Settings (command format like `cmd+shift+f`) with default reset support.
- Added a structured plist mode with sorted dictionary keys, color-coded value-type badges, and collapsible tree rows.
- Added a new Quick Open command (`Open plist Structure`) that switches to structured plist mode when a plist file is active.
- Expanded regression coverage for syntax highlighting (JSON/Markdown/HTML/CSS/C/C#/Swift/Python), shortcut parsing, and Markdown PDF pagination ranges.
- Redesigned Welcome Tour pages around a translucent full-surface layout with feature-specific symbols, a dedicated “What’s New” card format, and tuned navigation controls.
- Redesigned the post-start support prompt to match the Welcome Tour style, with centered content/actions and symbol-backed benefit bullets.
- Added `scripts/ci/release_gate.sh` as the unified final release gate (`build_platform_matrix` + `release_preflight`) and wired `release_all.sh` to use it.
- Added iPhone/iPad toolbar favorite-count control with compact presets (`4`, `5`, `6`, `8`, `10`, `All`) for visible primary actions.
- Added dedicated visibility toggles for the four primary toolbar icons (`Open File`, `Undo`, `Settings`, `Help`) on iPhone/iPad.
- Added an optional compact `Custom 5 Icons` mode with a picker sheet so users can choose up to five specific toolbar actions without cluttering Settings.
- Added user-configurable `Close Tab` shortcut support (`Cmd+W` default) to shared shortcut preferences and iPad keyboard command bridge.
- Updated GitHub Actions workflow dependencies to Node-24-ready action versions (`actions/checkout@v5`, `actions/setup-python@v6`).

### Fixes
- Fixed background-open behavior where files opened externally could load without reliably surfacing the correct editor window.
- Fixed tab proliferation on first open by replacing a pristine untitled tab instead of always creating a second tab.
- Fixed macOS dock-icon click not reactivating the editor window by adding `applicationShouldHandleReopen` delegate.
- Fixed `Reopen Last Session` on sandboxed macOS setups for files outside the app container by performing file-existence checks under active security-scoped resource access.
- Fixed macOS shortcut settings mismatch by wiring menu commands to `ShortcutPreferences` and re-enabling the shortcut section as functional UI.
- Fixed iPad text-selection regressions with Magic Keyboard/trackpad and external mice by stabilizing responder handling and pointer-drag selection behavior in the editor.
- Fixed iPad Magic Keyboard Cmd+A selection not working by registering dedicated `UIKeyCommand` in `EditorTextView+iOS.swift`.
- Fixed iPad hardware-keyboard editing parity by adding explicit `Cmd+C`, `Cmd+X`, `Cmd+V`, `Cmd+Z`, and `Cmd+Shift+Z` command routing in the editor.
- Fixed iPad `Cmd+W` so closing the active tab now works through the iPad keyboard shortcut bridge.
- Fixed iPad pointer/cursor text selection reliability by preventing drag-to-dismiss behavior from competing with editor selection gestures.
- Fixed JSON URL/escape highlighting regressions by enforcing coverage for escaped string patterns and numeric tokens.
- Fixed markdown PDF range slicing edge cases with explicit single-page and dense-block pagination tests.
- Fixed release-flow robustness when release metadata files are already dirty by allowing release scripts to continue when only approved release files changed.
- Fixed compact-toolbar customization scope so reducing visible primary actions no longer affects actions exposed through the `...` (More) menu.
- Added regression test coverage for clean-tab replacement on file open (`EditorViewModelFileOpenTests`).

### Milestone Issues (GitHub #18)
**Closed:**
- #111 [Bug]: OSX: when opening file via standard app, app window is not in foreground
- #124 [Feature]: Toolbar favorites count on iPhone/iPad with independent More menu
- #100 [Bug]: selecting text with Magic Keyboard not possible
- #108 [Feature]: Add structured plist editor support
- #107 [Bug]: not aligned text in language search box
- #106 [Bug]: empty space in search window
- #105 [Bug]: Label for German language not aligned
- #97 [Feature]: Clarify toolbar customization settings
- #109 [Feature]: Add self-assignable key commands

### Breaking changes
- None.

### Migration
- None.

## [v0.6.5] - 2026-05-06

### Why Upgrade
- iPhone search and TOC navigation now reliably jump to the selected result after file load completes.
- SSH-based commit signing is now supported for verified GitHub contributions.
- Codebase security and crash audit passed with zero critical issues.

### Highlights
- Fixed Find in Files result tapping on iPhone: cursor now jumps to the correct match once the target file finishes loading.
- Fixed TOC sidebar item tapping on iPhone: sheet now dismisses after jumping to the selected document section.
- Added SSH commit signing configuration for verified GitHub workflows.
- Completed full security and stability audit: no `fatalError`, `try!`, or sensitive logging found.

### Fixes
- Resolved race condition where `.moveCursorToRange` notifications were posted before file content was available on iPhone.
- Resolved TOC sidebar sheet not dismissing after navigation on compact iOS layouts.
- Replaced unreliable 80ms delay with state-driven file load completion callback for search jumps.

### Milestone Issues (GitHub #17)
**Closed:**
- #96 [Feature]: Improve JSON tools discoverability

### Breaking changes
- None.

### Migration
- None.

## [v0.6.4] - 2026-05-02

### Why Upgrade
- iPad and iPhone workflows are more complete, with toolbar customization, native iPad command menus, and direct share/open-in support for Markdown documents.
- JSON documents now have built-in formatting and one-line combine tools from the app menus.
- Hardware-keyboard editing on iPad is more reliable for search and selection.
- The v0.6.4 quality baseline includes Markdown PDF export regression coverage, mobile parity documentation, and compact-layout accessibility checks.

### Highlights
- Added JSON document actions for `Format JSON` and `Combine JSON Lines`, available from macOS menus and iPadOS/iOS command menus.
- Added Settings controls for iPhone/iPad toolbar groups so Search, Compare, Editor Tools, and Preview/Appearance actions can be shown or hidden.
- Added native iPadOS command menus for File, Find, Tools, Help, Settings, Toolbar Help, and Welcome Tour entry points.
- Added GitHub and Feature Request links to the in-app Support settings section.
- Added iOS document type metadata for Markdown so `.md` and `.markdown` files are advertised as editable text documents in Files/share/open-in flows.
- Added v0.6.4 release QA and mobile parity documents covering PDF export, toolbar/sidebar behavior, compact layout, and accessibility expectations.

### Fixes
- Fixed iPad external-keyboard typing in the Find field so live search preview no longer steals focus after each character.
- Fixed iPad hardware-keyboard Select All handling so `Cmd+A` reaches the editor selection path even with custom key command handling.
- Fixed long Markdown PDF export regression coverage so paginated and one-page export paths are validated against full-document output.
- Fixed iPhone/iPad compact layout documentation and QA coverage for toolbar, sidebar, diff header, preview, and dialog clipping risks.
- Fixed README roadmap and Project Documentation formatting for the v0.6.4 quality release.
- Fixed invisible-character rendering coverage tracked by the v0.6.4 known issue work.

### Milestone Issues Addressed (`0.6.4`)
- [#89](https://github.com/h3pdesign/Neon-Vision-Editor/issues/89) `[Bug]: Add regression coverage for long Markdown PDF exports`
- [#90](https://github.com/h3pdesign/Neon-Vision-Editor/issues/90) `[Docs]: Update README roadmap for v0.6.4 quality release`
- [#91](https://github.com/h3pdesign/Neon-Vision-Editor/issues/91) `[Feature]: Audit mobile parity for toolbar and project sidebar actions`
- [#92](https://github.com/h3pdesign/Neon-Vision-Editor/issues/92) `[Bug]: Audit compact iPhone and iPad layout clipping`
- [#93](https://github.com/h3pdesign/Neon-Vision-Editor/issues/93) `[Docs]: Create v0.6.4 release QA checklist from recent regressions`
- [#94](https://github.com/h3pdesign/Neon-Vision-Editor/issues/94) `Invisible characters do not appear in the iOS editing area`
- [#96](https://github.com/h3pdesign/Neon-Vision-Editor/issues/96) `[Feature]: add JSON format options`
- [#97](https://github.com/h3pdesign/Neon-Vision-Editor/issues/97) `[Feature]: add customization to toolbar/menu`
- [#98](https://github.com/h3pdesign/Neon-Vision-Editor/issues/98) `[Feature]: Add support for iOS 26 status bar`
- [#99](https://github.com/h3pdesign/Neon-Vision-Editor/issues/99) `[Feature]: add button for GitHub into app`
- [#100](https://github.com/h3pdesign/Neon-Vision-Editor/issues/100) `[Bug]: selecting text with Magic Keyboard not possible`
- [#103](https://github.com/h3pdesign/Neon-Vision-Editor/issues/103) `[Bug]: typing in search field not possible with external keyboard`
- [#104](https://github.com/h3pdesign/Neon-Vision-Editor/issues/104) `[Feature]: Add share menu entry`

### Breaking changes
- None.

### Migration
- None.

## [v0.6.3] - 2026-04-28

### Why Upgrade
- Native diff workflows are now available for comparing the current tab against disk and comparing two open tabs.
- iPhone and iPad toolbar/help surfaces are more discoverable, with a dedicated Toolbar Help entry and scrollable compact toolbars.
- Markdown Preview export is more reliable, including complete paginated PDF output and flexible one-page exports with tighter margins.
- Project sidebar actions on iPhone now open the expected file/folder pickers and keep new-file prompts stable.
- Markdown, plain-text extension handling, themes, and support-purchase messaging are more accurate across platforms.

### Highlights
- Added a native side-by-side diff view with change navigation, accessible hunk summaries, Compare with Disk, and Compare Open Tabs entry points.
- Added a full Toolbar Help section that explains toolbar symbols, groups actions by workflow, adapts to iPhone/iPad/macOS widths, and is reachable from the toolbar, macOS Help menu, and menu-bar extra.
- Expanded iPhone/iPad toolbar coverage so commonly used and previously overflow-only actions are visible in the scrollable toolbar, with Toolbar Help pinned next to Settings on iPad.
- Updated the Welcome Tour with the latest major features and a live support-purchase card that avoids premature App Store price-unavailable states.
- Added `.bak` plain-text support and improved `.zshrc`/dotfile loading behavior.
- Improved Markdown language detection and Markdown syntax highlighting for task lists, tables, reference links, front matter, images, autolinks, block quotes, thematic breaks, comments, and metadata-style lines.
- Added the `AMOLED Neon` editor theme and tuned several neon/raw theme string colors for clearer contrast.
- Improved Markdown Preview typography on iPad and PDF export behavior for paginated and single-page output.

### Fixes
- Fixed iOS Save File behavior so saving an existing file no longer behaves like Save As.
- Fixed iPhone project-sidebar toolbar buttons so Open File/Open Folder actions present the expected picker dialogs.
- Fixed iPhone project-sidebar new-file creation so the filename dialog no longer disappears immediately and the new tab is created.
- Fixed iPhone diff-view header sizing so Compare Local vs Disk labels wrap less aggressively on compact widths.
- Fixed Code Snapshot on iPhone to default to Wrap layout for new composer sessions.
- Fixed support-page and Welcome Tour support pricing so primary actions do not show `Unavailable` before StoreKit availability has been checked.
- Fixed one-page Markdown PDF export so a single page uses tighter margins and a flexible page length based on content.
- Fixed paginated Markdown PDF export so all pages include their full captured text content.
- Fixed Settings window close behavior on macOS.
- Fixed translucent-window line-number/theme readability regressions.

### Milestone Issues Addressed (`0.6.3`)
- [#33](https://github.com/h3pdesign/Neon-Vision-Editor/issues/33) `Roadmap: Native side-by-side diff view`
- [#70](https://github.com/h3pdesign/Neon-Vision-Editor/issues/70) `[A11Y]: Define keyboard and VoiceOver behavior for diff navigation`
- [#71](https://github.com/h3pdesign/Neon-Vision-Editor/issues/71) `[Feature]: Compare two open tabs in a native diff view`
- [#72](https://github.com/h3pdesign/Neon-Vision-Editor/issues/72) `[Feature]: Compare current tab against on-disk version`
- [#83](https://github.com/h3pdesign/Neon-Vision-Editor/issues/83) `[Feature]: Change Translucent Window setting makes line numbers hard to read`
- [#84](https://github.com/h3pdesign/Neon-Vision-Editor/issues/84) `[Bug]: Close Settings window`
- [#85](https://github.com/h3pdesign/Neon-Vision-Editor/issues/85) `[Bug]: .bak ext. not supported??`
- [#86](https://github.com/h3pdesign/Neon-Vision-Editor/issues/86) `[Bug]: .zshrc content not showing`
- [#87](https://github.com/h3pdesign/Neon-Vision-Editor/issues/87) `[Bug]: Save File acts like Save As on iOS`
- [#88](https://github.com/h3pdesign/Neon-Vision-Editor/issues/88) `Add .bak extension support as plain text`

### Breaking changes
- None.

### Migration
- None.

## [v0.6.2] - 2026-04-24

### Why Upgrade
- Find-in-files now supports selective project-wide replace with explicit preview and cancellation controls.
- Navigation and edit workflows are faster with direct `Go to Line` and `Go to Symbol` commands.
- macOS sidebar and tour overlays are more comfortable and consistent for daily keyboard/mouse use.
- Project sidebar disclosure controls now align better with file rows and are easier to recognize.

### Highlights
- Added selective project-wide replace from `Find in Files` with match selection controls (`Select All`, `Select None`), apply, and cancel.
- Added `Go to Line` and `Go to Symbol` entry points for faster in-document navigation.
- Improved Code Snapshot composer layout on macOS so settings controls track the snapshot composition width more tightly.
- Added support for opening `.cif` and `.mcif` files as plain-text documents.
- Added a configurable project-sidebar disclosure symbol style (`Chevron`, `Triangle`, `Caret`, `Plus/Minus`) in sidebar/global settings.

### Fixes
- Fixed macOS sidebar disclosure spacing so project disclosure controls are no longer pinned too close to the left edge.
- Fixed project sidebar row alignment so folder/file content columns line up consistently.
- Fixed project sidebar nested-file spacing for improved readability in expanded folders.
- Fixed macOS caret disclosure rendering by mapping to supported SF Symbols.
- Fixed macOS welcome-tour presentation so the tour window opens centered relative to the host editor window.
- Fixed Code Snapshot settings container default width so it no longer spans the full available sheet width on macOS.

### Milestone Issues Addressed (`0.6.2`)
- [#73](https://github.com/h3pdesign/Neon-Vision-Editor/issues/73) `[Feature]: Add project-wide replace with preview`
- [#74](https://github.com/h3pdesign/Neon-Vision-Editor/issues/74) `[Feature]: Add Go to Symbol for the current document`
- [#75](https://github.com/h3pdesign/Neon-Vision-Editor/issues/75) `[Feature]: Add Go to Line command`
- [#76](https://github.com/h3pdesign/Neon-Vision-Editor/issues/76) `[A11Y]: Add left padding and larger hit area for project disclosure controls`
- [#82](https://github.com/h3pdesign/Neon-Vision-Editor/issues/82) `[Feature]: Editor to open CIF files (Crystallographic Information File) or mcif`

### Breaking changes
- None.

### Migration
- None.

## [v0.6.1] - 2026-04-16

### Why Upgrade
- The project sidebar is now more complete for day-to-day file management with better structure controls and direct item actions.
- Markdown Preview toolbar controls are cleaner and more discoverable with dedicated export/style actions plus localized labels.

### Highlights
- Added project sidebar item actions for creating files/folders, plus rename, duplicate, and delete flows.
- Refined project sidebar visual hierarchy and interaction density for clearer navigation in large trees.
- Added a dedicated Markdown Preview style toolbar button and consolidated export options into toolbar menus that appear only when preview is active.
- Expanded localization coverage for new Markdown Preview toolbar strings (including Simplified Chinese additions).

### Fixes
- Fixed missing localization coverage for newly introduced Markdown Preview toolbar labels/help text.
- Fixed Markdown Preview toolbar/menu availability so controls appear only in Markdown Preview mode.

### Closed Issues (Milestone `0.6.1`)
- [#77](https://github.com/h3pdesign/Neon-Vision-Editor/issues/77) `[UI]: Refine project sidebar layout and visual hierarchy`
- [#78](https://github.com/h3pdesign/Neon-Vision-Editor/issues/78) `[Feature]: Add rename, delete, and duplicate actions for project items`

### Breaking changes
- None.

### Migration
- None.

## [v0.6.0] - 2026-03-30

### Why Upgrade
- Remote workflows are clearer on every active surface, with better tab/session state, safer conflict recovery, and more complete iPhone/iPad remote-session support.
- Search, `Find in Files`, and `Find & Replace` are much more mature across macOS, iPhone, and iPad, with stronger keyboard flow, clearer match visibility, better sizing, and cleaner panel layouts.
- Markdown Preview is more polished on all platforms with stronger live-preview readability, full-window themed preview rendering, and clearer export/share feedback.
- iPad editor chrome is more consistent, including tighter toolbar overflow behavior and better default sizing for the project-structure sidebar.
- German localization is more complete, especially in Settings and the recently polished search/preview surfaces.

### Highlights
- Completed the `0.6.0` remote-workflow line with clearer remote tab/document/session state, broker failure clarity, explicit compare-before-reload conflict handling, and safer unsupported-file handling in the remote browser.
- Expanded search and navigation maturity with stronger `Quick Open` ranking, clearer search-source/status messaging, grouped `Find in Files` results, direct toolbar entry points, and improved Return/selection behavior.
- Added more cross-platform keyboard parity on iPad, including sidebar shortcuts, Settings tab navigation, and result-list arrow-key movement in search panels.
- Polished Markdown Preview with clearer export affordances, full-window live preview rendering, larger preview typography, and lightweight copy/export status messaging.
- Continued cross-platform UI refinement for `Find & Replace`, `Find in Files`, project sidebar defaults, toolbar overflow placement, and theme selection visibility.

### Fixes
- Fixed Settings tab selection unexpectedly jumping back to `General`.
- Fixed German localization gaps in Settings `General`, remote flows, search panels, and Markdown Preview controls.
- Fixed theme selection and editor-selection contrast, including aligned selection color behavior for `Neon Glow` and stronger selection emphasis across built-in themes.
- Fixed `Find & Replace` and `Find in Files` usability regressions across macOS, iPhone, and iPad, including close behavior, live match visibility, result counts, clear actions, panel sizing, button readability, and dark-mode contrast.
- Fixed iPad toolbar crowding by moving `Close All Tabs` into the overflow menu and tightening overflow placement inside the glass toolbar.
- Fixed iPad project-structure sidebar default width so the localized title no longer clips on first presentation.

### Breaking changes
- None.

### Migration
- None.

## [v0.5.9] - 2026-03-30

### Why Upgrade
- iPhone project-sidebar controls are visible again after the duplicate title/header was removed.

### Highlights
- Added a small iOS hotfix release for the project-sidebar header regression introduced during the `0.5.8` sidebar cleanup.

### Fixes
- Fixed iPhone project-sidebar header actions so `Open Folder`, `Open File`, refresh, and the sidebar menu remain visible even when the duplicate inline `Project Structure` title is hidden.

### Breaking changes
- None.

### Migration
- None.

## [v0.5.8] - 2026-03-28

### Why Upgrade
- Huge files now reach first content faster through deferred, chunked installation instead of a single blocking editor handoff.
- Large-file sessions stay more responsive while the rest of the document is installed in the background.
- Large-file status is clearer while deferred loading is active, with visible session affordances for the active open mode.
- Remote workflows can now be started from the Mac, attached from iPhone and iPad, and used to browse, open, edit, and explicitly save supported remote text files through the Mac-hosted broker.
- Markdown preview export controls and the project sidebar now use a denser, more polished layout across macOS, iPhone, and iPad.

### Highlights
- Added the `0.5.8` release line for incremental loading of huge files, centered on the deferred/chunked open path tracked in `#28`.
- Expanded the large-file open flow with a lightweight preparation state before the full editor content is installed.
- Completed the large-file session controls so `Standard`, `Deferred`, and `Plain Text` modes remain available when performance mode is active.
- Added a Mac-hosted remote session broker with SSH-key startup, attach codes for iPhone/iPad clients, a remote browser, remote open, explicit remote save, and remote revision-token conflict protection.
- Added clearer Remote settings guidance for local Mac SSH targets, attach-code usage, and the split between the Mac SSH owner and iPhone/iPad broker clients.
- Polished the project sidebar and Markdown preview chrome across platforms with tighter spacing, cleaner separators, and more consistent export-control placement.

### Fixes
- Fixed huge-file first paint stalls by avoiding a single full-text install on initial open.
- Fixed large-file session handoff so caret and editing state remain stable while chunks continue installing.
- Fixed deferred large-file completion so the final editor content still matches the source file exactly after background installation finishes.
- Fixed the macOS Settings crash caused by presenting the Remote tab without injecting the active `EditorViewModel`.
- Fixed stale remote status/help text that still referred to earlier phase-limited transport behavior after broker attach, remote browser, remote open, and explicit save were already implemented.
- Fixed project sidebar chrome and spacing issues across macOS and iPad, including duplicate dividers, over-rounded panel edges, and overly loose disclosure spacing.

### Breaking changes
- None.

### Migration
- None.

## [v0.5.7] - 2026-03-26

### Why Upgrade
- Markdown preview on iPhone now uses a cleaner stacked layout and presents PDF export from the active preview flow.
- Markdown preview controls on macOS and iPad now use a more centered, balanced layout with direct export/share/copy actions.
- Appearance handling is more consistent when macOS follows the system light/dark setting, including Settings and editor window surfaces.
- iPad editor surfaces now avoid stray white seams and mismatched panel backgrounds around sidebars, split panes, and markdown preview.
- App Store support-purchase messaging is safer for review and restricted environments where in-app purchases are unavailable.
- Project indexing and iPad Vim-mode wiring are more complete for the `Quick Open`, `Find in Files`, and keyboard-first editing flows introduced around the `0.5.6` line.

### Highlights
- Completed the project-file index snapshot flow so project refreshes can reuse unchanged entries while continuing to feed `Quick Open` and `Find in Files`.
- Completed iPad Vim-mode integration with a dedicated Settings toggle, shared persistence, and visible mode-state reporting on iPad.
- Expanded the Code Snapshot composer with a `Custom` layout mode, better cross-platform sizing behavior, and cleaner control grouping.

### Fixes
- Fixed iPhone Markdown preview layout so title, controls, and export action read cleanly in a centered vertical flow.
- Fixed iPhone Markdown PDF export so the file exporter is presented from the active preview sheet instead of silently failing behind it.
- Fixed macOS and iPad Markdown preview control layout so template, PDF mode, and actions sit in a centered, platform-appropriate grouping.
- Fixed Code Snapshot spacing, preview sizing defaults, iPhone overflow, and iPad/macOS width behavior across `Fit`, `Wrap`, `Readable`, and `Custom`.
- Fixed macOS appearance switching so editor, sidebar, header, and Settings surfaces stay synchronized when the app follows the system mode.
- Fixed iPad editor chrome so split-pane dividers, project sidebar containers, and related surfaces no longer flash unintended white backgrounds.
- Fixed support-purchase messaging so unavailable StoreKit environments no longer blame App Store login or Screen Time during App Review-style sessions.

### Breaking changes
- None.

### Migration
- None.

## [v0.5.6] - 2026-03-17

### Hero Screenshot
- ![v0.5.6 hero screenshot](docs/images/iphone-themes-light-frame.png)

### Why Upgrade
- Safe Mode now recovers from repeated failed launches without getting stuck on every normal restart.
- Large project folders now get a background file index that feeds `Quick Open` and `Find in Files` instead of relying only on live folder scans.
- Markdown documents can now be exported directly from preview as PDF in both paginated and one-page formats.
- Theme formatting and Settings polish now apply immediately, with better localization and an iPad hardware-keyboard Vim MVP.

### Highlights
- Added Safe Mode startup recovery with repeated-failure detection, blank-document launch fallback, a dedicated startup explanation, and a `Normal Next Launch` recovery action.
- Added a background project file index for larger folders and wired it into `Quick Open`, `Find in Files`, and project refresh flows.
- Added Markdown preview PDF export with paginated and one-page output modes.
- Added an iPad hardware-keyboard Vim MVP with core normal-mode navigation/editing commands and shared mode-state reporting.
- Added theme formatting controls for bold keywords, italic comments, underlined links, and bold Markdown headings across active themes.

### Fixes
- Fixed Safe Mode so a successful launch clears recovery state and normal restarts no longer re-enter Safe Mode unnecessarily.
- Fixed Markdown PDF export clipping so long preview content is captured more reliably across page transitions and document endings.
- Fixed theme-formatting updates so editor styling refreshes immediately without requiring a theme switch.
- Fixed the editor font-size regression introduced by theme-formatting changes by restoring the base font before applying emphasis overrides.
- Fixed duplicated Settings tab headings, icon/title alignment, and formatting-card placement to reduce scrolling and keep the Designs tab denser.
- Fixed German Settings localization gaps and converted previously hard-coded diagnostics strings to localizable text.

### Breaking changes
- None.

### Migration
- None.

## [v0.5.5] - 2026-03-16

### Highlights
- Stabilized first-open rendering from the project sidebar so file content and syntax highlighting appear on first click without requiring tab switches.
- Hardened startup/session behavior so `Reopen Last Session` reliably wins over conflicting blank-document startup states.
- Refined large-file activation and loading placeholders to avoid misclassifying smaller files as large-file sessions.
- Added Share Shot (`Code Snapshot`) creation flow with toolbar + selection-context actions (`camera.viewfinder`) and a styled share/export composer.
- Added TeX/LaTeX language support with syntax highlighting and extension-aware language mapping.

### Fixes
- Fixed a session-restore regression where previously open files could appear empty on first sidebar click until changing tabs.
- Fixed highlight scheduling during document-state transitions (`switch`, `finish load`, external edits) on macOS, iOS, and iPadOS.
- Fixed startup-default conflicts by aligning defaults and runtime startup gating between `Reopen Last Session` and `Open with Blank Document`.
- Fixed macOS shutdown persistence timing by saving session/draft snapshots on `willResignActive` and `willTerminate`.
- Fixed line-number ruler refresh timing to reduce layout churn/flicker and avoid draw-time retile side effects.
- Fixed horizontal viewport carry-over during document transitions so left-edge content no longer opens clipped.

### Breaking changes
- None.

### Migration
- None.

## [v0.5.4] - 2026-03-13

### Hero Screenshot
- ![v0.5.4 hero screenshot](docs/images/ipad-editor-light.png)

### Why Upgrade
- Large files now open through a deferred, chunked install path instead of a single blocking first paint.
- Large-file sessions can switch between `Standard`, `Deferred`, and `Plain Text` modes directly in the editor UI.
- Status and large-file chrome are clearer, with line counts, session indicators, and better release-state visibility.

### Highlights
- Added a dedicated large-file open mode with deferred first paint, chunked text installation, and an optional plain-text session mode for ultra-large documents.

### Fixes
- Fixed large-file responsiveness regressions across project-sidebar reopen, tab switching, line-number visibility, status metrics, and large-file editor rendering stability.

### Breaking changes
- None.

### Migration
- None.

## [v0.5.3] - 2026-03-10

### Added
- Added a new high-readability colorful light theme preset: `Prism Daylight` (also selectable while app appearance is set to dark).
- Added double-click-to-close behavior for tabs on macOS tab strips.
- Added split editor settings sections (`Basics` / `Behavior`) to reduce scrolling in the Editor tab.

### Improved
- Improved custom theme vibrancy by applying the vivid neon syntax profile to `Custom`, so syntax colors remain bright and saturated.
- Improved Cyber Lime readability in light mode by reducing overly bright green token intensity and switching to a blue cursor accent.
- Improved toolbar symbol color options on macOS with clearer separation between `Dark Gray` and `Black`, plus near-white rendering in dark mode for both options.
- Improved translucent macOS toolbar consistency by enforcing `0.8` opacity for toolbar surfaces in translucency mode.

### Fixed
- Fixed toolbar-symbol contrast edge cases in dark mode where gray/black variants could appear too similar.

### Release
- Notarized release published via `scripts/release_all.sh v0.5.3 notarized`.

## [v0.5.2] - 2026-03-09

### Added
- Added editor performance presets in Settings (`Balanced`, `Large Files`, `Battery`) with shared runtime mapping.
- Added configurable project navigator placement (`Left`/`Right`) for project-structure sidebar layout.
- Added richer updater diagnostics details in Settings: staged update summary, last install-attempt summary, and recent sanitized log snippet.
- Added CSV/TSV table mode with a `Table`/`Text` switch, lazy row rendering, and background parsing for larger datasets.
- Added an in-app `Editor Help` sheet that lists core editor actions and keyboard shortcuts.
- Added a dedicated `Support Neon Vision Editor…` entry to the macOS `Help` menu for direct support-dialog access.

### Improved
- Improved iOS/iPadOS large-file responsiveness by lowering automatic large-file thresholds and applying preset-based tuning.
- Improved project-sidebar open flow by short-circuiting redundant opens when the selected file is already active.

### Fixed
- Fixed missing diagnostics reset workflow by adding a dedicated `Clear Diagnostics` action that also clears file-open timing snapshots.
- Fixed macOS editor-window top-bar jumping when toggling the toolbar translucency control by keeping chrome flags stable.
- Fixed CSV/TSV mode header transparency so the mode bar now uses a solid standard window background.
- Fixed settings-window translucency consistency on macOS so title/tab and content regions render as one unified surface.
- Fixed cross-platform updater diagnostics compilation by adding a non-macOS bundle-version reader fallback.
- Fixed macOS system `Help` menu fallback ("no help available") by replacing it with working in-app help actions.

## [v0.5.1] - 2026-03-08

### Added
- Added bulk `Close All Tabs` actions to toolbar surfaces (macOS, iOS, iPadOS), including a confirmation step before closing.
- Added project-structure quick actions to expand all folders or collapse all folders in one step.
- Added six vivid neon syntax themes with distinct color profiles: `Neon Voltage`, `Laserwave`, `Cyber Lime`, `Plasma Storm`, `Inferno Neon`, and `Ultraviolet Flux`.
- Added a lock-safe cross-platform build matrix helper script (`scripts/ci/build_platform_matrix.sh`) to run macOS + iOS Simulator + iPad Simulator builds sequentially.
- Added iPhone Markdown preview as a bottom sheet with toolbar toggle and resizable detents for Apple-guideline-compliant height control.
- Added unsupported-file safety handling across project sidebar, open/import flows, and user-facing unsupported-file alerts instead of crash paths.
- Added a project-sidebar switch to show only supported files (enabled by default).
- Added SVG (`.svg`) editor file support with XML language mapping and syntax-highlighting path reuse.

### Improved
- Improved Markdown preview stability by preserving relative scroll position during preview refreshes.
- Improved Markdown preview behavior for very large files by using a safe plain-text fallback with explicit status messaging instead of full HTML conversion.
- Improved neon syntax vibrancy consistency by extending the raw-neon adjustment profile to additional high-intensity neon themes.
- Improved contributor guidance with a documented lock-safe platform build verification command in `README.md`.
- Improved iPhone markdown preview sheet header density by using inline navigation-title mode to align title height with the `Done/Fertig` action row.

### Fixed
- Fixed diagnostics export safety by redacting token-like updater status fragments before copying.
- Fixed Markdown regression coverage with new tests for Claude-style mixed-content Markdown and code-fence matching behavior.
- Fixed accidental destructive tab-bulk-close behavior by requiring explicit user confirmation before closing all tabs.
- Fixed missing localization for new close-all confirmation/actions by adding English and German strings.

## [v0.5.0] - 2026-03-06

### Added
- Added updater staging hardening with retry/fallback behavior and staged-bundle integrity checks.
- Added explicit accessibility labels/hints for key toolbar actions and updater log/progress controls.
- Added a 0.5.0 quality roadmap milestone with focused issues for updater reliability, accessibility, and release gating.

### Improved
- Improved CSV handling by enabling fast syntax profile earlier and for long-line CSV files to reduce freeze risk.
- Improved settings-window presentation on macOS by enforcing hidden title text in the titlebar.
- Improved README roadmap clarity with direct 0.5.0 milestone and issue links.

### Fixed
- Fixed updater staging resilience when `ditto` fails by retrying and falling back safely to copy-based staging.
- Fixed release preflight to fail on unresolved placeholder entries and stale README download metrics.
- Fixed inconsistent reappearance of the macOS settings tab title in the upper-left window title area.

## [v0.4.34] - 2026-03-04

### Added
- iPhone editor now shows a floating Liquid Glass status pill with live caret and word metrics.
- Added a searchable Language picker (`Cmd+Shift+L`) on macOS, iOS, and iPadOS.

### Improved
- Language picker behavior is now consistent: compact toolbar labels with full language names in selection lists.
- iOS/iPad settings cards were visually simplified by removing accent stripe lines across tabs.

### Fixed
- Wrapped-line numbering on iOS/iPad now uses sticky logical line numbers instead of repeating on every visual wrap row.
- Floating status pill word counts stay in sync with live editor content while typing.

## [v0.4.33] - 2026-03-03

### Added
- Added performance instrumentation for startup first-paint/first-keystroke and file-open latency in debug builds.
- Added iPad hardware-keyboard shortcut bridging for New Tab, Open, Save, Find, Find in Files, and Command Palette.
- Added local runtime reliability monitoring with previous-run crash bucketing and main-thread stall watchdog logging in debug.

### Improved
- Improved command palette behavior with fuzzy matching, command entries, and recent-selection ranking.
- Improved large-file responsiveness by forcing throttle mode during load/import and reevaluating after idle.
- Improved project-wide search on macOS via ripgrep-backed Find in Files with fallback scanning.
- Improved iPad toolbar usability with larger minimum touch targets for promoted actions.

### Fixed
- Fixed iPad keyboard shortcut implementation to avoid deprecated UIKit key-command initializer usage.
- Fixed startup restore flow to recover unsaved draft checkpoints before blank-document startup mode.
- Fixed command/find panels with explicit accessibility labels, hints, and initial focus behavior.

## [v0.4.32] - 2026-02-27

### Added
- Added native macOS `SettingsLink` wiring for the menu bar entry so it opens the Settings scene through the system path.

### Improved
- Improved macOS command integration by preserving the system app-settings command group and standard Settings routing behavior.
- Improved project-folder last-session restoration reliability by keeping security-scoped folder access active before rebuilding the sidebar tree.

### Fixed
- Fixed non-standard Settings shortcut mapping by restoring the macOS standard `Cmd+,` behavior.
- Fixed startup behavior when "Open with Blank Document" is enabled so launch always opens exactly one empty document.

## [v0.4.31] - 2026-02-25

### Added
- Added an AI Activity Log on macOS with a dedicated diagnostics window and menu entry to inspect startup/provider events.
- Added centralized macOS app command wiring for settings, AI diagnostics, updater, editor actions, and window-level command routing.
- Added a full Flux/command-pattern redesign completed in a parallel session.

### Improved
- Improved release automation resiliency in `scripts/release_all.sh` with fail-fast `gh` auth checks, workflow/runner prechecks, stricter workflow status handling, and retryable asset verification.
- Improved settings startup behavior to preserve user-selected tabs/preferences and avoid redundant refresh work when opening Settings.
- Improved Settings responsiveness by moving font discovery off the main thread and reducing unnecessary window configurator reapplication churn.
- Improved Swift 6 readiness with a full concurrency hardening audit completed beyond this patch scope.

### Fixed
- Fixed startup preference regressions that previously re-disabled completion and other editor behaviors on every launch.
- Fixed settings invocation edge cases on macOS by removing duplicate keyboard interception and avoiding double signaling when system Settings handling succeeds.
- Fixed release flow false-success scenarios by requiring notarized workflow success (`gh run watch --exit-status`) and surfacing failed-job logs immediately.

## [v0.4.30] - 2026-02-24

### Added
- Added a native macOS Markdown preview web view with template presets (Default, Docs, Article, Compact) and toolbar access.
- Added richer Markdown-to-HTML rendering for headings, lists, blockquotes, code fences, links, and inline formatting in preview mode.

### Improved
- Improved Markdown code-block typography/spacing in preview so fenced blocks render with tighter, editor-like line density.
- Improved editor-to-binding synchronization safeguards while the text view has focus to prevent stale-state overwrites during active interaction.

### Fixed
- Fixed cursor/caret jump regressions where selection could unexpectedly snap to a much earlier position after paste/update timing races.
- Fixed cursor stability during click placement/editing across Markdown and other text files by preserving live editor state during view updates.

## [v0.4.29] - 2026-02-23

### Added
- Added explicit English (`en`) and German (`de`) support strings for the Support/IAP settings surface to keep release copy consistent across locales.
- Added support-price freshness state with a visible “Last updated” timestamp in Support settings after successful App Store product refreshes.

### Improved
- Improved updater version normalization so release tags with suffix metadata (for example `+build`, `(build 123)`, or prefixed release labels) are compared using the semantic core version.
- Improved Support settings refresh UX with a loading spinner on the “Retry App Store” action and clearer status messaging when price data is temporarily unavailable.

### Fixed
- Fixed updater detection for same-version releases where build numbers differ, ensuring higher build updates are still detected correctly.
- Fixed release automation safety when tags already exist by validating both local and remote tag targets against `HEAD` before proceeding without `--retag`.

## [v0.4.28] - 2026-02-20

### Added
- Added faster large-file loading safeguards to keep full-content attachment reliable across repeated opens.
- Added cross-platform `Save As…` command wiring so renamed saves are accessible from toolbar/menu flows on macOS, iOS, and iPadOS.

### Improved
- Improved large HTML/CSV editing responsiveness by reducing expensive full-buffer sanitization and update-path overhead.
- Improved macOS Settings UX with smoother tab-to-tab size transitions and tighter dynamic window sizing.
- Improved iOS/iPadOS toolbar language picker sizing so compact labels remain single-line and avoid clipping.
- Improved iPadOS toolbar responsiveness by rebalancing promoted actions vs `...` overflow based on live window width.
- Improved iPadOS toolbar overflow stability to prevent temporary clipping/jitter of the `...` menu during interaction.

### Fixed
- Fixed an intermittent large-file regression where only an initial preview-sized portion (around ~500 lines) remained visible after reopen.
- Fixed iPadOS narrow-window tab overlap with window controls by increasing/adjusting tab strip leading clearance.
- Fixed macOS welcome/start screen presentation so it opens centered and remains draggable as a regular window.
- Fixed iPadOS top chrome spacing regression by restoring toolbar placement behavior to the pre-centering baseline.

### Frontend Catch-up (since v0.4.26)
- Consolidated iOS/iPadOS toolbar polish shipped after `v0.4.26`, including language token fitting, overflow action promotion, and menu stability under narrow multitasking layouts.
- Consolidated macOS first-launch UI behavior fixes shipped after `v0.4.26`, including welcome-window positioning and drag behavior consistency.

## [v0.4.27] - 2026-02-19

### Added
- Added compact iOS/iPadOS toolbar language labels and tightened picker widths to free toolbar space on smaller screens.

### Improved
- Improved iPad toolbar density/alignment so more actions are visible before overflow and controls start further left.
- Improved macOS translucent chrome consistency between toolbar, tab strip, and project-sidebar header surfaces.

### Fixed
- Fixed macOS project-sidebar top/header transparency bleed when unified translucent toolbar backgrounds are enabled.

## [v0.4.26] - 2026-02-19

### Added
- Added cross-platform bracket helper insertion controls: keyboard accessory helper on iOS/iPadOS and a toggleable helper bar on macOS.
- Added a dedicated macOS toolbar toggle to show/hide the bracket helper bar on demand.

### Improved
- Improved settings/navigation polish across iOS, iPadOS, and macOS, including tab defaults and visual consistency for support-focused flows.
- Improved release automation reliability for `v0.4.26` by validating and aligning versioning/preflight flow with current project state.

### Fixed
- Fixed iOS/iPadOS build regression in `NeonSettingsView` (`some View` opaque return inference failure).
- Fixed post-rebase project-tree compile break on macOS by restoring refresh-generation state wiring and compatible node construction.
- Fixed toolbar/theme consistency regressions that reintroduced pink-accent styling in iOS settings paths.

## [v0.4.25] - 2026-02-18

### Added
- Added completion/signpost instrumentation (`os_signpost`) for inline completion, syntax highlighting, and file save paths to support performance profiling.

### Improved
- Improved inline code completion responsiveness with trigger-aware scheduling, adaptive debounce, and short-lived context caching.
- Improved editor rendering performance with coalesced highlight refreshes and reduced heavy-feature work on very large documents.

### Fixed
- Fixed redundant save writes by skipping unchanged file content saves via content fingerprinting.
- Fixed macOS syntax-highlighting churn during typing by limiting many highlight passes to local edited regions when safe.

## [v0.4.24] - 2026-02-18

### Added
- Added Lua as a selectable editor language with filename/extension detection and syntax highlighting token support.

### Improved
- Improved iOS settings readability by increasing section contrast so grouped settings remain distinct from the background.
- Improved iOS top toolbar action order by placing Open File first for faster access.

### Fixed
- Fixed iOS toolbar overflow behavior to keep a single working three-dot overflow menu and preserve hidden actions.

## [v0.4.23] - 2026-02-16

### Added
- Added optional support-purchase content to Welcome Tour page 2, including live StoreKit price and direct purchase action.

### Improved
- Improved welcome-tour flow by moving Toolbar Map to the final page and updating toolbar shortcut hints for iPad hardware keyboards.
- Improved Settings editor-layout readability by left-aligning Editor tab section headers, controls, and helper text into a consistent single-column layout.

### Fixed
- Fixed Settings support UI to remove restore-purchase actions where restore flow is not supported in current settings workflow.
- Fixed Refresh Price behavior to re-evaluate StoreKit availability before refreshing product metadata.
- Fixed font chooser instability by removing the macOS `NSFontPanel` bridge path and using the in-settings font list selector flow.

## [v0.4.22] - 2026-02-16

### Added
- Added shared syntax-regex compilation cache to reuse `NSRegularExpression` instances across highlight passes on macOS and iOS.

### Improved
- Improved large-document editor responsiveness by avoiding full syntax-regex reprocessing on caret-only moves and updating only transient line/bracket/scope decorations.
- Improved iOS line-number gutter performance by caching line-count driven rendering and avoiding full gutter text rebuilds when the line count is unchanged.

### Fixed
- Fixed macOS line-number ruler hot-path overhead by replacing per-draw line-number scans with cached UTF-16 line-start indexing and O(log n) lookup.

## [v0.4.21] - 2026-02-16

### Added
- Added curated popular editor themes: Dracula, One Dark Pro, Nord, Tokyo Night, and Gruvbox.

### Improved
- Improved macOS self-hosted updater flow to download and verify releases in-app, then stage installation for background apply on app close/restart.
- Improved updater platform/channel safety by enforcing install actions only for direct-distribution macOS builds (never iOS/App Store).

### Fixed
- Fixed Main Thread Checker violations in `EditorTextView` by ensuring `NSTextView.string` and `selectedRange` snapshot reads occur on the main thread.
- Fixed Neon Glow theme token mapping to match intended palette readability (dark gray comments, exact `#003EFF` string blue).

## [v0.4.20] - 2026-02-16

### Added
- Added iOS editor paste fallback handling that forces safe plain-text insertion when rich pasteboard content is unavailable or unreliable.

### Improved
- Improved syntax token readability across themes with appearance-aware color tuning (darker vibrant tokens in Light mode, brighter tokens in Dark mode), with extra tuning for Neon Glow.

### Fixed
- Fixed iOS paste reliability regressions in the editor input view.
- Fixed line-number gutter/text overlap on large files by making gutter width dynamic based on visible digit count on both iOS and macOS.

## [v0.4.19] - 2026-02-16

### Added
- Added adaptive theme background normalization so selected themes follow appearance mode (light in Light mode, dark in Dark/System-dark mode) without changing theme identity.

### Improved
- Improved cross-platform editor readability by enforcing mode-aware base/background contrast for all built-in themes, including Neon Glow.

### Fixed
- Fixed macOS line-number ruler behavior where line numbers could disappear near end-of-document when scrolling to the bottom.
- Fixed iOS line-number gutter sync at bottom scroll positions by clamping gutter content offset to valid bounds.

## [v0.4.18] - 2026-02-15

### Added
- Added iOS/macOS regression coverage in the editor refresh path so syntax highlighting remains stable across toolbar/menu and focus transitions.

### Improved
- Improved editor rendering consistency by preventing view-update color assignments from overriding attributed syntax token colors.

### Fixed
- Fixed iOS issue where opening the toolbar `...` menu could temporarily drop syntax highlighting.
- Fixed macOS issue where moving focus away from the editor/window could temporarily drop syntax highlighting.

## [v0.4.17] - 2026-02-15

### Added
- Added translucency-toggle highlight refresh wiring so editor recoloring is explicitly re-triggered when window translucency changes.

### Improved
- Improved syntax-highlighting stability during appearance/translucency transitions by forcing an immediate refresh instead of waiting for unrelated edits.

### Fixed
- Fixed a macOS editor bug where toggling translucent window mode could temporarily hide syntax highlighting until another action (for example changing font size) forced a rehighlight.

## [v0.4.16] - 2026-02-14

### Added
- Added a release-doc synchronization gate to `release_all.sh` via `prepare_release_docs.py --check` so releases fail fast when docs are stale.
- Added a delegate-based updater download service that reports live progress into the update dialog.

### Improved
- Improved updater install flow to stay user-driven/manual after verification, with Finder handoff instead of in-place app replacement.
- Improved editor appearance switching so base text colors are enforced immediately on light/dark mode changes across macOS and iOS.

### Fixed
- Fixed light-mode editor base text color to consistently use dark text across themes.
- Fixed dark-mode editor base text color to consistently use light text across themes.
- Fixed updater dialog post-download actions to show manual install choices (`Show in Finder`/`View Releases`) with accurate progress and phase updates.

## [v0.4.15] - 2026-02-14

### Fixed
- Fixed the editor `Highlight Current Line` behavior on macOS so previous line background highlights are cleared and only the active line remains highlighted.

## [v0.4.14] - 2026-02-14

### Added
- Added centralized theme canonicalization with an explicit `Custom` option in settings so legacy/case-variant values resolve consistently across launches.
- Added a fallback GitHub Releases URL path in the updater dialog so `View Releases` always opens, even when no latest-release payload is cached.
- Added keychain-state restore/cleanup steps to notarized release workflows (and workflow templates) to prevent user keychain list/default/login mutations after signing jobs.

### Improved
- Improved macOS translucent-window rendering by enforcing unified toolbar style and full-size content behavior when translucency is enabled.
- Improved cross-platform theme application so iOS/macOS editor text + syntax colors respect the selected settings theme in both translucent and non-translucent modes.
- Improved iOS settings/action tint parity to use blue accent coloring consistent with macOS.

### Fixed
- Fixed updater release-source validation regression that could block manual update checks in local/Xcode runs.
- Fixed toolbar/titlebar visual mismatch where toolbar areas rendered too opaque/white when translucency was enabled.
- Fixed settings theme-selection drift by normalizing persisted theme values and applying canonical names on read/write.

## [v0.4.13] - 2026-02-14

### Added
- Added `scripts/run_selfhosted_notarized_release.sh` helper to trigger/watch the self-hosted notarized release workflow and verify uploaded assets.

### Improved
- Hardened updater repository-source validation to accept both `github.com/{owner}/{repo}` and GitHub REST API paths (`api.github.com/repos/{owner}/{repo}`).
- Improved updater behavior in local Xcode/DerivedData runs by disabling automatic install/relaunch in development runtime.

### Fixed
- Fixed update dialog failures caused by over-strict GitHub release-source path validation.
- Fixed startup reliability by removing eager Keychain token reads/migration on launch paths and treating missing-keychain datastore statuses as non-fatal token-missing cases.
- Fixed local debug key handling by using `UserDefaults` fallback in `DEBUG` builds to avoid blocking `SecItemCopyMatching` behavior during local runs.

## [v0.4.12] - 2026-02-14

### Added
- `scripts/release_all.sh` now accepts `notarized` as a positional alias, so `scripts/release_all.sh v0.4.12 notarized` works directly.

### Improved
- Hosted notarized release workflow now enforces Xcode 17+ to preserve the Tahoe light/dark `AppIcon.icon` pipeline.
- Release asset verification now runs in strict iconstack mode to ensure published assets contain `AppIcon.iconstack`.

### Fixed
- Removed Xcode 16 fallback icon-copy path that could produce Sequoia/non-light-dark icon payloads in release assets.

## [v0.4.11] - 2026-02-13

### Added
- ExpressionEngine language support in the editor language set.
- Plain text drag-and-drop support so dropped string content opens correctly in the editor.

### Improved
- Release/docs metadata with TestFlight beta link surfaced in project documentation and download guidance.
- Release pipeline compatibility for hosted environments with Xcode 16 fallback handling.

### Fixed
- Notarized release publishing now hard-fails when icon payload validation fails, preventing bad assets from being published.
- macOS Settings sizing now enforces a taller default window to avoid clipped controls.

## [v0.4.10] - 2026-02-13

### Added
- Release gate in `scripts/release_all.sh` now waits for a successful `Pre-release CI` run on the pushed commit before triggering notarization.

### Improved
- Hosted notarized workflow now allows an explicit Xcode 16+ fallback path when Xcode 17 is unavailable on GitHub-hosted runners.
- Settings window responsiveness on macOS by deferring/caching editor font list loading.

### Fixed
- Reduced settings-open latency by removing forced full-window redraw calls during appearance application.

## [v0.4.9] - 2026-02-13

### Added
- Pre-release CI workflow on `main`/PR with critical runtime checks, docs validation, and icon payload verification.
- Release dry-run workflow and local `scripts/release_dry_run.sh` command for pre-tag validation.
- Release runtime policy test suite (`ReleaseRuntimePolicyTests`) covering settings-tab routing, theme mapping, find-next cursor behavior, and subscription button state logic.

### Improved
- Unified release automation in `scripts/release_all.sh` to run preflight checks before tagging and to verify uploaded release assets after notarized publish.
- README changelog summary automation now keeps release summaries version-sorted and limited to the latest three entries.
- Notarized workflows now include compatibility fallbacks so older tags without `scripts/ci/*` can still be rebuilt and published.

### Fixed
- Fixed macOS toolbar Settings (gear) button path to open the Settings scene reliably via SwiftUI `openSettings`.
- Hardened release workflows with post-publish verification and rollback behavior (delete bad asset and mark release draft on verification failure).

## [v0.4.8] - 2026-02-12

### Added
- Extended release automation coverage for the next tag cycle, including synchronized README/changelog/welcome-tour release content updates.

### Improved
- macOS settings parity with iOS by wiring the `Open in Tabs` preference into live window tabbing behavior.
- Welcome Tour release highlights are now aligned with distribution content for current App Store/TestFlight-facing builds.

### Fixed
- Release workflow environment compatibility by removing hard `rg` dependency from docs validation steps.
- Release pipeline guard failures caused by placeholder release notes in the tag section.

## [v0.4.7] - 2026-02-12

### Added
- Indentation-based scope detection fallback for Python/YAML to render scoped-region and guide markers when bracket-only matching is not sufficient.
- Release workflow compatibility fallback for doc validation (`grep`-based checks), so release jobs no longer depend on `rg` being preinstalled on runners.

### Improved
- Scope/bracket highlighting stability by dropping stale asynchronous highlight passes and applying only the latest generation.
- Visibility of matched bracket tokens and scope guide markers for easier detection on iOS and macOS.

### Fixed
- Settings window opening/persistence path now uses the native Settings scene behavior, avoiding custom frame persistence conflicts.
- iOS appearance override handling for light/dark/system now applies consistently across app windows/scenes.

## [v0.4.6] - 2026-02-12

### Added
- Self-hosted notarized release workflow for macOS (`release-notarized-selfhosted.yml`) targeting macOS runners with Xcode 17+.
- Automated icon payload preflight in notarized release pipelines to block publishing assets with missing AppIcon renditions.
- Release automation wiring so `scripts/release_all.sh --notarized` triggers the self-hosted notarized workflow.

### Improved
- Release tooling robustness in `release_all.sh` / `release_prep.sh` for optional arguments and end-to-end docs flow.
- Welcome Tour release page automation now derives the first card from the selected changelog section during release prep.
- Notarized workflow now validates toolchain requirements for icon-composer-based app icon assets.

### Fixed
- Support purchase testing bypass is now hidden in distributed release builds (kept only for debug/simulator testing paths).
- Replaced deprecated receipt URL usage in support purchase gating with StoreKit transaction environment checks.
- Restored release icon source mapping to `AppIcon.icon` (dark/light icon pipeline) instead of using the fallback iOS icon set in release builds.

## [v0.4.5] - 2026-02-11

### Added
- Optional support purchase flow (StoreKit 2) with a dedicated Settings -> Support tab.
- Local StoreKit testing file (`SupportOptional.storekit`) and App Store review notes (`docs/AppStoreReviewNotes.md`).
- New cross-platform theme settings panel and iOS app icon asset catalog set.

### Improved
- Settings architecture cleanup: editor options consolidated into Settings dialog/sheet and aligned with toolbar actions.
- Language detection and syntax highlighting stability for newly opened tabs and ongoing edits.
- Sequoia/Tahoe compatibility guards and cross-platform settings presentation behavior.
- Consolidated macOS app icon source to a single `Resources/AppIcon.icon` catalog (removed duplicate `Assets.xcassets/AppIcon.icon`).

### Fixed
- iOS build break caused by missing settings sheet state binding in `ContentView`.
- Find panel behavior (`Cmd+F`, initial focus, Enter-to-find-next) and highlight-current-line setting application.
- Line number ruler rendering overlap/flicker issues from previous fragment enumeration logic.
- Editor text sanitization paths around paste/tab/open flows to reduce injected visible whitespace glyph artifacts.
- Prevented reintroduced whitespace/control glyph artifacts (`U+2581`, `U+2400`–`U+243F`) during typing/paste by hardening sanitizer checks in editor update paths.
- macOS line-number gutter redraw/background mismatch so the ruler keeps the same window/editor tone without white striping.

## [v0.4.4-beta] - 2026-02-09

### Added
- Inline code completion ghost text with Tab-to-accept behavior.
- Starter templates for all languages and a toolbar insert button.
- Welcome tour release highlights and a full toolbar/shortcut guide.
- Language detection tests and a standalone test target.
- Document-type registration so `.plist`, `.sh`, and general text files open directly in the editor on macOS and iOS/iPadOS.
- Release Assistant helper app plus scripted workflow for uploading `v0.4.4-beta`.

### Improved
- Language detection coverage and heuristics, including C and C# recognition.
- Toolbar Map card in the welcome tour now wraps the button grid inside a taller inner frame to keep the cards inside the border.

### Fixed
- Language picker behavior to lock the selected language and prevent unwanted resets.

## [v0.4.3-beta] - 2026-02-08

### Added
- Syntax highlighting for **COBOL**, **Dotenv**, **Proto**, **GraphQL**, **reStructuredText**, and **Nginx**.
- Language picker/menu entries for the new languages.
- Sample fixtures for manual verification of detection and highlighting.
- macOS document-type registration for supported file extensions.

### Improved
- Extension and dotfile language detection for `.cob`, `.cbl`, `.cobol`, `.env*`, `.proto`, `.graphql`, `.gql`, `.rst`, and `.conf`.
- Opening files from Finder/Open With now reuses the active window when available.

## [v0.4.2-beta] - 2026-02-08

### Added
- Syntax highlighting profiles for **Vim** (`.vim`), **Log** (`.log`), and **Jupyter Notebook JSON** (`.ipynb`).
- Language picker/menu entries for `vim`, `log`, and `ipynb` across toolbar and app command menus.

### Improved
- Extension and dotfile language detection for `.vim`, `.log`, `.ipynb`, and `.vimrc`.
- Header-file default mapping by treating `.h` as `cpp` for more practical C/C++ highlighting.

### Fixed
- Scoped toolbar and menu commands to the active window to avoid cross-window side effects.
- Routed command actions to the focused window's `EditorViewModel` in multi-window workflows.
- Unified state persistence for Brain Dump mode and translucent window background toggles.
- Removed duplicate `Cmd+F` shortcut binding conflict between toolbar and command menu.
- Stabilized command/event handling across macOS and iOS builds.

## [v0.4.1-beta] - 2026-02-07

### Improved
- Prepared App Store security and distribution readiness for the `v0.4.1-beta` release.
- Added release/distribution documentation and checklist updates for submission flow.

## [v0.4.0-beta] - 2026-02-07

### Improved
- Improved editor UX across macOS, iOS, and iPadOS layouts.
- Refined cross-platform editor behavior and UI polish for the first beta line.

## [v0.3.3-alpha] - 2026-02-06

### Documentation
- Updated README content and presentation.

## [v0.3.2-alpha] - 2026-02-06

### Changed
- Refactored the editor architecture by splitting `ContentView` into focused files/extensions.

### Added
- Right-side project structure sidebar with recursive folder tree browsing.
- Dedicated blank-window flow with isolated editor state.
- Enhanced find/replace controls (regex, case-sensitive, replace-all status).

### Fixed
- Markdown highlighting over-coloring edge cases.
- Window/sidebar translucency consistency and post-refactor access-control issues.

## [v0.3.1-alpha] - 2026-02-06

### Fixed
- Line number ruler scrolling and update behavior.
- Translucency rendering conflicts in line-number drawing.

## [v0.3.0-alpha] - 2026-02-06

### Changed
- Established the `v0.3.x` alpha release line.
- Consolidated docs/release presentation updates and baseline packaging cleanup for the next iteration.

## [v0.2.9-alpha] - 2026-02-05

### Improved
- Improved Apple Foundation Models integration and streaming reliability.
- Added stronger availability checks and fallback behavior for model completion.

### Fixed
- Fixed streaming delta handling and optional-unwrapping issues in Apple FM output flow.

## [v0.2.8-1-alpha] - 2026-02-05

### Notes
- Re-tag of the Apple Foundation Models integration/stability update line.
- No functional differences documented from `v0.2.9-alpha` content.

## [v0.2.8-alpha] - 2026-02-05

### Improved
- Improved Apple Foundation Models integration and health-check behavior.
- Added synchronous and streaming completion APIs with graceful fallback.

### Fixed
- Fixed stream content delta computation and robustness in partial-response handling.

## [v0.2.7-alpha] - 2026-02-04

### Added
- Added Grok and Gemini provider support for inline code completion.

### Fixed
- Fixed exhaustive switch coverage in AI client factory/provider routing.

## [v0.2.6-alpha] - 2026-01-31

### Changed
- Packaged and uploaded the next alpha iteration for distribution.

## [v0.2.5-alpha] - 2026-01-25

### Improved
- Delayed hover popovers to reduce accidental toolbar popups.
- Improved auto language detection after drag-and-drop editor input.

## [v0.2.4-alpha] - 2026-01-25

### Changed
- Integrated upstream/mainline changes as part of alpha iteration merge.

## [v0.2.3-alpha] - 2026-01-23

### Improved
- Improved line numbering behavior for more consistent rendering.
- Added syntax highlighting support for **Bash** and **Zsh**.
- Added a function to open multiple files at once.

### Fixed
- Fixed line number rendering issues during scrolling and in larger files.

## [v0.2.2-alpha] - 2026-01-22

### Enhanced
- Added automatic language selection using the Apple FM model.
- Updated toolbar layout and implemented AI selector support.

## [v0.2.1-alpha] - 2026-01-21

### Improved
- Updated UI with sidebar/layout fixes.
- Fixed language selector behavior for syntax highlighting.
- Improved focus behavior for text view interactions.
