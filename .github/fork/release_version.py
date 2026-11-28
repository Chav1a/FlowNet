#!/usr/bin/env python3
"""FlowNet TV release versions, independent of upstream NuvioTVOS.

FlowNet TV publishes semantic versions `vX.Y.Z` (marketing version `X.Y.Z`) with integer build
numbers that only go up. Each release records its identity in a hidden marker in its notes:

    <!-- flownet-release version=1.0.0 build=100 upstream=tvos-beta-3.5.4 upstream_commit=<sha> source=<sha> -->

so the next release can be planned from the published releases alone, and every release names
the upstream release and commit it was built from. Usage:

    release_version.py plan <releases.json> <existing-tags.txt> <bump> [<explicit version>]
        bump: patch (default for automatic releases), minor or major.
        Prints key=value lines: version, tag, build, previous_version, previous_tag, previous_source.
    release_version.py marker <version> <build> <upstream tag> <upstream commit> <source commit>
        Prints the marker line for the release notes.

Only tags `vX.Y.Z` are FlowNet TV releases. Upstream tags (`tvos-beta-…`) and the former fork's
tags (`…-usenet.N`) are never read as FlowNet TV versions.
"""
import json
import re
import sys

FIRST_VERSION = (1, 0, 0)
# Above the last NuvioTVOS fork build (85.3) and upstream's 85, so it sorts after anything installed
# before; then +1 for every release.
FIRST_BUILD = 100
TAG = re.compile(r"^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$")
VERSION = re.compile(r"^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$")
MARKER = re.compile(r"<!--\s*flownet-release\s+([^>]*?)\s*-->")


class PlanError(Exception):
    pass


def parse_version(text):
    match = VERSION.match(text or "")
    if not match:
        raise PlanError(f"Not a semantic version X.Y.Z: {text!r}")
    return tuple(int(part) for part in match.groups())


def tag_version(tag):
    match = TAG.match(tag or "")
    return tuple(int(part) for part in match.groups()) if match else None


def format_version(version):
    return ".".join(str(part) for part in version)


def marker_fields(body):
    match = MARKER.search(body or "")
    if not match:
        return {}
    return dict(item.split("=", 1) for item in match.group(1).split() if "=" in item)


def published(releases):
    """FlowNet TV releases: (version, build or None, tag, source commit or None)."""
    result = []
    for release in releases:
        version = tag_version(release.get("tag_name", ""))
        if version is None:
            continue
        fields = marker_fields(release.get("body", ""))
        build = fields.get("build")
        if fields.get("version") not in (None, format_version(version)):
            raise PlanError(f"Release {release['tag_name']} records version {fields['version']}")
        result.append((version, int(build) if build and build.isdigit() else None,
                       release["tag_name"], fields.get("source")))
    return sorted(result)


def bumped(version, bump):
    major, minor, patch = version
    if bump == "major":
        return (major + 1, 0, 0)
    if bump == "minor":
        return (major, minor + 1, 0)
    if bump == "patch":
        return (major, minor, patch + 1)
    raise PlanError(f"Unknown bump {bump!r}; use patch, minor or major")


def plan(releases, existing_tags, bump="patch", explicit=""):
    releases = published(releases)
    tag_versions = [v for v in (tag_version(t) for t in existing_tags) if v is not None]
    latest = max([r[0] for r in releases] + tag_versions, default=None)

    if explicit:
        version = parse_version(explicit)
    elif latest is None:
        version = FIRST_VERSION
    else:
        version = bumped(latest, bump)
    if latest is not None and version <= latest:
        raise PlanError(f"Version {format_version(version)} is not above the latest release {format_version(latest)}")
    if version < FIRST_VERSION:
        raise PlanError("FlowNet TV versions start at 1.0.0")

    tag = "v" + format_version(version)
    if tag in existing_tags or any(r[2] == tag for r in releases):
        raise PlanError(f"Tag {tag} already exists")

    builds = [r[1] for r in releases if r[1] is not None]
    if releases and not builds:
        raise PlanError("No published release records its build number; refusing to guess")
    build = max([FIRST_BUILD - 1] + builds) + 1

    previous = releases[-1] if releases else None
    return {
        "version": format_version(version),
        "tag": tag,
        "build": str(build),
        "previous_version": format_version(previous[0]) if previous else "",
        "previous_tag": previous[2] if previous else "",
        "previous_source": (previous[3] or "") if previous else "",
    }


def marker(version, build, upstream_tag, upstream_commit, source):
    parse_version(version)
    if not build.isdigit():
        raise PlanError(f"Build must be an integer: {build!r}")
    return (f"<!-- flownet-release version={version} build={build} upstream={upstream_tag} "
            f"upstream_commit={upstream_commit} source={source} -->")


def main(argv):
    try:
        if len(argv) >= 4 and argv[1] == "plan":
            with open(argv[2], encoding="utf-8") as handle:
                releases = json.load(handle)
            with open(argv[3], encoding="utf-8") as handle:
                tags = [line.strip() for line in handle if line.strip()]
            bump = argv[4] if len(argv) > 4 and argv[4] else "patch"
            explicit = argv[5] if len(argv) > 5 else ""
            for key, value in plan(releases, tags, bump, explicit).items():
                print(f"{key}={value}")
            return 0
        if len(argv) == 7 and argv[1] == "marker":
            print(marker(*argv[2:7]))
            return 0
    except PlanError as error:
        print(f"::error::{error}", file=sys.stderr)
        return 1
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
