"""Offline check of ReaPack metadata (stdlib only): python3 tools/check_headers.py

Every .lua in a package folder must be either a package (@description + @version + @author) or marked @noindex.
Every file named in @provides must exist. Every package folder file must be provided by some package.
CI also runs the real `reapack-index --check`; this catches the common mistakes without Ruby.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SKIP = {".git", ".github", "tests", "tools"}
errors, provided, packaged = [], set(), set()

for folder in sorted(p for p in ROOT.iterdir() if p.is_dir() and p.name not in SKIP):
    for script in sorted(folder.glob("*.lua")):
        head = script.read_text(encoding="utf-8").split("\n\n", 1)[0]
        rel = script.relative_to(ROOT).as_posix()
        if "@noindex" in head:
            continue
        packaged.add(rel)
        for tag in ("@description", "@version", "@author"):
            if not re.search(rf"^-- {tag} \S", head, re.M):
                errors.append(f"{rel}: missing {tag}")
        version = re.search(r"^-- @version (\S+)", head, re.M)
        if version and not re.fullmatch(r"\d+\.\d+\.\d+", version.group(1)):
            errors.append(f"{rel}: version {version.group(1)} is not MAJOR.MINOR.PATCH")
        block = re.search(r"^-- @provides\n((?:--   .*\n)+)", head + "\n", re.M)
        for line in block.group(1).splitlines() if block else []:
            name = re.sub(r"^--\s+(\[[^\]]*\]\s*)?", "", line).strip()
            target = folder / name
            if not target.is_file():
                errors.append(f"{rel}: @provides missing file {name}")
            provided.add(target.relative_to(ROOT).as_posix())
    for f in sorted(folder.rglob("*")):
        rel = f.relative_to(ROOT).as_posix()
        if f.is_file() and rel not in provided and rel not in packaged:
            errors.append(f"{rel}: not provided by any package (users would never get it)")

print("\n".join(errors) if errors else f"ok: {len(packaged)} package(s), {len(provided)} provided file(s)")
sys.exit(1 if errors else 0)
