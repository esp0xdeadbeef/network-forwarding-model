#!/usr/bin/env bash
set -euo pipefail
# GAMP-ID: FS-320-HDS-030-SDS-010-SMS-050
# GAMP-SCOPE: software-module-test
#
# FS-320-HDS-030-SDS-010-SMS-050: a connected peer route published by the
# forwarding model is link-scoped. The renderer may only emit the scope the
# model publishes, so the model has to publish it here, once, for every
# connected prefix (IPv4 /31 and IPv6 /127 alike).

repo_root="$(git rev-parse --show-toplevel)"
output_json="$(mktemp)"
trap 'rm -f "${output_json}"' EXIT

REPO_ROOT="${repo_root}" nix eval \
  --extra-experimental-features 'nix-command flakes' \
  --impure --json --expr '
    let
      repoRoot = builtins.getEnv "REPO_ROOT";
      flake = builtins.getFlake ("path:" + repoRoot);
      lib = flake.inputs.nixpkgs.lib // {
        network = flake.inputs.network-compiler.lib.network;
      };
      prefix = import (repoRoot + "/implementation/lib/model/prefix-utils.nix") {
        inherit lib;
        self = { outPath = repoRoot; };
      };
    in {
      ipv4 = prefix.mkConnectedRoute "10.0.0.1/31";
      ipv6 = prefix.mkConnectedRoute "fd00::1/127";
    }
  ' > "${output_json}"

python3 - "${output_json}" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    routes = json.load(handle)

failed = []
for family in ("ipv4", "ipv6"):
    route = routes[family]
    if route.get("scope") != "link":
        failed.append(f"{family}: connected route scope is {route.get('scope')!r}, not 'link'")
    if route.get("proto") != "connected":
        failed.append(f"{family}: connected route proto is {route.get('proto')!r}, not 'connected'")
    if (route.get("intent") or {}).get("kind") != "connected-reachability":
        failed.append(f"{family}: connected route intent is not connected-reachability")

if failed:
    for line in failed:
        print(f"FAIL {line}", file=sys.stderr)
    sys.exit(1)
PY

echo "PASS FS-320-HDS-030-SDS-010-SMS-050: connected routes are link-scoped model facts"
