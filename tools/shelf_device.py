"""Run one bounded offline fixture suite on a signed HADAL profile install."""
import argparse
import json
import re
import subprocess
import sys
import time
from pathlib import Path

APP = 'com.sudotechlabs.hadal'
CACHE = 'cache/shelf-profile'


def temperatures(shell):
    # The cached event table can contain old readings. Use the live HAL section.
    raw = shell('dumpsys thermalservice')
    live = raw.partition('Current temperatures from HAL:')[2]
    battery = shell('dumpsys battery | sed -n "1,40p"')
    row = {}
    for name, pattern, source, divisor in [
        ('thermal_status', r'Thermal Status:\s*(\d+)', raw, 1),
        ('skin_c', r'Temperature\{mValue=([\d.]+), mType=3, mName=SKIN,', live, 1),
        ('battery_c', r'^\s*temperature:\s*(-?\d+)', battery, 10),
        ('battery_status', r'^\s*status:\s*(\d+)', battery, 1),
    ]:
        value = re.search(pattern, source, re.MULTILINE)
        if value:
            row[name] = round(float(value[1]) / divisor, 2)
    return row


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('serial')
    parser.add_argument('--tag', required=True)
    suite = parser.add_mutually_exclusive_group()
    suite.add_argument('--check-world', action='store_true',
                       help='Build 7+ Auto timing followed by separate L1/L4 visual passes')
    suite.add_argument('--six-races', type=int, choices=range(2, 9),
                        help='Run only the three-lap fixture this many times')
    args = parser.parse_args()
    if not re.fullmatch('[a-zA-Z0-9_-]+', args.tag):
        parser.error('Use a plain label')
    out = Path('build') / (args.tag + '-profile.json')
    if out.exists():
        parser.error('Pick a new tag to preserve previous measurements')

    def shell(command, data=None):
        return subprocess.check_output(['adb', '-s', args.serial, 'shell', '-T', command],
                                       input=data, timeout=25).decode(errors='replace').strip()

    fixtures = []
    roster = [6] * args.six_races if args.six_races else [2, 6, 6]
    for seats in ([6, 6, 6] if args.check_world else roster):
        fixture = json.loads(Path(f'build/shelf-replay/{seats}.json').read_text())
        fixture.pop('inputs')
        if args.check_world and fixtures:
            fixture['detail'] = 1 if len(fixtures) == 1 else 4
            fixture['frames'] = fixture['frames'][:26]
        fixtures.append(fixture)
    if shell(f'pidof {APP} || true'):
        parser.error('Close HADAL before staging the benchmark')
    baseline = temperatures(shell)
    print('Before launch', baseline, flush=True)
    if baseline.get('thermal_status', 0) >= 3:
        parser.error('Android reports severe thermal pressure')
    payload = json.dumps(fixtures, separators=(',', ':')).encode()
    shell(f"run-as {APP} sh -c 'cat > {CACHE}.tmp'", payload)
    if int(shell(f'run-as {APP} stat -c %s {CACHE}.tmp')) != len(payload):
        raise RuntimeError('Incomplete fixture transfer')
    staged_at = int(shell('date +%s')) if args.check_world else None
    shell(f'run-as {APP} mv {CACHE}.tmp {CACHE}.json')
    shell(f'am start -W -n {APP}/.MainActivity')
    pid = shell(f'pidof {APP}')
    if not pid.isdigit():
        raise RuntimeError('Missing app process')
    results = {'baseline': baseline, 'memory_kb': [], 'races': [], 'presentation': []}
    seen = set()
    deadline = time.monotonic() + 60 + 165 * len(fixtures)
    while time.monotonic() < deadline:
        log = shell(f'logcat -d --pid={pid} -s flutter:I')
        for run, tick in re.findall(r'SHELF_PROFILE (\d+) (finish|[0-9]+)', log):
            if (run, tick) in seen:
                continue
            seen.add((run, tick))
            if tick == 'finish':
                report = json.loads(shell(f'run-as {APP} cat {CACHE}-{run}.json'))
                results['races'].append(report)
                print(run, {k: v for k, v in report.items() if k != 'draws'}, flush=True)
                time.sleep(1)
            mem = shell(f'dumpsys meminfo {pid}')
            row = {'run': int(run), 'tick': tick, **temperatures(shell)}
            for key in ['TOTAL PSS', 'TOTAL RSS', 'TOTAL SWAP PSS']:
                match = re.search(key + r':\s*(\d+)', mem)
                if match:
                    row[key] = int(match[1])
            results['memory_kb'].append(row)
            print(row, flush=True)
            out.write_text(json.dumps(results, indent=2))
            if row.get('thermal_status', 0) >= 3:
                shell(f'am force-stop {APP}')
                raise RuntimeError('Stopped replay due to severe thermal pressure')
            if 'detail' not in fixtures[int(run)] and tick in ('300', '2700', '5400') and (fixtures[int(run)]['laps'] == 3 or tick == '300'):
                tag = f'{args.tag}-{run}-{tick}'
                sample = subprocess.run([sys.executable, 'tools/shelf_present.py',
                                         args.serial, '--seconds', '20', '--tag', tag])
                if sample.returncode == 0:
                    results['presentation'].append(tag)
                    out.write_text(json.dumps(results, indent=2))
            if int(run) == len(fixtures) - 1 and tick == 'finish':
                if len(results['races']) != len(fixtures) or any(r['mismatches'] for r in results['races']):
                    raise RuntimeError('Fixture validation failed. Inspect the report.')
                if args.check_world:
                    if not results['races'][0].get('draws'):
                        raise RuntimeError('World timing requires build 7 or newer')
                    for index in (1, 2):
                        level = fixtures[index]['detail']
                        for at in (300, 1348, 1400, 1463):
                            filename = f'{CACHE}-{index}-{at}.png'
                            if int(shell(f'run-as {APP} stat -c %Y {filename}')) < staged_at:
                                raise RuntimeError(f'Stale L{level} tick {at}')
                            image = subprocess.check_output([
                                'adb', '-s', args.serial, 'exec-out', 'run-as', APP,
                                'cat', filename], timeout=15)
                            if not image.startswith(b'\x89PNG\r\n\x1a\n'):
                                raise RuntimeError(f'Missing L{level} tick {at}')
                            Path(f'build/{args.tag}-L{level}-{at}.png').write_bytes(image)
                return
        if shell(f'pidof {APP} || true') != pid:
            raise RuntimeError('Process exited before suite completion')
        time.sleep(0.7)
    raise TimeoutError('Incomplete fixture suite')


if __name__ == '__main__':
    main()
