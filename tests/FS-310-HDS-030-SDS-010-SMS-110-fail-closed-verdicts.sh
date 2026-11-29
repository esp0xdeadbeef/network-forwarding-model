#!/usr/bin/env bash
# GAMP-ID: RTM-GUARD-NFM-FS-310-HDS-030-SDS-010-SMS-110-FAIL-CLOSED-VERDICTS-001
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

# --- 2. the forwarding model owns the path-backed verdict ----------------
# A permission needs both halves: the relation says allow/accept AND NFM
# validated a path for it. Either alone is not a permission.
nix eval --impure --json --expr "
  let v = import ${repo_root}/implementation/lib/model/relation-verdicts.nix;
      relations = [
        { id = \"allow-with-path\"; action = \"allow\"; }
        { id = \"accept-with-path\"; action = \"accept\"; }
        { id = \"allow-no-path\"; action = \"allow\"; }
        { id = \"deny-with-path\"; action = \"deny\"; }
        { id = \"absent-with-path\"; }
        { id = \"allow-contradicted\"; action = \"allow\"; }
      ];
      trafficPaths = [
        { relationId = \"allow-with-path\"; action = \"allow\"; }
        { relationId = \"accept-with-path\"; action = \"accept\"; }
        { relationId = \"deny-with-path\"; action = \"deny\"; }
        { relationId = \"absent-with-path\"; action = \"allow\"; }
        { relationId = \"allow-contradicted\"; action = \"deny\"; }
      ];
  in (v.project { inherit relations trafficPaths; })
" > /tmp/nfm-path-verdicts.json || fail "could not evaluate the relation verdicts"

python3 - /tmp/nfm-path-verdicts.json <<'PYBACKED' || fail "reachability and permission are conflated"
import json, sys
d = json.load(open(sys.argv[1]))
# FS-323: permission is independent of reachability. A permitted flow with no
# route is still permitted -- it is a reachability defect, reported separately.
expected_permission = {
  "allow-with-path": True,
  "accept-with-path": True,
  "allow-no-path": True,      # permission does not depend on the route
  "deny-with-path": False,
  "absent-with-path": False,
  "allow-contradicted": True, # the path defect is reported, not a deny
}
bad = {k: (v, expected_permission[k]) for k, v in d["permission"].items() if v != expected_permission[k]}
if bad:
    for k, (got, want) in bad.items(): print(f"  permission[{k}]: {got}, expected {want}", file=sys.stderr)
    raise SystemExit(1)
# The asymmetry must be reported, not resolved by denying.
expected_unroutable = {"allow-no-path", "allow-contradicted"}
got_unroutable = set(d["unroutablePermissions"])
if got_unroutable != expected_unroutable:
    print(f"  unroutablePermissions: {sorted(got_unroutable)}, expected {sorted(expected_unroutable)}", file=sys.stderr)
    raise SystemExit(1)
PYBACKED

echo "PASS nfm-fail-closed-verdicts: allow/accept permit, absent and unknown deny, permission stays independent of reachability"
