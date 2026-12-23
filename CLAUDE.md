# Versus

Online PvP game in Godot, based on a tabletop RPG Pedro played with friends since school. Several characters are trapped on a map; the last one standing wins.

- Design doc: `docs/design.md`. Keep it updated.
- History and reasons behind each decision, plus next steps: `docs/handoff.md`.
- Old paper rulebook (reference only): `docs/rulebook-versus-roleplay-edition.pdf`.
- Technical documentation: Claude Doc "Versus: technical documentation" (https://claude.ai/artifact/A8xkSvV6sSeF2BVUKvhZSV). Update it after meaningful changes (a finished build step, a new system, an architecture change), not every commit. Use diagrams, charts and screenshots where they help.

## Project

- Godot 4.8, GDScript, Compatibility renderer.
- Godlink MCP plugin (`addons/godot_mcp/`) connects Claude Code to the open editor. Use its tools to inspect scenes, run the game and take screenshots to check your work.
- Ctrl+Z in Godot does not undo AI changes. Use the plugin's undo tool or git.

## Core design decisions

- Server-authoritative multiplayer; each client receives only what its character perceives.
- One clock for the whole match, in small ticks, at 1 in-game second per real second, with no fast-forward. No fixed turns: every order lasts its own duration. Players premove (queue orders ahead) and are asked for an order only when the current one ends. An event that no queued conditional covers interrupts the queue. An empty queue plus a timer means the character waits.
- Each character runs one queue, one order at a time; nothing combines except looking. Looking is a queued order too (Door Kickers style): a look sits at a waypoint, turns there and carries into the next walk; turning takes time; never real-time mouse following.
- The server simulates a continuous 3D world (any height, sight by 3D raycasts, sound muffled by walls and floors); clients draw it as 2D pixel art. Movement is gridless: exact positions, distances for ranges. Controls: click-to-move, look orders, terminal; the mouse only previews. WASD only in interactive cutscenes, a separate system.
- Every input (click, button, terminal command) becomes the same internal order (Command pattern). The terminal parses a plain-English grammar.
- Conditionals: `if ...: ... otherwise: ...` (a period ends them), a watch: `otherwise` runs while the triggers are watched; each condition costs 0.1 s, plus −1 on branches that roll.
- Objects and actions are described as data (properties, requirements, effects), not code for every pair. Expect many properties per object; keep the property set open-ended.
- Maps are built from pieces (footprint, base and top height, properties, sprite); an editor script generates the 3D collision and navmesh. Terrain is mostly flat; maps are mostly indoors.
- Maps will be big and dense: design for spatial chunks and optimization from the start.
- Little or no art yet. The simulation emits presentation events (who did what, where, result); a debug view shows them as placeholder shapes and floating text. Animations, sounds and logs later consume the same events.
- Art: 2D pixel art (not 3D rendered to look like pixel art), top-down 3/4 view, gray silhouette characters, lighting as a main pillar. 16 px = 1 m is under consideration, not decided.

## Working with Pedro

- Discuss design questions before deciding them; don't settle open design points silently.
- Keep design questions small: one or two at a time, a short recommendation, short options. Long multi-part questions are hard to follow.
- Guided tasks: one step at a time, and wait for the result before the next one.
- Put every command he should run in its own code block, even if used before.
- Git: when Pedro says "commit", run it yourself: check `git status`, add explicit paths, commit, push once a remote exists. Ask only if something looks wrong.
- Code: minimal, with few comments.
- Check paths carefully before anything that reads or modifies files.
- Windows + PowerShell: `npx.ps1` is blocked by the execution policy; use `npx.cmd`.
