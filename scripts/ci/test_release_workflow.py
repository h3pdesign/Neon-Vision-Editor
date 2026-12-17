#!/usr/bin/env python3
"""Offline regression suite for release preparation; never builds or publishes."""
import base64
import copy
import hashlib
import importlib.util
import json
import os
import re
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import textwrap
import unittest
from unittest import mock
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / "scripts"))


def load(name, relative):
    spec = importlib.util.spec_from_file_location(name, ROOT / relative)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


docs = load("release_docs", "scripts/prepare_release_docs.py")
prep = load("release_prepare", "scripts/release_prepare.py")
public = load("public_release", "scripts/ci/wait_for_public_release.py")
cloud_module = load("cloud_counter", "scripts/cloud_build_number.py")
required_checks = load("required_checks", "scripts/ci/wait_for_required_checks.py")
localization = load("localization_audit", "scripts/ci/localization_audit.py")


def fixture(root):
    inputs = [".gitignore", "README.md", "CHANGELOG.md", "docs/ARCHITECTURE.md", prep.PROJECT,
              "Project/Sources/Neon Vision Editor/UI/PanelsAndHelpers.swift", "site/index.html", "site/changelog.html",
              *(f"site/{locale}/index.html" for locale in docs.LOCALIZED_WEBSITES),
              "scripts/prepare_release_docs.py", "scripts/release_prepare.py", "scripts/release_prep.sh", "scripts/release_all.sh", "scripts/cloud_build_number.py",
              "scripts/extract_changelog_section.sh", "scripts/ci/release_milestone_preflight.sh",
              "scripts/ci/release_notes_quality_gate.sh", "scripts/ci/validate_release_metadata.sh"]
    for name in inputs:
        (root / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(ROOT / name, root / name)
    (root / "release").mkdir()
    readme = root / "README.md"
    readme.write_text(re.sub(r"(?m)^> Latest release: \*\*v[^*]+\*\*$", "> Latest release: **v1.6.1**", readme.read_text()))


class ReleaseWorkflowTests(unittest.TestCase):
    def test_welcome_localization_keys_include_optional_and_standard_pages(self):
        keys = localization.welcome_tour_keys()
        self.assertIn("Choose Your Theme", keys)
        self.assertIn("Find the colors you enjoy reading. You can change them anytime in Settings.", keys)
        self.assertIn("Editor Essentials", keys)

    def test_generated_swift_release_notes_keep_backslashes_escaped(self):
        swift = (ROOT / "Project/Sources/Neon Vision Editor/UI/PanelsAndHelpers.swift").read_text(encoding="utf-8")
        updated = docs.update_welcome_tour_release_page(swift, "v9.9.9", ['- Press \u2325\u2318\\ for "Side by Side".'])
        self.assertIn('"Press \u2325\u2318\\\\ for \\"Side by Side\\"."', updated)

    def test_welcome_headings_describe_configuration_changes_without_claiming_timeouts_or_performance(self):
        descriptions = [
            ("Choose plain-text editing instead of CSV/TSV tables on macOS.", "CSV/TSV Editing"),
            ("Keep long font names from overlapping controls or widening Settings.", "Font Selection"),
            ("Find Markdown preview and AI provider options in dedicated macOS Settings sections.", "Settings Sections"),
            ("Moves project Markdown preview options to their own section.", "Markdown Preview Settings"),
            ("Separates AI settings into provider/model and custom-provider sections.", "AI Settings"),
            ("Fixes an AI provider timeout.", "AI Timeouts"),
            ("Switch between open Mac documents with less waiting.", "Tab Switching"),
            ("Place the cursor reliably and return to saved positions.", "Cursor Placement"),
            ("Browse overflowing Mac tabs with visible controls.", "Tab Navigation"),
            ("Keeps compatible Markdown previews up to date.", "Markdown Preview"),
            ("Stops obsolete folder scans when you cancel project indexing.", "Project Indexing"),
            ("Adapts the phone toolbar when the available layout changes.", "Adaptive Toolbar"),
            ("Edit two open Mac documents side by side again.", "Side by Side"),
            ("Compare any two open Mac tabs in the diff view again.", "Tab Comparison"),
            ("Move a native Mac tab into its own window from the Window menu.", "Window Tabs"),
            ("Scroll the editor from the Mac minimap with the mouse wheel or trackpad.", "Minimap Scrolling"),
            ("The Mac Markdown formatting bar is back in the editor's top-right corner.", "Markdown Formatting"),
            ("Select long, unwrapped lines on the Mac by dragging.", "Text Selection"),
            ("Close Settings on iPhone and iPad with a Close button.", "Closing Settings"),
            ("Fixes for iPhone Duo: Settings can be closed and the tab bar highlights only the active tab.", "iPhone Duo"),
            ("The iPhone and iPad tab bar highlights only the active tab again.", "Tab Bar"),
            ("The iPhone editor status no longer covers the keyboard shortcut bar.", "Keyboard Shortcut Bar"),
        ]
        for description, expected in descriptions:
            with self.subTest(description=description):
                self.assertEqual(docs.welcome_feature_title(description, 2), expected)
                self.assertEqual(docs.normalize_welcome_tour_bullets(["- v1.9.3: " + description])[0],
                                 "- " + expected + ": " + docs.shorten_for_welcome_tour_card(description))

    def test_readme_roadmap_now_bullet_follows_the_release(self):
        readme = textwrap.dedent("""\
            ### Now (v2.2.4)

            - ![v1.4.0](https://img.shields.io/badge/v1.4.0-22C55E?style=flat-square) delivers file-backed editing.
              Tracking: [Release v2.2.4](https://github.com/h3pdesign/Neon-Vision-Editor/releases/tag/v2.2.4)
            """)
        section = "### Why Upgrade\n\n- On the Mac, a narrow window no longer quits the app.\n"
        updated = docs.update_readme_roadmap_windows(readme, "v2.2.6", section)
        self.assertIn("### Now (v2.2.6)", updated)
        self.assertIn("- ![v2.2.6](https://img.shields.io/badge/v2.2.6-22C55E?style=flat-square) "
                      "On the Mac, a narrow window no longer quits the app.", updated)
        self.assertNotIn("v1.4.0", updated)
        self.assertIn("[Release v2.2.6](https://github.com/h3pdesign/Neon-Vision-Editor/releases/tag/v2.2.6)", updated)
        self.assertEqual(docs.update_readme_roadmap_windows(updated, "v2.2.6", section), updated)

    def test_in_app_changelog_is_current_idempotent_and_keeps_history(self):
        source = (ROOT / "Project/Sources/Neon Vision Editor/UI/PanelsAndHelpers.swift").read_text()
        changelog = (ROOT / "CHANGELOG.md").read_text()
        updated = docs.update_in_app_changelog(source, changelog, "v1.8.6")
        entries = updated.split("private let releases: [Release] = [", 1)[1]
        self.assertTrue(entries.lstrip().startswith('Release(id: "1.8.6"'))
        self.assertEqual(entries.count('Release(id: "1.8.6"'), 1)
        self.assertIn('date: "2026-09-27"', entries)
        self.assertIn('Release(id: "1.0"', entries)
        self.assertEqual(docs.update_in_app_changelog(updated, changelog, "v1.8.6"), updated)
        escaped = changelog.replace("Edit unusually long generated lines", 'Edit "quoted" \\ generated lines')
        updated = docs.update_in_app_changelog(updated, escaped, "v1.8.6")
        self.assertIn('Edit \\"quoted\\" \\\\ generated lines', updated)
        with self.assertRaises(ValueError):
            docs.update_in_app_changelog("missing release list", changelog, "v1.8.6")
        with self.assertRaises(ValueError):
            docs.update_in_app_changelog(source, changelog, "v9.9.9")

    def test_in_app_changelog_has_visible_close_and_escape_binding(self):
        source = (ROOT / "Project/Sources/Neon Vision Editor/UI/PanelsAndHelpers.swift").read_text()
        view = source.split("struct InAppChangelogView: View", 1)[1].split("extension NSRange", 1)[0]
        self.assertIn("let onClose: () -> Void", view)
        self.assertIn('Button("Close", action: onClose)', view)
        self.assertIn("ToolbarItem(placement: .cancellationAction)", view)
        self.assertIn(".keyboardShortcut(.cancelAction)", view)
        self.assertIn('.accessibilityIdentifier("whats-new-close")', view)
        content = (ROOT / "Project/Sources/Neon Vision Editor/UI/ContentView.swift").read_text()
        self.assertIn("InAppChangelogView {", content)
        self.assertIn("contentView.$showInAppChangelog.wrappedValue = false", content)

    def test_release_gate_reuses_mac_build_and_fails_without_whole_matrix_retry(self):
        gate = (ROOT / "scripts/ci/release_gate.sh").read_text()
        preflight = (ROOT / "scripts/ci/release_preflight.sh").read_text()
        self.assertIn("build_platform_matrix.sh --keep-derived-data", gate)
        self.assertIn('NVE_RELEASE_DERIVED_DATA_PATH="$DERIVED_DATA_ROOT/macos"', gate)
        self.assertIn("trap 'rm -rf \"$DERIVED_DATA_ROOT\"' EXIT", gate)
        self.assertEqual(gate.count("scripts/ci/build_platform_matrix.sh"), 1)
        self.assertIn('DERIVED_DATA_PATH="${NVE_RELEASE_DERIVED_DATA_PATH:-${WORK_DIR}/DerivedData}"', preflight)
        self.assertEqual(preflight.count('-derivedDataPath "$DERIVED_DATA_PATH"'), 2)
        self.assertEqual(preflight.count("run_critical_tests"), 2)

    def test_release_gate_cleans_reused_build_and_does_not_retry_failed_matrix(self):
        with tempfile.TemporaryDirectory(prefix="nve-release-gate-") as temp:
            root = Path(temp)
            ci = root / "scripts/ci"
            ci.mkdir(parents=True)
            shutil.copy2(ROOT / "scripts/ci/release_gate.sh", ci / "release_gate.sh")
            (ci / "build_platform_matrix.sh").write_text(
                '#!/bin/bash\n'
                'echo matrix >> "$DERIVED_DATA_ROOT/calls"\n'
                'mkdir -p "$DERIVED_DATA_ROOT/macos"\n'
                '[[ "${FAIL_MATRIX:-0}" == 0 ]]\n'
            )
            (ci / "release_preflight.sh").write_text(
                '#!/bin/bash\n'
                '[[ -d "$NVE_RELEASE_DERIVED_DATA_PATH" ]]\n'
            )
            for script in ci.glob("*.sh"):
                script.chmod(0o755)
            derived = root / "derived"
            derived.mkdir()
            env = {**os.environ, "DERIVED_DATA_ROOT": str(derived)}
            result = subprocess.run(["bash", str(ci / "release_gate.sh"), "v1.8.2"],
                                    cwd=root, env=env, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertFalse(derived.exists())

            derived.mkdir()
            env["FAIL_MATRIX"] = "1"
            result = subprocess.run(["bash", str(ci / "release_gate.sh"), "v1.8.2"],
                                    cwd=root, env=env, capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(result.stdout.count("Running platform build matrix gate"), 1)
            self.assertNotIn("Running release preflight gate", result.stdout)
            self.assertFalse(derived.exists())

    def test_swift_ci_reports_required_checks_for_every_pr(self):
        workflow = (ROOT / ".github/workflows/swift.yml").read_text()
        self.assertIn("group: swift-${{ github.event.pull_request.number || github.ref }}", workflow)
        self.assertIn("cancel-in-progress: ${{ github.event_name == 'pull_request' }}", workflow)
        triggers = workflow.split("concurrency:", 1)[0]
        self.assertIn("pull_request:", triggers)
        self.assertIn('branches: [ "main", "develop" ]', triggers)
        self.assertNotIn("paths:", triggers)
        self.assertNotIn("paths-ignore:", workflow)

    def test_swift_ci_skips_xcode_for_documentation_only_prs(self):
        workflow = (ROOT / ".github/workflows/swift.yml").read_text()
        self.assertIn("pull-requests: read", workflow)
        self.assertIn("gh api --paginate", workflow)
        self.assertIn("length > 0 and all(.[];", workflow)
        for path in ('"README.md"', '"CHANGELOG.md"', 'startswith("docs/")', 'startswith("site/")'):
            self.assertIn(path, workflow)
        self.assertIn('.filename == "appcast.xml"', workflow)
        self.assertIn('.filename == "release/prepared-release.json"', workflow)
        self.assertIn('.status == "modified"', workflow)
        self.assertIn('echo "run_swift=true" >> "$GITHUB_OUTPUT"', workflow)
        required_jobs = workflow.split("  build:", 1)[1]
        self.assertEqual(required_jobs.count("    needs: changes"), 2)
        self.assertEqual(required_jobs.count("needs.changes.outputs.run_swift != 'false'"), 2)

    def test_codeql_actions_scans_workflow_changes_only(self):
        workflow = (ROOT / ".github/workflows/codeql-actions.yml").read_text()
        self.assertEqual(workflow.count('".github/workflows/**"'), 2)
        self.assertIn("languages: actions", workflow)
        self.assertIn("group: codeql-actions-${{ github.event.pull_request.number || github.ref }}", workflow)
        self.assertIn("vars.NVE_ADVANCED_CODEQL == 'enabled'", workflow)

    def test_pr_tests_reuse_matrix_products_and_keep_all_suites(self):
        workflow = (ROOT / ".github/workflows/swift.yml").read_text()
        self.assertIn("build_platform_matrix.sh --keep-derived-data", workflow)
        self.assertIn('-derivedDataPath "$DERIVED_DATA_ROOT/macos"', workflow)
        self.assertIn('APP="$DERIVED_DATA_ROOT/macos/Build/Products/Debug/Neon Vision Editor.app"', workflow)
        self.assertIn('run: rm -rf -- "$GITHUB_WORKSPACE/.DerivedDataPR"', workflow)
        self.assertIn('DERIVED_DATA_ROOT: ${{ github.workspace }}/.DerivedDataPR', workflow)
        job_settings = workflow.split('    steps:', 1)[0]
        self.assertNotIn('runner.temp', job_settings)
        self.assertEqual(workflow.count('-project "Neon Vision Editor.xcodeproj"'), 1)
        for suite in ("ReleaseRuntimePolicyTests", "AppDelegateExternalOpenTests", "VirtualEditorPerformanceTests"):
            self.assertIn(f'-only-testing:"Neon Vision EditorTests/{suite}"', workflow)
        # The diagnostic is a project-level Debug setting, so it does not reach Swift packages.
        self.assertNotIn("NoUseUnstructuredThrowingTask", workflow)
        project = (ROOT / "Neon Vision Editor.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
        self.assertIn('OTHER_SWIFT_FLAGS = "$(inherited) -Werror NoUseUnstructuredThrowingTask";', project)
        self.assertNotIn("MACOSX_DEPLOYMENT_TARGET=15.5", workflow)

    def test_privacy_log_audit_checks_sources_and_rejects_search_errors(self):
        audit = ROOT / "scripts/ci/privacy_log_audit.sh"
        with tempfile.TemporaryDirectory() as directory:
            fake_rg = Path(directory) / "rg"
            for status in (0, 1, 2):
                fake_rg.write_text(
                    "#!/bin/sh\n"
                    "[ \"$3\" = \"Project/Sources/Neon Vision Editor\" ] || exit 3\n"
                    f"exit {status}\n"
                )
                fake_rg.chmod(0o755)
                env = {**os.environ, "PATH": f"{directory}:{os.environ['PATH']}"}
                result = subprocess.run(["bash", str(audit)], cwd=ROOT, env=env,
                                        capture_output=True, text=True)
                self.assertEqual(result.returncode, 0 if status == 1 else 1 if status == 0 else 2)

    def test_release_github_has_local_developer_id_signing_defaults(self):
        project = (ROOT / prep.PROJECT).read_text()
        self.assertIn(
            'NVE_APP_PROFILE_NAME = "Neon Vision Editor Developer ID G2 App 20260609003243";',
            project,
        )
        self.assertIn(
            'NVE_SHARE_EXTENSION_PROFILE_NAME = "Neon Vision Editor Developer ID G2 Share Extension 20260609003246";',
            project,
        )
        self.assertIn(
            "NVE_DEVELOPER_ID_IDENTITY = 62FF5D2240E836ABBA9571C2C370C94C3A789EFF;",
            project,
        )
        self.assertEqual(
            project.count(
                '\"CODE_SIGN_IDENTITY[sdk=macosx*]\" = \"$(NVE_DEVELOPER_ID_IDENTITY)\";'
            ),
            3,
        )
        self.assertEqual(
            project.count('\"CODE_SIGN_STYLE[sdk=macosx*]\" = Manual;'),
            3,
        )

    def test_all_notarized_archives_force_developer_id_signing(self):
        workflows = (
            ".github/workflows/release-github-only.yml",
            ".github/workflows/release-notarized.yml",
            ".github/workflows/release-notarized-selfhosted.yml",
        )
        for path in workflows:
            with self.subTest(workflow=path):
                workflow = (ROOT / path).read_text()
                self.assertIn('CODE_SIGN_IDENTITY="Developer ID Application"', workflow)
                self.assertIn("CODE_SIGN_STYLE=Manual", workflow)

    def test_persistent_runner_keychain_paths_drop_balanced_quotes(self):
        workflows = (
            ".github/workflows/release-notarized.yml",
            ".github/workflows/release-notarized-selfhosted.yml",
        )
        greedy_pattern = 's/^[[:space:]]*"?(.*)"?[[:space:]]*$/\\1/'
        balanced_pattern = 's/^[[:space:]]*"//; s/"[[:space:]]*$//'
        for path in workflows:
            with self.subTest(workflow=path):
                workflow = (ROOT / path).read_text()
                self.assertNotIn(greedy_pattern, workflow)
                self.assertGreaterEqual(workflow.count(balanced_pattern), 4)

    def test_fallbacks_do_not_require_published_readme_before_publication(self):
        workflows = (
            ".github/workflows/release-notarized.yml",
            ".github/workflows/release-notarized-selfhosted.yml",
        )
        for path in workflows:
            with self.subTest(workflow=path):
                workflow = (ROOT / path).read_text()
                self.assertNotIn('grep -nE "^> Latest release:', workflow)
                self.assertNotIn('grep -nE "^- Latest release:', workflow)
                self.assertNotIn("releases/tag/${TAG_NAME}", workflow)

    def test_fallbacks_can_dispatch_post_release_workflows(self):
        workflows = (
            ".github/workflows/release-notarized.yml",
            ".github/workflows/release-notarized-selfhosted.yml",
        )
        for path in workflows:
            with self.subTest(workflow=path):
                workflow = (ROOT / path).read_text()
                permissions = workflow.split("permissions:\n", 1)[1].split("\njobs:\n", 1)[0]
                self.assertIn("  actions: write\n", permissions)

    def test_fallbacks_publish_an_existing_draft_release(self):
        workflows = (
            ".github/workflows/release-notarized.yml",
            ".github/workflows/release-notarized-selfhosted.yml",
        )
        for path in workflows:
            with self.subTest(workflow=path):
                workflow = (ROOT / path).read_text()
                self.assertRegex(workflow, r'gh release edit "\$TAG_NAME"[^\n]*--draft=false')

    def test_fallbacks_publish_and_verify_release_checksums(self):
        workflows = (
            ".github/workflows/release-notarized.yml",
            ".github/workflows/release-notarized-selfhosted.yml",
        )
        for path in workflows:
            with self.subTest(workflow=path):
                workflow = (ROOT / path).read_text()
                self.assertIn("shasum -a 256 Neon.Vision.Editor.app.zip Neon.Vision.Editor.app.dmg > SHA256SUMS.txt", workflow)
                self.assertGreaterEqual(workflow.count("shasum -a 256 -c SHA256SUMS.txt"), 2)
                self.assertIn('gh release delete-asset "$TAG_NAME" "SHA256SUMS.txt"', workflow)

    def test_release_automation_never_submits_to_official_homebrew_cask(self):
        release_paths = (
            ".github/workflows/release-notarized.yml",
            ".github/workflows/release-notarized-selfhosted.yml",
            "scripts/workflow-templates/release-notarized.yml",
            "scripts/workflow-templates/release-notarized-selfhosted.yml",
        )
        forbidden = (
            "HOMEBREW_CASK_APP_CLIENT_ID",
            "HOMEBREW_CASK_PRIVATE_KEY",
            "create_homebrew_cask_pr.sh",
            "repositories: homebrew-cask",
            "cask_only",
        )
        for path in release_paths:
            with self.subTest(workflow=path):
                workflow = (ROOT / path).read_text()
                self.assertIn("repos/h3pdesign/homebrew-tap/dispatches", workflow)
                for value in forbidden:
                    self.assertNotIn(value, workflow)

    def test_primary_release_updates_project_homebrew_tap_after_publish(self):
        primary = (ROOT / ".github/workflows/release-github-only.yml").read_text()
        self.assertIn("repos/h3pdesign/homebrew-tap/dispatches", primary)
        self.assertIn("GH_TOKEN: ${{ secrets.TAP_BOT_TOKEN }}", primary)
        tap_step = primary.index("- name: Update h3pdesign/homebrew-tap cask")
        self.assertLess(primary.index("- name: Publish verified GitHub release"), tap_step)
        self.assertLess(tap_step, primary.index("- name: Generate and publish signed Sparkle appcast"))
        self.assertIn("timeout-minutes: 10", primary[tap_step:primary.index("- name: Generate and publish signed Sparkle appcast")])
        for value in ("HOMEBREW_CASK_APP_CLIENT_ID", "create_homebrew_cask_pr.sh", "repositories: homebrew-cask"):
            self.assertNotIn(value, primary)

    def test_release_all_forwards_resume_auto_to_both_preparation_calls(self):
        script = (ROOT / "scripts/release_all.sh").read_text()
        self.assertEqual(script.count('prep_cmd+=(--resume)'), 1)
        self.assertEqual(script.count('preparation+=(--resume)'), 1)

    def test_xcode_selector_rejects_underscored_beta_candidates_for_production(self):
        with tempfile.TemporaryDirectory(prefix="nve-xcode-selector-") as temp:
            fake_xcodebuild = Path(temp) / "xcodebuild"
            fake_xcodebuild.write_text('#!/bin/sh\nprintf "Xcode 27.0\\nBuild version 27A5252f\\n"\n')
            fake_xcodebuild.chmod(0o755)
            script = r'''
                export NVE_ALLOW_BETA_XCODE=1
                source scripts/ci/select_xcode17.sh
                candidate_developer_dirs() {
                  printf '%s\n' /Applications/Xcode_27_beta_6.app/Contents/Developer
                }
                unset NVE_ALLOW_BETA_XCODE
                if select_best_compatible_xcode; then
                  exit 91
                fi
                export NVE_ALLOW_BETA_XCODE=1
                select_best_compatible_xcode >/dev/null
                [[ "$DEVELOPER_DIR" == /Applications/Xcode_27_beta_6.app/Contents/Developer ]]
            '''
            env = dict(os.environ, PATH=temp + os.pathsep + os.environ["PATH"])
            github_env = Path(temp) / "github_env"
            env["GITHUB_ENV"] = str(github_env)
            # The fake Xcode path must not be persisted into later CI steps.
            env.pop("GITHUB_ENV", None)
            result = subprocess.run(["bash", "-c", script], cwd=ROOT, env=env,
                                    text=True, capture_output=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertFalse(github_env.exists(), "The fake Xcode path leaked into GitHub Actions")

    def test_ref_inventory_accepts_no_named_refs(self):
        with tempfile.TemporaryDirectory(prefix="nve-empty-refs-") as temp:
            root = Path(temp)
            prep.run("git", "init", "-q", cwd=root)
            self.assertEqual("", prep.git("for-each-ref", "--format=%(refname) %(objectname)", cwd=root))

    def test_promoted_unreleased_stays_above_release(self):
        content = "# Changelog\n\n## [Unreleased]\n\n### Highlights\n\n- A real fix.\n\n## [v1.6.1] - 2026-09-04\n"
        result = docs.promote_unreleased_section(content, "v1.6.2", "2026-09-05")
        self.assertLess(result.index("## [Unreleased]"), result.index("## [v1.6.2]"))
        self.assertEqual(result.count("- A real fix."), 1)

    def test_empty_unreleased_is_not_release_content(self):
        self.assertIsNone(docs.promote_unreleased_section("## [Unreleased]\n\n", "v1.6.2", "2026-09-05"))

    def test_public_history_excludes_future_release_links(self):
        original = (ROOT / "CHANGELOG.md").read_text()
        content = original if docs.has_changelog_section(original, "v1.6.2") else docs.promote_unreleased_section(original, "v1.6.2", "2026-09-05")
        result = docs.public_changelog(content, "v1.6.1")
        self.assertNotIn("## [v1.6.2]", result)
        self.assertIn("## [v1.6.1]", result)

    def test_changelog_issue_links_render_as_safe_html(self):
        bullet = 'Fixed [#617](https://github.com/h3pdesign/Neon-Vision-Editor/issues/617) <script> and [outside](https://example.com).'
        rendered = docs.render_changelog_bullet(bullet)
        self.assertIn('<a href="https://github.com/h3pdesign/Neon-Vision-Editor/issues/617">#617</a>', rendered)
        self.assertIn('&lt;script&gt;', rendered)
        self.assertIn('[outside](https://example.com)', rendered)
        self.assertNotIn('<script>', rendered)

    def test_mixed_build_numbers_fail_closed(self):
        for text in ("", "CURRENT_PROJECT_VERSION = 1;\nCURRENT_PROJECT_VERSION = 2;"):
            with self.assertRaises(ValueError):
                prep.project_build(text)

    def test_malformed_release_allocation_is_rejected(self):
        valid = dict(tag="v1.6.2", source="a" * 40, date="2026-09-05", build=1018,
                     published_tag="v1.6.1", published_build=1017, status="prepared")
        prep.validate_state(valid)
        for key, value in (("build", True), ("build", 1017), ("source", "main"),
                           ("tag", "v1.6.1"), ("date", "2026-99-99"), ("status", "unknown")):
            state = dict(valid, **{key: value})
            with self.assertRaises(ValueError):
                prep.validate_state(state)

    def test_dry_run_never_calls_remote_or_mutating_git_commands(self):
        # Both public entry points share this offline path. Block gh entirely and
        # allow only the Git queries used to snapshot the selected checkout.
        with tempfile.TemporaryDirectory(prefix="nve-dry-guard-") as temp:
            directory = Path(temp)
            root = directory / "fixture"
            fixture(root)
            paths = directory / "paths"
            paths.write_bytes(b"\0".join(str(p.relative_to(root)).encode() for p in root.rglob("*") if p.is_file()) + b"\0")
            # Supply an immutable fixture snapshot, not the changing host tags.
            git_wrapper = directory / "git"
            git_wrapper.write_text('#!/bin/sh\ncase "$1" in\ntag) exit 0;;\nrev-parse) echo aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa;;\nls-files) if [ "$2" != "--others" ]; then cat "' + str(paths) + '"; fi;;\nshow) cat "' + str(root / prep.PROJECT) + '";;\n*) echo "Forbidden Git command in dry run: $*" >&2; exit 99;;\nesac\n')
            git_wrapper.chmod(0o755)
            gh_wrapper = directory / "gh"
            gh_wrapper.write_text('#!/bin/sh\necho "Forbidden GitHub call in dry run" >&2\nexit 99\n')
            gh_wrapper.chmod(0o755)
            before = (prep.git("status", "--porcelain"), prep.git("for-each-ref", "--format=%(refname) %(objectname)"), prep.git("branch", "--show-current"))
            fixture_before = prep.snapshot(root)
            env = dict(os.environ, PATH=str(directory) + os.pathsep + os.environ["PATH"])
            result = subprocess.run(["bash", "scripts/release_all.sh", "v1.6.2", "--dry-run"],
                                    cwd=root, env=env, text=True, capture_output=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("PASS:", result.stdout)
            self.assertEqual(fixture_before, prep.snapshot(root))
            self.assertEqual(before, (prep.git("status", "--porcelain"), prep.git("for-each-ref", "--format=%(refname) %(objectname)"), prep.git("branch", "--show-current")))

    def test_generation_is_repeatable_and_publication_is_separate(self):
        with tempfile.TemporaryDirectory(prefix="nve-docs-test-") as temp:
            root = Path(temp)
            fixture(root)
            state = dict(tag="v1.6.2", source="a" * 40, date="2026-09-05", build=1018,
                         published_tag="v1.6.1", published_build=1017, status="prepared")
            with mock.patch.dict(os.environ, NVE_RELEASE_OFFLINE="1"):
                prep.prepare_files(root, state)
                first = prep.snapshot(root)
                prep.prepare_files(root, state)
                self.assertEqual(first, prep.snapshot(root))
            for name in ["README.md", "site/index.html", "site/changelog.html",
                         *(f"site/{locale}/index.html" for locale in docs.LOCALIZED_WEBSITES)]:
                self.assertNotIn("releases/tag/v1.6.2", (root / name).read_text(), name)
            self.assertIn("Prepared release: **v1.6.2**", (root / "README.md").read_text())
            self.assertIn("What’s New in v1.6.2", (root / "Project/Sources/Neon Vision Editor/UI/PanelsAndHelpers.swift").read_text())
            app_source = (root / docs.WELCOME_TOUR_SWIFT.relative_to(ROOT)).read_text()
            release_cards = app_source.split("struct InAppChangelogView: View", 1)[1]
            self.assertEqual(re.findall(r'Release\(id: "([^"]+)"', release_cards)[0], "1.6.2")
            self.assertEqual(release_cards.count('Release(id: "1.6.2"'), 1)
            self.assertEqual(prep.project_build((root / prep.PROJECT).read_text()), 1018)
            prep.run("python3", "scripts/prepare_release_docs.py", "v1.6.2", "--published", cwd=root)
            prep.run("python3", "scripts/prepare_release_docs.py", "v1.6.2", "--check", cwd=root)
            self.assertNotIn("Prepared release:", (root / "README.md").read_text())
            self.assertIn("releases/tag/v1.6.2", (root / "site/index.html").read_text())
            published_state = json.loads((root / prep.STATE).read_text())
            self.assertEqual(published_state["status"], "published")
            self.assertEqual(published_state["published_tag"], "v1.6.2")
            self.assertEqual(published_state["published_build"], 1018)
            prep.validate_state(published_state)
            self.assertEqual(prep.project_build((root / prep.PROJECT).read_text()), 1018)

    def test_readiness_requires_matching_stable_release_and_uploaded_assets(self):
        release = dict(tag_name="v1.6.2", draft=False, prerelease=False, published_at="2026-09-05",
                       assets=[dict(name=n, size=1, state="uploaded") for n in public.ASSETS])
        self.assertTrue(public.ready(release, "v1.6.2"))
        for key, value in (("draft", True), ("prerelease", True), ("published_at", None), ("assets", [])):
            bad = copy.deepcopy(release)
            bad[key] = value
            self.assertFalse(public.ready(bad, "v1.6.2"))
        self.assertFalse(public.ready(release, "v1.6.3"))

    def test_checksums_reject_corruption_and_unexpected_paths(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            for name in public.ASSETS - {"SHA256SUMS.txt"}:
                (root / name).write_bytes(b"test artifact")
            digest = hashlib.sha256(b"test artifact").hexdigest()
            valid = "".join(f"{digest}  {name}\n" for name in sorted(public.ASSETS - {"SHA256SUMS.txt"}))
            (root / "SHA256SUMS.txt").write_text(valid)
            public.verify_checksums(root)
            for bad in (valid.replace(digest, "0" * 64), valid + f"{digest}  ../escape\n", valid + valid):
                (root / "SHA256SUMS.txt").write_text(bad)
                with self.assertRaises(ValueError):
                    public.verify_checksums(root)

    def test_dry_run_rejects_mutating_combinations(self):
        for args in (["scripts/release_prep.sh", "v1.6.2", "--dry-run", "--push"],
                     ["scripts/release_all.sh", "v1.6.2", "--dry-run", "--retag"],
                     ["scripts/release_all.sh", "v1.6.2", "--dry-run", "--replace-assets-from-app", "/nonexistent"]):
            result = subprocess.run(["bash", *args], cwd=ROOT, capture_output=True)
            self.assertNotEqual(result.returncode, 0)

    def test_dispatch_pins_sha_and_documentation_writers_queue(self):
        hosted = (ROOT / ".github/workflows/release-github-only.yml").read_text()
        release_all = (ROOT / "scripts/release_all.sh").read_text()
        checkout = hosted.split("- name: Checkout release source", 1)[1].split("- name: Validate release docs", 1)[0]
        self.assertNotIn("--depth=1", checkout)
        self.assertIn('merge-base --is-ancestor "$SOURCE_SHA" "$MAIN_SHA"', checkout)
        self.assertIn('-f ref="$RELEASE_SHA"', release_all)
        self.assertNotIn('-f ref=main', release_all)
        self.assertIn('--input - <<EOF', release_all)
        self.assertNotIn('-F "environment_ids[]=', release_all)
        self.assertIn("Reusing active ${WORKFLOW_NAME} run", release_all)
        for name in ("post-release-documentation-sync", "sync-readme-appstore-versions", "update-download-metrics"):
            workflow = (ROOT / f".github/workflows/{name}.yml").read_text()
            self.assertIn("group: public-documentation-writer", workflow)
            self.assertIn("queue: max", workflow)
            self.assertNotIn("run: sleep", workflow)
        metrics = (ROOT / ".github/workflows/update-download-metrics.yml").read_text()
        self.assertIn("METRICS_MERGE_TOKEN: ${{ secrets.METRIC_TOKEN }}", metrics)
        commit_step = metrics.split("- name: Commit and update metrics pull request", 1)[1]
        self.assertIn("GH_TOKEN: ${{ secrets.METRIC_TOKEN }}", commit_step)
        self.assertNotIn("GH_TOKEN: ${{ github.token }}", commit_step)
        self.assertNotIn("gh pr review", metrics)
        self.assertIn("if ! gh pr create", commit_step)
        self.assertNotIn("metrics_pr_created", metrics)
        self.assertNotIn("git commit --amend", metrics)
        self.assertIn('GH_TOKEN="${METRICS_MERGE_TOKEN}" gh pr merge "${metrics_pr}"', metrics)
        self.assertNotIn('|| echo "Auto-merge is unavailable', metrics)
        docs_sync = (ROOT / ".github/workflows/post-release-documentation-sync.yml").read_text()
        self.assertIn('scripts/ci/wait_for_required_checks.py "${docs_pr}"', docs_sync)
        self.assertIn('--head "${docs_sha}"', docs_sync)
        self.assertIn('--match-head-commit "${docs_sha}"', docs_sync)
        self.assertIn('if ! gh pr merge "${docs_pr}"', docs_sync)
        self.assertIn('if [[ -z "$merged_at" ]]', docs_sync)

    def test_publication_prs_use_automation_identity_and_preserve_published_assets(self):
        primary = (ROOT / ".github/workflows/release-github-only.yml").read_text()
        for workflow, step in (
            (primary, "Generate and publish signed Sparkle appcast"),
            ((ROOT / ".github/workflows/post-release-documentation-sync.yml").read_text(), "Commit repaired documentation"),
            ((ROOT / ".github/workflows/sync-readme-appstore-versions.yml").read_text(), "Commit and update pull request if changed"),
        ):
            env = workflow.split(f"- name: {step}", 1)[1].split("        run:", 1)[0]
            self.assertIn("GH_TOKEN: ${{ secrets.METRIC_TOKEN }}", env)
        self.assertIn("id: publish_verified_release", primary)
        rollback = primary.split("- name: Roll back broken release assets", 1)[1]
        self.assertIn("steps.publish_verified_release.outcome != 'success'", rollback)
        self.assertIn("steps.upload_release_assets.outputs.assets_reused == 'false'", rollback)
        updates = primary.split("- name: Trigger post-release updates", 1)[1]
        self.assertEqual(updates.count("gh workflow run post-release-documentation-sync.yml"), 1)
        self.assertLess(updates.index("gh workflow run post-release-documentation-sync.yml"),
                        updates.index("pages_run_id="))
        for path in (".github/workflows/release-notarized.yml",
                     ".github/workflows/release-notarized-selfhosted.yml",
                     "scripts/workflow-templates/release-notarized.yml",
                     "scripts/workflow-templates/release-notarized-selfhosted.yml"):
            fallback = (ROOT / path).read_text()
            self.assertIn("group: release-${{ inputs.tag }}", fallback)
            self.assertIn("cancel-in-progress: false", fallback)
            self.assertIn("id: verify_published_assets", fallback)
            self.assertIn("steps.verify_published_assets.outcome != 'success'", fallback)

    def test_reused_assets_still_repair_appcast_using_the_uploaded_zip(self):
        primary = (ROOT / ".github/workflows/release-github-only.yml").read_text()
        appcast = primary.split("- name: Generate and publish signed Sparkle appcast", 1)[1].split("- name: Trigger post-release updates", 1)[0]
        updates = primary.split("- name: Trigger post-release updates", 1)[1].split("- name: Roll back broken release assets", 1)[0]
        for step in (appcast, updates):
            condition = step.split("        env:", 1)[0]
            self.assertNotIn("assets_reused", condition)
            self.assertIn("!(inputs.dry_run || false)", condition)
        verify = primary.split("- name: Verify uploaded release assets", 1)[1].split("- name: Publish verified GitHub release", 1)[0]
        self.assertIn("id: verify_uploaded_assets", verify)
        self.assertIn('cp "$WORK_DIR/Neon.Vision.Editor.app.zip" "$RUNNER_TEMP/verified-release.zip"', verify)
        self.assertIn('if [[ "$zip_value" != "$dmg_value" ]]', verify)
        self.assertIn('cp "$verified_zip" "$appcast_dir/Neon.Vision.Editor.app.zip"', appcast)
        self.assertIn('!= "$RELEASE_ZIP_SHA256"', appcast)
        self.assertIn('appcast_build="$RELEASE_BUILD"', appcast)
        self.assertNotIn('$RUNNER_TEMP/export/Neon Vision Editor.app', appcast)

    def test_pages_lookup_matches_requested_source_not_dispatch_head(self):
        primary = (ROOT / ".github/workflows/release-github-only.yml").read_text()
        updates = primary.split("- name: Trigger post-release updates", 1)[1]
        expression = updates.split('--jq "', 1)[1].split('" || true', 1)[0]
        head = "a" * 40
        expression = expression.replace('\\"', '"').replace('${APPCAST_COMMIT}', head)
        runs = [{"databaseId": 456, "headSha": "b" * 40, "event": "workflow_dispatch",
                 "displayTitle": "Pages " + head}]
        result = subprocess.run(["jq", "-r", expression], input=json.dumps(runs), text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "456")
        runs[0]["displayTitle"] = "Pages wrong-source"
        result = subprocess.run(["jq", "-r", expression], input=json.dumps(runs), text=True, capture_output=True)
        self.assertEqual(result.stdout.strip(), "")
        pages = (ROOT / ".github/workflows/pages-deployment.yml").read_text()
        self.assertIn("run-name: Pages ${{ inputs.source_ref || github.sha }}", pages)

    def test_uploaded_metadata_and_zip_persistence_are_checked_before_signing(self):
        primary = (ROOT / ".github/workflows/release-github-only.yml").read_text()
        verify = primary.split("- name: Verify uploaded release assets", 1)[1].split("- name: Publish verified GitHub release", 1)[0]
        script = textwrap.dedent(verify[verify.index("          # Persist the exact uploaded ZIP"):])
        # Apple tooling is replaced only in this disposable shell harness.
        script = script.replace("/usr/libexec/PlistBuddy", "fixture-plist")
        with tempfile.TemporaryDirectory(prefix="nve-uploaded-metadata-") as temp:
            root = Path(temp)
            fakebin = root / "bin"
            fakebin.mkdir()
            plist = fakebin / "fixture-plist"
            plist.write_text('#!/bin/sh\ncase "$2" in\n*CFBundleShortVersionString) echo "$NVE_TEST_VERSION";;\n*CFBundleVersion) case "$3" in\n*/dmg/*) echo "$NVE_TEST_DMG_BUILD";;\n*) echo "$NVE_TEST_ZIP_BUILD";;\nesac;;\n*) exit 99;;\nesac\n')
            plist.chmod(0o755)
            work = root / "work"
            work.mkdir()
            uploaded = work / "Neon.Vision.Editor.app.zip"
            uploaded.write_bytes(b"exact published ZIP bytes, not a fresh build")
            output = root / "output"
            for version, zip_build, dmg_build, expected in (
                    ("1.9.3", "1085", "1085", 0), ("1.9.2", "1085", "1085", 1),
                    ("1.9.3", "invalid", "1085", 1), ("1.9.3", "1085", "1084", 1)):
                output.write_text("")
                env = {**os.environ, "PATH": str(fakebin) + os.pathsep + os.environ["PATH"],
                       "WORK_DIR": str(work), "MOUNT_POINT": str(root / "dmg"), "RUNNER_TEMP": str(root),
                       "GITHUB_OUTPUT": str(output), "TAG_NAME": "v1.9.3", "NVE_TEST_VERSION": version,
                       "NVE_TEST_ZIP_BUILD": zip_build, "NVE_TEST_DMG_BUILD": dmg_build}
                result = subprocess.run(["bash", "-euo", "pipefail", "-c", script], env=env,
                                        capture_output=True, text=True, timeout=5)
                self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
                if expected == 0:
                    self.assertEqual((root / "verified-release.zip").read_bytes(), uploaded.read_bytes())
                    self.assertIn("build=1085", output.read_text())
                    self.assertIn(hashlib.sha256(uploaded.read_bytes()).hexdigest(), output.read_text())
                else:
                    self.assertEqual(output.read_text(), "")

    def test_appcast_readiness_requires_one_matching_signed_item(self):
        url = "https://github.com/owner/repo/releases/download/v1.9.3/Neon.Vision.Editor.app.zip"
        signature = base64.b64encode(b"s" * 64).decode()
        item = (f'<item><sparkle:version>1085</sparkle:version>'
                f'<sparkle:shortVersionString>1.9.3</sparkle:shortVersionString>'
                f'<enclosure url="{url}" length="123" sparkle:edSignature="{signature}" /></item>')
        def feed(items):
            return f'<rss xmlns:sparkle="{public.SPARKLE}"><channel>{items}</channel></rss>'
        self.assertTrue(public.appcast_matches(feed(item), "1.9.3", "1085", url))
        bad_items = [item.replace('length="123"', 'length="0"'),
                     item.replace(signature, "not-base64"), item.replace(signature, ""),
                     item.replace("1085", "1084"), item.replace("1.9.3", "1.9.2"),
                     item.replace(url, "https://unexpected.invalid/app.zip")]
        for invalid in bad_items:
            self.assertFalse(public.appcast_matches(feed(invalid), "1.9.3", "1085", url))
        # Separate items may each contain a requested string but do not jointly
        # describe a valid update. The previous grep-based check accepted this.
        split_items = item.replace("1085", "1084") + item.replace("1.9.3", "1.9.2")
        for invalid in ("", "<broken>", feed(split_items)):
            self.assertFalse(public.appcast_matches(invalid, "1.9.3", "1085", url))

    def test_post_release_step_reports_pages_and_feed_failures_without_stopping_dispatches(self):
        primary = (ROOT / ".github/workflows/release-github-only.yml").read_text()
        step = primary.split("- name: Trigger post-release updates", 1)[1].split("- name: Roll back broken release assets", 1)[0]
        script = textwrap.dedent(step.split("        run: |\n", 1)[1])
        with tempfile.TemporaryDirectory(prefix="nve-post-release-step-") as temp:
            root = Path(temp)
            fakebin = root / "bin"
            fakebin.mkdir()
            commands = {
                "gh": '#!/bin/sh\ncase "$1 $2" in\n"workflow run") echo "$3" >> "$NVE_TEST_DISPATCHES";;\n"run list") echo 123;;\n"run view") echo "completed|${NVE_TEST_PAGES_STATE}";;\n*) exit 99;;\nesac\n',
                "curl": '#!/bin/sh\ncat "$NVE_TEST_FEED"\n',
                "sleep": '#!/bin/sh\nexit 0\n',
            }
            for name, body in commands.items():
                path = fakebin / name
                path.write_text(body)
                path.chmod(0o755)
            signature = base64.b64encode(b"s" * 64).decode()
            feed = (f'<rss xmlns:sparkle="{public.SPARKLE}"><channel><item>'
                    '<sparkle:version>1085</sparkle:version><sparkle:shortVersionString>1.9.3</sparkle:shortVersionString>'
                    f'<enclosure url="https://github.com/owner/repo/releases/download/v1.9.3/Neon.Vision.Editor.app.zip" '
                    f'length="123" sparkle:edSignature="{signature}" /></item></channel></rss>')
            feed_path = root / "feed.xml"
            log = root / "dispatches"
            for state, contents, expected in (("success", feed, 0), ("failure", feed, 1),
                                               ("success", feed.replace(signature, ""), 1)):
                feed_path.write_text(contents)
                log.write_text("")
                env = {**os.environ, "PATH": str(fakebin) + os.pathsep + os.environ["PATH"],
                       "GITHUB_REPOSITORY": "owner/repo", "APPCAST_COMMIT": "a" * 40,
                       "APPCAST_VERSION": "1.9.3", "APPCAST_BUILD": "1085", "TAG_NAME": "v1.9.3",
                       "NVE_TEST_PAGES_STATE": state, "NVE_TEST_FEED": str(feed_path),
                       "NVE_TEST_DISPATCHES": str(log)}
                result = subprocess.run(["bash", "-c", script], cwd=ROOT, env=env,
                                        capture_output=True, text=True, timeout=30)
                self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
                self.assertEqual(log.read_text().splitlines(), ["post-release-documentation-sync.yml",
                                  "update-download-metrics.yml", "sync-readme-appstore-versions.yml"])
                if expected:
                    self.assertIn("Public release assets are preserved", result.stderr)

    def test_current_publication_inputs_remain_valid(self):
        # Feed and manifest-only PRs avoid Xcode, but their inputs stay checked
        # by this required Linux preflight suite.
        manifest = ROOT / prep.STATE
        if manifest.exists():
            prep.validate_state(json.loads(manifest.read_text()))
        feed = (ROOT / "appcast.xml").read_bytes()
        self.assertEqual(feed, (ROOT / "site/appcast.xml").read_bytes())
        self.assertEqual(ET.fromstring(feed).tag, "rss")
        self.assertIsNotNone(ET.fromstring(feed).find("channel"))

    def test_swift_change_classifier_runs_on_actual_file_lists(self):
        workflow = (ROOT / ".github/workflows/swift.yml").read_text()
        expression = workflow.split("jq -se '", 1)[1].split("' <<<", 1)[0]
        cases = [
            ([{"filename": "appcast.xml", "status": "modified"},
              {"filename": "site/appcast.xml", "status": "modified"}], True),
            ([{"filename": "README.md", "status": "modified"},
              {"filename": prep.STATE, "status": "modified"}], True),
            ([{"filename": "Project/Sources/Editor.swift", "status": "modified"}], False),
            ([{"filename": "site/readme.md", "status": "renamed",
               "previous_filename": "Project/Sources/Editor.swift"}], False),
            ([{"filename": "appcast.xml", "status": "modified"},
              {"filename": ".github/workflows/swift.yml", "status": "modified"}], False),
            ([{"filename": "README.md"}], False), ([], False),
        ]
        for files, expected in cases:
            with self.subTest(files=files):
                result = subprocess.run(["jq", "-se", expression], input=json.dumps(files),
                                        capture_output=True, text=True)
                self.assertEqual(result.returncode == 0, expected, result.stderr)
        paginated = json.dumps(cases[0][0]) + "\n" + json.dumps(cases[2][0])
        self.assertNotEqual(subprocess.run(["jq", "-se", expression], input=paginated,
                                          capture_output=True, text=True).returncode, 0)

    def test_required_check_wait_rejects_partial_failed_and_ambiguous_checks(self):
        passed = [{"name": name, "bucket": "pass"} for name in sorted(required_checks.EXPECTED)]
        self.assertTrue(required_checks.checks_ready(passed))
        self.assertTrue(required_checks.checks_ready([dict(row, bucket="skipping") for row in passed]))
        for rows in ([], passed[:1], [{"name": "CodeRabbit", "bucket": "pass"}],
                     passed + [{"name": "additional required check", "bucket": "pending"}]):
            self.assertFalse(required_checks.checks_ready(rows))
        for bucket in ("fail", "cancel", "unknown", None):
            with self.assertRaises(ValueError):
                required_checks.checks_ready([dict(row, bucket=bucket) for row in passed])
        for rows in (None, {}, [{}], passed + passed):
            with self.assertRaises(ValueError):
                required_checks.checks_ready(rows)

    def test_required_check_wait_pins_head_and_handles_registration(self):
        head = "a" * 40
        info = {"headRefOid": head, "state": "OPEN"}
        passed = [{"name": name, "bucket": "pass"} for name in sorted(required_checks.EXPECTED)]
        def response(value, code=0):
            return mock.Mock(returncode=code, stdout=json.dumps(value))
        with mock.patch.object(required_checks.subprocess, "run", side_effect=[
                response(info), response([], 8), response(info), response(passed)]) as run, \
                mock.patch.object(required_checks.time, "sleep") as sleep:
            required_checks.wait(762, "owner/repo", head)
            self.assertEqual(sleep.call_count, 1)
            self.assertIn("--required", run.call_args.args[0])
            self.assertLessEqual(run.call_args.kwargs["timeout"], 30)
        unregistered = mock.Mock(returncode=1, stdout="", stderr="no checks reported on branch")
        with mock.patch.object(required_checks.subprocess, "run", side_effect=[
                response(info), unregistered, response(info), response(passed)]), \
                mock.patch.object(required_checks.time, "sleep") as sleep:
            required_checks.wait(762, "owner/repo", head)
            self.assertEqual(sleep.call_count, 1)
        for value in (dict(info, headRefOid="b" * 40), dict(info, state="CLOSED")):
            with mock.patch.object(required_checks.subprocess, "run", return_value=response(value)), \
                    self.assertRaisesRegex(ValueError, "changed"):
                required_checks.wait(762, "owner/repo", head)
        with mock.patch.object(required_checks.subprocess, "run", return_value=response({}, 4)), \
                self.assertRaisesRegex(ValueError, "query failed"):
            required_checks.wait(762, "owner/repo", head)
        with mock.patch.object(required_checks.time, "monotonic", side_effect=[0, 2]), \
                self.assertRaises(TimeoutError):
            required_checks.wait(762, "owner/repo", head, timeout=1)

    def test_architecture_thinning_precedes_export_not_build(self):
        project = (ROOT / "Neon Vision Editor.xcodeproj/project.pbxproj").read_text()
        self.assertNotIn("lipo -remove", project)
        for path in (
            ".github/workflows/release-github-only.yml",
            ".github/workflows/release-notarized-selfhosted.yml",
            "scripts/workflow-templates/release-notarized.yml",
            "scripts/workflow-templates/release-notarized-selfhosted.yml",
        ):
            workflow = (ROOT / path).read_text()
            preparation = workflow.index('bash scripts/prepare_apple_silicon_archive.sh "$ARCHIVE_PATH"')
            self.assertLess(workflow.index("- name: Export app"), preparation)
            self.assertLess(preparation, workflow.index("xcodebuild -exportArchive"))

    def test_hosted_preflight_does_not_pass_when_runtime_checks_are_skipped(self):
        preflight = (ROOT / ".github/workflows/pre-release-ci.yml").read_text()
        self.assertIn("runs-on: ubuntu-latest", preflight)
        self.assertIn("uses: actions/checkout@v5", preflight)
        self.assertNotIn("xcodebuild", preflight)
        self.assertNotIn("project_probe", preflight)
        swift = (ROOT / ".github/workflows/swift.yml").read_text()
        self.assertNotIn("- name: Run critical runtime tests", preflight)
        runtime = swift.split("- name: Run critical runtime and performance tests", 1)[1].split(
            "- name: Upload virtual editor performance results", 1
        )[0]
        self.assertNotIn("if:", runtime)
        self.assertIn('Neon Vision EditorTests/AppDelegateExternalOpenTests', runtime)
        self.assertLess(swift.index("- name: Build platform matrix"), swift.index("- name: Run critical runtime and performance tests"))
        self.assertIn("- name: Verify icon payload in built app", swift)

    @unittest.skipUnless(shutil.which("ssh-keygen"), "SSH signing executable unavailable")
    def test_real_local_worktree_signing_resume_and_source_preservation(self):
        # Only disposable repositories and a disposable SSH key are used.
        # gh is a stub; origin is a local bare repository, not GitHub.
        with tempfile.TemporaryDirectory(prefix="nve-release-integration-") as temp:
            base = Path(temp)
            root = base / "repo"
            root.mkdir()
            fixture(root)
            key = base / "test-key"
            # The network boundary is independently tested below. This subprocess
            # fixture exercises real Git/signing without accessing Apple services.
            (root / "scripts/cloud_build_number.py").write_text('import os\nclass CloudBuildCounter:\n    @classmethod\n    def from_environment(cls): return cls()\n    def snapshot(self): return {"product_id": "fixture", "max_number": int(os.environ.get("NVE_TEST_CLOUD_NUMBER", "1040"))}\n    def assert_unchanged(self, expected, candidate):\n        if expected != self.snapshot() or candidate <= self.snapshot()["max_number"]: raise ValueError("Cloud changed")\n')
            prep.run("ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", str(key))
            signers = base / "allowed-signers"
            signers.write_text("release-test@example.invalid " + key.with_suffix(".pub").read_text())
            prep.run("git", "init", "-q", "-b", "develop", cwd=root)
            for name, value in {"user.name": "Release Test", "user.email": "release-test@example.invalid",
                                "gpg.format": "ssh", "user.signingkey": str(key),
                                "gpg.ssh.allowedSignersFile": str(signers), "core.hooksPath": "/dev/null",
                                "core.autocrlf": "false"}.items():
                prep.run("git", "config", name, value, cwd=root)
            prep.run("git", "add", "--all", cwd=root)
            prep.run("git", "commit", "-q", "-S", "-m", "Fixture baseline", cwd=root)
            prep.run("git", "tag", "v1.6.1", cwd=root)
            origin = base / "origin.git"
            prep.run("git", "init", "--bare", "-q", str(origin))
            prep.run("git", "remote", "add", "origin", str(origin), cwd=root)
            prep.run("git", "push", "-q", "origin", "develop", "--tags", cwd=root)
            fakebin = base / "bin"
            fakebin.mkdir()
            fake = fakebin / "gh"
            fake.write_text('#!/bin/sh\ncase "$1" in\napi) printf "1\\t${NVE_TEST_MILESTONE_STATE:-open}\\n";;\nissue) echo "[]";;\n*) exit 97;;\nesac\n')
            fake.chmod(0o755)
            env = dict(os.environ, PATH=str(fakebin) + os.pathsep + os.environ["PATH"])
            before = prep.git("rev-parse", "HEAD", cwd=root)
            command = [sys.executable, "scripts/release_prepare.py", "v1.6.2", "--date", "2026-09-05"]
            blocked = subprocess.run(command, cwd=root, env=env, text=True, capture_output=True)
            self.assertNotEqual(blocked.returncode, 0)
            release = base / "repo-release-1.6.2"
            self.assertTrue((release / prep.STATE).exists(), blocked.stdout + blocked.stderr)
            allocated = json.loads((release / prep.STATE).read_text())
            self.assertGreaterEqual(allocated["build"], 1041)
            env["NVE_TEST_MILESTONE_STATE"] = "closed"
            resumed = subprocess.run(command + ["--resume"], cwd=root, env=env, text=True, capture_output=True)
            self.assertEqual(resumed.returncode, 0, resumed.stdout + resumed.stderr)
            release_sha = prep.git("rev-parse", "HEAD", cwd=release)
            repeated = subprocess.run(command, cwd=root, env=env, text=True, capture_output=True)
            self.assertEqual(repeated.returncode, 0, repeated.stdout + repeated.stderr)
            self.assertEqual(release_sha, prep.git("rev-parse", "HEAD", cwd=release))
            self.assertEqual(allocated, json.loads((release / prep.STATE).read_text()))
            self.assertEqual(before, prep.git("rev-parse", "HEAD", cwd=root))
            self.assertEqual("develop", prep.git("branch", "--show-current", cwd=root))
            self.assertEqual("", prep.git("status", "--porcelain", cwd=root))
            self.assertEqual("", prep.git("ls-remote", "--heads", "origin", "refs/heads/release/1.6.2", cwd=root))
            env["NVE_TEST_CLOUD_NUMBER"] = str(allocated["build"])
            stale = subprocess.run(command, cwd=root, env=env, text=True, capture_output=True)
            self.assertNotEqual(stale.returncode, 0)
            self.assertEqual(release_sha, prep.git("rev-parse", "HEAD", cwd=release))
            env.pop("NVE_TEST_CLOUD_NUMBER")
            (release / "unrelated.txt").write_text("preserve me")
            rejected = subprocess.run(command + ["--resume"], cwd=root, env=env, text=True, capture_output=True)
            self.assertNotEqual(rejected.returncode, 0)
            self.assertEqual("preserve me", (release / "unrelated.txt").read_text())


class CloudCounterTests(unittest.TestCase):
    def setUp(self):
        config = mock.patch.object(cloud_module, "local_setting", return_value="")
        config.start()
        self.addCleanup(config.stop)
        environment = mock.patch.dict(os.environ)
        environment.start()
        self.addCleanup(environment.stop)
        os.environ.pop("ASC_CLOUD_BASELINE_MAX_NUMBER", None)
        self.client = cloud_module.CloudBuildCounter("product-id", "fixture-token")

    @staticmethod
    def page(number=1028, progress="COMPLETE", next_url=None):
        return {"data": [{"type": "ciBuildRuns", "id": str(number),
                          "attributes": {"number": number, "executionProgress": progress}}],
                "links": {"next": next_url}}

    def test_all_pages_contribute_to_maximum(self):
        next_url = cloud_module.ORIGIN + "/v1/ciProducts/product-id/buildRuns?cursor=older"
        with mock.patch.object(self.client, "_get", side_effect=[self.page(1028, next_url=next_url), self.page(1032)]):
            self.assertEqual(self.client.snapshot(), {"product_id": "product-id", "max_number": 1032})

    def test_empty_history_requires_explicit_baseline(self):
        empty = {"data": [], "links": {}}
        with mock.patch.object(self.client, "_get", return_value=empty):
            with self.assertRaisesRegex(ValueError, "ASC_CLOUD_BASELINE_MAX_NUMBER"):
                self.client.snapshot()
            with mock.patch.dict(os.environ, {"ASC_CLOUD_BASELINE_MAX_NUMBER": "1132"}):
                self.assertEqual(self.client.snapshot(), {"product_id": "product-id", "max_number": 1132})
            for bad in ("0", "-3", "abc"):
                with self.subTest(bad=bad), mock.patch.dict(os.environ, {"ASC_CLOUD_BASELINE_MAX_NUMBER": bad}):
                    with self.assertRaisesRegex(ValueError, "positive integer"):
                        self.client.snapshot()
        with mock.patch.object(self.client, "_get", return_value=self.page(1140)), \
                mock.patch.dict(os.environ, {"ASC_CLOUD_BASELINE_MAX_NUMBER": "1132"}):
            self.assertEqual(self.client.snapshot()["max_number"], 1140)

    def test_running_pending_and_unknown_states_block(self):
        for progress in ("PENDING", "RUNNING", None, "OTHER"):
            with self.subTest(progress=progress), mock.patch.object(self.client, "_get", return_value=self.page(progress=progress)):
                with self.assertRaisesRegex(ValueError, "active, queued or unknown"):
                    self.client.snapshot()

    def test_ignored_running_run_still_counts_toward_maximum(self):
        history = self.page(1123)
        history['data'] += self.page(1124, 'RUNNING')['data']
        with mock.patch.object(self.client, '_get', return_value=history):
            with self.assertRaisesRegex(ValueError, r"\(1124\)"):
                self.client.snapshot()
            with mock.patch.dict(os.environ, {'ASC_IGNORE_CLOUD_RUN_NUMBERS': '1124'}):
                self.assertEqual(self.client.snapshot()['max_number'], 1124)

    def test_old_testflight_distribution_does_not_block_counter(self):
        history = self.page(1028)
        history['data'] += self.page(968, 'RUNNING')['data']
        actions = {'data': [
            {'id': 'archive', 'type': 'ciBuildActions', 'attributes': {
                'actionType': 'ARCHIVE', 'name': 'Archive - macOS',
                'executionProgress': 'COMPLETE', 'completionStatus': 'SUCCEEDED',
                'finishedDate': '2026-08-05T23:44:16Z'}},
            {'id': 'distribution', 'type': 'ciBuildActions', 'attributes': {
                'actionType': 'TEST', 'name': 'TestFlight External Testing - macOS',
                'executionProgress': 'RUNNING', 'completionStatus': None,
                'startedDate': '2026-08-05T23:48:01Z', 'finishedDate': None}}
        ], 'links': {}}
        actions['data'].append({'id': 'notarize', 'type': 'ciBuildActions', 'attributes': {
            'actionType': 'ARCHIVE', 'name': 'Notarize - macOS',
            'executionProgress': 'COMPLETE', 'completionStatus': 'SUCCEEDED',
            'finishedDate': '2026-08-05T23:49:04Z'}})
        with mock.patch.object(self.client, '_get', side_effect=[history, actions]):
            self.assertEqual(self.client.snapshot()['max_number'], 1028)

        next_url = cloud_module.ORIGIN + '/v1/ciBuildRuns/968/actions?cursor=next'
        first = {'data': actions['data'][:1], 'links': {'next': next_url}}
        second = {'data': actions['data'][1:], 'links': {}}
        with mock.patch.object(self.client, '_get', side_effect=[history, first, second]) as get:
            self.assertEqual(self.client.snapshot()['max_number'], 1028)
            self.assertEqual(get.call_args.kwargs, {'action_run_id': '968'})
        for bad in ({'data': actions['data'], 'links': {'next': next_url}},
                    {'data': None, 'links': {}}, {'data': actions['data'], 'links': {'next': 42}},
                    {'data': actions['data'], 'links': {'next': ''}}):
            with mock.patch.object(self.client, '_get', side_effect=[history, first, bad]):
                with self.assertRaises(ValueError):
                    self.client.snapshot()

        failed_archive = copy.deepcopy(actions)
        failed_archive['data'][0]['attributes']['completionStatus'] = 'FAILED'
        with mock.patch.object(self.client, '_get', side_effect=[history, failed_archive]):
            with self.assertRaises(ValueError):
                self.client.snapshot()

        with mock.patch.object(self.client, '_get') as get:
            self.assertFalse(self.client._only_lingering_distribution('968', 0))
            get.assert_not_called()

        for field, value in [('name', 'Unit tests'), ('actionType', 'BUILD'),
                             ('executionProgress', 'PENDING'), ('startedDate', None),
                             ('startedDate', '2026-08-05T23:40:00Z')]:
            bad = copy.deepcopy(actions)
            bad['data'][1]['attributes'][field] = value
            with self.subTest(field=field, value=value), mock.patch.object(self.client, '_get', side_effect=[history, bad]):
                with self.assertRaises(ValueError):
                    self.client.snapshot()

        for records in ([], actions['data'][1:], [dict(actions['data'][0], attributes={})]):
            with mock.patch.object(self.client, '_get', side_effect=[history, {'data': records, 'links': {}}]):
                with self.assertRaises(ValueError):
                    self.client.snapshot()

        latest_running = self.page(1029, 'RUNNING')
        latest_running['data'] += self.page(1028)['data']
        with mock.patch.object(self.client, '_get', return_value=latest_running) as get:
            with self.assertRaises(ValueError):
                self.client.snapshot()
            self.assertEqual(get.call_count, 1)

    def test_empty_malformed_and_duplicate_history_block(self):
        bad_pages = [{"data": [], "links": {}}, {"data": None, "links": {}},
                     self.page(number=True), self.page(number="1028"), self.page(number=-1)]
        for page in bad_pages:
            with self.subTest(page=page), mock.patch.object(self.client, "_get", return_value=page):
                with self.assertRaises(ValueError):
                    self.client.snapshot()
        url = cloud_module.ORIGIN + "/v1/ciProducts/product-id/buildRuns?cursor=next"
        with mock.patch.object(self.client, "_get", side_effect=[self.page(next_url=url), self.page()]):
            with self.assertRaisesRegex(ValueError, "pagination"):
                self.client.snapshot()

    def test_counter_change_and_consumed_candidate_block(self):
        expected = {"product_id": "product-id", "max_number": 1028}
        with mock.patch.object(self.client, "snapshot", return_value=expected):
            self.client.assert_unchanged(expected, 1029)
            with self.assertRaises(ValueError):
                self.client.assert_unchanged(expected, 1028)
        with mock.patch.object(self.client, "snapshot", return_value=dict(expected, max_number=1029)):
            with self.assertRaisesRegex(ValueError, "counter changed"):
                self.client.assert_unchanged(expected, 1029)

    def test_credentials_are_required_and_not_disclosed(self):
        with mock.patch.dict(os.environ, {}, clear=True):
            with self.assertRaisesRegex(ValueError, "ASC_CLOUD_PRODUCT_ID"):
                cloud_module.CloudBuildCounter.from_environment()
        with mock.patch.dict(os.environ, {"ASC_CLOUD_PRODUCT_ID": "product-id", "ASC_API_TOKEN": "test-secret"}, clear=True):
            self.assertEqual(cloud_module.CloudBuildCounter.from_environment().product_id, "product-id")

    def test_keychain_token_is_read_without_logging(self):
        env = {"ASC_CLOUD_PRODUCT_ID": "product-id", "ASC_TOKEN_KEYCHAIN_SERVICE": "fixture-service"}
        with mock.patch.dict(os.environ, env, clear=True), mock.patch.object(cloud_module.subprocess, "run", return_value=mock.Mock(stdout="test-secret\n")) as command:
            self.assertEqual(cloud_module.CloudBuildCounter.from_environment().product_id, "product-id")
            self.assertNotIn("test-secret", str(command.call_args))

    def test_pagination_cannot_send_credentials_elsewhere(self):
        for url in ("https://evil.invalid/buildRuns", "http://api.appstoreconnect.apple.com/v1/ciProducts/product-id/buildRuns",
                    cloud_module.ORIGIN + "/v1/ciProducts/another-product/buildRuns"):
            with mock.patch.object(self.client._opener, "open") as opened:
                with self.assertRaisesRegex(ValueError, "unexpected"):
                    self.client._get(url, 1)
                opened.assert_not_called()
        self.assertIsNone(cloud_module.NoRedirect().redirect_request(None, None, 302, "", {}, "https://evil.invalid"))

    def test_action_requests_are_scoped_to_the_resolved_run(self):
        correct = cloud_module.ORIGIN + '/v1/ciBuildRuns/968/actions'
        for url in (correct.replace('/968/', '/969/'), correct.replace('https:', 'http:'),
                    'https://evil.invalid/v1/ciBuildRuns/968/actions', correct + '#fragment'):
            with mock.patch.object(self.client._opener, 'open') as opened:
                with self.assertRaises(ValueError):
                    self.client._get(url, 1, action_run_id='968')
                opened.assert_not_called()
        with self.assertRaises(ValueError):
            self.client._get(correct, 1, action_run_id='../968')
        response = mock.MagicMock()
        response.__enter__.return_value.read.return_value = b'{}'
        with mock.patch.object(self.client._opener, 'open', return_value=response) as opened:
            self.client._get(correct, 1, action_run_id='968')
            self.assertEqual(opened.call_args.args[0].get_method(), 'GET')

    def test_auth_rate_limit_and_network_errors_are_sanitized(self):
        url = cloud_module.ORIGIN + "/v1/ciProducts/product-id/buildRuns"
        for status in (401, 403, 429, 500):
            error = cloud_module.urllib.error.HTTPError(url, status, "fixture-token", {}, None)
            with mock.patch.object(self.client._opener, "open", side_effect=error):
                with self.assertRaises(ValueError) as raised:
                    self.client._get(url, 1)
                self.assertNotIn("fixture-token", str(raised.exception))
                self.assertIn(str(status), str(raised.exception))
        with mock.patch.object(self.client._opener, "open", side_effect=TimeoutError("fixture-token")):
            with self.assertRaises(ValueError) as raised:
                self.client._get(url, 1)
            self.assertNotIn("fixture-token", str(raised.exception))

    def test_successful_request_is_read_only_and_bounded(self):
        url = cloud_module.ORIGIN + "/v1/ciProducts/product-id/buildRuns"
        response = mock.MagicMock()
        response.__enter__.return_value.read.return_value = json.dumps(self.page()).encode()
        with mock.patch.object(self.client._opener, "open", return_value=response) as opened:
            self.assertEqual(self.client._get(url, 10), self.page())
            request = opened.call_args.args[0]
            self.assertEqual(request.get_method(), "GET")
            self.assertIsNone(request.data)
            self.assertEqual(opened.call_args.kwargs["timeout"], 10)
            response.__enter__.return_value.read.assert_called_once_with(2_000_001)

    def test_malformed_and_oversized_response_block(self):
        url = cloud_module.ORIGIN + "/v1/ciProducts/product-id/buildRuns"
        for payload in (b"not-json", b"[]", b"x" * 2_000_001):
            response = mock.MagicMock()
            response.__enter__.return_value.read.return_value = payload
            with mock.patch.object(self.client._opener, "open", return_value=response):
                with self.assertRaises(ValueError):
                    self.client._get(url, 1)


class TeamKeyAuthenticationTests(unittest.TestCase):
    def setUp(self):
        from cryptography.hazmat.primitives import serialization
        from cryptography.hazmat.primitives.asymmetric import ec
        self.temp = tempfile.TemporaryDirectory(prefix="nve-auth-test-")
        self.addCleanup(self.temp.cleanup)
        self.key = ec.generate_private_key(ec.SECP256R1())
        self.path = Path(self.temp.name) / "AuthKey_TESTKEY123.p8"
        self.path.write_bytes(self.key.private_bytes(serialization.Encoding.PEM,
                             serialization.PrivateFormat.PKCS8, serialization.NoEncryption()))
        self.path.chmod(0o600)
        self.key_id = "TESTKEY123"
        self.issuer = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
        self.url = cloud_module.ORIGIN + "/v1/ciProducts/product-id/buildRuns?limit=200&fields%5BciBuildRuns%5D=number,executionProgress"

    def signer(self):
        return cloud_module.TeamKeyToken(self.key_id, self.issuer, str(self.path))

    @staticmethod
    def decode(value):
        return base64.urlsafe_b64decode(value + "=" * (-len(value) % 4))

    def test_signature_scope_and_renewal(self):
        from cryptography.hazmat.primitives import hashes
        from cryptography.hazmat.primitives.asymmetric import ec, utils
        signer = self.signer()
        for now in (1000, 2000):
            with mock.patch.object(cloud_module.time, "time", return_value=now):
                token = signer(self.url)
            header, payload, signature = token.split(".")
            self.assertEqual(json.loads(self.decode(header)), {"alg": "ES256", "kid": self.key_id, "typ": "JWT"})
            claims = json.loads(self.decode(payload))
            self.assertEqual(claims, {"iss": self.issuer, "iat": now, "exp": now + 120,
                             "aud": "appstoreconnect-v1", "scope": ["GET " + self.url.removeprefix(cloud_module.ORIGIN)]})
            raw = self.decode(signature)
            self.assertEqual(len(raw), 64)
            der = utils.encode_dss_signature(int.from_bytes(raw[:32], "big"), int.from_bytes(raw[32:], "big"))
            self.key.public_key().verify(der, (header + "." + payload).encode(), ec.ECDSA(hashes.SHA256()))

        actions_url = cloud_module.ORIGIN + '/v1/ciBuildRuns/968/actions?limit=200'
        claims = json.loads(self.decode(signer(actions_url).split('.')[1]))
        self.assertEqual(claims['scope'], ['GET /v1/ciBuildRuns/968/actions?limit=200'])

    def test_private_key_location_permissions_and_content(self):
        self.path.chmod(0o644)
        with self.assertRaisesRegex(ValueError, "permissions"):
            self.signer()
        self.path.chmod(0o600)
        (self.path.parent / ".git").mkdir()
        with self.assertRaisesRegex(ValueError, "outside Git"):
            self.signer()
        (self.path.parent / ".git").rmdir()
        self.path.write_text("private fixture contents must not appear in errors")
        with self.assertRaisesRegex(ValueError, "P-256") as error:
            self.signer()
        self.assertNotIn("private fixture", str(error.exception))
        self.path.unlink()
        with self.assertRaisesRegex(ValueError, "Could not read"):
            self.signer()

    def test_wrong_curve_and_identifiers_are_rejected(self):
        from cryptography.hazmat.primitives import serialization
        from cryptography.hazmat.primitives.asymmetric import ec
        self.path.write_bytes(ec.generate_private_key(ec.SECP384R1()).private_bytes(
            serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption()))
        with self.assertRaisesRegex(ValueError, "P-256"):
            self.signer()
        for key_id, issuer in (("", self.issuer), (self.key_id, "not-an-issuer")):
            with self.assertRaises(ValueError):
                cloud_module.TeamKeyToken(key_id, issuer, str(self.path))
        with self.assertRaisesRegex(ValueError, "absolute"):
            cloud_module.TeamKeyToken(self.key_id, self.issuer, "relative.p8")

    def test_authentication_precedence_and_local_configuration(self):
        settings = {"productId": "product-id", "keyId": self.key_id,
                    "issuerId": self.issuer, "privateKeyPath": str(self.path)}
        with mock.patch.dict(os.environ, {}, clear=True), mock.patch.object(cloud_module, "local_setting", side_effect=settings.get):
            client = cloud_module.CloudBuildCounter.from_environment()
            self.assertIsInstance(client._token, cloud_module.TeamKeyToken)
        with mock.patch.dict(os.environ, {"ASC_CLOUD_PRODUCT_ID": "override", "ASC_API_TOKEN": "external-token"}, clear=True), mock.patch.object(cloud_module, "local_setting") as config:
            client = cloud_module.CloudBuildCounter.from_environment()
            self.assertEqual(client.product_id, "override")
            self.assertEqual(client._token, "external-token")
            config.assert_not_called()
        env = {"ASC_CLOUD_PRODUCT_ID": "product-id", "ASC_KEY_ID": self.key_id,
               "ASC_ISSUER_ID": self.issuer, "ASC_PRIVATE_KEY_PATH": str(self.path)}
        with mock.patch.dict(os.environ, env, clear=True), mock.patch.object(cloud_module, "local_setting") as config:
            self.assertIsInstance(cloud_module.CloudBuildCounter.from_environment()._token, cloud_module.TeamKeyToken)
            config.assert_not_called()

    def test_generated_tokens_are_refreshed_only_for_valid_requests(self):
        signer = mock.Mock(return_value="generated-token")
        client = cloud_module.CloudBuildCounter("product-id", signer)
        response = mock.MagicMock()
        response.__enter__.return_value.read.return_value = b'{}'
        with mock.patch.object(client._opener, "open", return_value=response):
            client._get(self.url, 1)
            client._get(self.url, 1)
            self.assertEqual(signer.call_count, 2)
            with self.assertRaises(ValueError):
                client._get("https://evil.invalid/", 1)
            self.assertEqual(signer.call_count, 2)
        for url in ("https://evil.invalid/", self.url + "#fragment", self.url.replace("https:", "http:")):
            with self.assertRaises(ValueError):
                self.signer()(url)

    def test_local_config_is_never_read_from_global_settings(self):
        with mock.patch.object(cloud_module.subprocess, "run", return_value=mock.Mock(returncode=0, stdout="fixture\n")) as run:
            self.assertEqual(cloud_module.local_setting("keyId"), "fixture")
            self.assertIn("--local", run.call_args.args[0])
            self.assertIn("nve.asc.keyId", run.call_args.args[0])
        with mock.patch.object(cloud_module.subprocess, "run", return_value=mock.Mock(returncode=1)):
            self.assertEqual(cloud_module.local_setting("keyId"), "")


if __name__ == "__main__":
    unittest.main()
