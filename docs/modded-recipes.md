# Recipes from other mods

Part mods that come with recipes work here from the start: add the mod to the save,
and its parts are at the bottom of the Craftbot's list. Nothing to unlock, no
setting in the game. With no such mod active nothing changes. **Not tested in the
running game yet**; checked against Survival's own scripts with made-up mods and the
Portal Gun's real file.

Off switch: `MODDED_RECIPES = false` in `Scripts/layouts.lua`. Nothing about modded
recipes is saved, except crafts waiting in a Craftbot.

## The files

The same as the Workshop custom game
[Modded Craftbot Recipes](https://github.com/QuestionableM/Modded-Craftbot-Recipes)
(Questionable Mark and Dart Frog, MIT licence). We use its file format and its entry for the
Wings Mod, and wrote our loader with its source as the reference ([credits](../CREDITS.md)).
In the part mod's folder:

| File | There | Here |
|---|---|---|
| `CraftingRecipes/craftbot.json` | The Craftbot | The Craftbot (every level) |
| `CraftingRecipes/workbench.json` | The crashed ship's Craftbot | The Craftbot: we have no crashed ship |
| `CraftingRecipes/hideout.json` | The hideout trader | Paid in crates or caged farmers: one more of the farmers' trades. Paid in other things: the Craftbot |

Each is a list of `{ itemId, quantity, craftTime, ingredientList = [ { itemId, quantity } ] }`.
The Wings Mod's file is somewhere else; both games know where.

The difference is how mods are found. That game looks them up in a Workshop list
(ModDatabase), which has to be installed and doesn't know new or unpublished mods. We ask
the game itself: `sm.game.getActiveModUuids()`, new in 1.1.

## What's left out (the log says so, lines with `Modded recipes:`)

- A file that can't be read, or with a broken recipe in it: the whole file.
- A recipe with an item that doesn't exist (its mod isn't active).
- A recipe for something we already have a recipe for, or that's in the Fabricator's
  tree: a mod can't get round an upgrade. Crate trades may give ordinary items.
- Two mods with a recipe for the same item: the first counts (they're sorted by id,
  so it's the same for everyone). Twice in one file: the last counts, but the menu
  shows both.
- Recipes wanting crates together with other things.

## How it works (`Scripts/modded_recipes.lua`)

`Game.loadCraftingRecipes` runs on the host and on each joining client; both call
`LoadModdedRecipes`, so clients fill their own menus. The recipes stay out of Survival's
`g_craftingRecipeSets`, so they're never random schematics. Four `Crafter` functions are
wrapped (menu, recipe lookup, opening it, loading it) plus `RecipeManager`'s two "is it
unlocked" questions. Crafting is asked for by item id and checked by the host, so a
player with other mods can't craft what the host doesn't have.

A mod taken off a save: its recipes go. A craft of its item still waiting in a Craftbot is
dropped, and what went into it is lost.

## The schematic extractor

It lists what you carry that you *can't craft yet*, so parts that are craftable from the
start never show there. Choices, if they should:

1. Leave it (now).
2. Show them with an "already craftable" note: needs our own copy of its menu.
3. A setting that locks them until researched: goes against "there by default".

## Check in the game

1. A save with Portal Gun: its four recipes at the end of the Craftbot's list, and one crafts.
2. The same as a second player, not the host.
3. Take the mod off and load the save again.
