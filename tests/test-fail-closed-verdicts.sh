#!/usr/bin/env bash
# GAMP-SCOPE: construction-test
#
# Fail-closed verdicts in the forwarding model.
#
# NFM read a relation without an action as `allow` in eight places -- the
# destination-policy helper, the traffic-path validation, the overlay scope, the
# external ingress defaults and the semantic-node NAT egress lanes. Some of those
# decide whether a forwarding path is permitted, some decide whether a path is
# reported as a contradiction; in both cases an unstated action was treated as
# explicit permission.
#
# The rule now: `allow` and `accept` permit, everything else denies.
#
# Required connectivity (DNS, DHCP, IPv6 RA/ND) is derived from the topology and
# advertisement model, not from a relation action, so it is not affected; this
# test asserts the mapping and that no NFM source reintroduces the default.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() {
  echo "FAIL nfm-fail-closed-verdicts: $*" >&2
  exit 1
}

nix eval --impure --json --expr "
  let v = import ${repo_root}/implementation/lib/model/verdicts.nix; in {
    allow = v.permits \"allow\";
    accept = v.permits \"accept\";
    absent = v.permits null;
    garbage = v.permits \"permit\";
    deny = v.denies \"deny\";
    relAbsent = v.relationPermits { };
    relAllow = v.relationPermits { action = \"allow\"; };
    relAccept = v.relationPermits { action = \"accept\"; };
  }
" > /tmp/nfm-verdicts.json || fail "could not evaluate the verdict mapping"

python3 - /tmp/nfm-verdicts.json <<'PYCHECK' || fail "the verdict mapping does not fail closed"
import json, sys
d = json.load(open(sys.argv[1]))
expected = {
  "allow": True, "accept": True,
  "absent": False, "garbage": False, "deny": True,
  "relAbsent": False, "relAllow": True, "relAccept": True,
}
bad = {k: (v, expected[k]) for k, v in d.items() if v != expected[k]}
if bad:
    for k, (got, want) in bad.items(): print(f"  {k}: {got}, expected {want}", file=sys.stderr)
    raise SystemExit(1)
PYCHECK

fail_open="$(
  grep -rn --include='*.nix' -E 'action[[:space:]]*(or|else)[[:space:]]*"allow"' "${repo_root}/implementation" || true
)"
if [[ -n "${fail_open}" ]]; then
  echo "${fail_open}" >&2
  fail "an NFM source still defaults an absent action to allow"
fi

echo "PASS nfm-fail-closed-verdicts: allow/accept permit, absent and unknown deny"
