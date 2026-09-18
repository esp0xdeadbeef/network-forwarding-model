{
  lib,
  self ? {
    outPath = ./.;
  },
  ...
}:

let
  common = import ./guard-common.nix { inherit lib self; };
  facts = import ./selector-default-route-facts.nix { inherit lib self; };
  inherit (common)
    allUpstreamSelectorNames
    defaultRoutePolicy
    link
    roleOf
    routeContext
    sortedUnique
    tenantsForAccess
    ;
  inherit (facts)
    coreNodeNamesFor
    formatPair
    ifaceRoutes
    isDefaultRoute
    linksForSelectorCoreUplink
    selectorDefaultRoutes
    ;
in
{
  validate = _topo: true;
}
