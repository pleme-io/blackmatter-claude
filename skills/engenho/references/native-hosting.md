# engenho: host a workload as a Nix closure

The normal way to run our own software on any engenho node (operator,
2026-12-28). The kubelet runs the closure as a host process: no image, no
registry, no virtual machine.

| Workload | Form | Where |
|---|---|---|
| ours | `nix:` closure | every node, Mac or Linux |
| someone else's, packaged in nixpkgs | `nix:` closure | every node nixpkgs builds it for |
| someone else's, image only | OCI image | a Linux node with a container runtime; none today (ryn, rio and plo are `native`, 2026-12-30), so a throwaway NixOS VM: `engenho/nix/tests/cri-vm.nix` |
| code we do not trust | OCI image, or an enforced enclosure | a Linux node, never a Mac |

**Why:** the closure is built, cached and rolled back by the same Nix that
builds the node, and a Mac cannot run a Linux image without a virtual machine.

## Declare it

1. Export the package for every system it will run on from its own flake, and
   build each on a machine of that kind: Linux on `rio`, then `plo`. A Mac
   builds only what its own rebuild needs.
2. Name it from the node's configuration, by the node's own system:
   `image.repository = "nix:${inputs.<app>.packages.${pkgs.stdenv.hostPlatform.system}.<app>}";`
   (`nix/nodes/ryn/default.nix` is a live example), through a Helm release or
   substrate's `mkHelmRender`.
3. Declare what it may reach with blue's `access`. Linux holds the pod to it.

## Read the refusal

| The pod says | It means |
|---|---|
| `lacked capability runtime.oci` | an OCI image on a native node: give it a closure, or place it on Linux |
| `ImageUnavailable` | the closure is not in the store and no cache has it: build and push it |
| `ClosureUntrusted` | no trusted signature on the closure: sign it in the cache, never loosen `runtime.closure_signatures` |
| `ConfinementNotEnforced` | it runs and is not held to its access: first-party code only |

## Open debts

engenho's `spec/` (rung `reach`) owns both; read it for what holds today.

- One pod names one closure, so it runs on one kind of machine. Until that is
  paid, render the release once for each kind.
- A pod on a Mac is not isolated: it runs as the daemon's account.
