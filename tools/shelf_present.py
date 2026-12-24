"""Collect actual Android compositor intervals on the focused HADAL game surface.
No screen recording or app data. This measures presented UI buffers, including
frames reusing a 30 Hz underwater image, not unique world draws.
"""
import argparse
import json
import math
import re
import subprocess
import time
from pathlib import Path


def game_layers(lines):
    for line in lines:
        # Newer SurfaceFlinger lists wrap the actual latency key in metadata.
        name = line.strip().removeprefix('RequestedLayerState{').split(' parentId=', 1)[0]
        if re.fullmatch(r'(?:[0-9a-fA-F]+ )?SurfaceView\[com\.sudotechlabs\.hadal/'
                        r'[^\]]+\]@[0-9]+(?:\(BLAST\))?#[0-9]+', name):
            yield name


def stamps(lines):
    values = set()
    for line in lines:
        fields = line.split()
        if len(fields) == 3 and fields[1].isdigit():
            ns = int(fields[1])
            if 0 < ns < 2**63 - 1:
                values.add(ns)
    return values


def summary(values, target=None):
    ordered = sorted(set(values))
    if len(ordered) < 3:
        raise ValueError("Insufficient compositor data")
    gaps = sorted((b - a) / 1e6 for a, b in zip(ordered, ordered[1:]))
    result = dict(seconds=round(sum(gaps) / 1000, 2),
                fps=round(len(gaps) * 1000 / sum(gaps), 2),
                p50_ms=round(gaps[len(gaps)//2], 2),
                p95_ms=round(gaps[math.ceil(.95*len(gaps))-1], 2),
                worst_ms=round(gaps[-1], 2),
                over50=sum(v > 50 for v in gaps),
                over100=sum(v > 100 for v in gaps))
    if target:
        # Evaluate unrounded intervals only for a known, fixed target.
        within = sum(ms * target <= 1250 for ms in gaps)
        beyond = sum(ms * target > 2000 for ms in gaps)
        result.update(target_hz=target, intervals=len(gaps),
                      within_1_25x_pct=round(100 * within / len(gaps), 3),
                      over_2x_pct=round(100 * beyond / len(gaps), 3),
                      pacing_met=(100 * within >= 95 * len(gaps)
                                  and 100 * beyond < len(gaps)))
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('serial', nargs='?')
    parser.add_argument('--read', type=Path, help='Analyze a saved capture without ADB')
    parser.add_argument('--target', type=int, choices=(30, 60),
                        help='Compare intervals against a fixed world target in Hz')
    parser.add_argument('--seconds', type=int, default=20, choices=range(3, 181), metavar='3-180')
    parser.add_argument('--tag', default='shelf')
    args = parser.parse_args()
    if bool(args.serial) == bool(args.read):
        parser.error('Provide either a device serial or --read FILE')
    if args.read:
        print(summary(json.loads(args.read.read_text())['stamps_ns'], args.target))
        return
    if not re.fullmatch('[a-zA-Z0-9_-]+',args.tag):
        parser.error('Use a plain label')

    def adb(command):
        return subprocess.check_output(['adb','-s',args.serial,'shell',command],
                                       timeout=6, encoding='utf8',errors='replace').splitlines()
    layers = game_layers(adb('dumpsys SurfaceFlinger --list'))
    for layer in sorted(layers,key=lambda name:'BLAST' not in name):
        command = "dumpsys SurfaceFlinger --latency '" + layer.replace("'","'\\''") + "'"
        found = stamps(adb(command))
        if found:
            break
    else:
        raise SystemExit("No HADAL surface timing available")
    start = max(found)
    values = {start}
    deadline = time.monotonic() + args.seconds
    while time.monotonic() < deadline:
        time.sleep(.8)
        batch = stamps(adb(command))
        if not batch.intersection(values):
            raise SystemExit("Incomplete sample or surface changed")
        values.update(n for n in batch if n > start)
    if max(values) - start < args.seconds * 1_000_000_000:
        raise SystemExit("Surface stopped or capture too short")
    result = summary(values, args.target)
    path = Path('build') / (args.tag + '-present.json')
    path.parent.mkdir(exist_ok=True)
    path.write_text(json.dumps(dict(summary=result,stamps_ns=sorted(values))))
    print(result)


if __name__ == '__main__':
    main()
