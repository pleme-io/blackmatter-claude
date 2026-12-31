{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkIf mkOption types;
  claude = config.blackmatter.components.claude;
  cfg = claude.tokenNotice;
in
{
  options.blackmatter.components.claude.tokenNotice = {
    enable = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Tell a session or a helper in one line of at most 40 tokens that a
        dear case begins: an answer over 10,000 tokens, or a wait in a tool
        of over 5 minutes that lost a large context from the cache. A
        `PostToolUse` hook running `shinchoku notice`, once per case; it never
        blocks and says nothing when it cannot read. The limits are the
        settings `SHINCHOKU_TOKENS_*` of `shinchoku tokens`.
      '';
    };

    package = mkOption {
      type = types.package;
      default = pkgs.shinchoku;
      defaultText = lib.literalExpression "pkgs.shinchoku";
      description = "The shinchoku that holds the `notice` verb (0.1.4 or later).";
    };

    matcher = mkOption {
      type = types.str;
      default = "Bash|Read|WebFetch|mcp__.*";
      description = "The tools after which the hook runs; each run starts one process.";
    };
  };

  config = mkIf (claude.enable && cfg.enable) {
    blackmatter.components.claude.hooks.PostToolUse = [
      {
        inherit (cfg) matcher;
        hooks = [
          {
            type = "command";
            command = "${cfg.package}/bin/shinchoku notice";
          }
        ];
      }
    ];
  };
}
