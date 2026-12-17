<p align="center"><a href="https://apps-h3p.com"><img alt="Docs on h3p apps" src="https://img.shields.io/badge/Docs-h3p%20apps-111827?style=for-the-badge"></a><a href="https://buymeacoffee.com/h3pdesign"><img alt="Buy Me a Coffee" src="https://img.shields.io/badge/Buy%20Me%20a-Coffee-FFDD00?style=for-the-badge&logo=buymeacoffee&logoColor=111827"></a><a href="https://www.patreon.com/h3p"><img alt="Support on Patreon" src="https://img.shields.io/badge/Support%20on-Patreon-F96854?style=for-the-badge&logo=patreon&logoColor=white"></a><a href="https://www.paypal.com/paypalme/HilthartPedersen"><img alt="Support via PayPal" src="https://img.shields.io/badge/Support%20via-PayPal-0070BA?style=for-the-badge&logo=paypal&logoColor=white"></a></p>

> Prepared release: **v2.5.1** — not published. See [candidate notes](CHANGELOG.md).

<p align="center">
  <a href="https://github.com/h3pdesign/Neon-Vision-Editor/releases"><img alt="Latest Release" src="https://img.shields.io/badge/release-v2.4.3-0A84FF"></a>
  <a href="https://apps.apple.com/de/app/neon-vision-editor/id6758950965"><img alt="Platforms" src="https://img.shields.io/badge/platforms-macOS%20%7C%20iOS%20%7C%20iPadOS%20%7C%20visionOS-0A84FF"></a>
  <a href="https://github.com/h3pdesign/Neon-Vision-Editor/actions/workflows/release-github-only.yml"><img alt="Primary Release" src="https://img.shields.io/github/actions/workflow/status/h3pdesign/Neon-Vision-Editor/release-github-only.yml?branch=main&label=Primary%20Release"></a>
  <a href="https://github.com/h3pdesign/Neon-Vision-Editor/blob/main/SECURITY.md"><img alt="Security Policy" src="https://img.shields.io/badge/security-policy-22C55E"></a>
  <a href="https://github.com/h3pdesign/Neon-Vision-Editor/commits/main"><img alt="SSH Signed Commits" src="https://img.shields.io/badge/commits-SSH%20signed-2563EB"></a>
  <a href="https://github.com/h3pdesign/Neon-Vision-Editor/blob/main/LICENSE"><img alt="License: Apache 2.0" src="https://img.shields.io/badge/license-Apache--2.0-green.svg"></a>
</p>

<p align="center">&nbsp;</p>

<div align="center">
  <img src="docs/images/readme-wordmark.svg" alt="Neon Vision Editor wordmark" width="680"/><br>
  <img src="docs/images/readme-hero-accent.svg" alt="Neon Vision Editor accent line" width="180"/>
</div>

<p align="center">&nbsp;</p>

<p align="center">
  <img src="docs/images/NeonVisionEditorIcon.png?v=20260310" alt="Neon Vision Editor Logo" width="228"/>
</p>

<p align="center">
  <strong>Neon Vision Editor</strong>
</p>

<p align="center">
  <strong><span style="font-size: 1.2em;">A native editor for markdown, notes, and code across macOS, iPhone, iPad, and Apple Vision Pro.</span></strong>
</p>

<p align="center">
  Minimal by design. Quick edits, fast file access, no IDE bloat.
</p>

<p align="center">&nbsp;</p>

<p align="center">
  <strong>Download:</strong>
  <a href="https://github.com/h3pdesign/Neon-Vision-Editor/releases">GitHub Releases</a>
  ·
  <a href="https://apps.apple.com/de/app/neon-vision-editor/id6758950965">App Store</a>
  ·
  <a href="https://testflight.apple.com/join/YWB2fGAP">TestFlight</a>
</p>

<p align="center">
  <a href="docs/images/readme-hero-macos-light.png">
    <img src="docs/images/readme-hero-macos-light.png" alt="Neon Vision Editor macOS light editor with code minimap" width="96%">
  </a>
</p>

> Status: **active release**  
> Latest release: **v2.4.3**
> Next release target: **v2.4.4**
> Platforms: **macOS 14.6+**, **iOS / iPadOS 18.6+**, **visionOS 26.5+**, with a Neon Pulse companion for **watchOS 11+**
> Mac hardware: Apple Silicon only (Intel Macs are not supported since v1.8.3)
> Direct GitHub release: **v2.4.3** / App Store and TestFlight availability varies by platform and review status
> Last updated (README): **2026-12-15** for latest release **v2.4.3**

## What's New in v2.4.2 and v2.4.3

### Why Upgrade

- v2.4.3: On the Mac, File > Reopen Closed Tab (Shift-Command-T) brings back the files you closed, most recent first.
- v2.4.3: On the Mac, Editor > Bookmarks marks lines with Command-F2, and F2 and Shift-F2 jump between them.
- v2.4.3: On the Mac, Expand Selection (Control-Shift-Command-Right Arrow) grows a selection from word to brackets, line and document.

### v2.4.3 Highlights

- Custom tab names are restored with their unsaved documents when the app reopens your session.
- New untitled documents get distinct numbers, such as Untitled 1 and Untitled 2, instead of all being called Untitled 1.
- Shrink Selection (Control-Shift-Command-Left Arrow) steps back through the selections that Expand Selection made.
- Bookmarks move with their lines while you type, and Clear Bookmarks removes them all.
- Project Previews group their cards by folder: files in the project folder come first, then each subfolder under its path relative to the project.

### v2.4.2 Context

- v2.4.2: Syntax colors stay readable in every theme, in light and dark appearance.
- v2.4.2: Code inside Markdown fenced blocks is highlighted as code, not as headings and lists.
- v2.4.2: Save errors, the menu bar status and counts appear in your language, and VoiceOver names the toolbar buttons.

### v2.4.2 Highlights

- Hard-to-read theme colors, such as Neon Glow's blue strings, now meet the WCAG AA contrast ratio. Colors you picked are kept.
- In Markdown, list items color only their bullet, and plain prose is no longer colored like front matter.

## Start Here

- Jump: [Download](#download) | [Install](#install) | [Features](#features) | [User Guide](docs/USER_GUIDE.md) | [Contributing](#contributing)
- Quick install: [GitHub Releases](https://github.com/h3pdesign/Neon-Vision-Editor/releases), [App Store](https://apps.apple.com/de/app/neon-vision-editor/id6758950965), [TestFlight](https://testflight.apple.com/join/YWB2fGAP)
- Need help quickly: [Troubleshooting](docs/USER_GUIDE.md#troubleshooting) | [FAQ](#faq) | [Known Issues](#known-issues)

| For | Not For |
|---|---|
| Fast native editing across macOS, iOS, iPadOS, and visionOS with quick startup and low UI overhead | Full IDE workflows with deep refactoring/debugger stacks |
| Markdown writing, notes, and script/config edits with highlighting and preview | Teams that require Windows or Linux support |
| Users who want quick file access without project-system bloat | Users expecting full desktop-IDE parity on iPhone |

## Table of Contents

<p align="center">
  <a href="#release-channels">Release Channels</a> ·
  <a href="#download">Download</a> ·
  <a href="#install">Install</a> ·
  <a href="#features">Features</a> ·
  <a href="#platform-gallery">Platform Gallery</a> ·
  <a href="#platforms">Platforms</a> ·
  <a href="#keyboard-shortcuts">Keyboard Shortcuts</a> ·
  <a href="#faq">FAQ</a>
</p>
<p align="center">
  <a href="#project-documentation">Project Documentation</a> ·
  <a href="#architecture-at-a-glance">Architecture</a> ·
  <a href="#roadmap-near-term">Roadmap</a> ·
  <a href="#changelog">Changelog</a> ·
  <a href="#privacy--security">Privacy & Security</a> ·
  <a href="#contributing">Contributing</a> ·
  <a href="#support--feedback">Support & Feedback</a> ·
  <a href="#download-metrics">Download Metrics</a>
</p>

## Release Channels

<div align="center">
  <table>
    <thead>
      <tr>
        <th>Channel</th>
        <th>Best for</th>
        <th>Delivery</th>
        <th>Current status</th>
      </tr>
    </thead>
    <tbody>
      <tr>
        <td><img alt="Stable" src="https://img.shields.io/badge/Stable-22C55E?style=flat-square"></td>
        <td>Direct notarized builds and fastest stable updates</td>
        <td><a href="https://github.com/h3pdesign/Neon-Vision-Editor/releases">GitHub Releases</a></td>
        <td>v2.4.3 release docs current; v2.4.3 direct download current</td>
      </tr>
      <tr>
        <td><img alt="Store" src="https://img.shields.io/badge/Store-0A84FF?style=flat-square"></td>
        <td>Apple-managed install/update flow</td>
        <td><a href="https://apps.apple.com/de/app/neon-vision-editor/id6758950965">App Store</a></td>
        <td>Each platform updates after its own App Review; see the <a href="#download">Download</a> table</td>
      </tr>
      <tr>
        <td><img alt="Beta" src="https://img.shields.io/badge/Beta-F59E0B?style=flat-square"></td>
        <td>Early testing of upcoming changes</td>
        <td><a href="https://testflight.apple.com/join/YWB2fGAP">TestFlight</a></td>
        <td>Public-link builds can be older than the App Store releases</td>
      </tr>
    </tbody>
  </table>
</div>

## Download

Prebuilt binaries are available on [GitHub Releases](https://github.com/h3pdesign/Neon-Vision-Editor/releases).

The direct GitHub release is currently ahead of the iOS/iPadOS App Store version. The App Store version may temporarily lag while updates are in Apple review.

| Channel | Platform | Best For | Download | Release Track | Notes |
|---|---|---|---|---|---|
| **Stable** | macOS | Direct notarized builds and fastest stable updates | [GitHub Releases](https://github.com/h3pdesign/Neon-Vision-Editor/releases) | **v2.4.3** | Current direct download |
| **Store** | iOS / iPadOS | Apple-managed installs and updates | [Neon Vision Editor on the App Store](https://apps.apple.com/de/app/neon-vision-editor/id6758950965) | **v2.4.2** | Current public App Store listing |
| **Store status** | macOS | Apple-managed installs and updates | [Neon Vision Editor on the Mac App Store](https://apps.apple.com/de/app/neon-vision-editor/id6758950965) | **v2.3.4** | The Mac App Store version can trail the GitHub release while App Review is pending. It has no `nve` helper or Sparkle updater |
| **Store** | visionOS | Apple-managed installs and updates | [Neon Vision Editor on the App Store](https://apps.apple.com/de/app/neon-vision-editor/id6758950965) | **v2.3.5** | Updates after its own App Review |
| **Beta** | iOS / iPadOS / macOS / visionOS | Testing upcoming changes before stable | [TestFlight Invite](https://testflight.apple.com/join/YWB2fGAP) | **v2.3.2 (1193)** | Latest active build verified in the public group on 2026-12-09 |

App Store versions were verified on 2026-12-09. Builds awaiting App Review or TestFlight beta review are separate from builds available to install.

## Install

Install the official Homebrew cask:

```bash
brew install --cask neon-vision-editor
```

Or install the latest release directly:

```bash
curl -fsSL https://raw.githubusercontent.com/h3pdesign/Neon-Vision-Editor/main/scripts/install.sh | sh
```

Both can install into `$HOME/Applications` without an admin password, and the direct build bundles an optional `nve` command line helper. See [Install and update](docs/USER_GUIDE.md#install-and-update) in the User Guide and [`docs/CommandLineHelper.md`](docs/CommandLineHelper.md).

## Features

Neon Vision Editor keeps the surface minimal and focuses on fast writing/coding workflows.
The [User Guide](docs/USER_GUIDE.md#features) describes every feature in detail.

<p align="center">
  <strong>Editing Core</strong>
</p>
<p align="center">
  <img alt="Fast Editing" src="https://img.shields.io/badge/Fast%20Editing-Tabbed%20%2B%20Large%20Files-22C55E?style=for-the-badge">
  <img alt="Invisible Characters" src="https://img.shields.io/badge/Invisible%20Chars-iPhone%20%2B%20iPad%20Aligned-14B8A6?style=for-the-badge">
  <img alt="Tabs" src="https://img.shields.io/badge/Tabs-Double--Click%20Close-4F46E5?style=for-the-badge">
  <img alt="Syntax Highlighting" src="https://img.shields.io/badge/Syntax-Swift%206%20Ready-0A84FF?style=for-the-badge">
  <img alt="TeX Support" src="https://img.shields.io/badge/TeX%2FLaTeX-Syntax%20Highlighting-14B8A6?style=for-the-badge">
  <img alt="Regex Find Replace" src="https://img.shields.io/badge/Find%20%26%20Replace-Regex%20Ready-F59E0B?style=for-the-badge">
  <img alt="Code Minimap" src="https://img.shields.io/badge/Code%20Minimap-Off%20By%20Default-9333EA?style=for-the-badge">
  <img alt="Vim Mode" src="https://img.shields.io/badge/Vim%20Mode-Hardware%20Keyboard-059669?style=for-the-badge">
</p>
<p align="center">
  <strong>Navigation & Preview</strong>
</p>
<p align="center">
  <img alt="Quick Open" src="https://img.shields.io/badge/Quick%20Open-Cmd%2BP-7C3AED?style=for-the-badge">
  <img alt="Project Sidebar" src="https://img.shields.io/badge/Project%20Sidebar-Files%20%2F%20Search%20%2F%20Git%20%2F%20Terminal-0891B2?style=for-the-badge">
  <img alt="Terminal Sidebar" src="https://img.shields.io/badge/Terminal-Sidebar%20Session-6366F1?style=for-the-badge">
  <img alt="CLI" src="https://img.shields.io/badge/CLI-nve%20Helper-111827?style=for-the-badge">
  <img alt="Indexed Search" src="https://img.shields.io/badge/Find%20in%20Files-No%20Default%20Replace%20Selection-2563EB?style=for-the-badge">
  <img alt="Diff View" src="https://img.shields.io/badge/Diff%20View-Stable%20Sidebar%20Width-16A34A?style=for-the-badge">
  <img alt="Preview" src="https://img.shields.io/badge/Preview-Markdown%20%2F%20HTML%20%2F%20SVG%20%2F%20PDF%20%2F%20PNG-DB2777?style=for-the-badge">
  <img alt="Markdown PDF Export" src="https://img.shields.io/badge/Markdown%20PDF-Paginated%20%2B%20One--Page-7C3AED?style=for-the-badge">
  <img alt="Remote Sessions" src="https://img.shields.io/badge/Remote-Browse%20%2B%20Explicit%20Save-0F766E?style=for-the-badge">
</p>
<p align="center">
  <strong>Platform, Output & Customization</strong>
</p>
<p align="center">
  <img alt="Cross Platform" src="https://img.shields.io/badge/Cross--Platform-macOS%20%7C%20iOS%20%7C%20iPadOS%20%7C%20visionOS-2563EB?style=for-the-badge">
  <img alt="Text Export" src="https://img.shields.io/badge/Text%20Export-Markdown%20%2B%20Swift%20Types-0A84FF?style=for-the-badge">
  <img alt="Code Snapshot" src="https://img.shields.io/badge/Code%20Snapshot-Share%20Images-F97316?style=for-the-badge">
  <img alt="Themes" src="https://img.shields.io/badge/Themes-30%20Palettes%20%2B%20Custom-DB2777?style=for-the-badge">
  <img alt="Shared File Sync" src="https://img.shields.io/badge/Shared%20Files-Open%20Tab%20Sync-14B8A6?style=for-the-badge">
  <img alt="iCloud Settings Sync" src="https://img.shields.io/badge/iCloud-Appearance%20%2B%20Themes-0EA5E9?style=for-the-badge">
</p>
<p align="center">
  <strong>Safety & Privacy</strong>
</p>
<p align="center">
  <img alt="Safety" src="https://img.shields.io/badge/Safety-Unsupported%20File%20Guards-EA580C?style=for-the-badge">
  <img alt="Safe Mode" src="https://img.shields.io/badge/Safe%20Mode-Startup%20Recovery-E11D48?style=for-the-badge">
  <img alt="Privacy" src="https://img.shields.io/badge/Privacy-No%20Telemetry-111827?style=for-the-badge">
</p>

<!-- FEATURE_COVERAGE:START -->
### Current Feature Coverage

- **Editing utilities:** configurable iPhone/iPad keyboard actions, Copy Current Editor Reference, and Sort & Deduplicate Lines complement the regular save, find, undo, redo, and formatting commands.
- **Languages and structured documents:** Swift 6-ready highlighting includes TeX/LaTeX and Typst/CeTZ-aware editing; CSV/TSV, property lists, Apple crash reports, and recognized logs can switch between structured and raw-text views, and plain text can be transformed into validated JSON through an explicit AI-assisted action.
- **Project and preview workflows:** project-level Markdown/PDF cards reuse the project index for bounded excerpts and thumbnails, while Markdown, HTML, SVG, PDF, and PNG previews remain integrated with the editor.
- **macOS integration:** the embedded Quick Look extension previews supported Markdown and source files in Finder, and detached Markdown previews can use the same glass treatment without changing editor content.
- **Latest stable additions (v2.4.3):** Custom tab names are restored with their unsaved documents when the app reopens your session; New untitled documents get distinct numbers, such as Untitled 1 and Untitled 2, instead of all being called Untitled 1; Shrink Selection (Control-Shift-Command-Left Arrow) steps back through the selections that Expand Selection made; Bookmarks move with their lines while you type, and Clear Bookmarks removes them all; Project Previews group their cards by folder: files in the project folder come first, then each subfolder under its path relative to the project; Project Preview cards can be placed left of the editor, as a new Cards position next to left and right of the Markdown preview.
<!-- FEATURE_COVERAGE:END -->

Full feature reference: [User Guide > Features](docs/USER_GUIDE.md#features).

## Platform Gallery

- [macOS](#macos)
- [iPad](#ipad)
- [iPhone](#iphone)
- Source image index for docs: [`docs/images/README.md`](docs/images/README.md)
- App Store gallery: [Neon Vision Editor on App Store](https://apps.apple.com/de/app/neon-vision-editor/id6758950965)
- Latest release assets: [GitHub Releases](https://github.com/h3pdesign/Neon-Vision-Editor/releases)

### macOS

<table align="center">
  <tr>
    <td align="center">
      <a href="docs/images/mac-light-editor-sidebar.png">
        <img src="docs/images/mac-light-editor-sidebar.png" alt="Neon Vision Editor macOS light editor with symbol sidebar" width="520">
      </a><br>
      <sub>Light editor workspace with symbol navigation</sub>
    </td>
    <td align="center">
      <a href="docs/images/mac-light-editor-wide.png">
        <img src="docs/images/mac-light-editor-wide.png" alt="Neon Vision Editor macOS wide light editor workspace" width="520">
      </a><br>
      <sub>Wide light editor workspace with toolbar actions</sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <a href="docs/images/mac-light-editor-compact.png">
        <img src="docs/images/mac-light-editor-compact.png" alt="Neon Vision Editor macOS compact light editor workspace" width="520">
      </a><br>
      <sub>Compact light editor workspace with focused code view</sub>
    </td>
    <td align="center">
      <a href="docs/images/mac-light-editor-minimap.png">
        <img src="docs/images/mac-light-editor-minimap.png" alt="Neon Vision Editor macOS light editor with code minimap" width="520">
      </a><br>
      <sub>Light editor workspace with code minimap</sub>
    </td>
  </tr>
</table>

### iPad

<table align="center">
  <tr>
    <td align="center">
      <a href="docs/images/readme-ipad-project-dark.png">
        <img src="docs/images/readme-ipad-project-dark.png" alt="iPad editor beside the project file browser in dark mode" width="520">
      </a><br>
      <sub>Project files alongside the editor</sub>
    </td>
    <td align="center">
      <a href="docs/images/readme-ipad-markdown-preview-dark.png">
        <img src="docs/images/readme-ipad-markdown-preview-dark.png" alt="iPad Markdown source and rendered preview side by side in dark mode" width="520">
      </a><br>
      <sub>Markdown source and preview side by side</sub>
    </td>
  </tr>
</table>

### iPhone

<div align="center">
  <table width="100%" style="max-width: 760px; margin: 0 auto;">
    <tr>
      <td align="center" width="50%">
        <a href="docs/images/readme-iphone-editor-dark.png">
          <img src="docs/images/readme-iphone-editor-dark.png" alt="iPhone Swift editor in dark mode with the bottom toolbar" width="356">
        </a><br>
        <sub>Swift editing in dark mode</sub>
      </td>
      <td align="center" width="50%">
        <a href="docs/images/readme-iphone-editor-light.png">
          <img src="docs/images/readme-iphone-editor-light.png" alt="iPhone Swift editor in light mode with the bottom toolbar" width="356">
        </a><br>
        <sub>Swift editing in light mode</sub>
      </td>
    </tr>
    <tr>
      <td align="center" width="50%">
        <a href="docs/images/readme-iphone-minimap-dark.png">
          <img src="docs/images/readme-iphone-minimap-dark.png" alt="iPhone Swift editor with the code minimap in dark mode" width="356">
        </a><br>
        <sub>Code minimap and editor controls</sub>
      </td>
      <td align="center" width="50%">
        <a href="docs/images/readme-iphone-project-dark.png">
          <img src="docs/images/readme-iphone-project-dark.png" alt="iPhone project file browser in dark mode" width="356">
        </a><br>
        <sub>Project structure and file navigation</sub>
      </td>
    </tr>
  </table>
</div>

## Platforms

Neon Vision Editor shares its editor core across macOS, iPhone, iPad, and Apple Vision Pro, and adapts its controls to the available space and input.

| | macOS | iPhone | iPad | Apple Vision Pro |
|---|---|---|---|---|
| Editor, syntax highlighting, Markdown preview, themes | Yes | Yes | Yes | Yes |
| Project sidebar and Find in Files | Files, Search, Git, Terminal | Compact | Yes | Yes |
| Run console and sandboxed Terminal | Yes | -- | -- | -- |
| Remote Sessions | SSH host and broker | Attach client | Attach client | Attach client |
| Keyboard shortcuts | Yes | Hardware keyboard | Hardware keyboard | Hardware keyboard |

On the Mac, the direct GitHub build adds the `nve` helper, the Python settings and project template, and Sparkle updates. The Mac App Store build updates through the App Store. The complete per-feature table is in [Platform availability](docs/USER_GUIDE.md#platform-availability).

## Keyboard Shortcuts

| Shortcut | Action |
|---|---|
| `Cmd+P` | Quick Open |
| `Cmd+Shift+F` | Find in Files |
| `Cmd+L`, `Cmd+Shift+J` | Go to Line, Go to Symbol |
| `Cmd+/` | Toggle Comment |
| `Cmd+Shift+P` | Toggle Document Preview (macOS) |
| `Option+Cmd+\` | Side by Side Editor (macOS) |
| `Cmd+R` | Run Script (macOS) |

iPhone, iPad, and Apple Vision Pro need a hardware keyboard. Most shortcuts can be changed in **Settings > Shortcuts**. All shortcuts by platform: [Keyboard shortcuts](docs/USER_GUIDE.md#keyboard-shortcuts).

## Known Issues

- Open known issues (live filter): [label:known-issue](https://github.com/h3pdesign/Neon-Vision-Editor/issues?q=is%3Aissue%20is%3Aopen%20label%3Aknown-issue)
- Troubleshooting steps: [User Guide > Troubleshooting](docs/USER_GUIDE.md#troubleshooting)
- Known limitations: [User Guide > Known limitations](docs/USER_GUIDE.md#known-limitations)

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
- More answers: [User Guide > FAQ](docs/USER_GUIDE.md#faq)

## Project Documentation

| Document | Purpose |
|---|---|
| [`docs/USER_GUIDE.md`](docs/USER_GUIDE.md) | Complete user guide: features, platform availability, shortcuts, settings, troubleshooting |
| [`CHANGELOG.md`](CHANGELOG.md) | Full release history and milestone issue coverage |
| [`release/RELEASE-WORKFLOW.md`](release/RELEASE-WORKFLOW.md) | Isolated release preparation, changelog/README generation, offline dry runs, and publication checks |
| [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) | Current cross-platform architecture, ownership boundaries, performance rules, and verification model |
| [`docs/README.md`](docs/README.md) | Index of feature, engineering, release, and verification documents |
| [`docs/CommandLineHelper.md`](docs/CommandLineHelper.md) | The optional `nve` helper in the direct macOS build |
| [`docs/XCODE_CLOUD_RELEASE.md`](docs/XCODE_CLOUD_RELEASE.md) | App Store archive, upload, and Xcode Cloud runbook |
| [`CONTRIBUTING.md`](CONTRIBUTING.md) | Local setup, build, and contribution workflow |
| [`PRIVACY.md`](PRIVACY.md) | Privacy guarantees and data-handling policy |
| [`SECURITY.md`](SECURITY.md) | Security policy and responsible disclosure |
| [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md) | Community standards and private reporting contact |
| [`release/`](release/) | TestFlight, App Store, and release preflight checklists |

### Repository Layout

| Path | Contents |
|---|---|
| [`Project/Sources/`](Project/Sources/) | Main app, extensions, Neon Pulse products, and shared Swift source |
| [`Project/Tests/`](Project/Tests/) | Cross-platform test target and shared test plan |
| [`Project/Configuration/`](Project/Configuration/) | Platform and widget property lists |
| [`docs/`](docs/) | Architecture, engineering documentation, and media |
| [`samples/`](samples/) | Language, Markdown, and PDF regression fixtures |
| [`scripts/`](scripts/) | Build, validation, release, and maintenance automation |
| [`site/`](site/) | Localized GitHub Pages website |

## Architecture At A Glance

The current stable editor separates scene presentation, document ownership, native rendering, and optional services. Arrows show ownership or data exchange, not thread guarantees.

![Neon Vision Editor architecture at a glance](docs/images/architecture-at-a-glance.svg)

The editor separates scene presentation (`ContentView`), per-window state (`EditorViewModel`), bounded document storage (`EditorDocument`, `FileBackedTextDocument`), and native rendering: an AppKit/Core Text canvas on macOS and `UITextView` on iOS, iPadOS, and visionOS. Optional services such as AI chat, Remote Sessions, and the terminal stay outside the editing path. Distribution differences are gated by `ReleaseRuntimePolicy`.

Full architecture reference: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md). The reference tracks the current Swift 6 cross-platform structure, platform guards, editor rendering paths, performance rules, distribution boundaries, and release verification workflow.

Implementation entry points: [tab/document orchestration](Project/Sources/Neon%20Vision%20Editor/Data/EditorViewModel.swift), [document contract](Project/Sources/Neon%20Vision%20Editor/Data/EditorDocument.swift), [storage](Project/Sources/Neon%20Vision%20Editor/Data/FileBackedTextDocument.swift), [macOS canvas](Project/Sources/Neon%20Vision%20Editor/UI/VirtualEditorView+macOS.swift), [UIKit editor](Project/Sources/Neon%20Vision%20Editor/UI/EditorTextView+iOS.swift), and [distribution policy](Project/Sources/Neon%20Vision%20Editor/Core/ReleaseRuntimePolicy.swift).

## Release Train

| Track | Current Focus | Status |
|---|---|---|
| Stable direct download | `v2.4.3` notarized GitHub release | Current |
| App Store rollout | Platform releases are published independently after App Review | Check the relevant App Store listing |
| Patch train | Reviewed fixes from the `Unreleased` section of `CHANGELOG.md`, crash triage, platform polish | Next patch release |
| Larger workflow work | Native Mac window structure ([ADR-0001](docs/ADR-0001-Native-macOS-Document-Windows.md)), remote workflow hardening, end-to-end UI tests | Later, not scheduled |

## Release Policy

- `Stable`: tagged GitHub releases intended for daily use.
- `Beta`: TestFlight builds may include in-progress UX and platform polish.
- Cadence: fixes/polish can ship between minor tags, with summary notes mirrored in README and `CHANGELOG.md`.

## Roadmap (Near Term)

<p align="center">
  <img alt="Now" src="https://img.shields.io/badge/NOW-v2.4.3-22C55E?style=for-the-badge">
  <img alt="Next" src="https://img.shields.io/badge/NEXT-v2.4.4-F59E0B?style=for-the-badge">
  <img alt="Later" src="https://img.shields.io/badge/LATER-Unscheduled-0A84FF?style=for-the-badge">
</p>

### Now (v2.4.3)

- ![v2.4.3](https://img.shields.io/badge/v2.4.3-22C55E?style=flat-square) On the Mac, File > Reopen Closed Tab (Shift-Command-T) brings back the files you closed, most recent first.
  Tracking: [Release v2.4.3](https://github.com/h3pdesign/Neon-Vision-Editor/releases/tag/v2.4.3)

### Next (v2.4.4)

- ![v2.4.4](https://img.shields.io/badge/v2.4.4-F59E0B?style=flat-square) targets the reviewed changes listed under Unreleased in CHANGELOG.md; scope is not final until release preparation.
  Tracking: [Milestones](https://github.com/h3pdesign/Neon-Vision-Editor/milestones)

### Later

- ![Later](https://img.shields.io/badge/Later-0A84FF?style=flat-square) larger workflow work, such as the native Mac window migration in [ADR-0001](docs/ADR-0001-Native-macOS-Document-Windows.md) and a dedicated UI-test target, with remote workflows and navigation surfaces kept opt-in until they are fully hardened.
  Tracking: [Roadmap board](https://github.com/users/h3pdesign/projects/2)

## Changelog

Latest stable: **v2.4.3** (2026-12-15)

### Editor Evolution

<!-- RELEASE_TIMELINE:START -->
```mermaid
timeline
    title Neon Vision Editor — recent release story
    8 December 2026 : v2.3.5 · Release highlights
                : See which project file is active as you switch between editor tabs.
    9 December 2026 : v2.4.0 · A more deliberate workflow
                : Markdown project cards show titles and excerpts before loading thumbnails.
    11 December 2026 : v2.4.1 · A terminal beside your code
                : Pasting text copied from Terminal always inserts it, and the editor keeps accepting typing.
    13 December 2026 : v2.4.2 · Readable in every theme
                : Syntax colors stay readable in every theme, in light and dark appearance.
    15 December 2026 : v2.4.3 · Reopen tabs and bookmark lines
                : On the Mac, File > Reopen Closed Tab (Shift-Command-T) brings back the files you closed, most recent first.
```
<!-- RELEASE_TIMELINE:END -->

The recent release arc is about continuity: files that change outside the app, workflows that stay reviewable, windows that return where you left them, and document transitions that preserve your editing context. The full record remains in [`CHANGELOG.md`](CHANGELOG.md).

### Recent Releases (At a glance)

| Release | The editor change | What it protects or enables |
|---|---|---|
| [`v2.4.3`](https://github.com/h3pdesign/Neon-Vision-Editor/releases/tag/v2.4.3) | **Reopen tabs and bookmark lines** — On the Mac, File > Reopen Closed Tab (Shift-Command-T) brings back the files you closed, most recent first. | On the Mac, Command-Down Arrow reaches the end of long Markdown documents every time (#1228). |
| [`v2.4.2`](https://github.com/h3pdesign/Neon-Vision-Editor/releases/tag/v2.4.2) | **Readable in every theme** — Syntax colors stay readable in every theme, in light and dark appearance. | On the Mac, the minimap's viewport marker follows the editor when you resize the window or move it to another display. |
| [`v2.4.1`](https://github.com/h3pdesign/Neon-Vision-Editor/releases/tag/v2.4.1) | **A terminal beside your code** — Pasting text copied from Terminal always inserts it, and the editor keeps accepting typing. | On the Mac, Return in an empty terminal command field sends a blank line, so prompts waiting for Return can be answered. |

- Full release history: [`CHANGELOG.md`](CHANGELOG.md)
- Latest release: **v2.4.3**
- Compare recent changes: [v2.4.2...v2.4.3](https://github.com/h3pdesign/Neon-Vision-Editor/compare/v2.4.2...v2.4.3)

## Privacy & Security

- Privacy policy: [`PRIVACY.md`](PRIVACY.md).
- API keys are stored in Keychain (`SecureTokenStore`), not `UserDefaults`.
- Network traffic uses HTTPS.
- No telemetry.
- External AI requests use the configured provider for enabled completion or explicit chat/document-transform actions, with the applicable context disclosures.
- Remote Sessions are opt-in and user-triggered; when enabled, broker payloads are encrypted and SSH-key bookmarks stay in Keychain.
- Security policy and reporting details: [`SECURITY.md`](SECURITY.md).
- New repository commits are SSH-signed; older historical commits may still predate commit signing.
- Local SSH-signature verification uses a private allowed-signers file outside the repository.
- Primary notarized release pipeline: [release-github-only.yml](https://github.com/h3pdesign/Neon-Vision-Editor/actions/workflows/release-github-only.yml). The other release workflows are manual fallbacks for an already-created tag.
- Pre-release verification gate: [pre-release-ci.yml](https://github.com/h3pdesign/Neon-Vision-Editor/actions/workflows/pre-release-ci.yml)
- Security scanning: [CodeQL workflow](https://github.com/h3pdesign/Neon-Vision-Editor/actions/workflows/codeql.yml)
- Performance coverage includes four 100,000-line editor interaction benchmarks, versioned latency/retained-data budgets in [`docs/performance-baselines.json`](docs/performance-baselines.json), and CI result export. There is no dedicated XCUITest target yet; [`docs/End-to-End-UI-Test-Plan.md`](docs/End-to-End-UI-Test-Plan.md) describes the planned runtime UI coverage, and platform builds and unit tests do not replace it.

## Requirements

### App Runtime

- macOS 14.6 Sonoma or later on Apple Silicon. Intel Macs are not supported since v1.8.3. Development and testing focus on macOS 26 Tahoe and macOS 27.
- iOS and iPadOS 18.6 or later.
- visionOS 26.5 or later.
- Neon Pulse on Apple Watch: watchOS 11 or later.
- The macOS Share Extension requires macOS 15.0 or later.
- Some features need newer systems: Apple Intelligence needs a supported device and OS, and AI Agent Mode needs macOS 27.

### Build Requirements

- A current Xcode with Swift 6 (releases are built with Xcode 27). Code for OS 27 features compiles only with the OS 27 SDKs and stays behind SDK and availability checks.
- iOS and iPadOS simulator runtimes installed in Xcode for cross-platform verification.
- App Store archives must be built with the latest public (non-beta) Xcode; see [`docs/XCODE_CLOUD_RELEASE.md`](docs/XCODE_CLOUD_RELEASE.md).
- Schemes: `Neon Vision Editor` (direct GitHub build with Sparkle and the `nve` helper) and `Neon Vision Editor AppStore` (App Store build). Both include the run console and the sandboxed terminal. Extension and companion schemes build the Quick Look, Share Extension, App Clip, Neon Pulse Watch App, and Neon Pulse Widget targets.

## Contributing

Contributor guide: [`CONTRIBUTING.md`](CONTRIBUTING.md)

### Build from source

```bash
git clone https://github.com/h3pdesign/Neon-Vision-Editor.git
cd Neon-Vision-Editor
xcodebuild -project "Neon Vision Editor.xcodeproj" -scheme "Neon Vision Editor" -destination 'platform=macOS,name=My Mac' build
open "Neon Vision Editor.xcodeproj"
```

Lock-safe cross-platform verification (sequential macOS + iOS Simulator + iPad Simulator):

```bash
scripts/ci/build_platform_matrix.sh
```

Install the repository Git hooks with `scripts/install_git_hooks.sh`. Release preparation sets `CURRENT_PROJECT_VERSION`, so the pre-commit hook does not bump the build number by default. Set `NVE_BUMP_BUILD_NUMBER=1` for a commit only when you intend a manual build-number bump.

### Branches and PR targets

| Branch | Purpose | Use for contributions |
| --- | --- | --- |
| `main` | Production-ready code and published release state | Do not target this branch for contributions. All contributions, including standalone documentation and maintenance changes, must target `develop` unless a maintainer explicitly requests `main`. |
| `develop` | Integration branch for the next release | Start normal feature, bug-fix, and code-related documentation work here, then open the PR back into `develop`. |
| `release/<version>` | Short-lived release stabilization branch created from `develop` | Maintainer-managed; do not use it for regular contributions or new features. Its release PR targets `main`. |
| `archive/legacy-branches` | Preserved historical branch tips | Read-only history; do not branch from it or target it with a PR. |
| `automation/*` | Generated metadata, metrics, appcast, or Store synchronization | Bot-managed; do not use these branches for manual contributions. |

Both `main` and `develop` are protected, so contribute from a branch in your fork. Unless a maintainer asks for another target, branch from the latest `develop` and open your PR into `develop`. Focused names such as `fix/...`, `feature/...`, or `docs/...` make the change easy to identify.

1. Fork the repo and create a focused branch from `develop`.
2. Implement the smallest safe diff for your change.
3. Build on macOS first.
4. Run cross-platform verification script.
5. Open a PR with screenshots for UI changes and a short risk note.
6. Link to related issue/milestone and call out user-visible impact.

## Support & Feedback

### Feedback Pulse

Share what works well and what should improve for both the app and the README.

<p align="center">
  <a href="https://github.com/h3pdesign/Neon-Vision-Editor/issues?q=is%3Aissue%20is%3Aopen%20%22%5BPositive%20Feedback%5D%22%20in%3Atitle">
    <img alt="Open Positive Feedback" src="https://img.shields.io/github/issues-search/h3pdesign/Neon-Vision-Editor?query=is%3Aissue%20is%3Aopen%20%22%5BPositive%20Feedback%5D%22%20in%3Atitle&label=Open%20Positive&color=22C55E">
  </a>
  &nbsp;
  <a href="https://github.com/h3pdesign/Neon-Vision-Editor/issues?q=is%3Aissue%20is%3Aopen%20%22%5BNegative%20Feedback%5D%22%20in%3Atitle">
    <img alt="Open Negative Feedback" src="https://img.shields.io/github/issues-search/h3pdesign/Neon-Vision-Editor?query=is%3Aissue%20is%3Aopen%20%22%5BNegative%20Feedback%5D%22%20in%3Atitle&label=Open%20Negative&color=EF4444">
  </a>
</p>
<p align="center">
  <a href="https://github.com/h3pdesign/Neon-Vision-Editor/issues/new?template=feature_request.yml&title=%5BPositive%20Feedback%5D%20App%2FREADME%3A%20">Share positive feedback</a>
  &nbsp;·&nbsp;
  <a href="https://github.com/h3pdesign/Neon-Vision-Editor/issues/new?template=bug_report.yml&title=%5BNegative%20Feedback%5D%20App%2FREADME%3A%20">Share negative feedback</a>
</p>

- Questions and ideas: [GitHub Discussions](https://github.com/h3pdesign/Neon-Vision-Editor/discussions)
- Project board (Now / Next / Later): [Neon Vision Editor Roadmap](https://github.com/users/h3pdesign/projects/2)
- Known issues: [open `known-issue` reports](https://github.com/h3pdesign/Neon-Vision-Editor/issues?q=is%3Aissue%20is%3Aopen%20label%3Aknown-issue)
- Contributor entry points: [good first issue](https://github.com/h3pdesign/Neon-Vision-Editor/issues?q=is%3Aissue%20is%3Aopen%20label%3A%22good%20first%20issue%22) | [help wanted](https://github.com/h3pdesign/Neon-Vision-Editor/issues?q=is%3Aissue%20is%3Aopen%20label%3A%22help%20wanted%22)
- Issue filters: [enhancement](https://github.com/h3pdesign/Neon-Vision-Editor/issues?q=is%3Aissue%20is%3Aopen%20label%3Aenhancement) | [known-issue](https://github.com/h3pdesign/Neon-Vision-Editor/issues?q=is%3Aissue%20is%3Aopen%20label%3Aknown-issue) | [regression](https://github.com/h3pdesign/Neon-Vision-Editor/issues?q=is%3Aissue%20is%3Aopen%20label%3Aregression)

### Support Neon Vision Editor

Keep it free, sustainable, and improving.

<p align="center">
  <a href="https://buymeacoffee.com/h3pdesign">
    <img alt="Buy Me a Coffee" src="https://img.shields.io/badge/Buy%20Me%20a-Coffee-FFDD00?style=for-the-badge&logo=buymeacoffee&logoColor=111827">
  </a>
  <a href="https://www.patreon.com/h3p">
    <img alt="Support on Patreon" src="https://img.shields.io/badge/Support%20on-Patreon-F96854?style=for-the-badge&logo=patreon&logoColor=white">
  </a>
  <a href="https://www.paypal.com/paypalme/HilthartPedersen">
    <img alt="Support via PayPal" src="https://img.shields.io/badge/Support%20via-PayPal-0070BA?style=for-the-badge&logo=paypal&logoColor=white">
  </a>
</p>

- Neon Vision Editor will always stay free to use.
- No subscriptions and no paywalls.
- Keeping the app alive still has real costs: Apple Developer Program fee, maintenance, updates, and long-term support.
- Optional Support Tip (Consumable): **$4.99** and can be purchased multiple times.
- Your support helps cover Apple developer fees, bug fixes and updates, future improvements and features, and long-term support.
- Thank you for helping keep Neon Vision Editor free for everyone.

- In-app support tip: **Settings > Support**
- h3p apps portal for docs, setup guides, and release workflows: [h3p apps](https://apps-h3p.com)

### Creator Sites

<p align="center">
  <a href="https://h3p.me/home">
    <img alt="h3p.me Photography" src="https://img.shields.io/badge/h3p.me-Photography%20Portfolio-111827?style=for-the-badge">
  </a>
  <a href="https://apps-h3p.com">
    <img alt="apps-h3p.com Product Hub" src="https://img.shields.io/badge/apps--h3p.com-Apps%20%26%20Docs%20Hub-0A84FF?style=for-the-badge">
  </a>
</p>

- Discussions categories: [Ideas](https://github.com/h3pdesign/Neon-Vision-Editor/discussions/categories/ideas) | [Q&A](https://github.com/h3pdesign/Neon-Vision-Editor/discussions/categories/q-a) | [Showcase](https://github.com/h3pdesign/Neon-Vision-Editor/discussions/categories/show-and-tell)

## Download Metrics

<p align="center">
  <img alt="All Downloads" src="https://img.shields.io/static/v1?label=All+Downloads&message=19747&color=0A84FF&style=for-the-badge">
</p>

<p align="center"><strong>Release Download + Traffic Trend</strong></p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/release-download-trend-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="docs/images/release-download-trend-light.svg">
    <img src="docs/images/release-download-trend-light.svg" alt="GitHub release downloads trend chart" width="96%">
  </picture>
</p>

<p align="center"><em>Styled line chart shows per-release totals with 14-day traffic counters for clones and views.</em></p>
<p align="center">
  <img alt="Unique cloners (14d)" src="https://img.shields.io/static/v1?label=Unique+cloners+%2814d%29&message=642&color=7C3AED&style=for-the-badge">
  <img alt="Unique visitors (14d)" src="https://img.shields.io/static/v1?label=Unique+visitors+%2814d%29&message=915&color=0EA5E9&style=for-the-badge">
</p>
<p align="center">
  <img alt="Clone snapshot (UTC)" src="https://img.shields.io/static/v1?label=Clone+snapshot+%28UTC%29&message=2026-12-15&color=334155&style=flat-square">
  <img alt="View snapshot (UTC)" src="https://img.shields.io/static/v1?label=View+snapshot+%28UTC%29&message=2026-12-15&color=334155&style=flat-square">
</p>

## Release Integrity

- Tag: `v2.4.3`
- Tagged commit: release tag target
- Verify local tag target:

```bash
git rev-parse --verify v2.4.3
```

- Verify downloaded artifact checksum locally:

```bash
shasum -a 256 <downloaded-file>
```

- Verify local SSH commit signatures in this clone:

```bash
git config --local gpg.ssh.allowedSignersFile "$HOME/.config/git/allowed_signers"
git log --show-signature -1
```

## License

Neon Vision Editor is licensed under the Apache License, Version 2.0.
See [`LICENSE`](LICENSE).

The project moved to Apache-2.0 because it keeps the same permissive open-source
model while adding an explicit patent grant and patent-termination protection for
contributors and downstream users. This better matches a developer tool that may
receive contributions, integrations, and commercial redistribution over time.
