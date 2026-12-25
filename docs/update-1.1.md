# Scrap Mechanic 1.1: what it offers us

Released 16 December 2026. From the official notes and the installed scripts. Best
first; nothing below "in use" is built.

**In use**

- `sm.game.getActiveModUuids()`: finds part mods with recipes ([modded-recipes.md](modded-recipes.md)).
- Backpack upgrades (+10 slots, twice): in the hideout's trades.

| # | New | For us | Work | Risk |
|---|---|---|---|---|
| 1 | Haybots steal cars with an empty driver seat, and press its switches | Our zones have Haybots. They only do it with a player within 30 m, so not to a car left far away, but likely while you carry anchors. Fun or infuriating: play it, then maybe add a setting | Test: small | Medium |
| 2 | Mods can have their own FMOD sound banks | Your own radio music; later storm and gateway sounds | Medium; needs FMOD Studio and the songs | Medium |
| 3 | Safer saves, network catch-up, bot pathfinding freeze fixed | Free. Our zones are heavy, so good for co-op. The 64KB world data limit still stands: nothing says it changed | None | Low |
| 4 | Physics "Smart (Fast)" and "Advanced (Fast)" | A player setting. Worth trying with big cars; check portals and suspension with it | Test: small | Low |
| 5 | Projectile and compromise colours | Coloured hazards per junction condition | Small | Low |
| 6 | `character:getHeading()` / `getPitch()`, `sm.quat.fromAxes()`, `validateLocalPosition()` for parts | Tidier code for markers and placing things | Small | Low |
| 7 | `sm.event.sendToClientScriptableObject()` | Simpler menu and quest text updates | Small | Low |
| 8 | `sm.world.getWorlds()` works right after `createWorld()` | Little: the world's *script* still isn't ready, so keep waiting for it | - | Low |
| 9 | Foliage fades under builds; Sticky Wheels paint; Digital Signs take logic | Nice in the garage, comes by itself | None | None |
| 10 | Voxel ground in the Tile Editor | Diggable zones would give the Plasma Drill a job | Large | High |
| 11 | `server_onSave` | Nothing of ours changes every tick and gets lost, so no need | - | - |

**Could it break us?** `server_onUnload` for saving is deprecated: we don't use it.
`body:makeCreationDynamic()` is server only now: not used. `joint:createPart()`
changed: not used. Nothing else in the notes touches our scripts.
