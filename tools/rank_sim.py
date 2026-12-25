"""Shows how ratings spread, to place the rank boundaries.

python tools/rank_sim.py

Pilots of known strength race opponents of similar rating, as the Ranked
search does. "Changes" counts how often a pilot crosses a boundary per ten
races once the ratings have settled, up or down.
"""
import random
import sys

sys.path.insert(0, __file__.rsplit('rank_sim', 1)[0])
from rating_sim import glicko, race, start  # noqa: E402

NAMES = ['Reef', 'Current', 'Trench', 'Abyss', 'Kraken', 'Leviathan',
         'Hadal Elite', 'Ocean Sovereign']
FLOORS = [None, 800, 920, 1040, 1160, 1280, 1400, 1520]


def rank(points):
    return sum(points >= f for f in FLOORS[1:])


def run(spread, seed, pilots=300, races=100):
    random.seed(seed)
    skill = {p: random.gauss(0, spread) for p in range(pilots)}
    book, seen, moves = {p: start() for p in skill}, {}, 0
    for n in range(1, races + 1):
        # Neighbours by rating, blurred by about 80 points.
        line = sorted(skill, key=lambda p: book[p][0] + random.gauss(0, 80))
        old = {p: rank(book[p][0]) for p in skill}
        while len(line) > 1:
            k = min(len(line), random.choice([2, 2, 3, 4, 5, 6]))
            grid, line = line[:k], line[k:]
            glicko(race(skill, grid), book, {})
        if n > races - 40:
            moves += sum(rank(book[p][0]) != old[p] for p in skill)
        if n in (5, 20, 50, 100):
            seen[n] = sorted(v[0] for v in book.values())
    return seen, moves / pilots / 40 * 10


if __name__ == '__main__':
    print('strength spread, races | points at 5 25 50 75 95 99 % | '
          'share of each rank in %')
    for spread in (150, 250, 350):
        runs = [run(spread, s) for s in range(3)]
        for n in (5, 20, 50, 100):
            all_ = sorted(x for r, _ in runs for x in r[n])
            at = [round(all_[int(len(all_) * q)]) for q in (.05, .25, .5, .75, .95, .99)]
            share = [round(100 * sum(rank(x) == i for x in all_) / len(all_), 1)
                     for i in range(len(NAMES))]
            print(f'{spread:4} {n:4} |', *(f'{x:5}' for x in at), '|',
                  *(f'{x:5}' for x in share))
        print(f'     rank changes per ten races {sum(m for _, m in runs) / 3:.1f}')
