# Path-backed verdicts: the forwarding model's authority over "may this relation pass".
#
# WHY THIS LIVES HERE AND NOT IN CPM
#
# The reachability graph is computed in this repository
# (`implementation/lib/routing/graph/*`, `traffic-path-validation.nix`). CPM
# computes no reachability: it receives `trafficPaths` as input. Yet CPM's DNS
# policy, endpoint bindings and firewall intent used to grant on
# `relation.action` alone, without ever consulting a path. A relation could
# therefore grant DNS service access that has no reachable path at all -- a
# permission without a path.
#
# The verdict is only answerable where both halves are in scope:
#
#   * the relation says `allow`/`accept` (an explicit permission), and
#   * a validated traffic path exists for that relation (it is reachable).
#
# Either half alone is not a permission. This module publishes the combined
# answer so downstream stages project it instead of re-deciding it from a raw
# string.
#
# FAIL-CLOSED: an absent, unknown or misspelled action is not a permission, and
# a relation with no validated path is not a permission.
let
  permissive = [
    "allow"
    "accept"
  ];

  verdictOf =
    action:
    if builtins.isString action && builtins.elem action permissive then "accept" else "drop";

  listOrEmpty = value: if builtins.isList value then value else [ ];

  relationIdOf =
    relation:
    if builtins.isAttrs relation then
      (
        if builtins.isString (relation.id or null) then
          relation.id
        else if builtins.isString (relation.relationId or null) then
          relation.relationId
        else
          null
      )
    else
      null;

  # A validated path is one this repository accepted: it names a relation and
  # carries the action the path is expected to honour. A path whose action
  # disagrees with the relation is not evidence of a permitted path; it is the
  # contradiction `traffic-path-validation.nix` already reports.
  validatedPathsFor =
    relations: trafficPaths:
    let
      verdictsByRelationId = builtins.listToAttrs (
        map
          (relation: {
            name = relationIdOf relation;
            value = verdictOf (relation.action or null);
          })
          (builtins.filter (relation: relationIdOf relation != null) relations)
      );
      pathIsValid =
        path:
        let
          id = if builtins.isAttrs path then path.relationId or null else null;
          pathAction = if builtins.isAttrs path then path.action or null else null;
        in
        builtins.isString id
        && builtins.hasAttr id verdictsByRelationId
        && verdictOf pathAction == verdictsByRelationId.${id};
    in
    builtins.filter pathIsValid (listOrEmpty trafficPaths);

  verdictFor =
    relations: trafficPaths: relation:
    let
      id = relationIdOf relation;
      relationVerdict = verdictOf (relation.action or null);
      paths = validatedPathsFor relations trafficPaths;
      pathBacked =
        id != null && builtins.any (path: (path.relationId or null) == id) paths;
    in
    {
      inherit id;
      verdict = relationVerdict;
      inherit pathBacked;
      # The single answer downstream stages may project. A permission needs both
      # the modeled allow and a validated path.
      permits = relationVerdict == "accept" && pathBacked;
    };

  project =
    {
      relations ? [ ],
      trafficPaths ? [ ],
    }:
    let
      entries = map (verdictFor relations trafficPaths) (listOrEmpty relations);
      keep = builtins.filter (entry: entry.id != null) entries;
    in
    {
      byRelationId = builtins.listToAttrs (
        map (entry: {
          name = entry.id;
          value = entry;
        }) keep
      );
      permits = builtins.listToAttrs (
        map (entry: {
          name = entry.id;
          value = entry.permits;
        }) keep
      );
    };
in
{
  inherit permissive verdictOf project verdictFor validatedPathsFor;
}
