# Markdown Syntax Reference

What the Neon Vision Editor Markdown preview renders, and how. The same renderer is used for the live preview, HTML export, PDF export, and Quick Look. For the editing commands (formatting bar, tables, lists, Check Links) see the [Markdown chapter of the User Guide](USER_GUIDE.md#markdown).

## Dialect

The preview parses Markdown with Apple's [swift-markdown](https://github.com/swiftlang/swift-markdown) (cmark-gfm). Choose the dialect in **Settings > Themes > Markdown Preview > Dialect**:

| Dialect | Use it for |
|---|---|
| **GitHub Flavored Markdown** (default) | READMEs and docs that should look like on GitHub. Adds tables, task lists, strikethrough, autolinks, and footnotes. |
| **CommonMark** | Strict CommonMark documents. Footnotes are not processed. |

## Text

| You write | You get |
|---|---|
| `**bold**` or `__bold__` | **bold** (`Cmd+B`) |
| `*italic*` or `_italic_` | *italic* (`Cmd+I`) |
| `~~strike~~` | ~~strike~~ |
| `` `code` `` | `code` |
| `[text](https://example.com "title")` | a link (`Cmd+K`) |
| `https://example.com` | a bare URL becomes a link |
| Two spaces or `\` at the end of a line | a line break |

## Headings and links

`#` to `######` make headings. Every heading gets a GitHub-style id: lowercase, spaces become `-`, punctuation is dropped, and repeated titles get `-1`, `-2`. So `## Getting Started` can be linked as `[see above](#getting-started)`, and the link scrolls the preview.

Links to other local Markdown files open them in a new tab; `guide.md#setup` also scrolls to that heading. Links to other non-text files (archives, videos) reveal the file in the Finder on the Mac. `javascript:`, `vbscript:`, and `data:` links are not made clickable.

## Lists and tasks

```markdown
- Bullets with -, * or +
  - Nested by indenting
3. Ordered lists keep their start number,
4. so this list starts at 3

- [ ] Open task
- [x] Done task
```

Task boxes toggle with `Shift+Cmd+X` in the editor. **Renumber List** fixes ordered-list numbers, and Return continues the list.

## Quotes and alerts

`> text` is a block quote. GitHub alerts render as colored callouts:

```markdown
> [!NOTE]
> Useful information.

> [!WARNING]
> Something to be careful about.
```

The five kinds are `NOTE`, `TIP`, `IMPORTANT`, `WARNING`, and `CAUTION`.

## Code

Fenced blocks with ` ``` ` or `~~~` and indented code (four spaces) are supported. Write the language after the fence, such as ` ```swift `, for syntax coloring.

## Tables (GFM)

```markdown
| Name  | Price | Stock |
|:------|------:|:-----:|
| Apple |  1.20 |  yes  |
```

Colons in the separator row set left, right, or centered alignment. **Format Table** aligns the columns in the source, and **Paste as Table** turns spreadsheet cells or CSV text into a table.

## Footnotes (GFM)

```markdown
Text with a note.[^1]

[^1]: The note, listed at the end of the preview with a link back.
```

## Front matter

A YAML block at the very top, between `---` lines (closing with `---` or `...`), is shown as a small key/value table above the document instead of as text.

```markdown
---
title: Release notes
date: 2026-12-18
---
```

## Math

Formulas render offline with a bundled copy of KaTeX.

| Inline | Display (own block) |
|---|---|
| `$E = mc^2$` | `$$ … $$` |
| `\(E = mc^2\)` | `\[ … \]` |

Math inside code spans and code blocks is left alone.

## Mermaid diagrams

A ` ```mermaid ` block with a simple flowchart (starting with `graph` or `flowchart`, such as `graph TD`, with nodes and arrows) is drawn as a diagram. Other Mermaid diagram types, such as sequence or class diagrams, are shown as their source in a labeled box.

```mermaid
graph LR
  A[Write] --> B[Preview]
  B --> C[Export]
```

## Images

```markdown
![Alt text](assets/screenshot.png)
```

- Local images up to 10 MB show in the preview, including HEIC. The alt text becomes a caption.
- Paste or drop an image into a saved document to copy it into an assets folder next to the document and insert this link.
- Remote images (`https://…`) are not loaded, for privacy. They show as a "Remote image" link instead.

## Raw HTML

Simple, passive HTML such as `<kbd>`, `<sub>`, `<details>`, or `<img>` with a local source is kept. HTML that could run code or load content is shown as plain text instead: `<script>`, `<iframe>`, `<style>`, `<form>` and other form controls, `on…=` event attributes, `javascript:` URLs, and remote sources other than images.

## Not supported

- Mermaid diagrams other than simple flowcharts render as source.
- Remote images and remote embeds are not loaded.
