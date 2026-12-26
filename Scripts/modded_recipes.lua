-- Recipes from the part mods a save uses, craftable from the start.
--
-- Same files as the Workshop custom game "Modded Craftbot Recipes" (by
-- Questionable Mark and Dart Frog, 2816900681, MIT), so a mod made for that one works
-- here unchanged. Written with its source as the reference: see CREDITS.md.
--   CraftingRecipes/craftbot.json    the Craftbot
--   CraftingRecipes/workbench.json   its crashed ship's Craftbot; we have none, so also the Craftbot
--   CraftingRecipes/hideout.json     the hideout: paid in crates = one of the farmers' trades,
--                                    paid in anything else = the Craftbot
-- That one looks mods up in a list on the Workshop; we ask the game which are
-- active (sm.game.getActiveModUuids, 1.1). Off switch: MODDED_RECIPES (layouts.lua).
--
-- They're kept apart from Survival's recipe sets (g_craftingRecipeSets), so they
-- never become random schematics, the schematic extractor doesn't list them, and
-- nothing about them is saved. With no such mod active nothing here does anything.
-- See docs/modded-recipes.md.

-- Mods that keep the file somewhere else (Wings Mod; from Modded Craftbot Recipes)
local MODDED_CRAFTBOT_PATHS = {
	["df10d497-a28e-4413-a707-5a07813aec37"] = "/Survival/CraftingRecipes/craftbot.json",
}
local PACIFIC_SCRAP_UUID = "3c9f5e62-8d1a-4b7e-9a35-6f2d0c4e8b71"

-- "xxxxxxxx-xxxx-..." in lower case, or nil if it isn't a uuid (sm.uuid.new
-- stops the script on those)
local function CleanUuid( value )
	if type( value ) ~= "string" then return nil end
	local id = value:lower()
	return id:match( "^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$" )
end

local function IsAmount( value )
	return type( value ) == "number" and value >= 1 and value == math.floor( value )
end

local function ItemExists( id )
	local uuid = sm.uuid.new( id )
	return sm.shape.uuidExists( uuid ) or sm.tool.uuidExists( uuid )
end

-- Is this written like a recipe? (its items may still not exist)
local function IsRecipe( recipe )
	if type( recipe ) ~= "table" or not CleanUuid( recipe.itemId ) or not IsAmount( recipe.quantity ) then return false end
	if type( recipe.craftTime ) ~= "number" or recipe.craftTime < 0 or type( recipe.ingredientList ) ~= "table" then return false end
	for _, ingredient in ipairs( recipe.ingredientList ) do
		if type( ingredient ) ~= "table" or not CleanUuid( ingredient.itemId ) or not IsAmount( ingredient.quantity ) then return false end
	end
	if recipe.extras ~= nil and type( recipe.extras ) ~= "table" then return false end
	for _, extra in ipairs( recipe.extras or {} ) do
		if type( extra ) ~= "table" or not CleanUuid( extra.itemId ) or not IsAmount( extra.quantity ) then return false end
	end
	return true
end

-- A mod's file as a list of recipes, or nil: not there, not readable, or with
-- something broken in it. (The menu reads the file by itself, so a file with a
-- broken recipe is left out whole rather than handed to it.)
local function OpenRecipeFile( path )
	local found, exists = pcall( sm.json.fileExists, path )
	if not found or not exists then return nil end
	local opened, list = pcall( sm.json.open, path )
	if not opened or type( list ) ~= "table" then
		sm.log.warning( "[PacificScrap] Modded recipes: can't read", path )
		return nil
	end
	for i, recipe in ipairs( list ) do
		if not IsRecipe( recipe ) then
			sm.log.warning( "[PacificScrap] Modded recipes: recipe", i, "is broken, leaving out", path )
			return nil
		end
	end
	return list
end

-- The active mods, always in the same order (ours left out)
local function ActiveMods()
	local mods = {}
	if not sm.game.getActiveModUuids then return mods end -- (before 1.1)
	local ok, uuids = pcall( sm.game.getActiveModUuids )
	for _, uuid in ipairs( ok and type( uuids ) == "table" and uuids or {} ) do
		local id = CleanUuid( tostring( uuid ) )
		if id and id ~= PACIFIC_SCRAP_UUID then mods[#mods + 1] = id end
	end
	table.sort( mods )
	return mods
end

-- Items a mod can't give a recipe for: the ones we already have a recipe for,
-- and the Fabricator's (or a mod could get round its upgrades). The second list
-- is only the Fabricator's: those can't be traded for at the hideout either.
local function TakenItems()
	local taken, inTree = {}, {}
	for _, set in pairs( g_craftingRecipeSets or {} ) do
		for id in pairs( set.recipes ) do taken[tostring( id ):lower()] = true end
	end
	for _, upgrade in ipairs( UPGRADES or {} ) do
		inTree[upgrade.item] = true
		for _, extra in ipairs( upgrade.extras or {} ) do inTree[extra] = true end
	end
	for id in pairs( inTree ) do taken[id] = true end
	return taken, inTree
end

-- What a recipe costs in crates, or nil if it wants none. The second value:
-- does it want anything else too? (nothing here can be paid with both: crates
-- don't go in an inventory)
local function CrateCost( recipe )
	local isCrate, cost, mixed = {}, {}, false
	for _, crate in ipairs( HIDEOUT_CRATES ) do isCrate[crate.uuid] = true end
	for _, ingredient in ipairs( recipe.ingredientList ) do
		local id = CleanUuid( ingredient.itemId )
		if isCrate[id] then
			cost[id] = ( cost[id] or 0 ) + ingredient.quantity
		else
			mixed = true
		end
	end
	return next( cost ) and cost or nil, mixed
end

-- Fills g_moddedRecipes (called by Game.loadCraftingRecipes, on the host and
-- on every client):
--   recipes  { [item id] = recipe }
--   files    { { path, show = { [item id] = true } } }: what each file adds to the menu
--   trades   like HIDEOUT_TRADES
function LoadModdedRecipes()
	local modded = { recipes = {}, files = {}, trades = {}, count = 0 }
	g_moddedRecipes = modded
	if not MODDED_RECIPES then return end
	local taken, inTree = TakenItems()
	for _, mod in ipairs( ActiveMods() ) do
		local folder = "$CONTENT_" .. mod
		local skipped, before = 0, modded.count
		for _, file in ipairs( { MODDED_CRAFTBOT_PATHS[mod] or "/CraftingRecipes/craftbot.json", "/CraftingRecipes/workbench.json", "/CraftingRecipes/hideout.json" } ) do
			local path = folder .. file
			local show = {}
			for _, recipe in ipairs( OpenRecipeFile( path ) or {} ) do
				local id = CleanUuid( recipe.itemId )
				local usable = ItemExists( id )
				for _, ingredient in ipairs( recipe.ingredientList ) do usable = usable and ItemExists( CleanUuid( ingredient.itemId ) ) end
				for _, extra in ipairs( recipe.extras or {} ) do usable = usable and ItemExists( CleanUuid( extra.itemId ) ) and not inTree[CleanUuid( extra.itemId )] end
				local cost, mixed = CrateCost( recipe )
				usable = usable and not ( cost and mixed )
				local isTrade = cost and file == "/CraftingRecipes/hideout.json" and not inTree[id] and sm.shape.uuidExists( sm.uuid.new( id ) )
				-- (the same item twice in one file: the last, as Survival's own loader does)
				local again = show[id] and not cost
				if again then sm.log.warning( "[PacificScrap] Modded recipes: two recipes for", id, "in", path ) end
				-- (crates can only be paid at the hideout)
				if not usable or ( cost and not isTrade ) or ( taken[id] and not isTrade and not again ) then
					skipped = skipped + 1
				elseif isTrade then
					table.insert( modded.trades, { item = id, quantity = recipe.quantity, cost = cost, extras = recipe.extras } )
					modded.count = modded.count + 1
				else
					-- (in the form LoadCraftingRecipes gives the crafters)
					recipe.itemId = id
					recipe.craftTime = math.ceil( recipe.craftTime )
					for _, ingredient in ipairs( recipe.ingredientList ) do ingredient.itemId = sm.uuid.new( CleanUuid( ingredient.itemId ) ) end
					modded.recipes[id] = recipe
					show[id] = true
					taken[id] = true -- (two mods with a recipe for one item: the first)
					if not again then modded.count = modded.count + 1 end
				end
			end
			if next( show ) then table.insert( modded.files, { path = path, show = show } ) end
		end
		if modded.count > before or skipped > 0 then
			sm.log.info( "[PacificScrap] Modded recipes:", modded.count - before, "from", mod, "-", skipped, "left out" )
		end
	end
end

-- The hideout's trades: ours, then the mods'
function HideoutTrades()
	if not g_moddedRecipes or #g_moddedRecipes.trades == 0 then return HIDEOUT_TRADES end
	if not g_moddedRecipes.allTrades then
		local all = {}
		for _, trade in ipairs( HIDEOUT_TRADES ) do all[#all + 1] = trade end
		for _, trade in ipairs( g_moddedRecipes.trades ) do all[#all + 1] = trade end
		g_moddedRecipes.allTrades = all
	end
	return g_moddedRecipes.allTrades
end

function IsModdedRecipe( itemId )
	return g_moddedRecipes ~= nil and g_moddedRecipes.recipes[itemId] ~= nil
end


-- The Craftbot (Survival's Crafter.lua) ----------------------------------------------

local function IsCraftbot( self )
	local uuid = self.shape:getShapeUuid()
	return uuid == ITEMS.obj_craftbot_craftbot1 or uuid == ITEMS.obj_craftbot_craftbot2 or uuid == ITEMS.obj_craftbot_craftbot3
		or uuid == ITEMS.obj_craftbot_craftbot4 or uuid == ITEMS.obj_craftbot_craftbot5
end

-- The recipe menu: Survival's, then each mod's file. The game reads the file
-- and shows what "unlockedRecipes" lists, so only the recipes we took from it.
local function PatchedUpdateRecipeGrid( self )
	g_pacificCrafterOriginals.updateRecipeGrid( self )
	if g_moddedRecipes and IsCraftbot( self ) then
		for _, file in ipairs( g_moddedRecipes.files ) do
			self.cl.guiInterface:addGridItemsFromFile( "RecipeGrid", file.path, { unlockedRecipes = file.show, speed = self.crafter.speed or 1, newRecipes = {} } )
		end
		self.cl.moddedRecipesShown = g_moddedRecipes
	end
end

-- (a Craftbot whose menu was filled before the recipes or this patch were in)
local function PatchedCrafterInteract( self, character, state )
	if state == true and g_moddedRecipes and #g_moddedRecipes.files > 0 and self.cl.guiInterface
		and self.cl.moddedRecipesShown ~= g_moddedRecipes and IsCraftbot( self ) then
		self:cl_updateRecipeGrid()
	end
	return g_pacificCrafterOriginals.interact( self, character, state )
end

local function PatchedGetRecipeByUuid( self, stringUuid )
	local recipe = g_pacificCrafterOriginals.getRecipeByUuid( self, stringUuid )
	if recipe == nil and g_moddedRecipes and type( stringUuid ) == "string" and IsCraftbot( self ) then
		recipe = g_moddedRecipes.recipes[stringUuid:lower()]
	end
	return recipe
end

-- A craft still waiting when its mod was taken off the save: its item is gone,
-- so take it out of the queue (what went into it is lost)
local function CraftExists( recipe )
	local id = CleanUuid( recipe.itemId )
	if id and not ItemExists( id ) then return false end
	for _, extra in ipairs( recipe.extras or {} ) do
		if CleanUuid( extra.itemId ) and not ItemExists( CleanUuid( extra.itemId ) ) then return false end
	end
	return true
end

local function PatchedCrafterServerOnCreate( self )
	g_pacificCrafterOriginals.serverOnCreate( self )
	local queue = self.sv and self.sv.craftArray or {}
	for i = #queue, 1, -1 do
		local craft = queue[i]
		if craft and craft.recipe and not CraftExists( craft.recipe ) then
			sm.log.warning( "[PacificScrap] Dropped a craft whose item is gone:", craft.recipe.itemId )
			if craft.loop then pcall( sm.pipeGraph.removeAutomatedTask, self.shape, sm.uuid.new( craft.recipe.itemId ) ) end
			table.remove( queue, i )
			self:sv_markStorageDirty()
			self:sv_markClientDataDirty()
		elseif craft and craft.recipe and craft.loop then
			-- (an ingredient is gone: what's paid for still gets made, but no more after it)
			for _, ingredient in ipairs( craft.recipe.ingredientList or {} ) do
				local id = CleanUuid( tostring( ingredient.itemId ) )
				if craft.loop and id and not ItemExists( id ) then
					pcall( sm.pipeGraph.removeAutomatedTask, self.shape, sm.uuid.new( craft.recipe.itemId ) )
					craft.loop = false
					if ( craft.count or 1 ) < 1 then table.remove( queue, i ) end
					self:sv_markStorageDirty()
					self:sv_markClientDataDirty()
				end
			end
		end
	end
end

-- Called with the other patches (ApplySurvivalPatches), again and again in case
-- the game loads Crafter.lua, and so makes its classes, after us
function ApplyModdedRecipePatches()
	if Crafter and Crafter.cl_updateRecipeGrid ~= PatchedUpdateRecipeGrid then
		-- (keep the originals unless what's there is our own earlier patch)
		if Crafter.cl_updateRecipeGrid ~= g_pacificPatchedUpdateRecipeGrid then
			g_pacificCrafterOriginals = { updateRecipeGrid = Crafter.cl_updateRecipeGrid, getRecipeByUuid = Crafter.getRecipeByUuid,
				interact = Crafter.client_onInteract, serverOnCreate = Crafter.server_onCreate }
		end
		for _, class in ipairs( { Crafter, Craftbot } ) do
			class.cl_updateRecipeGrid = PatchedUpdateRecipeGrid
			class.getRecipeByUuid = PatchedGetRecipeByUuid
			class.client_onInteract = PatchedCrafterInteract
			class.server_onCreate = PatchedCrafterServerOnCreate
		end
		g_pacificPatchedUpdateRecipeGrid = PatchedUpdateRecipeGrid
	end
	-- Always unlocked: the two questions the Craftbot asks before crafting
	if RecipeManager and RecipeManager.Cl_IsUnlocked ~= g_pacificModdedClIsUnlocked then
		local originalCl, originalSv = RecipeManager.Cl_IsUnlocked, RecipeManager.Sv_IsUnlocked
		g_pacificModdedClIsUnlocked = function( itemId )
			return IsModdedRecipe( itemId ) or originalCl( itemId )
		end
		RecipeManager.Cl_IsUnlocked = g_pacificModdedClIsUnlocked
		RecipeManager.Sv_IsUnlocked = function( itemId )
			return IsModdedRecipe( itemId ) or originalSv( itemId )
		end
	end
end
