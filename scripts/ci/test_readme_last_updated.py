#!/usr/bin/env python3
"""README "Last updated" must not move backwards for the same release."""
import importlib.util
import pathlib
import sys
import unittest

SCRIPTS = pathlib.Path(__file__).resolve().parents[1]


def load(name):
    spec = importlib.util.spec_from_file_location(name, SCRIPTS / f"{name}.py")
    module = importlib.util.module_from_spec(spec)
    # dataclasses resolve postponed annotations through sys.modules.
    sys.modules[name] = module
    try:
        spec.loader.exec_module(module)
    except BaseException:
        sys.modules.pop(name, None)
        raise
    return module


README = "> Last updated (README): **2026-10-23** for latest release **v2.1.0**\n"


class ReadmeLastUpdatedTests(unittest.TestCase):
    def test_writers_keep_the_later_date_for_the_same_release(self):
        for name in ("update_download_metrics", "sync_readme_appstore_versions"):
            module = load(name)
            with self.subTest(script=name):
                # A UTC run on the evening before the release's local date.
                self.assertEqual(module.readme_last_updated_date(README, "v2.1.0", "2026-10-22"), "2026-10-23")
                self.assertEqual(module.readme_last_updated_date(README, "v2.1.0", "2026-10-24"), "2026-10-24")
                # A new release always takes the current date.
                self.assertEqual(module.readme_last_updated_date(README, "v2.2.0", "2026-10-22"), "2026-10-22")
                legacy = README.replace("latest release", "release line")
                self.assertEqual(module.readme_last_updated_date(legacy, "v2.1.0", "2026-10-22"), "2026-10-23")

    def test_store_sync_updates_the_readme_without_claiming_unverified_store_status(self):
        module = load("sync_readme_appstore_versions")
        readme = (SCRIPTS.parent / "README.md").read_text(encoding="utf-8")
        for store_tag in ("v1.9.2", "v9.9.9"):
            with self.subTest(store=store_tag):
                updated = module.sync_readme_versions(readme, "v9.9.9", store_tag, "2026-10-24")
                self.assertIn("> Direct GitHub release: **v9.9.9**", updated)
                self.assertIn(f"| **{store_tag}** | Current public App Store listing |", updated)
                self.assertNotIn("In Apple review", updated)
                self.assertNotIn("currently in Apple review", updated)
                # Rows for macOS App Store and TestFlight are maintained by hand
                # from App Store Connect; the sync must leave them untouched.
                for row in ("| **Store status** | macOS |", "| **Store** | visionOS |", "| **Beta** | iOS / iPadOS / macOS / visionOS |"):
                    before = next(line for line in readme.splitlines() if line.startswith(row))
                    after = next(line for line in updated.splitlines() if line.startswith(row))
                    self.assertEqual(after, before)
                # A second sync is a no-op.
                self.assertEqual(module.sync_readme_versions(updated, "v9.9.9", store_tag, "2026-10-24"), updated)

    def test_store_sync_preserves_the_next_minor_release_target(self):
        module = load("sync_readme_appstore_versions")
        readme = module.read_text(module.README)
        published = module.latest_readme_tag(readme)
        major, minor, _ = module.parse_stable_semver(published)
        planned = f"> Next release target: **v{major}.{minor + 1}.0**"
        readme = "\n".join(planned if line.startswith("> Next release target:") else line
                           for line in readme.split("\n"))
        self.assertIn(planned, module.sync_readme_versions(readme, published, published, "2026-12-09"))

    def test_verified_platform_overrides_update_all_download_pages(self):
        module = load("sync_readme_appstore_versions")
        versions = {"mac_store_tag": "v9.9.7", "vision_store_tag": "v9.9.8"}
        readme = module.read_text(module.README)
        updated = module.sync_readme_versions(readme, "v9.9.9", "v9.9.9", "2026-12-09", **versions)
        for prefix, version in (("| **Store status** | macOS |", "v9.9.7"),
                                ("| **Store** | visionOS |", "v9.9.8")):
            row = next(line for line in updated.splitlines() if line.startswith(prefix))
            self.assertIn(f"| **{version}** |", row)
        self.assertEqual(module.sync_readme_versions(updated, "v9.9.9", "v9.9.9", "2026-12-09", **versions), updated)

        self.assertEqual(len(module.WEBSITES), 7)
        for path in module.WEBSITES:
            with self.subTest(page=path):
                website = module.read_text(path)
                synced = module.sync_website_app_store_version(website, "v9.9.9", **versions)
                self.assertIn("iOS / iPadOS · v9.9.9</span>", synced)
                self.assertIn("macOS · v9.9.7</span>", synced)
                self.assertIn("visionOS · v9.9.8</span>", synced)
                self.assertEqual(module.sync_website_app_store_version(synced, "v9.9.9", **versions), synced)

    def test_metrics_update_keeps_a_blank_line_before_the_next_heading(self):
        module = load("update_download_metrics")
        readme = (SCRIPTS.parent / "README.md").read_text(encoding="utf-8")
        updated = module.update_readme(readme, "v9.9.9", 1, 2, "2026-12-18", 3, "2026-12-18", "2026-12-18")
        lines = updated.splitlines()
        index = next(i for i, line in enumerate(lines) if line.startswith('  <img alt="View snapshot (UTC)"'))
        self.assertEqual(lines[index + 1], "</p>")
        self.assertEqual(lines[index + 2], "")
        self.assertNotEqual(lines[index + 3], "")
        # A second run is a no-op.
        again = module.update_readme(updated, "v9.9.9", 1, 2, "2026-12-18", 3, "2026-12-18", "2026-12-18")
        self.assertEqual(again, updated)

    def test_store_versions_must_be_plain_tags(self):
        module = load("sync_readme_appstore_versions")
        self.assertEqual(module.normalize_tag(" 2.4.0 "), "v2.4.0")
        website = module.read_text(module.WEBSITES[0])
        for value in ("2.4.0<script>alert(1)</script>", "v2.4.0\" onload=\"x", "2.4", "v2.4.0-beta"):
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    module.normalize_tag(value)
                with self.assertRaises(ValueError):
                    module.sync_website_app_store_version(website, value)


if __name__ == "__main__":
    unittest.main()
