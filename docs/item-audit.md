# What Survival has that Pacific Scrap doesn't

Checked by `python Tools/audit_items.py` (about 5 seconds; run it again after a game
update, or after changing loot, trades, the Fabricator tree or tiles). It follows
every chain to its end: ingredients, station, schematic, upgrade kits, ammo. The
full table is `item-audit.csv`. It says whether a thing is *possible* to get, not how
often. What it can't read from the game's data (what a bot drops, what a script hands
out) is written by hand in the script under BY HAND.

Of the 802 items base Survival gives, 645 can be had here; 87 more are left out on
purpose and 70 are missing.

## Fixed: things you could unlock but not use

| Blocked | Because | How you get it now |
|---|---|---|
| Turret Seat above level 1, Plasma Drill above level 1, Sawbot upgrades | Multi Component Kits came only from the mining hub's trader and a hideout reward | Hideout trade: 1 broccoli crate for 2 kits (every turret seat level: 22 kits) |
| Spudling Gun | Its recipe wants 10 Cable Rolls, which only Cablebots drop, and we have none | Hideout trade: 1 blueberry crate for 5 rolls |
| Fire Launcher | Its ammo, the Hot Potato, was a locked recipe nothing unlocked | Unlocked with the launcher (also in saves that already bought it) |
| Hot Potatoes and both explosive canisters, again | They need chili, whose seeds Survival's loot holds back until a quest we don't have | Mid Zone seedbots carry chili seeds now |
| The wedges the Fabricator unlocks with their blocks (14) | Only the Sawbot makes them, and it's built at the mining hub | Hideout trade: 3 broccoli and 2 blueberry crates for a Sawbot |

## Missing, and you'd expect them (not built)

- **Building blocks** nothing unlocks: brick, tile, plaster, carpet, fancy carpet,
  insulation, restroom, painted wall, both spaceship blocks, both nets, aluminum,
  concrete slab, cracked concrete; and the wedges made from them.
- **Furniture and farming**: Growbed, Beehive, Fancy Bed, Potato Ammo Container.
- **Respawn Bed**: beds don't set your spawn here, so it would need a job first.
- **Weapons**: Clay Gun (its clay needs mud), Mountable Glow Gun (cable rolls: now possible).
- **Fun**: Fireworks, the Blip Totebot head and statue, the five concrete and five scrap structure pieces.
- **Quartz**: one Circuit Board recipe uses it; circuit boards have other sources, so nothing is stuck.

## Left out on purpose

- Mining: the Prospectorbot, Crushbot, Ore Collector, ore casings, nuggets, minerals and
  jewels. Our zones have no diggable ground and there is no mining hub.
- Dekotora decorations: bought with the mining hub's own money.
- Clothes sold by traders (the Dressbot's boxes work).
- Survival's own world and quest props.

## Unlockable, but of little use

The **Plasma Drill** digs voxel ground, which our zones don't have. It still cuts weak
parts and hurts bots, so it's a costly saw. Worth a purpose or a removal, not both.

## Whole systems Survival has and we don't

The underground and mining hub, warehouses, grow labs, crop raids, Cablebots, its money
and the hideout trader's own progression. Raids are off on purpose.
