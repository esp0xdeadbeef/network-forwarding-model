#!/usr/bin/env bash
set -euo pipefail
# GAMP-SCOPE: repository hygiene; the private-name guard must scan siblings
#
# The guard scans each public checkout's published tree with
# `git ls-files`, so the search must run in that checkout. Running `rg` in the
# caller's directory makes every sibling path relative to the wrong tree;
# `--no-messages` hides the misses and the guard reports PASS after reading only
# its own repository. This regression builds a scratch workspace with one
# sibling whose tracked file contains the name and requires the guard to
# reject it. The name is assembled at runtime, never spelled here.

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
guard="${repo_root}/tests/FS-180-HDS-010-SDS-010-SMS-010-no-private-mirror-reference.sh"

tmp_dir="$(mktemp -d)"
trap 'rm -rf "${tmp_dir}"' EXIT

root="${tmp_dir}/network-forwarding-model"
sibling="${tmp_dir}/network-sibling"
mkdir -p "${root}" "${sibling}"
git -C "${sibling}" init --quiet
git -C "${sibling}" config user.email "test@example.invalid"
git -C "${sibling}" config user.name "Test"

private_name() {
  printf '%s-%s' "$1" "$2"
}
forbidden="$(private_name network codex-agent)"

run_guard() {
  SMS_TEST_REPO_ROOT="${root}" NETWORK_WORKSPACE_ROOT="${tmp_dir}" \
    bash "${guard}"
}

# Positive control: the same scratch workspace without the name passes, so a
# failure below is the sibling hit and not the fixture setup.
if ! run_guard >/dev/null 2>&1; then
  echo "FAIL sibling-scope: the guard rejected a clean scratch workspace" >&2
  exit 1
fi

printf '# %s\n' "${forbidden}" >"${sibling}/tracked-note.txt"
git -C "${sibling}" add tracked-note.txt
git -C "${sibling}" commit --quiet -m "fixture: a tracked private reference"

set +e
out="$(run_guard 2>&1)"
status=$?
set -e

if ((status == 0)); then
  echo "FAIL sibling-scope: the guard passed while a tracked sibling file named the private repository" >&2
  exit 1
fi
if ! grep -qF "PRIVATE_REFERENCE: network-sibling/tracked-note.txt" <<<"${out}"; then
  echo "FAIL sibling-scope: the guard failed but did not name the sibling file" >&2
  printf '%s\n' "${out}" >&2
  exit 1
fi

echo "PASS no-private-mirror-reference scans sibling tracked trees"
