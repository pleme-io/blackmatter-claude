# dream — traps 4 to 7

Moved from SKILL.md (2026-12-22) to keep the body under the cap.

**4. Renaming files to shorten the index is a trap.** It looks like free bytes.
Measured: renaming 262 files would have broken **184 of the overflow index's 285
links** — destroying routing to 184 memories while repairing 101. Prefer dropping
labels that merely restate their filename; the filename is already a description.

**5. Your link regex needs hyphens and dots.** `[a-z0-9_]+` silently misses
`project_fleet_build_breakage_2026-05-27.md`, so a hyphenated memory reads as
unreachable *and* as not-a-link. A blind spot in the measurement reads exactly
like a finding.

**6. `mtime` IS a usable staleness signal — read it correctly.** A bucket like
`{<30d: 262}` cannot discriminate when every file is under 30 days; that is a
vacuous measurement, not a finding of uniformity. Measured properly: 211 files
sat at one bulk timestamp (an "untouched since" floor — exactly the retirement
candidate list) while 51 carried 44 distinct recent mtimes and were demonstrably
live.

**7. In zsh/frostmourne, `for f in $VAR` does not word-split.** A delete loop
over an unquoted space-separated variable iterates *one long string*, matches
nothing, and **exits 0 having done nothing** — indistinguishable from success.
Use an array, a `while read` loop, or do the file operations in Python.
