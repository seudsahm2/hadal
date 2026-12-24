"""Summarize newly drawn world frames, excluding reuse and target transitions."""
import argparse
import json
import math
from pathlib import Path


def windows(draws):
    groups = {}
    for previous, current in zip(draws, draws[1:]):
        gap = current[0] - previous[0]
        if gap <= 0 or current[1] < previous[1]:
            raise ValueError('Non-monotonic world trace')
        hz = current[2]
        if hz == previous[2]:
            groups.setdefault(hz, []).append(gap)
    for hz, gaps in groups.items():
        ordered = sorted(gaps)
        yield dict(target=hz, intervals=len(gaps),
                   fps=round(len(gaps)*1e6/sum(gaps), 2),
                   p95_ms=round(ordered[math.ceil(len(gaps)*.95)-1]/1000, 2),
                   worst_ms=round(ordered[-1]/1000, 2),
                   within_1_25x_pct=round(100*sum(g*hz <= 1250000 for g in gaps)/len(gaps), 2),
                   beyond_2x_pct=round(100*sum(g*hz > 2000000 for g in gaps)/len(gaps), 2),
                   over50=sum(g > 50000 for g in gaps),
                   over100=sum(g > 100000 for g in gaps))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('report', type=Path)
    data = json.loads(parser.parse_args().report.read_text())
    for index, race in enumerate(data['races']):
        if race.get('detail') is None:
            if not race.get('draws') or race['mismatches']:
                raise ValueError('Expected validated build 7+ world timing')
            for result in windows(race['draws']):
                print(index, result)
