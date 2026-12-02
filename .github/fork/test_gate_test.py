#!/usr/bin/env python3
"""Focused tests of the fork's release gate (test_gate.py), without building the app.

Run: python3 -m unittest discover -s .github/fork -p 'test_gate_test.py'

The scenarios here fail on purpose. The gate's output is captured (`self.output`) rather than
printed, so its `::error::` workflow commands for these synthetic failures are checked by the
assertions and never become real error annotations on the CI run.
"""
import contextlib
import io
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
        return self.gate(["first", self.log(failing, started), "bundle", self.known, status,
                          self.retryable, self.retry_list])

    def retry(self, outcome, status):
        self.results = {RETRYABLE: outcome}
        log = self.log([RETRYABLE] if outcome == "Failed" else [])
        return self.gate(["retry", log, "bundle", status, self.retry_list])

    def gate(self, args):
        """Runs the gate with its output captured in `self.output` (see the module docstring)."""
        test_gate.sys.argv = ["test_gate.py"] + args
        captured = io.StringIO()
        with contextlib.redirect_stdout(captured):
            code = test_gate.main()
        self.output = captured.getvalue()
        return code

    def summary_text(self):
        with open(self.summary, encoding="utf-8") as handle:
            return handle.read()

    def test_only_known_failures_pass(self):
        self.assertEqual(self.first([KNOWN]), 0)
        self.assertNotIn("::error::", self.output)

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
        self.assertIn("::error::Failed again on retry: " + RETRYABLE, self.output)

    def test_a_retry_that_did_not_run_blocks(self):
        self.assertEqual(self.first([RETRYABLE]), 3)
        self.results = {}
        log = self.log([], started=False)
        self.assertEqual(self.gate(["retry", log, "bundle", "65", self.retry_list]), 1)
        self.assertIn("::error::The retry did not build or run.", self.output)

    def test_an_unlisted_failure_blocks_without_retry(self):
        self.assertEqual(self.first([OTHER, RETRYABLE]), 1)
        self.assertFalse(os.path.exists(self.retry_list))
        self.assertIn("::error::Unexpected failing test: " + OTHER, self.output)

    def test_a_required_suite_failure_blocks_even_with_a_retryable_failure(self):
        self.assertEqual(self.first([RETRYABLE], results=required_results("BuiltInUsenetProtocolTests")), 1)
        self.assertIn("::error::Required suite BuiltInUsenetProtocolTests has failures (0 passed, 1 failed, 0 skipped).",
                      self.output)

    def test_a_required_suite_whose_every_test_was_skipped_blocks(self):
        results = required_results()
        results["FlowNetProfileTests.testA()"] = "Skipped"
        results["FlowNetProfileTests.testB()"] = "Skipped"
        self.assertEqual(self.first([], status="0", results=results), 1)
        self.assertIn("::error::Required suite FlowNetProfileTests passed no test (0 passed, 0 failed, 2 skipped).",
                      self.output)

    def test_a_required_suite_that_ran_nothing_that_passed_blocks(self):
        results = required_results()
        results["FlowNetProfileTests.testA()"] = "Expected Failure"
        self.assertEqual(self.first([], status="0", results=results), 1)
        self.assertIn("::error::Required suite FlowNetProfileTests passed no test (0 passed, 0 failed, 0 skipped, 1 other).",
                      self.output)

    def test_an_environmental_skip_beside_passing_tests_passes_and_is_reported(self):
        results = required_results()
        results["FlowNetProfileTests.testSystemKeychain()"] = "Skipped"
        self.assertEqual(self.first([], status="0", results=results), 0)
        self.assertIn("FlowNetProfileTests: 1 of 2 passed (1 passed, 0 failed, 1 skipped)", self.output)
        self.assertIn("FlowNetProfileTests: 1 of 2 passed (1 passed, 0 failed, 1 skipped)", self.summary_text())

    def test_a_skip_never_hides_a_failure(self):
        results = required_results("FlowNetProfileTests")
        results["FlowNetProfileTests.testB()"] = "Skipped"
        results["FlowNetProfileTests.testC()"] = "Passed"
        self.assertEqual(self.first([], status="65", results=results), 1)
        self.assertIn("::error::Required suite FlowNetProfileTests has failures (1 passed, 1 failed, 1 skipped).",
                      self.output)

    def test_a_missing_required_suite_blocks(self):
        results = required_results()
        del results["StreamRankingTests.testA()"]
        self.assertEqual(self.first([], status="0", results=results), 1)
        self.assertIn("::error::Required suite StreamRankingTests did not run.", self.output)

    def test_an_empty_known_list_passes_a_clean_run(self):
        self.known = self.write("known.txt", "# comment only\n")
        self.assertEqual(self.first([], status="0"), 0)
        self.assertNotIn("::error::", self.output)

    def test_an_empty_known_list_blocks_any_failure(self):
        self.known = self.write("known.txt", "# comment only\n")
        self.assertEqual(self.first([KNOWN], status="65"), 1)
        self.assertIn("::error::Unexpected failing test: " + KNOWN, self.output)

    def test_the_repositorys_known_list_is_empty(self):
        path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "known-upstream-test-failures.txt")
        self.assertEqual(test_gate.known_failures(path), set())

    def test_a_compile_failure_blocks(self):
        self.assertEqual(self.first([], status="65", started=False, results={}), 1)
        self.assertIn("::error::The tests did not build or run.", self.output)


if __name__ == "__main__":
    unittest.main()
