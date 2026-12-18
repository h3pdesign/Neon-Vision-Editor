#!/usr/bin/env python3
"""Read the live App Store version per platform from App Store Connect (read-only).

The public iTunes lookup only reports the iOS version of this universal app, so the
README "Store status" rows for macOS and visionOS needed hand-checked versions. This
helper asks the App Store Connect API instead and prints the matching arguments for
scripts/sync_readme_appstore_versions.py, or runs it with --apply. The Sync README
App Store Versions workflow runs it daily when the ASC_* repository secrets are set.

Credentials are the same team API key as scripts/cloud_build_number.py:
ASC_KEY_ID, ASC_ISSUER_ID and ASC_PRIVATE_KEY_PATH (or the local nve.asc.* Git
settings). Only GET requests for this app's App Store versions are signed.
"""
from __future__ import annotations

import argparse
import json
import pathlib
import re
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from cloud_build_number import ORIGIN, NoRedirect, TeamKeyToken, local_setting  # noqa: E402

APP_ID = "6758950965"
LIVE_STATES = {"READY_FOR_DISTRIBUTION", "READY_FOR_SALE"}
PLATFORMS = {"IOS": "store-version", "MAC_OS": "mac-store-version", "VISION_OS": "vision-store-version"}
SYNC_SCRIPT = pathlib.Path(__file__).resolve().parent / "sync_readme_appstore_versions.py"


def semver(value: str) -> tuple[int, ...] | None:
    match = re.fullmatch(r"(\d+)\.(\d+)(?:\.(\d+))?", value or "")
    return tuple(int(part or 0) for part in match.groups()) if match else None


def live_versions(versions: list[dict]) -> dict[str, str]:
    """Highest version per platform that is live on the App Store."""
    best: dict[str, tuple[tuple[int, ...], str]] = {}
    for item in versions:
        attributes = item.get("attributes") or {}
        platform = attributes.get("platform")
        version = str(attributes.get("versionString") or "")
        state = attributes.get("appVersionState") or attributes.get("appStoreState")
        parsed = semver(version)
        if platform not in PLATFORMS or state not in LIVE_STATES or parsed is None:
            continue
        if platform not in best or parsed > best[platform][0]:
            best[platform] = (parsed, version)
    return {platform: version for platform, (_, version) in best.items()}


def fetch_versions(app_id: str, token: TeamKeyToken, timeout: float) -> list[dict]:
    query = urllib.parse.urlencode({
        "limit": "50",
        "fields[appStoreVersions]": "platform,versionString,appVersionState,appStoreState",
    })
    url = f"{ORIGIN}/v1/apps/{app_id}/appStoreVersions?{query}"
    opener = urllib.request.build_opener(NoRedirect())
    items: list[dict] = []
    while url:
        request = urllib.request.Request(url, headers={"Authorization": "Bearer " + token(url)})
        try:
            with opener.open(request, timeout=timeout) as response:
                payload = json.load(response)
        except urllib.error.HTTPError as exc:
            raise RuntimeError(f"App Store Connect returned HTTP {exc.code}.") from None
        except urllib.error.URLError as exc:
            raise RuntimeError(f"Could not reach App Store Connect: {exc.reason}") from None
        items.extend(payload.get("data") or [])
        url = (payload.get("links") or {}).get("next")
        if url and not url.startswith(ORIGIN + "/v1/apps/"):
            raise RuntimeError("Unexpected pagination link from App Store Connect.")
    return items


def sync_arguments(live: dict[str, str]) -> list[str]:
    args: list[str] = []
    for platform, option in PLATFORMS.items():
        if platform in live:
            args += [f"--{option}", live[platform]]
    return args


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--app-id", default=APP_ID)
    parser.add_argument("--timeout", type=float, default=20.0)
    parser.add_argument("--tag", help="Latest GitHub release tag, passed on to the sync script.")
    parser.add_argument("--apply", action="store_true",
                        help="Run sync_readme_appstore_versions.py with the live versions.")
    args = parser.parse_args()
    if not re.fullmatch(r"\d+", args.app_id):
        raise ValueError("--app-id must be the numeric App Store Connect app id.")

    import os

    def setting(env_name: str, config_name: str) -> str:
        return os.environ[env_name] if env_name in os.environ else local_setting(config_name)

    token = TeamKeyToken(setting("ASC_KEY_ID", "keyId"), setting("ASC_ISSUER_ID", "issuerId"),
                         setting("ASC_PRIVATE_KEY_PATH", "privateKeyPath"),
                         allowed_paths=rf"/v1/apps/{args.app_id}/appStoreVersions")
    live = live_versions(fetch_versions(args.app_id, token, args.timeout))
    if "IOS" not in live:
        raise RuntimeError("No live iOS version found; refusing to sync.")
    print(json.dumps(live, indent=2, sort_keys=True))
    command = [sys.executable, str(SYNC_SCRIPT), *(["--tag", args.tag] if args.tag else []), *sync_arguments(live)]
    if not args.apply:
        print("Run to update README and site: " + " ".join(command[1:]))
        return 0
    return subprocess.run(command, check=False).returncode


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (RuntimeError, ValueError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        raise SystemExit(1)
