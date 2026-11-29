{ lib, self ? { outPath = ./.; }, ... }:
# FS-500-HDS-010-SDS-010-SMS-010: Traffic path validation against
# communication contract.  Validates:
# - SN1: relationId must exist in allowedRelations or relations
# - SN2: path action must match relation action
#
# Returns: { diagnostics = { ... }; validPaths = [ ... ]; }

let
  # allow and accept are the same verdict, so a spelling difference must not be
  # reported as a contradiction. An action that is absent or unknown is not a
  # permission: it canonicalises to "drop" rather than being read as "allow".
  canonicalVerdict =
    action:
    if action == "allow" || action == "accept" then "accept" else "drop";
  clean = v: if v == null then null else builtins.replaceStrings [ " " ] [ "" ] (toString v);

  # uniqueBy is not available in all nixpkgs versions; define it locally.
  # Deduplicates a list by a key function, preserving first-occurrence order.
  uniqueBy = f: list:
    builtins.foldl' (acc: x:
      let key = f x; in
      if builtins.elem key (map f acc) then acc else acc ++ [ x ]
    ) [ ] list;

  matchesRelation =
    path: relation:
    let
      pathRelationId = clean (path.relationId or null);
      relationId = clean (relation.id or null);
      pathSrc = path.source or { };
      relFrom = relation.from or { };
      pathDest = path.destination or { };
      relTo = relation.to or { };
    in
    # A declared relationId is authoritative. Falling back after an ID miss can
    # bind a path to an unrelated broad deny relation with the same endpoints.
    if pathRelationId != null && pathRelationId != "" then
      pathRelationId == relationId
    else
      (clean (pathSrc.kind or null)) == (clean (relFrom.kind or null))
      && (clean (pathSrc.name or null)) == (clean (relFrom.name or null))
      && (clean (pathDest.kind or null)) == (clean (relTo.kind or null))
      && (clean (pathDest.name or null)) == (clean (relTo.name or null))
    ;

  findMatchingRelation =
    path: relations:
    let
      matches = lib.filter (r: matchesRelation path r) relations;
    in
    if matches == [ ] then null else builtins.head matches;

  diagnosticFor =
    idx: path: relations:
    let
      matchedRel = findMatchingRelation path relations;
    in
    # SN1: No matching relation found (no evidence trace)
    if matchedRel == null then
      {
        id = "traffic-path-evidence-diagnostic::${toString idx}";
        severity = "error";
        message =
          "traffic path \"${toString (path.relationId or "<no-relationId>")}\""
          + " has no matching evidence in communication contract";
        relatedPath = path.relationId or null;
        missingEvidence = true;
        contractContradiction = false;
      }
    # SN2: Path action contradicts relation action
    else if canonicalVerdict (path.action or null) != canonicalVerdict (matchedRel.action or null) then
      {
        id = "traffic-path-contradiction-diagnostic::${toString idx}";
        severity = "error";
        message =
          "traffic path \"${toString (path.relationId or "<no-relationId>")}\""
          + " action=${toString (path.action or "<unset>")}"
          + " contradicts relation action=${toString (matchedRel.action or "<unset>")}";
        relatedPath = path.relationId or null;
        missingEvidence = false;
        contractContradiction = true;
        # BOTH SPELLINGS, BECAUSE A DIAGNOSTIC IS READ BY A HUMAN.
        #
        # `pathAction`/`relationAction` are canonical verdicts (`accept`, `drop`, ...) -- the form the
        # rest of the model uses for comparison. A reader diagnosing the contradiction needs the words
        # that were actually written in the contract (`allow`, `reject`), so those are preserved next
        # to the canonical forms instead of being lost. CI caught the absence: the FS-500-020 case
        # asserts the diagnostic names `allow` vs `reject`, and the emitted record only carried
        # `accept` vs `drop`.
        pathAction = canonicalVerdict (path.action or null);
        relationAction = canonicalVerdict (matchedRel.action or null);
        pathActionInput = path.action or null;
        relationActionInput = matchedRel.action or null;
      }
    else
      null;

  isValidPath =
    path: relations:
    let
      matchedRel = findMatchingRelation path relations;
    in
    matchedRel != null && canonicalVerdict (path.action or null) == canonicalVerdict (matchedRel.action or null);

in
{
  validate =
    topo:
    let
      paths = topo.trafficPaths or [ ];
      allRelations =
        (topo.communicationContract or { }).allowedRelations or [ ]
        ++ (topo.communicationContract or { }).relations or [ ];
      uniqueRelations = uniqueBy (r: clean r.id or null) allRelations;

      diagnosticsList = lib.filter
        (x: x != null)
        (lib.imap0 (idx: path: diagnosticFor idx path uniqueRelations) paths);

      validPaths = lib.filter (path: isValidPath path uniqueRelations) paths;
      invalidPaths = lib.filter (path: !(isValidPath path uniqueRelations)) paths;

      diagnosticsByPath = builtins.listToAttrs (
        lib.imap0
          (idx: diag: {
            name = diag.id or "diagnostic-${toString idx}";
            value = diag;
          })
          diagnosticsList
      );

    in
    {
      validPathCount = builtins.length validPaths;
      invalidPathCount = builtins.length invalidPaths;
      diagnostics = diagnosticsByPath;
      validPaths = validPaths;
      invalidPaths = invalidPaths;
    };
}
