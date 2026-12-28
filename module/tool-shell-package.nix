# A zsh that reads a command as bash would. The name `zsh` is load-bearing:
# see ./tool-shell.nix.
{
  lib,
  runCommand,
  makeBinaryWrapper,
  zsh,
  options,
}:
runCommand "claude-tool-zsh" { nativeBuildInputs = [ makeBinaryWrapper ]; } ''
  makeWrapper ${zsh}/bin/zsh $out/bin/zsh ${
    lib.concatMapStringsSep " " (option: ''--add-flags "-o ${option}"'') options
  }
''
