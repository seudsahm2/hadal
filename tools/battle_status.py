"""Check the online battle tracker and show progress. No network or dependencies."""
from pathlib import Path
import re
import sys

# The plan has characters that a Windows pipe cannot print by default.
sys.stdout.reconfigure(encoding="utf-8")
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

# The order file lists tasks only. Their status always comes from the plan.
stages, listed = [], []
for line in (docs / "ONLINE_BATTLE_ORDER.md").read_text(encoding="utf-8").splitlines():
    if m := re.match(r"## Stage (.+)", line):
        stages.append((m[1], []))
    elif m := re.match(r"(\d+)\. (P\d\d\.\d+) (.+)", line):
        if not stages:
            errors.append(f"{m[2]} is listed before any stage")
            continue
        listed.append(m[2])
        stages[-1][1].append((m[2], m[3]))
        if int(m[1]) != len(listed):
            errors.append(f"{m[2]} should be number {len(listed)}")
        if m[2] not in rows:
            errors.append(f"{m[2]} is ordered but not in the plan")
for key in sorted({k for k in listed if listed.count(k) > 1}):
    errors.append(f"{key} is ordered twice")
for key, (state, _, _) in rows.items():
    if state != "x" and key not in listed:
        errors.append(f"{key} is open but missing from the build order")
status = {k: s for k, (s, _, _) in rows.items()}
print("Build order")
for name, tasks in stages:
    print(f"  {name}: {sum(status.get(k) == 'x' for k, _ in tasks)}/{len(tasks)}")
current = next(((n, k, t) for n, tasks in stages for k, t in tasks if status.get(k) in (" ", "~")), None)
print("Current task", f"{current[1]} {current[2]}" if current else "none")
if errors:
    sys.exit("\n".join(errors))
