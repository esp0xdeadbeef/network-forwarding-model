# AGENTS.md: network-forwarding-model

Read the executable functional contract before changing behavior:
`../network-codex-agent/GAMP/FS/README.md` (and `GAMP/FS/README.md` for the site
repo). The FS is the single requirements/design contract; cite stable `FS-NNN`
IDs and the owning-layer fact only. There is no legacy multi-layer spec bible, trace-chain filename/header, or generated status table; do not reintroduce one.

## How to work here

- Root cause first: find the first wrong owning layer, write a focused failing
  test in that layer, record RED, then make the smallest fix and record GREEN.
- This repository owns: Deterministic forwarding structure (staged traversal, links, forwarding responsibilities, routes/offers/selects, prefix authority, overlay reachability) built from the compiled staged model.
- FS coverage for this repository: FS-110 FS-170 FS-180 FS-260 FS-270 FS-275 FS-322 FS-323 FS-380 FS-381 FS-390 FS-400 FS-410 FS-460 FS-465 FS-470 FS-480 FS-481 FS-482 FS-483
- Tests are lean, reusable scenario/property tests under `tests/` (run with
  `./run-all-tests.sh`; individual scripts also run directly). Tests cite FS IDs;
  no copied per-atom tests, no existence-only stubs, no skipped verdicts.
- Use the shared model fixture helper `../network-labs/tests/lib/model-fixture.sh`
  when a test needs a real canonical bundle; never commit generated outputs or
  local path flake inputs.
- Never edit or read protected production surfaces (`prod-network/prod/`,
  `prod-network/current/`, `*-prod` / `*-legacy-prod` configs/secrets/pins, or
  `secrets/` values). Never add SSH keys or grant agent-box access. SAT is
  operator-only: never run or schedule SAT and never SSH to s-nodus or `-new`
  hosts; work only in tests and the emulated FAT environment.
- No `lib.mkForce` in `-new` fixtures; no `TODO`/`BUG` markdown. Delete dead or
  legacy paths instead of layering compatibility shims.
- Commit on canonical `main` from the existing `~/github/network-forwarding-model` checkout, push
  normally (never force), and keep dependency flake locks on branch-based
  `network-*` inputs that follow root `nixpkgs`.
