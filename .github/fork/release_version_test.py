#!/usr/bin/env python3
"""Tests for FlowNet's independent release versions (release_version.py)."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import release_version as rv  # noqa: E402


def release(tag, build=None, source="abc1234", version=None):
    body = "Notes"
    if build is not None:
        body += "\n" + rv.marker(version or tag[1:], str(build), source)
    return {"tag_name": tag, "body": body}


# The marker of the published v1.0.0 release, as written (with its NuvioTVOS base).
V1_0_0 = {"tag_name": "v1.0.0", "body": "Notes\n<!-- flownet-release version=1.0.0 build=100 "
          "upstream=tvos-beta-3.5.4 upstream_commit=ce4a9edfdc1126d21c17faa66fddace88410cdf6 "
          "source=7274c691ca03f02a07b8017f42f8c52ce7e61a04 -->"}


class PlanTests(unittest.TestCase):
    def test_first_release_is_1_0_0_build_100(self):
        result = rv.plan([], [])
        self.assertEqual((result["version"], result["tag"], result["build"]), ("1.0.0", "v1.0.0", "100"))
        self.assertEqual(result["previous_tag"], "")

    def test_first_build_is_above_the_last_nuviotvos_build(self):
        # The previous app was 3.5.4 (85.3); CFBundleVersion compares numerically, component by component.
        self.assertGreater((rv.FIRST_BUILD,), (85, 3))

    def test_default_release_bumps_patch_and_build(self):
        result = rv.plan([release("v1.0.0", 100, source="5e1e5e1")], ["v1.0.0"])
        self.assertEqual((result["version"], result["build"]), ("1.0.1", "101"))
        self.assertEqual((result["previous_tag"], result["previous_source"]), ("v1.0.0", "5e1e5e1"))

    def test_the_published_v1_0_0_plans_1_0_1_build_101(self):
        result = rv.plan([V1_0_0], ["v1.0.0"])
        self.assertEqual((result["version"], result["tag"], result["build"]), ("1.0.1", "v1.0.1", "101"))
        self.assertEqual((result["previous_tag"], result["previous_source"]),
                         ("v1.0.0", "7274c691ca03f02a07b8017f42f8c52ce7e61a04"))
        self.assertEqual(rv.plan([V1_0_0], ["v1.0.0"], "minor")["version"], "1.1.0")
        self.assertEqual(rv.plan([V1_0_0, release("v1.0.1", 101)], ["v1.0.0", "v1.0.1"])["build"], "102")

    def test_minor_and_major_bumps(self):
        releases = [release("v1.0.0", 100), release("v1.0.3", 103)]
        self.assertEqual(rv.plan(releases, [], "minor")["version"], "1.1.0")
        self.assertEqual(rv.plan(releases, [], "major")["version"], "2.0.0")
        self.assertEqual(rv.plan(releases, [], "major")["build"], "104")

    def test_explicit_version_must_be_higher(self):
        releases = [release("v1.2.0", 110)]
        self.assertEqual(rv.plan(releases, [], explicit="1.3.0")["version"], "1.3.0")
        with self.assertRaises(rv.PlanError):
            rv.plan(releases, [], explicit="1.2.0")
        with self.assertRaises(rv.PlanError):
            rv.plan(releases, [], explicit="1.1.9")
        with self.assertRaises(rv.PlanError):
            rv.plan(releases, [], explicit="1.3")

    def test_upstream_and_former_fork_tags_are_never_flownet_versions(self):
        upstream = [{"tag_name": "tvos-beta-3.5.4", "body": ""},
                    {"tag_name": "tvos-beta-3.5.4-usenet.3", "body": ""},
                    {"tag_name": "3.5.5", "body": ""}]
        result = rv.plan(upstream, ["tvos-beta-3.5.4", "tvos-beta-3.5.4-usenet.3"])
        self.assertEqual((result["version"], result["build"]), ("1.0.0", "100"))

    def test_existing_tag_without_release_blocks_reuse_and_raises_the_floor(self):
        # A tag pushed without a release (for example a failed publish) is never reused.
        result = rv.plan([release("v1.0.0", 100)], ["v1.0.0", "v1.0.1"])
        self.assertEqual(result["version"], "1.0.2")
        with self.assertRaises(rv.PlanError):
            rv.plan([release("v1.0.0", 100)], ["v1.0.1"], explicit="1.0.1")

    def test_builds_only_go_up_even_out_of_order(self):
        releases = [release("v1.0.0", 100), release("v1.1.0", 120), release("v1.0.5", 105)]
        self.assertEqual(rv.plan(releases, [])["build"], "121")
        self.assertEqual(rv.plan(releases, [])["version"], "1.1.1")

    def test_release_without_a_build_record_is_refused(self):
        with self.assertRaises(rv.PlanError):
            rv.plan([release("v1.0.0")], [])

    def test_marker_must_match_its_tag(self):
        with self.assertRaises(rv.PlanError):
            rv.plan([release("v1.0.1", 101, version="1.0.2")], [])

    def test_marker_records_version_build_and_source(self):
        line = rv.marker("1.0.1", "101", "deadbeef")
        self.assertEqual(line, "<!-- flownet-release version=1.0.1 build=101 source=deadbeef -->")
        fields = rv.marker_fields("text\n" + line)
        self.assertEqual(fields, {"version": "1.0.1", "build": "101", "source": "deadbeef"})
        with self.assertRaises(rv.PlanError):
            rv.marker("1.0.0", "85.3", "deadbeef")
        with self.assertRaises(rv.PlanError):
            rv.marker("1.0.0", "100", "main")

    def test_v1_0_0_marker_with_its_nuviotvos_base_still_reads(self):
        fields = rv.marker_fields(V1_0_0["body"])
        self.assertEqual((fields["version"], fields["build"], fields["source"]),
                         ("1.0.0", "100", "7274c691ca03f02a07b8017f42f8c52ce7e61a04"))

    def test_release_names_agree(self):
        result = rv.plan([], [])
        version = result["version"]
        self.assertEqual(result["tag"], f"v{version}")
        self.assertEqual(f"FlowNet-tvOS-{version}-unsigned.ipa", "FlowNet-tvOS-1.0.0-unsigned.ipa")


if __name__ == "__main__":
    unittest.main()
