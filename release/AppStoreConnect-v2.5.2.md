# App Store Connect text — v2.5.2

For the 2.5.2 versions on macOS, iOS/iPadOS and visionOS (English U.S.). Build 1224 or later (release prep allocates one build above develop's 1223).

- Archive locally from the v2.5.2 tag with the `Neon Vision Editor AppStore` scheme.
- Keywords and Promotional Text unchanged.
- iOS needs an App Clip default experience for the new version; copy it from the previous iOS version.
- State on 2026-12-18: iOS 2.5.1 (1220) and visionOS 2.5.1 (1219) are live. macOS 2.5.1 (1219) is IN_REVIEW; the live Mac version is still 2.4.2. A new Mac version can only be created once 2.5.1 is approved or its review is cancelled.
- Mac text: use **Mac (2.5.1 already released)** if Mac 2.5.1 is approved and released before 2.5.2 is submitted. Use **Mac (replaces 2.5.1)** if the 2.5.1 review is cancelled, because Mac users then go straight from 2.4.2 to 2.5.2.
- iPhone, iPad and Vision Pro have no visible changes since 2.5.1: the new items are Mac-only (the Transform menu, the scroll fix, dictation drawing, the toolbar menu). The iPad launch fix already shipped in iOS 2.5.1 (1220).

## What's New — Mac (2.5.1 already released)
```text
Fixes and refinements:
• Editor > Transform has Convert to Uppercase and Convert to Lowercase, for the selection or the caret line.
• The end of a document stays reachable after pasting text that wraps over several lines.
• Dictation and input-method text appear at the insertion point instead of a line higher behind the text above.
• A Markdown Formatting menu in the window toolbar holds the formatting commands for Markdown documents.
• The floating Markdown formatting bar is off by default; turn it on from the toolbar menu or in Settings.
• The floating formatting bar keeps its full width after expanding.

Your documents, preferences, and sessions carry over automatically.
```

## What's New — Mac (replaces 2.5.1)
```text
Markdown, rendered like on GitHub:
• The preview uses Apple's swift-markdown parser: nested lists, nested quotes, indented code, list items with several paragraphs and ordered lists that start at any number render correctly.
• Footnotes, GitHub alerts (Note, Tip, Important, Warning, Caution) and YAML front matter.
• Links in the preview work: #heading links scroll, and links to local Markdown files open in a tab, at the linked heading.
• Check tasks by clicking their box in the preview, or with Shift-Command-X in the editor.
• Paste or drop an image into a saved Markdown document to store it in an assets folder and insert its link. If the folder isn't accessible yet, the app asks for access.
• Markdown > Format Table aligns columns; Tab and Shift-Tab move between cells; insert or delete rows and columns.
• Paste as Table turns spreadsheet cells or CSV into a table; Paste as Markdown converts rich text from web pages, Notes, Pages or Word.
• Numbered lists renumber themselves when you press Return, and Renumber List fixes edited lists.
• Check Links finds links and images whose file or heading doesn't exist.
• A Markdown Formatting menu in the window toolbar; the floating formatting bar is optional.
• Paste a URL over selected text to make a link, export the preview as HTML, and see the word count of selected text.
• Quick Look shows code blocks, lists, task lists, quotes, tables and front matter.

Also new:
• Editor > Transform has Convert to Uppercase and Convert to Lowercase.
• The end of a document stays reachable after pasting text that wraps over several lines.
• Dictation and input-method text appear at the insertion point.

Your documents, preferences, and sessions carry over automatically.
```

## What's New — iPhone and iPad
```text
This update keeps iPhone and iPad in step with version 2.5.2 on the Mac. There are no visible changes on iPhone and iPad.
```

## What's New — Apple Vision Pro
```text
This update keeps Apple Vision Pro in step with version 2.5.2 on the Mac. There are no visible changes on Apple Vision Pro.
```

## App Review notes (prepended to the existing notes)
```text
Version 2.5.2 contains no changes to purchases, privacy, data collection, or AI behavior. Sandboxing in the App Store build is unchanged.
What changed: on the Mac, Convert to Uppercase and Convert to Lowercase in the Editor > Transform menu, a fix that keeps the end of a document reachable after pasting wrapped text, dictation and input-method text drawn at the insertion point, and a Markdown Formatting menu in the window toolbar (the floating formatting bar is now off by default). No functional changes on iPhone, iPad or Apple Vision Pro.
```
