#!/usr/bin/env bash
set -euo pipefail
# GAMP-SCOPE: runner-only; not SMT acceptance evidence
#
# Run 45967277427 failed FS-940-HDS-010-SDS-020-SMS-070 with
#
#   jq: parse error: Invalid numeric literal at line 1, column 8
#
# The evaluation value was captured with Nix stderr merged into it. With the
# store closed, Nix printed
#
#   warning: you don't have Internet access; disabling some network-dependent features
#
# first, so jq parsed a warning instead of the JSON answer. The owning fix
# (1a79a57) captures stdout as the value and stderr separately.
#
# The case runs with a real Nix in CI, but only the warnings Nix happens to
# emit today exercise the distinction. This regression injects an arbitrary
# warning, so a future capture that merges stderr again fails here instead of
# in a CI shard.

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
case_path="tests/FS-940-HDS-010-SDS-020-SMS-070.sh"

real_nix="$(command -v nix)" || {
  echo "FAIL json-stderr-isolation-070: nix is not on PATH" >&2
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
  echo "FAIL json-stderr-isolation-070: ${case_path} failed with injected stderr" >&2
  printf '%s\n' "${out}" | tail -60 >&2
  exit 1
fi

if ! grep -Fq 'simulated cache diagnostic from the offline wrapper' <<<"${out}"; then
  echo "FAIL json-stderr-isolation-070: the fake nix warning never reached the case" >&2
  printf '%s\n' "${out}" | tail -40 >&2
  exit 1
fi
if ! grep -Fq 'PASS FS-940-HDS-010-SDS-020-SMS-070 one-pass-route-materializer' <<<"${out}"; then
  echo "FAIL json-stderr-isolation-070: the case did not reach its PASS line" >&2
  printf '%s\n' "${out}" | tail -60 >&2
  exit 1
fi
if grep -Fq 'jq: parse error' <<<"${out}"; then
  echo "FAIL json-stderr-isolation-070: Nix stderr was captured into a JSON value" >&2
  printf '%s\n' "${out}" | grep -n -C2 'jq: parse error' >&2 || true
  exit 1
fi

echo "PASS FS-940-HDS-010-SDS-020-SMS-070 keeps injected Nix stderr out of parsed JSON"
