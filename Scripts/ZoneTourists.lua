-- Tourists in the zone (what they do: Tourist.lua). The zone puts a group down
-- in some cells as they first load, more of them deeper and where the route
-- planner shows more anomalies.

TOURIST_UNIT_UUID = sm.uuid.new( "7c1d9e42-58ab-4c37-9f10-3b6e2a84d5c9" )

-- How a group stands: spots round the middle and which way each one faces
local GROUPS = {
	-- a ring, all looking in at nothing
	function( i, count )
		local angle = i / count * 2 * math.pi
		return math.cos( angle ) * 2.2, math.sin( angle ) * 2.2, angle + math.pi
	end,
	-- a queue
	function( i, count )
		return ( i - count / 2 ) * 1.4, 0, 0
	end,
	-- a crowd, all looking the same way
	function( i )
		return ( i % 3 ) * 1.7 + math.random() * 0.6, math.floor( i / 3 ) * 1.7 + math.random() * 0.6, math.pi * 0.5
	end,
	-- side by side, backs turned
	function( i, count )
		return ( i - count / 2 ) * 1.5, 0, math.pi * 0.5
	end,
}

function ZoneTourists_SvSpawnGroup( self, middle, count )
	count = count or math.random( TOURIST_GROUP_SIZE[1], TOURIST_GROUP_SIZE[2] )
	local shape = GROUPS[math.random( #GROUPS )]
	local turn = math.random() * 2 * math.pi
	local placed = 0
	for i = 1, count do
		local x, y, facing = shape( i, count )
		local spot = middle + sm.vec3.new( x * math.cos( turn ) - y * math.sin( turn ), x * math.sin( turn ) + y * math.cos( turn ), 0 )
		-- (the ground itself, so they can stand under trees, but not inside a rock or a bush)
		local ground = self:sv_terrainBelow( spot )
		local _, kind = self:sv_groundBelow( ( ground or spot ) + sm.vec3.new( 0, 0, 2 ), 3 )
		if ground and math.abs( ground.z - middle.z ) < 3 and kind == "terrainSurface" then
			-- (createUnit's yaw is from the +y axis, the angles here from +x)
			sm.unit.createUnit( TOURIST_UNIT_UUID, ground + sm.vec3.new( 0, 0, TOURIST_STAND_HEIGHT ), facing + turn - math.pi * 0.5 )
			placed = placed + 1
		end
	end
	return placed
end

-- A cell's first load this trip (ZoneWorld.sv_tripCell): maybe a group here
function ZoneTourists_SvSpawnCell( self, x, y )
	local trip = self:sv_trip()
	local _, tier = ZoneTierOf( trip.zone or trip.depth )
	local chance = ( TOURIST_CELL_CHANCE[tier] or 0 ) * ( 1 + TOURIST_ANOMALY_BONUS * ( trip.anomalies or 0 ) )
	if self.sv.saved.retired or ( self.data and self.data.landmark ) or math.random() > chance then return end
	local ground = self:sv_terrainBelow( sm.vec3.new( ( x + 0.2 + math.random() * 0.6 ) * 64, ( y + 0.2 + math.random() * 0.6 ) * 64, 0 ) )
	if not ground or DeepBlocked( self.sv.deepGroups, ground.x, ground.y, 6 ) then return end
	for _, player in ipairs( sm.player.getAllPlayers() ) do
		local character = player.character
		if character and sm.exists( character ) and character:getWorld() == self.world
			and ( character.worldPosition - ground ):length() < TOURIST_SAFE_DISTANCE then
			return
		end
	end
	local count = ZoneTourists_SvSpawnGroup( self, ground )
	sm.log.info( "[PacificScrap] Tourists (" .. count .. ") in cell", x, y )
end

-- /tourists: a group a little way ahead of the player
function ZoneTourists_SvSpawnNear( self, player )
	local character = player and player.character
	if not character or not sm.exists( character ) or character:getWorld() ~= self.world then return end
	local forward = sm.vec3.new( character.direction.x, character.direction.y, 0 ):safeNormalize( sm.vec3.new( 1, 0, 0 ) )
	local spot = character.worldPosition + forward * 18
	local count = ZoneTourists_SvSpawnGroup( self, self:sv_terrainBelow( spot ) or spot )
	sm.log.info( "[PacificScrap] /tourists:", count, "near", player.name )
end

-- Something thrown or shot landed in the zone: Tourists right by it are set
-- off; a glowstick draws in the ones further off
function ZoneTourists_SvProjectile( self, position, projectileUuid )
	local glowstick = projectileUuid == projectile_glowstick
	local radius = glowstick and TOURIST_LURE_DISTANCE or TOURIST_HIT_DISTANCE
	for _, unit in ipairs( sm.unit.getAllUnits( self.world ) ) do
		local character = unit.character
		if character and sm.exists( character ) and character:getCharacterType() == TOURIST_UNIT_UUID
			and ( character.worldPosition - position ):length() < radius then
			if glowstick then
				sm.event.sendToUnit( unit, "sv_e_lure", { position = position } )
			else
				sm.event.sendToUnit( unit, "sv_e_arm", { ticks = TOURIST_FUSE_TICKS } )
			end
		end
	end
end
