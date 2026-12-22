# engenho — platform gaps are typed

Moved from SKILL.md (2026-12-22) to keep the body under the cap.

darwin cannot host a network namespace or a Linux mount. Those are facts about
the world, so they get types rather than stubs — and nothing else in the
cluster distinguishes a computed result from a real one, because the pod gets
an address either way and `kubectl` shows it either way.

| type | meaning |
|---|---|
| `DatapathInstall::{Computed,Installed}` | kube-proxy rules computed vs. installed in a kernel |
| `PolicyDatapath::{Computed,Installed}` | NetworkPolicy tracked vs. actually filtering |
| `CniInstall::{Planned,Invoked}` | chain planned vs. plugins executed (published as `engenho.io/cni-install`) |

When adding a capability that cannot work on the host, copy this shape. A stub
that returns success is the failure mode these exist to prevent.
