import unittest
from ci import runtime_candidates, bootstrap_failed_before_tests


def runtime(version, platform="iOS", available=True, name=None):
    return {"identifier": f"com.apple.CoreSimulator.SimRuntime.{platform}-{version.replace('.', '-')}",
            "version": version, "isAvailable": available, "name": name or f"{platform} {version}",
            "supportedDeviceTypes": [{"name": "Device"}]}


class NativeRuntimeSelectionTests(unittest.TestCase):
    fallback = {"runtimeSelection": "latest-installed", "xcodeMajor": 26}

    def test_fallback_uses_highest_installed_compatible_runtime(self):
        values = [runtime("26.2"), runtime("26.4.1"), runtime("27.2")]
        self.assertEqual([v["version"] for v in runtime_candidates(values, "iOS", self.fallback)], ["26.4.1"])

    def test_unavailable_beta_and_wrong_platform_are_excluded(self):
        values = [runtime("26.5", available=False), runtime("26.6", name="iOS 26.6 beta"),
                  runtime("26.5", platform="watchOS"), runtime("26.4")]
        self.assertEqual([v["version"] for v in runtime_candidates(values, "iOS", self.fallback)], ["26.4"])

    def test_default_route_still_requires_exact_27_runtime(self):
        self.assertEqual(runtime_candidates([runtime("26.5")], "iOS", {}), [])
        self.assertEqual(len(runtime_candidates([runtime("27.2")], "iOS", {})), 1)

    def test_no_silent_fallback_below_configured_major(self):
        self.assertEqual(runtime_candidates([runtime("18.5")], "iOS", self.fallback), [])

    def test_all_same_version_hardware_variants_are_preserved(self):
        values = [runtime("26.5"), runtime("26.5")]
        self.assertEqual(runtime_candidates(values, "iOS", self.fallback), values)

    def test_only_pretest_bootstrap_failure_can_retry(self):
        message = "Test crashed with signal kill before establishing connection."
        timeout = "The test runner failed to initialize for UI testing. (Underlying Error: Timed out waiting for AX loaded notification)"
        self.assertTrue(bootstrap_failed_before_tests(timeout))
        self.assertFalse(bootstrap_failed_before_tests("Test Suite 'Selected tests' started.\n" + timeout))
        self.assertTrue(bootstrap_failed_before_tests(message))
        self.assertFalse(bootstrap_failed_before_tests("Test Case '-[App testStudy]' started.\n" + message))
        self.assertFalse(bootstrap_failed_before_tests("Test Suite 'Selected tests' started.\n" + message))
        self.assertFalse(bootstrap_failed_before_tests("XCTAssertTrue failed"))
