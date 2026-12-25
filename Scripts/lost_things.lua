-- Things left in a zone: a player's car, a beacon or a loot bag (K.O. bag).
-- The junction keeps the very world they're in until they're fetched ("pinned"):
-- it isn't given another world when it's rolled again, no other junction gets
-- that world, and it doesn't collapse. The junction map says what's there.
-- Anchors, robots, conditions and the storm are still new every trip.
--
-- saved.lost = {
--   things = { [key] = { kind = "car" / "bag" / "beacon", id, shape, world, position, player, name } },
--   pins = { [world id as text] = { world, node, trail, record, told } },
--   ignored = { [key] = true } }   (survival still lists it, but it isn't there)
-- Only things out in a zone are in it. A pin without a node: its junction isn't
-- on the map any more and no other one fits yet; the world is kept all the same.
-- pin.record: what's built into the world, for one that isn't in the zone pool.
-- On the map: node.pin = the world's id as text, node.pinWay = a junction on
-- the way there (its exits are open, as they were when you drove through).
-- Loaded by Game.lua.

local LOST_CAR_SHAPES = 6     -- a creation this big is a car (as CAR_MIN_SHAPES in Game.lua)
local LOST_CAR_DRIVEN = 15    -- metres: a wreck found out there is yours once you've driven it this far
local LOST_NEAR = 20          -- metres: close enough to a left car to have found it
local LOST_FALLEN = -100      -- metres: below this it fell out of the world
local LOST_GONE_CHECKS = 30   -- seconds its cell is loaded without it before it counts as gone
local LOST_GONE_NEAR = 4      -- seconds, with a player standing right there
local LOST_START_WAIT = 40 * 20 -- ticks after loading a save: the garage loads first
local LOST_TELL_WAIT = 40 * 30  -- ticks after leaving: the tow may still bring things home
local LOST_MANY = 5           -- junctions kept at once before players are told it adds up

local function Lost( saved )
	saved.lost = saved.lost or {}
	saved.lost.things = saved.lost.things or {}
	saved.lost.pins = saved.lost.pins or {}
	saved.lost.ignored = saved.lost.ignored or {}
	return saved.lost
end

-- Seen by the zone (a player in a car's seat, an ARC Device on a car) or by
-- survival's bags (survival_patches.lua); Game.sv_lostThings takes them in.
-- sure: a player's car for certain (brought along, or with an ARC Device on
-- it); any other could be a wreck of the zone's they only sat in.
function LostThingSeen( kind, shape, player, sure )
	g_lostSeen = g_lostSeen or {}
	g_lostSeen[kind .. shape.id] = { kind = kind, shape = shape, sure = sure or kind ~= "car", player = player and player.id, name = player and player.name }
end

-- What a trip's portal carries along: the cars among it are the players'
function LostCarsCarried( contents )
	for _, thing in ipairs( contents or {} ) do
		if type( thing ) == "Body" and sm.exists( thing ) then
			local shapes = thing:getCreationShapes()
			if #shapes >= LOST_CAR_SHAPES then LostThingSeen( "car", shapes[1], nil, true ) end
		end
	end
end

-- What's built into a pinned world: its pool record, or the pin's own
local function PinRecord( saved, pin )
	for key, pool in pairs( saved.zonePool or {} ) do
		for _, record in ipairs( pool ) do
			if record.world and record.world.id == pin.world.id then return record, key end
		end
	end
	return pin.record, pin.poolKey
end

-- The world this junction keeps, as a pool record (nil: none)
function LostPinRecord( saved, node )
	local pin = node and node.pin and saved.lost and saved.lost.pins and saved.lost.pins[node.pin]
	if not pin then return nil end
	return ( PinRecord( saved, pin ) )
end

-- Is this world kept for things left in it?
function LostWorldKept( saved, world )
	return world ~= nil and saved.lost ~= nil and saved.lost.pins ~= nil and saved.lost.pins[tostring( world.id )] ~= nil
end

local function LandmarkOfWorld( saved, world )
	for name, landmark in pairs( saved.landmarks or {} ) do
		if landmark.world and landmark.world.id == world.id then return name end
	end
	return nil
end

local function CellIsLoaded( world, position )
	if not world or not sm.exists( world ) then return false end
	local ok, loaded = pcall( function()
		return world:isCellLoadedServer( math.floor( position.x / 64 ), math.floor( position.y / 64 ) )
	end )
	return ok and loaded == true
end

local function PlayerNear( world, position )
	for _, player in ipairs( sm.player.getAllPlayers() ) do
		local character = player.character
		if character and sm.exists( character ) and character:getWorld().id == world.id
			and ( character.worldPosition - position ):length() < LOST_NEAR then
			return true
		end
	end
	return false
end

-- A car whose tracked part is gone: another part of what's still standing there
local function CarStillAt( world, position )
	for _, body in ipairs( sm.body.getAllBodies( world ) ) do
		if sm.exists( body ) and ( body.worldPosition - position ):length() < 4 then
			local shapes = body:getCreationShapes()
			if #shapes >= LOST_CAR_SHAPES and not body:isStatic() then return shapes[1] end
		end
	end
	return nil
end

-- Brings saved.lost up to date with the world. Returns true if what's lost, or
-- where, changed.
function Game.sv_lostThings( self )
	local saved = self.sv.saved
	local lost = Lost( saved )
	local garage = saved.overworld
	local changed = false

	-- New ones: cars and bags seen, and survival's own lists
	local seen = g_lostSeen or {}
	g_lostSeen = {}
	local bags = g_respawnManager and g_respawnManager.sv and g_respawnManager.sv.savedBags
	local bagsMoved = false
	for _, list in pairs( bags and bags.players or {} ) do
		for _, bag in ipairs( list ) do
			if bag.shape then
				-- (towed home: survival still has it in the zone, and its marker with it)
				if sm.exists( bag.shape ) then
					local world = bag.shape.body:getWorld()
					if not bag.world or bag.world.id ~= world.id then
						bag.world, bag.position = world, bag.shape.worldPosition
						bagsMoved = true
					end
				end
				seen["bag" .. bag.shape.id] = { kind = "bag", shape = bag.shape, world = bag.world, position = bag.position,
					player = bag.player and bag.player.id, name = bag.player and sm.exists( bag.player ) and bag.player.name or nil }
			end
		end
	end
	if bagsMoved then g_respawnManager:sv_saveBags() end
	local beacons = g_beaconManager and g_beaconManager.sv and g_beaconManager.sv.saved and g_beaconManager.sv.saved.beacons or {}
	for id, beacon in pairs( beacons ) do
		seen["beacon" .. id] = { kind = "beacon", shape = beacon.shape, world = beacon.world, position = beacon.position }
	end
	-- (the cars known, by creation: a seat, an ARC Device and what the portal
	-- carried can all be the same car)
	local cars = {}
	for key, thing in pairs( lost.things ) do
		if thing.kind == "car" and sm.exists( thing.shape ) then cars[thing.shape.body:getCreationId()] = key end
	end
	self.sv.lostMaybe = self.sv.lostMaybe or {}
	for key, new in pairs( seen ) do
		local exists = sm.exists( new.shape )
		if new.kind == "car" and exists then
			key = cars[new.shape.body:getCreationId()] or key
			if not lost.things[key] and not new.sure then
				local from = self.sv.lostMaybe[key]
				if not from then
					self.sv.lostMaybe[key] = new.shape.worldPosition
					new.shape = nil
				elseif ( from - new.shape.worldPosition ):length() < LOST_CAR_DRIVEN then
					new.shape = nil
				end
			end
		end
		if not new.shape then goto continue end
		if exists then lost.ignored[key] = nil end
		local thing = lost.things[key]
		if thing then
			thing.shape, thing.id = new.shape, new.shape.id
			thing.player, thing.name = new.player or thing.player, new.name or thing.name
		elseif not lost.ignored[key] then
			local world = exists and new.shape.body:getWorld() or new.world
			local position = exists and new.shape.worldPosition or new.position
			if world and position and world.id ~= garage.id and position.z > LOST_FALLEN then
				lost.things[key] = { kind = new.kind, id = new.shape.id, shape = new.shape, world = world, position = position, player = new.player, name = new.name }
				changed = true
			end
		end
		::continue::
	end

	-- The ones known: where they are now, and whether they're still there
	self.sv.lostMissing = self.sv.lostMissing or {}
	local creations = {}
	for key, thing in pairs( lost.things ) do
		local remove = false
		if ( thing.kind == "beacon" and not beacons[tostring( thing.id )] ) or ( g_lostGone and g_lostGone[key] ) then
			remove = true
		elseif sm.exists( thing.shape ) then
			self.sv.lostMissing[key] = nil
			local body = thing.shape.body
			local world = body:getWorld()
			if world.id ~= thing.world.id then changed = true end
			thing.world, thing.position = world, thing.shape.worldPosition
			remove = world.id == garage.id or thing.position.z < LOST_FALLEN
			if thing.kind == "car" and not remove then
				-- (its seat and its ARC Device: one car)
				local creation = body:getCreationId()
				if #body:getCreationShapes() < LOST_CAR_SHAPES then
					remove = true
				elseif creations[creation] then
					local other = lost.things[creations[creation]]
					other.player, other.name = other.player or thing.player, other.name or thing.name
					remove = true
				else
					creations[creation] = key
				end
			end
		elseif CellIsLoaded( thing.world, thing.position ) then
			local count = ( self.sv.lostMissing[key] or 0 ) + 1
			self.sv.lostMissing[key] = count
			if count >= LOST_GONE_CHECKS or ( count >= LOST_GONE_NEAR and PlayerNear( thing.world, thing.position ) ) then
				self.sv.lostMissing[key] = nil
				local shape = thing.kind == "car" and CarStillAt( thing.world, thing.position )
				if shape then
					thing.shape, thing.id = shape, shape.id
				else
					remove = true
					if thing.kind ~= "car" then lost.ignored[key] = true end
				end
			end
		else
			self.sv.lostMissing[key] = nil
		end
		if remove then
			lost.things[key] = nil
			changed = true
		end
	end
	g_lostGone = nil
	return changed
end

-- The worlds things are in and the junctions that keep them, from saved.lost.things
function Game.sv_lostPins( self )
	local saved = self.sv.saved
	local lost, map = Lost( saved ), saved.map
	if not map then return end
	local run = self.sv.run or {}
	local inZone = run.state == "inZone"
	local worlds = {}
	for _, thing in pairs( lost.things ) do
		if not LandmarkOfWorld( saved, thing.world ) then worlds[tostring( thing.world.id )] = thing.world end
	end

	-- Fetched (or gone): the junction gets a world like any other again
	local freed = false
	for key, pin in pairs( lost.pins ) do
		if not worlds[key] then
			lost.pins[key] = nil
			local node = pin.node and map.nodes[pin.node]
			if node and node.pin == key then
				node.pin = nil
				if not ( inZone and map.current == node.id ) then
					node.poolPicked, node.poolId = nil, nil
					freed = true
				end
			end
			sm.log.info( "[PacificScrap] Nothing left behind in zone world", key, "any more: junction", pin.node, "is free again" )
		end
	end

	for key, world in pairs( worlds ) do
		local pin = lost.pins[key]
		if not pin then
			pin = { world = world, since = sm.game.getCurrentTick() }
			lost.pins[key] = pin
		end
		-- The zone you're in, or have just been in: its junction, and the way there
		if pin.node == map.current and map.trail and map.trail[#map.trail] == pin.node then
			pin.trail = {}
			for i, id in ipairs( map.trail ) do pin.trail[i] = id end
		end
		if saved.zone and saved.zone.id == world.id and not pin.node then
			pin.node = saved.zoneNode or ( inZone and map.current ) or nil
			pin.trail = {}
			for i, id in ipairs( map.trail or {} ) do pin.trail[i] = id end
			pin.record = saved.zoneRecord
			pin.poolKey = saved.zoneRecord and saved.zoneRecord.poolKey
		end
	end

	-- One junction each. A junction that's gone from the map, or an older save's
	-- world: another junction of the same kind takes it (in the garage only)
	local used = {}
	for _, node in pairs( map.nodes ) do node.pin, node.pinWay = nil, nil end
	local homeless = {}
	for key, pin in pairs( lost.pins ) do
		local node = pin.node and map.nodes[pin.node]
		if node and node.depth > 0 and not node.landmark and not used[node.id] then
			used[node.id] = true
			node.pin = key
		else
			pin.node, pin.trail = nil, nil
			homeless[#homeless + 1] = key
		end
	end
	table.sort( homeless )
	for _, key in ipairs( homeless ) do
		local pin = lost.pins[key]
		local record, poolKey = PinRecord( saved, pin )
		if record and poolKey and map.current == 1 and not inZone then
			local best
			for id, node in pairs( map.nodes ) do
				if node.depth > 0 and not node.landmark and not node.deadEnd and not node.collapsed and not used[id]
					and ZonePoolKey( node.depth, NodeZoneDepth( node ) ) == poolKey and JunctionReachable( map, id )
					and ( not node.handBiome or node.biome == record.biome ) then
					-- (the one that has this world anyway, else the nearest)
					local score = ( node.poolId == record.id and 0 or 1000 ) + node.depth * 10 + id * 0.001
					if not best or score < best.score then best = { id = id, score = score } end
				end
			end
			if best then
				used[best.id] = true
				pin.node = best.id
				map.nodes[best.id].pin = key
				map.nodes[best.id].poolPicked = nil
				freed = true
				sm.log.info( "[PacificScrap] Things left in zone world", key, "are at junction", best.id, "now" )
			end
		end
	end
	for _, pin in pairs( lost.pins ) do
		for _, id in ipairs( pin.node and pin.trail or {} ) do
			if id ~= 1 and id ~= pin.node and map.nodes[id] then map.nodes[id].pinWay = true end
		end
	end
	if freed then self:sv_zonePoolAssign() end
end

-- now: straight away (before the junctions are rolled again)
function Game.sv_lostUpdate( self, now )
	local tick = sm.game.getCurrentTick()
	self.sv.lostStart = self.sv.lostStart or tick
	if not self.sv.saved.map or not self.sv.saved.overworld then return end
	if not now and ( tick % 40 ~= 21 or tick - self.sv.lostStart < LOST_START_WAIT ) then return end
	local changed = self:sv_lostThings()
	if changed or now or not self.sv.lostPinned then
		self.sv.lostPinned = true
		self:sv_lostPins()
		if not now then self:sv_saveGame() end
	end
	if not now then
		self:sv_lostTell()
		self:sv_lostMarkers()
	end
end

-- Back where you left a car: a marker on it (bags and beacons have survival's
-- own), until someone's there
function Game.sv_lostMarkers( self )
	local saved = self.sv.saved
	local here = self.sv.run.state == "inZone" and saved.zone and saved.zone.id
	local list, ids = {}, ""
	for key, thing in pairs( saved.lost.things ) do
		if thing.kind == "car" then
			if thing.world.id ~= here then
				thing.left = true
			elseif thing.left then
				if PlayerNear( thing.world, thing.position ) then
					thing.left = nil
				else
					list[#list + 1] = { id = key, world = thing.world, position = thing.position }
					ids = ids .. key .. " "
				end
			end
		end
	end
	-- (again now and then, for a player who joined since)
	if ids ~= ( self.sv.lostMarked or "" ) or ( ids ~= "" and sm.game.getCurrentTick() % 400 == 21 ) then
		self.sv.lostMarked = ids
		self.network:sendToClients( "cl_n_lostMarkers", list )
	end
end

function Game.cl_n_lostMarkers( self, list )
	local now = {}
	for _, car in ipairs( list ) do
		local name = "PacificLeft" .. car.id
		now[name] = true
		WorldMarkerManager.Cl_CreateOrUpdateMarker( name, {
			effect = "Beacon", position = car.position + sm.vec3.new( 0, 0, 2 ), world = car.world, textureIndex = 4,
			iconColor = sm.color.new( "FFD44A" ), compassColor = sm.color.new( "FFD44A" ), activate = true,
			compassItemIcon = { resource = "BeaconCompassIconMap", group = "BeaconCompassIconMap", name = "4" },
		} )
	end
	for name in pairs( self.cl.lostMarkers or {} ) do
		if not now[name] then WorldMarkerManager.Cl_DestroyMarker( name ) end
	end
	self.cl.lostMarkers = now
end

-- Left behind for good (not towed home): say so, once
function Game.sv_lostTell( self )
	local saved = self.sv.saved
	local count, new = 0, nil
	for key, pin in pairs( saved.lost.pins ) do
		local here = self.sv.run.state ~= "idle" and saved.zone and saved.zone.id == pin.world.id
		if here then
			pin.told, pin.leftTick = nil, nil
		else
			count = count + 1
			pin.leftTick = pin.leftTick or sm.game.getCurrentTick()
			if not pin.told and pin.node and sm.game.getCurrentTick() - pin.leftTick > LOST_TELL_WAIT then
				pin.told = true
				new = key
			end
		end
	end
	if not new then return end
	local node = saved.map.nodes[saved.lost.pins[new].node]
	local what = LostText( self:sv_lostAt( new ), nil )
	if not node or not what then return end
	sm.log.info( "[PacificScrap] Left behind at junction", node.id, "(world " .. new .. "):", what, "-", count, "junctions kept" )
	self:sv_saveGame()
	local text = what .. " left at JCT " .. tostring( node.code or node.depth ) .. "\nMarked on the junction map"
	if count >= LOST_MANY then
		text = text .. "\n" .. count .. " junctions hold your things: fetch some, they make the save bigger"
	end
	self.network:sendToClients( "cl_n_alert", { text = text, seconds = 6 } )
end

-- What's in a world: { cars = { { player, name }, ... }, bags = {...}, beacons = n }, or nil
function Game.sv_lostAt( self, worldKey )
	local at
	for _, thing in pairs( Lost( self.sv.saved ).things ) do
		if tostring( thing.world.id ) == worldKey then
			at = at or { cars = {}, bags = {}, beacons = 0 }
			if thing.kind == "beacon" then
				at.beacons = at.beacons + 1
			else
				local list = thing.kind == "car" and at.cars or at.bags
				list[#list + 1] = { player = thing.player, name = thing.name }
			end
		end
	end
	return at
end

-- For the junction map: what's left at each junction, and which junction each
-- world with something in it is ({ [node id] = what }, { [world id] = node id })
function Game.sv_lostOnMap( self )
	local saved = self.sv.saved
	local lost, map = Lost( saved ), saved.map
	local left, where = {}, {}
	local here = self.sv.run.state ~= "idle" and saved.zone and tostring( saved.zone.id )
	for key, pin in pairs( lost.pins ) do
		if pin.node then
			where[key] = pin.node
			if key ~= here then left[pin.node] = self:sv_lostAt( key ) end
		end
	end
	for _, thing in pairs( lost.things ) do
		local name = LandmarkOfWorld( saved, thing.world )
		local key = tostring( thing.world.id )
		if name and not where[key] then
			for id, node in pairs( map.nodes ) do
				if node.landmark == name then
					where[key] = id
					if key ~= here then left[id] = self:sv_lostAt( key ) end
				end
			end
		end
	end
	return left, where
end

-- "Your car and 2 beacons" (me: the player reading it; nil: anyone, "Car and 2 beacons")
function LostText( at, me )
	if not at then return nil end
	local parts = {}
	local function add( list, one, many )
		if #list == 0 then return end
		if #list > 1 then parts[#parts + 1] = #list .. " " .. many return end
		local owner = me and list[1].player
		parts[#parts + 1] = ( owner == nil and one ) or ( owner == me and "your " .. one ) or ( ( list[1].name or "a friend" ) .. "'s " .. one )
	end
	add( at.cars, "car", "cars" )
	add( at.bags, "loot bag", "loot bags" )
	if at.beacons > 0 then parts[#parts + 1] = at.beacons == 1 and "beacon" or ( at.beacons .. " beacons" ) end
	if #parts == 0 then return nil end
	local text = table.concat( parts, ", ", 1, math.max( #parts - 1, 1 ) ) .. ( #parts > 1 and " and " .. parts[#parts] or "" )
	return text:sub( 1, 1 ):upper() .. text:sub( 2 )
end
