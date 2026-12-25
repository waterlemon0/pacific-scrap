#!/usr/bin/env python3
"""Which of Survival's items can a player get in Pacific Scrap, and how?

	python Tools/audit_items.py [game folder]

Reads the installed game's Survival data and this mod's own (nothing is changed
but the two tables it writes: docs/item-audit.csv, everything; and the summary
it prints). Run it again after a game update or after changing loot, trades,
the Fabricator tree or the tiles.

How it works: a list of ways to get things ("rules": needs these items, gives
that one) is made twice, once for base Survival and once for Pacific Scrap.
Starting from nothing, every rule whose needs are met gives its item, again and
again until nothing new turns up. So an item only counts if everything down its
chain does too: ingredients, the station that makes it, the schematic's unlock,
the kit an upgrade costs. "Missing" = base Survival has it, we don't.

What a script can't read from data is written down by hand under BY HAND below,
each with the Survival script it comes from: check those after an update.
Numbers (how rare, how many) aren't judged, only possible or not.
"""
import collections, csv, glob, json, os, re, sys

MOD = os.path.dirname( os.path.dirname( os.path.abspath( __file__ ) ) ).replace( "\\", "/" ) + "/"
GAME = ( sys.argv[1] if len( sys.argv ) > 1 else "D:/steam/steamapps/common/Scrap Mechanic" ).rstrip( "/\\" ) + "/"
SURVIVAL = GAME + "Survival/"
SCRIPTS = SURVIVAL + "Scripts/game/"
if hasattr( sys.stdout, "reconfigure" ): sys.stdout.reconfigure( encoding = "utf-8" )

def text( path ):
	with open( path, encoding = "utf-8-sig", errors = "replace" ) as f: return f.read()

def load( path ):
	"""The game's JSON: with // comments and trailing commas"""
	s = re.sub( r'("(?:\\.|[^"\\])*")|//[^\n]*|/\*.*?\*/', lambda m: m.group( 1 ) or "", text( path ), flags = re.S )
	return json.loads( re.sub( r",(\s*[\]}])", r"\1", s ) )

def uncomment( lua ):
	return re.sub( r"--[^\n]*", "", re.sub( r"--\[\[.*?\]\]", "", lua, flags = re.S ) )

def resolve( path ):
	return path.replace( "$SURVIVAL_DATA/", SURVIVAL ).replace( "$GAME_DATA/", GAME + "Data/" ).replace( "$CONTENT_DATA/", MOD )

# --- Items -----------------------------------------------------------------------

NAME, UUID = {}, {}          # uuid -> obj_name, obj_name -> uuid
for m in re.finditer( r'(\w+)\s*=\s*sm\.uuid\.new\(\s*"([0-9a-f-]{36})"', text( SCRIPTS + "survival_items.lua" ) ):
	NAME.setdefault( m.group( 2 ), m.group( 1 ) )
	UUID[m.group( 1 )] = m.group( 2 )

PART = {}                    # uuid -> its shape set entry
KIND = {}                    # uuid -> block / wedge / part / tool / outfit
SET = {}
def readShapeSets( folder ):
	for path in sorted( glob.glob( folder + "Objects/Database/ShapeSets/*.shapeset" ) ):
		for key, entries in load( path ).items():
			for part in entries if isinstance( entries, list ) else []:
				uuid = part.get( "uuid", "" ).lower()
				PART[uuid] = part
				KIND[uuid] = { "blockList": "block", "wedgeList": "wedge" }.get( key, "part" )
				SET[uuid] = os.path.basename( path )[:-9]
				if part.get( "name" ): NAME.setdefault( uuid, part["name"] )
readShapeSets( GAME + "Data/" )
readShapeSets( SURVIVAL )
base = set( PART )
readShapeSets( MOD )
OURS = { u for u in PART if u not in base }
for path in glob.glob( SURVIVAL + "Tools/ToolSets/*.json" ) + glob.glob( GAME + "Data/Tools/ToolSets/core.json" ):
	for tool in load( path ).get( "toolList", [] ):
		KIND.setdefault( tool["uuid"], "tool" )

TITLE = {}
for path in [ GAME + "Data/Gui/Language/English/InventoryItemDescriptions.json", GAME + "Data/Gui/Language/English/inventoryDescriptions.json",
		SURVIVAL + "Gui/Language/English/inventoryDescriptions.json", MOD + "Gui/Language/English/inventoryDescriptions.json" ]:
	if os.path.exists( path ):
		for uuid, entry in load( path ).items():
			if entry.get( "title" ): TITLE[uuid.lower()] = entry["title"]

def named( uuid ): return NAME.get( uuid, uuid )
def titled( uuid ): return TITLE.get( uuid ) or named( uuid )
def item( name ):
	if name not in UUID: raise SystemExit( "survival_items.lua has no " + name + " any more: fix the BY HAND part" )
	return UUID[name]

# --- Recipes, loot, tiles ----------------------------------------------------------

def recipes( path ):
	"""[ ( item, [ingredients], recipe ) ]"""
	data = load( path )
	return [ ( r["itemId"], [ i["itemId"] for i in r.get( "ingredientList", [] ) ], r ) for r in ( data.values() if isinstance( data, dict ) else data ) ]

LOOT = {}                    # LOOT_TABLES / LOOT_SOURCES name -> ( items, tables )
for path in glob.glob( SCRIPTS + "loot/**/*.lua", recursive = True ):
	for block in re.split( r"(?=^\s*LOOT_(?:TABLES|SOURCES)[.\[])", uncomment( text( path ) ), flags = re.M ):
		head = re.match( r'\s*LOOT_(?:TABLES|SOURCES)(?:\.|\[\s*")(\w+)', block )
		if head:
			items = { UUID[n] for n in re.findall( r"uuid\s*=\s*(?:ITEMS\.)?(\w+)", block ) if n in UUID }
			LOOT[head.group( 1 )] = ( items, set( re.findall( r'table\s*=\s*"(\w+)"', block ) ) )

# Seeds Survival's loot holds back until a seed tier (grow labs) or a quest: we
# have neither, so here only seedbots (their type is set by us) give them
HELD_BACK = { UUID[n] for n in re.findall( r"ITEMS\.(\w+)", text( SCRIPTS + "loot/conditions/lootconditions_seeds.lua" ) ) }

def loot( name, seen = None ):
	seen = seen if seen is not None else set()
	if name in seen or name not in LOOT: return set()
	seen.add( name )
	items = set( LOOT[name][0] )
	for table in LOOT[name][1]: items |= loot( table, seen )
	return items

SCANNED = {}
def scan( path ):
	"""What a tile / prefab / blueprint holds: node tags, harvestables, parts"""
	path = resolve( path )
	if path in SCANNED: return SCANNED[path]
	out = SCANNED[path] = { "nodes": collections.Counter(), "plants": collections.Counter(), "parts": collections.Counter() }
	source = path + "son" if path.endswith( ( ".tile", ".prefab" ) ) else path
	if not os.path.exists( source ):
		print( "  (can't look inside", source, ")" )
		return out
	def parts( node ):
		if isinstance( node, dict ):
			if "shapeId" in node: out["parts"][node["shapeId"].lower()] += 1
			for value in node.values(): parts( value )
		elif isinstance( node, list ):
			for value in node: parts( value )
	def add( other ):
		for key in out: out[key] += other[key]
	data = load( source )
	if source.endswith( ".blueprint" ):
		parts( data )
		return out
	entities = data.get( "entities", data )
	for node in entities.get( "nodes" ) or []: out["nodes"].update( node.get( "tags", [] ) )
	for plant in entities.get( "harvestables" ) or []: out["plants"][plant["uuid"]] += 1
	for blueprint in entities.get( "blueprints" ) or []:
		add( scan( blueprint["resource"] ) ) if isinstance( blueprint.get( "resource" ), str ) else parts( blueprint.get( "resource" ) )
	for prefab in entities.get( "prefabs" ) or []: add( scan( prefab["path"] ) )
	return out

def ourTiles():
	"""Every tile layouts.lua can put in a world"""
	lua, found, folder = uncomment( text( MOD + "Scripts/layouts.lua" ) ), set(), SURVIVAL + "Terrain/Tiles/"
	for pattern, count in re.findall( r'Variants\(\s*"([^"]+)",\s*(\d+)', lua ) + re.findall( r'Road\(\s*"\d+",\s*"\d+",\s*"([^"]+)",\s*(\d+)', lua ):
		found |= { folder + pattern % i for i in range( 1, int( count ) + 1 ) }
	for where, name, counts in re.findall( r'EdgeTiles\(\s*"([^"]+)",\s*"([^"]+)",\s*\{([^}]*)\}', lua ):
		for key, count in re.findall( r'\["(\d+)"\]\s*=\s*(\d+)', counts ):
			found |= { folder + "%s/%s(%s)_%02d.tile" % ( where, name, key, i ) for i in range( 1, int( count ) + 1 ) }
	found |= { folder + p for p in re.findall( r'TILES \.\. "([^"]+\.tile)"', lua ) }
	return found | { MOD + p for p in re.findall( r'"\$CONTENT_DATA/([^"]+\.tile)"', lua ) }

PLANT = {}                   # harvestable uuid -> its set entry
for path in glob.glob( SURVIVAL + "Harvestables/Database/HarvestableSets/*.harvestableset" ):
	for plant in load( path )["harvestableList"]: PLANT[plant["uuid"]] = plant

# --- BY HAND: what the scripts do -----------------------------------------------------

# A node's bot (survival_spawns.lua) -> its loot (its unit script). The plain
# source, without Survival's _warehouse / _underground / _growlab versions.
BOT_LOOT = {
	"HAYBOT": [ "lootsource_haybot" ], "TOTEBOT_GREEN": [ "lootsource_totebot_green" ], "TOTEBOT_LEAF": [ "lootsource_totebot_green" ],
	"TOTEBOT_BLUE": [ "lootsource_totebot_blue" ], "TOTEBOT_RED": [ "lootsource_totebot_red" ], "TOTEBOT_YELLOW": [ "lootsource_totebot_yellow" ],
	"TAPEBOT": [ "lootsource_tapebot_schematic" ], "TAPEBOT_RED": [ "lootsource_tapebot_schematic" ], "TAPEBOT_GREEN": [ "lootsource_tapebot" ],
	"TAPEBOT_YELLOW": [ "lootsource_tapebot_yellow" ], "FARMBOT": [ "lootsource_farmbot" ], "CABLEBOT": [ "lootsource_cablebot" ],
	"WOC": [ "lootsource_woc", "lootsource_woc_milk" ], "GLOWGORP": [ "lootsource_glowbug", "lootsource_glowbug_poop" ],
	"MINERBOT": [ "lootsource_minerbot_" + t for t in ( "t1", "t2", "t3", "t4", "t5", "mixed1", "mixed2" ) ],
	"LOOTCRATE": [ "lootsource_lootcrate_common_startarea", "lootsource_lootcrate_common", "lootsource_lootcrate_epic" ],
	"EPICLOOTCRATE": [ "lootsource_lootcrate_epic" ], "LEGENDARYLOOTCRATE": [ "lootsource_lootcrate_legendary" ],
}
# The bots our zone tiers place (ZONE_TIERS enemies, by the name in its comments)
ENEMY_NODE = [ ( "tapebot_green", "TAPEBOT_GREEN" ), ( "tapebot_yellow", "TAPEBOT_YELLOW" ), ( "tapebot_red", "TAPEBOT_RED" ), ( "tapebot", "TAPEBOT" ), ( "minerbot", "MINERBOT" ) ]
# Harvestables by script class (Scripts/game/harvestable) -> items
CLASS_GIVES = {
	"BeeHive": [ "obj_resource_beewax" ], "SlimyClam": [ "obj_resource_slimyclam" ], "CottonPlant": [ "obj_resource_cotton", "obj_seed_cotton" ],
	"CornPlant": [ "obj_resource_corn" ], "OilGeyser": [ "obj_resource_crudeoil" ], "PigmentFlower": [ "obj_resource_flower", "obj_seed_pigmentflower" ],
	"BurntTree": [ "obj_resource_ember" ], "HarvestableSoil": [ "obj_consumable_soilbag" ],
}
# Trees and stones: need hitting / sawing / drilling into logs and chunks, then
# refining by hand (HarvestCore.lua) or in a refinery: Survival gives the same
TREE_GIVES = { "small": [ "obj_harvest_wood", "blk_scrapwood" ], "medium": [ "obj_harvest_wood", "blk_scrapwood" ], "large": [ "obj_harvest_wood2", "obj_harvest_wood", "blk_scrapwood" ] }
# A seed grows into its crop in soil (needs a soil bag; hvs_mature_* has both)
# Liquids in the ground: the bucket, or a pump, takes them
LIQUID_GIVES = { "WATER": ( "obj_consumable_water", "obj_tool_bucket_water" ), "CHEMICALS": ( "obj_consumable_chemical", "obj_tool_bucket_chemical" ), "OIL": ( "obj_resource_crudeoil", "obj_tool_bucket_oil" ) }
# Outside the inventory: Survival's packing stations and farmers
CRATE = { "veg": [ "carrot", "tomato", "broccoli", "redbeet" ], "fruit": [ "banana", "blueberry", "orange", "pineapple" ] }
# What makes each recipe file (Crafter.lua, Dressbot, OreCrusher.lua, Prospector.lua)
STATION = {
	"workbench": "obj_survivalobject_workbench", "portablecrafter": "obj_craftbot_portablecraftbot", "dispenser": "obj_survivalobject_dispenserbot",
	"mininghubDispenser": "obj_survivalobject_mininghub_dispenserbot", "cookbot": "obj_craftbot_cookbot", "dressbot": "obj_craftbot_dressbot", "sawtable": "obj_interactive_sawtable1",
}
# Weapons and machines are no use without these (their scripts)
NEEDS = {
	"tool_scrap_spudgun": "obj_plantables_potato", "tool_spudgun": "obj_plantables_potato", "tool_shotgun": "obj_plantables_potato", "tool_gatling": "obj_plantables_potato",
	"tool_launcher": "obj_consumable_fireammo", "tool_claygun": "obj_consumable_clay", "obj_interactive_mountablespudgun": "obj_plantables_potato",
	"obj_interactive_mountableglowgun": "obj_consumable_glowstick", "obj_interactive_watergun": "obj_consumable_water", "obj_interactive_plasmadrill_lvl1": "obj_consumable_battery",
	"obj_interactive_electricengine_01": "obj_consumable_battery", "obj_interactive_gasengine_01": "obj_consumable_gas", "obj_scrap_gasengine": "obj_consumable_gas",
	"obj_interactive_prospector": "obj_resource_residueore", "obj_interactive_mineralcrusher": "obj_resource_drillcasingt1", "obj_craftbot_dressbot": "obj_resource_cotton",
	"obj_craftbot_refinery": "obj_harvest_wood", "obj_interactive_growbed_soil": "obj_seed_tomato",
}
# Used straight from your hand or a machine (eaten, drunk, thrown, burnt, refined,
# cut open), so not dead ends though no recipe wants them
USED_DIRECTLY = r"consumable_(?!clay)|tea|milk|corn|pizza|burger|sandwich|outfitpackage|loot_schematic|^obj_harvest_|^obj_plantables_|^obj_seed_"
# Left out on purpose, or no sense here: shown apart from the real gaps
ON_PURPOSE = [
	( r"^obj_dekotora|^(blk|wdg)_dekotora", "Dekotora decorations: the mining hub trader's shop, bought with wonk stonks" ),
	( r"^obj_(survivalobject|spaceshipsurvivalobject|packingstation|hideout|quest|builder)", "Survival's own world and quest props" ),
	( r"wonkstonks|^obj_nugget|^obj_voxelmaterial|drillcasing|residueore|^obj_jewel|^obj_molten|artifact|^obj_resource_refined|^obj_treasure|castedpart", "Mining: the underground and its hub aren't in the mod" ),
	( r"^outfit_|outfitpackage", "Clothes" ),
]

# --- Unlocks ----------------------------------------------------------------------

def luaNames( lua, table ):
	body = re.search( table + r"\s*=\s*\{(.*?)\n\}", lua, re.S ).group( 1 )
	return { UUID.get( n, n ) for n in re.findall( r"(?:ITEMS\.)?\b((?:obj|blk|tool|jnt|wdg)_\w+)", uncomment( body ) ) } | set( re.findall( r"[0-9a-f]{8}-[0-9a-f-]{27}", body ) )

DEFAULT = luaNames( text( SCRIPTS + "managers/RecipeManager.lua" ), "DefaultUnlockedItems" )
CORE = { r[0] for r in recipes( SURVIVAL + "CraftingRecipes/craftbot/craftbot_core.json" ) }
tradeGroups = load( SURVIVAL + "ScriptJsonFiles/Trader/trader.tradegroup" )
hideout = recipes( SURVIVAL + "CraftingRecipes/hideout.json" )
hubTrader = recipes( SURVIVAL + "CraftingRecipes/mininghubTrader.json" )
# (LoadCraftingRecipes in util/recipes.lua: a random schematic never unlocks these)
TRADER_ONLY = { r[0] for r in hideout + hubTrader if r[2].get( "schematic" ) }
def rewards( node ):
	if isinstance( node, dict ):
		if "item" in node and "amount" in node: yield node
		for value in node.values(): yield from rewards( value )
	elif isinstance( node, list ):
		for value in node: yield from rewards( value )
GROUP_REWARDS = list( rewards( tradeGroups ) )
TRADER_ONLY |= { r["item"] for r in GROUP_REWARDS if r.get( "unlockCraftBot" ) }

tree = load( MOD + "Fabricator/upgrade_tree.json" )["upgrades"]
IN_TREE = { u["item"] for u in tree } | { e for u in tree for e in u.get( "extras" ) or [] }
# (Unlocking a block unlocks its sawtable wedge as well: RecipeManager.sv_unlockRecipe)
WEDGE_OF = { r[1][0]: r[0] for r in recipes( SURVIVAL + "CraftingRecipes/sawtable.json" ) }
IN_TREE |= { WEDGE_OF[b] for b in IN_TREE if b in WEDGE_OF }

USED_BY_DRESSBOT = set()

# --- The two worlds' rules -----------------------------------------------------------

class World:
	def __init__( self, title ):
		self.title, self.rules, self.how, self.via = title, [], collections.defaultdict( list ), {}
	def rule( self, gives, how, needs = () ):
		self.rules.append( ( gives, how, tuple( needs ) ) )
	def solve( self ):
		"""How to get each item, the easiest found way first"""
		waiting, changed = list( self.rules ), True
		while changed:
			changed, later = False, []
			for gives, how, needs in waiting:
				if all( n in self.how for n in needs ):
					if gives not in self.how: self.via[gives] = needs
					if how not in self.how[gives]: self.how[gives].append( how )
					changed = True
				else: later.append( ( gives, how, needs ) )
			waiting = later
		self.blocked = collections.defaultdict( list )
		for gives, how, needs in waiting: self.blocked[gives].append( ( how, [ n for n in needs if n not in self.how ] ) )

def common( world, unlock ):
	"""The rules both share. unlock( item ) -> [ ( how, needs ) ], None for never"""
	for path in glob.glob( SURVIVAL + "CraftingRecipes/*.json" ):
		name = os.path.basename( path )[:-5]
		if name in STATION:
			for gives, needs, _ in recipes( path ):
				if name == "dressbot" and gives in needs: continue # (repacks a box you already have)
				if name == "dressbot": USED_BY_DRESSBOT.update( needs )
				for how, more in unlock( gives, name ): world.rule( gives, how or ( "made at " + name ), needs + more + [ item( STATION[name] ) ] )
	index = load( SURVIVAL + "CraftingRecipes/craftbot/craftbot.json" )
	for name, path in index.items():
		path = MOD + "CraftingRecipes/craftbot_core.json" if name == "craftbot_core" and world.title == "mod" else resolve( path )
		for gives, needs, _ in recipes( path ):
			for how, more in unlock( gives, name ): world.rule( gives, how or "Craftbot", needs + more + [ item( "obj_craftbot_craftbot1" ) ] )
	for name in ( "refinery", "multitool" ):
		for key, recipe in load( SURVIVAL + "CraftingRecipes/%s.json" % name ).items():
			world.rule( recipe["itemId"], name, [ key ] + ( [ item( "obj_craftbot_refinery" ) ] if name == "refinery" else [] ) )
	# Upgrades in place: springs, thrusters, controllers, sensors, pistons (shape
	# sets); engines, seats, crafters, drill (their scripts' tables)
	kit, multikit = item( "obj_consumable_component" ), item( "obj_consumable_multicomponent" )
	for uuid, part in PART.items():
		for value in part.values():
			if isinstance( value, dict ) and value.get( "upgradeUuid" ): world.rule( value["upgradeUuid"], "upgrade with component kits", [ uuid, kit ] )
	for script in glob.glob( SCRIPTS + "interactables/*.lua" ):
		lua = uncomment( text( script ) )
		if "upgrade" not in lua: continue
		all_multi = "upgradeCostItem = ITEMS.obj_consumable_multicomponent" in lua or script.endswith( "PlasmaDrill.lua" )
		for block in re.split( r"(?=\[\s*tostring\(\s*ITEMS\.\w+\s*\)\s*\]\s*=\s*\{)", lua )[1:]:
			block = re.split( r"\n\t?\}", block )[0]
			own = re.match( r"\[\s*tostring\(\s*ITEMS\.(\w+)", block ).group( 1 )
			multi = all_multi or "upgradeCostMultiComponent = true" in block
			for target in re.findall( r"\bupgrade\w*\s*=\s*(?:tostring\(\s*)?ITEMS\.(\w+)", block ):
				if own in UUID and target in UUID:
					world.rule( UUID[target], "upgrade with multi component kits" if multi else "upgrade with component kits", [ UUID[own], multikit if multi else kit ] )
	# (a turret seat is placed as a base with its seat on it)
	world.rule( item( "obj_interactive_turretseat_01_sphere" ), "comes with its base", [ item( "obj_interactive_turretseat_01_base" ) ] )
	# Farming: seed + soil
	for plant in PLANT.values():
		data = ( plant.get( "script" ) or {} ).get( "data" ) or {}
		if plant["name"].startswith( "hvs_mature_" ):
			world.rule( data["harvest"], "grown from seed", [ data["seed"], item( "obj_consumable_soilbag" ) ] )
			world.rule( data["seed"], "from harvesting it", [ data["harvest"], data["seed"] ] )
	# Mining machines
	for ore, nugget in ( ( "obj_resource_drillcasingt1", "obj_nugget_t1" ), ( "obj_resource_drillcasingt3", "obj_nugget_t3" ), ( "obj_resource_drillcasingt4", "obj_nugget_t4" ), ( "obj_resource_drillcasingrich", "obj_resource_residueore" ) ):
		world.rule( item( nugget ), "mineral crusher", [ item( ore ), item( "obj_interactive_mineralcrusher" ) ] )
	washed = re.search( r"ProspectorRecipes = \{(.*?)\n\}", text( SCRIPTS + "interactables/Prospector.lua" ), re.S ).group( 1 )
	for name in set( re.findall( r"itemUuid = ITEMS\.(\w+)", washed ) ):
		world.rule( item( name ), "prospector", [ item( "obj_resource_residueore" ), item( "obj_interactive_prospector" ) ] )
	for casing in ( "t1", "t3", "t4", "rich" ):
		if world.title == "base": world.rule( item( "obj_resource_drillcasing" + casing ), "plasma drill", [ item( "obj_interactive_plasmadrill_lvl1" ) ] )

def place( world, found, prefix = "" ):
	"""Rules for what scanned tiles hold"""
	for tag in found["nodes"]:
		for source in BOT_LOOT.get( tag, [] ):
			for gives in loot( source ) - ( HELD_BACK if world.title == "mod" else set() ): world.rule( gives, prefix + ( "loot crates" if "CRATE" in tag else tag.lower().replace( "_", " " ) ) )
		if tag == "SEEDBOT":
			for name in LOOT:
				kind = re.match( r"lootsource_seedbot_(?:hit|destroyed)_(\w+)", name )
				if kind and ( world.title == "base" or kind.group( 1 ) in OUR_SEEDS ):
					for gives in loot( name ): world.rule( gives, prefix + "seedbot" )
		if tag in LIQUID_GIVES:
			for gives in LIQUID_GIVES[tag]: world.rule( item( gives ), "liquid in the ground", [ item( "obj_tool_bucket_empty" ) ] )
	for uuid in found["plants"]:
		plant = PLANT.get( uuid )
		if not plant: continue
		script = plant.get( "script" ) or {}
		data = script.get( "data" ) or {}
		how = prefix + "harvest: " + plant["name"].replace( "hvs_", "" ).replace( "harvestable_", "" )
		for name in CLASS_GIVES.get( script.get( "class" ), [] ):
			if name in UUID: world.rule( UUID[name], how )
		if script.get( "class" ) == "WoodHarvestable":
			for name in TREE_GIVES.get( data.get( "type" ), TREE_GIVES["large"] ): world.rule( item( name ), how )
		if script.get( "class" ) == "StoneHarvestable":
			for name in ( "obj_harvest_stone", "blk_scrapstone" ): world.rule( item( name ), how )
			if "large" in plant["name"] or "medium" in plant["name"]:
				for name in ( "obj_harvest_metal", "blk_scrapmetal", "obj_harvest_metal2", "blk_metal1" ): world.rule( item( name ), how + " (ore in stones)" )
		if data.get( "harvest" ):
			world.rule( data["harvest"], how )
			world.rule( data["seed"], how )
		for source in re.findall( r"lootsource_\w+", json.dumps( data ) ):
			for gives in loot( source ): world.rule( gives, how )
	for uuid in found["parts"]:
		part = PART.get( uuid )
		if not part: continue
		if uuid == item( "obj_survivalobject_ruinchest" ):
			for source in LOOT:
				if source.startswith( "lootsource_ruinchest" ):
					for gives in loot( source ) - ( HELD_BACK if world.title == "mod" else set() ): world.rule( gives, "ruin chests" )
		if ( part.get( "restrictions" ) or {} ).get( "erasable" ) is False: world.rule( uuid, "stands there (can't be picked up)" )
		else: world.rule( uuid, prefix + "taken off a building or wreck" )

def baseWorld():
	world = World( "base" )
	def unlock( gives, recipeSet ):
		return [ ( None, [] ) ] # (every schematic has some way in the full game)
	common( world, unlock )
	everything = { "nodes": collections.Counter(), "plants": collections.Counter( list( PLANT ) ), "parts": collections.Counter() }
	everything["nodes"].update( list( BOT_LOOT ) + [ "SEEDBOT" ] + list( LIQUID_GIVES ) )
	everything["parts"].update( [ item( n ) for n in STATION.values() if "survivalobject" in n ] + [ item( "obj_survivalobject_ruinchest" ), item( "obj_survivalobject_partunlockstation" ) ] )
	place( world, everything )
	for source in LOOT:
		if source.startswith( "lootsource" ):
			for gives in loot( source ): world.rule( gives, "loot: " + source[11:] )
	for gives, needs, recipe in hideout + hubTrader:
		if not recipe.get( "schematic" ): world.rule( gives, "cosmetic from a trader" if recipe.get( "cosmetic" ) else "trader", needs )
	for reward in GROUP_REWARDS:
		if reward["item"] in NAME: world.rule( reward["item"], "hideout trader reward" )
	for crops in CRATE.values():
		for crop in crops: world.rule( item( "obj_crates_" + crop ), "packing station", [ item( "obj_plantables_" + crop ) ] )
	for name in ( "tool_sledgehammer", "tool_lift", "obj_survivalobject_farmerball", "obj_survivalobject_powercore", "obj_survivalobject_keycard", "obj_loot_schematic" ):
		if name in UUID: world.rule( UUID[name], "Survival itself" )
	return world

OUR_SEEDS = set()
def ourWorld():
	world, lua = World( "mod" ), uncomment( text( MOD + "Scripts/layouts.lua" ) )
	table = lambda name: re.search( r"^" + name + r"\s*=\s*\{(.*?)^\}", lua, re.S | re.M ).group( 1 )
	OUR_SEEDS.update( n for n in re.findall( r"(\w+)\s*=\s*[\d.]+", table( "SEEDBOT_SEEDS" ) ) )
	schematic, extractor = item( "obj_loot_schematic" ), item( "obj_survivalobject_partunlockstation" )
	guides = set()
	for path in glob.glob( MOD + "Blueprints/antenna*.blueprint" ): guides |= set( scan( path )["parts"] )
	def unlock( gives, recipeSet ):
		if gives in IN_TREE and not ( recipeSet in ( "workbench", "portablecrafter", "dispenser", "cookbot" ) and gives not in DEFAULT ): return [ ( "Fabricator, then " + ( "Craftbot" if recipeSet.startswith( "craftbot" ) else recipeSet ), [] ) ]
		if gives in DEFAULT or recipeSet in ( "dispenser", "mininghubDispenser", "cookbot", "dressbot" ): return [ ( None, [] ) ]
		ways = []
		if gives in guides: ways.append( ( "antenna quest unlocks it, then Craftbot", [] ) )
		# RecipeManager.sv_filterUnlocked: parts only, never the core set or a trader's schematic
		if KIND.get( gives ) == "part" and gives not in CORE:
			if gives not in TRADER_ONLY: ways.append( ( "random schematic, then Craftbot", [ schematic, extractor ] ) )
			ways.append( ( "take one to the schematic extractor, then Craftbot", [ gives, extractor ] ) )
		if not ways: ways.append( ( "LOCKED", [ "no way to unlock it" ] ) )
		return ways
	common( world, unlock )
	garage = MOD + "Terrain/Tiles/garage.tile"
	for tile in ourTiles(): place( world, scan( tile ), "garage: " if tile == garage else "" )
	for tag in LIQUID_GIVES: place( world, { "nodes": { tag: 1 }, "plants": {}, "parts": {} } ) # (ponds and wetlands, terrain.lua)
	for name in re.findall( r'^\s*\{\s*"[0-9a-f-]{36}",\s*\d+\s*\},\s*--\s*(\w+)', text( MOD + "Scripts/layouts.lua" ), re.M ):
		node = next( ( n for start, n in ENEMY_NODE if name.startswith( start ) ), None )
		if node: place( world, { "nodes": { node: 1 }, "plants": {}, "parts": {} }, "zone " )
	for name, how in ( ( "DUMPSTER_STARTER", "dumpster (starter kit)" ), ( "DUMPSTER_CAR_KIT", "dumpster (car kit)" ), ( "DUMPSTER_RESTOCK", "dumpster" ), ( "POD_LOOT", "supply pod" ) ):
		for uuid in re.findall( r'uuid\s*=\s*"([0-9a-f-]{36})"', table( name ) ): world.rule( uuid, how )
	order = re.findall( r'uuid\s*=\s*"([0-9a-f-]{36})"', table( "HIDEOUT_CRATES" ) )
	crates = dict( zip( [ "CARROT", "TOMATO", "BROCCOLI", "BEET", "BANANA", "BLUEBERRY", "ORANGE", "PINEAPPLE", "FARMER" ], order ) )
	for uuid, cost, rest in re.findall( r'item\s*=\s*"([0-9a-f-]{36})".*?cost\s*=\s*\{([^}]*)\}([^\n]*)', table( "HIDEOUT_TRADES" ) ):
		if "backpack" not in rest: world.rule( uuid, "hideout trade", [ crates[c] for c in re.findall( r"\[(\w+)\]", cost ) ] )
	for crops in CRATE.values():
		for crop in crops: world.rule( item( "obj_crates_" + crop ), "packing station", [ item( "obj_plantables_" + crop ) ] )
	for path in glob.glob( MOD + "Blueprints/Roadside*.blueprint" ):
		for uuid in scan( path )["parts"]:
			if uuid in PART: world.rule( uuid, "abandoned vehicles" )
	for uuid in OURS: world.rule( uuid, "Pacific Scrap's own" )
	for name in ( "obj_survivalobject_powercore", "tool_sledgehammer", "tool_lift" ):
		if name in UUID: world.rule( UUID[name], "Survival itself" )
	return world

# --- Compare ----------------------------------------------------------------------

survival, mod = baseWorld(), ourWorld()
survival.solve()
mod.solve()

USED = collections.defaultdict( set ) # item -> what wants it (recipes a player here can reach)
for gives, how, needs in mod.rules:
	for need in needs:
		if need != gives and need in NAME: USED[need].add( gives )
for user, ammo in NEEDS.items():
	if user in UUID and ammo in UUID: USED[UUID[ammo]].add( UUID[user] )

def group( uuid ):
	for pattern, why in ON_PURPOSE:
		if re.search( pattern, named( uuid ) ): return why
	return None

rows = []
for uuid in sorted( set( PART ) | set( survival.how ) | set( mod.how ) | { u for u in KIND if u in NAME }, key = named ):
	inBase, inMod = uuid in survival.how, uuid in mod.how
	if "can't be picked up" in " ".join( mod.how.get( uuid, [] ) ) and len( mod.how[uuid] ) == 1 and not inBase: inMod = False
	need = NEEDS.get( named( uuid ) )
	starved = inMod and need and UUID.get( need ) not in mod.how
	users = [ u for u in USED.get( uuid, () ) if u in mod.how or u in IN_TREE or any( n == uuid for _, miss in mod.blocked.get( u, [] ) for n in miss ) ]
	reachableUsers = [ u for u in users if u in mod.how or u in IN_TREE ]
	if uuid in OURS: status = "ours"
	elif starved: status = "useless: no " + need
	elif inMod: status = "yes" if inBase else "extra (not in base Survival)"
	elif not inBase: status = "not a base player item"
	elif group( uuid ): status = "left out: " + group( uuid )
	elif reachableUsers or uuid in IN_TREE: status = "MISSING, and something wants it"
	else: status = "missing"
	why = ""
	if inBase and not inMod:
		why = "; ".join( how + " needs " + ", ".join( titled( m ) if m in NAME else m for m in miss ) for how, miss in mod.blocked.get( uuid, [] )[:3] ) or "no source at all"
	rows.append( [ status, titled( uuid ), named( uuid ), KIND.get( uuid, "part" ), " | ".join( mod.how.get( uuid, [] )[:6] ), why, " | ".join( survival.how.get( uuid, [] )[:4] ),
		", ".join( sorted( titled( u ) for u in users )[:12] ), uuid ] )

out = MOD + "docs/item-audit.csv"
with open( out, "w", encoding = "utf-8-sig", newline = "" ) as f:
	writer = csv.writer( f )
	writer.writerow( [ "status", "title", "name", "kind", "how in Pacific Scrap", "why not", "how in base Survival", "wanted by", "uuid" ] )
	writer.writerows( rows )

count = collections.Counter( r[0].split( ":" )[0] for r in rows )
print( "Items:", len( rows ), dict( count ), "\nBase Survival gives", len( survival.how ), "- Pacific Scrap", len( mod.how ), "\n" )
for wanted in ( "useless", "MISSING", "missing" ):
	print( "==", wanted )
	for r in rows:
		if r[0].startswith( wanted ): print( "  %-34s %-42s %-6s why: %s | base: %s | wanted by: %s" % ( r[1][:34], r[2], r[3], r[5][:150], r[6][:80], r[7][:120] ) )
print( "== dead ends: resources you can get that nothing here uses" )
for r in rows:
	if r[4] and not r[7] and r[8] not in USED_BY_DRESSBOT and not re.search( USED_DIRECTLY, r[2] ) and re.search( r"^obj_(resource|consumable|loot|seed|harvest|plantables|crates|outfit)", r[2] ): print( "  %-34s %-42s from: %s" % ( r[1][:34], r[2], r[4][:120] ) )
print( "== Fabricator upgrades that can't be made" )
for uuid in sorted( IN_TREE, key = named ):
	if uuid not in mod.how: print( "  ", titled( uuid ), named( uuid ), mod.blocked.get( uuid ) and [ ( h, [ titled( x ) for x in m ] ) for h, m in mod.blocked[uuid] ] or "NO RECIPE" )
print( "== recipes of the part mods subscribed to on Steam (Scripts/modded_recipes.lua takes the ones a save uses)" )
for folder in sorted( glob.glob( GAME + "../../workshop/content/387990/*/CraftingRecipes" ) ):
	for name in ( "craftbot", "workbench", "hideout" ):
		if not os.path.exists( folder + "/" + name + ".json" ): continue
		made = { r[0] for r in recipes( folder + "/" + name + ".json" ) }
		short = { n for _, needs, _ in recipes( folder + "/" + name + ".json" ) for n in needs if n not in mod.how and n not in made }
		about = load( os.path.dirname( folder ) + "/description.json" )
		print( "  %s (%s), %s.json: %d recipes%s" % ( about["name"], about["fileId"], name, len( made ), ", needing things we don't have: " + ", ".join( titled( n ) for n in short ) if short else ", all makeable" ) )
print( "\nFull table:", out )
