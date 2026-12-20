# Handoff from the design chat (2026-12-20)

Written by Claude in the claude.ai chat where Versus was designed, for Claude Code. It carries the history and the reasoning behind `docs/design.md`, so Pedro doesn't have to explain it again. Read it once, then follow "Next steps" at the end.

## Sources

- `docs/design.md`: the design doc. From now on it is maintained here, in the repo; the online Claude doc it came from may lag behind.
- `docs/rulebook-versus-roleplay-edition.pdf`: an older paper version of the game (not even its latest version). The new game diverges a lot; use it for the spirit and as a reference, not as rules to copy. Useful parts:
    - Stats from 1 to 10: Force, Perception, Durability (called Resistance in places), Charisma, Intellect, Agility, Luck, plus Fighting and Aiming. Modifier = stat − 4.
    - Rolls: Basic = d20 + modifier ≥ difficulty level (DL). Versus = d20 + modifier + DL on each side; the defender wins ties.
    - FOV = 30° per Perception point (120° at Perception 4).
    - Action list with DLs, the item list, loot tiers, wounds and pain, and the formulas chapter.

## History

- Pedro has tried to make this game several times, on different platforms. Each attempt got better and none was finished. He kept switching between "a tool that helps run the tabletop game" and "a full game".
- The last attempt (Roblox, 3D, fairly detailed) showed potential. It isn't available to look at.
- Earlier digital versions used the rulebook's 4-slot command list. Players met mid-execution and did silly things like walking past each other. The next version used 1 movement + 1 general action with free looking (kept), but waiting through exploration turns was frustrating. That led to real-time exploration.
- Earlier art attempts: standard pixel art (too much work), minimalist icons and schematics (too abstract), detailed 3D (the last attempt). A dynamic camera mixing top-down and side views looked great but was hard to control and bad for spatial awareness. Pedro doesn't like isometric.

## Decisions, with reasons and rejected alternatives

**Roles**
- No referee (VM). Every ruling the paper game left to "common sense" or the VM must become a written rule.
- Rejected: a hybrid where a human VM could judge free-form "custom actions".
- The Host is out of scope for now. In the last attempt the Host kidnapped the players, filled the map with cameras and streamed the match, earning currency for catching action on camera and often helping weaker players to keep the show going. The lore can stay. An optional automated director can come later; design its events as server actions so a human Host could trigger them one day.
- The watcher is spectator only and low priority. For the first match, Pedro watches and his ~6 friends play.

**Time model**
- Option A, one shared clock (whole match pauses for any fight): fair, but explorers wait.
- Option B, local combat bubbles as in Divinity: Original Sin 2: nobody waits, but fighters lose in-game time while others loot. The best strategy becomes avoiding fights. Rejected.
- **Option C, chosen:** separate clocks with a limited lead. The allowed lead grows with distance between groups, with a hard cap (placeholder: 2 in-game minutes). On merge, the group that's ahead freezes in real time until the other catches up. Groups split when members can no longer affect each other.
- The rule that never breaks: players perceive or affect each other only when their clocks match. Small paradoxes on shared objects (a box already looted "in the future") are accepted.
- Interrupts (seeing or being seen, attacked, a trap) start combat turns. This fixes the walking-past-each-other problem.
- Build order: design around groups with their own clocks; the first build uses one shared clock; splitting and merging come before the 6-player match.

**Orders and controls**
- Clicks, buttons and the terminal all produce the same internal order (Command pattern; the terminal is an interpreter).
- Terminal grammar: plain English, defined as a context-free grammar. No Linux-style flags, no general pseudocode. Only `each` and `until` for iteration, and `when ...: ...; otherwise: ...` for conditionals.
- Autocomplete uses the same query as the click menu. Clicking a target while typing inserts its name. Every click order also shows in the log as the equivalent typed command.
- Players are RPG nerds, programmers and writers. The goal is that everyone understands the terminal by their second match.
- Rejected for the core rules: using an LLM to parse free text (cost, latency, inconsistent results).

**Conditionals**
- Always written with an `otherwise` fallback; without one, a conditional is useless with one action per turn.
- Penalty per condition (placeholder −2 each), applied to whichever branch runs. Agility reduces it, never to better than −1.
- Triggers must be things the character can perceive.
- Alternative under consideration: a "prepared" bonus for plain commands instead of a penalty.
- Rejected: paying for reactions with saved action points (no slots left to save from), and body "channels" for actions (too many edge cases).

**Art**
- Top-down 3/4 view, like Zero Sievert. Needs: wall cutaway near characters, fading roofs and upper floors, and a vision cone drawn in the projection.
- Characters are silhouettes in mid-range grays, with one accent per player, held items as lighter overlay sprites, and clear facing.
- Lighting is a main pillar (Godot 2D lights with normal maps) and also a mechanic.
- Effects that carry information come first (footprints, blood trails, for tracking). Atmosphere comes later (wind, dynamic water).
- 16 px = 1 m is a possibility, not decided. The current character sprite is about 27 px tall.

**Tooling**
- Godot 4.8, Compatibility renderer, Windows.
- Godlink MCP was chosen over Godot AI (hi-godot) for running the game and taking screenshots, even though Godot AI is more popular and more actively maintained.

## Plan

- First milestone: a small vertical slice. Two players, one small map, walk, look, open/close, punch, block, loot, simultaneous resolution over the network, one shared clock. If that loop feels like Versus, the rest is content.
- Test multiplayer with several game windows on one PC before involving friends.

## Next steps for Claude Code

1. Guide Pedro through committing `CLAUDE.md`, `docs/`, `addons/` and `project.godot`, one step at a time, with every git step spelled out.
2. Then start the design discussion that scopes the vertical slice. Settle these one at a time, giving your recommendation and asking for his decision:
    - Movement: grid or free, and the controls during exploration.
    - The first map, and how much of the 3D logic (floors, heights) the slice needs.
    - The data schema for objects and actions.
    - Timing inside a combat turn: what replaces the rulebook's cost and priority.
    - Which stats and rolls the slice needs.
3. Update `docs/design.md` when a meaningful step is taken or Pedro asks, not after every small decision (there will be back and forth). Add a dated row to its decision log each time.
