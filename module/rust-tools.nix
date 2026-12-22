{ pkgs, lib }:
let
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./json.rs
      ./claude-hook.rs
      ./claude-config-merge.rs
    ];
  };
  rustc = [
    pkgs.rustc
    pkgs.stdenv.cc
  ];
  binary =
    name:
    pkgs.runCommand name
      {
        nativeBuildInputs = rustc;
        meta.mainProgram = name;
      }
      ''
        mkdir -p $out/bin
        rustc --edition 2021 -O -o $out/bin/${name} ${src}/${name}.rs
      '';
  tests =
    name:
    pkgs.runCommand "${name}-tests" { nativeBuildInputs = rustc; } ''
      rustc --edition 2021 --test -o test-bin ${src}/${name}.rs
      ./test-bin --test-threads=1
      touch $out
    '';
  claudeHook = binary "claude-hook";
  render =
    {
      name ? "claude-settings",
      raw,
      dir,
      guardEvents,
      probe ? true,
      runner ? claudeHook,
    }:
    pkgs.runCommand name { } ''
      ${lib.getExe runner} render --raw ${raw} --dir ${lib.escapeShellArg dir} --runner ${lib.getExe runner} --out $out ${
        lib.concatMapStrings (e: " --guard-event ${lib.escapeShellArg e}") guardEvents
      }${lib.optionalString probe " --probe"}
    '';
in
{
  inherit
    src
    claudeHook
    render
    tests
    ;
  configMerge = binary "claude-config-merge";
}
