---
description: Plan and implement one stage, e.g. /stage D0
---
Work on stage **$ARGUMENTS** from CLAUDE.md section 8.

1. Re-read CLAUDE.md, `docs/NEXT.md`, `docs/DECISIONS.md` and `docs/GOTCHAS.md`.
2. Inspect the real code the stage touches (docs can be stale) and list any mismatch.
   For every new package or tool: latest version, last update, open issues, licence, Windows support.
3. Reply with a PLAN only: files to change/create, new packages/tools, risks, how you will verify, and what Michael
   must do by hand. Write the plan into today's session file. **Stop and wait for Michael's approval.**
4. After approval implement in small steps on a branch. Run `bash tool/verify.sh` after each step. Update NEXT.md and
   the session file after every meaningful step.
5. Finish with: summary of changes, how Michael tests it on his PC (checklist), what you could not test, the
   compare link, and run `/handoff`.
