import unittest
from itertools import accumulate

from shelf_present import game_layers, stamps, summary


class PresentationTest(unittest.TestCase):
    def test_layer_keys(self):
        old = 'SurfaceView[com.sudotechlabs.hadal/.MainActivity]@0#123'
        new = '5534b3e SurfaceView[com.sudotechlabs.hadal/com.sudotechlabs.hadal.MainActivity]@0(BLAST)#256794'
        lines = [old, 'RequestedLayerState{' + new + ' parentId=256793}',
                 'Background for ' + new, old.replace('hadal/', 'hadal.shelf/')]
        self.assertEqual(list(game_layers(lines)), [old, new])

    def test_pending_and_duplicate_buffers(self):
        self.assertEqual(stamps(['16666666', '1 0 2', '1 9223372036854775807 2',
                                 '0 100 1', '2 100 3']), {100})

    def test_pacing_boundaries(self):
        def sample(gaps):
            return summary(accumulate(gaps, initial=0), 30)

        ok = sample([33_333_333] * 95 + [50_000_000] * 5)
        self.assertTrue(ok['pacing_met'])
        self.assertEqual(ok['over50'], 0)
        self.assertFalse(sample([33_333_333] * 94 + [50_000_000] * 6)['pacing_met'])
        slow = sample([33_333_333] * 99 + [100_000_001])
        self.assertFalse(slow['pacing_met'])
        self.assertEqual(slow['over100'], 1)
        self.assertNotIn('pacing_met', summary([0, 1, 2]))
