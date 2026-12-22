# context — budget facts and measurement traps

Moved from SKILL.md (2026-12-22) to keep the body under the cap.

## The mechanical facts (verify with `/context`, do not trust from memory)

These come from `code.claude.com/docs`, quoted, and they are the constraints any
context work is actually optimizing against:

- **Per-entry skill cap: 1,536 characters.** "The combined `description` and
  `when_to_use` text is truncated at 1,536 characters in the skill listing."
  Text past the cut is *silently discarded* — a trigger phrase there can never match.
  Configurable via `skillListingMaxDescChars`.
- **Aggregate listing budget: 1% of the context window.** "When the listing
  overflows, Claude Code drops descriptions starting with the skills you invoke
  least." Raise with `skillListingBudgetFraction` or `SLASH_COMMAND_TOOL_CHAR_BUDGET`.
  The doc's "1%" is not the number you get: read the real one from
  `claude -p --debug-file <f> --model <m> "reply ok"`, which logs
  `Skill listing over budget: N skills, X chars > B budget` on overflow. Measured
  2026-10-01 (2.1.286): **B = 30,000 on a 1M-context model, 8,000 on a 200k one**,
  and bundled skills take ~13,000 of it before any of yours.
- **CLAUDE.md is re-injected into every subagent.** "Every level of the CLAUDE.md
  hierarchy the main conversation loads… The built-in Explore and Plan agents skip
  this," and "there is no frontmatter field or per-agent setting to change which
  agents skip them." So an N-agent fan-out pays the org file N times. **The agent
  *type* is the only lever.**
- **Compaction budget:** re-attached skills keep the first 5,000 tokens each, sharing
  25,000 total; older invocations are dropped.
- CLAUDE.md is **context, not enforced configuration**. "To block an action
  regardless of what Claude decides, use a PreToolUse hook."

## The measurement traps (each of these produced a real wrong number here)

- **Grepping for a banned token matches the documentation OF the ban.** Counting
  `format!` in a crate returned 5; four were doc-comments *stating there is no
  `format!()`*. The true count was 1. **Exclude comments and test modules.**
- **A harness that reports the fix broken is usually the broken thing.** A coverage
  check said a workflow mis-routed; the regex was capturing only the first line of a
  multi-line `if: >-`. Validate the harness against a known-good input first.
- **Count what the consumer counts.** YAML block scalars reach the listing *folded*;
  raw source bytes over-count. Fold before measuring.
- **A gate that has never failed may be checking nothing.** Before trusting one,
  break its input deliberately and watch it go red.
- **Coverage is part of the gate.** A linter wired into 1 of 7 repos is green because
  it never looks at the other 6 — indistinguishable from passing.
