# The Deep Zone

Status: stages 1 and 2 and the storm limit are **built and checked without the
game, not yet seen in it**. **Only new Deep worlds get the new look.** Worlds
made before (also those waiting in the pool, pinned ones) keep their old ground
and have no Surges or Heart. The storm limit works in all of them.

## The idea: the ground is glass and the rocks have let go

Something hit this place so hard that the ash melted and gravity never came
back properly.

1. **The sky line.** Whole rocks hang in the air over standing ones that have
   lost their tops.
2. **The light.** Black-violet glass with teal light in the cracks, a teal sky
   with a warm line at the horizon. By night the ground and crystals are the lamps.
3. **The Surge** (the danger). A ring round each crystal field: calm for 9 s,
   then the ring rises and hums for 4 s, then one soft pulse. Whoever is still
   inside is hurt and pushed out. Never on a road, never near a landing spot.
4. **The Heart** (the reason). One giant crystal per zone, with an anchor and
   pods at its foot, inside a Surge of its own.

### The Heart: with and without it

| | Take it | Leave it |
|---|---|---|
| Anchor | one corrupted anchor **more** than the Route Planner shows | the trip's normal anchors, as before |
| Loot | 2 supply pods (Deep loot) for certain | pods only by chance in crystal fields |
| Cost | a walk or drive off the road, more robots, and once the anchor is taken its Surge comes every 6 s instead of 12 | nothing |

No junction needs it: the gateway never costs more than the normal anchors.

## How it works

- **Making a zone:** `ZoneLayout` (layouts.lua) calls `PlaceDeep` last, round
  everything else. It returns groups `{ kind, x, y, yaw, seed, surge }`. Packed
  (`PackDeep`) they are under 1 KB of the world's data; the whole is about 19 KB.
- **The rocks:** `DeepPieces` builds a group's pieces from its seed, so every
  player gets the same. `GetAssetsForCell` (terrain.lua) adds them. A standing
  rock on a slope is made longer downwards; a hanging one is kept over the
  highest ground under it.
- **Kinds:** `gate` (over a straight road), `stair` (a mesa with rocks climbing
  away), `family` (three standing rocks), `field` (crystals, a Surge), `lone`
  (hanging only), `heart`.
- **The ground:** `GetMaterialAt` keeps the road and turns the rest to glass;
  `DeepVeins` says where it glows. `ZoneWorldDeep` has its own ground textures
  (`Terrain/make_ground.py`). Surge circles are level.
- **Keeping clear:** nothing solid within `DEEP_ROAD_CLEAR` of a road's middle.
  Nothing hangs over a landing spot, junction, anchor or building, because those
  look for the ground from above. Gateways avoid the groups' cells.
- **The Surge** (ZoneSurge.lua): when each one charges follows from the game's
  tick, so nothing is sent while it runs. In a seat it does 8 damage, on foot 25.
- **The sky:** `Render/zone_deep.rendersettings`, `pacific_colors` with its own
  colours for the sky's top, middle and bottom (survival_patches.lua).
- **Numbers:** `DEEP_*` and `SURGE_*` in layouts.lua; hills, storm limit and
  leaf colours in the Deep Zone's `ZONE_TIERS` entry.

## Checked without the game

The mod's real layout and terrain scripts, run on over 100 random zones with
the game's own tile data: every zone has its Heart, and nothing solid stood on a
road, landing spot, junction or anchor. Now and then a small rock on a steep
bump sits deeper than it should. A road's usual slope at junction 9 went from
20 to 8 degrees.

**Still to see in game:** how strong the glow is, how far off the rocks are
drawn, the crystals' material, frame time with the most rocks in view, the
Surge's look and sound in fog and storm, two players, and timed drives (starter
truck and a low heavy one) for `stormMaxSpeed`.

## Choices, and what else was possible

| Choice | Instead of | Why |
|---|---|---|
| Hanging rocks | canyon walls; a giant wreck | walls hide the view and trap cars; the game already has the wreck |
| Black-violet glass | snow and ice; red lava | ice reads as winter; red is the storm's colour and would hide it |
| Crystals that charge | meteors; geysers | meteors look like the missiles; a geyser can't be read at night |
| One Heart per zone | many small finds | one far goal gives the trip a shape |
| Limit the wall's speed | nearer gateways | keeps the long drive, which is the fun part |
| Lower, wider hills | the tall ones | a truck can leave the road and still get back |
| Rocks from the clump rock set, for standing and hanging | canyon rocks for the standing ones | those looked like smooth stacked pots next to the others |
| The Heart gives an extra anchor | making it one of the trip's own | skipping it must stay a fair choice |

## What was wrong before

**Look**
- It has no look of its own. The Mid Zone has pink ground, its own plants and
  leaf colours; the Deep Zone has none of those (`worldClass`, `foliage` and
  `paint` are not set). It is Survival's burnt forest on tall hills. (look)
- No landmark or skyline: any two places in it look alike. (look)
- The sky and light are the same as in the Outer Zone.
- Burnt forest has only three road tiles. Bends without one use an open-ground
  road, so green meadow edges can show up in the ash. (look)

**Play**
- Hills reach up to about +-80 m in junction 7 and +-113 m in junction 9 (the
  sum of all three noise layers; most are lower), on a 170 m scale. Off the
  road that is climbing, not driving. (look)
- Its only danger of its own is steep ground. Oil is a pool you steer round.
- The robots are the Mid Zone's idea in other colours, scattered evenly, so
  there is no place that is more or less dangerous.
- Same buildings and loot spots as elsewhere. Corrupted anchors are the only
  reason to come, and they stand on open ground like all others.
- Same music number (8) as the Mid Zone.

**The escape can be impossible**
The storm wall's speed is its distance divided by a fixed time
(`STORM_GATEWAY_TIME_BY_DEPTH`, 100 s from junction 4 on), then made faster by
the junction's storm level (up to x1.6) and Rapid Collapse (x1.25). So a far
gateway gives no more time than a near one:

| Junction 4 and up | time | straight-line speed needed |
|---|---|---|
| gateway 650 m, calmest storm | 100 s | 6.5 m/s |
| gateway 1100 m, calmest storm | 100 s | 11 m/s |
| gateway 1100 m, storm level 4 | 62 s | 18 m/s |
| gateway 1100 m, level 4 + Rapid Collapse | 50 s | 22 m/s |

Roads bend, so the real speed needed is higher still.

The case met in play (C3, gateway 1046 m, 56 s) was junction **number 3**. It
uses the same sum, but a fix kept to the Deep Zone won't reach it if that
junction lies in the Outer Zone.
