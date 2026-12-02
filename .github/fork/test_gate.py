#!/usr/bin/env python3
"""Fork release gate (FlowNet, Chav1a/FlowNet).

Passes when the tvOS test run built, ran, and failed no test beyond upstream's known
failures, and when every suite the fork requires ran and passed. Usage:

    test_gate.py first <xcodebuild.log> <Tests.xcresult> <known-failures.txt> <exit status>
                       <retryable-tests.txt> <retry-list-out>
        0: passed. 1: blocked. 3: only verified timing-sensitive upstream tests failed; the
        names are written to <retry-list-out> for one retry of just those tests.
    test_gate.py retry <xcodebuild.log> <Tests.xcresult> <exit status> <retry-list>
        0: every retried test passed. 1: blocked.
"""
import json
import os
import re
import subprocess
import sys

REQUIRED_SUITES = [
    "BuiltInUsenetProtocolTests",
    "BuiltInUsenetPhoneAPITests",
    "BuiltInUsenetProfileBindingTests",
    "BuiltInUsenetProfileCleanupTests",
    "StreamRankingTests",
    # Upstream's Swift NNTP engine (UsenetTests.swift), which built-in Usenet streams through.
    "UsenetCoreTests",
    "UsenetNZBTests",
    "UsenetFormatTests",
    "UsenetSourceTests",
    "UsenetLayoutTests",
    "UsenetServerTests",
    "UsenetPoolTests",
    # FlowNet: the update check follows FlowNet's own releases.
    "FlowNetReleaseTests",
    "FlowNetEmptyHomeTests",
    "FlowNetHomeAddonRemovalTests",
    "FlowNetAddonToggleTests",
    "FlowNetIdentityTests",
    # FlowNet: independent local profiles (Main protected, unique ids, full deletion), the one-time
    # clean slate, App Style.
    "FlowNetProfileTests",
    # FlowNet: a deleted profile's data can't come back (retired ids, guarded writes, launch sweep).
    "FlowNetProfileRetirementTests",
    "FlowNetFreshStartTests",
    "FlowNetBrandingTests",
    "FlowNetBuiltInUsenetDiscoveryTests",
    "FlowNetNewznabCloudSyncTests",
    "FlowNetPhonePageSecurityTests",
    # FlowNet: the removed integrations stay removed (FORK.md, "Removed integrations").
    "FlowNetRemovedIntegrationsTests",
    # Torrent and debrid sources from add-ons are recognised (and left unplayable); Usenet
    # releases share DebridVideo's sample and video-file checks. DebridStreamPresentationTests
    # was removed with the debrid presentation code it tested (2026-11-30, FORK.md).
    "DebridVideoTests",
    "TorrentStreamTests",
]


def known_failures(path):
    with open(path, encoding="utf-8") as handle:
        return {line.strip() for line in handle if line.strip() and not line.startswith("#")}


def failing_from_log(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as handle:
            text = handle.read()
    except FileNotFoundError:
        return None, ""
    block = text.split("Failing tests:", 1)
    failing = set()
    if len(block) == 2:
        for line in block[1].splitlines():
            match = re.match(r"^\s+([A-Za-z0-9_]+\.[A-Za-z0-9_]+\(\))\s*$", line)
            if match:
                failing.add(match.group(1))
            elif line.strip().startswith("**"):
                break
    return failing, text


def tests_from_result(bundle):
    """Every test's identifier and result, from the result bundle."""
    try:
        output = subprocess.run(
            ["xcrun", "xcresulttool", "get", "test-results", "tests", "--path", bundle, "--format", "json"],
            check=True, capture_output=True, text=True).stdout
    except (OSError, subprocess.CalledProcessError) as error:
        print(f"::warning::Could not read the result bundle: {error}")
        return None
    results = {}

    def walk(node, suite=None):
        kind = node.get("nodeType")
        name = node.get("name", "")
        if kind == "Test Suite":
            suite = name
        if kind == "Test Case":
            results[f"{suite}.{name}"] = node.get("result", "")
        for child in node.get("children", []):
            walk(child, suite)

    for node in json.loads(output).get("testNodes", []):
        walk(node)
    return results


def required_suite_verdict(suite, results):
    """Whether a required suite passed, with its line for the log. A suite passes only when it ran,
    failed nothing, and executed at least one passing test: skips are reported, and a suite whose
    every test was skipped (or that ran nothing) blocks."""
    cases = [result for name, result in results.items() if name.startswith(suite + ".")]
    if not cases:
        return False, f"Required suite {suite} did not run."
    passed = cases.count("Passed")
    failed = cases.count("Failed")
    skipped = cases.count("Skipped")
    other = len(cases) - passed - failed - skipped
    counts = f"{passed} passed, {failed} failed, {skipped} skipped" + (f", {other} other" if other else "")
    if failed:
        return False, f"Required suite {suite} has failures ({counts})."
    if passed == 0:
        return False, f"Required suite {suite} passed no test ({counts})."
    return True, f"{suite}: {passed} of {len(cases)} passed ({counts})"


def summary(line):
    path = os.environ.get("GITHUB_STEP_SUMMARY")
    if path:
        with open(path, "a", encoding="utf-8") as handle:
            handle.write(line + "\n")


def verify_retry(log, bundle, status, names_path):
    """The retried tests, run on their own once: each must pass, or the release is blocked."""
    names = sorted(known_failures(names_path))
    failing, text = failing_from_log(log)
    results = tests_from_result(bundle) or {}
    if failing is None or (status != "0" and not failing and "Testing started" not in text):
        print("::error::The retry did not build or run.")
        summary("- Retry did not build or run: **blocked**")
        return 1
    ok = True
    for name in names:
        passed = results.get(name) == "Passed" and name not in failing
        summary(f"- Retry of `{name}`: {'passed' if passed else '**failed again, blocked**'}")
        if passed:
            print(f"::warning::Timing-sensitive upstream test passed on its one retry: {name}")
        else:
            ok = False
            print(f"::error::Failed again on retry: {name}")
    return 0 if ok else 1


def main():
    if sys.argv[1:2] == ["retry"]:
        return verify_retry(*sys.argv[2:6])
    retryable, retry_out = set(), None
    if sys.argv[1:2] == ["first"]:
        log, bundle, known_path, status, retryable_path, retry_out = sys.argv[2:8]
        retryable = known_failures(retryable_path)
    else:
        log, bundle, known_path, status = sys.argv[1:5]
    known = known_failures(known_path)
    failing, text = failing_from_log(log)
    results = tests_from_result(bundle)
    if failing is None or (status != "0" and not failing and "Testing started" not in text):
        print("::error::The tests did not build or run. See xcodebuild.log in the test-results artifact.")
        summary("- Tests did not build or run: **blocked**")
        return 1
    if results:
        failing |= {name for name, result in results.items() if result == "Failed"}
    unexpected = sorted(failing - known)
    fixed = sorted(known - failing)
    print(f"Failing tests: {len(failing)} ({len(failing & known)} known upstream failures)")
    for name in fixed:
        print(f"::notice::Known upstream failure now passes, remove it from the list: {name}")
    summary(f"### Test gate\n- Failing tests: {len(failing)} ({len(failing & known)} of the {len(known)} documented upstream failures)")
    ok = True
    to_retry = [name for name in unexpected if name in retryable]
    blocking = [name for name in unexpected if name not in retryable]
    for name in blocking:
        ok = False
        print(f"::error::Unexpected failing test: {name}")
        summary(f"- Unexpected failure `{name}`: **blocked** (not a verified timing-sensitive test)")
    for name in to_retry:
        print(f"::warning::Verified timing-sensitive upstream test failed; it gets one retry: {name}")
        summary(f"- Initial failure `{name}`: verified timing-sensitive, retried once")
    if status != "0" and not failing:
        ok = False
        print("::error::xcodebuild failed without a failing test (a build or runner error).")
    if results is None:
        ok = False
        print("::error::No per-test results; the required suites cannot be confirmed.")
    else:
        for suite in REQUIRED_SUITES:
            passed, line = required_suite_verdict(suite, results)
            if passed:
                print(line)
                summary(f"- {line}")
            else:
                ok = False
                print(f"::error::{line}")
                summary(f"- {line} **blocked**")
    if not ok:
        return 1
    if to_retry:
        # Only these tests run again, once; anything else already blocked above.
        with open(retry_out, "w", encoding="utf-8") as handle:
            handle.write("\n".join(to_retry) + "\n")
        return 3
    return 0


if __name__ == "__main__":
    sys.exit(main())
