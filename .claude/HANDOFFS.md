# Handoffs: which one to use

A handoff saves a chat's context to a file so a fresh chat can continue the work, instead of compacting.

## Use this one: the `context-handoff` agent

- **Write:** in the chat you're ending, say "use handoff agent" (or "write a handoff").
- **Saved to:** `.claude/handoffs/<topic>-<date>.md`, inside the repo, so it's shared through git.
- **Resume:** start a new chat and say:
  `Read .claude/handoffs/<file>.md and continue from there.`
- It reads the whole chat transcript and checks it against the repo. It keeps your exact wording, decisions, dead ends and what was actually tested.
- It's part of the repo (`.claude/agents/context-handoff.md`), so anyone who clones the project has it.

## Don't use for shared work: `/handoff` + `/pickup`

These are personal skills on Marko's machine (`~/.claude/skills/`), not in the repo. They save to `~/.claude/handoffs/`, outside the project, so a co-worker never sees the file and doesn't have the commands. They're fine for quick solo use only.

## Tips

- Write a handoff when a chat gets long or before switching tasks. Don't wait for auto-compact.
- Commit the handoff file so the other person gets it on `git pull`.
- Each handoff names the one before it, so older files in `.claude/handoffs/` show the history.
- Studio-only changes aren't in git. Save and publish the place too, or the next person won't have them.
