-- Anomalies that stay in one place (docs/anomalies.md). Two so far:
--   swirl  (Pacific Drive's Left-Right): a slow whirl of orange and blue
--          lights. Drive through and the car is pulled left, then right, then
--          left. It never hurts; slowing down makes it easier.
--   shaker: a row of glowing cracks. Each one brightens and bubbles for a
--          moment, then bursts and throws whatever is on it up in the air.
-- The zone puts them down as its cells first load and keeps them in its saved
-- data (saved.hazards, this trip's only). Everything they do follows from the
-- game's tick, so the server and everyone's screen agree without messages in
-- between. Settings are the SWIRL_* and SHAKER_* values in layouts.lua.

local SPHERE_MESH_RADIUS = 6.16 -- (the glowing sphere's radius at scale 1)
local SHOW_DISTANCE = 140 -- metres: drawn this close

local function DistanceFlat( a, b )
	return math.sqrt( ( a.x - b.x ) ^ 2 + ( a.y - b.y ) ^ 2 )
end

-- Where crack i is in its cycle: ticks since it started to warn
local function ShakerPhase( hazard, i, tick )
	return ( tick + hazard.offset + i * SHAKER_STAGGER_TICKS ) % SHAKER_CYCLE_TICKS
end


-- Server ------------------------------------------------------------------------

function ZoneHazards_SvSync( self, player )
	local list = not self.sv.saved.retired and self.sv.saved.hazards or {}
	if player then
		self.network:sendToClient( player, "cl_n_setHazards", list )
	else
		self.network:sendToClients( "cl_n_setHazards", list )
	end
end

local function Add( self, hazard )
	local saved = self.sv.saved
	saved.hazards = saved.hazards or {}
	saved.hazards[#saved.hazards + 1] = hazard
	self.storage:save( saved )
	ZoneHazards_SvSync( self )
	sm.log.info( "[PacificScrap] Anomaly:", hazard.kind, "at", hazard.position )
end

function ZoneHazards_SvPlace( self, kind, ground )
	if kind == "swirl" then
		Add( self, { kind = "swirl", position = ground, offset = math.random( 0, 1000 ) } )
		return true
	end
	-- (a row of cracks across the ground, each on the ground where it is)
	local angle = math.random() * math.pi
	local along = sm.vec3.new( math.cos( angle ), math.sin( angle ), 0 )
	local count = math.random( SHAKER_CRACKS[1], SHAKER_CRACKS[2] )
	local cracks = {}
	for i = 1, count do
		local spot = ground + along * ( ( i - ( count + 1 ) / 2 ) * SHAKER_SPACING )
		local at = self:sv_terrainBelow( spot )
		if at and math.abs( at.z - ground.z ) < 3 then cracks[#cracks + 1] = at end
	end
	if #cracks == 0 then return false end
	Add( self, { kind = "shaker", position = ground, cracks = cracks, offset = math.random( 0, 1000 ) } )
	return true
end

-- A cell's first load this trip (ZoneWorld.sv_tripCell): maybe one here
function ZoneHazards_SvSpawnCell( self, x, y )
	if self.sv.saved.retired or ( self.data and self.data.landmark ) then return end
	local trip = self:sv_trip()
	local _, tier = ZoneTierOf( trip.zone or trip.depth )
	local more = 1 + HAZARD_ANOMALY_BONUS * ( trip.anomalies or 0 )
	for _, kind in ipairs( { "swirl", "shaker" } ) do
		if math.random() < ( HAZARD_CELL_CHANCE[kind][tier] or 0 ) * more then
			local at = sm.vec3.new( ( x + 0.2 + math.random() * 0.6 ) * 64, ( y + 0.2 + math.random() * 0.6 ) * 64, 0 )
			local ground = self:sv_terrainBelow( at )
			local close = ground == nil
			for _, player in ipairs( sm.player.getAllPlayers() ) do
				local character = player.character
				if ground and character and sm.exists( character ) and character:getWorld() == self.world
					and ( character.worldPosition - ground ):length() < HAZARD_SAFE_DISTANCE then
					close = true
				end
			end
			-- (nor by a junction, where people arrive and leave)
			for _, junction in ipairs( ( self.data and self.data.junctions ) or {} ) do
				if ground and junction.position and DistanceFlat( junction.position, ground ) < HAZARD_SAFE_DISTANCE then close = true end
			end
			-- (nor inside the Deep Zone's rocks, or a Surge)
			if DeepBlocked( self.sv.deepGroups, at.x, at.y, 8 ) then close = true end
			if not close then ZoneHazards_SvPlace( self, kind, ground ) end
		end
	end
end

-- /swirl and /shaker: one a little way ahead of the player
function ZoneHazards_SvSpawnNear( self, player, kind )
	local character = player and player.character
	if not character or not sm.exists( character ) or character:getWorld() ~= self.world then return end
	local forward = sm.vec3.new( character.direction.x, character.direction.y, 0 ):safeNormalize( sm.vec3.new( 1, 0, 0 ) )
	local ground = self:sv_terrainBelow( character.worldPosition + forward * 20 )
	if ground then ZoneHazards_SvPlace( self, kind, ground ) end
end

-- A new trip, or the zone going to sleep
function ZoneHazards_SvClear( self )
	self.sv.saved.hazards = nil
	ZoneHazards_SvSync( self )
end

-- The whole car's weight and its heaviest body (its chassis)
local function Chassis( body )
	local mass, chassis = 0, nil
	for _, b in ipairs( body:getCreationBodies() ) do
		mass = mass + b.mass
		if b:isDynamic() and ( not chassis or b.mass > chassis.mass ) then chassis = b end
	end
	return chassis, mass
end

-- The swirl: a sideways pull on cars being driven through, left then right
local function SwirlPull( self, hazard, drivers, tick )
	for _, driver in ipairs( drivers ) do
		local distance = DistanceFlat( driver.position, hazard.position )
		if driver.body and distance < SWIRL_RADIUS and math.abs( driver.position.z - hazard.position.z ) < 8 then
			local chassis, mass = Chassis( driver.body )
			local velocity = chassis and chassis.velocity
			local flat = velocity and sm.vec3.new( velocity.x, velocity.y, 0 )
			local speed = flat and flat:length() or 0
			if speed > 1.5 then
				local right = sm.vec3.new( flat.y / speed, -flat.x / speed, 0 )
				local swing = math.sin( ( tick + hazard.offset ) / 40 * 2 * math.pi / SWIRL_SECONDS )
				-- (softer at the edge, and at a crawl)
				local strength = SWIRL_PULL * swing * math.min( 1, ( SWIRL_RADIUS - distance ) / 3 ) * math.min( 1, speed / 8 )
				sm.physics.applyImpulse( chassis, right * ( strength * mass / 40 ), true )
				sm.physics.applyTorque( chassis, sm.vec3.new( 0, 0, -strength * SWIRL_TURN * mass / 40 ), true )
			end
		end
	end
end

-- A crack bursts: cars and people on it are thrown up
local function ShakerBurst( self, crack, drivers )
	local done = {}
	for _, body in ipairs( sm.physics.getSphereContacts( crack, SHAKER_RADIUS, self.world ).bodies ) do
		if sm.exists( body ) and body:isDynamic() and not done[body:getCreationId()] then
			done[body:getCreationId()] = true
			local chassis, mass = Chassis( body )
			if chassis then
				-- (from the crack's own side, so the car tips as well as jumps)
				sm.physics.applyImpulse( chassis, sm.vec3.new( 0, 0, SHAKER_THROW * mass ), true )
				local side = chassis.worldPosition - crack
				sm.physics.applyTorque( chassis, sm.vec3.new( -side.y, side.x, 0 ):safeNormalize( sm.vec3.new( 1, 0, 0 ) ) * ( SHAKER_TIP * mass ), true )
			end
		end
	end
	for _, driver in ipairs( drivers ) do
		if not driver.body and ( driver.position - crack ):length() < SHAKER_RADIUS then
			sm.physics.applyImpulse( driver.character, sm.vec3.new( 0, 0, SHAKER_THROW * driver.character.mass ), true )
			sm.event.sendToPlayer( driver.player, "sv_e_receiveDamage", { damage = SHAKER_DAMAGE, source = "impact" } )
		end
	end
end

function ZoneHazards_SvUpdate( self )
	local hazards = self.sv.saved.hazards
	if not hazards or #hazards == 0 then return end
	local tick = sm.game.getCurrentTick()
	-- (who's near what is looked up twice a second)
	if tick % 20 == 3 or not self.sv.hazardsNear then
		self.sv.hazardsNear = {}
		for _, player in ipairs( sm.player.getAllPlayers() ) do
			local character = player.character
			if character and sm.exists( character ) and character:getWorld() == self.world then
				for i, hazard in ipairs( hazards ) do
					if DistanceFlat( character.worldPosition, hazard.position ) < 60 then self.sv.hazardsNear[i] = hazard end
				end
			end
		end
	end
	if next( self.sv.hazardsNear ) == nil then return end
	local drivers = {}
	for _, player in ipairs( sm.player.getAllPlayers() ) do
		local character = player.character
		if character and sm.exists( character ) and character:getWorld() == self.world then
			local seat = character:getLockingInteractable()
			local body = seat and sm.exists( seat ) and seat.shape and seat.shape.body
			drivers[#drivers + 1] = { player = player, character = character, position = character.worldPosition, body = body and body:isDynamic() and body or nil }
		end
	end
	for _, hazard in pairs( self.sv.hazardsNear ) do
		if hazard.kind == "swirl" then
			SwirlPull( self, hazard, drivers, tick )
		else
			for i, crack in ipairs( hazard.cracks ) do
				if ShakerPhase( hazard, i, tick ) == SHAKER_WARN_TICKS then ShakerBurst( self, crack, drivers ) end
			end
		end
	end
end


-- Client ------------------------------------------------------------------------

local function Destroy( hazard )
	for _, effect in ipairs( hazard.effects or {} ) do
		if sm.exists( effect ) then effect:destroy() end
	end
	for _, passing in ipairs( hazard.passing or {} ) do
		if sm.exists( passing.effect ) then passing.effect:destroy() end
	end
	hazard.effects, hazard.passing = nil, nil
end

function ZoneHazards_ClDestroy( self )
	for _, hazard in ipairs( self.cl.hazards or {} ) do Destroy( hazard ) end
	self.cl.hazards = {}
end

function ZoneHazards_ClSet( self, list )
	ZoneHazards_ClDestroy( self )
	self.cl.hazards = list or {}
end

local function Orb( name, size )
	local effect = sm.effect.createEffect( name )
	effect:setScale( sm.vec3.new( size, size, size ) * ( 1 / SPHERE_MESH_RADIUS ) )
	return effect
end

local function Lamp( position, colour, radius )
	local effect = sm.effect.createEffect( "PacificScrap - TouristGlow" )
	effect:setPosition( position )
	effect:setParameter( "color", colour )
	effect:setParameter( "radius", radius )
	return effect
end

local ORANGE, BLUE, YELLOW = sm.color.new( 1, 0.45, 0.05 ), sm.color.new( 0.1, 0.45, 1 ), sm.color.new( 1, 0.75, 0.15 )

-- A burst's dust and sound. Always taken away after two seconds: some of the
-- game's effects never end by themselves, and these go off again and again
local function PlayFor( hazard, name, position, tick )
	local effect = sm.effect.createEffect( name )
	effect:setPosition( position )
	effect:start()
	hazard.passing[#hazard.passing + 1] = { effect = effect, till = tick + 80 }
end

local function Create( hazard )
	hazard.effects, hazard.passing, hazard.last = {}, {}, nil
	if hazard.kind == "swirl" then
		for i = 1, SWIRL_LIGHTS do
			hazard.effects[i] = Orb( i % 2 == 0 and "PacificScrap - GlowOrange" or "PacificScrap - GlowBlue", 0.32 )
		end
		local up = sm.vec3.new( 0, 0, 1.6 )
		hazard.lamps = { Lamp( hazard.position + up, ORANGE, 11 ), Lamp( hazard.position + up, BLUE, 11 ) }
	else
		hazard.lamps = {}
		for i, crack in ipairs( hazard.cracks ) do
			-- (a jagged streak of flat glowing patches)
			for j = 1, 3 do
				local patch = sm.effect.createEffect( "PacificScrap - GlowOrange" )
				patch:setPosition( crack + sm.vec3.new( ( j - 2 ) * 0.7, ( j % 2 ) * 0.5 - 0.25, 0.02 ) )
				hazard.effects[#hazard.effects + 1] = patch
			end
			hazard.lamps[i] = Lamp( crack + sm.vec3.new( 0, 0, 0.5 ), YELLOW, 6 )
		end
	end
	for _, lamp in ipairs( hazard.lamps ) do hazard.effects[#hazard.effects + 1] = lamp end
	for _, effect in ipairs( hazard.effects ) do effect:start() end
end

function ZoneHazards_ClUpdate( self, here )
	if not self.cl.hazards or #self.cl.hazards == 0 then return end
	local character = sm.localPlayer.getPlayer().character
	local eye = here and character and sm.exists( character ) and character.worldPosition
	local tick = sm.game.getServerTick()
	for _, hazard in ipairs( self.cl.hazards ) do
		local near = eye and DistanceFlat( eye, hazard.position ) < SHOW_DISTANCE
		if not near then
			if hazard.effects then Destroy( hazard ) end
		else
			if not hazard.effects then Create( hazard ) end
			if hazard.kind == "swirl" then
				-- Two spirals turning into each other, orange over blue
				local time = ( tick + hazard.offset ) / 40
				for i = 1, SWIRL_LIGHTS do
					local along = ( ( i / SWIRL_LIGHTS ) + time * 0.12 ) % 1
					local angle = along * 5 + time * 1.4 + ( i % 2 ) * math.pi
					local radius = SWIRL_RADIUS * ( 1 - along * 0.85 )
					hazard.effects[i]:setPosition( hazard.position + sm.vec3.new( math.cos( angle ) * radius, math.sin( angle ) * radius, 0.4 + along * 3.2 ) )
				end
				local swing = math.sin( time * 2 * math.pi / SWIRL_SECONDS )
				hazard.lamps[1]:setParameter( "intensity", 0.7 + 0.6 * swing )
				hazard.lamps[2]:setParameter( "intensity", 0.7 - 0.6 * swing )
			else
				for k = #hazard.passing, 1, -1 do
					local passing = hazard.passing[k]
					if tick >= passing.till then
						if sm.exists( passing.effect ) then passing.effect:destroy() end
						table.remove( hazard.passing, k )
					end
				end
				for i, crack in ipairs( hazard.cracks ) do
					local phase = ShakerPhase( hazard, i, tick )
					-- 0.15 at rest, swelling while it warns, then dying down
					local heat = 0.15
					if phase < SHAKER_WARN_TICKS then heat = 0.15 + 0.85 * phase / SHAKER_WARN_TICKS
					elseif phase < SHAKER_WARN_TICKS + 40 then heat = 1 - 0.85 * ( phase - SHAKER_WARN_TICKS ) / 40 end
					hazard.lamps[i]:setParameter( "intensity", heat * 2 )
					for j = 1, 3 do
						local size = ( 0.55 + 0.35 * heat ) / SPHERE_MESH_RADIUS
						-- (at the burst the patches shoot up into pillars of light)
						local jump = phase - SHAKER_WARN_TICKS
						local tall = jump >= 0 and jump < 24 and math.sin( jump / 24 * math.pi ) * 2.6 / SPHERE_MESH_RADIUS or 0
						hazard.effects[( i - 1 ) * 3 + j]:setScale( sm.vec3.new( size * ( tall > 0 and 0.5 or 1.5 ), size * 0.6, size * 0.12 + tall ) )
					end
					-- (the bubbling, then the burst: once each as their moment passes)
					hazard.last = hazard.last or {}
					local last = hazard.last[i]
					hazard.last[i] = phase
					if last and last > phase then
						PlayFor( hazard, "Stone - Stress", crack, tick )
					elseif last and last < SHAKER_WARN_TICKS * 0.5 and phase >= SHAKER_WARN_TICKS * 0.5 then
						PlayFor( hazard, "Stone - Stress", crack, tick )
					elseif last and last < SHAKER_WARN_TICKS and phase >= SHAKER_WARN_TICKS then
						PlayFor( hazard, "Stone - BreakChunk", crack, tick )
						PlayFor( hazard, "Drillbot - Split_footdust01", crack, tick )
					end
				end
			end
		end
	end
end
