# Pacific Drive's anomalies, and which ones fit here

What each does in Pacific Drive comes from its wiki (pacificdrive.wiki), estnn's
anomaly list and Steam threads, read in December 2026. Where they disagree it
says so. Nothing is copied from the game: models, sounds and effects are Scrap
Mechanic's own or made for this mod.

## In the mod

| Anomaly | Script | Try it |
|---|---|---|
| Bunnies (Bolt / Broken Bunny) | `Bunny.lua`, `ZoneBunnies.lua` (zones.md, "Bunnies") | `/bunnies` |
| Tourists | `Tourist.lua`, `ZoneTourists.lua` (below) | `/tourists` |
| Swirl (Left-Right) | `ZoneHazards.lua` (below) | `/swirl` |
| Shaker | `ZoneHazards.lua` (below) | `/shaker` |
| Tornadoes (the mod's own) | `ZoneTornadoes.lua` | |

## The list

| Anomaly | In Pacific Drive | Fits here? |
|---|---|---|
| **Tourist** | Plastic dummies, alone or in groups of up to 20, on roads, roofs and in houses. They only shift when you aren't looking. Touch one and it explodes, and its neighbours with it; a flare thrown at them sets them off from afar. They drop plastic and copper wire. Steam players say they come closer in the dark. | Yes. **Done** |
| **Happy Hare** | A bunny that latches on and mends the parts near it. | Yes: the bunnies' code with a kind twist. Next |
| **Left-Right** | An orange and blue swirl. Drive in and the steering swerves left and right. (One article gives this to the Abductor; the wiki says Left-Right.) | Yes: a sideways push on the car, no damage. **Done** |
| **Shaker** | Cracks with yellow light that blast hot slime up at intervals and throw the car. | Yes: the glow before each blast is the warning. **Done** |
| **Abductor** | A floating ball of scrap with a blue-green light. Come too close and it turns red, hooks the car with a wire and drags it off. A flare or a thrown resource distracts it. | Yes, but the pull has to stay fair. After those |
| **Spark Tower** | Sends lightning creeping along the ground at the car. Smash its generators to stop it. | Maybe |
| **Pickpocket** | A bundle of tyres with a claw and a siren. Takes a part off the car (estnn: an item from your bags) and flies away. | Maybe: taking parts off somebody's own build would feel bad; an item it drops when shot is kinder |
| **Bollard** | The ground shakes, then chunks of it shoot up. | Maybe: needs its own terrain-like parts |
| **Ticking Tumbler** | Crates that roll about and explode when touched, or after a minute. | Close to the Tourists and the Minefield condition |
| **Wriggling Wreck** | A wreck that shivers and calls electric robots. | Maybe |
| **Shocked Tourist / Tour Bus** | Tourists linked by sparks; a ring of Tourists melted together. | Later, on top of the Tourists |
| **Hot Dust, Radiant Dredge, Dust Bunny** | Radiation. | No: there's no radiation here |
| **Spike Log** | Punctures tyres. | No: tyres don't puncture |
| **Colossal Cappy** | A harmless giant. | No: it needs a big model of its own |

## Rules for all of them

- The server decides, everyone sees the same.
- A clear sign before anything hurts, nothing you can't get away from, no harsh sounds.
- More of them deeper, and where the route planner shows more anomalies.
- They're leftovers for the world pool (`LEFTOVER_UNITS`), never in landmarks or
  close to someone arriving, and each has a console command.

## Tourists

A mechanic's clothes (the game's own) on a blank dummy head
(`Characters/Mesh/tourist_head.dae`, made for the mod), with a small gas canister
strapped on. Settings are the `TOURIST_*` values in layouts.lua.

- **Placing** (`ZoneTourists.lua`): a group in some cells on their first load this
  trip, in a ring, a queue, a crowd or a row with their backs turned.
- **Still**: `TouristCharacter` holds one animation at one moment (`POSES`) every
  frame. The character is `static`, so it can't be pushed.
- **Moving**: each unit checks four times a second whether anyone is looking its
  way (a wide angle, walls ignored, so it's never caught moving). Once seen and
  then not watched it may change pose and turn to the nearest player; at night it
  also moves 1 to 2.5 m closer, never closer than
  `TOURIST_KEEP_AWAY`. (`setWorldPosition` does nothing on a `static` character, so
  it's removed and the same one is put down at the new spot.)
- **Going off**: the canister glows red within `TOURIST_GLOW_DISTANCE`. A touch, a
  bump, a shot or a blast arms it: it flashes and ticks, then blows and arms the
  ones within `TOURIST_CHAIN_DISTANCE`. A glowstick landing near turns them all to
  it, then they go off by themselves (`ZoneWorld.server_onProjectile`).
- **The blast** (`TOURIST_BLAST`) is weak because a whole group goes off: driving a
  140-part truck through five broke 13 parts. `sm.physics.explode` only hurts people
  within its breaking radius, so the script hurts those on foot itself.
- The player's own outfit and heads ship only as pre-built files, so a mod can use
  the game's `.rend` files for them but can't put its own textures on those meshes.
  That's why the head is an effect on the `jnt_head` bone.

## Swirl and shaker

Both stay in one place and are kept in the zone's saved data (`saved.hazards`,
cleared when a new trip starts), so they're still there after a reload. What they do
follows from the game's tick: the server pushes, each screen draws, and nothing is
sent in between. Settings are the `HAZARD_*`, `SWIRL_*` and `SHAKER_*` values in
layouts.lua. Never within `HAZARD_SAFE_DISTANCE` of someone or in landmarks.

- **Swirl**: orange and blue lights turning in a spiral. A car being driven through
  is pulled left and right in turns (up to a few metres off course at 18 m/s, less
  than 2 m at a crawl). It never breaks or hurts anything.
- **Shaker**: a row of 3 to 5 cracks. Each one swells and creaks for 1.5 seconds, then
  bursts and throws up what's on it, one after the other. A car jumps about a metre;
  on foot it costs 10 health. `SHAKER_TIP` above 0.1 lays the starter truck on its side.
