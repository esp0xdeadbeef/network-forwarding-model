#!/usr/bin/env bash
# GAMP-ID: FS-350-HDS-010-SDS-010-SMS-010
# GAMP-SCOPE: software-module-test
#
# Prefix subdivision authority: the consumer-eligibility test lives in this
# repository; the case wraps it so the trace is reachable from the catalog.
set -euo pipefail

repo_root="${SMS_TEST_REPO_ROOT:-$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)}"
trace="FS-350-HDS-010-SDS-010-SMS-010"
# MATCH THE SUBJECT, NOT THE SPELLING: the case is addressed by the chain it covers, so a
# re-name to the scope-named form (tests/FS-350-...-fs350-prefix-authority-consumer-eligibility.sh)
# must not read as a deletion. Measured in CI: "missing construction test
# tests/test-fs350-prefix-authority-consumer-eligibility.sh" while the file was present under its
# scope-named name.
subject="fs350-prefix-authority-consumer-eligibility"
shopt -s nullglob
matches=( "${repo_root}"/tests/*"${subject}"*.sh )
shopt -u nullglob
[[ ${#matches[@]} -gt 0 ]] || {
  echo "FAIL ${trace}: missing construction test for ${subject}" >&2
  exit 1
}
test_path="${matches[0]}"

(
  cd "${repo_root}"
  NETWORK_REPO_DIRECT_TEST_OK=1 bash "${test_path}"
) || {
  echo "FAIL ${trace}: NFM prefix authority consumer eligibility failed" >&2
  exit 1
}

echo "PASS ${trace}: prefix subdivision authority focused construction wrapper"
