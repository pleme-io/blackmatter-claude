---
name: carve
description: "Split a monolithic branch into a stack of scoped PRs"
allowed-tools: Read, Write, Edit, Glob, Grep, Bash
metadata:
  version: "0.4.1"
  last_verified: "2026-10-09"
  domain_keywords:
    - "carve"
    - "stacked PRs"
    - "stacked pull requests"
    - "monolithic branch"
    - "scope-aligned"
    - "ticket-aligned"
    - "layer split"
    - "JIRA epic"
    - "sub-tickets"
    - "offline carve"
    - "split PR"
    - "carve into scopes"
    - "BLAKE3 backup"
    - "tree-hash gate"
    - "equivalence ledger"
    - "prove before mutate"
    - "net-diff"
    - "cross-cutting commit"
    - "restack"
    - "plan.yaml"
    - "stack diagram"
    - "carve ready"
---

# carve — monolithic-branch → scope-aligned stacked-PR delivery

> **Canonical source.** This file is the canonical source; home-manager
> deploys it to `~/.claude/skills/carve/SKILL.md`. Edit it here, never at the
> deployed path: local edits there are overwritten on the next rebuild.

This skill walks a development branch through the carve pattern:
analyse → operator-edit scopes → re-score → verify → **preflight → prove →
report** → execute → push + PR creation → tracker sync → restack on review
feedback.

- **Theory:** the carve doc in the operator's private theory repo (the WHY —
  the nine principles)
- **Operator how-to:** the carve tool's own operator how-to (a generic
  offline + layer + net-diff worked example)
- **Tool:** the `carve` binary and its types (a private repo)
- **Pre-merge sibling skill:** `vitrine` (post-carve evidence delivery)

This skill is the operator-side automation — it drives the `carve` binary,
captures the operator's commit-to-scope judgment in the plan, and produces
a stacked-PR set with attestable backup, disjointness preflight, and
proven tree-hash equivalence.

## The model: a scope is JIRA-optional

The unit of the stack is a **scope**, not a ticket. A scope is one of:

- a **Ticket** — backed by a tracker key (scope id = the bare key);
- a **Layer** — a horizontal architectural slice with no ticket at all
  (scope id = `layer:<slug>`, e.g. `layer:read-path`); or
- a **Change** — a discrete change unit.

This makes an **offline / no-tracker carve a first-class path**. You can
split a branch into reviewable layers with zero connectivity. A
**single-ticket branch** that still wants a layer split is exactly this:
author the layers inline, ignore the tracker.

## When to invoke

Invoke when the user says any of:
- "carve this branch into stacked PRs"
- "split this PR according to the tracker sub-tickets"
- "split this branch by layers" / "carve it into a read-path / wire-format stack"
- "this PR is too big — make it a stack"
- "we need to present this branch scope-by-scope to the team"
- "carve this offline, we have no tracker access"
- "restack the PRs after the fix lands"
- "regenerate the stack diagrams"

Or proactively when the operator has a feature branch with substantial
work (≥ 3 commits or ≥ 200 lines changed) that splits cleanly along
ticket OR layer boundaries.

## When to skip

- The branch already maps to a single clear scope — just open a normal PR.
- Doc-only / typo / one-line config changes.
- Branches where every commit touches the same path globs — there is
  nothing to carve.
- A host that ships one PR per issue: carve only a branch that spans
  several issues, one scope per issue. An issue's layers stay commits on its
  PR, and its environments are pins, not PRs (`carve ready --rollout-ledger`).

## Step 1 — Inspect the situation

Before running anything, gather:

1. The source branch (often current). Confirm with
   `git symbolic-ref --short HEAD`.
2. **The scope axis** — does the work split along tracker tickets, along
   architectural layers, or both? If there is no tracker access (or the
   user asks to stay offline), go straight to the **layer** path.
3. The tracker epic key, *only if* using ticket-backed scopes (format like
   `EPIC-1`). Ask the user if not obvious.
4. The remote default branch — carve auto-detects via
   `git symbolic-ref refs/remotes/origin/HEAD`, so you rarely pass it.
5. Whether a carve is already in progress (look for an existing `plan.yaml`,
   `.carve/`, or `carve-backup/*` tags). If `plan.yaml` exists, the operator
   is mid-carve — go to the refresh step instead of starting fresh.

## Step 2 — Initial plan emission

`plan.yaml` is the single editable artifact. Choose the authoring path:

Layer split offline (`--layer` or `--scopes-from`) or tracker-backed (`--epic`), and `--net-diff` against by-commit: read [references/plan-emission.md](references/plan-emission.md) before emitting.

## Step 3 — Operator edits scopes, then re-score

Help the operator populate each scope:

1. **`paths` globs** — what files this scope owns (`**` for recursive).
2. **`exclude` globs** — paths that match `paths` but belong to a
   more-specific scope.
3. **`priority`** — when two scopes both match a path, the higher
   `priority` wins; equal priority falls to the cross-cutting split.
4. **`placeholder: true`** — scopes with no repo-side files (design docs,
   work in another repo). Carve emits a draft PR with one `--allow-empty`
   commit.
5. **`stack_order`** — lower runs first (closer to the root branch).
6. **`story_points` / `target_status`** — ticket-backed scopes only;
   derive points from already-shipped tickets, never by feel:
   `references/after-execute.md`.

After editing, re-score:

```bash
carve plan --refresh -o plan.yaml
```

Refresh runs glob intersection on every commit (single-scope →
`HighSingleScope`; multi-scope → `CrossCuttingCommit` with a `ByPath`
split; no scope → uncovered). **In by-commit mode, refresh also fills each
node's commit range** — a fresh plan leaves ranges empty, which would make
`prove` fail. Always refresh after editing globs in by-commit mode.

## Step 4 — Verify (dry-run)

```bash
carve verify -p plan.yaml          # add --strict to fail on uncovered
```

Surfaces uncovered commits (no scope claims them — extend a scope's
`paths` or accept them), incomplete cross-cutting decisions, and
placeholder scopes that wrongly got assignments. Don't proceed until
verify is clean (or you have consciously accepted the uncovered set).

## Step 5 — Prove before you mutate: preflight → prove → report

This is the v0.2 heart of the skill. Establish correctness **before** any
branch is created or pushed.

```bash
# 5a. Disjointness: prove path claims don't overlap and nothing is lost.
carve preflight -p plan.yaml
#   Writes .carve/safety.yaml. Refuses on real overlaps.
#   In net-diff mode, node claims are globs and the source diff is concrete
#   files, so preflight may flag "uncovered" paths a glob actually covers —
#   pass --allow-overlap to proceed; the envelope is still written.

# 5b. Equivalence: reconstruct the stack's trees in a THROWAWAY worktree
#     (HEAD/working tree untouched) and seal the equivalence ledger.
carve prove -p plan.yaml
#   verdict: equivalent  ⟺  cumulative.last() == source top tree hash.
#   NOT equivalent usually means a by-commit node has an empty range —
#   run `carve plan --refresh`. Use --report-only to inspect without failing.

# 5c. Read the proof before mutating.
carve report -p plan.yaml          # or --json for CI
#   equivalence : proven   ← only execute once this says proven
```

Only a sealed, `equivalent` verdict licenses execution. If `prove` left
scratch refs (`refs/carve/*`) or `carve-prove/*` branches in a sandbox,
`git switch <source>` and delete them before the next step.

## Step 6 — Execute (the only mutating step, journaled)

```bash
carve execute -p plan.yaml --no-push -y
```

Run `--no-push` first on a tricky branch. Flags, the execute order and `--resume` after a crash: [references/execute.md](references/execute.md).

## Steps 7–10 — after execute

Recover (`carve recover`, deletes only carve's branches), tracker sync
(`carve jira-sync`, ticket scopes only), restack on review feedback
(`carve restack --from <parent>`, `carve diagram`, push
`--force-with-lease`) and the CI gate (`carve gate --pr <n>`, red while a
parent PR is open). Full form, flags, refusals, the ticket field standard
and the CI step: `references/after-execute.md`.

## `carve ready` — production window

Reads only; exit 0/1/2 (ready, not, blind). A stack: `--pr <top PR>`; one
PR rolled out by pinning: `--rollout-ledger <ledger.json>`. Gates:
`references/ready.md`.

Sidecar state (`plan.yaml`, `.carve/`): `references/after-execute.md`.

## Pitfalls to surface to the operator

Symptom → what to tell the operator (prove NOT equivalent, preflight overlap in net-diff mode, `--epic` required, dirty tree, stale `master`, tree-hash gate failure, branch collision, `gh` auth): `references/pitfalls.md`.

## Anti-patterns to refuse

- **Don't execute without prove first.** preflight + prove establish
  correctness before any mutation; that is the whole point of v0.2.
- **Don't run execute without verify.** Verify catches uncovered commits.
- **Don't mutate the source branch** between plan and execute. The plan's
  `commits` list is captured at plan time; a re-pushed source invalidates it.
- **Don't manually mark cross-cutting as `WholeTo`** without understanding
  the scope blur. `ByPath` is the default for good reason.
- **Don't push with bare `--force`.** Carve always uses
  `--force-with-lease`; mirror that during manual recovery.

## References

- `references/after-execute.md`: steps 7–10 in full, to undo a carve or act after the PRs open
- `references/pitfalls.md`: the full table, when a carve command refuses or surprises
- `references/family.md`: sibling tools and skills (vitrine, cordel, shikumi)
- `references/ready.md`: `carve ready` gates and its two modes
- `references/plan-emission.md`: step 2 in full, the layer and epic paths and `--net-diff`
- `references/execute.md`: step 6 flags, order and `--resume`
