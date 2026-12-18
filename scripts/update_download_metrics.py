#!/usr/bin/env python3
"""Refresh README download badges/text and regenerate the release trend SVG.

Usage:
  scripts/update_download_metrics.py
  scripts/update_download_metrics.py --check
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import math
import os
import pathlib
import re
import subprocess
import sys
import urllib.request
import urllib.parse
from dataclasses import dataclass


ROOT = pathlib.Path(__file__).resolve().parents[1]
README = ROOT / "README.md"
SVG_DARK_PATH = ROOT / "docs" / "images" / "release-download-trend-dark.svg"
SVG_LIGHT_PATH = ROOT / "docs" / "images" / "release-download-trend-light.svg"
SVG_PATH = ROOT / "docs" / "images" / "release-download-trend.svg"  # Backward-compatible copy (dark).
OWNER = "h3pdesign"
REPO = "Neon-Vision-Editor"
API_URL = f"https://api.github.com/repos/{OWNER}/{REPO}/releases?per_page=100"
CLONES_API_URL = f"https://api.github.com/repos/{OWNER}/{REPO}/traffic/clones"
VIEWS_API_URL = f"https://api.github.com/repos/{OWNER}/{REPO}/traffic/views"
CLONES_WINDOW_DAYS = 14
TREND_MIN_PAST_RELEASE_DOWNLOADS = 50
TREND_MIN_LATEST_RELEASE_DOWNLOADS = 20
TREND_RELEASE_GROUPS: tuple[tuple[str, tuple[str, ...]], ...] = ()
DOWNLOAD_BASELINE_PATTERN = re.compile(r"<!--\s*nve-download-baseline:\s*(\d+)\s*-->")


@dataclass(frozen=True)
class ReleasePoint:
    tag: str
    downloads: int
    published_at: dt.datetime


@dataclass(frozen=True)
class ClonePoint:
    timestamp: dt.datetime
    count: int


@dataclass(frozen=True)
class ViewPoint:
    timestamp: dt.datetime
    count: int


def github_api_get(url: str) -> object:
    base_headers = {
        "Accept": "application/vnd.github+json",
        "User-Agent": "neon-vision-editor-metrics-updater",
    }
    gh_token = os.environ.get("GH_TOKEN")
    github_token = os.environ.get("GITHUB_TOKEN")
    token_candidates: list[str | None] = []
    if gh_token:
        token_candidates.append(gh_token)
    if github_token and github_token != gh_token:
        token_candidates.append(github_token)
    if not token_candidates:
        token_candidates.append(None)

    last_error: Exception | None = None
    for token in token_candidates:
        headers = dict(base_headers)
        if token:
            headers["Authorization"] = f"Bearer {token}"
        req = urllib.request.Request(url, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=20) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except Exception as exc:
            last_error = exc

    try:
        parsed = urllib.parse.urlparse(url)
        if parsed.netloc == "api.github.com":
            api_path = parsed.path.lstrip("/")
            if parsed.query:
                api_path = f"{api_path}?{parsed.query}"
            out = subprocess.run(
                ["gh", "api", api_path],
                check=True,
                capture_output=True,
                text=True,
                timeout=20,
            )
            return json.loads(out.stdout)
    except Exception as exc:
        last_error = exc

    if last_error is not None:
        raise last_error
    raise RuntimeError("GitHub API request failed without an error.")


def fetch_releases() -> list[ReleasePoint]:
    payload = github_api_get(API_URL)
    if not isinstance(payload, list):
        raise RuntimeError("Unexpected GitHub releases payload.")

    points: list[ReleasePoint] = []
    for release in payload:
        if release.get("draft"):
            continue
        tag = str(release.get("tag_name", "")).strip()
        published_raw = release.get("published_at")
        if not tag or not published_raw:
            continue
        try:
            published = dt.datetime.fromisoformat(published_raw.replace("Z", "+00:00"))
        except ValueError:
            continue
        assets = release.get("assets", [])
        downloads = 0
        for asset in assets:
            value = asset.get("download_count", 0)
            if isinstance(value, int):
                downloads += value
        body = release.get("body", "")
        if isinstance(body, str):
            match = DOWNLOAD_BASELINE_PATTERN.search(body)
            if match:
                downloads += int(match.group(1))
        points.append(ReleasePoint(tag=tag, downloads=downloads, published_at=published))

    if not points:
        raise RuntimeError("No stable releases found from GitHub API.")
    return points


def grouped_release_points_for_trend(points: list[ReleasePoint]) -> list[ReleasePoint]:
    latest_published_at = max(point.published_at for point in points)
    past_points = [point for point in points if point.published_at < latest_published_at]
    latest_points = [point for point in points if point.published_at == latest_published_at]
    grouped_by_tag: dict[str, ReleasePoint] = {}
    consumed: set[str] = set()

    for label, tags in TREND_RELEASE_GROUPS:
        group_members = [point for point in past_points if point.tag in tags]
        if not group_members:
            continue
        grouped_by_tag[label] = ReleasePoint(
            tag=label,
            downloads=sum(point.downloads for point in group_members),
            published_at=max(point.published_at for point in group_members),
        )
        consumed.update(tags)

    for point in past_points:
        if point.tag not in consumed:
            grouped_by_tag[point.tag] = point

    trend_points = [
        point
        for point in grouped_by_tag.values()
        if point.downloads >= TREND_MIN_PAST_RELEASE_DOWNLOADS
    ]
    trend_points.extend(
        point for point in latest_points if point.downloads >= TREND_MIN_LATEST_RELEASE_DOWNLOADS
    )
    return sorted(trend_points, key=lambda r: r.published_at, reverse=True)


def fetch_clone_traffic() -> tuple[list[ClonePoint], int | None, dt.datetime | None]:
    try:
        payload = github_api_get(CLONES_API_URL)
    except Exception:
        payload = None
    if payload is None:
        # Local fallback: reuse authenticated gh CLI when direct API auth is unavailable.
        try:
            out = subprocess.run(
                ["gh", "api", f"repos/{OWNER}/{REPO}/traffic/clones"],
                check=True,
                capture_output=True,
                text=True,
                timeout=20,
            )
            payload = json.loads(out.stdout)
        except Exception:
            return [], None, None
    if not isinstance(payload, dict):
        return [], None, None

    raw_points = payload.get("clones", [])
    if not isinstance(raw_points, list):
        raw_points = []

    points: list[ClonePoint] = []
    for point in raw_points:
        if not isinstance(point, dict):
            continue
        ts_raw = point.get("timestamp")
        count = point.get("count", 0)
        if not isinstance(ts_raw, str) or not isinstance(count, int):
            continue
        try:
            ts = dt.datetime.fromisoformat(ts_raw.replace("Z", "+00:00"))
        except ValueError:
            continue
        points.append(ClonePoint(timestamp=ts, count=count))

    points.sort(key=lambda p: p.timestamp)
    unique_total = payload.get("uniques")
    total_count = payload.get("count")
    latest_timestamp = points[-1].timestamp if points else None
    if isinstance(unique_total, int):
        return points, unique_total, latest_timestamp
    if isinstance(total_count, int):
        return points, total_count, latest_timestamp
    return points, None, latest_timestamp


def fetch_view_traffic() -> tuple[list[ViewPoint], int | None, dt.datetime | None]:
    try:
        payload = github_api_get(VIEWS_API_URL)
    except Exception:
        payload = None
    if payload is None:
        # Local fallback: reuse authenticated gh CLI when direct API auth is unavailable.
        try:
            out = subprocess.run(
                ["gh", "api", f"repos/{OWNER}/{REPO}/traffic/views"],
                check=True,
                capture_output=True,
                text=True,
                timeout=20,
            )
            payload = json.loads(out.stdout)
        except Exception:
            return [], None, None
    if not isinstance(payload, dict):
        return [], None, None

    raw_points = payload.get("views", [])
    if not isinstance(raw_points, list):
        raw_points = []

    points: list[ViewPoint] = []
    for point in raw_points:
        if not isinstance(point, dict):
            continue
        ts_raw = point.get("timestamp")
        count = point.get("count", 0)
        if not isinstance(ts_raw, str) or not isinstance(count, int):
            continue
        try:
            ts = dt.datetime.fromisoformat(ts_raw.replace("Z", "+00:00"))
        except ValueError:
            continue
        points.append(ViewPoint(timestamp=ts, count=count))

    points.sort(key=lambda p: p.timestamp)
    unique_total = payload.get("uniques")
    total_count = payload.get("count")
    latest_timestamp = points[-1].timestamp if points else None
    if isinstance(unique_total, int):
        return points, unique_total, latest_timestamp
    if isinstance(total_count, int):
        return points, total_count, latest_timestamp
    return points, None, latest_timestamp


def y_top(max_value: int, ticks: int = 4) -> int:
    if max_value <= 0:
        return ticks
    rough = max_value / ticks
    magnitude = 10 ** max(0, int(math.log10(max(1, rough))))
    step = max(1, int(math.ceil(rough / magnitude) * magnitude))
    return step * ticks


def chart_theme(theme: str) -> dict[str, str]:
    if theme == "light":
        return {
            "bg_start": "#F8FAFC",
            "bg_end": "#ECFEFF",
            "line_start": "#0284C7",
            "line_mid": "#0EA5E9",
            "line_end": "#16A34A",
            "clone_start": "#7C3AED",
            "clone_end": "#A78BFA",
            "view_start": "#0284C7",
            "view_end": "#38BDF8",
            "frame_stroke": "#CBD5E1",
            "title_text": "#0F172A",
            "subtitle_text": "#475569",
            "grid_major": "#94A3B8",
            "grid_minor": "#CBD5E1",
            "axis_label": "#475569",
            "point_stroke": "#FFFFFF",
            "x_label": "#334155",
            "value_label": "#0F172A",
            "trend_label": "#334155",
            "panel_bg": "#FFFFFF",
            "panel_stroke": "#CBD5E1",
            "panel_title": "#0F172A",
            "clone_label": "#6D28D9",
            "track_bg": "#E2E8F0",
            "track_stroke": "#CBD5E1",
            "view_label": "#0369A1",
            "scale_line": "#94A3B8",
            "scale_label": "#475569",
            "panel_note": "#64748B",
        }
    if theme == "dark":
        return {
            "bg_start": "#061423",
            "bg_end": "#041C16",
            "line_start": "#00C2FF",
            "line_mid": "#00E2B8",
            "line_end": "#8CFF5A",
            "clone_start": "#7C3AED",
            "clone_end": "#C084FC",
            "view_start": "#0EA5E9",
            "view_end": "#7DD3FC",
            "frame_stroke": "#2A4762",
            "title_text": "#E6F3FF",
            "subtitle_text": "#9CC3E6",
            "grid_major": "#37566F",
            "grid_minor": "#2B4255",
            "axis_label": "#9CC3E6",
            "point_stroke": "#D7F7FF",
            "x_label": "#D7E8F8",
            "value_label": "#D7F7FF",
            "trend_label": "#D7F7FF",
            "panel_bg": "#0A1A2B",
            "panel_stroke": "#2A4762",
            "panel_title": "#E6F3FF",
            "clone_label": "#C4B5FD",
            "track_bg": "#15263A",
            "track_stroke": "#2B4255",
            "view_label": "#7DD3FC",
            "scale_line": "#436280",
            "scale_label": "#9CC3E6",
            "panel_note": "#9CC3E6",
        }
    raise ValueError(f"Unsupported chart theme: {theme}")


def generate_svg(
    points: list[ReleasePoint], clone_total: int, view_total: int, snapshot_date: str, theme: str = "dark"
) -> str:
    palette = chart_theme(theme)
    width = 1200
    height = 620
    left = 130
    right = 1070
    top = 120
    bottom = 320

    max_downloads = max(p.downloads for p in points)
    top_value = y_top(max_downloads, ticks=4)
    if top_value == 0:
        top_value = 4

    span_x = right - left
    span_y = bottom - top
    step_x = span_x / max(1, len(points) - 1)

    coords: list[tuple[float, float]] = []
    for idx, point in enumerate(points):
        x = left + (idx * step_x)
        y = bottom - (point.downloads / top_value) * span_y
        coords.append((x, y))

    grid_lines: list[str] = []
    y_labels: list[str] = []
    for i in range(5):
        value = int((top_value / 4) * i)
        y = bottom - (value / top_value) * span_y if top_value else bottom
        color = palette["grid_major"] if i in (0, 4) else palette["grid_minor"]
        grid_lines.append(
            f'  <line x1="{left}" y1="{y:.1f}" x2="{right}" y2="{y:.1f}" stroke="{color}" stroke-width="1"/>'
        )
        label_x = 58 if value >= 10 else 68
        y_labels.append(
            f'  <text x="{label_x}" y="{y + 6:.1f}" fill="{palette["axis_label"]}" font-size="14" '
            'font-family="SF Pro Text, -apple-system, BlinkMacSystemFont, Segoe UI, sans-serif">'
            f"{value}</text>"
        )

    point_nodes: list[str] = []
    x_labels: list[str] = []
    latest_point = points[-1]
    for idx, ((x, y), point) in enumerate(zip(coords, points)):
        is_latest = idx == len(points) - 1
        fill = palette["line_end"] if is_latest else palette["line_mid"]
        radius = 8 if is_latest else 5
        point_nodes.append(
            f'  <circle cx="{x:.1f}" cy="{y:.1f}" r="{radius}" fill="{fill}" stroke="{palette["point_stroke"]}" stroke-width="2"/>'
        )
        x_labels.append(
            f'  <text x="{x:.1f}" y="352" text-anchor="middle" fill="{palette["x_label"]}" font-size="13" '
            'font-family="SF Pro Text, -apple-system, BlinkMacSystemFont, Segoe UI, sans-serif">'
            f"{point.tag}</text>"
        )

    polyline_points = " ".join(f"{x:.1f},{y:.1f}" for x, y in coords)
    area_path = "M " + " L ".join(f"{x:.1f} {y:.1f}" for x, y in coords) + f" L {right} {bottom} L {left} {bottom} Z"

    clone_panel: list[str] = [
        f'  <text x="70" y="414" fill="{palette["panel_title"]}" font-size="18" font-family="SF Pro Text, -apple-system, BlinkMacSystemFont, Segoe UI, sans-serif" font-weight="700">Repository traffic · last {CLONES_WINDOW_DAYS} days</text>',
    ]
    panel_left = 70
    card_width = 505
    card_gap = 20
    card_top = 432
    card_bottom = 556
    clone_card_x = panel_left
    view_card_x = panel_left + card_width + card_gap
    track_width = 425
    traffic_scale_max = max(100, y_top(max(1, clone_total, view_total), ticks=4))
    clone_fill_ratio = min(1.0, clone_total / traffic_scale_max)
    clone_fill_width = max(8.0, track_width * clone_fill_ratio)
    view_fill_ratio = min(1.0, view_total / traffic_scale_max)
    view_fill_width = max(8.0, track_width * view_fill_ratio)
    clone_panel.extend(
        [
            f'  <rect x="{clone_card_x}" y="{card_top}" width="{card_width}" height="{card_bottom - card_top}" rx="14" fill="{palette["panel_bg"]}" stroke="{palette["panel_stroke"]}" stroke-width="1"/>',
            f'  <text x="{clone_card_x + 24}" y="{card_top + 30}" fill="{palette["clone_label"]}" font-size="14" font-family="SF Pro Text, -apple-system, BlinkMacSystemFont, Segoe UI, sans-serif" font-weight="700">UNIQUE CLONERS</text>',
            f'  <text x="{clone_card_x + 24}" y="{card_top + 76}" fill="{palette["panel_title"]}" font-size="38" font-family="SF Pro Display, -apple-system, BlinkMacSystemFont, Segoe UI, sans-serif" font-weight="700">{clone_total}</text>',
            f'  <text x="{clone_card_x + 120}" y="{card_top + 76}" fill="{palette["panel_note"]}" font-size="14" font-family="SF Pro Text, -apple-system, BlinkMacSystemFont, Segoe UI, sans-serif">events</text>',
            f'  <rect x="{clone_card_x + 24}" y="{card_top + 94}" width="{track_width}" height="10" rx="5" fill="{palette["track_bg"]}"/>',
            f'  <rect x="{clone_card_x + 24}" y="{card_top + 94}" width="{clone_fill_width:.1f}" height="10" rx="5" fill="url(#cloneFill)"/>',
            f'  <rect x="{view_card_x}" y="{card_top}" width="{card_width}" height="{card_bottom - card_top}" rx="14" fill="{palette["panel_bg"]}" stroke="{palette["panel_stroke"]}" stroke-width="1"/>',
            f'  <text x="{view_card_x + 24}" y="{card_top + 30}" fill="{palette["view_label"]}" font-size="14" font-family="SF Pro Text, -apple-system, BlinkMacSystemFont, Segoe UI, sans-serif" font-weight="700">UNIQUE VISITORS</text>',
            f'  <text x="{view_card_x + 24}" y="{card_top + 76}" fill="{palette["panel_title"]}" font-size="38" font-family="SF Pro Display, -apple-system, BlinkMacSystemFont, Segoe UI, sans-serif" font-weight="700">{view_total}</text>',
            f'  <text x="{view_card_x + 120}" y="{card_top + 76}" fill="{palette["panel_note"]}" font-size="14" font-family="SF Pro Text, -apple-system, BlinkMacSystemFont, Segoe UI, sans-serif">events</text>',
            f'  <rect x="{view_card_x + 24}" y="{card_top + 94}" width="{track_width}" height="10" rx="5" fill="{palette["track_bg"]}"/>',
            f'  <rect x="{view_card_x + 24}" y="{card_top + 94}" width="{view_fill_width:.1f}" height="10" rx="5" fill="url(#viewFill)"/>',
            f'  <text x="{panel_left}" y="{card_bottom + 26}" fill="{palette["panel_note"]}" font-size="13" font-family="SF Pro Text, -apple-system, BlinkMacSystemFont, Segoe UI, sans-serif">Shared scale: 0–{traffic_scale_max} events</text>',
        ]
    )

    return f"""<svg width="{width}" height="{height}" viewBox="0 0 {width} {height}" fill="none" xmlns="http://www.w3.org/2000/svg" role="img" aria-labelledby="title desc">
  <title id="title">GitHub Release Downloads and Traffic Trend</title>
  <desc id="desc">Line chart of release downloads with 14-day traffic bars for clones and views.</desc>
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="{width}" y2="{height}" gradientUnits="userSpaceOnUse">
      <stop stop-color="{palette["bg_start"]}"/>
      <stop offset="1" stop-color="{palette["bg_end"]}"/>
    </linearGradient>
    <linearGradient id="line" x1="{left}" y1="86" x2="{right}" y2="340" gradientUnits="userSpaceOnUse">
      <stop stop-color="{palette["line_start"]}"/>
      <stop offset="0.55" stop-color="{palette["line_mid"]}"/>
      <stop offset="1" stop-color="{palette["line_end"]}"/>
    </linearGradient>
    <linearGradient id="area" x1="0" y1="{top}" x2="0" y2="{bottom}" gradientUnits="userSpaceOnUse">
      <stop stop-color="{palette["line_mid"]}" stop-opacity="0.20"/>
      <stop offset="1" stop-color="{palette["line_mid"]}" stop-opacity="0"/>
    </linearGradient>
    <linearGradient id="cloneFill" x1="86" y1="450" x2="1110" y2="450" gradientUnits="userSpaceOnUse">
      <stop stop-color="{palette["clone_start"]}"/>
      <stop offset="1" stop-color="{palette["clone_end"]}"/>
    </linearGradient>
    <linearGradient id="viewFill" x1="86" y1="482" x2="1110" y2="482" gradientUnits="userSpaceOnUse">
      <stop stop-color="{palette["view_start"]}"/>
      <stop offset="1" stop-color="{palette["view_end"]}"/>
    </linearGradient>
    <filter id="glow" x="-50%" y="-50%" width="200%" height="200%">
      <feGaussianBlur stdDeviation="4" result="blur"/>
      <feMerge>
        <feMergeNode in="blur"/>
        <feMergeNode in="SourceGraphic"/>
      </feMerge>
    </filter>
  </defs>

  <rect width="{width}" height="{height}" rx="18" fill="url(#bg)"/>
  <rect x="24" y="24" width="1152" height="572" rx="14" stroke="{palette["frame_stroke"]}" stroke-width="1.5"/>

  <text x="70" y="68" fill="{palette["title_text"]}" font-size="30" font-family="SF Pro Display, -apple-system, BlinkMacSystemFont, Segoe UI, sans-serif" font-weight="700">Release downloads</text>
  <text x="70" y="96" fill="{palette["subtitle_text"]}" font-size="16" font-family="SF Pro Text, -apple-system, BlinkMacSystemFont, Segoe UI, sans-serif">Prior releases: 50+ downloads · latest release: 20+ · updated SNAPSHOT_DATE</text>
  <rect x="862" y="46" width="268" height="58" rx="14" fill="{palette["panel_bg"]}" stroke="{palette["panel_stroke"]}" stroke-width="1"/>
  <text x="884" y="70" fill="{palette["subtitle_text"]}" font-size="12" font-family="SF Pro Text, -apple-system, BlinkMacSystemFont, Segoe UI, sans-serif" font-weight="700">LATEST DISPLAYED RELEASE</text>
  <text x="884" y="92" fill="{palette["title_text"]}" font-size="17" font-family="SF Pro Text, -apple-system, BlinkMacSystemFont, Segoe UI, sans-serif" font-weight="700">{latest_point.tag} · {latest_point.downloads} downloads</text>

GRID_LINES
Y_LABELS

  <path d="AREA_PATH" fill="url(#area)"/>

  <polyline
    points="POLYLINE_POINTS"
    fill="none"
    stroke="url(#line)"
    stroke-width="5"
    stroke-linecap="round"
    stroke-linejoin="round"
    filter="url(#glow)"
  />

POINT_NODES
X_LABELS
CLONE_PANEL
</svg>
""".replace("SNAPSHOT_DATE", snapshot_date).replace(
        "GRID_LINES", "\n".join(grid_lines)
    ).replace(
        "Y_LABELS", "\n".join(y_labels)
    ).replace(
        "POLYLINE_POINTS", polyline_points
    ).replace(
        "POINT_NODES", "\n".join(point_nodes)
    ).replace(
        "X_LABELS", "\n".join(x_labels)
    ).replace(
        "AREA_PATH", area_path
    ).replace(
        "CLONE_PANEL", "\n".join(clone_panel)
    )


def parse_existing_clone_total(content: str) -> int | None:
    match = re.search(r"Git clones \(last \d+ days\): <strong>(\d+)</strong>\.", content)
    if not match:
        return None
    try:
        return int(match.group(1))
    except ValueError:
        return None


def parse_existing_view_total(content: str) -> int | None:
    match = re.search(r"GitHub views \(last \d+ days\): <strong>(\d+)</strong>\.", content)
    if not match:
        return None
    try:
        return int(match.group(1))
    except ValueError:
        return None


def shields_badge(label: str, message: str, color: str, style: str = "for-the-badge") -> str:
    query = urllib.parse.urlencode(
        {
            "label": label,
            "message": message,
            "color": color,
            "style": style,
        }
    )
    return f"https://img.shields.io/static/v1?{query}"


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


def update_readme(
    content: str,
    latest_tag: str,
    total_downloads: int,
    clone_total: int,
    clone_snapshot_utc: str,
    view_total: int,
    view_snapshot_utc: str,
    today: str,
) -> str:
    all_downloads_badge_line = (
        f'  <img alt="All Downloads" src="{shields_badge("All Downloads", str(total_downloads), "0A84FF")}">'
    )
    content = re.sub(
        r'(?m)^  <img alt="All Downloads" src="https://img\.shields\.io/(?:github/downloads/h3pdesign/Neon-Vision-Editor/total\?style=for-the-badge&label=All%20Downloads&color=0A84FF|static/v1\?label=All\+Downloads&message=\d+&color=0A84FF&style=for-the-badge)">$',
        all_downloads_badge_line,
        content,
    )
    content = re.sub(
        r'(?m)^  <img alt="(?:v[^"]+ Downloads|Latest Release Downloads)" src="https://img\.shields\.io/(?:github/downloads/h3pdesign/Neon-Vision-Editor/(?:v[^/]+|latest)/total\?style=for-the-badge&label=[^"&]+&color=22C55E|static/v1\?label=v[^&]+&message=\d+&color=22C55E&style=for-the-badge)">\n?',
        "",
        content,
    )
    content = re.sub(
        r'(?m)^<p align="center">Git clones \(last \d+ days\): <strong>\d+</strong>\.</p>\s*$',
        "",
        content,
    )
    content = re.sub(
        r'(?m)^<p align="center">GitHub views \(last \d+ days\): <strong>\d+</strong>\.</p>\s*$',
        "",
        content,
    )
    content = re.sub(
        r'(?m)^<p align="center">Clone data snapshot \(UTC\): <strong>[^<]+</strong>\.</p>\s*$',
        "",
        content,
    )
    content = re.sub(
        r'(?m)^<p align="center">View data snapshot \(UTC\): <strong>[^<]+</strong>\.</p>\s*$',
        "",
        content,
    )
    content = re.sub(
        r'(?m)^<p align="center">Snapshot total downloads: <strong>\d+</strong> across releases\.</p>\s*$',
        "",
        content,
    )
    content = re.sub(
        r'(?m)^<p align="center"><strong>Release Download Trend</strong></p>$',
        '<p align="center"><strong>Release Download + Traffic Trend</strong></p>',
        content,
    )
    content = re.sub(
        r'(?m)^<p align="center"><strong>Release Download \+ Clone Trend</strong></p>$',
        '<p align="center"><strong>Release Download + Traffic Trend</strong></p>',
        content,
    )
    content = re.sub(
        r'(?m)^<p align="center"><em>Styled line chart with highlighted points shows per-release totals and trend direction\.</em></p>$',
        '<p align="center"><em>Styled line chart shows per-release totals with 14-day traffic counters for clones and views.</em></p>',
        content,
    )
    content = re.sub(
        r'(?m)^<p align="center"><em>Styled line chart shows per-release totals plus a 14-day git clone sparkline\.</em></p>$',
        '<p align="center"><em>Styled line chart shows per-release totals with 14-day traffic counters for clones and views.</em></p>',
        content,
    )
    content = re.sub(
        r'(?m)^<p align="center"><em>Styled line chart shows per-release totals plus a 14-day git clone volume strip\.</em></p>$',
        '<p align="center"><em>Styled line chart shows per-release totals with 14-day traffic counters for clones and views.</em></p>',
        content,
    )
    content = re.sub(
        r'(?m)^<p align="center"><em>Styled line chart shows per-release totals plus a scaled 14-day git clone volume bar\.</em></p>$',
        '<p align="center"><em>Styled line chart shows per-release totals with 14-day traffic counters for clones and views.</em></p>',
        content,
    )
    trend_chart_block = (
        "<p align=\"center\">\n"
        "  <picture>\n"
        "    <source media=\"(prefers-color-scheme: dark)\" srcset=\"docs/images/release-download-trend-dark.svg\">\n"
        "    <source media=\"(prefers-color-scheme: light)\" srcset=\"docs/images/release-download-trend-light.svg\">\n"
        "    <img src=\"docs/images/release-download-trend-light.svg\" alt=\"GitHub release downloads trend chart\" width=\"96%\">\n"
        "  </picture>\n"
        "</p>"
    )
    content = re.sub(
        r'(?s)<p align="center">\s*(?:<picture>.*?</picture>|<img src="docs/images/release-download-trend(?:-(?:dark|light))?\.svg" alt="GitHub release downloads trend chart" width="(?:96|100)%">)\s*</p>',
        trend_chart_block,
        content,
        count=1,
    )
    content = re.sub(
        r'(?s)<p align="center">\s*<img alt="(?:Git clones|Unique cloners) \(14d\)".*?</p>\s*'
        r'<p align="center">\s*<img alt="Clone snapshot \(UTC\)".*?</p>\s*',
        "",
        content,
    )
    traffic_badges = (
        "<p align=\"center\">\n"
        f"  <img alt=\"Unique cloners (14d)\" src=\"{shields_badge('Unique cloners (14d)', str(clone_total), '7C3AED')}\">\n"
        f"  <img alt=\"Unique visitors (14d)\" src=\"{shields_badge('Unique visitors (14d)', str(view_total), '0EA5E9')}\">\n"
        "</p>\n"
        "<p align=\"center\">\n"
        f"  <img alt=\"Clone snapshot (UTC)\" src=\"{shields_badge('Clone snapshot (UTC)', clone_snapshot_utc, '334155', style='flat-square')}\">\n"
        f"  <img alt=\"View snapshot (UTC)\" src=\"{shields_badge('View snapshot (UTC)', view_snapshot_utc, '334155', style='flat-square')}\">\n"
        "</p>"
    )
    content = content.replace(
        '<p align="center"><em>Styled line chart shows per-release totals with 14-day traffic counters for clones and views.</em></p>',
        '<p align="center"><em>Styled line chart shows per-release totals with 14-day traffic counters for clones and views.</em></p>\n'
        + traffic_badges,
        1,
    )
    content = re.sub(
        r"(?m)^> Latest release: \*\*.*\*\*$",
        f"> Latest release: **{latest_tag}**",
        content,
    )
    content = re.sub(
        r"(?m)^- Latest release: \*\*.*\*\*$",
        f"- Latest release: **{latest_tag}**",
        content,
    )
    content = re.sub(
        r"(?m)^> Last updated \(README\): \*\*.*\*\* for (?:release line|latest release) \*\*.*\*\*$",
        f"> Last updated (README): **{readme_last_updated_date(content, latest_tag, today)}** for latest release **{latest_tag}**",
        content,
    )
    # The cleanup above also removes the blank line after the old snapshot
    # badges, so the next heading would follow "</p>" directly and GitHub
    # would show it as literal "## ..." text. Keep exactly one blank line.
    content = re.sub(
        r'(<img alt="View snapshot \(UTC\)"[^\n]*\n</p>)\n*(?=\S)',
        r"\1\n\n",
        content,
        count=1,
    )
    content = re.sub(
        r"\n</p>\n+## Project Documentation",
        "\n</p>\n\n## Project Documentation",
        content,
    )
    content = re.sub(r"\n</p>\n{3,}## Project Docs", "\n</p>\n\n## Project Docs", content)
    return content


def total_downloads_for_scale(points: list[ReleasePoint]) -> int:
    return max(1, sum(point.downloads for point in points))


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Refresh README download metrics and chart.")
    parser.add_argument("--check", action="store_true", help="Fail if files are not up-to-date.")
    parser.add_argument(
        "--require-traffic-api",
        action="store_true",
        help="Fail if clone/view traffic API data cannot be fetched.",
    )
    parser.add_argument(
        "--require-clone-api",
        action="store_true",
        help=argparse.SUPPRESS,
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    require_traffic_api = args.require_traffic_api or args.require_clone_api
    update_timestamp_utc = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d")
    releases = fetch_releases()
    clone_points, clone_total_api, clone_latest_timestamp = fetch_clone_traffic()
    view_points, view_total_api, view_latest_timestamp = fetch_view_traffic()
    releases_desc = sorted(releases, key=lambda r: r.published_at, reverse=True)
    latest = releases_desc[0]
    total_downloads = sum(r.downloads for r in releases_desc)

    grouped_releases_desc = grouped_release_points_for_trend(releases_desc)
    trend_points = sorted(grouped_releases_desc[:8], key=lambda r: r.published_at)
    snapshot_date = dt.date.today().isoformat()

    readme_before = README.read_text(encoding="utf-8")
    existing_clone_total = parse_existing_clone_total(readme_before)
    existing_view_total = parse_existing_view_total(readme_before)
    if require_traffic_api and (clone_total_api is None or clone_latest_timestamp is None):
        print(
            "Clone traffic API unavailable. Refusing to reuse stale README clone metrics.",
            file=sys.stderr,
        )
        return 1
    if require_traffic_api and (view_total_api is None or view_latest_timestamp is None):
        print(
            "View traffic API unavailable. Refusing to reuse stale README view metrics.",
            file=sys.stderr,
        )
        return 1
    if clone_total_api is None:
        print(
            "Warning: clone traffic API unavailable; reusing existing README clone total.",
            file=sys.stderr,
        )
    clone_total = clone_total_api if clone_total_api is not None else (existing_clone_total or 0)
    clone_snapshot_utc = update_timestamp_utc
    if view_total_api is None:
        print(
            "Warning: view traffic API unavailable; reusing existing README view total.",
            file=sys.stderr,
        )
    view_total = view_total_api if view_total_api is not None else (existing_view_total or 0)
    view_snapshot_utc = update_timestamp_utc
    svg_dark = generate_svg(trend_points, clone_total, view_total, snapshot_date, theme="dark")
    svg_light = generate_svg(trend_points, clone_total, view_total, snapshot_date, theme="light")
    readme_after = update_readme(
        readme_before,
        latest_tag=latest.tag,
        total_downloads=total_downloads,
        clone_total=clone_total,
        clone_snapshot_utc=clone_snapshot_utc,
        view_total=view_total,
        view_snapshot_utc=view_snapshot_utc,
        today=snapshot_date,
    )

    svg_dark_before = SVG_DARK_PATH.read_text(encoding="utf-8") if SVG_DARK_PATH.exists() else ""
    svg_light_before = SVG_LIGHT_PATH.read_text(encoding="utf-8") if SVG_LIGHT_PATH.exists() else ""
    svg_legacy_before = SVG_PATH.read_text(encoding="utf-8") if SVG_PATH.exists() else ""

    changed = (
        (readme_before != readme_after)
        or (svg_dark_before != svg_dark)
        or (svg_light_before != svg_light)
        or (svg_legacy_before != svg_dark)
    )
    if args.check:
        if changed:
            print("Download metrics are outdated. Run scripts/update_download_metrics.py", file=sys.stderr)
            return 1
        return 0

    README.write_text(readme_after, encoding="utf-8")
    SVG_DARK_PATH.parent.mkdir(parents=True, exist_ok=True)
    SVG_DARK_PATH.write_text(svg_dark, encoding="utf-8")
    SVG_LIGHT_PATH.write_text(svg_light, encoding="utf-8")
    SVG_PATH.write_text(svg_dark, encoding="utf-8")
    print(
        f"Updated metrics: latest={latest.tag} ({latest.downloads}) total={total_downloads} "
        f"clones14d={clone_total} points={len(trend_points)} clone_points={len(clone_points)} "
        f"clone_snapshot_utc={clone_snapshot_utc} views14d={view_total} "
        f"view_points={len(view_points)} view_snapshot_utc={view_snapshot_utc}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
