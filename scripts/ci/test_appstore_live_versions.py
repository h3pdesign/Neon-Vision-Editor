#!/usr/bin/env python3
"""appstore_live_versions.py picks the live version per platform."""
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
import appstore_live_versions as live  # noqa: E402


def version(platform, number, state):
    return {"attributes": {"platform": platform, "versionString": number, "appVersionState": state}}


class LiveVersionTests(unittest.TestCase):
    def test_picks_highest_live_version_per_platform(self):
        result = live.live_versions([
            version("IOS", "2.5.0", "REPLACED_WITH_NEW_VERSION"),
            version("IOS", "2.5.1", "READY_FOR_DISTRIBUTION"),
            version("MAC_OS", "2.4.2", "READY_FOR_DISTRIBUTION"),
            version("MAC_OS", "2.5.1", "WAITING_FOR_REVIEW"),
            version("VISION_OS", "2.5.1", "READY_FOR_DISTRIBUTION"),
            version("VISION_OS", "2.10.0", "PREPARE_FOR_SUBMISSION"),
        ])
        self.assertEqual(result, {"IOS": "2.5.1", "MAC_OS": "2.4.2", "VISION_OS": "2.5.1"})

    def test_accepts_legacy_state_and_compares_numerically(self):
        result = live.live_versions([
            {"attributes": {"platform": "IOS", "versionString": "2.9.0", "appStoreState": "READY_FOR_SALE"}},
            {"attributes": {"platform": "IOS", "versionString": "2.10.0", "appStoreState": "READY_FOR_SALE"}},
            version("TV_OS", "1.0.0", "READY_FOR_DISTRIBUTION"),
        ])
        self.assertEqual(result, {"IOS": "2.10.0"})

    def test_sync_arguments(self):
        self.assertEqual(
            live.sync_arguments({"IOS": "2.5.1", "MAC_OS": "2.4.2"}),
            ["--store-version", "2.5.1", "--mac-store-version", "2.4.2"],
        )


if __name__ == "__main__":
    unittest.main()
