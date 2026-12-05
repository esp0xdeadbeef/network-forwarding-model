# FS-173-HDS-010-SDS-010-SMS-020 positive control report.
#
# The forwarding model must build from compiler output, carry the compiler's
# per-object source audit unchanged, and name the source of every derived
# normalization it performs.
{
  repoRoot,
  system,
}:

let
  f = builtins.getFlake ("path:" + repoRoot);
  api = f.libBySystem.${system};
  compiler = f.inputs.network-compiler.lib.compile system;
  compiled = compiler (import (repoRoot + "/tests/fixtures/examples/single-wan-with-nebula-any-to-any-fw/intent.nix"));
  model = api.model compiled;
  enterprise = "esp0xdeadbeef";
  site = "site-a";
  normalization = model.meta.networkForwardingModel.contracts.normalization or { };
  derivedEntries =
    let
      go = value:
        if builtins.isAttrs value then
          if value ? derived then [ value ] else builtins.concatMap go (builtins.attrValues value)
        else
          [ ];
    in
    go normalization;
in
{
  carriedAuditEqualsCompilerAudit =
    model.enterprise.${enterprise}.site.${site}.sourceAudit.behavior
    == compiled.sites.${enterprise}.${site}.sourceAudit.behavior;
  compilerAuditLength = builtins.length compiled.sites.${enterprise}.${site}.sourceAudit.behavior;
  normalizationSources = map (entry: entry.source or "") derivedEntries;
  normalizationCount = builtins.length derivedEntries;
  enterpriseCount = builtins.length (builtins.attrNames model.enterprise);
}
