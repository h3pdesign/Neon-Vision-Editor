#!/usr/bin/env python3
"""Check relative links and #anchors in the repository's Markdown docs (offline).

Covers README.md, the other top-level *.md files, docs/ and release/. External
http(s) links are not fetched. A link fails when its file is missing or when its
#anchor matches no heading (GitHub slug rules) or explicit id/name in the target.

With --fix, a broken link is rewritten when the repair is unambiguous: a missing
file whose name exists exactly once elsewhere in the repository, or an anchor
with one clearly closest heading in the target. Other broken links still fail.
"""
from __future__ import annotations

import difflib
import html
import os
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


def strip_code(lines: list[str], keep_inline: bool = False) -> list[str]:
    """Blank fenced code; drop inline code unless keep_inline (headings keep its text)."""
    out, fenced = [], False
    for line in lines:
        if FENCE.match(line):
            fenced = not fenced
            out.append("")
            continue
        if fenced:
            out.append("")
        else:
            out.append(INLINE_CODE.sub(lambda m: m.group(0).strip("`") if keep_inline else "", line))
    return out


_anchor_cache: dict[pathlib.Path, set[str]] = {}


def anchors(path: pathlib.Path) -> set[str]:
    if path not in _anchor_cache:
        found: set[str] = set()
        counts: dict[str, int] = {}
        for line in strip_code(path.read_text(encoding="utf-8").splitlines(), keep_inline=True):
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


_file_index: dict[str, list[pathlib.Path]] | None = None


def find_moved_file(name: str) -> pathlib.Path | None:
    """The only tracked-looking file in the repository with this name, if any."""
    global _file_index
    if _file_index is None:
        _file_index = {}
        skip = {".git", "node_modules", "build", "DerivedData", ".build"}
        for folder, dirs, names in os.walk(ROOT):
            dirs[:] = [d for d in dirs if d not in skip]
            for entry in names:
                _file_index.setdefault(entry.lower(), []).append(pathlib.Path(folder, entry))
    matches = _file_index.get(name.lower(), [])
    return matches[0] if len(matches) == 1 else None


def closest_anchor(fragment: str, target: pathlib.Path) -> str | None:
    wanted = urllib.parse.unquote(fragment).lower()
    choices = sorted(anchors(target))
    lowered = [a.lower() for a in choices]
    # A heading that only gained or lost words around the old slug.
    contained = [a for a, low in zip(choices, lowered) if wanted in low or (len(low) > 3 and low in wanted)]
    if len(contained) == 1:
        return contained[0]
    close = difflib.get_close_matches(wanted, lowered, n=2, cutoff=0.75)
    if len(close) == 1 or (len(close) == 2 and difflib.SequenceMatcher(None, wanted, close[0]).ratio()
                           - difflib.SequenceMatcher(None, wanted, close[1]).ratio() >= 0.1):
        return choices[lowered.index(close[0])]
    return None


def repair(path: pathlib.Path, link: str) -> str | None:
    """A fixed version of a broken relative link, or None when it is not certain."""
    parsed = urllib.parse.urlsplit(link)
    target = path if not parsed.path else (path.parent / urllib.parse.unquote(parsed.path)).resolve()
    new_path = parsed.path
    if not target.exists():
        moved = find_moved_file(pathlib.PurePosixPath(urllib.parse.unquote(parsed.path)).name)
        if moved is None:
            return None
        target = moved
        new_path = urllib.parse.quote(os.path.relpath(moved, path.parent).replace(os.sep, "/"), safe="/._-~")
    fragment = parsed.fragment
    if fragment and target.suffix.lower() == ".md" and fragment.lower() not in {a.lower() for a in anchors(target)}:
        fragment = closest_anchor(fragment, target)
        if fragment is None:
            return None
    fixed = urllib.parse.urlunsplit(("", "", new_path, parsed.query, fragment or ""))
    return fixed if fixed != link else None


def check(path: pathlib.Path, fix: bool = False) -> tuple[list[str], list[str]]:
    errors, fixes = [], []
    text = path.read_text(encoding="utf-8")
    raw_lines = text.split("\n")
    lines = strip_code(raw_lines)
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
            problem = None
            if not target.exists():
                problem = "missing file"
            elif parsed.fragment and target.suffix.lower() == ".md":
                if urllib.parse.unquote(parsed.fragment).lower() not in {a.lower() for a in anchors(target)}:
                    problem = f"no heading #{parsed.fragment}"
            if problem is None:
                continue
            fixed = repair(path, link) if fix else None
            if fixed is None:
                errors.append(f"{where}: {link} -> {problem}")
                continue
            raw = raw_lines[number - 1]
            for opener, closer in (("(", ")"), ("(<", ">)"), ('"', '"'), ("'", "'")):
                if opener + link + closer in raw:
                    raw_lines[number - 1] = raw.replace(opener + link + closer, opener + fixed + closer)
                    break
            else:
                errors.append(f"{where}: {link} -> {problem} (could not rewrite)")
                continue
            fixes.append(f"{where}: {link} -> {fixed}")
    if fixes:
        path.write_text("\n".join(raw_lines), encoding="utf-8")
    return errors, fixes


def main() -> int:
    fix = "--fix" in sys.argv[1:]
    files = sorted({p for pattern in SOURCES for p in ROOT.glob(pattern) if p.is_file()})
    errors, fixes = [], []
    for path in files:
        file_errors, file_fixes = check(path, fix)
        errors += file_errors
        fixes += file_fixes
        if file_fixes:
            _anchor_cache.pop(path.resolve(), None)
            _anchor_cache.pop(path, None)
    for line in fixes:
        print(f"fixed {line}")
    for error in errors:
        print(error, file=sys.stderr)
    print(f"Checked {len(files)} Markdown files: {len(fixes)} fixed, {len(errors)} broken link(s).")
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
