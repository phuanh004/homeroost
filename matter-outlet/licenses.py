#!/usr/bin/env python3
"""Prints the license texts of every crate built into the outlet helper."""
import json
import pathlib
import subprocess
import sys

TARGET = "aarch64-apple-darwin"
folder = pathlib.Path(__file__).resolve().parent


def cargo(*arguments):
    return subprocess.run(["cargo", *arguments], cwd=folder, check=True, capture_output=True, text=True).stdout


tree = cargo("tree", "--locked", "--target", TARGET, "-e", "normal", "--prefix", "none", "-f", "{p}")
used = {tuple(line.split()[:2]) for line in tree.splitlines() if line}
packages = json.loads(cargo("metadata", "--locked", "--format-version", "1", "--filter-platform", TARGET))["packages"]
crates_by_text, missing = {}, []
for package in sorted(packages, key=lambda package: package["name"]):
    if (package["name"], "v" + package["version"]) not in used or package["source"] is None:
        continue
    root = pathlib.Path(package["manifest_path"]).parent
    files = sorted(file for file in root.iterdir() if file.is_file() and file.name.upper().startswith(("LICEN", "COPYING", "NOTICE")))
    crate = f"{package['name']} {package['version']} ({package['license']})"
    if not files:
        missing.append(crate + " " + (package["repository"] or ""))
    for file in files:
        crates_by_text.setdefault(file.read_text(errors="replace").strip(), []).append(crate)

print("Open source software in homeroost-outlet\n")
for text, crates in crates_by_text.items():
    print("=" * 78, *crates, "-" * 78, text, "", sep="\n")
if missing:
    print("=" * 78, "No license file in the published crate. See the project page:", *missing, sep="\n")
print(f"{len(used) - 1} crates, {len(missing)} without a license file", file=sys.stderr)
