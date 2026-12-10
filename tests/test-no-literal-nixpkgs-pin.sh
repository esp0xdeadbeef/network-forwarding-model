#!/usr/bin/env bash
set -euo pipefail
# GAMP-ID: RTM-GUARD-NFM-PINNED-NIXPKGS-001
# GAMP-SCOPE: runner-only; not SMT acceptance evidence
#
# A test or harness command must resolve nixpkgs through the flake pin, never
# through a literal revision. Run 45967277427 failed
# FS-171-HDS-010-SDS-010-SMS-010 because the case asked Nix for
# `github:NixOS/nixpkgs/0182a361...`, a revision the warm step never
# materialised:
#
#   unpacking 'github:NixOS/nixpkgs/0182a361...' into the Git cache...
#   error: Failed to open archive (... Could not resolve host: github.com)
#
# The owning fix uses `(builtins.getFlake ("path:" + repoRoot)).inputs.nixpkgs`
# so the evaluation reaches the nixpkgs the cache already warmed. This guard
# keeps that rule from regressing when a test is rewritten or restored.
#
# Comments are ignored: they may cite a historical revision as evidence, and a
# comment cannot trigger a fetch. Only executable source is scanned.

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
self="tests/test-no-literal-nixpkgs-pin.sh"

python3 - "${repo_root}" "${self}" <<'PY'
import pathlib
import re
import subprocess
import sys

repo_root = pathlib.Path(sys.argv[1])
self_path = sys.argv[2]

SCAN_PREFIXES = (
    ".github/",
    "tests/",
    "scripts/",
    "implementation/",
    "compiler-input/",
    "lib/",
)
SCAN_FILES = {"flake.nix", "default.nix", "run-all-tests.sh"}

# A revision is at least 7 hex characters. The lookahead rejects an abbreviated
# citation such as `0182a361...` only when the whole sequence is followed by an
# ellipsis; a real full revision ends at a quote, space, or punctuation.
PIN = re.compile(
    r'(?:github:NixOS/nixpkgs/|(?:https?://)?github\.com/NixOS/nixpkgs/archive/)'
    r'([0-9a-fA-F]{7,})(?![0-9a-fA-F]|\.\.\.)'
)

paths = [
    p.decode("utf-8", "surrogateescape")
    for p in subprocess.check_output(
        ["git", "-C", str(repo_root), "ls-files", "-z"]
    ).split(b"\0")
    if p
]

bad = []
for path in paths:
    if path == self_path:
        continue
    if path not in SCAN_FILES and not path.startswith(SCAN_PREFIXES):
        continue
    if path.endswith(".lock"):
        continue
    full = repo_root / path
    try:
        data = full.read_bytes()
    except OSError:
        continue
    if b"\0" in data:
        continue
    for lineno, line in enumerate(data.decode("utf-8", "replace").splitlines(), 1):
        stripped = line.lstrip()
        if stripped.startswith("#") or stripped.startswith("//"):
            continue
        if PIN.search(line):
            bad.append((path, lineno, line.strip()))

if bad:
    for path, lineno, line in bad:
        print(
            f"FAIL no-literal-nixpkgs-pin: {path}:{lineno}: {line}",
            file=sys.stderr,
        )
    print(
        "FAIL no-literal-nixpkgs-pin: resolve nixpkgs through the flake pin "
        '(`(builtins.getFlake ("path:" + repoRoot)).inputs.nixpkgs`) so the '
        "warmed store can satisfy the evaluation offline.",
        file=sys.stderr,
    )
    sys.exit(1)

print(f"PASS {len(paths)} tracked path(s) scanned; no executable literal nixpkgs pin")
PY
