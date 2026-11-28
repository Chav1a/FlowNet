#!/usr/bin/env python3
"""Every Swift package the build resolved must be accounted for in THIRD_PARTY_NOTICES.md.

    check_package_notices.py <Package.resolved> <THIRD_PARTY_NOTICES.md>

Prints each resolved package with its version and revision (the record of what was built) and
fails when a package identity doesn't appear in the notices, either among the components the app
includes or in the list of packages resolved for the build but not included. An upstream
dependency change therefore stops the release until its license is reviewed and noted.
"""
import json
import re
import sys


def resolved_pins(path):
    with open(path, encoding="utf-8") as handle:
        data = json.load(handle)
    pins = data.get("pins") or data.get("object", {}).get("pins", [])
    result = []
    for pin in pins:
        identity = (pin.get("identity") or pin.get("package") or "").lower()
        state = pin.get("state", {})
        result.append((identity, pin.get("location") or pin.get("repositoryURL", ""),
                       state.get("version") or state.get("branch") or "", state.get("revision", "")))
    return sorted(result)


def main(argv):
    if len(argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    pins = resolved_pins(argv[1])
    if not pins or any(not identity or not location or not re.fullmatch(r"[0-9a-f]{40}", revision)
                       for identity, location, _, revision in pins):
        print("::error::Package.resolved has missing or incomplete source pins", file=sys.stderr)
        return 1
    with open(argv[2], encoding="utf-8") as handle:
        notices = handle.read().lower()
    missing = []
    for identity, location, version, revision in pins:
        print(f"{identity} {version} {revision} {location}")
        if not re.search(r"(?<![a-z0-9-])" + re.escape(identity) + r"(?![a-z0-9-])", notices):
            missing.append(identity)
    if missing:
        print(f"::error::Resolved packages not in THIRD_PARTY_NOTICES.md: {', '.join(missing)}. "
              "Review their licenses and add them (FORK.md, \"License compliance\").", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
