#!/usr/bin/env bash
set -euo pipefail
# GAMP-ID: RTM-GUARD-NFM-FLAKE-ARCHIVE-OFFLINE-001
# GAMP-SCOPE: runner-only; not SMT acceptance evidence
#
# `--override-input` is a path INPUT, not the flake being asked about. The
# offline archive helper must answer for the main ref even when the override
# comes after it, in either spelling. Otherwise a test that overrides an input
# gets an answer for the override checkout -- and a path override is exactly
# the evaluation that can refresh a lock file.
#
# No nix process is needed: the helper resolves lock inputs from sibling
# checkouts, so this stays a fast, offline structural test.

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
helper="${repo_root}/tests/lib/bin/flake-archive-offline"

tmp_dir="$(mktemp -d)"
trap 'rm -rf "${tmp_dir}"' EXIT

main="${tmp_dir}/network-compiler"
override="${tmp_dir}/network-override"
sibling="${tmp_dir}/network-sibling"
mkdir -p "${main}" "${override}" "${sibling}"
touch "${main}/flake.nix" "${override}/flake.nix" "${sibling}/flake.nix"
cat >"${main}/flake.lock" <<'JSON'
{"nodes":{"root":{"inputs":{"network-sibling":"network-sibling"}},"network-sibling":{"locked":{"type":"path","path":"./network-sibling"}}},"root":"root","version":7}
JSON

check() {
  local label="$1"
  shift
  local out
  out="$("${helper}" --json "path:${main}" "$@")"
  if ! jq -e --arg root "${main}" --arg sibling "${sibling}" \
      '.path == $root and .inputs["network-sibling"].path == $sibling' \
      <<<"${out}" >/dev/null; then
    echo "FAIL ${label}: helper answered for the wrong flake" >&2
    printf '%s\n' "${out}" >&2
    exit 1
  fi
}

check "override after the main ref, --override-input=name" \
  --override-input=network-override "path:${override}"
check "override after the main ref, --override-input name" \
  --override-input network-override "path:${override}"

echo "PASS flake-archive-offline keeps the main ref for path overrides"
