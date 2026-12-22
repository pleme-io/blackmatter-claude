# engenho — rules with receipts

Moved from SKILL.md (2026-12-22) to keep the body under the cap.

- **A detached task must NOT hold `Arc<StoreMesh>`** — it keeps the Raft log
   and fjall handles alive for the process lifetime, so shutdown can never
   reclaim the store. Hit twice (the :10250 and :2379 listeners); both now hold
   a `Weak` and there is a regression test.
- **Security follows kakoi** — a pod is secure by what it does not say,
   and its enclosure renders blue's `access` capabilities. A policy decision goes in
   `engenho-kubelet/blue/kakoi/kakoi.b` under an empty posture, never in Rust. Every
   process path enters through kakoi. A field the node cannot honour refuses that one
   pod, never silently. Each control is configured off, never deleted. What holds
   today and the open roots: `docs/SECURITY.md`.
