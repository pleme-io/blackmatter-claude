# carve — execute flags, order and resume

Moved from SKILL.md (2026-12-22) to keep the body under the cap.

- `--no-push` builds branches locally without touching origin or opening
  PRs — always do this for the first carve on a tricky branch.
- `-y` skips the interactive confirmation (auto-skipped on CI / non-tty).
- Execute re-runs the disjoint preflight first; pass `--no-preflight` to
  skip it when you already ran preflight with `--allow-overlap`.

Execute, in order: re-check disjointness → write the recovery manifest +
BLAKE3-attested backup tag → build each node (squashed net-diff commit, or
cherry-picked range) → gate on the sealed equivalence ledger → push each
branch with a strict per-branch `--force-with-lease` → open stacked PRs
with `gh pr create --base <parent>`.

Every step is journaled (`Started` before, `Done` after), so a crash is
resumable:

```bash
carve execute -p plan.yaml --resume     # skip steps already Done
```
