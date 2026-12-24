#!/usr/bin/env bash
# FS IDs: FS-110 FS-170 FS-180 FS-260 FS-270 FS-275 FS-322 FS-323 FS-380 FS-381 FS-390 FS-400 FS-410 FS-460 FS-465 FS-470 FS-480 FS-481 FS-482 FS-483
set -euo pipefail
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
workspace_root="$(cd "${repo_root}/.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/var/tmp}/forwarding-contract.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

example_dir="${workspace_root}/network-labs/examples/single-wan-uplink-static-egress"
dual_example="${workspace_root}/network-labs/examples/dual-wan"

cat > "${tmp}/dual-wan-liveness.nix" <<NIX
let
  base = (import ${dual_example}/intent.nix).esp0xdeadbeef.site-a;
  withBehaviors = name: behaviors:
    base.topology.nodes.\${name} // {
      inherit behaviors;
    };
in
{
  esp0xdeadbeef.site-a = base // {
    communicationContract = base.communicationContract // {
      trafficTypes = base.communicationContract.trafficTypes ++ [
        {
          name = "liveness";
          match = [ { proto = "udp"; dports = [ 3784 ]; family = "any"; } ];
        }
      ];
    };
    topology = base.topology // {
      nodes = base.topology.nodes // {
        s-router-access-adm = withBehaviors "s-router-access-adm" [ "liveness" "equal-cost-multipath" ];
        s-router-access-mgmt = withBehaviors "s-router-access-mgmt" [ "equal-cost-multipath" ];
      };
    };
  };
}
NIX

cat > "${tmp}/check.nix" <<'NIX' 
lib: let
  intentPath = builtins.getEnv "FORWARDING_TEST_INTENT_PATH";
  dualIntentPath = builtins.getEnv "FORWARDING_TEST_DUAL_INTENT_PATH";
  model = lib.buildFromCompilerInputPath intentPath;
  again = lib.buildFromCompilerInputPath intentPath;
  dual = lib.buildFromCompilerInputPath dualIntentPath;
  dualAgain = lib.buildFromCompilerInputPath dualIntentPath;
  site = model.enterprise.esp0xdeadbeef.site.site-a;
  dualSite = dual.enterprise.esp0xdeadbeef.site.site-a;
  nodes = site.nodes;
  links = site.links;
  allRoutesOf = node:
    let
      ifaces = node.interfaces or { };
      routesOf = iface:
        let routes = iface.routes or { }; in
        (routes.ipv4 or [ ]) ++ (routes.ipv6 or [ ]);
    in
    builtins.concatLists (map (name: routesOf ifaces.${name}) (builtins.attrNames ifaces));
  isDefaultDst = route:
    (route.dst or null) == "0.0.0.0/0" || (route.dst or null) == "::/0";
  laneAccessOf = route: ((route.lane or { }).access or null);
  selectorNode = dualSite.nodes.s-router-upstream-selector;
  dualSelectorRoutes = allRoutesOf selectorNode;
  livenessType = "liveness";
  livenessRoutes = builtins.filter (
    route:
    builtins.isAttrs (route.liveness or null)
    && (route.liveness.required or false) == true
    && (route.liveness.controlPlaneTrafficType or "") == livenessType
  ) dualSelectorRoutes;
  ecmpLivenessRoutes = builtins.filter (
    route:
    builtins.isAttrs (route.multipath or null)
    && builtins.isAttrs (route.liveness or null)
    && (route.liveness.controlPlaneTrafficType or "") == livenessType
  ) livenessRoutes;
  admDefaultRoutes = builtins.filter (
    route: laneAccessOf route == "s-router-access-adm" && isDefaultDst route
  ) dualSelectorRoutes;
  mgmtDefaultRoutes = builtins.filter (
    route: laneAccessOf route == "s-router-access-mgmt" && isDefaultDst route
  ) dualSelectorRoutes;
  singleSelectorRoutes = allRoutesOf nodes.s-router-upstream-selector;
  noInventedLiveness =
    !(builtins.any (route: route ? liveness) singleSelectorRoutes)
    && !(builtins.any (route: route ? liveness) mgmtDefaultRoutes)
    && builtins.all (
      route: !(route ? liveness) || laneAccessOf route == "s-router-access-adm"
    ) dualSelectorRoutes;
  pathOk = builtins.all (p:
    (p.requiresPolicy or false) == true
    && builtins.length (p.nodePath or [ ]) >= 5) site.trafficPaths;
  noForbiddenAdjacency = builtins.all (l:
    let members = l.members or [ ]; in
    !(members == [ "s-router-core-wan" "s-router-policy" ] || members == [ "s-router-policy" "s-router-access-client" ])
  ) (builtins.attrValues links);
  policyNode = nodes.s-router-policy;
  coreEgress = nodes.s-router-core-wan.egressIntent;
  accessTerminates = nodes.s-router-access-client.forwardingResponsibility.terminatesTenants;
in {
  deterministic = model == again;
  deterministicDual = dual == dualAgain;
  schemaCurrent = model.meta.networkForwardingModel.schemaVersion == 9;
  warningFree = model.meta.networkForwardingModel.warningMessages == [ ];
  hasNodes = builtins.length (builtins.attrNames nodes) >= 6;
  hasLinks = builtins.length (builtins.attrNames links) >= 6;
  fabricNodesPresent = nodes ? s-router-core-wan && nodes ? s-router-upstream-selector && nodes ? s-router-policy && nodes ? s-router-downstream-selector && nodes ? s-router-access-client;
  policyEnforces = policyNode.forwardingResponsibility.enforcesPolicy && policyNode.forwardingResponsibility.carriesTransit;
  accessRole = accessTerminates && nodes.s-router-access-client.forwardingFunctions != [ ];
  coreEgressExplicit = coreEgress.explicit == true;
  noPolicyBypassLink = noForbiddenAdjacency;
  pathValidationClean = site.trafficPathValidation.validPathCount >= 4 && site.trafficPathValidation.invalidPathCount == 0;
  trafficPathsRequirePolicy = builtins.length site.trafficPaths >= 4 && pathOk;
  prefixAuthorityPresent = builtins.isAttrs site.prefixAuthority && builtins.isAttrs site.prefixAuthority.records;
  sourceAuditPresent = builtins.isAttrs site.sourceAudit;
  forwardingInterfacesPresent = site.nodes.s-router-core-wan.interfaces != { };
  failClosed = !(builtins.tryEval (builtins.deepSeq (lib.build { input = { enterprise = { bad = { site = { bad = 1; }; }; }; }; }) true)).success;
  dualBehaviorsPreserved =
    (selectorNode.behaviors or [ ]) == [ ]
    && (dualSite.nodes.s-router-access-adm.behaviors or [ ]) == [ "liveness" "equal-cost-multipath" ]
    && (dualSite.nodes.s-router-access-mgmt.behaviors or [ ]) == [ "equal-cost-multipath" ];
  livenessRoutesTagged =
    builtins.length admDefaultRoutes >= 4
    && builtins.length livenessRoutes == builtins.length admDefaultRoutes;
  ecmpLivenessRoutesTagged =
    builtins.length ecmpLivenessRoutes >= 2
    && builtins.all (
      route: builtins.isString ((route.multipath or { }).authority or null)
    ) ecmpLivenessRoutes;
  noInventedLiveness = noInventedLiveness;
}
NIX

# FS-110: compare serialized canonical NFM output bytes from independent
# evaluations, not just two thunks evaluated from one pure expression.
eval_model_pair() {
  local intent="$1" prefix="$2" i out err
  for i in 1 2; do
    out="${tmp}/${prefix}-${i}.json"
    err="${tmp}/${prefix}-${i}.err"
    FORWARDING_TEST_INTENT_PATH="$intent" nix eval --extra-experimental-features 'nix-command flakes' --impure --json --no-write-lock-file \
      --override-input network-compiler "path:${workspace_root}/network-compiler" \
      --override-input network-labs "path:${workspace_root}/network-labs" \
      "path:${repo_root}#libBySystem.x86_64-linux" --apply 'lib: lib.buildFromCompilerInputPath (builtins.getEnv "FORWARDING_TEST_INTENT_PATH")' >"${out}" 2>"${err}" || { cat "${err}" >&2; return 1; }
  done
  [[ -s "${tmp}/${prefix}-1.json" ]] || { echo "FAIL forwarding contract: ${prefix} output is empty" >&2; return 1; }
  if ! cmp -s "${tmp}/${prefix}-1.json" "${tmp}/${prefix}-2.json"; then
    echo "FAIL forwarding contract: ${prefix} byte output is not deterministic" >&2
    return 1
  fi
}
eval_model_pair "${example_dir}/intent.nix" single-wan
eval_model_pair "${tmp}/dual-wan-liveness.nix" dual-wan-liveness

result="$(FORWARDING_TEST_INTENT_PATH="${example_dir}/intent.nix" FORWARDING_TEST_DUAL_INTENT_PATH="${tmp}/dual-wan-liveness.nix" nix eval --extra-experimental-features 'nix-command flakes' --impure --json --no-write-lock-file \
  --override-input network-compiler "path:${workspace_root}/network-compiler" \
  --override-input network-labs "path:${workspace_root}/network-labs" \
  "path:${repo_root}#libBySystem.x86_64-linux" --apply "$(cat "${tmp}/check.nix")" 2>"${tmp}/err")" || { cat "${tmp}/err" >&2; exit 1; }
python3 - "$result" <<'PY'
import json, sys
r = json.loads(sys.argv[1])
failed = [k for k, v in r.items() if v is not True]
if failed:
    raise SystemExit("FAIL forwarding contract: " + ", ".join(failed) + "\n" + json.dumps(r, indent=2))
print("PASS forwarding contract (staged traversal, policy transit, route/prefix authority, byte determinism, liveness authorization, fail-closed)")
PY
