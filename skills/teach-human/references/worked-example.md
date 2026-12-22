# teach-human — worked example: a secrets-gateway HA climb

Moved from SKILL.md (2026-12-22) to keep the body under the cap.

A real ladder produced under this skill (topic: "is this secrets gateway HA?").

Ladder (shown to the learner first):

```
1. HA is a state-location problem            (master lens)
2. Three kinds of state, three places it lives
3. The gateway's anatomy — which plane holds which state
4. Statelessness by externalization
5. The cache plane — evictable state, single vs HA Redis
6. Coordination & leadership — one brain, no split-brain
7. The session taxonomy — what "losing a session" means
8. The one irreducible secret — the customer fragment
9. Multi-region failure domains
10. The SaaS backend — global reads, pinned writes
11. Synthesis — full model + decision framework
```

Rung 1 taught: core concept *"HA is not 'keep the box up'; it is 'the correct
answer survives the box dying', which is decided entirely by where the state
lives."* Model installed: **state is water; components are pipes or buckets;** HA
= no bucket is the only home of its water. Reused on every higher rung.

Rung 1 vet (the three checks actually posed):
1. Restate: "a stateless component — what is it in the water model, where is its
   water?"
2. Apply: "a node dies — name the three fates of the state it held, and which one
   HA guarantees."
3. Derive: "why is 'keep the box up' the wrong definition?"

Only on clean answers did the climb proceed to rung 2 (splitting "state" into
durable records / live sessions / caches — which is exactly the distinction that
later makes rung 7's session taxonomy fall out for free). Each higher rung was an
application of "where does this state live, and is it reachable/rebuildable under
the failure I care about" — i.e. rung 1, reused.
