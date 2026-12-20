# Versus — Design Document

> The design doc for Versus, maintained in this repo. It started as an online Claude doc (exported 2026-12-20), which may now lag behind; diagrams exist only there.

Dec 20, 2026 · @Pedro

## Vision

Versus is an online PvP game: several characters are trapped on a map and only one leaves standing. It keeps the freedom and creativity of a tabletop RPG session, but rules decide the outcomes instead of a referee.

- **Origin:** a game played with friends since school. It began as loose combat judged by a game master and grew into a system with numbered stats, d20 rolls and turn rules (the paper rulebook *Versus Roleplay Edition*).
- **Feel:** calm but tense exploration while characters search for each other, and fast, intense fights when they meet.
- **Goals carried over from the rulebook:**
  - Fun, mentally stimulating PvP strategy.
  - Freedom of action close to a tabletop session.
  - Enough rules that decisions and their outcomes matter.
  - A small rule set that still covers almost any action.
- **Where freedom comes from:** with no referee, freedom comes from systems interacting: many verbs, many things they apply to, and object properties that combine.
- **First target:** one match for about 6 players plus 1 spectator.

## Platform and fixed constraints

These points are settled and frame every other decision.

- **Engine:** Godot.
- **Online multiplayer.**
- **Graphics:** 2D pixel art. Maps are three-dimensional in logic (heights, floors); the exact model is open.
- **Turns:** the whole game is turn-based and parallel. Time stops while players choose, then all choices play out at the same time, not one after another.
- **Interactions:** many action types between players, with NPCs and with the map. Organising them is the main challenge. Objects and actions are described as data (object properties plus each action’s requirements and effects), not as code for every pair.

## Art direction

Pixel art in a top-down 3/4 view: simple sprites, a detailed world.

*Diagram: Top-down 3/4 keeps top-down logic and still shows bodies and walls (one wall block in three camera views)*

The same wall block in each view: top-down 3/4 adds a visible front face without changing the top-down game logic.

- **Perspective:** top-down 3/4 (oblique top-down), as in Zero Sievert. Game logic is top-down; sprites and walls are drawn slightly from the front, so bodies and wall faces show. Isometric views and dynamic cameras are ruled out.
- **What the perspective needs:**
  - Walls cut away or made transparent near characters behind them.
  - Roofs and upper floors fade out when a character goes inside, with a way to switch floors.
  - The vision cone is computed on the ground plane and drawn in the projection, with darkness outside it (the rulebook’s FOV rule).
- **Characters:** silhouettes in shades of gray, kept in a middle range so they read in both dark and lit areas.
  - One muted accent per player (armband, scarf, cap) to tell players apart.
  - Held items as slightly lighter overlay sprites, readable at a glance.
  - Clear facing in 4 or 8 directions.
  - Blood stains show on the gray body.
- **Lighting:** a main pillar. Godot 2D lights with normal maps give rim light on characters and light through windows. Light is also a mechanic: perception, hiding, flashlights, night vision.
- **Effects that carry information come first:** footprints in dirt and puddles, blood trails and stains. They let players track each other.
- **Atmosphere later:** wind moving trees and cloth in one direction, dynamic water.
- **Scale (possibility, not decided):** 16 px = 1 m, matching the rulebook’s 1 m squares. The current character sprite is about 27 px tall, about 1.7 m at that scale.

Reference sprite for the character style: a gray silhouette, about 27 px tall.

(Reference sprite: see the online design doc.)

## Roles

Players are the only role that affects the match; there is no referee.

- **Players:** each controls one character.
- **Watcher:** spectator only, with no way to affect anyone. Low priority. The first version follows one group of players; a delayed overview of the whole map may come later.
- **No referee:** every ruling the paper game left to common sense or to the game master becomes a written rule.
- **Host (out of scope):** a playable role from an earlier attempt. The Host kidnapped the players, filled the map with cameras and streamed the match, earning currency for catching action on camera and often helping weaker players to keep the show going. The lore can stay; the role waits for a later version.
- **Automated director (optional, later):** fires events when a match stalls, such as lights going out or an area unlocking. Events are server actions, so a human Host could trigger the same events later.

## Time model

The whole match runs in turns on one clock. Players can queue turns ahead (premoves), so the match flows without stopping while everyone has orders queued.

- **One clock:** every player is always on the same turn. There is no separate exploration mode.
- **Pace:** 1 in-game second per real second, with no fast-forward. Long calm stretches are part of the immersion.
- **Premoves:** players queue as many turns as they like, from one to the whole match. A long order (`go to storage room; search each locker`) fills many turns.
- **Waiting:** a turn resolves when every player has an order for it. A player with an empty queue has a timer; when it runs out, their character waits.
- **Interrupts:** an event that no queued order covers stops the queues of the players involved, and they decide again: perceiving an unexpected player, damage from an unseen source, a trap. An event that a queued conditional covers runs that branch and does not interrupt.
- **Accepted cost:** one slow player makes everyone wait, up to the timer. Separate clocks per group were considered and dropped for one clock.
- **Open:** how many in-game seconds a turn covers, and the timer length.

## Movement

Movement is gridless: positions, facing and ranges use exact distances, not tiles.

- **Positions** in metres; **facing** as an exact angle. The sprite snaps to 4 or 8 directions.
- **Ranges** are distances (placeholders: punch reach 0.8 m, loot within 1 m of the target).
- **Bodies** are circles (placeholder radius 0.3 m); walls are shapes.
- **Resolution:** the server moves everyone along their paths in small ticks; bodies that would overlap stop.
- **Pathfinding** uses navigation meshes; **line of sight** uses raycasts against walls.
- **Speed** in m/s comes from the rulebook’s step formula, settled with the stats; the vertical slice uses one fixed speed.
- Map art may be drawn with tiles; the rules never use the tile grid.

## Multiplayer architecture

The server owns the game state, and each client only receives what its character can perceive.

- **Server-authoritative:** clients send orders; the server resolves them and sends back the results.
- **Per-player visibility:** each client gets only what its character perceives (FOV, hiding, noise). This rules out peer-to-peer lockstep, which sends the full state to every client and makes wallhacks trivial.
- **No lag compensation needed:** decisions are queued turns, so nothing depends on reaction speed over the network.
- **Open:** whether one player hosts the match or a dedicated server runs it.

*Diagram: All inputs become one order; each client gets only what it perceives (order and visibility pipeline · inputs to clients)*

Clicks, buttons and typed commands all become the same order; the server resolves every order and sends each client only its own character’s view.

## Turn structure

Every turn gives a character 1 movement action and 1 general action; looking is free.

*Diagram: Every player picks a move and an action, then all resolve together (one turn · 3 players)*

- **Movement action:** walk, run, jump and similar.
- **General action:** attack, block, open, loot, a conditional order and so on.
- **Looking:** turning to look in a direction costs no action; it is limited only by time.
- **Rolls (starting point from the rulebook):**
  - Basic: d20 + stat modifier must reach the action’s difficulty level (DL).
  - Versus: each side rolls d20 + stat modifier + DL; the defender wins ties.
  - Stat modifier = stat − 4.
- **Open:** how actions are timed inside a turn (the rulebook’s cost and priority), and which actions can be combined.

## Orders and controls

Every input, whether a click, a button or a typed command, becomes the same internal order: action, target, modifiers, timing.

- **Command pattern:** clicks and buttons build orders directly; the terminal is an interpreter that parses text into the same orders. Both inputs can always do the same things.
- **Click controls:** click a target on the map (door, player, box) or use buttons. Clicking the ground orders a walk to that point (click-to-move).
- **Looking:** the mouse sets where the character looks; the vision cone follows the cursor while the character walks elsewhere. In the terminal: `while looking at …`.
- **No WASD in the main game:** direct WASD control exists only in interactive cutscenes.
- **Terminal grammar:** close to plain English, defined as a context-free grammar.
  - Verb + target, with optional modifiers.
  - Chaining with `;` or `then`.
  - Iteration only in friendly forms: `each`, `until`.
  - Conditionals as `when … ; otherwise …` (see Conditionals).
  - No Linux-style flags and no general pseudocode (variables, free loops).
- **Autocomplete:** suggests only verbs and targets valid right now, using the same query as the click menu. Clicking an object while typing inserts its name into the command line.
- **Learnability goal:** players understand the terminal by their second match. Every click order also appears in the log as the equivalent typed command.

```
go to storage room; search each locker
walk to x12 y4 while looking at door 2
when attacked: block; otherwise: search locker 3
```

## Conditionals

A conditional is a hedge, and each condition costs a roll penalty, so a correct plain command always beats a conditional.

- **Form:** `when <trigger>: <action>`, repeated as needed, always ending with `otherwise: <action>`.
- **Evaluation:** top to bottom; the first true condition runs, and `otherwise` runs if none is true.
- **Penalty:** each `when` adds a penalty to whichever branch runs, `otherwise` included.
- **Agility:** reduces the penalty, never to better than −1.
- **Triggers:** only things the character can perceive (FOV, hiding, noise).
- **Interrupts:** an event a queued conditional covers runs that branch and does not interrupt the queue, so careful premoving pays off.
- **No hard cap** on the number of conditions: the growing penalty limits long chains.

*Diagram: The first true condition runs; every condition weakens the roll (conditional evaluation · 2 conditions and a fallback)*

Conditions are checked top to bottom; the first true one runs, and the penalty from every condition applies to whatever branch runs.

| Command | Conditions | Penalty (placeholder) |
| --- | --- | --- |
| `block` | 0 | none |
| `when attacked: block; otherwise: search locker 3` | 1 | −2 |
| `when attacked: block; when enemy flees: chase; otherwise: search locker 3` | 2 | −4 |
| three conditions | 3 | −6 |

Worked example with the rulebook’s Versus formula. A punches B; both have Fighting 4 (modifier 0), both roll 12, Block has DL +2, defender wins ties.

- B wrote `block`: A gets 12, B gets 12 + 2 = 14. **Blocked.**
- B wrote one conditional: B gets 12 + 2 − 2 = 12. **Blocked on the tie.**
- B wrote two conditions: B gets 12 + 2 − 4 = 10. **The punch lands.**

**Under consideration:** a “prepared” bonus for plain commands instead of a penalty for conditionals. The gap is the same, but it feels like a reward. Penalty values get tuned in playtests.

## Interactive cutscenes

Planned moments where the UI disappears and the player moves the character directly with WASD in real time, for immersion.

- A separate system from the main game, interacting with few of its mechanics.
- Built after the vertical slice.

## Open questions

These topics are not designed yet.

- [ ] **Stats:** which rulebook stats stay, their scale and modifiers.
- [ ] **3D map logic:** floors, per-tile height, line of sight.
- [ ] **Data schema:** object properties, action requirements and effects.
- [ ] **Combining actions:** which actions can happen together in one turn.
- [ ] **Timing inside a turn:** what replaces the rulebook’s cost and priority.
- [ ] **Turn length:** in-game seconds per turn.
- [ ] **Expertises:** when they apply, with no referee to decide.
- [ ] **Damage:** wounds, pain and status effects.
- [ ] **Items:** loot, crafting, carrying limits.
- [x] **Movement:** gridless, click-to-move and mouse looking (2026-12-20).
- [ ] **Director:** which events it can fire, and when.
- [ ] **Hosting:** a player hosts or a dedicated server.
- [ ] **Interactive cutscenes:** who triggers them, one player or a group, how they hand back to the turn clock.
- [ ] **Tuning:** conditional penalties and the turn timer.

## Decision log

Newest first.

| Date | Decision | Note |
| --- | --- | --- |
| 2026-12-20 | WASD only in interactive cutscenes, a separate system built after the slice | Main game uses click-to-move, the terminal and mouse looking |
| 2026-12-20 | Gridless movement: exact positions, distances for every range | A 1 m grid was recommended and rejected |
| 2026-12-20 | One clock for the whole match; separate clocks dropped | Simpler; a slow player makes everyone wait, up to the timer |
| 2026-12-20 | Events covered by a queued conditional don't interrupt | Careful premoving pays off |
| 2026-12-20 | Empty queue plus a timer: the character waits | |
| 2026-12-20 | Everything is turn-based on one clock, with premoves; 1 in-game second per real second, no fast-forward | Replaces the split between real-time exploration and combat turns |
| 2026-12-20 | Pixel art in a top-down 3/4 view, gray silhouette characters, simple sprites in a detailed world | Scale not fixed; 16 px = 1 m under consideration |
| 2026-12-20 | Conditionals use `when … ; otherwise …` with a penalty per condition | A correct plain command beats a hedge |
| 2026-12-20 | Body “channels” for actions rejected | Too many edge cases |
| 2026-12-20 | Terminal grammar close to plain English, alongside click controls | Both produce the same internal order |
| 2026-12-20 | Watcher is spectator only | Low priority |
| 2026-12-20 | Separate clocks with a limited lead (Option C) | Superseded the same day |
| 2026-12-20 | Real-time exploration, turn-based combat started by interrupts | Superseded the same day |
| 2026-12-20 | Turn: 1 movement + 1 general action, looking is free | Replaces the 4-slot command list |
| 2026-12-20 | Server-authoritative with per-player visibility | Hidden information must stay hidden |
| 2026-12-20 | No referee; Host role out of scope | Optional automated director later |
