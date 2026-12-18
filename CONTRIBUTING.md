# Contributing to Neon Vision Editor

Thanks for taking the time to contribute.

## Scope & goals

Neon Vision Editor is intentionally a lightweight native editor for macOS, iPhone, iPad, and Apple Vision Pro.
Please keep PRs focused and aligned with the project goals:
- fast file opening
- readable UI
- reliable syntax highlighting
- stability/performance

Non-goals (for now):
- plugin system
- full IDE features (LSP, refactoring, debugging)

## Reporting bugs

Please open a GitHub issue and include:
- platform and OS version (macOS, iOS, iPadOS, or visionOS)
- build (GitHub download, App Store, or TestFlight)
- Xcode version (if building from source)
- Neon Vision Editor version/tag
- steps to reproduce
- expected vs actual behavior
- screenshots or a short screen recording if applicable
- sample file (if the bug is file-content dependent)

## Proposing features

Open a feature request issue first, especially for anything large.
Describe:
- the user problem
- the proposed solution
- alternatives considered
- why it fits the scope

## Pull requests

- Keep PRs small and focused.
- Prefer one logical change per PR.
- Include a short summary and any relevant screenshots.
- If behavior changes, mention it in the PR description and update the changelog if appropriate.

## Development notes

- The project is built with Swift 6 and SwiftUI, with AppKit on macOS and UIKit on iOS, iPadOS, and visionOS.
- Branch from `develop` and open pull requests into `develop`; see the README's Contributing section for branch rules.
- Check the cross-platform build with `scripts/ci/build_platform_matrix.sh` before opening a PR.
- Ensure the app builds and runs locally before opening a PR.
- Avoid committing Xcode user state or DerivedData artifacts (see `.gitignore`).

## Tests

Use Swift Testing for new deterministic unit tests of platform-agnostic helpers. Keep XCTest for UI, performance, fixture-heavy, and lifecycle-sensitive tests. Existing XCTest coverage does not need to be migrated when adding related Swift Testing coverage.

Swift Testing may run independent `@Test` cases in parallel. Keep target-level XCTest parallelization disabled because the legacy suites share AppKit, WebKit, StoreKit, and PTY process state; opt individual Swift Testing suites into serialization only when they own similar shared state.
