# Handoff from the design chat (2026-12-20)

Written by Claude in the claude.ai chat where Versus was designed, for Claude Code. It carries the history and the reasoning behind `docs/design.md`, so Pedro doesn't have to explain it again. Read it once, then follow "Next steps" at the end.

Updated 2026-12-21 by Claude Code. The sections from "Sources" to "Plan" are the original handoff and are kept as history; some of their decisions were superseded since (the time model is now one shared clock with premoves, not separate clocks or real-time exploration). The current state of every decision is the decision log at the end of `docs/design.md`. "Status" and "Next steps" at the end are current.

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

## Status (2026-12-26)

Built:

1. World from map pieces: 3D collision and a navmesh baked from them (`WorldBuilder`, `Nav`).
2. Debug view: the 3/4 projection, cutaway of upper floors, darkness outside the vision cone.
3. Clock and orders: one clock in 0.1 s ticks, two tracks per character, the decision timer, walking with 3D pathfinding, look orders as Door Kickers style waypoints.
4. Perception: 3D sight by raycasts, sound muffled by walls and floors, per-character events.
5. Networking: an ENet server that sends each client only what its character perceives; `tests/net_test.tscn` (the main scene) runs the server and two clients split-screen.
6. Controls pass:
    - clicks land on the 3D surface under the mouse;
    - orders are sketched as a draft and confirmed with Space, and unreachable walks are refused at once;
    - right click on a seen character opens a menu (look at, walk to);
    - looking at a character tracks them, with a 1 s grace when they drop out of view;
    - duration tags show running totals in three palettes (Lava to ice, Ink, Green to red);
    - a dev strip (F1) has collision boxes, unseen characters as ghosts, a timeline of everyone's orders, and autopilot per character through `Brain`, the first stand-in for NPCs. Bruno starts on autopilot.
7. Step 6 so far: actions as data (doors, punch, kick, block), rolls, tiebreaks, hit and sight interrupts, hitstun, looting and carrying, one queue per character. Conditionals (`IfOrder`): all the first triggers, `and`, `until`, `wait until`; by clicks through `Draft` and `Outline` (`until` and `wait until` only typed).
8. The terminal (2026-12-29): `Commands` turns a line into the same draft steps clicks make, and gives errors, fixes and suggestions; `Terminal` is the input line; `WorldBuilder` names the objects (`Outline.labels` on the client), `Places` holds directions.
9. Injuries (2026-12-29): `Body` simulates blood, heart and brain (numbers in `data/body.json`), `Signs` turns it into what each viewer can tell, `Autopsy` writes the medical report and `ReportPanel` shows it, one person per tab (Dev strip: Autopsy; Supplies gives a knife, a bandage and a medic kit), `OutView` is the unconscious screen. New actions: stab, check, bandage, treat, draw, stow.
10. Chances of success (2027-01-02): `Odds` works them out on the server, `Chances` rates, colours and multiplies them on the client; `odds_test` checks them against real rolls.
11. Foresight (2027-01-02): plays the queue and draft forward over the character's items, through every way a conditional can go, to refuse orders bound to fail. New actions that move or use items must be added to `Foresight._do`; `foresight_test` lists the cases.

Docs: `docs/design.md` (the game), the Claude Doc "Versus: technical documentation" linked in `CLAUDE.md` (the code), this file (history and next steps).

Test scenes in `tests/`: `controls_test` (reachability and tracking, 14 checks), `perception_test`, `world_test`, `debug_view_test`, `walk_test` (local, no network), `palette_test` (duration palettes side by side), `combat_test`, `door_test`, `loot_test`, `redraft_test`, `conditional_test`, `draft_test` (conditionals from clicks through a real server), `fairness_test`, `terminal_test` (every command, error and suggestion of the guide, on `maps/test_crates.tscn`), `body_test` (the course of typical injuries), `injury_test` (injuries in the simulation), `net_test` (the main scene), and `injury_play` (injuries by hand: a strip of situations over `net_test`'s two players, on `maps/test_injuries.tscn`).

Working notes:

- `validate_script` from the Godot plugin can report parse errors on every script, even untouched ones; running the scene is the real check.
- Mouse input sent to the game uses screenshot coordinates; when the screenshot is smaller than the window, distances in metres shrink with it.
- If a scene is already running that Claude didn't start, Pedro may be playing it: ask before stopping it.
- The mailbox to the design chat is paused until Pedro resumes it.

Open questions, listed in `docs/design.md`:

- The tracking grace: its length, whether stats change it, what counts as losing the target.
- Duration anchors (set by combat timings) and more palette themes.
- How far the autopilot `Brain` should grow into NPC decision making.
- Perception tuning and conditional penalties.

## Next steps

1. Design the pain rule (a free hit after several good reads), then host and join (start screen, names, 2 to 4 players), then a light UI pass (Pedro, 2027-01-02: logic and accessibility, not looks, since hand-made assets will cover everything). The injury block is built as a first version; winning waits, since the end condition is more complicated.
2. The playtest with friends is a distant goal (Pedro, 2026-12-29: friends are hard to reach over the holidays), so nothing should wait for it.
3. Later: the presentation systems (combat camera with shake and zoom, wounds on bodies, near-miss audio cues, parkour feedback), NPCs built on `Brain`, and for release builds: `GameServer.DEV_TOOLS` off and the `MCPRuntime` autoload removed.
4. Keep `docs/design.md` and the technical doc updated at meaningful steps, with a dated row in the decision log for each decision.
