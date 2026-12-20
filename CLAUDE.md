# Versus

Online PvP game in Godot, based on a tabletop RPG Pedro played with friends since school. Several characters are trapped on a map; the last one standing wins.

- Design doc: `docs/design.md`. Keep it updated.
- History and reasons behind each decision, plus next steps: `docs/handoff.md`.
- Old paper rulebook (reference only): `docs/rulebook-versus-roleplay-edition.pdf`.

## Project

- Godot 4.8, GDScript, Compatibility renderer.
- Godlink MCP plugin (`addons/godot_mcp/`) connects Claude Code to the open editor. Use its tools to inspect scenes, run the game and take screenshots to check your work.
- Ctrl+Z in Godot does not undo AI changes. Use the plugin's undo tool or git.

## Core design decisions

- Server-authoritative multiplayer; each client receives only what its character perceives.
- Everything is turn-based on one clock for the whole match, at 1 in-game second per real second, with no fast-forward. Players premove (queue turns ahead). An event that no queued conditional covers interrupts the queue. An empty queue plus a timer means the character waits.
- Turn: 1 movement + 1 general action; looking is free; all choices resolve together.
- Movement is gridless: exact positions, distances for ranges. Controls: click-to-move, terminal, the mouse sets where the character looks. WASD only in interactive cutscenes, a separate system.
- Every input (click, button, terminal command) becomes the same internal order (Command pattern). The terminal parses a plain-English grammar.
- Conditionals: `when ...: ...; otherwise: ...`, checked top to bottom, with a roll penalty per condition.
- Objects and actions are described as data (properties, requirements, effects), not code for every pair.
- Art: 2D pixel art, top-down 3/4 view, gray silhouette characters, lighting as a main pillar. 16 px = 1 m is under consideration, not decided.

## Working with Pedro

- Discuss design questions before deciding them; don't settle open design points silently.
- Guided tasks: one step at a time, and wait for the result before the next one.
- Put every command he should run in its own code block, even if used before.
- Git: when Pedro says "commit", run it yourself: check `git status`, add explicit paths, commit, push once a remote exists. Ask only if something looks wrong.
- Code: minimal, with few comments.
- Check paths carefully before anything that reads or modifies files.
- Windows + PowerShell: `npx.ps1` is blocked by the execution policy; use `npx.cmd`.
