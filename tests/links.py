#!/usr/bin/env python3
"""Check relative links and #anchors in README.md and docs/*.md."""
import re, sys, pathlib, unicodedata

root = pathlib.Path(__file__).resolve().parent.parent
files = [root / "README.md"] + sorted((root / "docs").glob("*.md"))

def slug(heading):
    h = re.sub(r"`", "", heading.strip().lower())
    h = re.sub(r"[^\w\- ]", "", h, flags=re.UNICODE)
    return h.replace(" ", "-")

def anchors(path):
    out, seen = set(), {}
    in_code = False
    for line in path.read_text().splitlines():
        if line.startswith("```"):
            in_code = not in_code
        m = None if in_code else re.match(r"#{1,6}\s+(.*)", line)
        if m:
            s = slug(re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", m.group(1)))
            n = seen.get(s, 0)
            seen[s] = n + 1
            out.add(s if n == 0 else f"{s}-{n}")
    return out

bad = 0
for f in files:
    text = f.read_text()
    text = re.sub(r"```.*?```", "", text, flags=re.S)
    for target in re.findall(r"\]\(([^)\s]+)\)", text):
        if re.match(r"[a-z]+://|mailto:", target):
            continue
        # links that go beyond the repo root (../../issues on GitHub) are not files
        path, _, frag = target.partition("#")
        if path:
            dest = (f.parent / path).resolve()
            try:
                dest.relative_to(root)
            except ValueError:
                continue
            if not dest.exists():
                print(f"FAIL {f.relative_to(root)}: missing file {target}"); bad += 1; continue
        else:
            dest = f
        if frag and dest.suffix == ".md" and frag not in anchors(dest):
            print(f"FAIL {f.relative_to(root)}: no anchor #{frag} in {dest.relative_to(root)}"); bad += 1
print("links ok" if not bad else f"{bad} broken link(s)")
sys.exit(1 if bad else 0)
