{
  description = "Blackmatter Claude — Claude Code integration (LSP, Zoekt, Codesearch, MCP servers)";

  inputs = {
    nixpkgs.follows = "substrate/nixpkgs";
    substrate = {
      url = "github:pleme-io/substrate";
    };
    claude-code = {
      url = "github:sadjow/claude-code-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # guardrail is a substrate.rust.tool consumer: its only input is
    # `substrate` (nixpkgs is pre-bound inside the tool kit), so the
    # dedupe hook is `substrate`, not `nixpkgs`.
    guardrail = {
      url = "github:pleme-io/guardrail";
      inputs.substrate.follows = "substrate";
    };
    skill-lint = {
      url = "github:pleme-io/skill-lint";
      inputs.substrate.follows = "substrate";
    };
    noroshi = {
      url = "github:pleme-io/noroshi";
      inputs.substrate.follows = "substrate";
    };
    zai-coding-plugins = {
      url = "github:zai-org/zai-coding-plugins";
      flake = false;
    };
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      substrate,
      claude-code,
      guardrail,
      skill-lint,
      noroshi,
      zai-coding-plugins,
      ...
    }:
    (import "${substrate}/lib/blackmatter-component-flake.nix") {
      inherit self nixpkgs;
      name = "blackmatter-claude";
      description = "Claude Code integration — LSP, MCP servers, skills, guardrails";
      modules.homeManager = import ./module {
        inherit claude-code skill-lint zai-coding-plugins;
        # The ONE MCP entry contract: substrate's mcpServerOpts + its
        # resolver. extraServers used to be a freeform wire attrset (then a
        # freeform+enable duplicate of this very shape) — one concept under
        # two shapes is the debt this closes. anvil remains the registry;
        # extraServers is the claude-only escape hatch, but its entries are
        # the same type and resolve through the same projector, so
        # `enable = false` means the same thing on both paths.
        mcpHelpers = import "${substrate}/lib/hm/mcp-helpers.nix" { lib = nixpkgs.lib; };
        guardrailModule = guardrail.homeManagerModules.default;
      };
      modules.darwin = ./module/desktop/darwin.nix;
      overlay = final: prev: {
        guardrail = guardrail.packages.${prev.stdenv.hostPlatform.system}.default;
        guardrail-rules = guardrail + "/rules";
        skill-lint = skill-lint.packages.${prev.stdenv.hostPlatform.system}.default;
        claude-desktop = final.callPackage ./module/desktop/package.nix { };
        zai-mcp-server = final.callPackage ./module/zai-mcp-server { };
        noroshi = noroshi.packages.${prev.stdenv.hostPlatform.system}.default;
      };
      # `claude-config-merge.rs` / `statusline.rs` are zero-dependency
      # binaries compiled directly with `rustc` (no Cargo.toml — see the
      # header comments in module/*.rs). Their `#[cfg(test)]` unit tests
      # therefore have no `cargo test` to run under; wire them into
      # `checks.<system>` directly via `rustc --test`, so `nix flake check`
      # (and the blackmatter aggregator's fleet-wide check roll-up) proves
      # them on every change instead of relying on a human remembering to
      # run them by hand.
      # `nix run .#claude-desktop-bump` (repo root) rewrites the Desktop pin.
      extraApps = pkgs: {
        claude-desktop-bump = {
          type = "app";
          program = "${
            pkgs.runCommand "claude-desktop-bump"
              {
                nativeBuildInputs = [
                  pkgs.rustc
                  pkgs.stdenv.cc
                ];
              }
              ''
                mkdir -p $out/bin
                rustc --edition 2021 -O -o $out/bin/claude-desktop-bump ${./module/desktop/bump.rs}
              ''
          }/bin/claude-desktop-bump";
        };
      };

      extraChecks =
        pkgs:
        let
          lib = nixpkgs.lib;
          rustTools = import ./module/rust-tools.nix { inherit pkgs lib; };

          # ── skill-lint BASELINE-DEBT LIST ─────────────────────────────
          # 13 of this repo's 22 skills are missing `metadata.last_verified`.
          # They are EXEMPTED here, not fixed, and deliberately not fixed by a
          # bot: skill-lint's own doctrine is that clearing a freshness field
          # means a human actually re-read the skill, and "a bot bumping a date
          # to go green manufactures a false claim, which is worse than the
          # stale one it replaced." This corpus already has 65 skills sharing
          # one identical date — the exact damage that made the field a weak
          # signal. Stamping 13 more would deepen it to buy a green.
          #
          # Same shape as the fleet's other baseline-debt gates
          # (tools/fluxlint.py + fluxlint-baseline.txt, action-shell-lint):
          # existing violations are recorded and do NOT fail the build; anything
          # NEW does. The debt shrinks only when a human verifies a skill and
          # deletes its line — never by the list growing.
          #
          # ONE HONEST WEAKNESS, named rather than buried: exemption is
          # DIRECTORY-level, not violation-level, because skill-lint has no
          # per-finding baseline flag. A skill on this list is not checked for
          # anything, so it could also lose its `description` or break its
          # frontmatter and stay green. Violation-level baselining is a
          # skill-lint change (a `--baseline <file>` argument), and it is the
          # load-bearing fix; this list is the honest interim until then.
          #
          # MERGED 2026-10-01, debt carried, not cleared. Twelve of the thirteen
          # entries were folded into two skills: the nine FinOps practices into
          # `finops` (each practice kept whole under finops/references/), and
          # anomaly-recurrence + controller-detection-axis + escalation-ladder
          # into `controller-anomaly-axes`. The merge was mechanical, not a human
          # re-read, so the two survivors inherit the debt and stay listed.
          # Counted 2026-10-01: 14 skills, 3 on this list, 11 gated.
          skillDebt = [
            "controller-anomaly-axes"
            "finops"
            "starfish-protocol"
          ];

          # The gated subset, as a REAL directory tree (builtins.path, not
          # linkFarm — skill-lint's skill_dirs() calls DirEntry::file_type(),
          # which does not follow symlinks, so a farm of symlinks discovers
          # zero skills and the gate would pass having scanned nothing).
          #
          # A skill is gated unless its top-level directory name is on the debt
          # list, so every NEWLY ADDED skill is gated automatically — which is
          # precisely the class that shipped broken elsewhere in the fleet (a
          # new SKILL.md with no frontmatter at all).
          gatedSkills = builtins.path {
            name = "blackmatter-claude-skills-gated";
            path = ./skills;
            filter =
              path: _type:
              let
                rel = lib.removePrefix "${toString ./skills}/" (toString path);
              in
              !(builtins.elem (builtins.head (lib.splitString "/" rel)) skillDebt);
          };
        in
        {
          claude-desktop-bump-tests =
            pkgs.runCommand "claude-desktop-bump-tests"
              {
                nativeBuildInputs = [
                  pkgs.rustc
                  pkgs.stdenv.cc
                ];
              }
              ''
                rustc --edition 2021 --test -o test-bin ${./module/desktop/bump.rs}
                ./test-bin --test-threads=1
                touch $out
              '';

          claude-config-merge-tests = rustTools.tests "claude-config-merge";

          claude-hook-tests = rustTools.tests "claude-hook";

          claude-hook-render =
            let
              raw = pkgs.writeText "raw.json" (
                builtins.toJSON {
                  hooks = {
                    UserPromptSubmit = [
                      {
                        hooks = [
                          {
                            type = "command";
                            command = lib.escapeShellArgs [
                              (lib.getExe rustTools.claudeHook)
                              "cached-text"
                              "/state/hook.txt"
                              "--max-age"
                              "300"
                              "--stale"
                              "blind {age}"
                              "--absent"
                              "blind"
                            ];
                          }
                        ];
                      }
                    ];
                  };
                }
              );
              ok = rustTools.render {
                inherit raw;
                dir = "/home/u/.claude/hook-runtime";
                guardEvents = [ "PreToolUse" ];
              };
              skewed = rustTools.render {
                name = "claude-settings-skewed";
                raw = pkgs.writeText "skewed.json" (
                  builtins.toJSON {
                    hooks.UserPromptSubmit = [
                      {
                        hooks = [
                          {
                            type = "command";
                            command = "${lib.getExe rustTools.claudeHook} no-such-subcommand /state/hook.txt";
                          }
                        ];
                      }
                    ];
                  }
                );
                dir = "/home/u/.claude/hook-runtime";
                guardEvents = [ ];
              };
              refused = pkgs.testers.testBuildFailure skewed;
            in
            pkgs.runCommand "claude-hook-render" { } ''
              grep -q '"/home/u/.claude/hook-runtime/bin/claude-hook run UserPromptSubmit open /home/u/.claude/hook-runtime/store/' ${ok}/settings.json
              ! grep -q /nix/store/ ${ok}/settings.json
              test "$(readlink ${ok}/runtime/bin/claude-hook)" = ${lib.getExe rustTools.claudeHook}
              test -x ${ok}/runtime/store/${baseNameOf rustTools.claudeHook}/bin/claude-hook
              grep -q "does not support the subcommand \`no-such-subcommand\`" ${refused}/testBuildFailure.log
              touch $out
            '';

          # The tool shell reads what bash reads: a bare `$var:r…` is text,
          # an unquoted `$var` splits, an array counts from 0.
          tool-shell-reads-as-bash =
            let
              asked = ''
                X=abc; two="1 2"; a=(x y)
                echo "$X:refs/heads/y" "$X:h" "''${a[0]}''${#a[@]}"
                for i in $two; do echo "$i"; done
              '';
              evaluated = lib.evalModules {
                modules = [
                  ./module/tool-shell.nix
                  {
                    options.blackmatter.components.claude.settings.env = lib.mkOption {
                      type = lib.types.attrsOf lib.types.str;
                    };
                    config = {
                      _module.args = { inherit pkgs; };
                      blackmatter.components.claude.toolShell.wordSplit = true;
                    };
                  }
                ];
              };
            in
            pkgs.runCommand "tool-shell-reads-as-bash" { inherit asked; } ''
              said=$(${evaluated.config.blackmatter.components.claude.settings.env.CLAUDE_CODE_SHELL} -fc "$asked")
              meant=$(${pkgs.bash}/bin/bash -c "$asked")
              echo "$said"
              test "$said" = "$meant"
              touch $out
            '';

          # ── The ONE-entry-contract gate ────────────────────────────────
          # extraServers must be substrate's mcpServerOpts, resolved by
          # mkResolvedServers — the same type and projector as anvil's
          # registry. Two assertions, each locking one direction:
          #   1. an enabled entry resolves into the wire set and a disabled
          #      one does not (the configured-off seam);
          #   2. the old freeform wire shape (`type = "stdio"`) is REFUSED
          #      at eval — the contract is typed, so a consumer passing the
          #      pre-unification shape fails the build instead of silently
          #      merging a key the projector never reads.
          extra-servers-contract =
            let
              mcpHelpers = import "${substrate}/lib/hm/mcp-helpers.nix" { inherit lib; };
              optsModule = {
                options.blackmatter.components.claude = import ./module/claude-options.nix {
                  inherit lib mcpHelpers;
                };
              };
              evalWith =
                servers:
                lib.evalModules {
                  modules = [
                    optsModule
                    { blackmatter.components.claude.mcp.extraServers = servers; }
                  ];
                };
              resolved =
                mcpHelpers.mkResolvedServers pkgs
                  (evalWith {
                    live = {
                      command = "sh";
                      args = [ "-c" "exit 0" ];
                    };
                    dead = {
                      command = "sh";
                      enable = false;
                    };
                  }).config.blackmatter.components.claude.mcp.extraServers;
              wireShapeRefused =
                let
                  # toJSON forces every entry's merge; attrNames alone is lazy
                  # and would never trip the unknown-option error.
                  forced = builtins.tryEval (
                    builtins.toJSON
                      (evalWith { bad = { type = "stdio"; command = "sh"; }; }).config.blackmatter.components.claude.mcp.extraServers
                  );
                in
                !forced.success;
            in
            pkgs.runCommand "extra-servers-contract" { }
              (
                if (builtins.attrNames resolved != [ "live" ]) then
                  ''
                    echo "extraServers contract broken: enable filtering lost, resolved = ${toString (builtins.attrNames resolved)}" >&2
                    exit 1
                  ''
                else if !wireShapeRefused then
                  ''
                    echo "extraServers contract broken: a freeform wire entry (type = \"stdio\") evaluated instead of being refused" >&2
                    exit 1
                  ''
                else
                  "touch $out"
              );

          # ── The gate: per-skill STRUCTURE, over the non-baselined set ──
          # Wired 2026-07-27. Before this, skill-lint ran in exactly ONE repo
          # (blackmatter-pleme) and all 22 skills here were validated by nothing
          # — a gate that looks at 1 of 7 repos is green because it never looks,
          # which is indistinguishable from passing. Two real defects shipped in
          # that blind spot (a SKILL.md with no frontmatter at all, another whose
          # frontmatter fails a strict YAML parse) and were found only by
          # pointing the binary at those repos by hand.
          #
          # WHY THE EMPTY MAP DIR: skill-lint loads a skill map in
          # CheckContext::from_source BEFORE any --skip-* flag is consulted, so
          # a map argument is mandatory even when every map-dependent check is
          # off. This repo has no local skill-map.d — the fleet map lives in
          # blackmatter-pleme — so the gate is handed an empty one and the three
          # map-dependent checks are skipped explicitly:
          #   --skip-sync           dir <-> map parity (no local map)
          #   --skip-map-integrity  references/domains (likewise)
          #   --skip-version        map version/lastModified (likewise)
          #
          # WHAT IS AND IS NOT COVERED — do not round this up. COVERED: 9 of 22
          # skills, plus every skill added from here on. NOT COVERED: the 13
          # baselined above, and whether any of these skills appear in the fleet
          # map at all (measured 2026-07-27: none do). Recounted 2026-10-01
          # after the merges: 11 of 14 gated, the 3 baselined above not.
          #
          # NOT VACUOUS: skill-lint's own DiscoveryChecker fails the run when
          # zero skills are found, so this can never pass having scanned
          # nothing — which also means emptying the gated set by baselining
          # everything is a hard error, not a silent green. Verified
          # red-on-broken-input before commit, not merely green.
          provider-wrapper =
            let
              fake = pkgs.writeShellScriptBin "claude" ''
                echo "args: $*"
                env
              '';
              wrap =
                name: mcpServers: extra:
                import ./module/provider-wrapper.nix {
                  inherit pkgs lib;
                  credential = "/credential";
                } {
                  claude = fake;
                  inherit name;
                  provider = {
                    command = null;
                    baseUrl = "https://example.invalid/api/anthropic";
                    keyFile = "/run/provider-key";
                    inherit mcpServers;
                    models = {
                      opus = { id = "big[1m]"; name = "Big"; };
                      sonnet = { id = "mid"; name = "Mid"; };
                      haiku = { id = "small"; name = "Small"; };
                      fable = { id = "big[1m]"; name = "Big"; };
                    };
                    env.API_TIMEOUT_MS = "3000000";
                    stdioMcpServers = { };
                    plugins = { };
                  }
                  // extra;
                };
              w = wrap "glm" { search = "https://example.invalid/mcp"; } {
                stdioMcpServers = {
                  vision = {
                    enable = true;
                    command = "/vision";
                    args = [ "--stdio" ];
                    keyEnv = "VISION_KEY";
                    env.MODE = "ZAI";
                  };
                  keyless = {
                    enable = true;
                    command = "/keyless";
                    args = [ ];
                    keyEnv = null;
                    env = { };
                  };
                  off = {
                    enable = false;
                    command = "/off";
                    args = [ ];
                    keyEnv = null;
                    env = { };
                  };
                };
                plugins = {
                  usage = {
                    enable = true;
                    path = "/plugins/usage";
                  };
                  bug = {
                    enable = false;
                    path = "/plugins/bug";
                  };
                };
              };
              bare = wrap "bare" { } { };
              failures = lib.runTests {
                testBaseUrl = {
                  expr = w.env.ANTHROPIC_BASE_URL;
                  expected = "https://example.invalid/api/anthropic";
                };
                testSessionModelIsOpus = {
                  expr = w.env.ANTHROPIC_MODEL;
                  expected = "big[1m]";
                };
                testEveryTierMapsItsIdAndName = {
                  expr = with w.env; [
                    ANTHROPIC_DEFAULT_HAIKU_MODEL
                    ANTHROPIC_DEFAULT_HAIKU_MODEL_NAME
                    ANTHROPIC_DEFAULT_FABLE_MODEL
                  ];
                  expected = [ "small" "Small" "big[1m]" ];
                };
                testProviderEnvPasses = {
                  expr = w.env.API_TIMEOUT_MS;
                  expected = "3000000";
                };
                testKeyHelperReadsTheKeyFile = {
                  expr = w.settings.apiKeyHelper;
                  expected = "/credential/bin/claude-provider-credential key /run/provider-key";
                };
                testMcpHelperSendsABearerFromTheKeyFile = {
                  expr = w.mcp.mcpServers.search.headersHelper;
                  expected = "/credential/bin/claude-provider-credential bearer /run/provider-key";
                };
                testAnthropicIdsMapToTheProvider = {
                  expr = w.settings.modelOverrides.claude-haiku-5-5;
                  expected = "small";
                };
                testConnectorsAreOff = {
                  expr = w.settings.disableClaudeAiConnectors;
                  expected = true;
                };
                testNoMcpServersMeansNoFlag = {
                  expr = lib.length bare.flags;
                  expected = 1;
                };
                testMcpFlagKeepsAPositionalPrompt = {
                  expr = lib.any (lib.hasPrefix "--mcp-config=") w.flags;
                  expected = true;
                };
                testStdioServerStartsThroughTheKeyFile = {
                  expr = w.mcp.mcpServers.vision;
                  expected = {
                    type = "stdio";
                    command = "/credential/bin/claude-provider-credential";
                    args = [ "exec" "/run/provider-key" "VISION_KEY" "/vision" "--stdio" ];
                    env.MODE = "ZAI";
                  };
                };
                testKeylessStdioServerRunsItsCommand = {
                  expr = with w.mcp.mcpServers.keyless; [ command args ];
                  expected = [ "/keyless" [ ] ];
                };
                testDisabledStdioServerIsAbsent = {
                  expr = w.mcp.mcpServers ? off;
                  expected = false;
                };
                testEnabledPluginLoadsWithPluginDir = {
                  expr = lib.filter (lib.hasPrefix "--plugin-dir=") w.flags;
                  expected = [ "--plugin-dir=/plugins/usage" ];
                };
              };
            in
            assert lib.assertMsg (failures == [ ]) "provider-wrapper: ${builtins.toJSON failures}";
            pkgs.runCommand "provider-wrapper-check" { } ''
              ANTHROPIC_API_KEY=leaked ANTHROPIC_AUTH_TOKEN=leaked ${w}/bin/claude-glm -p hello > out
              ! grep -q leaked out && touch $out
            '';
          zai-glm =
            let
              credential = pkgs.writeShellScriptBin "claude-provider-credential" ''
                file=$2 var=$3
                shift 3
                export "$var=$(cat "$file")"; exec "$@"
              '';
              stubs = {
                options.blackmatter.components.claude = {
                  enable = lib.mkEnableOption "claude";
                  package = lib.mkOption { type = lib.types.package; };
                };
                options.home.packages = lib.mkOption {
                  type = lib.types.listOf lib.types.package;
                  default = [ ];
                };
              };
              hm = lib.evalModules {
                specialArgs.pkgs = pkgs.extend (_: _: { blueApp = _: credential; });
                modules = [
                  stubs
                  (import ./module/providers.nix { inherit zai-coding-plugins; })
                  {
                    blackmatter.components.claude = {
                      enable = true;
                      package = pkgs.writeShellScriptBin "claude" "exit 0";
                      providers.glm = {
                        enable = true;
                        keyFile = "provider-key";
                      };
                    };
                  }
                ];
              };
              glm = lib.head hm.config.home.packages;
              server = pkgs.callPackage ./module/zai-mcp-server { };
              vision = "${server}/bin/zai-mcp-server";
              plugins = lib.filter (lib.hasPrefix "--plugin-dir=") glm.flags;
            in
            assert lib.assertMsg (lib.length plugins == 2) "zai-glm: expected both Z.ai plugins, got ${builtins.toJSON plugins}";
            assert lib.assertMsg (
              hm.config.blackmatter.components.claude.bearerHeadersHelper "/run/mcp token"
              == "${credential}/bin/claude-provider-credential bearer '/run/mcp token'"
            ) "zai-glm: bearerHeadersHelper must run the provider credential in bearer mode on the quoted key file";
            pkgs.runCommand "zai-glm-check" { nativeBuildInputs = [ pkgs.jq pkgs.nodejs ]; } ''
              export HOME=$TMPDIR
              server='.mcpServers."zai-mcp-server"'
              jq -e "$server.args[3] == \"${vision}\" and $server.args[2] == \"Z_AI_API_KEY\" and $server.env.Z_AI_MODE == \"ZAI\" and ($server.env | has(\"Z_AI_API_KEY\") | not)" ${glm.mcpFile}
              test -x ${vision}
              jq -e '.scripts | has("prepare") | not' ${server}/lib/node_modules/@z_ai/mcp-server/package.json
              echo sentinel.k1 > provider-key
              ! grep -q sentinel.k1 ${glm.mcpFile} ${glm}/bin/claude-glm
              mapfile -t argv < <(jq -r "$server.args[]" ${glm.mcpFile})
              printf '%s\n' \
                '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"check","version":"0"}}}' \
                '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' > requests
              (cat requests; sleep 5) | Z_AI_MODE=ZAI "$(jq -r "$server.command" ${glm.mcpFile})" "''${argv[@]}" > replies
              grep -q '"analyze_image"' replies
              ! grep -rq sentinel.k1 replies $HOME/.zai
              for p in ${lib.concatMapStringsSep " " (lib.removePrefix "--plugin-dir=") plugins}; do
                test -f $p/.claude-plugin/plugin.json
                grep -q claude-provider-credential $p/skills/*/scripts/*.mjs
                node --check $p/skills/*/scripts/*.mjs
              done
              touch $out
            '';
          token-notice =
            let
              evaluated =
                enable:
                (lib.evalModules {
                  specialArgs = { inherit pkgs; };
                  modules = [
                    {
                      options.blackmatter.components.claude = {
                        enable = lib.mkEnableOption "claude";
                        hooks = lib.mkOption {
                          type = lib.types.attrsOf (lib.types.listOf lib.types.anything);
                          default = { };
                        };
                      };
                    }
                    ./module/token-notice.nix
                    {
                      blackmatter.components.claude = {
                        enable = true;
                        tokenNotice = {
                          package = pkgs.writeShellScriptBin "shinchoku" "exit 0";
                        }
                        // enable;
                      };
                    }
                  ];
                }).config.blackmatter.components.claude.hooks;
              on = evaluated { enable = true; };
              rule = lib.head on.PostToolUse;
            in
            assert lib.assertMsg (evaluated { } == { }) "token-notice: off by default, so it registers no hook";
            assert lib.assertMsg (
              lib.attrNames on == [ "PostToolUse" ]
              && lib.length on.PostToolUse == 1
              && lib.hasSuffix "/bin/shinchoku notice" (lib.head rule.hooks).command
            ) "token-notice: on, it registers one PostToolUse hook that runs `shinchoku notice`";
            pkgs.runCommand "token-notice-check" { } "touch $out";

          skill-map =
            pkgs.runCommand "skill-map-check"
              { nativeBuildInputs = [ skill-lint.packages.${pkgs.stdenv.hostPlatform.system}.default ]; }
              ''
                skill-lint check --skills-dir ${gatedSkills} --map-dir ${pkgs.emptyDirectory} \
                  --skip-sync --skip-map-integrity --skip-version
                touch $out
              '';
        };
    };
}
