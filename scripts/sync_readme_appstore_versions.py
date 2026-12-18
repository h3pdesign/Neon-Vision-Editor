#!/usr/bin/env python3
"""Sync README release/version lines with GitHub release and public App Store metadata."""

from __future__ import annotations

import argparse
import datetime as dt
import html
import json
import pathlib
import re
import sys
import urllib.error
import urllib.request


ROOT = pathlib.Path(__file__).resolve().parents[1]
README = ROOT / "README.md"
# Home page per locale; site/guide/ holds the user guide, not download rows.
WEBSITES = [
    ROOT / "site" / "index.html",
    *sorted(path for path in (ROOT / "site").glob("*/index.html") if path.parent.name != "guide"),
]
APP_STORE_ID = "6758950965"
APP_STORE_COUNTRY = "de"


def read_text(path: pathlib.Path) -> str:
    return path.read_text(encoding="utf-8")


def write_text(path: pathlib.Path, content: str) -> None:
    path.write_text(content, encoding="utf-8")


STABLE_TAG = re.compile(r"v\d+\.\d+\.\d+")


def normalize_tag(value: str) -> str:
    """Accept only a stable vX.Y.Z tag; the value is written into README and HTML."""
    value = value.strip()
    if not value:
        raise ValueError("Version cannot be empty.")
    tag = value if value.startswith("v") else f"v{value}"
    if not STABLE_TAG.fullmatch(tag):
        raise ValueError(f"Version must look like v1.2.3, got {value!r}.")
    return tag


def parse_stable_semver(tag: str) -> tuple[int, int, int] | None:
    match = re.fullmatch(r"v(\d+)\.(\d+)\.(\d+)", tag)
    if not match:
        return None
    return int(match.group(1)), int(match.group(2)), int(match.group(3))


def next_patch_tag(tag: str) -> str:
    parsed = parse_stable_semver(tag)
    if parsed is None:
        return tag
    major, minor, patch = parsed
    return f"v{major}.{minor}.{patch + 1}"


def latest_readme_tag(readme: str) -> str:
    match = re.search(r"(?m)^> Latest release: \*\*(v[^*]+)\*\*$", readme)
    if not match:
        raise ValueError("README missing latest release status line.")
    return match.group(1)


def fetch_public_appstore_version(app_id: str, country: str, timeout: float) -> str:
    url = f"https://itunes.apple.com/lookup?id={app_id}&country={country}"
    request = urllib.request.Request(url, headers={"User-Agent": "NeonVisionReleaseSync/1.0"})
    try:
        with urllib.request.urlopen(request, timeout=timeout) as response:
            payload = json.load(response)
    except urllib.error.URLError as exc:
        raise RuntimeError(f"Could not fetch App Store lookup metadata: {exc}") from exc

    results = payload.get("results") or []
    if not results:
        raise RuntimeError(f"App Store lookup returned no result for app id {app_id}.")
    version = str(results[0].get("version") or "").strip()
    if not version:
        raise RuntimeError("App Store lookup result did not include a version.")
    return normalize_tag(version)


def replace_required(pattern: str, replacement: str, text: str, label: str) -> str:
    updated, count = re.subn(pattern, replacement, text, count=1, flags=re.M)
    if count != 1:
        raise ValueError(f"README replacement failed for {label}.")
    return updated


def replace_if_present(pattern: str, replacement: str, text: str, label: str) -> str:
    updated, count = re.subn(pattern, replacement, text, flags=re.M)
    if count > 1:
        raise ValueError(f"README replacement matched multiple {label} rows.")
    return updated


def readme_last_updated_date(readme: str, latest_tag: str, today: str) -> str:
    """Never move the README date backwards for the same release.

    Scheduled runs use UTC, while release preparation records the release's
    local date, so a same-night UTC run can otherwise be a day earlier.
    """
    match = re.search(
        r"(?m)^> Last updated \(README\): \*\*(\d{4}-\d{2}-\d{2})\*\* for (?:release line|latest release) \*\*([^*]+)\*\*$",
        readme,
    )
    if match and match.group(2) == latest_tag:
        return max(today, match.group(1))
    return today


def sync_readme_versions(readme: str, latest_tag: str, public_store_tag: str, today: str,
                         *, mac_store_tag: str | None = None, vision_store_tag: str | None = None) -> str:
    next_tag = next_patch_tag(latest_tag)
    if latest_readme_tag(readme) == latest_tag and (published_version := parse_stable_semver(latest_tag)):
        target = re.search(r"(?m)^> Next release target: \*\*(v\d+\.\d+\.\d+)\*\*$", readme)
        if target and (planned_version := parse_stable_semver(target[1])) and planned_version > published_version:
            next_tag = target[1]
    store_is_current = public_store_tag == latest_tag

    availability_note = (
        "The iOS/iPadOS App Store listing is currently aligned with the direct GitHub release."
        if store_is_current
        else (
            "The direct GitHub release is currently ahead of the iOS/iPadOS App Store version. "
            "The App Store version may temporarily lag while updates are in Apple review."
        )
    )

    readme = replace_required(
        r"^> Direct GitHub release: \*\*[^*]+\*\*(?: / .*)?$",
        f"> Direct GitHub release: **{latest_tag}** / App Store and TestFlight availability varies by platform and review status",
        readme,
        "top release status",
    )
    readme = replace_required(
        r"^> Next release target: \*\*[^*]+\*\*$",
        f"> Next release target: **{next_tag}**",
        readme,
        "next release target",
    )
    readme = replace_required(
        r"^> Last updated \(README\): \*\*\d{4}-\d{2}-\d{2}\*\* for latest release \*\*[^*]+\*\*$",
        f"> Last updated (README): **{readme_last_updated_date(readme, latest_tag, today)}** for latest release **{latest_tag}**",
        readme,
        "last updated status",
    )
    readme = replace_required(
        r"^(?:The direct GitHub release and public App Store listing are currently aligned\.|The iOS/iPadOS App Store listing is currently aligned with the direct GitHub release\.(?: The macOS App Store update is currently in Apple review\.)?|The direct GitHub release is currently ahead of the iOS/iPadOS App Store version\. The App Store version may temporarily lag while updates are in Apple review\.)$",
        availability_note,
        readme,
        "download availability note",
    )
    readme = replace_required(
        r"^(\| \*\*Stable\*\* \| macOS \| [^|]+ \| \[GitHub Releases\]\(https://github\.com/h3pdesign/Neon-Vision-Editor/releases\) \| )\*\*[^*]+\*\*( \| ).*$",
        rf"\1**{latest_tag}**\2Current direct download |",
        readme,
        "GitHub release table row",
    )
    readme = replace_required(
        r"^(\| \*\*Store\*\* \| iOS / iPadOS \| [^|]+ \| \[Neon Vision Editor on the App Store\]\(https://apps\.apple\.com/de/app/neon-vision-editor/id6758950965\) \| )\*\*[^*]+\*\*( \| ).*$",
        rf"\1**{public_store_tag}**\2Current public App Store listing |",
        readme,
        "iOS App Store table row",
    )
    for row, tag in (("Store status", mac_store_tag), ("Store", vision_store_tag)):
        if tag is None:
            continue
        platform = "macOS" if row == "Store status" else "visionOS"
        readme = replace_required(
            rf"^(\| \*\*{row}\*\* \| {platform} \| [^|]+ \| [^|]+ \| )[^|]+( \| .*)$",
            rf"\1**{tag}**\2",
            readme,
            f"{platform} App Store table row",
        )
    return readme


def sync_website_app_store_version(website: str, public_store_tag: str,
                                   *, mac_store_tag: str | None = None, vision_store_tag: str | None = None) -> str:
    for platform, tag in (("iOS / iPadOS", public_store_tag), ("macOS", mac_store_tag),
                          ("visionOS", vision_store_tag)):
        if tag is None:
            continue
        # Validate and escape at the HTML sink too, whatever the caller passed.
        safe_tag = html.escape(normalize_tag(tag))
        website = replace_required(
            rf"^(\s*<span(?: [^>]*)?>{re.escape(platform)} · )v\d+\.\d+\.\d+[^<]*(</span>)$",
            lambda match, safe_tag=safe_tag: f"{match.group(1)}{safe_tag}{match.group(2)}",
            website,
            f"website {platform} App Store version",
        )
    return website


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Sync README App Store and release version lines.")
    parser.add_argument("--tag", help="Latest GitHub release tag. Defaults to README latest release.")
    parser.add_argument("--store-version", help="Override public App Store version instead of fetching.")
    parser.add_argument("--mac-store-version", help="Verified public macOS App Store version.")
    parser.add_argument("--vision-store-version", help="Verified public visionOS App Store version.")
    parser.add_argument("--country", default=APP_STORE_COUNTRY, help="App Store lookup country code.")
    parser.add_argument("--app-id", default=APP_STORE_ID, help="App Store numeric app id.")
    parser.add_argument("--timeout", type=float, default=20.0, help="App Store lookup timeout in seconds.")
    parser.add_argument("--check", action="store_true", help="Verify README is already synced.")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    original = read_text(README)
    latest_tag = normalize_tag(args.tag) if args.tag else latest_readme_tag(original)
    public_store_tag = normalize_tag(args.store_version) if args.store_version else fetch_public_appstore_version(
        args.app_id,
        args.country,
        args.timeout,
    )
    today = dt.date.today().isoformat()
    platform_versions = {
        "mac_store_tag": normalize_tag(args.mac_store_version) if args.mac_store_version else None,
        "vision_store_tag": normalize_tag(args.vision_store_version) if args.vision_store_version else None,
    }
    updated = sync_readme_versions(original, latest_tag, public_store_tag, today, **platform_versions)
    changes = {README: updated} if updated != original else {}
    for path in WEBSITES:
        original_website = read_text(path)
        updated_website = sync_website_app_store_version(original_website, public_store_tag, **platform_versions)
        if updated_website != original_website:
            changes[path] = updated_website

    if args.check:
        if changes:
            print(
                f"README or website App Store versions are not synced (release={latest_tag}, public_store={public_store_tag}).",
                file=sys.stderr,
            )
            return 1
        print(f"README and website App Store versions are synced (release={latest_tag}, public_store={public_store_tag}).")
        return 0

    if changes:
        for path, content in changes.items():
            write_text(path, content)
        print(f"Updated README and website App Store versions (release={latest_tag}, public_store={public_store_tag}).")
    else:
        print(f"README and website App Store versions already current (release={latest_tag}, public_store={public_store_tag}).")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"error: {exc}", file=sys.stderr)
        raise SystemExit(1)
