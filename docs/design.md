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
- **Graphics:** 2D pixel art drawn over a hidden 3D world. The server simulates continuous 3D (any height, not separate floor layers); clients draw it as 2D sprites.
- **Simultaneous orders:** the clock stops while a player chooses, then all orders play out at the same time, not one after another.
- **Interactions:** many action types between players, with NPCs and with the map. Organising them is the main challenge. Objects and actions are described as data (object properties plus each action’s requirements and effects), not as code for every pair.
  - Object and action data live in plain text files (JSON), readable in any editor and clear in git diffs.
  - Objects carry only properties (`openable`, `material: wood`). Each action states its requirements (open: target is openable and closed, within 1 m), so a new object gets every fitting action automatically.

## Art direction

Pixel art in a top-down 3/4 view: simple sprites, a detailed world.

*Diagram: Top-down 3/4 keeps top-down logic and still shows bodies and walls (one wall block in three camera views)*

The same wall block in each view: top-down 3/4 adds a visible front face without changing the top-down game logic.

- **Perspective:** top-down 3/4 (oblique top-down), as in Zero Sievert. Game logic is top-down; sprites and walls are drawn slightly from the front, so bodies and wall faces show. Isometric views and dynamic cameras are ruled out.
- **What the perspective needs:**
  - Walls stay solid, except for a soft see-through circle where they cover the player's character, a person in view, or the floor the mouse points at (2026-12-28). A whole wall never fades.
  - Roofs and upper floors fade out when a character goes inside, with a way to switch floors.
  - The vision cone is computed in 3D (see Perception) and drawn in the projection, with darkness outside it (the rulebook’s FOV rule).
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

The whole match runs on one clock, and every order takes as long as it actually takes. Players can queue orders ahead (premoves), so the match flows without stopping while everyone has orders queued.

- **One clock:** the simulation advances in small ticks (placeholder 0.1 s) for everyone at once. There is no separate exploration mode and no fixed turn length.
- **Durations:** each order lasts its own in-game time: a walk takes distance ÷ speed, a punch about 1 s, searching a locker several seconds (placeholders).
- **Pace:** 1 in-game second per real second, with no fast-forward. Long calm stretches are part of the immersion.
- **Premoves:** players queue as many orders as they like, up to the whole match.
- **Waiting:** a player is asked for an order only when their current one ends or is interrupted. The clock waits only while someone has no order to run. That player has a timer if it runs out, their character waits.
- **Interrupts:** an event that no queued order covers stops the queues of the players involved, and they decide again: perceiving an unexpected player, damage from an unseen source, a trap. An event that a queued conditional covers runs that branch and does not interrupt.
  - **Built so far: a hit.** It cancels the target's whole queue, including the action in progress (the rulebook's "getting hit cancels your action"). An attack cancelled this way never lands. An `if someone hits me` being watched covers it instead (built).
  - **The cancelled steps come back as the draft**, ahead of anything already sketched: Space carries on as planned, Backspace trims, Esc drops them. The rules are unchanged (the steps must be confirmed again, and the server re-checks them); if the decision timer runs out, the character waits rather than resumes, so a hit always costs a moment.
  - **Sight is a player setting:** "Stop when I see someone" (on by default; a temporary button until the UI pass). On: seeing a character not seen in the last 3 s (placeholder) interrupts the queue, if there is one, and hands it back as a draft, like a hit. Off: seeing someone never interrupts; hits still do. Autopilot characters keep the setting and simply think again.
  - **Recovery survives a hit:** a hit clears the queue, but an action that has already landed keeps running to its end, so a fast attack still leaves its user open for the rest of its cost.
  - **Hitstun:** a hit also stuns the target (a status, not a queued order): nothing new starts until it ends, though the player can premove (actions already landed keep running, and interrupts don't cancel it). By default it lasts the rest of the attack's cost after it lands (0.8 s for a punch), so attacker and target are free at the same moment; an action can set its own `stun` in the data. Without it, landing a hit left the attacker in recovery while the target could answer at once.
  - **A block that holds frees the defender at once:** the guard ends the moment it stops an attack, while the attacker is still recovering (about 0.8 s after a punch), so reading an attack right earns a counter. Without it, every exchange after a hit started even and a fight became a loop of coin flips. A hit through a guard shows as "guard broken" with both rolls.
  - **Hit cooldown (anti-stunlock):** after a hit interrupts a character, further hits within 1 s (placeholder) still wound but don't interrupt or stun, so a stream of hits can't keep someone from acting.
  - **Same tick:** attacks landing on the same tick resolve in tiebreak order (d20 plus the attack's stat modifier, then the higher stat, then chance); an attacker hit first is interrupted, so their attack never lands.
- **Accepted cost:** one slow player makes everyone wait, up to the timer. Separate clocks per group were considered and dropped for one clock.
- **Open:** the timer length, and action durations. Pedro's idea (2026-12-23, for later): no timer at first; a countdown of 30 s to 1 min starts once the first player, or half of them, has confirmed.

## Movement

Movement is gridless and fully 3D in the rules: positions, facing and ranges use exact distances, not tiles or floor layers.

- **Positions** in metres (x, y, height); **facing** as an exact angle. The sprite snaps to 4 or 8 directions.
- **Heights are continuous:** floors, stairs, ramps and platforms can sit at any height.
- **Ranges** are distances (placeholders: loot within 1 m of the target).
- **Bodies** are capsules (placeholders: radius 0.3 m, height 1.7 m); walls, floors, stairs and ramps are 3D shapes.
- **Resolution:** the server moves everyone along their paths in small ticks; bodies that would overlap stop.
- **Pathfinding** uses 3D navigation meshes, which cover stairs and ramps. The server's 3D world is never drawn.
- **Speed** in m/s comes from the rulebook’s step formula, settled with the stats; the vertical slice uses one fixed speed.
- Map art may be drawn with tiles; the rules never use the tile grid.

## Multiplayer architecture

The server owns the game state, and each client only receives what its character can perceive.

- **Server-authoritative:** clients send orders; the server resolves them and sends back the results.
- **Per-player visibility:** each client gets only what its character perceives (FOV, hiding, noise). This rules out peer-to-peer lockstep, which sends the full state to every client and makes wallhacks trivial.
- **No lag compensation needed:** decisions are queued orders, so nothing depends on reaction speed over the network.
- **What a client receives:** its own character in full (queue, planned route and looks), the characters it sees (position, facing, name only), the events it perceives, and the clock. When the clock waits for someone else, it says "another player", never who.
- **Open:** whether one player hosts the match or a dedicated server runs it.

*Diagram: All inputs become one order; each client gets only what it perceives (order and visibility pipeline · inputs to clients)*

Clicks, buttons and typed commands all become the same order; the server resolves every order and sends each client only its own character’s view.

## Maps

Maps are built from pieces, and one set of pieces gives both the server’s 3D world and the client’s 2D drawing.

- **Piece:** a footprint on the ground (wall segment, floor slab, stair, crate), a base height and a top height (stairs and ramps vary along their length), properties, and a sprite.
- **Properties:** data, open-ended, and expected to grow large (material, blocks movement, blocks sight, opens, and many more) to support every kind of interaction.
- **Build step:** a Godot editor script generates the 3D collision world and the navigation mesh from the pieces.
- **Terrain:** mostly flat; maps are mostly indoors. Freeform slopes would need a separate height-map piece later.
- **What players know (2026-12-23):** the permanent parts of the map (walls, floors, stairs) are known to everyone from the start. Containers come in two kinds: fixed ones, placed by the map maker in the same spots every match and known from the start; and random ones, spawned per match, which must be discovered. Anything that can move or be destroyed is otherwise known only as last seen: each client remembers objects as its character last perceived them (position and state) and draws them faded out of view, as doors already are; a plan built on a stale memory fails when it runs. Fixed objects keep their names every match; random ones get theirs per match.
- **Size:** maps will be big and dense, so the world is split into spatial chunks from the start: map data, simulation and perception queries work per chunk, and clients receive only nearby chunks. Details are open.

## Loot and carrying

- **Containers** (the crate for now) are lootable objects. **Search** (3 s) shows what one holds, to the searcher only. The first search decides the contents with the rulebook's rule: round((Luck modifier + d20 / 2) / 2) items, each drawn by a d9 from a tier (1–5 common, 6–8 uncommon, 9 rare), then evenly within the tier. Later searchers find whatever is left.
- **Swap** is one action of fixed duration (2 s), however many items move: in a panel the player ticks what to take and what to leave, and the choice becomes a single drafted step. When it lands, left items go in first, then taken items come out; items already gone, or that don't fit, are skipped and reported.
- **Carrying:** weight is capped by Force (placeholder 5 kg per point, a hard cap: what would go over stays). Space comes from worn clothing: each piece has pockets of a size (jeans: 4 small; jacket: 2 medium, 2 small). Room by size: tiny 1, small 2, medium 4, large 8; an item takes room by its size and fits no pocket smaller than itself. A taken item goes to the smallest pocket it fits, else the hands, which hold one item of any size.
- **Items** are data (`data/items.json`): label, size, weight, tier. The list is the rulebook's loot tiers; sizes and weights are placeholders, and items have no effects yet.

## Feedback without art

Art arrives late, so every mechanic must be readable without sprites or animations.

- **Presentation events:** the simulation emits an event for everything that happens (who, what, target, where, result). Clients receive only the events their character perceives.
- **Debug view:** characters as placeholder shapes with a facing arrow, the vision cone outline, and floating text over the character for each event (“Ana punches Bruno: blocked”), plus an event log.
- **Fight view:** fight events skip the floating text. An attack draws a line from the attacker and a ring around the target that closes at the moment of impact; a guard is an arc in front of the defender, dashed while rising, solid while up. Results burst at the target and lean away from the attacker: hit (orange starburst, damage and body part), blocked (cyan, both rolls), miss (grey). A fight feed in the top right lists the last six results, and the camera shakes when your own character is hit. Other floating text stacks instead of overlapping.
- **Looks carry over:** a character being tracked stays tracked when the queue runs out; the next walk keeps tracking them (until they are out of sight past the grace time).
- **Later:** animations, sounds and the player log consume the same events, so adding art changes no game logic.

## Presentation layer

Combat and movement will have rich feedback that changes no rules: an immersive camera that shakes subtly on impact and zooms in and out to make a fight feel personal, wounds appearing on bodies, near-miss audio cues, and lighter versions of the same for climbing and parkour. These systems read the simulation and never write to it.

- **Structured events:** every event is data, not a sentence: actor, target, action type, result, magnitude (damage, how close a miss came), body part, position. The floating text is one rendering of that data among others. The event format is defined with the network messages in step 5.
- **Phases with times:** actions announce their phases ahead (wind-up, impact at a given time, recovery; for parkour: grab, climb, land). Queued orders make this possible, so the camera can zoom in before a blow lands.
- **One-way rule:** presentation (camera director, wound drawing, audio cues, floating text, animations) only listens to events and state. Any of it can grow without touching rules or orders.
- **Lasting visual state:** wounds and similar marks are part of a character's state (body part, severity), not only events, so anyone who meets the character later sees them.
- **No leaks:** effects use only what the player's character perceives. A blow from someone unseen can shake the camera at impact, never before it, so presentation never reveals a hidden player.

## Perception

Sight and sound are simulated in 3D; the server sends each client only what its character perceives.

- **Sight:** a 3D vision cone (30° per Perception point, from the rulebook) with raycasts from the eyes to several points on each body (head, torso, feet). It reaches wherever it physically can: down a stairwell, out of an upper window, past a railing.
- **Sound:** carries through walls and floors, muffled by each surface between source and listener, by material (footsteps through a wooden ceiling stay audible; through concrete, barely).
- **Darkness on screen:** the map is not secret, so each client draws its own visibility from the map geometry; the server filters only characters, objects and events.
- **Slice placeholders (2026-12-21):** sight range 30 m with no lighting yet; footsteps once a second, 45 at 1 m, minus 20·log10(distance), minus each surface crossed (concrete 30, wood 10, glass 6, dirt 40); heard at 15 or more, 2 less per Perception modifier point. A character is told when they start or stop seeing someone and when they hear something they can't see.

## Actions

Each character runs one queue of orders, one at a time (2026-12-21) if one ends, the next starts on the same tick. The two tracks, movement and general action, came from the tabletop's one move plus one action per turn; with durations, the turn is gone, and two queues complicated drafts, interrupts and conditionals.

*Diagram (online doc, predates action tracks): Every player picks a move and an action, then all resolve together*

- **Nothing combines except looking:** a look rides inside walks (see Controls). Attacking means stopping, and so does a guard. To chase, walk then punch, or `if Bruno is in reach: punch Bruno otherwise: walk to Bruno`.
- **Looking:** turning costs no action, only the time it takes to turn. Looking is an order like any other (see Controls).
- **Decisions:** short actions mean frequent decisions (fights); long ones mean few (a long walk).
- **Stats:** all nine from the rulebook, 1 to 10: Force, Perception, Durability, Charisma, Intellect, Agility, Luck, Fighting, Aiming. The vertical slice uses Fighting, Force, Durability, Agility and Perception.
- **Rolls (starting point from the rulebook):**
  - Basic: d20 + stat modifier must reach the action’s difficulty level (DL).
  - Versus: each side rolls d20 + stat modifier + DL; the defender wins ties.
  - Stat modifier = stat − 4.
- **Timing from the tabletop rules:** an action's cost is its whole duration and its priority is how soon it lands (5 priority = 1 cost). 1 cost = 1 s, so 1 priority = 0.2 s: a punch (priority 1) lands at 0.2 s and ends at 1 s; a kick (priority 2) lands at 0.4 s; a door moves at 0.4 s. Placeholders, in `data/actions.json`.
- **Block is a window:** the guard is up from when it lands (0.2 s) until it ends (1 s). An attack whose impact falls inside the window, from an attacker the defender sees, becomes a Versus roll (block DL +2; the defender wins ties). A block raised too early or too late misses, so reading the timing is the skill. Impacts resolve after everything else that lands on the same tick, so a guard going up on the impact tick counts: an exact tick match is a tie, and the defender wins.
- **Uncontested attacks** follow the rulebook's rule of one: only a natural 1 misses. A hit wounds a random body part (d6: legs, arms, torso, head) by the attack's damage. Replaced by the injury model below.
- **Injuries instead of health (2026-12-29, first version built):** no health points, which were the tabletop's easy way out. The model is a hurt hero in a film: clearly severe hits do what you expect, light ones don't kill out of nowhere, and the middle is uncertain, so any fight is tense. A bit of simulation is worth a small cost in game mechanics.
  - Each hit makes an injury: spot on the body, kind (blunt, cut, bullet), severity, direction. The server alone knows the truth.
  - Injuries feed hidden states: daze (blows, mostly to the head: passing out, then waking up alone), blood loss (cuts, bullets: weakness, passing out, death without treatment), vital damage (severe head or torso injuries: death on the spot). Limbs lose function (limp, weaker hits). So a character can die outright, pass out and recover, or pass out and die untreated.
  - Players only get signs, about themselves and about others: limping, a blood trail, breathing, blurred sight. Signs are usually right, sometimes one step off, never wildly wrong; they get clearer once the fight calms down or by spending time checking. The client is never sent the true severity.
  - Where a hit lands comes from the move and the situation (side, pose), with some chance. No aiming at body parts: choosing the move is the aiming, and a subsystem would add complexity and balance problems.
  - Injuries are part of the show: later drawn on the sprite where they landed (not only pre-drawn hurt sprites), with a very slight screen shake and sound. The first version uses placeholders and will be overhauled with the art.
  - **A simulated body decides the outcome (Pedro, 2026-12-29), not tables of odds or timers:** blood volume, heart rate, blood pressure, clotting per wound, concussion and pressure inside the skull run in the background. Passing out, waking up and dying are what happens when the brain gets too little blood or too hard a knock. Chance only decides what a hit damages (which vessel or organ, how deep). A quick prototype gave believable, playable times (untreated thigh artery: out at about 2 min, dead at 3.5; five quick punches to the head: out for about 20 s).
  - **Shock (2027-01-02):** every wound also jolts the body, by how bad it is and how hard it came. It adds up, fades in under a minute, and with daze lowers consciousness: first winded and weak, then out. Regular people (all stats 4) hit once a second go down after about 5 punches, 4 kicks or 4 stabs, and hardly ever after one. This is damage, not the pain rule.
  - **Damage adds up (2027-01-02):** shock fades, but the harm behind it hardly does. Past a limit the heart wears out, faster with every wound, so stab after stab kills in seconds however slowly each one bleeds. Stabs to the heart also add up. Surgery takes some of the harm away. Stabs on someone on the ground go deeper: about 8 or 9, one a second, kill (17 felt too many), like kicks.
  - The end-of-match reveal reads like a medical or autopsy report: cause of death, a written opinion, vital signs, wounds by region with a body chart, treatment, and what happened when with blood and pulse. One person at a time, with a tab for each (2027-01-02). For the living it says what would happen if they were left like that.
  - Knife attacks (`stab`) are in the first version; a bandage presses on one's own or someone else's wound. Nobody can tell dead from unconscious at a glance: it takes getting close and checking (`check`, about 2 s, also on oneself).
  - An unconscious player gets a dark screen, muffled sounds from the side they come from, their own real heartbeat, and blurred glimpses when close to waking. Only someone close to death gets a "Hold on" button, which buys time (about a minute more); a regular knockout never shows it. Orders given meanwhile wait until they wake; waking takes 2 s to stand.
  - Treatment: a bandage (4 s, used up) presses on the worst open wound; it does nothing for bleeding inside, whose only clue is getting worse. A medic kit (10 s, 15 s on oneself, used up) treats the worst wound of any kind and replaces some blood. Severe wounds treated on oneself work about 1 time in 5, and a failure makes the wound worse. Intellect moves the odds a little and makes signs clearer; a diagnosis skill for high Intellect comes later.
  - A knife must be drawn to stab (`draw`, `stow`, 1 s each); everyone in view sees it in the hand. **Blocking a blade with empty hands (Pedro, 2027-01-02):** a block that holds always stops the stab, but below Fighting 7 it costs a shallow cut on an arm; from Fighting 7 it is clean. A successful defence never lets the blade reach the body. With something in the hands it is clean (placeholder).
  - `someone` in a conditional never means a person on the ground. Bodies on the ground don't block the way. Blood drips on the floor and stays as a trail. Players remember the drops they have seen, which stay visible when they look away.
  - Numbers, all placeholders, are in `data/body.json` (the body and what each hit can damage) and `data/actions.json` (where each move lands and how hard). `tests/body_test` prints the course of typical injuries, to judge changes.
  - The match goes on whatever happens, even with everyone dead; the dead no longer affect it (nobody waits for their orders). The real end condition is more complicated and out of scope for now.
  - Luck (the attacker's against the target's) tilts how serious the damage is; Force hits harder and Durability resists being dazed.
- **Pain is separate from damage (2026-12-29):** its purpose is to reward several good reads in a row with a free hit. The rulebook tied it to damage only because that was easiest at the table, and doing so would over-reward. To be designed on its own.
- **Ordering an attack:** it can be ordered, and its wind-up started, with the target up to 0.5 m (placeholder) beyond reach plus leeway; it only has to be within reach plus leeway at impact.
- **Melee is target-locked:** an attack picks its target when it starts; no hitboxes or animation sync. At impact it lands if the target is still within reach plus a leeway (placeholder 0.5 m), so short attacks can't be escaped by walking away (a block or another defence must answer them), while a slow attack with a long wind-up can be.
- **Melee reach has three classes (2026-12-26):** unarmed 0.8 m, short weapons 1.0 m (knife, machete, crowbar), long weapons 1.2 m (bat, axe, pipe), all with the same leeway; an attack takes its class, never its own number. Punch and kick share the unarmed reach. The steps are small on purpose: at 1.4 m/s, 0.4 m costs about 0.3 s to close, which one good block earns; a much bigger gap would let the longer weapon hit again before the other gets close. Weapon attacks aren't built.
- **Wide attacks (later, for weapons):** an area property in the attack's data (such as a 90° arc within 1.2 m). At impact everyone inside the area, not only the target, rolls to defend, so swinging in a crowded hallway risks hitting a bystander or an ally.
- **Running order (2026-12-28):** within a tick, characters run in a random order, new every tick. A fixed order let the one who joined last strike first about 70% of the time when two characters walked into each other (`tests/fairness_test`).
- **Same tick:** when actions land on the same tick, a tiebreak roll with contextual modifiers decides which goes first; the first can cancel the other (specifics later).

## Orders and controls

Every input, whether a click, a button or a typed command, becomes the same internal order: action, target, modifiers, timing.

- **Command pattern:** clicks and buttons build orders directly; the terminal is an interpreter that parses text into the same orders. Both inputs can always do the same things.
- **Click controls:** click a target on the map (door, player, box) or use buttons. Clicking the ground orders a walk to that point (click-to-move).
  - **Nothing is keyboard-only (2026-12-23):** every key has a clickable way to do the same thing. Space, Backspace and Esc have buttons under the draft.
  - **Conditionals by clicks (2026-12-23):** built inline in the normal draft, not in a separate panel. Picking a trigger opens a branch; the next clicks go into it, indented as in the typed form; adding another `if`, switching to `otherwise` and closing the conditional each have a button. Only if this stays clean and elegant; otherwise the terminal becomes the definitive way to write conditionals.
    - First draft: one **If…** button on the draft bar (beside Undo, Clear, Confirm) opens a trigger menu grouped by subject (`someone`, each known character, later objects). While a conditional is open, the bar shows **+ If…**, **Otherwise** and **Done** (the period) instead. The right-click menu doesn't offer triggers: it stays about doing things to the target.
    - **Built (2026-12-26):** the draft and the confirmed queue show as an indented block, with the buttons under it (also **And...**). While a conditional is open, Space closes it and a second Space sends the draft; clicking an `if` or `otherwise` moves the cursor there; Backspace peels off one piece at a time, reopening a closed conditional. Done without an `otherwise` makes it `wait`: the character holds until a trigger fires, something interrupts, or the player presses **Stop waiting**. That button shows only during a wait with no limit; the queue then carries on, and every other confirmed order stays locked in.
    - **People in the block are clickable (2026-12-26):** in an open conditional, `someone`, `them` and names open the same menu as clicking that character on the map, adding to that branch. `someone` and `them` have a colour of their own (violet on a dark tag), used for nothing else; names use their character's colour.
    - **Branches aren't checked for reach or sight (2026-12-26):** nobody knows where the character will be, so any action is allowed and fails when it runs if it can't be done. Walks are refused only if no route exists even with every door open. `otherwise` is checked like the rest of the draft.
  - **Conditionals in the draft (2026-12-23):** the draft plans as if no trigger fires: steps after a conditional start where `otherwise` ends (reach checks, path previews), like a door order assumed to work. If a branch fires and a later action is out of reach when it comes up, it fails like any failed click order and the queue carries on; walks find their route when they run.
  - Typed commands show on the map exactly like click drafts (nodes, paths, duration tags). Branches are drawn faded or dashed, starting where the watch starts; their tags count from when the branch can start (after the trigger, and after any stun), written with a "+" (`+1.3 s`). `otherwise` and the steps after it keep normal tags.
  - The terminal's indented view of the draft shows the same tags, in the same palette colours as the map.
  - **Sketch, then confirm:** clicks build a draft of orders shown only on the player's screen. Backspace erases the last step, Esc the whole draft, and Space confirms it, sending it to the server as one batch. Space with an empty draft orders a wait. Only the draft can be erased; confirmed orders are premoves and stay. The decision timer keeps running while sketching.
  - **Chances of success (Pedro, 2027-01-02):** every order that rolls (attacks, blocks, surgery) shows its chance next to its time, and the biggest number on the screen shows the chance that all orders work. The colour shifts from high (green) through middling (yellow) to low (red).
    - Why: players at a big disadvantage should see it before a move gets them killed. Ghost previews like Yomi Hustle's were rejected: they turn the game into testing every possibility.
    - It is an estimate. It uses both sides' real stats (leaking them a little is fine), the player's own weakness and conditional penalties, but never a rival's plans or hidden injuries. An attack assumes the target guards half the time (`Odds.GUARDED`).
    - Orders that don't roll count as 100% and show nothing. A conditional counts as the average of its sections.
  - **Duration tags:** every queued or drafted step shows a tag with the time until that step finishes (a running total, so the last tag shows when the whole queue ends); the colour shows the same time. Palettes avoid red-versus-green and use the blue-yellow axis plus lightness, so they read with red-green colour blindness. Each tag has a themed fill that blends and a border that steps, so each border marks a stage of the theme. Permanent palettes, switchable in the dev panel: Lava to ice (molten lava with a black crust for quick, flowing lava, dark basalt with glowing cracks, frosted stone, glacier ice with white edges for slow) Ink (paper to ink, lightness only), and Green to red (a traffic-light reading, each tag edged in a darker shade of its colour, the green brighter than the red). The scale is set by combat, where tenths of a second decide who hits first, so calm exploring actions read as slow. Placeholder anchors: 0.3, 0.7, 1.5, 3 and 6 s, blended on a log scale.
  - **Moving the camera (2026-12-28):** drag with the middle mouse button, or hold the arrow keys. It then stays there, within the map, until **Back to my character** (or C) makes it follow again. An interrupt also brings it back, since the player has to decide right then.
  - Left click on the ground: walk there. A spot the character can't reach (a wall top, a crate, outside the map) is refused, and nothing is queued.
  - Right click on the ground: look there. Right click on a visible character: a menu of what can be done to them (for now look at, walk to; step 6 adds actions). Right click on an object (a door): look at it, plus every action that fits it and reaches it from where the draft ends.
  - **Distance line (2026-12-28):** a line in segments between the player's character and one other, instead of circles around everyone, which would clutter the view. Measured from the other person, so each colour says what happens if the player stands there: where an attack lands (reach plus leeway, 1.3 m unarmed), where it can be ordered but lands only if the gap closes (to 1.8 m), and beyond. It shows from 3 m (placeholder) so the approach can be planned, with the distance as a number, rounded up. It starts at the spot under the mouse if a walk could end there, else where the draft ends, else at the character. One line at a time: the person under the mouse, else the nearest. It uses only where the player sees them, never their orders. It is thin and quiet: solid, then dashed, then dotted, so it doesn't rely on colour alone; the number takes the colour of the segment the player is in.
  - **Walk into reach of (2026-12-28):** beside "walk to" in a person's menu; it stops just inside the distance where a hit lands (0.05 m margin, placeholder), while "walk to" goes on to 0.7 m.
  - **Short waits by clicks (2026-12-28):** a **Wait...** button under the draft offers 0.2, 0.5, 1 and 2 s; more of them add up. An interrupt hands these waits back in the draft; automatic waits are still dropped.
  - **Actions never add walks.** An action shows in the menu only when the end of the draft (the last placed walk node, or where the character stands) is within its reach, so it appears right after placing a walk node close enough. The terminal follows the same rule (2026-12-28): `search crate Neo` from too far is an error that offers `walk to crate Neo then search it`, accepted with one key.
  - **A draft runs in the order it was placed.** An action starts when the character reaches the waypoint it was placed after, and moves placed after an action wait until it ends (walk to the door, open it, walk through). Routes treat a closed door as a wall, unless an earlier step in the queue or draft opens it: the plan assumes the open works. If it doesn't, the walk stops at the door. A close order in the queue blocks routes through that door again. Each player plans from the door states their character last perceived.
  - Clicks land on the surface drawn under the mouse (a ramp, an upper floor), skipping what the cutaway hides. They also pass through walls, windows and doors to the floor behind (2026-12-28), so spots behind a wall play like any other. Right click still picks a door itself.
- **Looking (as in Door Kickers):** a look order is placed and queued like any other order; the character never follows the cursor in real time.
  - By default a character faces the way it walks.
  - A look sits at a waypoint (the end of the queue, or where the character stands): the character turns there to face the chosen spot, and the next walk keeps facing it (covering a door while crossing a room). The look holds until a later walk without one.
  - The turn is an order in the queue like any other.
  - Turning takes time (placeholder 360° per second; Agility may change it later).
  - **Tracking:** looking at a character keeps facing them while they're seen. If they drop out of view, the character keeps turning toward where they were heading, from what was seen, for a short grace (placeholder 1 s), and locks back on if they reappear. That way a third player walking between them doesn't break it. After the grace, the character faces the last seen spot. Static objects (a crate) are a fixed look.
  - The mouse only previews where a look would point. In the terminal: `while looking at …`.
- **No WASD in the main game:** direct WASD control exists only in interactive cutscenes.
- **Terminal grammar:** close to plain English, defined as a context-free grammar. Research and the full proposal: Claude Doc "Versus: designing the command language" (https://claude.ai/artifact/M16gSj6GAfJphMsNoZZ5Xh); decisions below win over it.
  - A controlled language: one meaning per sentence, never a guess. Verbs come from `actions.json`; each verb's canonical form is the word the event log uses, so anything the log says can be typed back.
  - Verb + target, with optional modifiers.
  - One line; Enter adds it to the draft, and Enter on an empty line confirms the draft (2026-12-28; a Shift+Enter newline may come later). `undo`, `clear`, `confirm` and `stop waiting` can be typed too. Steps chained with `then` (`;` is a short form). The draft shows a watch as an indented block.
  - Iteration only in friendly forms: `each`, `until`.
  - **`until` (2026-12-23):** `<action> until <condition>` is a watch with one branch, "stop": when it fires, the step ends and the queue carries on. One condition, paid as 0.1 s.
  - **`wait until <condition>`** needs no limit and has no cap (a waiting character isn't idle, so nobody is held up; waiting for Bruno is an ambush); `for <duration>` is optional. Interrupts still stop it.
  - **Plain `wait` (2026-12-28):** 1 s outside a conditional, like Space on an empty draft; `wait 2 s` sets the time. Inside `otherwise` it has no limit.
  - Conditionals as `if … otherwise …` (see Conditionals).
  - **Object names (2026-12-23):** fixed by the map and the same for every player, so they can be shared (and lied about, once speech exists). Each kind (crate, door…) draws from one list of 26 handles with unique first letters, assigned scrambled (not in order, so a name doesn't reveal how many there are), with Roman numerals for repeats: the second `crate Neo` is `crate Neo I`, then `Neo II`, `Neo III` (digits are accepted when typing: `crate neo 2` → `crate Neo II`). The name shows above the object once seen, in small monospace capitals (`NEO`). One letter picks the name: `search crate n` → `search crate Neo`. Maps may later give special objects proper names.
    - The list, after the Matrix's redpills and Zion crew, with invented names in the same style for the letters the films don't fill: Axel, Berg, Cypher, Dozer, Ellster, Flux, Ghost, Hamann, Ion, Jax, Kid, Link, Maggie, Neo, Onyx, Proxy, Quark, Roland, Soren, Tyndall, Umbra, Vector, Wick, Xeno, Yen, Zee.
  - **Places without a name (2026-12-23):** three ways, all valid. Clicking the ground while typing inserts the point as coordinates (`walk to x12 y4`; built as plain text instead of the `⌖` chip, so it can be edited); a readout near the cursor shows the coordinates under it. Relative forms for typing only: `walk 3 m north`, `walk 2 m toward door Kid`, `walk 2 m past door Kid`, `walk 3 m at 2 o'clock` (clock directions relative to facing, from the tabletop); named rooms later.
  - **Verbs (2026-12-23):** a synonym is accepted only if it can never become its own action. Canonical (also accepted): `walk to` (go to, move to), `look at` (face, turn to), `wait` (stay), `open`, `close` (shut), `search` (loot), `take`, `leave` (put), `punch`, `kick`, `block` (guard). `attack` and `hit` aren't actions: they ask which attack. Reserved for future actions: run, drop, check, hold, use, throw, grab, grapple, drag, pick up, lift, carry, push, pull, say, shout, whisper.
  - **Pronouns (2026-12-23):** `it` is the last object named in the same command; `them` the last character named; inside a branch whose trigger uses `someone`, `them` is whoever fired it. `him` and `her` are synonyms of `them`, with no gender check. Pronouns never reach into an earlier command. The echo replaces them with names, except a `someone` pronoun. With nothing to refer to, it's an error ("Punch whom?").
    - After `wait until` or `until` with `someone`, `them` is whoever ended it (2026-12-28): `wait until someone is in reach then kick them`. If the wait ran out with nobody there, orders on `them` fail.
  - **`each` (2026-12-23):** objects only. The draft expands it at once into steps (walk, act, walk, act…), nearest next by route from where the previous step ends, skipping ones already done (searched crates, doors believed open). It covers the ones in sight when the command is written; `within 10 m` (and later `in the kitchen`) changes the scope.
  - **`nearest` (2026-12-28):** `search nearest crate`, picked when the command is written; the draft shows which one.
  - **Swaps (2026-12-28):** `take knife and bandage, leave cloth`: typed lists, always one swap. A name means one of that item; `2 bandage` and `all bandage` take more. `from crate Neo` (`in` for `leave`) is optional: without it, the only searched container in reach, and with several the game asks.
  - **Look directions (2026-12-28):** `look north`, `look at 3 o'clock`: the same directions as `walk`: eight compass directions and clock directions.
  - **Height in coordinates (2026-12-28):** `x12 y4 h3` is optional; without `h`, the floor the character is on. Clicks write it when needed.
  - **Orders after an `until` (2026-12-28)** aren't checked for reach or sight when written, like a branch; they fail when they run if they can't be done.
  - **Prefixes:** any prefix that matches exactly one thing is accepted (`pu bru` → `punch Bruno`); otherwise the terminal asks. The echo shows the full form.
  - No Linux-style flags and no general pseudocode (variables, free loops).
  - **Later:** named rooms (an optional area name on map pieces, once real maps exist); speech verbs `say`, `shout`, `whisper` (free text carried as sound and never parsed, once hearing exists; the words are reserved now); saved plans.
- **Autocomplete:** after every word, suggests only the verbs, targets and connecting words valid at that point, using the same query as the click menu and only what the character knows, so it can't leak. Tab accepts. Clicking an object while typing inserts its name into the command line.
- **Errors (2026-12-23):** a command that doesn't parse sends nothing. Errors say what's wrong in plain words and offer the way out, never auto-correcting: `punch Carla` → "No one called Carla is in this match. In the match: Ana, Bruno."; `search crate` with two in sight → "Which crate: crate Neo (2 m) or crate Kid (9 m)?" (both clickable); `walk to door Kid while punching` → "Only looking can happen during a walk. Did you mean `… then punch …`?"; `stab Bruno` → "No action called 'stab'. Closest: punch, kick." Reserved words get the same answer as unknown ones. `help <verb>` shows the verb's pattern and one example, generated from the data.
- **Built (2026-12-29):** the whole terminal as described here and in the guide. Enter or `/` starts typing, Esc or a click on the map with nothing typed gives the keys back to the game, Up and Down bring back earlier lines, and Tab takes the first suggestion or fix.
  - `walk into reach of Bruno` types the click menu's "Walk into reach of" (confirmed by Pedro).
- **Learnability goal:** players understand the terminal by their second match. Every click order also appears in the log as the equivalent typed command.

```
go to storage room; search each locker
walk to x12 y4 while looking at door 2
if someone attacks me: block otherwise: search locker 3
```

## Conditionals

A conditional is a hedge, and each condition costs time (plus a roll penalty on rolls), so a correct plain command always beats a conditional.

- **Form (2026-12-23):** `if <trigger>: <actions>`, repeated as needed, ending with `otherwise: <actions>`. Left out, it means `otherwise: wait` (2026-12-28), like Done by clicks. `when` is accepted as an alias of `if`; echoes and the draft always show `if` (everyday English reads "if he shows up, call me" as a watch, and `when` sounded like the trigger was certain).
- **Delimiting:** `if` and `otherwise` start branches; a branch chains actions with `then` (or `;`); a period ends the conditional, and what follows is the next step in the queue. The draft shows the conditional as an indented block, so the reading can be checked before confirming:

```
if someone hits me: walk to the door then close it otherwise: search the crate. walk to the stairs

if someone hits me:
    walk to the door
    close it
otherwise:
    search the crate
walk to the stairs
```
- **Evaluation:** top to bottom; the first true condition runs, and `otherwise` runs if none is true.
- **A watch (2026-12-21):** when the step comes up, `otherwise` starts, and the triggers are watched while it runs; the watch lasts as long as `otherwise` does. If a trigger fires, `otherwise` stops (dropped, not resumed) and that branch runs instead. A trigger already true when the step starts fires at once, so `if Bruno is in reach: punch Bruno otherwise: walk to Bruno` also works as a plain check.
- **After a branch:** the queue carries on with the next step. Each conditional fires once; triggers aren't watched while the branch runs. Later steps can still be stopped by an ordinary interrupt.
- **Branches can be any actions, chained with `then`:** a move and an attack can share one conditional (there is one queue).
- **Cost (2026-12-23):** every branch starts 0.1 s later per condition (placeholder), and a branch that rolls also gets −1 per condition (placeholder). Any branch pays, `otherwise` included: an action controlled by a conditional is always slower, and weaker if it rolls, than a plain command.
- **Reacting to attacks:** with one condition, `if Ana attacks me: block` has the guard up at 0.3 s: too late for a punch (lands at 0.2 s), in time for a kick (0.4 s). Only a block ordered before the attack (a read) stops a punch, so the punch is the fast jab you have to guess and the kick the strong attack you can see coming. An exact tick match is a tie, and the defender wins (see Block is a window).
- **Agility:** used to reduce the penalty, never to better than −1; with a base of −1 that needs rethinking (open).
- **Triggers:** only things the character can perceive (FOV, hiding, noise).
- **Events and states (2026-12-23):** events are moments, worded as verbs; states last, worded with `is`/`see`, and every state has a named opposite, so there is no `not` (and no `or`: write several `if` branches). An event fires if it happens during the watch; a state fires if it is true at any tick of the watch, including the first.
- **First triggers (2026-12-23):**
  - Events: `I spot Bruno` / `I spot someone` (comes into view; covers the sight interrupt for that person); `Bruno attacks me` (an attack aimed at you starts its wind-up and you can see the attacker); `Bruno hits me` / `someone hits me` (covers the hit interrupt).
  - States: `I see Bruno` / `Bruno is out of sight` (also covers the sight interrupt for Bruno); `Bruno is in reach` / `Bruno is out of reach`.
  - Hearing, low health, doors and traps come later.
- **`someone`** (the only such word; no `anyone`) is decided when the trigger fires; inside that branch `them` (or `him`, `her`) means that character: `if someone attacks me: punch them`.
- **`and`** joins conditions, at most one event per condition, and each joined part counts as a condition for the cost.
- **`if someone hits me`:** the queue is kept instead of cleared, and the branch runs when the stun ends, plus 0.1 s per condition. The hit cooldown still applies. Example: `if someone hits me: walk to the door otherwise: search the crate`.
  - **Built in the simulation (2026-12-26):** all the first triggers, `and`, `until`, `wait until` and `them`. Orderable by clicks except `until` and `wait until`, which are typed. When the step comes up, `otherwise` unfolds into the queue and is watched until its last order ends; an action of `otherwise` that already landed keeps its recovery before the branch starts. Another interrupt hands the whole conditional back as a draft step. A hit within the cooldown doesn't fire the trigger: it covers exactly the hits that would have interrupted.
  - **Trigger details (2026-12-26):**
    - `is in reach`: a melee hit from you would connect right now, with what you're holding. For someone you can't see, neither `in reach` nor `out of reach` is true; `is out of sight` is, even if you never saw them.
    - `I spot` needs 3 s unseen, like the sight interrupt; `I see` doesn't.
    - `attacks me`: the 0.1 s per condition counts from the start of the wind-up.
    - `someone` is the same person throughout a branch joined with `and`; for a state, the nearest in view who fits.
    - A sight trigger covers its interrupt even when the rest of its `and` is false (the player already planned for that person); a hit is covered only if its branch runs.
    - Pedro confirmed the last two rules on 2026-12-29.
- **Triggers and interrupts are separate lists:** interrupts are a short fixed set (seeing someone, a hit, later seeing a trap); triggers are a wider vocabulary for conditionals, including states that should never interrupt (someone in reach, low health). Underneath, both read one event stream, so merging them later stays cheap.
- **Covering:** a trigger covers the interrupt about the same subject: `if I spot Bruno` covers seeing Bruno, not a third player; `if I spot someone` covers anyone. An interrupt the conditional doesn't mention still interrupts. Triggers with no matching interrupt cover nothing.
- **No hard cap** on the number of conditions: the growing penalty limits long chains.

*Diagram: The first true condition runs; every condition weakens the roll (conditional evaluation · 2 conditions and a fallback)*

Conditions are checked top to bottom; the first true one runs, and the penalty from every condition applies to whatever branch runs.

| Command | Conditions | Cost (placeholder) |
| --- | --- | --- |
| `block` | 0 | none |
| `if someone attacks me: block otherwise: search locker 3` | 1 | 0.1 s, −1 |
| `if someone attacks me: block if Bruno is out of reach: walk to Bruno otherwise: search locker 3` | 2 | 0.2 s, −2 |
| three conditions | 3 | 0.3 s, −3 |

Worked example with the rulebook’s Versus formula. A kicks B (lands at 0.4 s); both have Fighting 4 (modifier 0), A rolls 13 and B rolls 12, Block has DL +2, defender wins ties.

- B wrote `block`: A gets 13, B gets 12 + 2 = 14. **Blocked.**
- B wrote one conditional: the guard is up at 0.3 s; B gets 12 + 2 − 1 = 13. **Blocked on the tie.**
- B wrote two conditions: the guard is up at 0.4 s, on the impact tick, which counts; B gets 12 + 2 − 2 = 12. **The kick lands.**
- Had A punched (lands at 0.2 s), neither conditional would be in time.

**Under consideration:** a “prepared” bonus for plain commands instead of a penalty for conditionals. The gap is the same, but it feels like a reward. Penalty values get tuned in playtests.

## Interactive cutscenes

Planned moments where the UI disappears and the player moves the character directly with WASD in real time, for immersion.

- A separate system from the main game, interacting with few of its mechanics.
- Built after the vertical slice.

## Open questions

These topics are not designed yet.

- [ ] **Stats:** how each stat feeds each action. All nine rulebook stats are kept (decided 2026-12-20).
- [x] **3D map logic:** continuous height, 3D sight and muffled sound (2026-12-20).
- [x] **Map building:** pieces with footprints, heights and properties (2026-12-20).
- [ ] **Drawing heights in 2D:** height sorting, cutaways and lights at several heights.
- [ ] **Chunks:** chunk size, what each chunk holds, what runs in distant chunks.
- [ ] **Data schema:** property names and types, how requirements and effects are written. Decided: objects carry only properties; actions state their requirements (2026-12-20).
- [x] **Combining actions:** one queue; nothing combines except looking (2026-12-21).
- [x] **Timing:** no fixed turns; each action has its own duration (2026-12-20); one queue per character (2026-12-21).
- [ ] **Tiebreak roll:** its modifiers.
- [ ] **Action durations:** values per action, and how stats change them.
- [ ] **Expertises:** when they apply, with no referee to decide.
- [ ] **Damage:** tuning the injury numbers by playing; the pain rule (free hit after several good reads); the diagnosis skill.
- [ ] **Items:** crafting, item effects, clothing changes, soft or hard weight limit (hard cap for now).
- [x] **Movement:** gridless, click-to-move, look orders (2026-12-20, looking revised 2026-12-21).
- [ ] **Director:** which events it can fire, and when.
- [ ] **Hosting:** a player hosts or a dedicated server.
- [ ] **Interactive cutscenes:** who triggers them, one player or a group, how they hand back to the clock.
- [ ] **Tuning:** conditional penalties and delays, how Agility changes them, and the decision timer.
- [ ] **Running and interrupts (Pedro's idea):** walking past a trap you see interrupts you; running doesn't allow that interrupt, so you fall in. Probably not every interrupt: a hit should still stop a runner. Needs traps and running first.
- [x] **Drafts and conditionals:** an indented block, erased piece by piece (2026-12-26).
- [x] **Stuck waits:** a **Stop waiting** button ends a wait with no limit (2026-12-26).
- [ ] **Duration scale:** the exact anchor times (set by combat timings), more palette themes, and maybe colouring a step by its own time instead of the total.
- [ ] **NPC brains:** the autopilot brain (wander, glance around; track and approach anyone seen) is a first stand-in for NPC decision making.
- [ ] **Tracking grace:** its length, whether stats change it, and what counts as losing the target.
- [ ] **Perception tuning:** sight range and how light limits it, hearing values per sound and material, hearing rolls.

## Decision log

Newest first.

| Date | Decision | Note |
| --- | --- | --- |
| 2027-01-02 | Orders bound to fail are refused when written: items used up, left behind, put away or with no room for them, and conditions that can't hold | Only what nobody else can change counts (the character's own things and last known containers). Doors and people may change, so those are checked when the order runs |
| 2027-01-02 | Chances of success as percentages, with one big total | A weaker aid than Yomi Hustle's ghosts, which reward testing every possibility |
| 2027-01-02 | Shock: wounds add up quickly and fade | Pedro's playtest: people were tougher than professional boxers; punches took about 10 hits and kicks never knocked anyone out |
| 2027-01-02 | Blocking a knife with empty hands: shallow arm cut below Fighting 7, clean from 7 | Pedro's passive tied to Fighting. Three levels were rejected (harder to balance), and so were body cuts on a successful defence |
| 2026-12-29 | Self-surgery is allowed but rarely works; "Hold on" only close to death; a knife must be drawn first | Desperate options fit the film feeling; a regular knockout should give no hint; a drawn knife is a warning others can see |
| 2026-12-29 | No health points: hidden injuries, shown only as signs that are usually right; hits land by move and situation | Pedro wants film-like tension over subtracting a bar; rejected: the rulebook's health and d6 body part, aiming at body parts (complexity, balance) |
| 2026-12-28 | Reach shows as one segmented distance line, near reach only | Pedro's idea; circles around characters would pollute the view as more indicators come |
| 2026-12-28 | "Walk into reach of" and short waits by clicks | The distances and timings that decide who hits first couldn't be seen or controlled |
| 2026-12-28 | Characters run in a random order each tick | A fixed order favoured one player when two walked into each other |
| 2026-12-28 | Optional height in coordinates; eight compass directions; item names mean one, with a number or `all` for more; optional `from` | Always writing the height, four directions, taking every one by default, and always writing `from` were the alternatives |
| 2026-12-28 | Orders after an `until` are checked when they run | Refusing them when written would make `wait until Bruno is in reach then punch him` impossible. Only place and sight wait, though: what the character will carry is foreseen (see below) |
| 2026-12-28 | Typed lines join the draft; Enter on an empty line confirms | Sending at once was the alternative: faster, but a misread command would be locked in |
| 2026-12-28 | The terminal never adds walks either; the error offers the full command | Walking there automatically was the alternative |
| 2026-12-28 | `them` after a wait on `someone` is whoever ended it | An error, forcing an `if`, was the alternative |
| 2026-12-28 | Plain `wait` is 1 s; `otherwise` can be left out and means `wait` | A wait with no limit, and always requiring `otherwise`, were the alternatives |
| 2026-12-28 | Swaps as typed `take`/`leave` lists; `nearest`; look directions; typed `undo`, `clear`, `confirm`, `stop waiting` | Opening the swap panel, names only, targets only, and keys only were the alternatives |
| 2026-12-26 | A **Stop waiting** button ends a wait with no limit | The only confirmed order a player can call off; leaving them stuck as the price of a bad plan was rejected |
| 2026-12-26 | `them` is ordered by clicking the coloured word in the draft | Clicking your own character was rejected as inelegant; a ghost on the map suggests a position nobody knows; buttons crowd the bar as actions grow |
| 2026-12-26 | Done without an `otherwise` means `wait`; branches aren't checked for reach | Requiring an `otherwise`, and checking from where the conditional starts, were the alternatives |
| 2026-12-26 | Three melee reach classes: unarmed 0.8 m, short 1.0 m, long 1.2 m | One fixed distance (weapons lose identity) and a reach per attack (too much to balance now) were the alternatives |
| 2026-12-26 | Reach is unknown for someone out of sight; `out of sight` is true even if never seen; `I spot` needs 3 s unseen | Same memory as the sight interrupt |
| 2026-12-26 | A hit within the hit cooldown doesn't fire `hits me` | The trigger covers exactly the hits that would have interrupted |
| 2026-12-23 | Conditional cost: 0.1 s per condition on every branch, plus −1 per condition on branches that roll | Replaces the 2026-12-21 rule. A reaction block is up at 0.3 s: it can't stop a punch, only a kick, so punches must be read. A reaction-tick delay (cost twice) and "the attacker wins timing ties" were rejected |
| 2026-12-23 | An exact tick match between a guard and an impact is a tie; the defender wins | Matches the defender winning roll ties |
| 2026-12-23 | `when I'm hit` (now `someone hits me`) exists and covers the hit interrupt; the queue is kept and the branch runs after the stun | A hit that always clears the queue was the alternative |
| 2026-12-23 | Errors offer the way out and never auto-correct; reserved words answer like unknown ones | "Not in the game yet" for reserved words was the alternative |
| 2026-12-23 | Permanent map parts and fixed containers known from the start; random containers discovered; movable or destructible things known as last seen | Everything discovered (fog over walls too) was the alternative |
| 2026-12-23 | `each`: objects in sight, expanded in the draft, nearest next, done ones skipped | Every object the character knows of was the alternative: long tours, and it needs object memory |
| 2026-12-23 | Pronouns: `it`, `them` (`him`/`her` as synonyms, no gender), within one command; echo shows names | Accepting only `them` was the alternative |
| 2026-12-23 | Verb synonyms only where they can never become their own action; a reserved list for future verbs | Pedro: grab and pick up would clash with grappling in combat and dragging objects |
| 2026-12-23 | Unnamed places: click chips, coordinates (with a cursor readout) and relative forms (compass, toward/past, clock directions) | A click needs a written form anyway; relative forms keep a pure typist from getting stuck |
| 2026-12-23 | Object names fixed by the map, shared by all players, from a list of Matrix crew handles (Axel … Zee), one per letter | Names per player in the order seen were rejected (no shared callouts); NATO (predictable), the Soviet spelling alphabet (people's names, clashing letters), hex tags and plain hacker jargon (no personality) were considered |
| 2026-12-23 | The draft plans as if no trigger fires; branch tags count from the trigger ("+1.3 s"); typed drafts show on the map like clicks; terminal tags are coloured | Requiring a walk after every conditional, to re-anchor the plan, was the alternative |
| 2026-12-23 | Click players build conditionals inline in the draft; nothing is keyboard-only | A gambit-style panel was the alternative. Pedro: only if it stays clean; otherwise the terminal is the definitive way |
| 2026-12-23 | Conditionals use `if` (`when` accepted); branches chain with `then`; a period ends the conditional; `;` is optional | One action per branch was the alternative; without a delimiter "then walk to the stairs" after `otherwise` could belong to the branch or to the queue |
| 2026-12-23 | Terminal: one line; `until` as a one-branch stop watch; `wait until` uncapped; unique prefixes accepted; rooms, speech verbs and saved plans later | From the command-language research doc |
| 2026-12-23 | Triggers split into events (`I spot`, `attacks me`, `hits me`) and states with opposites (`I see`, `is in reach`); `someone` only, bound when it fires; `and` counts each part | People confuse events and states (Huang & Cakmak 2015); `I see <someone>` as a moment was decided earlier the same day and replaced |
| 2026-12-23 | First triggers: `I see <someone>`, `<someone> attacks me`, `<someone> is in reach`, `I'm hit` | Hearing, low health, doors and traps wait for their systems; wording replaced the same day (row above) |
| 2026-12-21 | One queue per character; nothing combines except looking | The two tracks came from one move plus one action per turn; with durations they only complicated drafts, interrupts and conditionals. Pairing actions with `while` was considered and rejected |
| 2026-12-21 | Conditional cost: −1 per condition on rolls, 0.1 s per condition on branches that don't roll, `otherwise` included | A conditional on a walk would otherwise be free, and everyone would wrap every walk in one |
| 2026-12-21 | Interrupts and triggers are separate lists; a trigger covers the interrupt about the same subject | Triggers want states that should never interrupt (in reach, low health); one shared list was considered |
| 2026-12-21 | After a branch fires, the queue carries on; each conditional fires once | Planning ahead should save the rest of the plan; clearing the queue would make a conditional buy only the first reaction |
| 2026-12-21 | A conditional is a watch: `otherwise` runs while the triggers are watched | A one-time check at the start of the step would almost never catch an attack |
| 2026-12-21 | A landed action keeps its recovery through a hit; a hit interrupts at most once per second; attacks can be ordered 0.5 m beyond reach plus leeway | Pedro's playtest: punches traded every 0.2 s because hits cancelled recovery; near misses of punch range were frustrating; stunlocks by spamming punches |
| 2026-12-21 | A successful block ends the guard at once, freeing the defender while the attacker recovers | Pedro's playtest: after a hit both fighters were free together, so nothing broke the loop; a parry action that stuns was the alternative |
| 2026-12-21 | Loot: contents decided on the first search with the searcher's Luck; search reveals, then one fixed-duration swap moves any number of items | Pedro: keeps Luck meaningful; arranging items is one action whatever is moved |
| 2026-12-21 | Carrying: weight capped by Force; space from pockets in worn clothing, sized tiny to large; hands hold one item of any size | Pedro: a simulated version of "what could they reasonably carry"; one item in hands keeps it simple |
| 2026-12-21 | A hit stuns the target for the rest of the attack's cost (per-action `stun` overrides) | Pedro's playtest: landing a hit let the target answer at once while the attacker was still recovering |
| 2026-12-21 | Tracking carries into new orders after the queue runs out | Pedro's playtest: running from Bruno meant re-ordering the look after every batch |
| 2026-12-21 | Interrupting on sight is a per-player setting, on by default; only someone not seen in the last 3 s counts | Pedro: players choose whether seeing someone stops them; the memory avoids repeated stops when someone steps briefly out of view |
| 2026-12-21 | A hit cancels the target's whole queue; their client puts the cancelled steps back in the draft | Keeping the rest of the queue was rejected: it was planned for a situation that no longer exists, and it would make conditionals pointless |
| 2026-12-21 | Same-tick attacks: tiebreak roll (d20 + stat modifier, then stat, then chance); a hit first cancels the other | The rulebook's tying rule |
| 2026-12-21 | Timing: 1 cost = 1 s, 1 priority = 0.2 s; an action lands at its priority time and ends at its cost | Converts the tabletop cost and priority directly |
| 2026-12-21 | Block is a window (up from 0.2 s to 1 s) against attacks it sees | A block held until hit was rejected: it removes the timing game |
| 2026-12-21 | Melee attacks are target-locked; at impact they land if the target is within reach plus a leeway | Escaping a hit by walking away was rejected, as in the tabletop game's priority and cost rules; exact hitboxes were rejected (animation sync, cost) |
| 2026-12-21 | Wide attacks: an area in the attack's data; everyone inside rolls to defend at impact | Bystanders and allies can be hit; comes with weapons, after the punch |
| 2026-12-21 | Actions never add walks: in the click menu an action shows only when the draft's end is within reach; a draft runs in placement order (an action waits for its waypoint, later moves wait for the action) | Pedro: actions shouldn't have the power to create walk orders; the terminal gets its own rules |
| 2026-12-21 | Clients see only their own plans; others appear only when seen, without their queues; the clock's wait names no one | Built in step 5 |
| 2026-12-21 | Looking is a queued order, Door Kickers style: a look sits at a waypoint and carries into the next walk; turning takes time | Replaces the mouse setting the facing in real time, which broke the turn-based model; a separate look track was rejected |
| 2026-12-21 | Orders are sketched as a draft and confirmed with Space (empty: wait); only the draft can be erased | Players can plan a chain and change their minds before committing |
| 2026-12-21 | Looking at a character tracks them while seen, with a short grace when they drop out of view | A brief block (someone walking between) shouldn't break tracking |
| 2026-12-21 | Presentation layer: structured events with phases, one-way from simulation to presentation, no leaks of unperceived information | Supports the combat camera, wounds and audio cues planned later |
| 2026-12-20 | Object and action data in plain text files (JSON) | Godot resources were rejected: slow bulk edits, harder diffs |
| 2026-12-20 | Objects carry only properties; actions state their requirements | Objects listing their allowed actions was rejected |
| 2026-12-20 | All nine rulebook stats kept in the data, 1 to 10, modifier = stat − 4 | The slice uses five of them |
| 2026-12-20 | Actions landing on the same tick: a tiebreak roll with contextual modifiers | Both-happen was recommended and rejected; specifics later |
| 2026-12-20 | No fixed turns: each action has its own duration; movement and general action run on two tracks | Pedro: a fight step feels like ~1 s, a walk takes as long as the walk |
| 2026-12-20 | Presentation events plus a debug view with placeholder shapes and floating text | No art yet; animations later consume the same events |
| 2026-12-20 | Spatial chunks from the start | Maps will be big and dense |
| 2026-12-20 | Maps built from pieces with open-ended properties; terrain mostly flat | One source for the 3D world and the 2D drawing |
| 2026-12-20 | Drawn as 2D sprites over a hidden 3D world | A 3D scene rendered as pixel art was recommended and rejected |
| 2026-12-20 | Sight fully simulated in 3D; sound muffled through walls and floors | Sight reaches wherever it physically can |
| 2026-12-20 | Continuous height; multi-story building in the vertical slice | Separate floor layers were recommended and rejected |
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
