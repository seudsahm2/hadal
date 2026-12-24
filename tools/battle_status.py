"""Check the online battle tracker and show progress. No network or dependencies."""
from pathlib import Path
import re
import sys

docs = Path(__file__).resolve().parents[1] / "docs"
plan = (docs / "ONLINE_BATTLE_PLAN.md").read_text(encoding="utf-8")
log = (docs / "ONLINE_BATTLE_LOG.md").read_text(encoding="utf-8")
rows = {}
chapter = None
errors = []
for line in plan.splitlines():
    if m := re.match(r"## (\d\d) · (.*)", line):
        chapter = m[1]
    if not chapter or not line.startswith("- ["):
        continue
    m = re.fullmatch(r"- \[([x~! ])\] (P(\d\d)\.\d+) (.+)", line)
    if not m or m[3] != chapter:
        errors.append(f"Invalid task in phase {chapter}: {line}")
        continue
    state, key, phase, title = m.groups()
    if key in rows:
        errors.append(f"Duplicate {key}")
    if state in "x!" and not re.search(r"\b" + re.escape(key) + r"\b", log):
        errors.append(f"Missing log evidence for {key}")
    rows[key] = state, phase, title
for i in range(1, 14):
    tasks = [s for s, phase, _ in rows.values() if phase == f"{i:02}"]
    if not tasks:
        errors.append(f"Missing phase {i}")
    print(f"{i:02}   {tasks.count('x')}/{len(tasks)} verified")
for flag, label in (("x", "Verified"), ("~", "In progress"), ("!", "Blocked"), (" ", "Planned")):
    group = [f"{k} {t}" for k, (s, _, t) in rows.items() if s == flag]
    print(f"{label} {len(group)}")
    if flag in "~!" or "--all" in sys.argv:
        for item in group:
            print("  " + item)
next_task = next((k for k, (s, _, _) in rows.items() if s == " "), None)
print("Next planned task", next_task or "none")
if errors:
    sys.exit("\n".join(errors))
