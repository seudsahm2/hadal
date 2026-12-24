from unittest import TestCase
from version import advance, render

class VersionTests(TestCase):
    def setUp(self):
        self.beta = dict(version="1.1.0", stage="beta", iteration=1, build=2)

    def test_cycle(self):
        current = self.beta
        for action, stage, expected in [
            ("next", None, "1.1.0-beta.2+3"),
            ("promote", "rc", "1.1.0-rc.1+4"),
            ("promote", "stable", "1.1.0+5"),
            ("patch", None, "1.1.1+6"),
            ("minor", "beta", "1.2.0-beta.1+7"),
            ("major", "alpha", "2.0.0-alpha.1+8"),
        ]:
            current = advance(current, action, stage)
            tag, pub, dart = render(current, "version: old\n")
            self.assertEqual(tag, expected)
            self.assertIn(expected, dart)
            self.assertEqual(pub, f"version: {current['version']}+{current['build']}\n")

    def test_invalid(self):
        with self.assertRaises(ValueError):
            advance(self.beta, "promote", "alpha")
        with self.assertRaises(ValueError):
            advance(advance(self.beta, "promote", "stable"), "next")
        with self.assertRaises(ValueError):
            render(self.beta, "name: missing\n")
