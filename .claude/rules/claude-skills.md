---
paths:
  - "modules/home/claude/config/skills/**"
  - "modules/home/claude/config/agents/**"
  - "modules/home/claude/config/commands/**"
---

# Graduating a skill to a project repo

Skills are proven here first; once one moves into a repo as a project skill, the repo's copy is
canonical.

1. Prove it here across real sessions — `skill-reviewer/inventory.sh` shows the runs.
2. Port it under the same name, following that repo's own layout and conventions for skills and
   agents.
3. Strip what only works here: `MY_AGENT_ARTIFACTS_ROOT`/`$ARTIFACTS`, `claude-friction`,
   `domain-register` and the `domain-rule` bd issues it prescribes, and rules that lean on the
   global `CLAUDE.md` (rtk, sandbox, permission prompts).
4. A dispatched agent needs an inline fallback if the repo also serves tools without subagents.
5. Pass the repo's own checks, then a draft PR.
6. After merge, add the name to `my.claude.excluded` on each host that works in that repo.
   Same-named skills resolve personal over project, so without this the personal copy silently
   wins.
7. Back-ports run the other way: carry generic improvements here, never the repo's file paths or
   component names.
