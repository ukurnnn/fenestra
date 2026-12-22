"""Matrix evidence must reject partial or duplicate trials instead of averaging them."""
from itertools import product
import unittest

from performance.report import rows


def fixture():
    sizes = ((936, 1000), (1920, 1080))
    phases = dict(seconds=2, cpu_pct_one_core=12, rss_mib=100, pss_mib=80, qt_submissions=4)
    return ([dict(kind="setup", repeats=2, navigation_count=6)]
            + [dict(kind="output", size=size) for size in sizes]
            + [dict(kind="trial", size=size, style=style, scale=scale, repeat=i,
                    route_ready_ms=[10+2*i]*6, idle=phases, active=phases)
               for size, style, scale, i in product(sizes, ("glass", "material", "classic"), (1, 1.5), (1, 2))])


class PerformanceReportTests(unittest.TestCase):
    def test_exact_matrix_and_medians(self):
        actual = list(rows(fixture()))
        self.assertEqual(len(actual), 12)
        self.assertEqual(actual[0], ("936×1000", "glass", "100%", "12.0 / 12.0",
                                     "100.0 / 100.0", "80.0 / 80.0", "4.0 / 4.0", "13.0"))

    def test_rejects_missing_or_duplicate_measurements(self):
        all_rows = fixture()
        with self.assertRaisesRegex(ValueError, "missing"):
            list(rows(all_rows[:-1]))
        with self.assertRaisesRegex(ValueError, "repeated"):
            list(rows(all_rows+[all_rows[-1]]))
        all_rows[-1]["route_ready_ms"] = [0]
        with self.assertRaisesRegex(ValueError, "timings"):
            list(rows(all_rows))

    def test_rejects_nonmatrix_results(self):
        rows_ = fixture()
        rows_[0]["smoke"] = True
        with self.assertRaisesRegex(ValueError, "complete"):
            list(rows(rows_))
