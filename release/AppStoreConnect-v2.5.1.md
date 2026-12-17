# App Store Connect text — v2.5.1

For the 2.5.1 versions on macOS, iOS/iPadOS and visionOS (English U.S.). Build 1218 or later.

- Archive locally from the v2.5.1 tag with the `Neon Vision Editor AppStore` scheme.
- Keywords and Promotional Text unchanged.
- iOS needs an App Clip default experience for the new version; copy it from the previous iOS version.
- iOS 2.5.0 already shipped the Markdown release, so the iOS text lists only what changed since. macOS and visionOS skipped 2.5.0 and get the full Markdown text.
- The iOS 2.5.1 version already carries the new product page header (text-only); keep it.

## What's New — Mac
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
• Paste a URL over selected text to make a link.
• Export the preview as an HTML file.
• Selected text shows its word count and reading time.
• The AI suggestion bubble avoids covering your text.
• Quick Look shows code blocks, lists, task lists, quotes, tables and front matter.
• Project Preview cards appear left of the editor by default.

Your documents, preferences, and sessions carry over automatically.
```

## What's New — iPhone and iPad
```text
New Markdown commands, plus fixes and refinements:
• Insert or delete table rows and columns, Paste as Table for spreadsheet cells or CSV, and Paste as Markdown for rich text from web pages, Notes, Pages or Word.
• Numbered lists renumber themselves when you press Return, and Renumber List fixes edited lists.
• Check Links finds links and images whose file or heading doesn't exist.
• Smoother scrolling in long documents while a bracket is highlighted.
• Pasted photos stay JPEG and upright instead of becoming large PNG files.
• On iPad with several windows, a pasted image goes only into the document you pasted into.
• With a hardware keyboard on iPad, Tab and Shift-Tab move between table cells.
• Larger local images and HEIC images show in the preview, and documents with many images update faster.
• A link such as guide.md#setup opens the document at that heading.
• Footnotes and task checkboxes inside footnotes work correctly.
```

## What's New — Apple Vision Pro
```text
Markdown, rendered like on GitHub:
• The preview uses Apple's swift-markdown parser: nested lists, nested quotes, indented code and ordered lists that start at any number render correctly.
• Footnotes, GitHub alerts (Note, Tip, Important, Warning, Caution) and YAML front matter.
• Links in the preview work: #heading links scroll, and links to local Markdown files open in a tab, at the linked heading.
• Check tasks by tapping their box in the preview.
• Paste an image into a saved Markdown document to store it in an assets folder and insert its link.
• Markdown > Format Table aligns columns; insert or delete rows and columns.
• Paste as Table turns spreadsheet cells or CSV into a table; Paste as Markdown converts rich text.
• Numbered lists renumber themselves, and Check Links finds broken local links.
• Paste a URL over selected text to make a link.
• Export the preview as an HTML file.
• Selected text shows its word count and reading time.

Your documents, preferences, and sessions carry over automatically.
```

## App Review notes (prepended to the existing notes)
```text
Version 2.5.1 contains no changes to purchases, privacy, data collection, or AI behavior. Sandboxing is unchanged: pasted images are written next to the Markdown document only where the user has granted folder access (an opened project folder, or on the Mac a folder the user picks in the standard Open panel when asked).
What changed: a new Markdown parser (Apple's open-source swift-markdown) for the preview, footnotes, alerts and front matter, working preview links, task checkboxes in the preview, image paste into an assets folder, table formatting, smart link paste, HTML export, selection word count, a richer Markdown Quick Look preview on Mac, Markdown table/paste/list/link-check commands (all local; Check Links never contacts the network), and fixes for these features.
```
