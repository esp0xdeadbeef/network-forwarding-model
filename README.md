# network-forwarding-model

Deterministic forwarding structure (staged traversal, links, forwarding responsibilities, routes/offers/selects, prefix authority, overlay reachability) built from the compiled staged model.

## Contract

The authoritative requirements and ownership matrix are in the canonical FS:
`network-codex-agent/GAMP/FS/README.md`. This repository's FS coverage:
FS-110 FS-170 FS-180 FS-260 FS-270 FS-275 FS-322 FS-323 FS-380 FS-381 FS-390 FS-400 FS-410 FS-460 FS-465 FS-470 FS-480 FS-481 FS-482 FS-483

Every renderer/model layer consumes only its declared upstream contract (one
validated canonical realization bundle plus optional validated platform binding
for renderers); raw intent/inventory/CPM authority is never a renderer input.
Invalid, partial or ambiguous input fails visibly at the owning layer. Outputs
are deterministic and fail closed.

## API / usage

`libBySystem.<system>.buildFromCompilerInputs`, `.buildFromCompilerInputPath`, `.model`, `.writeJSON`

```bash
nix eval path:. --override-input network-compiler path:../network-compiler --override-input network-labs path:../network-labs "path:.#libBySystem.x86_64-linux" --apply 'lib: lib.buildFromCompilerInputPath "../network-labs/examples/single-wan-uplink-static-egress/intent.nix"'
```

## Tests

```bash
./run-all-tests.sh
```

The suite is FS-driven and lives in `tests/`:
`tests/test_forwarding_contract.sh`.
