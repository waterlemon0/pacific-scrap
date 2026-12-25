-- The Deep Zone's Surges and its Heart (docs/deep-zone.md), on worlds made with
-- glass ground (self.data.deep, deep_look.lua); other worlds have none.
-- A Surge is the circle round a crystal field, or round the Heart: calm for a
-- while, then its ring rises and hums (the warning), then one soft pulse of
-- light hits whoever is still inside. None is on a road or near a landing spot.
-- When each one charges follows from the game's tick and its group's seed, so
-- the server and everyone's screen agree without messages in between. Taking
-- the Heart's anchor makes the Heart's calm shorter for the rest of the trip
-- (saved.heartTaken, the tick it was taken; sent to everyone).
-- Settings: DEEP_* and SURGE_* in layouts.lua.

local SPHERE_MESH_RADIUS = 6.16 -- (the glowing sphere's radius at scale 1)
local SHOW_DISTANCE = 170       -- metres: a ring is drawn this close
local RING_PARTS = { [DEEP_FIELD_RADIUS] = 30, [DEEP_HEART_RADIUS] = 52 }
local TEAL = sm.color.new( 0.16, 1, 0.86 )

local function Flat( a, b )
	return math.sqrt( ( a.x - b.x ) ^ 2 + ( a.y - b.y ) ^ 2 )
end

local function Smooth( t )
	t = math.max( math.min( t, 1 ), 0 )
	return t * t * ( 3 - 2 * t )
end

-- Ticks into its round, and how many ticks the calm lasts
local function Phase( group, heartTaken, tick )
	local taken = group.kind == "heart" and heartTaken
	local calm = 40 * ( taken and SURGE_HEART_CALM_TAKEN or group.kind == "heart" and SURGE_HEART_CALM or SURGE_CALM )
	local round = calm + 40 * ( SURGE_CHARGE + SURGE_PULSE )
	-- (once the anchor's taken it starts again from calm, so there's time to get out)
	return ( tick + ( taken and -taken or group.seed * 13 ) ) % round, calm
end


-- Server ------------------------------------------------------------------------

function ZoneSurge_SvSync( self, player )
	if #( self.sv.deepGroups or {} ) == 0 then return end
	local data = { deep = self.data.deep, heartTaken = self.sv.saved.heartTaken }
	if player then
		self.network:sendToClient( player, "cl_n_setSurges", data )
	else
		self.network:sendToClients( "cl_n_setSurges", data )
	end
end

-- The Heart's anchor, one more than the trip's own
local function AddHeartAnchor( self )
	for _, group in ipairs( self.sv.deepGroups ) do
		if group.kind == "heart" then
			local x, y = DeepHeartSpot( group, DEEP_HEART_ANCHOR )
			table.insert( self.sv.saved.anchors, { x = math.floor( x / 64 ), y = math.floor( y / 64 ), kind = DEEP_HEART_KIND, heart = true,
				at = { x = x, y = y }, pos = sm.vec3.new( x, y, 20 ) } )
		end
	end
end

function ZoneSurge_SvInit( self )
	self.sv.deepGroups = UnpackDeep( self.data and self.data.deep )
	for _, anchor in ipairs( self.sv.saved.anchors ) do
		if anchor.heart then return end
	end
	if #self.sv.deepGroups > 0 then
		AddHeartAnchor( self )
		self.storage:save( self.sv.saved )
	end
end

-- A pooled world used again (its anchor list is new: sv_startTrip)
function ZoneSurge_SvStartTrip( self )
	self.sv.saved.heartTaken = nil
	AddHeartAnchor( self )
end

-- A cell's first load this trip: supply pods by the crystals in it
function ZoneSurge_SvSpawnCell( self, cellX, cellY )
	if self.sv.saved.retired then return end
	local function pod( x, y, chance )
		if math.floor( x / 64 ) ~= cellX or math.floor( y / 64 ) ~= cellY or math.random() > chance then return end
		local ground = self:sv_terrainBelow( sm.vec3.new( x, y, 0 ) )
		if ground then self:sv_createPod( ground, false ) end
	end
	for _, group in ipairs( self.sv.deepGroups or {} ) do
		if group.kind == "heart" then
			for i = 1, DEEP_HEART_PODS do
				-- (either side of the anchor, on the open side)
				local a = math.rad( group.yaw + ( i % 2 == 0 and 1 or -1 ) * ( 14 + 12 * math.floor( ( i + 1 ) / 2 ) ) )
				pod( group.x + math.cos( a ) * ( DEEP_HEART_ANCHOR - 3 ), group.y + math.sin( a ) * ( DEEP_HEART_ANCHOR - 3 ), 1 )
			end
		elseif group.kind == "field" then
			-- (between two of its crystals, which stand every 60 degrees)
			local a = math.rad( group.yaw + 30 + 60 * ( group.seed % 6 ) )
			pod( group.x + math.cos( a ) * 14, group.y + math.sin( a ) * 14, DEEP_FIELD_POD_CHANCE )
		end
	end
end

-- Robots gather by the crystals
function ZoneSurge_SvEnemyChance( self, cellX, cellY, chance )
	if #( self.sv.deepGroups or {} ) == 0 then return chance end
	local middle = { x = ( cellX + 0.5 ) * 64, y = ( cellY + 0.5 ) * 64 }
	for _, group in ipairs( self.sv.deepGroups ) do
		if group.surge and Flat( group, middle ) < DEEP_ENEMY_NEAR.distance then return DEEP_ENEMY_NEAR.chance end
	end
	return DEEP_ENEMY_CHANCE
end

-- The pulse: whoever is inside the ring is hurt a little and pushed out
local function Strike( self, group )
	local middle = self:sv_terrainBelow( sm.vec3.new( group.x, group.y, 0 ) )
	if not middle then return end
	local function outwards( position )
		local away = sm.vec3.new( position.x - group.x, position.y - group.y, 0 ):safeNormalize( sm.vec3.new( 1, 0, 0 ) )
		return away + sm.vec3.new( 0, 0, 0.35 )
	end
	for _, player in ipairs( sm.player.getAllPlayers() ) do
		local character = player.character
		if character and sm.exists( character ) and character:getWorld() == self.world
			and Flat( character.worldPosition, group ) < group.surge and math.abs( character.worldPosition.z - middle.z ) < 15 then
			local seated = character:isSeated()
			-- ("scannerbot" damage doesn't throw you out of your seat)
			sm.event.sendToPlayer( player, "sv_e_receiveDamage", { damage = seated and SURGE_SEAT_DAMAGE or SURGE_DAMAGE, source = "scannerbot" } )
			if not seated then
				sm.physics.applyImpulse( character, outwards( character.worldPosition ) * ( SURGE_PUSH * character.mass ), true )
			end
		end
	end
	-- Cars too, driven or not (nothing breaks; single things, like an anchor put down, stay)
	local done = {}
	for _, body in ipairs( sm.physics.getSphereContacts( middle, group.surge, self.world ).bodies ) do
		if sm.exists( body ) and body:isDynamic() and not done[body:getCreationId()] then
			done[body:getCreationId()] = true
			local mass, shapes, chassis = 0, 0, nil
			for _, part in ipairs( body:getCreationBodies() ) do
				mass, shapes = mass + part.mass, shapes + #part:getShapes()
				if part:isDynamic() and ( not chassis or part.mass > chassis.mass ) then chassis = part end
			end
			if chassis and shapes > 3 and Flat( chassis.worldPosition, group ) < group.surge then
				sm.physics.applyImpulse( chassis, outwards( chassis.worldPosition ) * ( SURGE_PUSH * mass ), true )
			end
		end
	end
end

function ZoneSurge_SvUpdate( self )
	local groups = self.sv.deepGroups
	if not groups or #groups == 0 then return end
	local saved, tick = self.sv.saved, sm.game.getCurrentTick()
	if tick % 10 == 7 and not saved.heartTaken then
		for _, anchor in ipairs( saved.anchors ) do
			if anchor.heart and anchor.collected then
				saved.heartTaken = tick
				self.storage:save( saved )
				ZoneSurge_SvSync( self )
				sm.log.info( "[PacificScrap] The Heart's anchor was taken" )
			end
		end
	end
	for _, group in ipairs( groups ) do
		if group.surge then
			local phase, calm = Phase( group, saved.heartTaken, tick )
			if phase == calm + SURGE_CHARGE * 40 then
				for _, player in ipairs( sm.player.getAllPlayers() ) do
					local character = player.character
					if character and sm.exists( character ) and character:getWorld() == self.world and Flat( character.worldPosition, group ) < 120 then
						Strike( self, group )
						break
					end
				end
			end
		end
	end
end


-- Client ------------------------------------------------------------------------

local function Destroy( group )
	for _, effect in ipairs( group.effects or {} ) do
		if sm.exists( effect ) then effect:destroy() end
	end
	group.effects = nil
end

function ZoneSurge_ClDestroy( self )
	for _, group in ipairs( self.cl.surges or {} ) do Destroy( group ) end
	self.cl.surges = {}
end

function ZoneSurge_ClSet( self, data )
	ZoneSurge_ClDestroy( self )
	self.cl.heartTaken = data.heartTaken
	for _, group in ipairs( UnpackDeep( data.deep ) ) do
		if group.surge then self.cl.surges[#self.cl.surges + 1] = group end
	end
	-- (this world's sky and air; under the storm's and the fog's own)
	if AddWorldRenderSettings then
		AddWorldRenderSettings( self.world, DEEP_RENDER_SETTINGS, 0 )
	end
end

local function GroundAt( x, y )
	local hit, result = sm.physics.raycast( sm.vec3.new( x, y, 512 ), sm.vec3.new( x, y, -512 ), nil, sm.physics.filter.terrainSurface )
	return hit and result.pointWorld.z or nil
end

-- The ring's pieces, each on the ground where it is, the pulse, the lamp and
-- the hum. Nothing until the ground there has loaded.
local function Create( group )
	local middle = GroundAt( group.x, group.y )
	if not middle then return end
	group.effects, group.ring = {}, {}
	local count = RING_PARTS[group.surge] or 40
	for i = 1, count do
		local a = i / count * 2 * math.pi
		local x, y = group.x + math.cos( a ) * group.surge, group.y + math.sin( a ) * group.surge
		local effect = sm.effect.createEffect( "PacificScrap - GlowTeal" )
		effect:setPosition( sm.vec3.new( x, y, GroundAt( x, y ) or middle ) )
		effect:setRotation( sm.quat.angleAxis( a + math.pi * 0.5, sm.vec3.new( 0, 0, 1 ) ) )
		group.ring[i] = effect
		group.effects[i] = effect
	end
	group.length = math.pi * group.surge / count * 1.12 -- (half a piece's length, a little over)
	local position = sm.vec3.new( group.x, group.y, middle )
	group.dome = sm.effect.createEffect( "PacificScrap - SurgeDome" )
	group.dome:setPosition( position )
	group.lamp = sm.effect.createEffect( "PacificScrap - TouristGlow" )
	group.lamp:setPosition( position + sm.vec3.new( 0, 0, 5 ) )
	group.lamp:setParameter( "color", TEAL )
	group.lamp:setParameter( "radius", group.surge * 1.4 )
	group.hum = sm.effect.createEffect( "PacificScrap - GatewayHum" )
	group.hum:setPosition( position + sm.vec3.new( 0, 0, 2 ) )
	for _, effect in ipairs( { group.dome, group.lamp, group.hum } ) do group.effects[#group.effects + 1] = effect end
	for _, effect in ipairs( group.effects ) do
		if effect ~= group.dome and effect ~= group.hum then effect:start() end
	end
end

function ZoneSurge_ClUpdate( self, here )
	if not self.cl.surges or #self.cl.surges == 0 then return end
	local character = sm.localPlayer.getPlayer().character
	local eye = here and character and sm.exists( character ) and character.worldPosition
	local tick = sm.game.getServerTick()
	for _, group in ipairs( self.cl.surges ) do
		if not eye or Flat( eye, group ) > SHOW_DISTANCE then
			if group.effects then Destroy( group ) end
		elseif not group.effects then
			if tick % 20 == 0 then Create( group ) end
		else
			local phase, calm = Phase( group, self.cl.heartTaken, tick )
			local charge = SURGE_CHARGE * 40
			-- 0 at rest, rising to 1 while it charges, then sinking back
			local heat, pulse = 0, 0
			if phase >= calm + charge then
				local t = ( phase - calm - charge ) / ( SURGE_PULSE * 40 )
				heat, pulse = 1 - Smooth( t ), math.sin( math.min( t, 1 ) * math.pi )
			elseif phase >= calm then
				heat = Smooth( ( phase - calm ) / charge )
			end
			-- (moved only while it changes)
			if heat > 0 or group.lastHeat ~= heat then
				local thick, tall = 0.10 + 0.16 * heat, 0.22 + 2.4 * heat
				for _, effect in ipairs( group.ring ) do
					effect:setScale( sm.vec3.new( group.length, thick, tall ) * ( 1 / SPHERE_MESH_RADIUS ) )
				end
				group.lamp:setParameter( "intensity", 0.35 + 1.0 * heat + 1.2 * pulse )
				group.lastHeat = heat
			end
			if pulse > 0.02 then
				if not group.dome:isPlaying() then group.dome:start() end
				group.dome:setScale( sm.vec3.new( group.surge, group.surge, math.max( pulse, 0.05 ) * 9 ) * ( 1 / SPHERE_MESH_RADIUS ) )
			elseif group.dome:isPlaying() then
				group.dome:stopImmediate()
			end
			local humming = heat > 0
			if humming and not group.humming then group.hum:start() elseif group.humming and not humming then group.hum:stop() end
			group.humming = humming
		end
	end
end
