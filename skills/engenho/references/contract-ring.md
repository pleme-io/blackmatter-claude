# engenho contract ring: state, oracles, differentials

## ★ The contract ring — and the ONE rule for touching it

engenho's value is not its API; it is the ring of contracts AROUND the API
that lets existing software drive it. Each is independently composable — a
deployment can serve `:2379` and not `:10250`.

| contract | port / seam | state (2026-08-30) |
|---|---|---|
| **etcd v3** | `:2379`, `runtime.etcd_listen_addr` | read-only (`Range`/`Watch`/`Maintenance`); real `etcdctl` works |
| **kubelet API** | `:10250`, `runtime.kubelet_listen_addr` | logs / pods / exec over `v5.channel.k8s.io` |
| **CSI** | `<data_dir>/plugins_registry` | registration, node publish, dynamic provisioning — all wired |
| **CNI** | `/etc/cni/net.d` | config + planning + exec + node status. **Pod-attach NOT wired** (`pending-cni: pod-attach`, needs Linux) |
| **CRI v1** (client) | `kubelet_backend: cri`, or a runtime class `{backend: cri, endpoint}` | containerd and CRI-O (2026-12-16). Every pod field reaches the runtime, each held by a typed `CriGap`; a reopened gap refuses the backend again. Streamed exec/attach through the runtime's streaming server, usage, readoption across a restart, and a runtime handler per class (youki). Test: `docs/TESTING-A-RUNTIME.md` |

### ★ As many as we can (operator, 2026-12-30)

engenho takes on as many Kubernetes interfaces as possible, on both sides: the ones it
**serves** (clients, controllers and tools work unchanged) and the ones it **consumes**
(upstream's runtimes, drivers and plugins work unchanged). Each one brings all the software
behind it, so we write the seam once and never the software.

| When you | Do |
|---|---|
| need an ability | look for the upstream interface that carries it, before you design one of ours |
| have a choice between ours and upstream's | keep both behind the same trait, chosen by a typed setting |
| add an interface | its row above, a foreign oracle below, its version named; served and enforced, never only stored |
| look for the next one | take what unlocks most software people already run |

Candidates with no row above. Their state is unknown, not absent: measure `main` first.

| Side | Interfaces |
|---|---|
| served | aggregated APIs (`APIService`), `metrics.k8s.io`, etcd writes, the built-in kinds README lists as absent, other Kubernetes versions |
| consumed | device plugins, dynamic resource allocation (DRA), NRI, CSI snapshots and resize, KMS v2, image credential providers, webhook and OIDC authentication, audit webhooks |

The measure of breadth is upstream's own conformance suite (`M0-ROADMAP.md`: certified, zero
skips), next to the oracles. A number we count against our own list is not one.

engenho also SHIPS its own implementations of both plugin contracts —
`engenho-ipam` (a real CNI IPAM plugin) and `engenho-csi-localpath` (a real
CSI driver). Naturalized, not vendored.

> ### ★★ THE RULE: a contract is not implemented until a foreign oracle says so.
>
> Our own reference driver and reference plugin are real processes on real
> sockets and they still **cannot falsify us** — same author, same reading of
> the same spec, so they prove our encoder agrees with our decoder. The
> differentials are what prove the contract. Measured on first contact:
>
> | oracle | verdict |
> |---|---|
> | real `etcdctl` | **found a bug** — `db_size: 0` → integer divide by zero in `endpoint status` |
> | `csi-driver-host-path` v1.15.0 | 3/3 clean |
> | `containernetworking/plugins` 1.8.0 | **found a bug** — missing `IgnoreUnknown=true` meant engenho could drive NO upstream plugin |
> | containerd 2.3 + CRI-O 1.36 (`checks.x86_64-linux.cri-vm`, `cri-vm-crio`) | **found two bugs**: CreateContainer without the sandbox config (both runtimes refused every container), and no container log directory (CRI-O's conmon failed) |
>
> Three of four. You cannot know which until you run it. Say "the contract is
> implemented", never "proven", until one has.
>
> ```bash
> # CSI (works on darwin)
> ENGENHO_CSI_ORACLE=/tmp/csi-state/csi.sock \
>   cargo test -p engenho-csi --test m2_3_foreign_driver_differential -- --ignored
> # CNI (needs Linux; cni-plugins does not build on darwin at all)
> ssh rio '… ENGENHO_CNI_PLUGIN_DIR=<store>/bin cargo test -p engenho-cni \
>   --test m3_1_foreign_plugin_differential -- --ignored'
> ```
