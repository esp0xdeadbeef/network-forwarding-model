# FS-173-HDS-010-SDS-010-SMS-020 recovery assertion.
#
# The negative's content is the same intent; wrapped in compiler output it must
# build. That proves the negative failed on the input class, not the content.
{
  repoRoot,
  system,
}:

let
  f = builtins.getFlake ("path:" + repoRoot);
  api = f.libBySystem.${system};
  compiler = f.inputs.network-compiler.lib.compile system;
  model = api.model (compiler (import (repoRoot + "/tests/fixtures/examples/single-wan-with-nebula-any-to-any-fw/intent.nix")));
in
builtins.length (builtins.attrNames model.enterprise)
