{
  description = "network-forwarding-model";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # NO `nixpkgs-network`. This repository carried a second nixpkgs -- an absolute rev,
    # github:NixOS/nixpkgs/ac56c456... (2024-07-27) -- solely to reach
    # `lib.network.ipv6`. An absolute rev is a pin no consumer can move: `nix flake
    # update` has no branch to advance and a `follows` reaches a different graph, so the
    # fleet kept two nixpkgs revisions with two stdenvs, and a warm could cover one.
    # `network-compiler` owns that library (it vendors it at ./lib/network) and exports
    # it as `lib.network`, so it is taken from there.
    network-compiler.url = "github:esp0xdeadbeef/network-compiler";
    network-compiler.inputs.nixpkgs.follows = "nixpkgs";
    network-compiler.inputs.network-labs.follows = "network-labs";
    network-labs.url = "github:esp0xdeadbeef/network-labs";
    network-labs.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    {
      self,
      nixpkgs,
      network-compiler,
      network-labs,
    }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      forAll = f: nixpkgs.lib.genAttrs systems f;

      readValue =
        valueOrPath:
        if builtins.isPath valueOrPath then
          readValue (builtins.toString valueOrPath)
        else if builtins.isString valueOrPath then
          if valueOrPath == "" then
            { }
          else if builtins.match ".*\\.json$" valueOrPath != null then
            builtins.fromJSON (builtins.readFile valueOrPath)
          else
            let
              value = import valueOrPath;
            in
            if builtins.isFunction value then value { } else value
        else if builtins.isFunction valueOrPath then
          valueOrPath { }
        else
          valueOrPath;

      mkPkgs = system: import nixpkgs { inherit system; };

      mkSystemLib =
        system:
        let
          applyForwardingModel = import ./s88/build.nix {
            inherit self;
            lib = nixpkgs.lib // {
              network = network-compiler.lib.network;
            };
          };

          normalizeModelInput =
            value:
            if builtins.isAttrs value && value ? input && !(value ? sites) && !(value ? enterprise) then
              value.input
            else
              value;

          isCompilerOutput =
            value:
            builtins.isAttrs value && value ? sites && builtins.isAttrs value.sites && !(value ? enterprise);

          compilerLib =
            if network-compiler ? libBySystem then
              network-compiler.libBySystem.${system}
            else
              {
                compile = network-compiler.lib.compile system;
                compilePath = valueOrPath: (network-compiler.lib.compile system) (readValue valueOrPath);
              };

          controlledSkip = import ./lib/controlled-skip.nix {
            repository = "network-forwarding-model";
            repositoryRevision = self.sourceInfo.rev or self.dirtyRev or "uncommitted";
            stageIndex = 2;
            previousStage = "network-compiler";
            nextStage = "network-control-plane-model";
            normalInputContract = "network-forwarding-model-input/v1";
          };

          layerEntrySkippedForBoundary = {
            intent-source = [ ];
            compiler-output = [ "intent-source" ];
            forwarding-model-input = [
              "intent-source"
              "network-compiler"
            ];
            control-plane-input = [
              "intent-source"
              "network-compiler"
              "network-forwarding-model"
            ];
            renderer-input = [
              "intent-source"
              "network-compiler"
              "network-forwarding-model"
              "network-control-plane-model"
            ];
            runtime-artifact = [
              "intent-source"
              "network-compiler"
              "network-forwarding-model"
              "network-control-plane-model"
              "renderer"
            ];
          };

          layerEntryWarningBySkippedLayer = {
            intent-source = "WARN_LAYER_ENTRY_SKIPS_NETWORK_LABS_INTENT_SOURCE";
            network-compiler = "WARN_LAYER_ENTRY_SKIPS_NETWORK_COMPILER";
            network-forwarding-model = "WARN_LAYER_ENTRY_SKIPS_NFM";
            network-control-plane-model = "WARN_LAYER_ENTRY_SKIPS_CPM";
            renderer = "WARN_LAYER_ENTRY_SKIPS_RENDERER";
          };

          layerEntryCurrentRepo = "network-forwarding-model";

          layerEntrySkippedLayers =
            entryBoundary:
            layerEntrySkippedForBoundary.${entryBoundary}
              or (throw "network-forwarding-model layer-entry warning: unknown entryBoundary '${entryBoundary}'");

          layerEntryWarningFor = layer: {
            code = layerEntryWarningBySkippedLayer.${layer};
            severity = "warning";
            skippedLayer = layer;
            issuingRepo = layer;
            message =
              if layer == layerEntryCurrentRepo then
                "layer-entry starts below network-forwarding-model; NFM execution and validation are not covered by this scenario"
              else
                "layer-entry skips ${layer}; that layer is not covered by this scenario";
          };
        in
        rec {
          model = inputOrArgs: applyForwardingModel { input = normalizeModelInput inputOrArgs; };

          inherit controlledSkip;

          controlledSkipAcknowledgement = controlledSkip.acknowledge;

          readInput = readValue;

          layerEntryWarnings =
            {
              entryBoundary ? "intent-source",
            }:
            let
              skippedUpstreamLayers = layerEntrySkippedLayers entryBoundary;
              repoSkipped = builtins.elem layerEntryCurrentRepo skippedUpstreamLayers;
              warnings = if repoSkipped then [ (layerEntryWarningFor layerEntryCurrentRepo) ] else [ ];
            in
            {
              repo = layerEntryCurrentRepo;
              inherit
                entryBoundary
                skippedUpstreamLayers
                repoSkipped
                warnings
                ;
              inputTreatment = if repoSkipped then "pass-through" else "consume-or-normalize";
            };

          layerEntryEnvelope =
            {
              input,
              entryBoundary ? "intent-source",
            }:
            let
              payload = readValue input;
              warningPayload = layerEntryWarnings { inherit entryBoundary; };
            in
            warningPayload
            // {
              normalizedTo = "nix-attrset";
              input = payload;
              output = payload;
            };

          # The forwarding model owns the verdict, because it owns the
          # reachability graph. `relationVerdicts.project` combines a relation's
          # modeled action with NFM's validated paths, so a downstream stage
          # projects the answer instead of re-deciding it from a raw string.
          relationVerdicts = import ./implementation/lib/model/relation-verdicts.nix;

          build = args: model args;

          buildFromCompilerInputs =
            args:
            let
              normalized = normalizeModelInput args;
            in
            build {
              input = if isCompilerOutput normalized then normalized else compilerLib.compile normalized;
            };

          buildFromCompilerInputPath =
            valueOrPath:
            buildFromCompilerInputs {
              input = readValue valueOrPath;
            };

          writeJSON =
            {
              input,
              name ? "output-network-forwarding-model.json",
            }:
            let
              pkgs = mkPkgs system;
            in
            pkgs.writeText name (
              builtins.toJSON (build {
                inherit input;
              })
            );

          writeFromCompilerInputPath =
            {
              path,
              name ? "output-network-forwarding-model.json",
            }:
            let
              pkgs = mkPkgs system;
            in
            pkgs.writeText name (builtins.toJSON (buildFromCompilerInputPath path));
        };

    in
    {

      # THE ENVIRONMENT THE TESTS NEED, DECLARED IN THE REPO-ROOT FLAKE.
      #
      # Every suite here shells out to nix, jq and git, and some use rg, ssh and
      # python3. Until this existed those came from the runner image plus ad-hoc
      # `curl`s in the workflow, so the environment was implicit: no derivation
      # described it, nothing could cache it coherently, and each job re-fetched the
      # same bytes.
      #
      # `nix develop` and `nix build .#devShells.<sys>.default` are the two consumers.
      # CI reads the PATH that `nix print-dev-env` reports and exports it, so the tools
      # a test runs are the ones declared here and nothing is installed outside it.
      #
      # Deliberately no `pkgs.nix`: CI installs its own Nix, and two versions evaluate
      # the same flake to different derivations -- which silently breaks every cache.
      devShells = forAll (
        system:
        let
          pkgs = mkPkgs system;
        in
        {
          default = pkgs.mkShell {
            name = "network-tests";
            packages = [
              pkgs.git
              pkgs.jq
              pkgs.openssh
              pkgs.python3
              pkgs.ripgrep
              pkgs.zstd
            ];
          };
        }
      );

      lib = forAll (system: (mkSystemLib system).model);

      libBySystem = forAll mkSystemLib;

      packages = forAll (
        system:
        let
          pkgs = mkPkgs system;
        in
        {
          debug = pkgs.writeShellApplication {
            name = "network-forwarding-model-debug";

            runtimeInputs = [
              pkgs.jq
              pkgs.git
              pkgs.nix
              pkgs.coreutils
            ];

            text = ''
              set -euo pipefail

              [ $# -ge 1 ] || { echo "usage: nix run path:${self.outPath}#debug -- <ir.json>" >&2; exit 1; }

              IR="$1"
              tmpdir="$(mktemp -d)"
              trap 'rm -rf "$tmpdir"' EXIT

              json="$(
                nix eval --impure --json --expr '
                  let
                    system = "'${system}'";
                    pkgs = import ${nixpkgs} { inherit system; };

                    applyForwardingModel = import ${self.outPath}/s88/build.nix {
                      self = { outPath = ${self.outPath}; };
                      lib = pkgs.lib // {
                        network = import ${network-compiler.outPath}/lib/network {
                          lib = pkgs.lib;
                        };
                      };
                    };

                    input = builtins.fromJSON (builtins.readFile "'"$IR"'");
                  in
                    applyForwardingModel { inherit input; }
                '
              )"

              gitRev="unknown"
              gitDirty=true
              repoRoot="$(${pkgs.git}/bin/git -C "$PWD" rev-parse --show-toplevel 2>/dev/null || true)"
              repoRemote=""
              if [[ -n "$repoRoot" ]]; then
                repoRemote="$(${pkgs.git}/bin/git -C "$repoRoot" config --get remote.origin.url 2>/dev/null || true)"
              fi
              if [[ -n "$repoRoot" && ( "''${repoRoot##*/}" == "network-forwarding-model" || "$repoRemote" == *"network-forwarding-model"* ) ]]; then
                gitRev="$(${pkgs.git}/bin/git -C "$repoRoot" rev-parse HEAD 2>/dev/null || echo "unknown")"
                if ${pkgs.git}/bin/git -C "$repoRoot" diff --quiet >/dev/null 2>&1 && ${pkgs.git}/bin/git -C "$repoRoot" diff --cached --quiet >/dev/null 2>&1; then
                  gitDirty=false
                else
                  gitDirty=true
                fi
              fi
              sourceNarHash="${self.sourceInfo.narHash or ""}"
              sourceLastModified="${toString (self.sourceInfo.lastModified or self.lastModified or 0)}"

              echo "$json" | ${pkgs.jq}/bin/jq -S -c \
                --arg rev "$gitRev" \
                --argjson dirty "$gitDirty" \
                --arg sourceNarHash "$sourceNarHash" \
                --arg sourceLastModified "$sourceLastModified" \
                '.meta = (.meta // {}) | .meta.networkForwardingModel = ((.meta.networkForwardingModel // {}) + {
                  gitRev: $rev,
                  gitDirty: $dirty,
                  sourceNarHash: $sourceNarHash,
                  sourceLastModified: $sourceLastModified
                })' \
                | tee "$tmpdir/output-network-forwarding-model-signed.json" \
                | tee >(${pkgs.jq}/bin/jq -r '.meta.networkForwardingModel.warningMessages[]? | "WARNING: " + .' >&2) \
                | ${pkgs.jq}/bin/jq -S
            '';
          };

          compile-and-build-forwarding-model = pkgs.writeShellApplication {
            name = "compile-and-build-forwarding-model";

            runtimeInputs = [
              pkgs.git
              pkgs.jq
              pkgs.nix
            ];

            text = ''
              set -euo pipefail

              [ $# -ge 1 ] || { echo "usage: nix run path:${self.outPath}#compile-and-build-forwarding-model -- <compiler-inputs.nix>" >&2; exit 1; }

              INPUTS_NIX="$1"

              json="$(
                nix eval --impure --json --expr '
                  let
                    system = "'${system}'";
                    nfm = builtins.getFlake "path:${self.outPath}";
                  in
                    nfm.libBySystem.${system}.buildFromCompilerInputPath "'"$INPUTS_NIX"'"
                '
              )"

              gitRev="unknown"
              gitDirty=true
              repoRoot="$(${pkgs.git}/bin/git -C "$PWD" rev-parse --show-toplevel 2>/dev/null || true)"
              repoRemote=""
              if [[ -n "$repoRoot" ]]; then
                repoRemote="$(${pkgs.git}/bin/git -C "$repoRoot" config --get remote.origin.url 2>/dev/null || true)"
              fi
              if [[ -n "$repoRoot" && ( "''${repoRoot##*/}" == "network-forwarding-model" || "$repoRemote" == *"network-forwarding-model"* ) ]]; then
                gitRev="$(${pkgs.git}/bin/git -C "$repoRoot" rev-parse HEAD 2>/dev/null || echo "unknown")"
                if ${pkgs.git}/bin/git -C "$repoRoot" diff --quiet >/dev/null 2>&1 && ${pkgs.git}/bin/git -C "$repoRoot" diff --cached --quiet >/dev/null 2>&1; then
                  gitDirty=false
                else
                  gitDirty=true
                fi
              fi
              sourceNarHash="${self.sourceInfo.narHash or ""}"
              sourceLastModified="${toString (self.sourceInfo.lastModified or self.lastModified or 0)}"

              echo "$json" | ${pkgs.jq}/bin/jq -S -c \
                --arg rev "$gitRev" \
                --argjson dirty "$gitDirty" \
                --arg sourceNarHash "$sourceNarHash" \
                --arg sourceLastModified "$sourceLastModified" \
                '.meta = (.meta // {}) | .meta.networkForwardingModel = ((.meta.networkForwardingModel // {}) + {
                  gitRev: $rev,
                  gitDirty: $dirty,
                  sourceNarHash: $sourceNarHash,
                  sourceLastModified: $sourceLastModified
                })' \
                | tee >(${pkgs.jq}/bin/jq -r '.meta.networkForwardingModel.warningMessages[]? | "WARNING: " + .' >&2) \
                | ${pkgs.jq}/bin/jq -S
            '';
          };

          default = self.packages.${system}.debug;
        }
      );

      apps = forAll (system: {
        # Every repository in this fleet exposes `default` among its apps, so a
        # consumer (CI, another flake) has one name it can rely on without knowing
        # this repository's vocabulary. The rest of the names stay as they are.
        default = {
          type = "app";
          # `meta.mainProgram`, not a hardcoded binary name: this repository's
          # packages.default installs `network-forwarding-model-debug`, and a second
          # place that spells it would drift.
          program = "${self.packages.${system}.default}/bin/${
            self.packages.${system}.default.meta.mainProgram
          }";
        };
        debug = {
          type = "app";
          program = "${self.packages.${system}.debug}/bin/network-forwarding-model-debug";
        };

        compile-and-build-forwarding-model = {
          type = "app";
          program = "${
            self.packages.${system}.compile-and-build-forwarding-model
          }/bin/compile-and-build-forwarding-model";
        };
      });
    };
}
