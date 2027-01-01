# Claude Code configuration — full declarative management
#
# Declaratively manages every aspect of Claude Code's configuration:
#   ~/.claude/settings.json     — Core settings, permissions, hooks, sandbox, attribution (deep-merged)
#   ~/.claude/lsp.json          — LSP server configuration
#   ~/.claude.json              — MCP servers (user-scope, deep-merged)
#   ~/.claude/skills/           — Bundled + extra skills (auto-discovered)
#   ~/.claude/keybindings.json  — Keyboard shortcuts
#   ~/.claude/agents/           — Custom subagent definitions
#   ~/.claude/output-styles/    — Custom output style definitions
#   ~/.claude/rules/            — Instruction rules
#   claude-code package         — Centralized version management from claude-code flake
#
# Settings reference: https://docs.anthropic.com/en/docs/claude-code/settings
# Hooks reference:    https://docs.anthropic.com/en/docs/claude-code/hooks
# MCP reference:      https://docs.anthropic.com/en/docs/claude-code/mcp
# Skills reference:   https://docs.anthropic.com/en/docs/claude-code/skills
# Keybindings:        https://docs.anthropic.com/en/docs/claude-code/keybindings
# Subagents:          https://docs.anthropic.com/en/docs/claude-code/sub-agents
# Permissions:        https://docs.anthropic.com/en/docs/claude-code/permissions
# Sandbox:            https://docs.anthropic.com/en/docs/claude-code/sandboxing
#
{
  claude-code,
  skill-lint,
  guardrailModule,
  zai-coding-plugins,
  mcpHelpers,
}:
{
  lib,
  config,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.blackmatter.components.claude;
  settingsCfg = cfg.settings;
  permsCfg = cfg.permissions;
  attrCfg = cfg.attribution;
  sandboxCfg = cfg.sandbox;
  hooksCfg = cfg.hooks;
  keybindingsCfg = cfg.keybindings;
  agentsCfg = cfg.agents;
  outputStylesCfg = cfg.outputStyles;
  rulesCfg = cfg.rules;
  lspCfg = cfg.lsp;
  mcpCfg = cfg.mcp;
  mcpPkgsCfg = cfg.mcpPackages;
  skillsCfg = cfg.skills;
  guardrailCfg = cfg.guardrail;
  noroshiCfg = cfg.noroshi;
  ntfyServers =
    if noroshiCfg.ntfy.servers != null then noroshiCfg.ntfy.servers else [ noroshiCfg.ntfy.server ];
  skillUsageCfg = cfg.skillUsage;
  pipeGuardCfg = cfg.pipeGuard;
  inboxCfg = cfg.agentInbox;
  cachedRows = lib.filterAttrs (_: r: r.enable) cfg.cachedHooks;
  producerEnabled =
    name:
    if isDarwin then
      config.launchd.agents.${name}.enable or false
    else
      config.systemd.user.services ? ${name};
  hookCfg = cfg.hookGuard;
  hookRuntimeDir = "${config.home.homeDirectory}/${hookCfg.dir}";
  rustTools = import ./rust-tools.nix { inherit pkgs lib; };
  # The path every hook command names its binary by. `store` is the
  # historical pure interpolation; `profile` trades it for a gcrooted
  # stable path that survives GC between merges (hooksBinaryPath).
  hookExe =
    pkg: name:
    (
      if cfg.hooksBinaryPath == "profile" then
        "${config.home.profileDirectory}/bin/${name}"
      else
        "${pkg}/bin/${name}"
    );
  cachedCommand =
    r:
    lib.escapeShellArgs [
      (hookExe hookCfg.package "claude-hook")
      "cached-text"
      r.file
      "--max-age"
      (toString r.maxAgeSeconds)
      "--stale"
      r.stale
      "--absent"
      r.absent
    ];
  themeCfg = cfg.theme;

  inherit (pkgs.stdenv.hostPlatform) isLinux isDarwin;

  # ── Helpers ────────────────────────────────────────────────────────────

  # Import typed options from separate file
  claudeOpts = import ./claude-options.nix { inherit lib mcpHelpers; };

  # Conditional attribute helpers (also available via substrate hm-typed-config-helpers.nix)
  optAttr = name: value: optionalAttrs (value != null) { ${name} = value; };
  optList = name: value: optionalAttrs (value != [ ]) { ${name} = value; };
  optNested = name: value: optionalAttrs (value != { }) { ${name} = value; };

  # Recursively strip null values from attrsets (prevents "Expected X, but received null" in Claude/Cursor settings)
  stripNulls =
    value:
    if builtins.isAttrs value then
      lib.filterAttrs (_: v: v != null) (builtins.mapAttrs (_: stripNulls) value)
    else if builtins.isList value then
      map stripNulls value
    else
      value;

  # ── Bundled skills (auto-discovered from ../skills/) ────────────────
  skillsDir = ../skills;
  bundledSkillNames =
    if builtins.pathExists skillsDir then
      builtins.attrNames (lib.filterAttrs (_: t: t == "directory") (builtins.readDir skillsDir))
    else
      [ ];
  bundledSkillFiles = lib.listToAttrs (
    map (name: lib.nameValuePair name (skillsDir + "/${name}/SKILL.md")) bundledSkillNames
  );
  allSkillFiles = bundledSkillFiles // skillsCfg.extraSkills;

  # ── LSP server map ──────────────────────────────────────────────────────

  serverEntries =
    { }
    // optionalAttrs lspCfg.nix.enable {
      nix = {
        command = "nixd";
        extensionToLanguage = {
          ".nix" = "nix";
        };
      };
    }
    // optionalAttrs lspCfg.rust.enable {
      rust = {
        command = "rust-analyzer";
        extensionToLanguage = {
          ".rs" = "rust";
        };
      };
    }
    // optionalAttrs lspCfg.typescript.enable {
      typescript = {
        command = "typescript-language-server";
        args = [ "--stdio" ];
        extensionToLanguage = {
          ".ts" = "typescript";
          ".tsx" = "typescriptreact";
          ".js" = "javascript";
          ".jsx" = "javascriptreact";
        };
      };
    }
    // optionalAttrs lspCfg.python.enable {
      python = {
        command = "basedpyright-langserver";
        args = [ "--stdio" ];
        extensionToLanguage = {
          ".py" = "python";
        };
      };
    }
    // optionalAttrs lspCfg.go.enable {
      go = {
        command = "gopls";
        extensionToLanguage = {
          ".go" = "go";
        };
      };
    }
    // optionalAttrs lspCfg.lua.enable {
      lua = {
        command = "lua-language-server";
        extensionToLanguage = {
          ".lua" = "lua";
        };
      };
    }
    // optionalAttrs lspCfg.bash.enable {
      bash = {
        command = "bash-language-server";
        args = [ "start" ];
        extensionToLanguage = {
          ".sh" = "shellscript";
          ".bash" = "shellscript";
        };
      };
    }
    // optionalAttrs lspCfg.zig.enable {
      zig = {
        command = "zls";
        extensionToLanguage = {
          ".zig" = "zig";
        };
      };
    }
    // optionalAttrs lspCfg.ruby.enable {
      ruby = {
        command = "ruby-lsp";
        extensionToLanguage = {
          ".rb" = "ruby";
        };
      };
    }
    // optionalAttrs lspCfg.cpp.enable {
      cpp = {
        command = "clangd";
        args = [
          "--background-index"
          "--clang-tidy"
          "--header-insertion=iwyu"
        ];
        extensionToLanguage = {
          ".c" = "c";
          ".h" = "c";
          ".cpp" = "cpp";
          ".cxx" = "cpp";
          ".cc" = "cpp";
          ".hpp" = "cpp";
          ".hxx" = "cpp";
        };
      };
    }
    // lspCfg.extraServers;

  # ── MCP servers from anvil + service-level + extras ────────────────────
  anvilServers = config.blackmatter.components.anvil.generatedServers;

  # Service-level MCP servers (zoekt, codesearch, amimori, kurage, shinryu,
  # mado) still read from services.* — but through the ONE projector now:
  # the gated entries are contract data (services.*.mcp.serverEntry,
  # mcpServerOpts-shaped since substrate 8298cd0) and mkResolvedServers
  # resolves them exactly as it resolves anvil's registry and extraServers.
  # The third spelling — raw wire dicts merged verbatim, no wrappers, no
  # enable semantics — is gone.
  serviceMcpServers = mcpHelpers.mkResolvedServers pkgs (
    { }
    // optionalAttrs (mcpCfg.zoektMcp.enable && config.services.zoekt.mcp.serverEntry != { }) {
      zoekt = config.services.zoekt.mcp.serverEntry;
    }
    // optionalAttrs (mcpCfg.codesearch.enable && config.services.codesearch.mcp.serverEntry != { }) {
      # Repath codesearch's MCP to the pleme-io workspace root. Its serverEntry
      # ships `args = ["mcp"]` with no project path, so `codesearch mcp` binds to
      # whatever cwd Claude Code launched it from (historically drzln/curupira),
      # never indexing this workspace. `codesearch mcp [PATH]` takes the project
      # root as a positional arg — append it so the MCP always operates over
      # ~/code/github/pleme-io. CODESEARCH_LMDB_MAP_SIZE_MB (from the base entry)
      # is preserved by the `//` merge.
      codesearch =
        let
          base = config.services.codesearch.mcp.serverEntry;
        in
        base
        // {
          args = (base.args or [ "mcp" ]) ++ [ "${config.home.homeDirectory}/code/github/pleme-io" ];
        };
    }
    // optionalAttrs (mcpCfg.amimori.enable && config.services.amimori.mcp.serverEntry != { }) {
      amimori = config.services.amimori.mcp.serverEntry;
    }
    // optionalAttrs (mcpCfg.kurageMcp.enable && config.services.kurage.mcp.serverEntry != { }) {
      kurage = config.services.kurage.mcp.serverEntry;
    }
    // optionalAttrs (mcpCfg.shinryuMcp.enable && config.services.shinryu.mcp.serverEntry != { }) {
      shinryu = config.services.shinryu.mcp.serverEntry;
    }
    # mado — the GPU terminal's full session/pane/output/attention/vigy/tear
    # tool surface, so Claude Code can fully control mado (CLAUDE-FOR-MADO.md).
    # Reads the hermetic entry from blackmatter-mado; `or {}` keeps eval safe if
    # that module isn't on the node.
    // optionalAttrs (
      mcpCfg.madoMcp.enable && (config.blackmatter.components.mado.mcp.serverEntry or { }) != { }
    ) { mado = config.blackmatter.components.mado.mcp.serverEntry; }
  );

  # extraServers is the claude-only arm of the ONE entry contract
  # (substrate mcpServerOpts): resolved through the same mkResolvedServers
  # the anvil registry uses, so enable filtering, env/envFiles, transport
  # and wrapper generation behave identically on both paths. Disabled
  # entries leave two traces instead of zero: nothing in the merged set,
  # and their names on the activation's --prune-server list so the merge
  # tool removes the stale entry from ~/.claude.json. Without that prune, a
  # disabled server whose command lives outside /nix/store (deliberately,
  # for /run/current-system stability) would survive every activation
  # forever: the stale-entry rules only reach store paths.
  extraServersLive = mcpHelpers.mkResolvedServers pkgs mcpCfg.extraServers;
  disabledExtraServers = attrNames (filterAttrs (_: s: !s.enable) mcpCfg.extraServers);

  mcpServers = anvilServers // serviceMcpServers // extraServersLive;

  # ── Managed MCP config (deep-merged into ~/.claude.json) ──────────────

  managedConfig = optionalAttrs (mcpServers != { }) { inherit mcpServers; };
  hasManagedConfig = managedConfig != { };

  # JSON blob written to a nix store file for the activation script
  managedConfigFile = pkgs.writeText "claude-managed-config.json" (builtins.toJSON managedConfig);

  # Claude Code reads MCP servers from ~/.claude.json (user scope)
  claudeConfigPath = "${config.home.homeDirectory}/.claude.json";

  # ── skill-lint (the skill-usage recorder) ───────────────────────────
  # From the overlay when the consumer applies it, as guardrail is. The
  # flake input is the fallback because skillUsage defaults ON: a consumer
  # that never applied this overlay must still evaluate, not fail on a
  # missing attribute for a feature it never asked for.
  skillLintPkg = pkgs.skill-lint or skill-lint.packages.${pkgs.stdenv.hostPlatform.system}.default;

  # ── Config merge tool (Rust, zero deps) ─────────────────────────────
  # Deep-merges Nix-managed JSON into user config files and removes
  # stale entries with missing binaries (GC'd nix store paths).
  configMergeBinary = rustTools.configMerge;

  # ── Nord frost statusline (Rust, zero deps) ─────────────────────────
  statuslineBinary =
    pkgs.runCommand "claude-nord-statusline"
      {
        nativeBuildInputs = [
          pkgs.rustc
          pkgs.stdenv.cc
        ];
      }
      ''
        mkdir -p $out/bin
        rustc --edition 2021 -O -o $out/bin/claude-nord-statusline ${./statusline.rs}
      '';

  # ── Managed settings (deep-merged into ~/.claude/settings.json) ─────
  #
  # Assembles all typed Nix options into a JSON blob that gets deep-merged
  # into the user's ~/.claude/settings.json.
  #
  # Settings with confirmed defaults are ALWAYS written (fully explicit config).
  # Settings without defaults (nullOr) are only written when explicitly set.
  # Lists are only written when non-empty.

  # mado read-only MCP tools — lifted onto the allow-list when
  # `mcp.madoMcp.autoAllow` so Claude can OBSERVE mado without prompting. The
  # mutating tools are deliberately excluded (they stay on the ask path). See
  # CLAUDE-FOR-MADO.md.
  madoAutoAllowTools = optionals (mcpCfg.madoMcp.enable && mcpCfg.madoMcp.autoAllow) [
    "mcp__mado__status"
    "mcp__mado__list_sessions"
    "mcp__mado__get_output"
    "mcp__mado__snapshot_grid"
    "mcp__mado__recent_dirs_list"
    "mcp__mado__frame_perf"
    "mcp__mado__version"
  ];

  permsObj =
    { }
    // optAttr "defaultMode" permsCfg.defaultMode
    // optList "allow" (permsCfg.allow ++ madoAutoAllowTools)
    // optList "deny" permsCfg.deny
    // optList "ask" permsCfg.ask
    // optList "additionalDirectories" permsCfg.additionalDirectories;

  attrObj = { } // optAttr "commit" attrCfg.commit // optAttr "pr" attrCfg.pr;

  sandboxFsObj =
    { }
    // optList "allowWrite" sandboxCfg.filesystem.allowWrite
    // optList "denyWrite" sandboxCfg.filesystem.denyWrite
    // optList "denyRead" sandboxCfg.filesystem.denyRead;

  sandboxNetObj = {
    # Confirmed defaults — always written
    inherit (sandboxCfg.network) allowAllUnixSockets allowLocalBinding;
  }
  // optList "allowUnixSockets" sandboxCfg.network.allowUnixSockets
  // optList "allowedDomains" sandboxCfg.network.allowedDomains;

  sandboxObj = {
    # Confirmed defaults — always written
    inherit (sandboxCfg)
      enabled
      autoAllowBashIfSandboxed
      allowUnsandboxedCommands
      enableWeakerNestedSandbox
      enableWeakerNetworkIsolation
      ;
  }
  // optList "excludedCommands" sandboxCfg.excludedCommands
  // optNested "filesystem" sandboxFsObj
  // optNested "network" sandboxNetObj;

  managedSettings = {
    # ── Confirmed defaults (always written to settings.json) ──
    # These match Claude Code's built-in defaults per the JSON schema.
    # Setting them explicitly makes the config fully reproducible and
    # visible at the Nix layer without consulting external docs.
    inherit (settingsCfg)
      showTurnDuration # true
      terminalProgressBarEnabled # true
      spinnerTipsEnabled # false — fleet default, see options
      respectGitignore # true
      includeGitInstructions # true
      includeCoAuthoredBy # false — STEALTH; see options
      autoMemoryEnabled # true
      cleanupPeriodDays # 90 — fleet default, see options
      prefersReducedMotion # false
      disableAllHooks # false
      enableAllProjectMcpServers # false
      teammateMode
      ; # "auto"
  }
  # ── No confirmed default (only written when explicitly set) ──
  // optAttr "model" settingsCfg.model
  // optAttr "effortLevel" settingsCfg.effortLevel
  // optAttr "language" settingsCfg.language
  // optAttr "outputStyle" settingsCfg.outputStyle
  // optAttr "apiKeyHelper" settingsCfg.apiKeyHelper
  // optAttr "alwaysThinkingEnabled" settingsCfg.alwaysThinkingEnabled
  // optAttr "fastModePerSessionOptIn" settingsCfg.fastModePerSessionOptIn
  // optAttr "autoCompactWindow" settingsCfg.autoCompactWindow
  // optAttr "autoUpdatesChannel" settingsCfg.autoUpdatesChannel
  // optAttr "plansDirectory" settingsCfg.plansDirectory
  // optList "claudeMdExcludes" settingsCfg.claudeMdExcludes
  // optNested "env" settingsCfg.env
  // optList "companyAnnouncements" settingsCfg.companyAnnouncements
  // optList "availableModels" settingsCfg.availableModels
  // optAttr "skipDangerousModePermissionPrompt" settingsCfg.skipDangerousModePermissionPrompt
  // optList "enabledMcpjsonServers" settingsCfg.enabledMcpjsonServers
  // optList "disabledMcpjsonServers" settingsCfg.disabledMcpjsonServers
  # Auth
  // optAttr "forceLoginMethod" settingsCfg.forceLoginMethod
  // optAttr "forceLoginOrgUUID" settingsCfg.forceLoginOrgUUID
  # Nested objects
  // optNested "permissions" permsObj
  // optNested "attribution" attrObj
  // {
    sandbox = sandboxObj;
  }
  // optNested "hooks" (stripNulls hooksCfg)
  # Statusline
  // optionalAttrs themeCfg.statusline.enable {
    statusLine = {
      type = "command";
      command = hookExe statuslineBinary "claude-nord-statusline";
    };
  }
  # Escape hatch
  // settingsCfg.extraSettings;

  hasManagedSettings = managedSettings != { };
  rawSettingsFile = pkgs.writeText "claude-managed-settings.json" (builtins.toJSON managedSettings);
  renderedSettings = rustTools.render {
    name = "claude-managed-settings";
    raw = rawSettingsFile;
    dir = hookRuntimeDir;
    inherit (hookCfg) guardEvents;
    # The probe runs inside the build sandbox, where only /nix/store exists.
    # Under hooksBinaryPath = "profile" the commands point at
    # config.home.profileDirectory — populated by THIS activation, so absent
    # at render time and refused by the probe (receipt: guardrail-config-gated
    # '3 hook(s) refused; nothing rendered', 2026-12-22). Store-mode commands
    # keep the probe; profile-mode existence is guaranteed by home.packages
    # in the same generation.
    probe = hookCfg.probe.enable && cfg.hooksBinaryPath == "store";
    runner = hookCfg.package;
  };
  managedSettingsFile =
    if hookCfg.enable then "${renderedSettings}/settings.json" else rawSettingsFile;

  claudeSettingsPath = "${config.home.homeDirectory}/.claude/settings.json";

  # ── Keybindings JSON ─────────────────────────────────────────────────
  keybindingsJson = {
    bindings = map (context: {
      inherit context;
      bindings = keybindingsCfg.bindings.${context};
    }) (attrNames keybindingsCfg.bindings);
  };

in
{
  imports = [
    guardrailModule
    ./desktop/home.nix
    ./tool-shell.nix
    (import ./providers.nix { inherit zai-coding-plugins; })
  ];

  options.blackmatter.components.claude = {
    enable = mkEnableOption "Claude Code configuration";

    package = mkOption {
      type = types.package;
      default = claude-code.packages.${pkgs.stdenv.hostPlatform.system}.default;
      defaultText = literalExpression "claude-code.packages.\${pkgs.stdenv.hostPlatform.system}.default";
      description = ''
        Claude Code package to install. Defaults to the latest version from the
        claude-code flake input, ensuring consistent updates across all nodes.
      '';
    };

    pruneStaleHooks = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Remove a settings.json hook whose commands all live in /nix/store and
        that the current managed settings no longer declare: a hook from an old
        generation. A hook with a command outside the store is the user's and is
        kept. false keeps every merged hook, the behaviour before 2026-10-22.
      '';
    };

    hookGuard = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = ''
          Run every command hook through `claude-hook run`, invoked from
          `dir`. A hook whose program is missing, crashes or exits with a code
          it did not mean fails open: exit 0 and one stderr line naming the
          hook and the cause. Only a typed deny (a JSON block or deny decision,
          or exit 2) from an event in `guardEvents` blocks. Every /nix/store
          path in a hook command is reached through `dir`, a link swapped by
          each activation, so settings.json names no store path that can be
          collected under it. false writes the raw commands, the behaviour
          before 2026-12-22.
        '';
      };

      package = mkOption {
        type = types.package;
        default = rustTools.claudeHook;
        defaultText = literalExpression "the claude-hook binary built from module/claude-hook.rs";
        description = "The hook runner: `run`, `cached-text` and `render`.";
      };

      dir = mkOption {
        type = types.str;
        default = ".claude/hook-runtime";
        description = "Home-relative link to this generation's hook runtime: bin/claude-hook and store/<name> for every store path a hook names.";
      };

      guardEvents = mkOption {
        type = types.listOf types.str;
        default = [
          "PreToolUse"
          "PermissionRequest"
          "PostToolUse"
          "Stop"
          "SubagentStop"
        ];
        description = "Events whose hooks may block. A hook on any other event (UserPromptSubmit, SessionStart, Notification, ...) never blocks: a deny from it fails open.";
      };

      probe.enable = mkOption {
        type = types.bool;
        default = true;
        description = ''
          At build time, refuse a hook whose program is missing from the
          closure or does not answer `<program> <subcommand> --help` with exit
          0, so a version skew fails the build, not the session.
        '';
      };
    };

    # All typed options imported from claude-options.nix
    # Covers: settings, permissions, attribution, sandbox, hooks (typed submodules),
    # keybindings, agents, outputStyles, rules, lsp, mcp, skills, theme, mcpPackages
  }
  // claudeOpts;

  # ── Config ───────────────────────────────────────────────────────────

  config = mkMerge [
    # Claude Code package installation
    (mkIf cfg.enable { home.packages = [ cfg.package ]; })

    # hooksBinaryPath = "profile": every binary a rendered hook command
    # names must be IN the profile, or the stable path is a stable 404.
    # noroshi is added by its own block below; these are the rest.
    (mkIf (cfg.enable && cfg.hooksBinaryPath == "profile") {
      home.packages = [
        guardrailCfg.package
        skillLintPkg
        hookCfg.package
        statuslineBinary
      ];
    })

    { blackmatter.components.claude.mcp.resolvedServers = mcpServers; }

    # Doctrine flow: anvil → claude. Each key in
    # `anvil.translatedSettings.claude` is applied to
    # `blackmatter.components.claude.settings.<key>` via mkDefault, so
    # anvil is the single source of truth for fleet doctrine. User /
    # profile overrides at `blackmatter.components.claude.settings.<key>`
    # still win (regular priority > mkDefault). When anvil's doctrine is
    # disabled, the translation is `{}` and this overlay does nothing —
    # the per-option defaults in claude-options.nix (currently null) then
    # apply and claude-code falls back to its own auto-detection.
    #
    # This module assumes `blackmatter-anvil` is also imported into the
    # home-manager module tree. The fleet darwinConfigurations always
    # import both; standalone consumers must do the same.
    #
    # NOTE: not gated on `cfg.enable` — gating on the same module's
    # enable triggers infinite recursion (mkIf cond → eval cfg.enable →
    # eval claude option tree → eval all definitions including this
    # mkIf → eval cond). When claude isn't enabled, the settings writes
    # are unreferenced and harmless.
    (
      let
        anvilClaudeSettings = config.blackmatter.components.anvil.translatedSettings.claude or { };
      in
      {
        blackmatter.components.claude.settings = lib.mapAttrs (_: lib.mkDefault) anvilClaudeSettings;
      }
    )

    # Auto-enable service-level MCP flags when the claude module enables them.
    # This bridges the gap between blackmatter.components.claude.mcp.zoektMcp.enable
    # and services.zoekt.mcp.enable (which gates serverEntry generation).
    (mkIf (cfg.enable && mcpCfg.zoektMcp.enable) { services.zoekt.mcp.enable = mkDefault true; })
    (mkIf (cfg.enable && mcpCfg.codesearch.enable) { services.codesearch.mcp.enable = mkDefault true; })
    (mkIf (cfg.enable && mcpCfg.amimori.enable) { services.amimori.mcp.enable = mkDefault true; })
    (mkIf (cfg.enable && mcpCfg.kurageMcp.enable) { services.kurage.mcp.enable = mkDefault true; })
    (mkIf (cfg.enable && mcpCfg.shinryuMcp.enable) { services.shinryu.mcp.enable = mkDefault true; })

    # LSP config → ~/.claude/lsp.json
    (mkIf (cfg.enable && lspCfg.enable) {
      home.file.".claude/lsp.json".text = builtins.toJSON serverEntries;
    })

    # MCP servers → deep-merged into ~/.claude.json (user scope)
    # Uses Rust binary for robust merge + stale path cleanup. Runs when there
    # is anything to merge OR anything to prune: a config whose every extra
    # server is disabled still owes ~/.claude.json their removal.
    (mkIf (cfg.enable && (hasManagedConfig || disabledExtraServers != [ ])) {
      home.activation.claude-mcp-config = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        run ${configMergeBinary}/bin/claude-config-merge \
          "${managedConfigFile}" \
          --config "${claudeConfigPath}"${
            concatMapStrings (n: " --prune-server ${escapeShellArg n}") disabledExtraServers
          }
      '';
    })

    # Skills → ~/.claude/skills/{name}/{SKILL.md + assets} (user scope)
    # Auto-discovers bundled skills from ../skills/ + merges extraSkills.
    # Bundled skills ship their whole directory (SKILL.md + any sibling asset —
    # a driver.js, an assets/ or docs/ subtree); extraSkills are single SKILL.md
    # paths. SKILL.md keeps a per-file key + byte-identical source, so the map
    # regex on config.home.file still matches and no-asset skills do not re-link.
    (mkIf (cfg.enable && skillsCfg.enable && allSkillFiles != { }) {
      home.file =
        let
          isJunk =
            n:
            lib.hasSuffix "~" n
            || lib.hasSuffix ".backup" n
            || lib.hasSuffix ".swp" n
            || n == ".DS_Store"
            || n == ".git";
          bundledFiles = lib.foldl' (
            acc: name:
            acc
            // (
              let
                e = builtins.readDir (skillsDir + "/${name}");
              in
              lib.listToAttrs (
                map (
                  entry:
                  lib.nameValuePair ".claude/skills/${name}/${entry}" (
                    {
                      source = skillsDir + "/${name}/${entry}";
                    }
                    // lib.optionalAttrs (e.${entry} == "directory") { recursive = true; }
                  )
                ) (lib.filter (n: !isJunk n) (lib.attrNames e))
              )
            )
          ) { } bundledSkillNames;
          extraFiles = lib.mapAttrs' (
            name: path: lib.nameValuePair ".claude/skills/${name}/SKILL.md" { source = path; }
          ) skillsCfg.extraSkills;
        in
        bundledFiles // extraFiles;
    })

    (mkIf (cfg.enable && cachedRows != { }) {
      assertions = lib.mapAttrsToList (name: r: {
        assertion = r.mode == "live" || producerEnabled r.producer;
        message = "blackmatter.components.claude.cachedHooks.${name} is cached but its producer `${r.producer}` is not an enabled ${
          if isDarwin then "launchd agent" else "systemd user service"
        }: nothing renders ${r.file}. Enable the producer or set mode = \"live\".";
      }) cachedRows;

      blackmatter.components.claude.hooks = lib.zipAttrsWith (_: lib.concatLists) (
        lib.mapAttrsToList (
          _: r:
          lib.genAttrs r.events (_: [
            {
              hooks = [
                (
                  {
                    type = "command";
                    command = if r.mode == "cached" then cachedCommand r else r.live;
                  }
                  // lib.optionalAttrs (r.timeout != null) { inherit (r) timeout; }
                )
              ];
            }
          ])
        ) cachedRows
      );
    })

    # Guardrail → Claude Code hook registrations. guardrail's own module
    # (imported above) owns the option types, ~/.config/guardrail and the
    # validate gate; this block only registers its subcommands.
    (mkIf (cfg.enable && guardrailCfg.enable) {
      # PreToolUse hooks:
      #   • checkTools → guardrail check (Bash, plus every tool a typed rule names)
      #   • Grep|Glob  → guardrail search-nudge (advisory-only; steers toward
      #                  codesearch — mcp__codesearch__search_exact for
      #                  regex/literal, semantic_search for intent. Never
      #                  denies today, see guardrail's promote-to-deny TODO).
      blackmatter.components.claude.hooks.PreToolUse = [
        {
          matcher = lib.concatStringsSep "|" guardrailCfg.checkTools;
          hooks = [
            {
              type = "command";
              command = hookExe guardrailCfg.package "guardrail" + " check";
            }
          ];
        }
        {
          matcher = "Grep|Glob";
          hooks = [
            {
              type = "command";
              command = hookExe guardrailCfg.package "guardrail" + " search-nudge";
            }
          ];
        }
      ]
      ++ lib.optional (guardrailCfg.toolInputLimits != [ ]) {
        matcher = lib.concatStringsSep "|" (
          lib.unique (lib.concatMap (l: l.tools) guardrailCfg.toolInputLimits)
        );
        hooks = [
          {
            type = "command";
            command = hookExe guardrailCfg.package "guardrail" + " input-limit";
          }
        ];
      };

      # PostToolUse hooks:
      #   • Grep|Glob   → advisory context nudging the next lookup toward the
      #                   codesearch index.
      #   • Bash|Write  → mint nudge: the call just created a repo ROOT under
      #                   the org root (or a repo-defining file in one), so
      #                   route the name through /naming before it sets.
      #
      # ★ WHY THE MINT NUDGE IS A HOOK AND NOT PROSE (measured 2026-09-23).
      # An agent scaffolded a new fleet tool and named it with an ad-hoc `rg`
      # sweep. The `naming` skill was DEPLOYED, its description already fires
      # on "minting any new crate / repo / doctrine / primitive", and a
      # research pass in the same session had just named the naming law and
      # the skill by name. Every advisory surface was correct and present, and
      # none of them reached the moment the name was chosen. A hook rides the
      # tool call that mints the thing, which is that moment.
      #
      # Advisory only — it never blocks. Naming is a judgement, and it stays
      # silent for work INSIDE an existing repo, because a nudge that fires on
      # every mkdir is one the reader learns to skip.
      blackmatter.components.claude.hooks.PostToolUse = [
        {
          matcher = "Grep|Glob";
          hooks = [
            {
              type = "command";
              command = hookExe guardrailCfg.package "guardrail" + " search-advise";
            }
          ];
        }
        {
          matcher = "Bash|Write";
          hooks = [
            {
              type = "command";
              command = hookExe guardrailCfg.package "guardrail" + " mint-advise";
            }
          ];
        }
      ];
    })

    # Generic hooks → `guardrail hook <Event>`, registered only for an event
    # that has at least one action, so an unconfigured event costs nothing.
    # The registrations above stay as they are: they are today's behaviour,
    # byte-for-byte, and each is also expressible as an action here.
    (mkIf (cfg.enable && guardrailCfg.enable) {
      blackmatter.components.claude.hooks = lib.mapAttrs (event: matcher: [
        (
          {
            hooks = [
              {
                type = "command";
                command = hookExe guardrailCfg.package "guardrail" + " hook ${event}";
              }
            ];
          }
          // lib.optionalAttrs (matcher != null) { inherit matcher; }
        )
      ]) guardrailCfg.hookRegistrations;
    })

    # Noroshi → signal-fire alerts when the agent is done or waiting.
    # The guardrail block's mirror image: same file-owned-by-module /
    # type-owned-by-binary seam, opposite axis (what the operator must be
    # TOLD, not what the agent must not DO).
    (mkIf (cfg.enable && noroshiCfg.enable) {
      home.packages = [ pkgs.noroshi ];

      home.file.".config/noroshi/noroshi.yaml".text = builtins.toJSON (
        {
          mention = noroshiCfg.mention;
          host = noroshiCfg.host;
          events = noroshiCfg.events;
          render = {
            inherit (noroshiCfg.render)
              detail
              markdown
              project
              branch
              session
              ;
            said_max = noroshiCfg.render.saidMax;
            quote_claude = noroshiCfg.render.quoteClaude;
          }
          // lib.optionalAttrs (noroshiCfg.render.headlines != { }) {
            inherit (noroshiCfg.render) headlines;
          };
        }
        // lib.optionalAttrs (noroshiCfg.webhookUrlFile != null) {
          webhook_url_file = noroshiCfg.webhookUrlFile;
        }
        // lib.optionalAttrs (noroshiCfg.ntfy.topicFile != null) {
          ntfy = {
            servers = ntfyServers;
            inherit (noroshiCfg.ntfy) priorities tags titles;
            topic_file = noroshiCfg.ntfy.topicFile;
          }
          // lib.optionalAttrs (noroshiCfg.ntfy.click != null) { inherit (noroshiCfg.ntfy) click; }
          // lib.optionalAttrs (noroshiCfg.ntfy.fallback != null) {
            fallback = {
              inherit (noroshiCfg.ntfy.fallback) server;
            }
            // lib.optionalAttrs (noroshiCfg.ntfy.fallback.proxy != null) {
              inherit (noroshiCfg.ntfy.fallback) proxy;
            }
            // lib.optionalAttrs (noroshiCfg.ntfy.fallback.delivery != { }) {
              inherit (noroshiCfg.ntfy.fallback) delivery;
            };
          };
        }
      );

      # One hook per SIGNALLED event only. A `silent` event is not wired at
      # all, so turning one off costs nothing at run time rather than
      # spawning a process that decides to say nothing.
      blackmatter.components.claude.hooks = lib.mapAttrs (_: _: [
        {
          hooks = [
            {
              type = "command";
              command = hookExe pkgs.noroshi "noroshi" + " hook";
            }
          ];
        }
      ]) (lib.filterAttrs (_: policy: policy == "signal") noroshiCfg.events);
    })

    (mkIf (cfg.enable && inboxCfg.package != null) (
      let
        exe = lib.getExe inboxCfg.package;
        state =
          if inboxCfg.stateFile != null then
            inboxCfg.stateFile
          else
            "${config.xdg.stateHome}/plantao-inbox/state.json";
        topic = if inboxCfg.topicFile != null then inboxCfg.topicFile else noroshiCfg.ntfy.topicFile;
        servers =
          if inboxCfg.server != null then
            [ inboxCfg.server ]
          else if inboxCfg.servers != null then
            inboxCfg.servers
          else
            ntfyServers;
        row = cfg.cachedHooks.plantao-inbox;
        renderEnv = lib.optionalAttrs row.enable {
          PLANTAO_INBOX_RENDER_FILE = row.file;
          PLANTAO_INBOX_STALE_SECONDS = toString inboxCfg.staleSeconds;
          PLANTAO_INBOX_DIGEST_HOURS = toString inboxCfg.digestHours;
          PLANTAO_INBOX_MAX_LINES = toString inboxCfg.maxLines;
        };
        caEnv = lib.optionalAttrs inboxCfg.poll.caBundle {
          SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
        };
        pollArgs = [
          exe
          "poll"
          state
          (toString topic)
          (lib.concatStringsSep "," servers)
        ]
        ++ lib.optional (inboxCfg.poll.alertsUrl != null) inboxCfg.poll.alertsUrl;
        events =
          lib.optional inboxCfg.sessionStart.enable "SessionStart"
          ++ lib.optional inboxCfg.userPromptSubmit.enable "UserPromptSubmit";
      in
      {
        assertions = [
          {
            assertion = !inboxCfg.poll.enable || topic != null;
            message = "blackmatter.components.claude.agentInbox.poll needs a topic file: set agentInbox.topicFile or noroshi.ntfy.topicFile.";
          }
        ];

        blackmatter.components.claude.cachedHooks.plantao-inbox = {
          enable = lib.mkDefault (events != [ ]);
          mode = lib.mkDefault (if inboxCfg.poll.enable then "cached" else "live");
          events = lib.mkDefault events;
          file = lib.mkDefault "${dirOf state}/hook.txt";
          maxAgeSeconds = lib.mkDefault inboxCfg.staleSeconds;
          stale = lib.mkDefault "plantao: inbox blind (the poller has not rendered for {age})";
          absent = lib.mkDefault "plantao: inbox blind (no render yet: the poller has not run)";
          live = lib.mkDefault (
            lib.concatStringsSep " " [
              exe
              "hook"
              (lib.escapeShellArg state)
              (toString inboxCfg.staleSeconds)
              (toString inboxCfg.digestHours)
              (toString inboxCfg.maxLines)
            ]
          );
          producer = lib.mkDefault "plantao-inbox";
          timeout = lib.mkDefault inboxCfg.timeoutSeconds;
        };

        launchd.agents.plantao-inbox = mkIf (isDarwin && inboxCfg.poll.enable) {
          enable = true;
          config = {
            ProgramArguments = pollArgs;
            EnvironmentVariables = caEnv // renderEnv;
            StartInterval = inboxCfg.poll.intervalSeconds;
            RunAtLoad = true;
            # A health poller at background QoS reads as an outage: under
            # sustained load the poller is starved past its curl timeouts and
            # the hook reports blind (cid, 2026-12-08: failures only inside
            # load extremes, zero on plo where the same code runs at normal
            # priority; the path itself 200s at ~60 ms when foreground).
            ProcessType = "Adaptive";
            LowPriorityIO = false;
          };
        };

        systemd.user.services.plantao-inbox = mkIf (isLinux && inboxCfg.poll.enable) {
          Unit.Description = "plantao inbox: poll the ntfy topic for fleet alerts";
          Service = {
            Type = "oneshot";
            ExecStart = lib.escapeShellArgs pollArgs;
            Environment = lib.mapAttrsToList (k: v: "${k}=${v}") (caEnv // renderEnv);
          };
        };

        systemd.user.timers.plantao-inbox = mkIf (isLinux && inboxCfg.poll.enable) {
          Unit.Description = "plantao inbox poll";
          Timer = {
            OnBootSec = "30s";
            OnUnitActiveSec = "${toString inboxCfg.poll.intervalSeconds}s";
          };
          Install.WantedBy = [ "timers.target" ];
        };
      }
    ))

    # Skill usage → one log line per skill invocation, for keep / merge /
    # retire decisions made from counts. Same hook seam as guardrail and
    # noroshi; the binary owns the record type and the log path.
    #
    # Two events, because a skill is invoked two ways: the model calls the
    # `Skill` tool (PreToolUse, matcher `Skill`), or the operator types
    # `/<skill>` (UserPromptSubmit, which takes no matcher). The recorder
    # decides which prompts are skill invocations, and exits 0 with no output
    # on everything else — a UserPromptSubmit hook's stdout reaches the
    # session, and exit 2 from either hook blocks it.
    (mkIf (cfg.enable && skillUsageCfg.enable) (
      let
        record = [
          {
            type = "command";
            command = hookExe skillLintPkg "skill-lint" + " usage record";
          }
        ];
      in
      {
        blackmatter.components.claude.hooks = {
          PreToolUse = [
            {
              matcher = "Skill";
              hooks = record;
            }
          ]
          ++ lib.optional skillUsageCfg.mcp.enable {
            matcher = "mcp__.*";
            hooks = record;
          };
          UserPromptSubmit = [
            {
              hooks = [
                {
                  type = "command";
                  command =
                    hookExe skillLintPkg "skill-lint"
                    + " usage record${lib.optionalString (!skillUsageCfg.prompts.enable) " --no-prompts"}";
                }
              ];
            }
          ];
        };
      }
    ))

    # ── pipe-guard: the lie-verdict lock ────────────────────────────────
    # A verification piped into tail/head/wc throws away its own exit code,
    # and a backgrounded task's notification reports the filter's 0 as the
    # verdict (two red builds believed green, 2026-12-29). The hook refuses
    # the command shape before it runs; same seam as the usage recorder, and
    # it fails open so it can never wedge a session.
    (mkIf (cfg.enable && pipeGuardCfg.enable) {
      blackmatter.components.claude.hooks.PreToolUse = [
        {
          matcher = "Bash";
          hooks = [
            {
              type = "command";
              command = hookExe skillLintPkg "skill-lint" + " pipe-guard";
            }
          ];
        }
      ];
    })

    # Settings → deep-merged into ~/.claude/settings.json
    # Consolidates all settings: core, permissions, hooks, sandbox,
    # attribution, statusline, and extraSettings into a single merge.
    (mkIf (cfg.enable && hasManagedSettings && hookCfg.enable) {
      home.file.${hookCfg.dir}.source = "${renderedSettings}/runtime";
    })

    (mkIf (cfg.enable && hasManagedSettings) {
      home.activation.claude-settings-config =
        lib.hm.dag.entryAfter ([ "writeBoundary" ] ++ lib.optional hookCfg.enable "linkGeneration")
          ''
            run mkdir -p "$(dirname "${claudeSettingsPath}")"
            run ${configMergeBinary}/bin/claude-config-merge \
              "${managedSettingsFile}" \
              --config "${claudeSettingsPath}"${
                lib.optionalString (!cfg.pruneStaleHooks) " --keep-stale-hooks"
              }${lib.optionalString hookCfg.enable " --managed-hook-prefix ${lib.escapeShellArg "${hookRuntimeDir}/"}"}
          '';
    })

    # Keybindings → ~/.claude/keybindings.json
    (mkIf (cfg.enable && keybindingsCfg.enable && keybindingsCfg.bindings != { }) {
      home.file.".claude/keybindings.json".text = builtins.toJSON keybindingsJson;
    })

    # Subagents → ~/.claude/agents/{name}.md
    (mkIf (cfg.enable && agentsCfg.enable && agentsCfg.definitions != { }) {
      home.file = lib.mapAttrs' (
        name: path: lib.nameValuePair ".claude/agents/${name}.md" { source = path; }
      ) agentsCfg.definitions;
    })

    # Output styles → ~/.claude/output-styles/{name}.md
    (mkIf (cfg.enable && outputStylesCfg.enable && outputStylesCfg.definitions != { }) {
      home.file = lib.mapAttrs' (
        name: path: lib.nameValuePair ".claude/output-styles/${name}.md" { source = path; }
      ) outputStylesCfg.definitions;
    })

    # Rules → ~/.claude/rules/{name}.md
    (mkIf (cfg.enable && rulesCfg.enable && rulesCfg.definitions != { }) {
      home.file = lib.mapAttrs' (
        name: path: lib.nameValuePair ".claude/rules/${name}.md" { source = path; }
      ) rulesCfg.definitions;
    })

    # CLAUDE.md → ~/.claude/CLAUDE.md, as an OUT-OF-STORE symlink into a live
    # checkout (see the long note on the option in claude-options.nix for why
    # this one is not store-rendered like `rules` above).
    #
    # `mkOutOfStoreSymlink` takes the path as-is instead of importing it, so
    # the deployed link resolves to the operator's working tree and an edit
    # lands without a rebuild — while the content lives in a git repo, which
    # is the whole point.
    (mkIf (cfg.enable && cfg.claudeMd.enable && cfg.claudeMd.source != null) {
      # A relative source would render a link relative to ~/.claude and dangle
      # silently — the file simply would not load, with no error anywhere.
      assertions = [
        {
          assertion = lib.hasPrefix "/" cfg.claudeMd.source;
          message =
            "blackmatter.components.claude.claudeMd.source must be an ABSOLUTE path "
            + "(got ${cfg.claudeMd.source}). A relative path renders a dangling link "
            + "under ~/.claude and CLAUDE.md silently stops loading.";
        }
      ];

      home.file.".claude/CLAUDE.md".source = config.lib.file.mkOutOfStoreSymlink cfg.claudeMd.source;
    })

    # MCP packages → home.packages (installed to PATH)
    (mkIf (cfg.enable && mcpPkgsCfg.enable) (
      let
        # Helper: only include package if it exists in pkgs (many MCP servers not yet in nixpkgs)
        optPkg = name: if builtins.hasAttr name pkgs then [ pkgs.${name} ] else [ ];
        optPkgIf = cond: name: optionals cond (optPkg name);
      in
      {
        home.packages =
          with pkgs;
          # NIX ECOSYSTEM
          (optPkgIf (mcpPkgsCfg.nixos.enable && isLinux) "mcp-nixos")
          ++ (optionals (mcpPkgsCfg.nixos.enable && isDarwin) [ uv ])

          # VERSION CONTROL
          ++ (optPkgIf mcpPkgsCfg.github.enable "github-mcp-server")
          ++ (optPkgIf mcpPkgsCfg.gitea.enable "gitea-mcp-server")

          # CLOUD & INFRASTRUCTURE
          ++ (optPkgIf mcpPkgsCfg.kubernetes.enable "mcp-k8s-go")
          ++ (optPkgIf mcpPkgsCfg.aks.enable "aks-mcp-server")
          ++ (optPkgIf mcpPkgsCfg.grafana.enable "mcp-grafana")
          ++ (optPkgIf mcpPkgsCfg.terraform.enable "terraform-mcp-server")
          ++ (optPkgIf mcpPkgsCfg.fluxcd.enable "fluxcd-operator-mcp")

          # BROWSER AUTOMATION
          ++ (optPkgIf mcpPkgsCfg.playwright.enable "playwright-mcp")

          # DEVELOPMENT TOOLS
          ++ (optPkgIf mcpPkgsCfg.languageServer.enable "mcp-language-server")

          # MCP INFRASTRUCTURE & UTILITIES
          ++ (optPkgIf mcpPkgsCfg.mcphost.enable "mcphost")
          ++ (optPkgIf mcpPkgsCfg.toolhive.enable "toolhive")
          ++ (optPkgIf (mcpPkgsCfg.proxy.enable && isLinux) "mcp-proxy")
          ++ (optPkgIf (mcpPkgsCfg.chatmcp.enable && isLinux) "chatmcp")

          # PYTHON MCP ECOSYSTEM (Linux only)
          ++ (optionals (mcpPkgsCfg.pythonSdk.enable && isLinux && builtins.hasAttr "mcp" python313Packages) [
            python313Packages.mcp
          ])
          ++ (optionals (
            mcpPkgsCfg.fastmcp.enable && isLinux && builtins.hasAttr "fastmcp" python313Packages
          ) [ python313Packages.fastmcp ])
          ++ (optionals (
            mcpPkgsCfg.mcpadapt.enable && isLinux && builtins.hasAttr "mcpadapt" python313Packages
          ) [ python313Packages.mcpadapt ])
          ++ (optionals (
            mcpPkgsCfg.docling.enable && isLinux && builtins.hasAttr "docling-mcp" python313Packages
          ) [ python313Packages.docling-mcp ])
          ++ (optionals (
            mcpPkgsCfg.fastapiMcp.enable && isLinux && builtins.hasAttr "fastapi-mcp" python313Packages
          ) [ python313Packages.fastapi-mcp ])
          ++ (optionals (
            mcpPkgsCfg.djangoMcp.enable && isLinux && builtins.hasAttr "django-mcp-server" python313Packages
          ) [ python313Packages.django-mcp-server ])

          # HASKELL MCP ECOSYSTEM
          ++ (optionals (mcpPkgsCfg.haskellMcp.enable && builtins.hasAttr "mcp" haskellPackages) [
            haskellPackages.mcp
          ])
          ++ (optionals (
            mcpPkgsCfg.haskellMcpServer.enable && builtins.hasAttr "mcp-server" haskellPackages
          ) [ haskellPackages.mcp-server ])
          ++ (optionals (
            mcpPkgsCfg.ptyMcpServer.enable && builtins.hasAttr "pty-mcp-server" haskellPackages
          ) [ haskellPackages.pty-mcp-server ]);
      }
    ))
  ];
}
