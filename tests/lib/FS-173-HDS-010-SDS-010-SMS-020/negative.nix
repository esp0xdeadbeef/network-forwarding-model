# FS-173-HDS-010-SDS-010-SMS-020 seeded negative.
#
# Each class is an input from a layer that is not the forwarding model's allowed
# input class. Evaluation must fail with E_NFM_INPUT_CLASS, and the model must
# not be emitted.
{
  repoRoot,
  system,
  class,
}:

let
  f = builtins.getFlake ("path:" + repoRoot);
  api = f.libBySystem.${system};
  intent = import (repoRoot + "/tests/fixtures/examples/single-wan-with-nebula-any-to-any-fw/intent.nix");
  foreign = {
    intent = intent;
    inventory = { realization.nodes = { }; };
    renderer = {
      renderedHost.netdevs = { };
      renderedNetworks = { };
    };
  }.${class};
  model = api.model foreign;
in
builtins.deepSeq (builtins.attrNames model.enterprise) true
