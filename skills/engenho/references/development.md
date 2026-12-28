# Changing engenho

The road is `engenho/docs/DEVELOPMENT.md`; the program is `engenho/tools/gate.b`. Read the doc first. This page holds only what an agent does on top of it.

```
spec debt -> code + test of that name -> push a branch -> gate compile -> gate tests -> gate land -> the fleet's pin
```

| When | Do |
|---|---|
| you start | `./tools/gate.b check`, then `next`: take the debt that opens the most (`spec-first` skill, Deliver one promise) |
| a change is written | commit, push its branch, `./tools/gate.b compile` in the background; fix what it prints before the next change is written |
| two or three changes compile | `gate tests`; a stack nobody has tested does not grow |
| a fix belongs to an earlier commit | `git commit --fixup <sha>`, folded with `git rebase --autosquash` before `land` |
| it is ready | `gate land`; it refuses when main moved |
| ⚠️ | the builder ran out of memory or was not reached: say "not known", never "failed", and name the other builder |
| landed | bump the pin in the nix repo (`nix flake update engenho`); one node first |
| a node runs it | `./tools/gate.b lacks <its commit>`; look at the promise on the node and say what you saw |

## Traps

- **Hold work on a branch.** A daemon pushes local `main` commits within a minute.
- **One gate run at a time on a builder.** Two of them exhaust its memory, and both read as ⚠️.
- **A new refusal ships as `audit` to the fleet**, in the commit that moves the pin; read the logs, then enforce. A default that refuses is right for a new system and wrong for one that already has callers.
- **A daemon that is live lags main.** Ask `engenho ctl runtime show` before reasoning from its behaviour.
- **A new step is a stage of `tools/gate.b`, with a test.** A script in a scratch folder is lost with the session.
