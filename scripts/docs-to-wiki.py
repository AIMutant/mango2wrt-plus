#!/usr/bin/env python3
"""Turn docs/*.md into pages for the GitHub wiki.

  python3 scripts/docs-to-wiki.py OUTDIR [REPO_URL]

REPO_URL defaults to the origin remote. The wiki is a separate git repository
(<repo>.wiki.git); copy OUTDIR into a clone of it, commit and push. Changes:
  - docs/README.md becomes Home.md, a _Sidebar.md is generated
  - links between pages lose the .md suffix (wiki links are page names)
  - links to files, the README and issues become absolute GitHub URLs
"""
import re, sys, subprocess, pathlib

root = pathlib.Path(__file__).resolve().parent.parent
docs = root / "docs"
out = pathlib.Path(sys.argv[1])
if len(sys.argv) > 2:
    repo = sys.argv[2]
else:
    url = subprocess.run(["git", "-C", str(root), "remote", "get-url", "origin"],
                         capture_output=True, text=True).stdout.strip()
    repo = re.sub(r"\.git$", "", url)
    m = re.search(r"github\.com[:/](.+)$", repo)
    repo = "https://github.com/" + m.group(1) if m else repo
repo = repo.rstrip("/")

def page_name(f):
    return "Home" if f.name == "README.md" else f.stem

def convert(text, src):
    def link(m):
        label, target = m.group(1), m.group(2)
        if re.match(r"[a-z]+://|mailto:|#", target):
            return m.group(0)
        path, _, frag = target.partition("#")
        dest = (src.parent / path).resolve()
        if dest.parent == docs and dest.suffix == ".md":
            name = "Home" if dest.name == "README.md" else dest.stem
            return f"[{label}]({name}{'#' + frag if frag else ''})"
        try:
            rel = dest.relative_to(root)
            kind = "tree" if dest.is_dir() else "blob"
            return f"[{label}]({repo}/{kind}/main/{rel}{'#' + frag if frag else ''})"
        except ValueError:
            # went above the repository root: ../../../issues -> /issues
            tail = re.sub(r"^(\.\./)+", "", path)
            return f"[{label}]({repo}/{tail})"
    return re.sub(r"\[([^\]]*)\]\(([^)\s]+)\)", link, text)

out.mkdir(parents=True, exist_ok=True)
pages = []
for f in sorted(docs.glob("*.md")):
    name = page_name(f)
    (out / f"{name}.md").write_text(convert(f.read_text(), f))
    title = re.match(r"#\s+(.*)", f.read_text())
    pages.append((name, title.group(1) if title else name))

side = ["**[Home](Home)**", ""]
side += [f"- [{t}]({n})" for n, t in pages if n != "Home"]
side += ["", f"[Repository]({repo})"]
(out / "_Sidebar.md").write_text("\n".join(side) + "\n")
print(f"{len(pages)} pages written to {out}")
