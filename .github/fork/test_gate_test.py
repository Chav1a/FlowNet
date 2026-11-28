#!/usr/bin/env python3
"""Focused tests of the fork's release gate (test_gate.py), without building the app.

Run: python3 -m unittest discover -s .github/fork -p 'test_gate_test.py'
"""
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_gate  # noqa: E402

KNOWN = "UpstreamTests.testKnown()"
RETRYABLE = "AtvloadlyServiceTests.testCountdownInstallsOncePerVersion()"
OTHER = "SomeUpstreamTests.testNew()"


def required_results(failed_suite=None):
    results = {}
    for suite in test_gate.REQUIRED_SUITES:
        results[f"{suite}.testA()"] = "Failed" if suite == failed_suite else "Passed"
    return results


class GateTests(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.summary = os.path.join(self.dir, "summary.md")
        os.environ["GITHUB_STEP_SUMMARY"] = self.summary
        self.known = self.write("known.txt", "# comment\n" + KNOWN + "\n")
        self.retryable = self.write("retryable.txt", "# comment\n" + RETRYABLE + "\n")
        self.retry_list = os.path.join(self.dir, "retry-list")
        self.results = {}
        test_gate.tests_from_result = lambda bundle: dict(self.results)

    def write(self, name, text):
        path = os.path.join(self.dir, name)
        with open(path, "w", encoding="utf-8") as handle:
            handle.write(text)
        return path

    def log(self, failing, started=True):
        lines = (["Testing started"] if started else ["error: compile failed"])
        if failing:
            lines += ["Failing tests:"] + ["\t" + name for name in failing] + ["", "** TEST FAILED **"]
        return self.write("xcodebuild.log", "\n".join(lines) + "\n")

    def first(self, failing, status="65", started=True, results=None):
        self.results = results if results is not None else required_results()
        for name in failing:
            self.results[name] = "Failed"
        test_gate.sys.argv = ["test_gate.py", "first", self.log(failing, started), "bundle", self.known, status,
                              self.retryable, self.retry_list]
        return test_gate.main()

    def retry(self, outcome, status):
        self.results = {RETRYABLE: outcome}
        log = self.log([RETRYABLE] if outcome == "Failed" else [])
        test_gate.sys.argv = ["test_gate.py", "retry", log, "bundle", status, self.retry_list]
        return test_gate.main()

    def summary_text(self):
        with open(self.summary, encoding="utf-8") as handle:
            return handle.read()

    def test_only_known_failures_pass(self):
        self.assertEqual(self.first([KNOWN]), 0)

    def test_a_permitted_retry_that_passes_lets_the_gate_pass(self):
        self.assertEqual(self.first([KNOWN, RETRYABLE]), 3)
        with open(self.retry_list, encoding="utf-8") as handle:
            self.assertEqual(handle.read().split(), [RETRYABLE])
        self.assertEqual(self.retry("Passed", "0"), 0)
        text = self.summary_text()
        self.assertIn("Initial failure `" + RETRYABLE + "`", text)
        self.assertIn("Retry of `" + RETRYABLE + "`: passed", text)

    def test_a_permitted_retry_that_fails_again_blocks(self):
        self.assertEqual(self.first([RETRYABLE]), 3)
        self.assertEqual(self.retry("Failed", "65"), 1)
        self.assertIn("failed again, blocked", self.summary_text())

    def test_a_retry_that_did_not_run_blocks(self):
        self.assertEqual(self.first([RETRYABLE]), 3)
        self.results = {}
        log = self.log([], started=False)
        test_gate.sys.argv = ["test_gate.py", "retry", log, "bundle", "65", self.retry_list]
        self.assertEqual(test_gate.main(), 1)

    def test_an_unlisted_failure_blocks_without_retry(self):
        self.assertEqual(self.first([OTHER, RETRYABLE]), 1)
        self.assertFalse(os.path.exists(self.retry_list))

    def test_a_required_suite_failure_blocks_even_with_a_retryable_failure(self):
        self.assertEqual(self.first([RETRYABLE], results=required_results("BuiltInUsenetProtocolTests")), 1)

    def test_a_missing_required_suite_blocks(self):
        results = required_results()
        del results["StreamRankingTests.testA()"]
        self.assertEqual(self.first([], status="0", results=results), 1)

    def test_a_compile_failure_blocks(self):
        self.assertEqual(self.first([], status="65", started=False, results={}), 1)


if __name__ == "__main__":
    unittest.main()
