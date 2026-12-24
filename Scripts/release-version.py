"""Emit a GitHub Actions output only for a newer, untagged Reelflow version."""
import plistlib
import re
import subprocess
import sys


def parse(version):
    if not re.fullmatch(r"(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}", version):
        sys.exit(f"Invalid release version {version!r}")
    return tuple(map(int, version.split(".")))


with open("Info.plist", "rb") as stream:
    version = plistlib.load(stream)["CFBundleShortVersionString"]
latest = sys.argv[1].removeprefix("v")
if parse(version) <= parse(latest):
    print(f"Skipping {version}. Latest release is {latest}.", file=sys.stderr)
    sys.exit(0)

tag = f"v{version}"
if subprocess.check_output(["git", "tag", "--list", tag]).strip():
    sys.exit(f"{tag} already exists. Check the tag before publishing.")
print(f"version={version}")
