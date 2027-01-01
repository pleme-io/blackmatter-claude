# Claude Code typed options — comprehensive schema for all configuration
#
# Every option maps to a Claude Code config key. Types enforced by Nix module system.
# Extracted from default.nix for clarity and maintainability.
#
# Sources: https://docs.anthropic.com/en/docs/claude-code/settings
{ lib, mcpHelpers, ... }:
with lib;
let
  # ── Hook Entry Submodule ────────────────────────────────────────────
  # Typed hook entry with freeformType for forward compatibility.
  hookEntryOpts = { ... }: {
    freeformType = types.attrs;
    options = {
      type = mkOption {
        type = types.enum [
          "command"
          "http"
          "prompt"
          "agent"
        ];
        description = "Hook handler type: command (shell), http (webhook), prompt (LLM), agent (sub-agent).";
      };

      command = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Shell command to execute (command type).";
      };
    };
  };

  # ── Hook Rule Submodule ─────────────────────────────────────────────
  # A rule matches events/tools and dispatches to hook entries.
  hookRuleOpts = { ... }: {
    freeformType = types.attrs;
    options = {
      matcher = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Tool or event name pattern to match. Null = match all.";
      };

      hooks = mkOption {
        type = types.listOf (types.submodule hookEntryOpts);
        default = [ ];
        description = "Hook entries to run when matcher matches.";
      };
    };
  };

in
{
  # ══════════════════════════════════════════════════════════════════════
  # CORE SETTINGS → ~/.claude/settings.json
  # ══════════════════════════════════════════════════════════════════════

  settings = {
    model = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "opus";
      description = ''
        Default model for Claude Code sessions. Accepts aliases (opus, sonnet, haiku)
        or full model names (claude-opus-4-6). Leave null for auto-detection.
      '';
    };

    effortLevel = mkOption {
      type = types.nullOr (
        types.enum [
          "low"
          "medium"
          "high"
          "xhigh"
          "max"
        ]
      );
      default = null;
      example = "max";
      description = ''
        Reasoning effort level. Valid values: low, medium, high, xhigh, max.
        Fleet doctrine flows from `anvil.doctrine.intelligenceOverSpeed`
        via `anvil.translatedSettings.claude` (applied as `mkDefault`), so
        leaving this null in the fleet still resolves to "max" — anvil is
        the source of truth. Explicit values here override anvil. Null with
        no anvil overlay defers to claude-code's auto-detection.
      '';
    };

    language = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "en";
      description = "Preferred language for Claude's responses.";
    };

    outputStyle = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "Explanatory";
      description = "Output style name. Built-in: Default, Explanatory, Learning.";
    };

    apiKeyHelper = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Script path that outputs an auth token on stdout.";
    };

    cleanupPeriodDays = mkOption {
      type = types.int;
      default = 90;
      description = ''
        Days before old session transcripts are deleted. `0` disables cleanup.

        Raised from Claude Code's built-in 30 to 90. Transcripts are the only
        record of how a decision was actually reached — they back `/usage`
        attribution and the archaeology this operator routinely does across
        past sessions — and the deletion is irrecoverable. A 30-day window
        silently discards a full quarter of that.

        Not measured against disk: if `~/.claude/projects/` turns out large,
        dial this down deliberately rather than letting it default.
      '';
    };

    autoCompactWindow = mkOption {
      type = types.nullOr (types.ints.between 100000 1000000);
      default = null;
      example = 300000;
      description = ''
        Tokens of memory at which a conversation is condensed by itself, for
        every model; `/autocompact` still sets one model apart. `null` leaves
        it to Claude Code (near 400000 on a model with 1M).
      '';
    };

    autoMemoryEnabled = mkOption {
      type = types.bool;
      default = true;
      description = "Enable auto memory (MEMORY.md persistence across sessions).";
    };

    alwaysThinkingEnabled = mkOption {
      type = types.nullOr types.bool;
      default = null;
      description = ''
        Enable extended thinking (chain-of-thought) by default. Fleet
        doctrine flows from `anvil.doctrine.intelligenceOverSpeed` via
        `anvil.translatedSettings.claude` (applied as `mkDefault`), so the
        fleet resolves this to `true` even when null here. Explicit values
        override anvil. Null with no anvil overlay defers to claude-code's
        auto-detection.
      '';
    };

    includeGitInstructions = mkOption {
      type = types.bool;
      default = true;
      description = "Include git workflow instructions in system prompt.";
    };

    fastModePerSessionOptIn = mkOption {
      type = types.nullOr types.bool;
      default = null;
      description = ''
        Require per-session opt-in for fast mode (/fast). Fleet doctrine
        flows from `anvil.doctrine.intelligenceOverSpeed` via
        `anvil.translatedSettings.claude` (applied as `mkDefault`), so the
        fleet resolves this to `true` — fast mode must be explicitly
        chosen each session via /fast, never auto-enabled. Explicit values
        override anvil. Null with no anvil overlay falls back to
        claude-code's own default (false).
      '';
    };

    autoUpdatesChannel = mkOption {
      type = types.nullOr (
        types.enum [
          "stable"
          "latest"
        ]
      );
      default = null;
      description = "Auto-update channel. Irrelevant with Nix-managed package.";
    };

    plansDirectory = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Custom directory for plan file storage.";
    };

    claudeMdExcludes = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Glob patterns to exclude CLAUDE.md files from being loaded.";
    };

    env = mkOption {
      type = types.attrsOf types.str;
      default = { };
      description = "Environment variables set for all Claude Code sessions.";
    };

    companyAnnouncements = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Announcements shown in random rotation during sessions.";
    };

    availableModels = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Restrict which models users can select. Empty = all.";
    };

    # ── UI settings ──

    showTurnDuration = mkOption {
      type = types.bool;
      default = true;
      description = "Show duration of each turn in conversation.";
    };

    terminalProgressBarEnabled = mkOption {
      type = types.bool;
      default = true;
      description = "Show progress bar during long operations.";
    };

    prefersReducedMotion = mkOption {
      type = types.bool;
      default = false;
      description = "Reduce UI animations for accessibility.";
    };

    spinnerTipsEnabled = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Show rotating tips in the loading spinner.

        Defaulted OFF for this fleet. With `effortLevel = max` and
        always-thinking on, the spinner is the line the operator's eye is
        parked on for minutes at a stretch, and generic onboarding copy
        churning in that spot is motion without information. The duration and
        token counters beside it already carry the signal.

        Pure preference — flip it back per-profile if you miss them.
      '';
    };

    respectGitignore = mkOption {
      type = types.bool;
      default = true;
      description = "Respect .gitignore patterns in file picker.";
    };

    includeCoAuthoredBy = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Whether Claude Code appends a `Co-Authored-By: Claude` trailer to
        commits and PR bodies.

        Defaults to `false`, and that default is load-bearing rather than
        cosmetic: the STEALTH directive requires that every
        client-associated artifact be authored AS THE OPERATOR and never
        reveal AI involvement. An AI trailer on a commit is exactly the
        disclosure that rule forbids, and it is applied at commit time —
        after review, where nobody looks.

        Until now the live `~/.claude/settings.json` carried `false` as an
        unmanaged hand-edit with no option backing it, so the guarantee
        survived only as long as nobody re-ran the installer or set up a new
        node. Declaring it here makes it store-derived and reproducible.

        Tier-honest: this is only-mitigated, not unrepresentable — Claude
        Code can still rewrite settings.json at runtime, and Nix reconverges
        on rebuild rather than pinning the value continuously.
      '';
    };

    skipDangerousModePermissionPrompt = mkOption {
      type = types.nullOr types.bool;
      default = null;
      description = "Skip confirmation when entering bypass-permissions mode.";
    };

    disableAllHooks = mkOption {
      type = types.bool;
      default = false;
      description = "Disable all hooks and the status line command.";
    };

    enableAllProjectMcpServers = mkOption {
      type = types.bool;
      default = false;
      description = "Auto-approve all project-level MCP servers from .mcp.json.";
    };

    enabledMcpjsonServers = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Specific .mcp.json server names to auto-approve.";
    };

    disabledMcpjsonServers = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Specific .mcp.json server names to reject.";
    };

    teammateMode = mkOption {
      type = types.enum [
        "auto"
        "in-process"
        "tmux"
      ];
      default = "auto";
      description = "Agent teams execution mode: auto, in-process, or tmux.";
    };

    # ── Auth settings ──

    forceLoginMethod = mkOption {
      type = types.nullOr (
        types.enum [
          "claudeai"
          "console"
        ]
      );
      default = null;
      description = "Force a specific login method.";
    };

    forceLoginOrgUUID = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Auto-select organization by UUID during login.";
    };

    # ── Escape hatch ──

    extraSettings = mkOption {
      type = types.attrs;
      default = { };
      description = "Arbitrary additional keys merged into ~/.claude/settings.json.";
    };
  };

  # ══════════════════════════════════════════════════════════════════════
  # PERMISSIONS
  # ══════════════════════════════════════════════════════════════════════

  permissions = {
    defaultMode = mkOption {
      type = types.nullOr (
        types.enum [
          "default"
          "acceptEdits"
          "plan"
          "dontAsk"
          "bypassPermissions"
        ]
      );
      default = null;
      description = "Default permission mode for new sessions.";
    };

    allow = mkOption {
      type = types.listOf types.str;
      default = [
        # The five always-on pleme-io MCPs are default-enabled below in
        # the `mcp` and `mcpPackages` blocks. Auto-approving their tool
        # invocations matches the fleet-wide expectation that these
        # are background substrate tools an agent uses without
        # operator-per-call confirmation. Other MCPs (atlassian, kurage,
        # mado, …) deliberately remain on the ask path because their
        # actions are external + visible.
        #
        # If you need to deviate per-host, append to `permissions.allow`
        # rather than overriding (lists merge), or move a pattern into
        # `permissions.ask` to explicitly require confirmation.
        "mcp__zoekt__search"
        "mcp__zoekt__list_repos"
        "mcp__codesearch__semantic_search"
        "mcp__codesearch__find_references"
        "mcp__codesearch__get_file_chunks"
        "mcp__codesearch__find_databases"
        "mcp__codesearch__index_status"
        "mcp__github__*"
        "mcp__kubernetes__*"
        "mcp__fluxcd__*"
        # engenho-mcp is read-only by construction (P0 ships 4 reader
        # tools sourced from kikai's on-disk state). All responses
        # are secret-material-free by type. Writer layer (P2) will
        # introduce a separate `mcp__engenho_writer__*` prefix that
        # stays on the ask path with saguão passport gating.
        "mcp__engenho__*"
      ];
      description = ''
        Tool patterns to auto-approve without prompting.

        Default approves the five always-on pleme-io MCPs (zoekt,
        codesearch, github, kubernetes, fluxcd) — they are background
        substrate tools used continuously by agents and prompting on
        every call breaks flow. Other MCPs stay on the ask path.
      '';
    };

    deny = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Tool patterns to block entirely (checked first, highest priority).";
    };

    ask = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Tool patterns that always require user confirmation.";
    };

    additionalDirectories = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Extra directories Claude can access beyond project root.";
    };
  };

  # ══════════════════════════════════════════════════════════════════════
  # ATTRIBUTION
  # ══════════════════════════════════════════════════════════════════════

  attribution = {
    commit = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Text appended to git commit messages.";
    };

    pr = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Text appended to pull request descriptions.";
    };
  };

  # ══════════════════════════════════════════════════════════════════════
  # SANDBOX
  # ══════════════════════════════════════════════════════════════════════

  sandbox = {
    enabled = mkOption {
      type = types.bool;
      default = false;
      description = "Enable command sandboxing.";
    };

    autoAllowBashIfSandboxed = mkOption {
      type = types.bool;
      default = true;
      description = "Auto-approve all bash commands when sandbox is enabled.";
    };

    excludedCommands = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Commands that run outside the sandbox.";
    };

    allowUnsandboxedCommands = mkOption {
      type = types.bool;
      default = true;
      description = "Allow dangerouslyDisableSandbox escape hatch.";
    };

    enableWeakerNestedSandbox = mkOption {
      type = types.bool;
      default = false;
      description = "Use weaker sandbox inside Docker/containers.";
    };

    enableWeakerNetworkIsolation = mkOption {
      type = types.bool;
      default = false;
      description = "Allow TLS trust service access on macOS.";
    };

    filesystem = {
      allowWrite = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "Paths where write access is allowed.";
      };

      denyWrite = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "Paths where write access is denied.";
      };

      denyRead = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "Paths where read access is denied.";
      };
    };

    network = {
      allowUnixSockets = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "Unix socket paths that sandboxed commands can access.";
      };

      allowAllUnixSockets = mkOption {
        type = types.bool;
        default = false;
        description = "Allow access to all Unix sockets.";
      };

      allowLocalBinding = mkOption {
        type = types.bool;
        default = false;
        description = "Allow binding to localhost ports.";
      };

      allowedDomains = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "Domain allowlist for outbound network traffic.";
      };
    };
  };

  # ══════════════════════════════════════════════════════════════════════
  # HOOKS — now with typed submodules
  # ══════════════════════════════════════════════════════════════════════

  # Sibling of `hooks` (which is attrsOf (listOf rule) and cannot carry a
  # scalar): how rendered hook commands name their binaries. See the
  # description for the dangling-store-path receipt.
  hooksBinaryPath = mkOption {
    type = types.enum [
      "store"
      "profile"
    ];
    default = "store";
    description = ''
      Where the hook commands this module renders point. `store`
      interpolates the package's /nix/store path: pure, but the deployed
      ~/.claude/settings.json outlives it, so a GC between merges leaves
      every hook failing with exit 127 until the next rebuild re-renders
      (receipts: rust_guardrail-0.1.31 dangling fleet-wide 2026-12-22;
      the 2026-10-22 clean_stale_hooks note before it — that fix removes
      the dead entry, this one keeps it alive). `profile` points at
      config.home.profileDirectory/bin/<name>: a stable path every
      generation keeps gcrooted, so the rendered command never dangles.
      The packages the commands name are added to home.packages under
      `profile`, so the path exists by construction.
    '';
  };

  hooks = mkOption {
    type = types.attrsOf (types.listOf (types.submodule hookRuleOpts));
    default = { };
    example = {
      PreToolUse = [
        {
          matcher = "Bash";
          hooks = [
            {
              type = "command";
              command = "/path/to/validate.sh";
            }
          ];
        }
      ];
      Stop = [
        {
          hooks = [
            {
              type = "command";
              command = "/path/to/on-stop.sh";
            }
          ];
        }
      ];
    };
    description = ''
      Lifecycle hooks mapped to Claude Code events. Each event maps to a list
      of rule objects with an optional matcher and a hooks list.

      Events: PreToolUse, PostToolUse, PostToolUseFailure, UserPromptSubmit,
      Stop, SessionStart, SessionEnd, Notification, SubagentStart, SubagentStop,
      TaskCompleted, InstructionsLoaded, ConfigChange, WorktreeCreate,
      WorktreeRemove, PreCompact, PermissionRequest, TeammateIdle.

      Hook types: command (shell script, exit 0=proceed, 2=block),
      http (webhook), prompt (LLM evaluation), agent (sub-agent task).
    '';
  };

  # ══════════════════════════════════════════════════════════════════════
  # KEYBINDINGS
  # ══════════════════════════════════════════════════════════════════════

  keybindings = {
    enable = mkOption {
      type = types.bool;
      default = false;
      description = "Deploy custom keybindings to ~/.claude/keybindings.json.";
    };

    bindings = mkOption {
      type = types.attrsOf (types.attrsOf (types.nullOr types.str));
      default = { };
      example = {
        Chat = {
          "ctrl+e" = "chat:externalEditor";
        };
        Global = {
          "ctrl+t" = "app:toggleTodos";
        };
      };
      description = "Keybinding overrides by context. Set action to null to unbind.";
    };
  };

  # ══════════════════════════════════════════════════════════════════════
  # SUBAGENTS
  # ══════════════════════════════════════════════════════════════════════

  agents = {
    enable = mkOption {
      type = types.bool;
      default = true;
      description = "Deploy custom subagent definitions to ~/.claude/agents/.";
    };

    definitions = mkOption {
      type = types.attrsOf types.path;
      default = { };
      description = "Custom subagent .md files. Keys = names, values = paths.";
    };
  };

  # ══════════════════════════════════════════════════════════════════════
  # OUTPUT STYLES
  # ══════════════════════════════════════════════════════════════════════

  outputStyles = {
    enable = mkOption {
      type = types.bool;
      default = true;
      description = "Deploy custom output styles to ~/.claude/output-styles/.";
    };

    definitions = mkOption {
      type = types.attrsOf types.path;
      default = { };
      description = "Custom output style .md files. Keys = names, values = paths.";
    };
  };

  # ══════════════════════════════════════════════════════════════════════
  # RULES
  # ══════════════════════════════════════════════════════════════════════

  rules = {
    enable = mkOption {
      type = types.bool;
      default = true;
      description = "Deploy instruction rules to ~/.claude/rules/.";
    };

    definitions = mkOption {
      type = types.attrsOf types.path;
      default = { };
      description = "Rule .md files. Keys = names, values = paths.";
    };
  };

  # ══════════════════════════════════════════════════════════════════════
  # CLAUDE.md — the core-level steering file
  # ══════════════════════════════════════════════════════════════════════
  #
  # `~/.claude/CLAUDE.md` loads in EVERY session across EVERY org, and until
  # this option existed it was the one steering surface outside the
  # blackmatter+rebuild loop: a hand-maintained regular file, in no git repo,
  # rendered by nothing. No history, no review, no redistribution — one disk
  # loss from gone. Every sibling surface (skills, agents, rules, settings,
  # MCP) is declared here; this closes the gap.
  #
  # ★ IT IS AN OUT-OF-STORE SYMLINK, ON PURPOSE, AND `source` IS A STRING.
  #
  # The obvious wiring — `home.file.".claude/CLAUDE.md".source = ./CLAUDE.md`
  # — copies the file into the nix store and links it read-only. That is
  # correct for `rules` and `agents`, which change rarely and are authored as
  # a unit. It is wrong here: the operator edits this file mid-session, and
  # making each edit a push → flake bump → rebuild loop would push it back out
  # of maintenance by making maintenance expensive. The observed failure mode
  # is not "someone edited the store copy", it is "the file stopped being
  # anywhere at all".
  #
  # So the type is `str`, never `types.path`. A `types.path` — or a bare
  # unquoted `./CLAUDE.md` — is COPIED INTO THE STORE at evaluation, and the
  # deployed link then points at an immutable snapshot: edits still appear to
  # work (the file is writable in the checkout) while the session keeps
  # reading the frozen copy. Green, silent, and wrong. A string stays a plain
  # filesystem path, so `mkOutOfStoreSymlink` links the live checkout and an
  # edit is visible to the next session with no rebuild.
  claudeMd = {
    enable = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Link ~/.claude/CLAUDE.md to a live git checkout via an out-of-store
        symlink, so the core steering file is version-controlled without
        making an edit cost a rebuild.

        Default false: the file is operator-personal, so a consumer opts in
        and supplies its own `source`.
      '';
    };

    source = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "/Users/alice/code/github/pleme-io/nix/claude/CLAUDE.md";
      description = ''
        ABSOLUTE path to the CLAUDE.md inside a live checkout.

        Deliberately a string, not a path: a `types.path` is copied into the
        nix store, which freezes the content and silently breaks live editing
        (see the note above this option). An `assertion` rejects a relative
        value, which would otherwise render a dangling link.
      '';
    };
  };

  # ══════════════════════════════════════════════════════════════════════
  # LSP
  # ══════════════════════════════════════════════════════════════════════

  lsp = {
    enable = mkOption {
      type = types.bool;
      default = true;
      description = "Enable LSP server configuration via ~/.claude/lsp.json.";
    };

    nix.enable = mkOption {
      type = types.bool;
      default = true;
      description = "nixd — Nix language server";
    };
    rust.enable = mkOption {
      type = types.bool;
      default = true;
      description = "rust-analyzer — Rust language server";
    };
    typescript.enable = mkOption {
      type = types.bool;
      default = true;
      description = "typescript-language-server";
    };
    python.enable = mkOption {
      type = types.bool;
      default = true;
      description = "basedpyright — Python language server";
    };
    go.enable = mkOption {
      type = types.bool;
      default = true;
      description = "gopls — Go language server";
    };
    lua.enable = mkOption {
      type = types.bool;
      default = true;
      description = "lua-language-server";
    };
    bash.enable = mkOption {
      type = types.bool;
      default = true;
      description = "bash-language-server";
    };
    zig.enable = mkOption {
      type = types.bool;
      default = true;
      description = "zls — Zig language server";
    };
    ruby.enable = mkOption {
      type = types.bool;
      default = true;
      description = "ruby-lsp — Ruby language server";
    };
    cpp.enable = mkOption {
      type = types.bool;
      default = true;
      description = "clangd — C/C++ language server";
    };

    extraServers = mkOption {
      type = types.attrs;
      default = { };
      description = "Additional LSP server entries for lsp.json.";
    };
  };

  # ══════════════════════════════════════════════════════════════════════
  # MCP (simplified — servers come from anvil)
  # ══════════════════════════════════════════════════════════════════════

  mcp = {
    zoektMcp.enable = mkOption {
      type = types.bool;
      default = false;
      description = "Enable zoekt-mcp (reads from services.zoekt.mcp.serverEntry).";
    };

    codesearch.enable = mkOption {
      type = types.bool;
      default = false;
      description = "Enable codesearch MCP (reads from services.codesearch.mcp.serverEntry).";
    };

    amimori.enable = mkOption {
      type = types.bool;
      default = false;
      description = "Enable amimori MCP (reads from services.amimori.mcp.serverEntry).";
    };

    kurageMcp.enable = mkOption {
      type = types.bool;
      default = false;
      description = "Enable kurage MCP — Cursor Cloud Agents bridge (reads from services.kurage.mcp.serverEntry).";
    };

    shinryuMcp.enable = mkOption {
      type = types.bool;
      default = false;
      description = "Enable shinryu-mcp — Shinryū analytical query plane for cross-signal SQL over Parquet (reads from services.shinryu.mcp.serverEntry).";
    };

    madoMcp = {
      enable = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Register mado's MCP server (reads from
          `blackmatter.components.mado.mcp.serverEntry`) so Claude Code can fully
          control mado — sessions, panes, output, attention, vigy + the safra
          board. Requires the blackmatter-mado module on the same node. See
          CLAUDE-FOR-MADO.md.
        '';
      };
      autoAllow = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Lift mado's READ-ONLY MCP tools (status / list_sessions / get_output /
          snapshot_grid / recent_dirs_list / frame_perf / version) onto the
          permission allow-list so Claude can observe mado without a prompt. The
          MUTATING tools (spawn_term / send_keys / switch_session /
          tear_new_session / config_set / attention_set / simulate_chord) stay on
          the ask path regardless. Default false (every mado tool on ask).
        '';
      };
    };

    extraServers = mkOption {
      type = types.attrsOf (types.submodule mcpHelpers.mcpServerOpts);
      default = { };
      description = ''
        Additional MCP servers merged on top of anvil-generated and
        service-level. ONE entry contract fleet-wide: substrate's
        mcpServerOpts, the same type anvil's registry uses, resolved through
        the same mkResolvedServers — so `enable` (default true), env/envFiles,
        transport, package and wrapper generation mean the same thing here as
        on the anvil path. `extraServers.<name>.enable = false` keeps the
        declaration but drops the server from resolvedServers and prunes it
        from ~/.claude.json on the next activation. Entries are typed, not
        freeform wire: a `type = "stdio"` key is an eval error, transport is
        the option.
      '';
    };

    resolvedServers = mkOption {
      type = types.attrs;
      readOnly = true;
      description = "The merged MCP server set written to ~/.claude.json (anvil // service-level // extraServers). Derived; read it to project a subset elsewhere, such as Claude Desktop.";
    };
  };

  # ══════════════════════════════════════════════════════════════════════
  # SKILLS
  # ══════════════════════════════════════════════════════════════════════

  skills = {
    enable = mkOption {
      type = types.bool;
      default = true;
      description = "Deploy bundled skills to ~/.claude/skills/.";
    };

    extraSkills = mkOption {
      type = types.attrsOf types.path;
      default = { };
      description = "Additional skill files. Keys = names, values = SKILL.md paths.";
    };
  };

  # ══════════════════════════════════════════════════════════════════════
  # NOROSHI — signal-fire alerts when the agent is done or waiting
  # ══════════════════════════════════════════════════════════════════════
  #
  # The other axis of the guardrail block above. guardrail is what the agent
  # must NOT do; noroshi is what the operator must be TOLD. Same shape on
  # purpose: a typed option surface here, a `~/.config/noroshi/noroshi.yaml`
  # the module owns, and a Rust binary that owns the type.
  #
  # This surface is generic — WHICH events matter and WHERE they go is left
  # to the consumer. The private values (a webhook secret path, a Discord
  # user id) belong in a private module, never here.

  noroshi = {
    enable = mkOption {
      type = types.bool;
      default = false;
      description = "Enable noroshi lifecycle alerts (agent done / waiting on you).";
    };

    webhookUrlFile = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "/Users/you/.config/noroshi/webhook";
      description = ''
        Path to a file whose contents are the Discord webhook URL. Read at
        RUN time, never at eval time — a SOPS-materialised secret must not
        land in a world-readable Nix store path. Null ⇒ noroshi is deployed
        and configured but can deliver nothing, and says so via
        `noroshi check` rather than failing silently.
      '';
    };

    mention = mkOption {
      type = types.str;
      default = "";
      example = "<@123456789012345678>";
      description = "Discord mention prefix on every message. Empty ⇒ none.";
    };

    host = mkOption {
      type = types.str;
      default = "";
      description = "Machine label, so two workstations are distinguishable in one channel.";
    };

    events = mkOption {
      type = types.attrsOf (
        types.enum [
          "signal"
          "silent"
        ]
      );
      default = {
        Stop = "signal";
        Notification = "signal";
        SubagentStop = "silent";
        SessionEnd = "silent";
      };
      description = ''
        Per-event policy, keyed by Claude Code event name. Known to this
        build: Stop (main agent finished its turn), Notification (waiting on
        you), SubagentStop (a background agent finished — chatty),
        SessionEnd. An event with no entry is `silent`, so a new upstream
        event never starts paging you.

        Only events set to `signal` get a hook wired at all, so a silent
        event costs nothing at run time.
      '';
    };

    ntfy = {
      server = mkOption {
        type = types.str;
        default = "https://ntfy.sh";
        description = "The single ntfy server base URL, kept as the older spelling of `servers`: it is the whole list while `servers` is null.";
      };

      servers = mkOption {
        type = types.nullOr (types.nonEmptyListOf types.str);
        default = null;
        description = "Every ntfy server base URL, in order; null is `[ server ]`. noroshi publishes each message to every one (a fan-out: one down never stops the others), and the agent inbox reads the first that answers. Put the fleet's own ntfy first and keep ntfy.sh after it for the phone.";
      };

      topicFile = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "/Users/you/.config/noroshi/ntfy-topic";
        description = ''
          Path to a file holding the ntfy topic. On a public server the topic
          is the only credential, so it is a secret: read at RUN time, never
          rendered into the Nix store. Null ⇒ the ntfy backend is off.
        '';
      };

      priorities = mkOption {
        type = types.attrsOf (types.ints.between 1 5);
        default = { };
        example = {
          Stop = 5;
          Notification = 4;
        };
        description = "ntfy priority per event (1 min … 5 urgent); an event not listed gets 3.";
      };

      tags = mkOption {
        type = types.attrsOf (types.listOf types.str);
        default = { };
        description = "ntfy tags per event (emoji shortcodes render as icons).";
      };

      titles = mkOption {
        type = types.attrsOf types.str;
        default = { };
        description = "ntfy title per event; an event not listed gets noroshi's headline.";
      };

      click = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "URL opened when the ntfy notification is tapped. Null ⇒ none.";
      };

      fallback = mkOption {
        type = types.nullOr (
          types.submodule {
            options = {
              server = mkOption {
                type = types.str;
                description = "The second ntfy server.";
              };
              proxy = mkOption {
                type = types.nullOr types.str;
                default = null;
                description = "The relay the fallback route goes through; null sends directly.";
              };
              delivery = mkOption {
                type = types.attrs;
                default = { };
                description = "noroshi delivery policy for the fallback route (attempts, backoff_ms, direct_fallback).";
              };
            };
          }
        );
        default = null;
        description = "noroshi ntfy.fallback: a second server that gets a message only after a server in `servers` refused or failed it. Null ⇒ none. Unlike `servers`, it does not carry every message.";
      };
    };

    render = {
      detail = mkOption {
        type = types.enum [
          "minimal"
          "context"
        ];
        default = "minimal";
        description = ''
          `minimal`: host, event and a short session label only.
          `context`: adds the project and branch, what Claude asked for
          (Notification) and the start of Claude's last reply (Stop). That text
          leaves the machine for the configured backends.
        '';
      };

      markdown = mkOption {
        type = types.bool;
        default = true;
        description = "Render the body as markdown (quote block plus a code-styled footer).";
      };

      saidMax = mkOption {
        type = types.ints.between 40 4000;
        default = 280;
        description = "Maximum characters of Claude's text quoted in the body.";
      };

      project = mkOption {
        type = types.bool;
        default = true;
        description = "Name the repo (git root, else the working directory) in the title and footer.";
      };

      branch = mkOption {
        type = types.bool;
        default = true;
        description = "Name the current git branch in the footer.";
      };

      session = mkOption {
        type = types.bool;
        default = true;
        description = "Show the short session label in the footer.";
      };

      quoteClaude = mkOption {
        type = types.bool;
        default = true;
        description = "Quote Claude's message or last reply in the body (context detail only).";
      };

      headlines = mkOption {
        type = types.attrsOf types.str;
        default = { };
        example = {
          Stop = "Done";
          "Notification:permission_prompt" = "Approve me";
        };
        description = ''
          Headline overrides keyed by event, or `Event:notification_type`.
          Merged over noroshi's built-in headlines.
        '';
      };
    };
  };

  cachedHooks = mkOption {
    type = types.attrsOf (
      types.submodule {
        options = {
          enable = mkOption {
            type = types.bool;
            default = true;
            description = "Register this row's hook.";
          };
          mode = mkOption {
            type = types.enum [
              "cached"
              "live"
            ];
            default = "cached";
            description = "cached: the hook prints `file` through `claude-hook cached-text` (hookGuard.package: a file read, independent of the guardrail). live: the hook runs `live`, the program that computes the text now.";
          };
          events = mkOption {
            type = types.listOf types.str;
            description = "The Claude Code hook events this row answers.";
          };
          file = mkOption {
            type = types.str;
            description = "The text the producer renders atomically (temp file, then rename).";
          };
          maxAgeSeconds = mkOption {
            type = types.ints.positive;
            description = "Past this age the reader prints `stale` above the last text, so a dead producer is named, never silent.";
          };
          stale = mkOption {
            type = types.str;
            description = "The line printed above a text older than maxAgeSeconds; `{age}` is its age.";
          };
          absent = mkOption {
            type = types.str;
            description = "The line printed when the file does not exist or cannot be read.";
          };
          live = mkOption {
            type = types.str;
            description = "The command the hook ran before the row was cached; mode live runs it.";
          };
          producer = mkOption {
            type = types.str;
            description = "The launchd agent (darwin) or systemd user service (Linux) that renders `file`. A cached row whose producer is not enabled fails evaluation.";
          };
          timeout = mkOption {
            type = types.nullOr types.ints.positive;
            default = null;
            description = "Claude Code's kill timeout for the hook, in seconds. Null: Claude Code's default.";
          };
        };
      }
    );
    default = { };
    description = ''
      Hook texts computed by a producer in the background and read by the hook,
      so a hook answers in one file read under any load. One row per text; the
      reader is `claude-hook cached-text`, the same for every row.
    '';
  };

  # ══════════════════════════════════════════════════════════════════════
  # AGENT INBOX — fleet health alerts as session context
  # ══════════════════════════════════════════════════════════════════════

  agentInbox = {
    package = mkOption {
      type = types.nullOr types.package;
      default = null;
      description = ''
        The inbox program. It answers two verbs: `poll <stateFile> <topicFile>
        <servers> [<alertsUrl>]` (servers comma-separated, the first that
        answers is read) reads the ntfy topic with ntfy's poll API and folds what it
        reads into the state file; `hook <stateFile> <staleSeconds>
        <digestHours> <maxLines>` prints one line per open alert, nothing when
        all is clear, and a `plantao: inbox blind (reason)` line when it cannot
        vouch for the state. Null: no source, so nothing is wired.
      '';
    };

    sessionStart.enable = mkOption {
      type = types.bool;
      default = true;
      description = "Print the open alerts as context when a session starts.";
    };

    userPromptSubmit.enable = mkOption {
      type = types.bool;
      default = true;
      description = "Print the open alerts as context with every prompt.";
    };

    poll = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = ''
          Run `poll` in the background (a launchd agent on darwin, a systemd
          user timer on Linux). The hooks only read the state file: a poll of
          ntfy.sh measured 1.0 to 1.5 s from ryn, over the hooks' 500 ms budget.
        '';
      };

      caBundle = mkOption {
        type = types.bool;
        default = true;
        description = ''
          Hand the poller nixpkgs' cacert bundle as SSL_CERT_FILE. A launchd
          agent inherits no shell environment, so curl had no trust store and
          every poll failed TLS verification (curl exit 60, 2026-10-28). False
          leaves the environment untouched.
        '';
      };

      intervalSeconds = mkOption {
        type = types.ints.between 15 3600;
        default = 60;
        description = "Seconds between polls.";
      };

      alertsUrl = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = ''
          Base URL of the metrics store that holds vmalert's ALERTS series
          (`poll <stateFile> <topicFile> <server> <alertsUrl>`). Each poll
          reads the firing set and closes every Alertmanager alert that no
          longer fires, so a Resolved message that never reached the topic
          does not hold an alert open forever (rio's SystemdUnitFailed for
          pleme-gitops-facts, 2026-10-28). A store that does not answer closes
          nothing. Null: off; alerts close only on their Resolved message.
        '';
      };
    };

    topicFile = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "File holding the ntfy topic, read at run time. Null: noroshi.ntfy.topicFile.";
    };

    server = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "One ntfy server base URL, the older spelling of `servers`: when set it is the whole list. Null: `servers`.";
    };

    servers = mkOption {
      type = types.nullOr (types.nonEmptyListOf types.str);
      default = null;
      description = "The ntfy servers the poller reads, in order: each poll reads the first that answers and records which one it read. Null: noroshi.ntfy.servers.";
    };

    stateFile = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "The inbox state. Null: `$XDG_STATE_HOME/plantao-inbox/state.json`.";
    };

    staleSeconds = mkOption {
      type = types.ints.between 30 86400;
      default = 300;
      description = "A state not polled for longer than this makes the hooks say blind.";
    };

    digestHours = mkOption {
      type = types.ints.between 1 168;
      default = 26;
      description = "No plantao digest seen for longer than this makes the hooks say blind: alerts older than ntfy's cache can only come back through a digest.";
    };

    maxLines = mkOption {
      type = types.ints.between 1 100;
      default = 12;
      description = "Alert lines printed at most; the rest are counted in one line.";
    };

    timeoutSeconds = mkOption {
      type = types.ints.between 1 10;
      default = 2;
      description = "Claude Code kills a hook that runs longer; the hook only reads a file (about 30 ms).";
    };
  };

  # ══════════════════════════════════════════════════════════════════════
  # SKILL USAGE — local record of which skills are actually invoked
  # ══════════════════════════════════════════════════════════════════════
  #
  # The skill listing has a character budget, and on overflow the platform
  # drops descriptions starting with the least-invoked skills. Invocation
  # counts were not on disk, so keep / merge / retire decisions about skills
  # had no data. These hooks put the counts on disk; `skill-lint usage
  # report` reads them back. Nothing leaves the machine.

  skillUsage = {
    enable = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Record each skill invocation to
        `$XDG_STATE_HOME/skill-lint/usage.jsonl` (else
        `~/.local/state/skill-lint/usage.jsonl`): a `PreToolUse` hook on the
        `Skill` tool and a `UserPromptSubmit` hook for typed `/<skill>`
        commands, both running `skill-lint usage record`. The recorder
        never blocks, never prints and always exits 0. Read the result with
        `skill-lint usage report`. Set false to stop recording; the log is
        left in place.
      '';
    };

    prompts.enable = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Also append one line per prompt to the same log: a timestamp, the
        session id, a random-looking id and the top three candidate skill names
        with their lexical scores. The prompt text is never stored, and
        secret-shaped tokens are dropped before scoring. `skill-lint usage
        misses` joins these lines to the skill calls that follow and lists the
        skills that had a strong candidate and did not fire; `skill-lint
        why-not` diagnoses each. Set false to pass `--no-prompts` to the
        recorder: the line stops, the skill lines stay. Only takes effect under
        `skillUsage.enable`.
      '';
    };

    mcp.enable = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Also record each MCP tool call (a `PreToolUse` hook with matcher
        `mcp__.*`) as a server and tool name, never its arguments. Read it
        with `skill-lint usage mcp-report`, which prices every configured
        server by use. Only takes effect under `skillUsage.enable`.
      '';
    };
  };

  # The lie-verdict lock (2026-12-29): a verification piped into a discarding
  # filter reports the filter's exit code, and a backgrounded task's
  # notification wears it as a verdict — two red builds reported `exit code 0`
  # in one night. The guard refuses the command shape before it runs.

  pipeGuard = {
    enable = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Block a Bash command that pipes a verification (`nix flake check`,
        `nix build`, `cargo test`, …) into a discarding filter (`tail`,
        `head`, `wc`): a `PreToolUse` hook on `Bash` running `skill-lint
        pipe-guard`, which exits 2 with the reason. The pipeline's exit code
        is the filter's, so the command cannot produce a trustworthy verdict —
        least of all as a background task's notification. Fails open on
        unreadable input. Set false to allow the shape again (the receipts:
        nix/docs/knowledge/code/feedback_background_pipe_hides_red.md).
      '';
    };
  };

  # ══════════════════════════════════════════════════════════════════════
  # THEME
  # ══════════════════════════════════════════════════════════════════════

  theme = {
    statusline.enable = mkOption {
      type = types.bool;
      default = true;
      description = "Deploy Nord frost statusline.";
    };
  };

  # ══════════════════════════════════════════════════════════════════════
  # MCP PACKAGES
  # ══════════════════════════════════════════════════════════════════════

  mcpPackages = {
    enable = mkEnableOption "MCP server packages installed to PATH";

    # Nix ecosystem
    nixos.enable = mkOption {
      type = types.bool;
      default = true;
      description = "mcp-nixos (native Linux, uvx Darwin)";
    };

    # Version control
    github.enable = mkOption {
      type = types.bool;
      default = true;
      description = "github-mcp-server";
    };
    gitea.enable = mkOption {
      type = types.bool;
      default = false;
      description = "gitea-mcp-server";
    };

    # Cloud & Infrastructure
    kubernetes.enable = mkOption {
      type = types.bool;
      default = true;
      description = "mcp-k8s-go";
    };
    aks.enable = mkOption {
      type = types.bool;
      default = false;
      description = "aks-mcp-server";
    };
    grafana.enable = mkOption {
      type = types.bool;
      default = false;
      description = "mcp-grafana";
    };
    terraform.enable = mkOption {
      type = types.bool;
      default = false;
      description = "terraform-mcp-server";
    };
    fluxcd.enable = mkOption {
      type = types.bool;
      default = true;
      description = "fluxcd-operator-mcp";
    };

    # Browser automation
    playwright.enable = mkOption {
      type = types.bool;
      default = false;
      description = "playwright-mcp";
    };

    # Development tools
    languageServer.enable = mkOption {
      type = types.bool;
      default = false;
      description = "mcp-language-server";
    };

    # MCP infrastructure
    mcphost.enable = mkOption {
      type = types.bool;
      default = false;
      description = "mcphost";
    };
    toolhive.enable = mkOption {
      type = types.bool;
      default = false;
      description = "toolhive";
    };
    proxy.enable = mkOption {
      type = types.bool;
      default = false;
      description = "mcp-proxy (Linux only)";
    };
    chatmcp.enable = mkOption {
      type = types.bool;
      default = false;
      description = "chatmcp (Linux only)";
    };

    # Python ecosystem (Linux only)
    pythonSdk.enable = mkOption {
      type = types.bool;
      default = false;
      description = "python3Packages.mcp (Linux only)";
    };
    fastmcp.enable = mkOption {
      type = types.bool;
      default = false;
      description = "python3Packages.fastmcp (Linux only)";
    };
    mcpadapt.enable = mkOption {
      type = types.bool;
      default = false;
      description = "python3Packages.mcpadapt (Linux only)";
    };
    docling.enable = mkOption {
      type = types.bool;
      default = false;
      description = "python3Packages.docling-mcp (Linux only)";
    };
    fastapiMcp.enable = mkOption {
      type = types.bool;
      default = false;
      description = "python3Packages.fastapi-mcp (Linux only)";
    };
    djangoMcp.enable = mkOption {
      type = types.bool;
      default = false;
      description = "python3Packages.django-mcp-server (Linux only)";
    };

    # Haskell ecosystem (disabled by default — often broken)
    haskellMcp.enable = mkOption {
      type = types.bool;
      default = false;
      description = "haskellPackages.mcp (often broken)";
    };
    haskellMcpServer.enable = mkOption {
      type = types.bool;
      default = false;
      description = "haskellPackages.mcp-server (often broken)";
    };
    ptyMcpServer.enable = mkOption {
      type = types.bool;
      default = false;
      description = "haskellPackages.pty-mcp-server (often broken)";
    };
  };
}
