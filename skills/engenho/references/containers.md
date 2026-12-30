# engenho in place of podman

Every container a session needs runs on engenho (operator, 2026-12-30). ryn has
no podman. What engenho lacks is built into engenho, so each use makes it better.

| You have | Run it as | Where |
|---|---|---|
| our software, or a nixpkgs package | a `nix:` closure ([native-hosting.md](native-hosting.md)) | any node |
| software that exists only as an image | a pod with `runtimeClassName: containerd` (or `crio`) | plo; ryn and rio refuse an image |
| a test that restarts the node, or needs its own cluster | a NixOS VM test, copied from `engenho/nix/tests/cri-vm.nix` | rio |
| a comparison with stock Kubernetes | kind, and say that this is the reason | a Linux node |
| a build from a host house's Dockerfile | that house's own tool | its CI, or a Linux node |

`kubectl get nodes` prints `native://` for plo and `get runtimeclass` prints
nothing, and images run there all the same. Ask with
`nix run github:pleme-io/engenho#cri-live -- plo containerd`: a pod starts, gets
an address and is removed.

## The recipe

Measured on plo, 2026-12-30, with `redis:7-alpine`: each line below worked, and
the limits were in the container's cgroup. On plo, with
`K="kubectl --kubeconfig .kube/configs/engenho --context engenho-plo"`:

| podman | engenho |
|---|---|
| `run -d --memory --cpus IMAGE` | `$K apply -f pod.yaml` (below) |
| `logs`, `exec` | `$K -n NS logs POD`, `$K -n NS exec POD -- CMD` |
| `-p 6379:6379` | `$K -n NS port-forward pod/POD 6379:6379`, or the pod's address from plo |
| `rm -f` | `$K delete ns NS` |

```yaml
apiVersion: v1
kind: Namespace
metadata: { name: try-redis }
---
apiVersion: v1
kind: Pod
metadata: { name: redis, namespace: try-redis }
spec:
  runtimeClassName: containerd
  automountServiceAccountToken: false
  containers:
    - name: redis
      image: docker.io/library/redis:7-alpine
      resources: { limits: { cpu: "1", memory: 256Mi } }
```

plo is the house: one namespace for each piece of work, a memory and a CPU limit
on every container, and the namespace deleted when the work ends. Delete only a
namespace you made.

## When engenho cannot do it

Build it, in the same session: [qualification.md](qualification.md) has the
steps. Say which row of `engenho/docs/QUALIFICATION.md` you opened, and use
another tool only until that row closes.

Receipt: the first look at image pods on plo found one stuck for 14 days. After
a reboot the runtime kept the dead sandbox's name and engenho asked for the same
name for ever (row 72). podman would have hidden it.
