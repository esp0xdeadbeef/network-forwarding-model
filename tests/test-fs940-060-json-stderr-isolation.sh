#!/usr/bin/env bash
set -euo pipefail
# GAMP-SCOPE: runner-only; not SMT acceptance evidence
#
# Run 45995700186 failed FS-940-HDS-010-SDS-020-SMS-060 with
#
#   jq: parse error: Invalid numeric literal at line 1, column 8
#
# The recovery captures merged Nix stderr into the value jq parsed:
#
#   sn1_fix_output="$(run_exception_layer '...' 2>&1)"
#
# With the store closed, Nix prints
#
#   warning: you don't have Internet access; disabling some network-dependent features
#
# on stderr first, so the JSON was prefixed by a warning. The owning fix
# (8247c8c) removed the redirect from both recoveries. The case still runs with
# the real offline wrapper in CI, but only a warning Nix happens to emit today
# exercises the distinction between stdout and stderr.
#
# This regression replays the case with a fake nix that emits an arbitrary
# warning on stderr and the real nix's output on stdout. If any JSON capture in
# the case merges stderr again, jq fails here instead of in a CI shard.

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
case_path="tests/FS-940-HDS-010-SDS-020-SMS-060.sh"

real_nix="$(command -v nix)" || {
  echo "FAIL json-stderr-isolation: nix is not on PATH" >&2
  exit 1
}

tmp_dir="$(mktemp -d)"
trap 'rm -rf "${tmp_dir}"' EXIT

fake_bin="${tmp_dir}/bin"
mkdir -p "${fake_bin}"
cat >"${fake_bin}/nix" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' 'warning: simulated cache diagnostic from the offline wrapper' >&2
exec "${FAKE_REAL_NIX:?}" "$@"
SH
chmod +x "${fake_bin}/nix"

out=""
if ! out="$(cd "${repo_root}" && \
    PATH="${fake_bin}:${PATH}" \
    FAKE_REAL_NIX="${real_nix}" \
    NETWORK_REPO_DIRECT_TEST_OK=1 \
    bash tests/run-one.sh "${case_path}" 2>&1)"; then
  echo "FAIL json-stderr-isolation: ${case_path} failed with injected stderr" >&2
  printf '%s\n' "${out}" | tail -60 >&2
  exit 1
fi

# A test with no injected warning would pass vacuously: it must be visible in
# the transcript, and the case must still have reached its PASS verdict.
if ! grep -Fq 'simulated cache diagnostic from the offline wrapper' <<<"${out}"; then
  echo "FAIL json-stderr-isolation: the fake nix warning never reached the case" >&2
  printf '%s\n' "${out}" | tail -40 >&2
  exit 1
fi
if ! grep -Fq 'PASS FS-940-HDS-010-SDS-020-SMS-060 route exception layer' <<<"${out}"; then
  echo "FAIL json-stderr-isolation: the case did not reach its PASS line" >&2
  printf '%s\n' "${out}" | tail -60 >&2
  exit 1
fi
if grep -Fq 'jq: parse error' <<<"${out}"; then
  echo "FAIL json-stderr-isolation: Nix stderr was captured into a JSON value" >&2
  printf '%s\n' "${out}" | grep -n -C2 'jq: parse error' >&2 || true
  exit 1
fi

echo "PASS FS-940-HDS-010-SDS-020-SMS-060 keeps injected Nix stderr out of parsed JSON"
