# engenho — test a container runtime

Moved from SKILL.md (2026-12-22) to keep the body under the cap.

A runtime backend, runtime class or node CRI change is qualified by engenho's
commands; each prints a verdict (exit 0 pass, 1 fail, 2 blind) and a JSON receipt:

- `nix run .#cri-conformance -- all --builder plo --node plo`: VM oracle (containerd,
  CRI-O), node critest, a live pod per class.
- `nix run .#cri-live -- plo <runtime-class>`: one pod, throwaway
  namespace, podIP, cleanup proven.

Limits: `engenho/docs/TESTING-A-RUNTIME.md`.

## Runtime classes on a node (moved from SKILL.md, 2026-12-22)

A node serves backends beside its `kubeletBackend` as typed runtime classes
(`services.engenho.config.runtime.runtimeClasses`, engenho
`nix/typed-config.nix`); a pod picks one by `runtimeClassName`. On plo this is
the test bed for every live chart and image run (skill `enjulho`).
