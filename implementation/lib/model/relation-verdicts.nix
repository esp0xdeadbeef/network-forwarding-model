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
# Either half alone is not a permission, AND the two are not interchangeable.
# FS-323 requires them as two independent facts:
#
#   "A permitted flow whose route is absent is a broken reachability fact and
#    shall fail under FS-381; the permission shall not be reinterpreted as a
#    routing instruction. A layer that finds one fact without the other shall
#    report the missing fact against the owning layer. It shall not synthesise
#    the missing fact from the one it has, and shall not resolve the asymmetry
#    with a default."
#
# So this module never combines them into one verdict. It publishes:
#
#   * `permission`  -- the modeled permission, deny-by-default, independent of
#                      routes. This is the only field a consumer may treat as a
#                      grant, and the only one CPM projects.
#   * `pathBacked`  -- whether reachability evidence exists for the relation.
#   * `unroutablePermissions` -- permitted relations with no validated path.
#                      These are reachability DEFECTS to be reported against the
#                      owning layer, never silently denied: refusing them here
#                      would present a missing route as a policy decision.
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
      # The modeled permission. Deny-by-default, and deliberately independent of
      # pathBacked: reachability and permission are separate facts (FS-323).
      permission = relationVerdict == "accept";
      # Permitted but unroutable: a reachability defect, reported separately.
      unroutable = relationVerdict == "accept" && !pathBacked;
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
      permission = builtins.listToAttrs (
        map (entry: {
          name = entry.id;
          value = entry.permission;
        }) keep
      );
      # Permitted relations with no validated path. A consumer must report these
      # as reachability defects (FS-381); it must not turn them into denies.
      unroutablePermissions = map (entry: entry.id) (
        builtins.filter (entry: entry.unroutable) keep
      );
    };
in
{
  inherit permissive verdictOf project verdictFor validatedPathsFor;
}
