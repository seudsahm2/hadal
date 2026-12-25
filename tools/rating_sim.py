"""Compares rating rules on pilots whose real strength is known.

python tools/rating_sim.py

The rules that won are in record_race in the database. This file only shows
why their numbers were chosen. Skill is on the usual scale, where 400 points
more means winning ten of eleven duels.
"""
import math
import random
import statistics as st

Q = math.log(10) / 400


START = 250.0


def start():
    return [1000.0, START, 0]  # rating, uncertainty, races


def glicko(places, book, weights, power=.5, floor=60, known=5):
    """One race. A pair of pilots counts like one game, scaled by the field."""
    n, new = len(places), {}
    scale = (n - 1) ** -power
    for a, place in places.items():
        r, d, k = book[a]
        info = gain = 0.0
        for b, other in places.items():
            if a == b:
                continue
            w = scale * weights.get((a, b), 1)
            # An opponent with few races says little and is easy to fake.
            w *= min(1, (book[b][2] + 1) / known)
            g = 1 / math.sqrt(1 + 3 * (Q * book[b][1] / math.pi) ** 2)
            e = 1 / (1 + 10 ** (-g * (r - book[b][0]) / 400))
            s = 1.0 if place < other else .5 if place == other else 0.0
            info += w * (Q * g) ** 2 * e * (1 - e)
            gain += w * g * (s - e)
        keep = 1 / (1 / d ** 2 + info)
        new[a] = [r + Q * keep * gain, max(floor, math.sqrt(keep)), k + 1]
    book.update(new)


def elo(places, book, weights, k_new, k_old, calm):
    n, new = len(places), {}
    for a, place in places.items():
        r, d, k = book[a]
        gain = 0.0
        for b, other in places.items():
            if a != b:
                e = 1 / (1 + 10 ** ((book[b][0] - r) / 400))
                s = 1.0 if place < other else .5 if place == other else 0.0
                gain += weights.get((a, b), 1) * (s - e) / (n - 1)
        new[a] = [r + (k_new if k < calm else k_old) * gain, d, k + 1]
    book.update(new)


def race(skill, grid):
    """Finishing order drawn so that every pair follows its real odds."""
    key = {p: skill[p] * Q - math.log(-math.log(random.random())) for p in grid}
    order = sorted(grid, key=lambda p: -key[p])
    return {p: i + 1 for i, p in enumerate(order)}


def accuracy(rule, duels, seed):
    """Average error in points after some races, on one common zero."""
    random.seed(seed)
    skill = {p: random.gauss(0, 250) for p in range(48)}
    book = {p: start() for p in skill}
    out, done = {}, 0
    for round_ in range(1, 41):
        pool = list(skill)
        random.shuffle(pool)
        while len(pool) > 1:
            n = 2 if duels else random.choice([2, 2, 3, 4, 5, 6])
            grid, pool = pool[:n], pool[n:]
            if len(grid) > 1:
                rule(race(skill, grid), book, {})
        if round_ in (5, 10, 20, 40):
            mr, ms = st.mean(v[0] for v in book.values()), st.mean(skill.values())
            out[round_] = st.mean(abs(book[p][0] - mr - skill[p] + ms) for p in skill)
            done = mr
    return out, done


def farm(rule, fresh, repeat, races=60):
    """A pilot of average strength beats helpers who lose on purpose."""
    book = {'x': start()}
    met = 0
    for i in range(races):
        helper = f'h{i}' if fresh else 'h'
        book.setdefault(helper, start())
        w = 1.0 if fresh or not repeat else .5 ** max(0, met - 2)
        met += 1
        rule({'x': 1, helper: 2}, book, {('x', helper): w, (helper, 'x'): w})
    return book['x'][0] - 1000


def main():
    rules = {'elo 64/24': lambda p, b, w: elo(p, b, w, 64, 24, 10),
             'elo 120/32': lambda p, b, w: elo(p, b, w, 120, 32, 5),
             'in use': glicko}
    for name, values in {'known': (1, 10), 'power': (0, 1), 'floor': (40, 90)}.items():
        for v in values:
            rules[f'{name} {v}'] = (
                lambda p, b, w, set_={name: v}: glicko(p, b, w, **set_))
    print('average error after 5 10 20 40 races, 20 duels | average rating | '
          'won by 60 wins over fresh accounts, over one helper')
    for name, rule in rules.items():
        rows = [accuracy(rule, False, s) for s in range(12)]
        e = [round(st.mean(r[0][k] for r in rows)) for k in (5, 10, 20, 40)]
        d = [accuracy(rule, True, s)[0][20] for s in range(6)]
        print(f'{name:11}', *(f'{x:4}' for x in e), f'{round(st.mean(d)):4} |',
              round(st.mean(r[1] for r in rows)), '|',
              round(farm(rule, True, True)), round(farm(rule, False, True)))
    # The numbers in supabase/tests/ratings.psql.
    print('\nExamples')
    for what, places, book in [
        ('two new pilots', [1, 2], [start(), start()]),
        ('six new pilots', [1, 2, 3, 4, 5, 6], [start() for _ in range(6)]),
        ('upset', [1, 2], [[1000.0, 60.0, 50], [1400.0, 60.0, 50]]),
        ('favourite', [2, 1], [[1000.0, 60.0, 50], [1400.0, 60.0, 50]]),
    ]:
        pilots = dict(enumerate(book))
        before = [v[0] for v in book]
        glicko(dict(enumerate(places)), pilots, {})
        print(what, *(f'{pilots[i][0] - before[i]:+.6f}' for i in pilots),
              f'uncertainty {pilots[0][1]:.6f}')


if __name__ == '__main__':
    main()
