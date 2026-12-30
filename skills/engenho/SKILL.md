---
name: engenho
description: "Operate or change engenho, the Rust Kubernetes runtime"
allowed-tools: Bash, Read, Glob, Grep, mcp__engenho__cluster_status, mcp__engenho__cluster_config, mcp__engenho__cluster_kubeconfig, mcp__engenho__cluster_snapshot_meta, mcp__engenho__cluster_pods, mcp__engenho__cluster_resource_list, mcp__engenho__cluster_resource_get, mcp__engenho__control_hello_show, mcp__engenho__control_runtime_show, mcp__engenho__control_boot_show, mcp__engenho__control_boot_attempts, mcp__engenho__control_init_show, mcp__engenho__control_config_show, mcp__engenho__control_config_leaves, mcp__engenho__control_config_get, mcp__engenho__control_config_overrides, mcp__engenho__control_config_drift, mcp__engenho__control_children_list, mcp__engenho__control_children_get, mcp__engenho__control_pki_show, mcp__engenho__control_store_show, mcp__engenho__control_kubeconfigs_list, mcp__engenho__control_events_list, mcp__engenho__control_logs_list, mcp__engenho__control_audit_list, mcp__engenho__control_control_show
metadata:
  version: "0.3.0"
  last_verified: "2026-12-30"
  domain_keywords:
    - "engenho"
    - "kikai"
    - "kubernetes"
    - "runtime"
    - "revoada"
    - "teia"
    - "substrate"
    - "derivation"
    - "fonte"
    - "typescape"
    - "k3s"
    - "cluster"
    - "csi"
    - "cni"
    - "etcd"
    - "simulation"
    - "differential"
---

# engenho — distributed Kubernetes runtime operator playbook

engenho is pleme-io's Pillar 7 **runtime** — *Pangea declares; magma realizes on
cloud; engenho runs the land (terreno)*. A typed, attested, Rust-native
Kubernetes (and Nomad, and PureRaft) distribution. One design, three axes:

- **Fully distributed** — `engenho-revoada` (gossip + raft + content + attest) over
  `engenho-teia` (NATS fabric) with `engenho-store` (dual raft groups).
- **API-compatible (many faces)** — a `Face` trait renders one `StoreMesh` truth
  into K8s / Nomad / PureRaft / REST / gRPC / GraphQL / MCP.
- **Shift bits to forms (nix/derivation)** — `engenho-substrate` content-addresses a
  `Drv`, renders it into a `WorkloadShape` (OCI image / Nix closure / qcow2 /
  wasm / static binary / helm chart), and distributes it after a K-of-N
  independent-rebuild quorum.

> **★ STATUS, RE-MEASURED 2026-08-30:** engenho runs the local cluster natively on macOS, with no VM, k3s or kikai in the path. The measurement, and the false note it replaced: `references/status-2026-08-30.md`.
>
> **kikai is a k3s VM orchestrator and is NOT engenho.** Pointing kikai's lens
> at engenho reports a healthy cluster as down. Use `banken` or the node's
> target wrapper, named after the node (`k-ryn`, `helm-ryn`, `flux-ryn`,
> `k9s-ryn`; `<node>-pod` for the pod-facing file). The context inside the
> file is `engenho-<node>-<hash>`; the wrapper resolves it and refuses a file
> holding any other context. A bare kubectl has no current-context by design.
>
> **The live binary routinely lags HEAD.** It is a nix store path installed by
> a rebuild, so a running daemon can be several releases behind the repo — check
> before drawing conclusions from live behaviour. This is the recurring trap.
>
> Before any strategic conversation about engenho, read `docs/WHY-ENGENHO.md` (pointer in `references/status-2026-08-30.md`).

## Authoritative docs (read these first)

`pleme-io/engenho` is the runtime workspace; the repos around it and the full doc list: `references/repos-and-docs.md`. Start with `engenho/docs/FLEET-DESIGN.md` (distributed, placement, GitOps work), `CONTROL-PLANE.md` (a running daemon), `STATE-MACHINES.md`.

## Managing the running daemon (control plane — NOT the Kubernetes API)

A running engenho has its own control plane, separate from `:6443`: a local Unix
socket (always on — the recovery path, serving even when a boot has failed) and
an optional SPKI-pinned mTLS listener for other machines. It manages the daemon
itself — nothing about it is a Kubernetes object. Spec:
`engenho/spec/engenho-control.openapi.yaml`; every operation is one
`engenho ctl <resource> <verb>`:

Every resource and verb (`runtime`, `boot`, `init`/`pki`/`store`, `config` and its leaf classes, `children`, `events`/`logs`/`audit`, the destructive `reinit`, `--remote`): `references/control-plane.md`.

Read `references/control-plane.md` before reading an exit code or calling a mutating verb: authority tiers, exit codes 0/2/3/4/5, the agent tier.

## Reading live cluster state, and the kikai lifecycle

The `cluster_*` MCP tools are a read-only typed reader over kikai's on-disk state and the live Kubernetes API; secrets are redacted at the MCP boundary. The tool table: `references/cluster-reader.md`. kikai's subcommands and its 14-state FSM: `references/kikai.md`.

## ★ The contract ring — and the ONE rule for touching it

engenho's value is not its API; it is the ring of contracts AROUND the API
that lets existing software drive it. **Take on as many Kubernetes interfaces as possible**, served and consumed; each is composable on its own.

> ### ★★ THE RULE: a contract is not implemented until a foreign oracle says so.
>
> Our own reference driver and plugin cannot falsify us. Say "the contract is implemented", never "proven", until a foreign oracle has run. The per-contract state, the oracle verdicts (three of four found a bug; CRI on containerd and CRI-O is the newest) and the differential commands: `references/contract-ring.md`.

## ★ "type + backend + no producer" — the recurring defect class

**Nine instances found in this codebase.** A trait, its backends and its tests
all exist; nothing constructs it. Every symbol resolves, every test passes, and
the capability is absent. `grep` cannot find it.

Read `references/no-producer-defect.md` for the detection grep before adding a trait.

**Rule: any new vocabulary ships its producer in the SAME commit.**

A near-miss trait naming your use case in its own header is not evidence it fits: compare input shape AND output shape. The receipts (`NetworkPolicyEnforcer`, `engenho-etcd`, `VolumeRuntime`): `references/no-producer-defect.md`.

## ★ Our workloads are Nix closures; an image is the exception

Host our own software as `nix:<closure>`, built for the kind of machine it runs on; OCI images are for foreign software, on Linux. Read [references/native-hosting.md](references/native-hosting.md) before declaring a pod, and [references/containers.md](references/containers.md) before reaching for podman, docker or kind.

## ★ Platform gaps are TYPED, never faked

A capability the host cannot run gets a type (`Computed` vs `Installed`), never a stub that returns success. Read [references/platform-gaps.md](references/platform-gaps.md) before adding one: the three existing types to copy.

A pod or environment that must let nothing in or out, and any work on pod
networks or policies: the `airgap` skill. A `NetworkPolicy` is worked out here
and held by nothing in the kernel yet.

A local engenho cluster qualifies manifests bound for upstream Kubernetes. **Whoever finds a gap builds it, at once and without asking**; never work around it in the consumer. A pass is a floor, not proof of upstream behaviour: `references/qualification.md`.

## Test a container runtime

Read [references/runtime-tests.md](references/runtime-tests.md) before changing a runtime backend, a runtime class (§Runtime classes) or a node CRI: the `cri-conformance` and `cri-live` commands and their verdicts.

## Change engenho

One road: `./tools/gate.b compile|tests|land`. Read [references/development.md](references/development.md) before the first edit.

## Navigating the codebase

Which crate owns which concern (types, apiserver, revoada, teia, store, substrate, controllers, fonte, runtime, control plane, MCP, etcd/CSI/CNI): `references/crate-map.md`.

## The non-negotiable rules

- **No hand-authored K8s resource types** — every kind is generated from OpenAPI
   v3 by `kube-forge`; extend the generator, never sprintf YAML.
- **Secrets through cofre** — k8s Secret objects carry references, not plaintext.
- **One truth, many faces** — never let a face own state; translate to
   `ResourceCommand`/`StoreMesh`.
- **Attest every transition** — role shifts + materializations write
   BLAKE3+ed25519 chain blocks; trust = K-of-N independent rebuilds (`QuorumOutcome`).
- **Ship the producer with the vocabulary** — see the defect class above. A
   trait with backends and no caller is the most common way a capability is
   absent while every test is green.
- **A detached task holds a `Weak`, never `Arc<StoreMesh>`; security follows kakoi** — read [references/rules.md](references/rules.md) before a detached task or a pod-security change.
- **Tatara/shigoto/shikumi, not bespoke** — daemon supervision, work graphs, and
   config go through the substrate primitives; shell beyond 3-line glue → tatara-script.

## References

- `references/status-2026-08-30.md`: the measured daemon, ports, API groups and counts
- `references/repos-and-docs.md`: the repos, and which `engenho/docs/` file covers what
- `references/development.md`: changing engenho, from spec debt to the fleet's pin
- `references/control-plane.md`: the full `engenho ctl <resource> <verb>` table
- `references/cluster-reader.md`: the `cluster_*` MCP tools
- `references/kikai.md`: kikai subcommands and its lifecycle FSM
- `references/contract-ring.md`: contract states, oracle verdicts, differential commands
- `references/no-producer-defect.md`: the defect-class receipts
- `references/containers.md`: a container or an image without podman
- `references/native-hosting.md`: closures per machine, and refusals
- `references/service-layer.md`: engenho as a Linux node's whole service layer
- `references/qualification.md`: qualifying manifests, and what to do about a gap
- `references/crate-map.md`: where each concern lives in the workspace
- `references/platform-gaps.md`: the typed platform-gap shapes (`Computed`/`Installed`, `Planned`/`Invoked`)
- `references/runtime-tests.md`: qualifying a container runtime
- `references/rules.md`: the `Arc<StoreMesh>` and kakoi rules in full
- `references/why-engenho.md`: the short case for engenho (testing / simulation / embedding)
- `references/common-tasks.md`: daemon health and boot, cluster state, OCI pods on a Mac, ClosureUntrusted pods, kikai up and down, state machines, a new typescape primitive
