#!/usr/bin/env python3
"""Parse a SemVer tag (vM.m.p) and emit versionName and ABI-offset Android versionCodes."""

import re
import sys

SEMVER_RE = re.compile(r"^v?(\d+)\.(\d+)\.(\d+)$")


def parse_semver(tag: str) -> dict[str, str]:
    match = SEMVER_RE.match(tag.strip())
    if not match:
        raise ValueError(f"Invalid SemVer tag '{tag}'. Expected vMAJOR.MINOR.PATCH (e.g. v0.1.0).")
    major, minor, patch = (int(x) for x in match.groups())
    if minor >= 100 or patch >= 100:
        raise ValueError(f"MINOR ({minor}) and PATCH ({patch}) must be < 100 for versionCode encoding.")
    base = major * 100000 + minor * 1000 + patch * 10
    return {
        "version_name": f"{major}.{minor}.{patch}",
        "version_code_base": str(base),
        "version_code_armv7": str(base + 1),
        "version_code_arm64": str(base + 2),
    }


def main() -> int:
    if len(sys.argv) != 2:
        print(f"Usage: {sys.argv[0]} <tag>", file=sys.stderr)
        return 2
    try:
        values = parse_semver(sys.argv[1])
    except ValueError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    for k, v in values.items():
        print(f"{k}={v}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
