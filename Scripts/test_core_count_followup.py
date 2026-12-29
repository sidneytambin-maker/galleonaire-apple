import unittest
from reuse_validation import count_only_core_correction, CORE_COUNT_PATH, CORE_COUNT_TEST


class CoreCountFollowupTests(unittest.TestCase):
    def setUp(self):
        self.before = 'test { XCTAssertEqual(additions.count, 968) }'
        self.after = self.before.replace('968', '1000')
        self.log = '\n'.join(f"Test Case 'Suite.test{i}' passed" for i in range(79))
        self.log += f"\nTest Case '{CORE_COUNT_TEST}' failed\nExecuted 80 tests, with 1 failure (0 unexpected)"

    def check(self, paths=None, after=None, log=None):
        return count_only_core_correction(paths or [CORE_COUNT_PATH], self.before,
                                         self.after if after is None else after,
                                         self.log if log is None else log)

    def test_exact_count_correction_retains_completed_checks(self):
        self.assertTrue(self.check())

    def test_changed_product_or_other_test_is_not_reused(self):
        self.assertFalse(self.check(paths=[CORE_COUNT_PATH, 'Apple/Sources/GalleonaireCore/GameEngine.swift']))
        self.assertFalse(self.check(after=self.after + ' changed assertion'))
        self.assertFalse(self.check(after=self.before.replace('968', '2000')))

    def test_extra_failure_or_incomplete_suite_is_not_reused(self):
        self.assertFalse(self.check(log=self.log + "\nTest Case 'Other.test' failed"))
        self.assertFalse(self.check(log=self.log.replace("Test Case 'Suite.test3' passed", '')))
        self.assertFalse(self.check(log=self.log.replace('Executed 80 tests', 'Executed 79 tests')))
