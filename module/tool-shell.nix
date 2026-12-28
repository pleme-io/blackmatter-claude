# The shell Claude Code runs its Bash tool through.
#
# Claude Code accepts a tool shell only if its PATH contains "bash" or "zsh"
# (the CLAUDE_CODE_SHELL override included; read from claude-code 2.1.278).
# So a frost-family login shell can never be the tool shell: Claude falls
# back to the first zsh on PATH, and the operator's shell options do not
# reach it.
#
# wordSplit gives that zsh `shwordsplit` via a compiled wrapper named `zsh`
# (the name is load-bearing for that path check), so an unquoted `$var`
# field-splits as it does in sh, bash and the fleet's frostmourne.
#
# bashParameters adds `ksharrays`. Without it zsh applies a history modifier
# to a bare `$var`: "$sha:refs/heads/x" becomes "<sha>efs/heads/x", with
# status 0. With it the text is literal, and an array counts from 0 and is
# written `"${a[@]}"`, as in bash. frost reads the text literally already.
{
  lib,
  config,
  pkgs,
  ...
}:
let
  cfg = config.blackmatter.components.claude.toolShell;
  wrapped = pkgs.callPackage ./tool-shell-package.nix {
    inherit (cfg) zsh;
    options = lib.optional cfg.wordSplit "shwordsplit" ++ lib.optional cfg.bashParameters "ksharrays";
  };
in
{
  options.blackmatter.components.claude.toolShell = {
    wordSplit = lib.mkEnableOption "shwordsplit in the zsh Claude Code runs its Bash tool through";
    bashParameters = lib.mkOption {
      type = lib.types.bool;
      default = cfg.wordSplit;
      defaultText = lib.literalExpression "config.blackmatter.components.claude.toolShell.wordSplit";
      description = "Read `$var:text` literally and count arrays from 0, as bash does (`ksharrays`).";
    };
    zsh = lib.mkOption {
      type = lib.types.package;
      default = pkgs.zsh;
      defaultText = lib.literalExpression "pkgs.zsh";
      description = "The zsh the tool-shell wrapper runs.";
    };
  };

  config = lib.mkIf (cfg.wordSplit || cfg.bashParameters) {
    blackmatter.components.claude.settings.env.CLAUDE_CODE_SHELL = "${wrapped}/bin/zsh";
  };
}
