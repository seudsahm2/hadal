"""Compare completed local Shelf render samples. Times are host costs, not FPS."""
import json
import math
import struct
from pathlib import Path

ROOT = Path('build/shelf-render')


def load_run(path, seats):
    folder = ROOT / path / str(seats)
    data = json.loads((folder / 'report.json').read_text())
    if data['path'] != path or data['seats'] != seats:
        raise ValueError(f'Unexpected report in {folder}')
    for tick in data['captures']:
        png = folder / f'{tick}.png'
        with png.open('rb') as stream:
            header = stream.read(24)
        if (header[:8] != b'\x89PNG\r\n\x1a\n' or
                struct.unpack('>II', header[16:24]) != (data['width'], data['height'])):
            raise ValueError(f'Invalid capture size in {png}')
    return data


def compare(seats):
    runs = [load_run(path, seats) for path in ('direct', 'legacy', 'adaptive')]
    reference = runs[0]
    fields = ('seed', 'laps', 'viewer', 'width', 'height', 'dpr', 'stride', 'captures', 'order')
    ticks = [s['tick'] for s in reference['samples']]
    if not ticks or ticks != sorted(set(ticks)):
        raise ValueError('Missing or repeated sample ticks')
    for run in runs[1:]:
        for key in fields:
            if run[key] != reference[key]:
                raise ValueError(f"Unmatched {key} for {run['path']} ({seats} seats)")
        if [s['tick'] for s in run['samples']] != ticks:
            raise ValueError(f"Unmatched sample ticks for {run['path']} ({seats} seats)")
    print(f"{seats} seats, {len(ticks)} aligned samples, PNG ticks {reference['captures']}")
    for run in runs:
        times = [run['stats'][f'{key}_us_p{p}'] / 1000
                 for key in ('record', 'raster_readback') for p in (50, 95)]
        # Add paired intervals before taking percentiles. Offscreen work
        # can move between recording and readback across render paths.
        totals = sorted(s['record_us'] + s['raster_readback_us'] for s in run['samples'])
        times.extend(totals[math.ceil(len(totals) * p / 100) - 1] / 1000 for p in (50, 95))
        print(f"{run['path']:10}", *(f'{v:9.2f}' for v in times))


if __name__ == '__main__':
    print('Host ms     record p50/p95     raster + readback p50/p95    total p50/p95')
    compare(2)
    compare(6)
