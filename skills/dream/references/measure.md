# dream — measurement script and receipt

Moved from SKILL.md (2026-12-22) to keep the body under the cap.

```bash
M=~/.claude/projects/<project>/memory
python3 - <<'PY'
import os,re
M=os.path.expanduser("~/.claude/projects/<project>/memory")
PAT=r'\(([A-Za-z0-9_.-]+)\.md\)'          # hyphens and dots, NOT [a-z0-9_]+
have={f[:-3] for f in os.listdir(M) if f.endswith(".md")}
idx=set()
for f in ("MEMORY.md","INDEX-FULL.md"):
    p=os.path.join(M,f)
    if not os.path.exists(p): continue
    s=open(p).read(); links=set(re.findall(PAT,s)); idx|=links
    print(f"{f}: {len(s.encode())} bytes, {len(links)} links, {len(links-have)} DEAD")
mem={f[:-3] for f in os.listdir(M) if f.endswith(".md") and f not in ("MEMORY.md","INDEX-FULL.md")}
print(f"memories {len(mem)} | reachable {len(mem&idx)} | UNREACHABLE {len(mem-idx)}")
PY
```

**Receipt, 2026-09-17:** 515 files / 2.77 MB, **253 unreachable (49%)** — and the
unreachable half was the *larger* one at 1.55 MB. Index headroom: 37 bytes. Zero
dead links, every file well-formed, each memory correct the day it was written.
Nothing was broken. It had simply never been consolidated.
