import unittest

from shelf_world import windows


class WorldTimingTest(unittest.TestCase):
    def test_target_change_excludes_crossing_interval(self):
        draws = [[0, 5, 60, 1], [16667, 6, 60, 1], [80000, 10, 30, 3],
                 [113333, 12, 30, 3], [163334, 15, 30, 4]]
        fast, slow = windows(draws)
        self.assertEqual(fast['intervals'], 1)
        self.assertEqual(fast['within_1_25x_pct'], 100)
        self.assertEqual(slow['intervals'], 2)
        self.assertEqual(slow['over50'], 1)
        self.assertEqual(slow['within_1_25x_pct'], 50)

    def test_stale_stamp_or_backwards_tick(self):
        for last in ([100, 2, 60, 1], [200, 0, 60, 1]):
            with self.assertRaises(ValueError):
                list(windows([[100, 1, 60, 1], last]))
