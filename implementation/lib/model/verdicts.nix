let
  permissive = [ "allow" "accept" ];

  verdict = action: if builtins.isString action && builtins.elem action permissive then "accept" else "drop";
  permits = action: verdict action == "accept";
  denies = action: verdict action == "drop";
in
{
  inherit permissive verdict permits denies;

  relationPermits = relation: permits (if builtins.isAttrs relation then relation.action or null else null);
  relationDenies = relation: denies (if builtins.isAttrs relation then relation.action or null else null);
}
