#!/usr/bin/env python3
"""Check relative links and #anchors in the repository's Markdown docs (offline).

Covers README.md, the other top-level *.md files, docs/ and release/. External
http(s) links are not fetched. A link fails when its file is missing or when its
#anchor matches no heading (GitHub slug rules) or explicit id/name in the target.
"""
from __future__ import annotations

import html
import pathlib
import re
import sys
import urllib.parse

ROOT = pathlib.Path(__file__).resolve().parents[2]
SOURCES = ["*.md", "docs/**/*.md", "release/**/*.md"]

FENCE = re.compile(r"^\s*(```|~~~)")
HEADING = re.compile(r"^\s{0,3}(#{1,6})\s+(.*?)\s*#*\s*$")
MD_LINK = re.compile(r"(?<!!)\[(?:[^\[\]]|\[[^\]]*\])*\]\(\s*<?([^)\s>]+)>?(?:\s+\"[^\"]*\")?\s*\)")
IMG_LINK = re.compile(r"!\[[^\]]*\]\(\s*<?([^)\s>]+)>?")
HTML_LINK = re.compile(r"""<(?:a|img|source)\b[^>]*?\b(?:href|src|srcset)\s*=\s*["']([^"']+)["']""", re.I)
HTML_ID = re.compile(r"""\b(?:id|name)\s*=\s*["']([^"']+)["']""", re.I)
INLINE_CODE = re.compile(r"`[^`]*`")


def github_slug(text: str) -> str:
    text = re.sub(r"<[^>]+>", "", text)
    text = re.sub(r"!?\[([^\]]*)\]\([^)]*\)", r"\1", text)
    text = html.unescape(text).strip().lower()
    return "".join(ch for ch in text if ch.isalnum() or ch in "-_ ").replace(" ", "-")


def strip_code(lines: list[str]) -> list[str]:
    out, fenced = [], False
    for line in lines:
        if FENCE.match(line):
            fenced = not fenced
            out.append("")
            continue
        out.append("" if fenced else INLINE_CODE.sub("", line))
    return out


_anchor_cache: dict[pathlib.Path, set[str]] = {}


def anchors(path: pathlib.Path) -> set[str]:
    if path not in _anchor_cache:
        found: set[str] = set()
        counts: dict[str, int] = {}
        for line in strip_code(path.read_text(encoding="utf-8").splitlines()):
            match = HEADING.match(line)
            if match:
                slug = github_slug(match.group(2))
                n = counts.get(slug, 0)
                counts[slug] = n + 1
                found.add(slug if n == 0 else f"{slug}-{n}")
            found.update(HTML_ID.findall(line))
        _anchor_cache[path] = found
    return _anchor_cache[path]


def targets(line: str) -> list[str]:
    links = MD_LINK.findall(line) + IMG_LINK.findall(line)
    for value in HTML_LINK.findall(line):
        links.extend(part.strip().split(" ")[0] for part in value.split(","))
    return links


def check(path: pathlib.Path) -> list[str]:
    errors = []
    lines = strip_code(path.read_text(encoding="utf-8").splitlines())
    for number, line in enumerate(lines, 1):
        for link in targets(line):
            if re.match(r"^[a-z][a-z0-9+.-]*:", link, re.I) or link.startswith("//"):
                continue  # external or mailto: not checked offline
            parsed = urllib.parse.urlsplit(link)
            target = path if not parsed.path else (path.parent / urllib.parse.unquote(parsed.path)).resolve()
            where = f"{path.relative_to(ROOT)}:{number}"
            if not str(target).startswith(str(ROOT)):
                errors.append(f"{where}: {link} points outside the repository")
                continue
            if not target.exists():
                errors.append(f"{where}: {link} -> missing file")
                continue
            if parsed.fragment and target.suffix.lower() == ".md":
                if urllib.parse.unquote(parsed.fragment).lower() not in {a.lower() for a in anchors(target)}:
                    errors.append(f"{where}: {link} -> no heading #{parsed.fragment}")
    return errors


def main() -> int:
    files = sorted({p for pattern in SOURCES for p in ROOT.glob(pattern) if p.is_file()})
    errors = [error for path in files for error in check(path)]
    for error in errors:
        print(error, file=sys.stderr)
    print(f"Checked {len(files)} Markdown files: {len(errors)} broken link(s).")
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
