{ lib, self ? { outPath = ./.; }, ... }:

let
  common = import ./guard-common.nix { inherit lib self; };
  inherit (common)
    allUpstreamSelectorNames
    defaultRoutePolicy
    helpers
    link
    linkUplinkNames
    roleOf
    routeContext
    sortedUnique
    tenantsForAccess
    upstreamSelectorFor
    ;
  ifaceRoutes = iface: let routes = iface.routes or { }; in (routes.ipv4 or [ ]) ++ (iface.routes4 or [ ]);
  routeMatches = prefix: route: (route.dst or null) == prefix && (route.intent.kind or null) == "internal-reachability";

  tenantIpv4ByName =
    topo:
    builtins.listToAttrs (
      lib.concatMap
        (
          tenant:
          if builtins.isAttrs tenant && (tenant.name or null) != null && (tenant.ipv4 or null) != null then
            [ { name = toString tenant.name; value = helpers.canonicalCidr tenant.ipv4; } ]
          else
            [ ]
        )
        ((topo.domains or { }).tenants or [ ])
    );

  coreSelectorLinks =
    topo: upstreamSelectorName: coreName: uplinkName:
    let
      links = topo.links or { };
      matches =
        linkName:
        let
          members = link.membersOf (links.${linkName} or { });
          uplinks = linkUplinkNames (links.${linkName} or { });
        in
        builtins.elem upstreamSelectorName members
        && builtins.elem coreName members
        && (uplinks == [ ] || builtins.elem uplinkName uplinks);
    in
    lib.filter matches (builtins.attrNames links);

  coreNamesForUplink =
    topo: routeFacts: uplinkName:
    let
      nodes = topo.nodes or { };
      fromFacts = (routeFacts.uplinkCoreNamesByUplink or { }).${uplinkName} or [ ];
      fromNodeUplinks = lib.filter (
        nodeName: roleOf nodes nodeName == "core" && builtins.hasAttr uplinkName ((nodes.${nodeName} or { }).uplinks or { })
      ) (builtins.attrNames nodes);
    in
    sortedUnique (fromFacts ++ fromNodeUplinks);

  formatRequirement =
    r:
    "tenant=${r.tenantName} prefix=${r.prefix} access=${r.accessName} uplink=${r.uplinkName} core=${r.coreName}";

in
{
  validate = _topo: true;
}
