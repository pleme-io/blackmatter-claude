# carve — plan emission paths

Moved from SKILL.md (2026-12-22) to keep the body under the cap.

**A. Layer split (offline — no tracker):**

```bash
# Quick: glob-less layers, fill paths in afterwards.
carve plan --layer read-path --layer wire-format -o plan.yaml

# Cleaner (recommended, esp. for --net-diff): seed path globs up front.
cat > scopes.yaml <<'EOF'
- {id: "layer:read-path",  kind: layer, summary: "read path",  paths: ["read/**"],  stack_order: 0}
- {id: "layer:wire-format", kind: layer, summary: "wire format", paths: ["wire/**"], stack_order: 10}
EOF
carve plan --scopes-from scopes.yaml -o plan.yaml
```

`--layer` / `--scopes-from` is its own offline path: JIRA is never
consulted and `--epic` is not required. Each layer becomes a
`kind: Layer` scope with id `layer:<slug>`.

**B. Single ticket or epic (tracker-backed):**

```bash
# One epic fans its children out into ticket-backed scopes.
carve plan --epic EPIC-1 -o plan.yaml
```

If the `ATLASSIAN_*` env is not set, carve runs offline automatically and
emits a scope-less plan you hand-author (or use path A). The skeleton
gives you: scopes named, every commit fingerprinted, empty `assignments`,
and a `stack` with one node per scope.

**Net-diff vs by-commit.** Add `--net-diff` to materialise each node as a
single **squashed** commit holding the net diff of its paths (collapses
add-then-revert churn — the stack shows the *end state*, not the journey).
Without it, nodes cherry-pick their commit ranges, preserving per-commit
history. In `--net-diff` mode, seed path globs at emission (path A
"Cleaner") so the squashed nodes carry their path sets.
