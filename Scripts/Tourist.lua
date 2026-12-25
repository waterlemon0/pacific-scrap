-- Tourists (Pacific Drive's): shop dummies dressed as mechanics that stand
-- about the zone in groups, a gas canister strapped to each one's chest.
-- They never move while anyone is looking. Look away and they may have changed
-- pose, or turned to face you; in the dark they come a little closer too
-- (never right up to you: TOURIST_KEEP_AWAY).
-- Go up to one and its canister glows red. Touch it, shoot it, or drive into
-- it and it ticks for a moment, then blows up, setting off the ones next to it.
-- Anything thrown or shot by a group sets it off from a safe distance; a
-- glowstick makes them all turn to look at it first.
--
-- TouristUnit (server) decides everything; TouristCharacter only shows it, so
-- everyone sees the same. The zone puts them down (ZoneTourists.lua). Settings
-- are the TOURIST_* values in layouts.lua.

dofile( "$SURVIVAL_DATA/Scripts/game/survival_loot.lua" )
dofile( "$CONTENT_DATA/Scripts/layouts.lua" )

local TOURIST_UNIT = sm.uuid.new( "7c1d9e42-58ab-4c37-9f10-3b6e2a84d5c9" )
local CANISTER = sm.uuid.new( "8d3b98de-c981-4f05-abfe-d22ee4781d33" ) -- (survival's small gas canister)

-- Poses: an animation of survival's mechanics held still at one moment
local POSES = {
	{ "idle", 0 },
	{ "idle", 0.5 },
	{ "emote_wave_loop", 0.25 },
	{ "emote_l_point_loop", 0.1 },
	{ "emote_r_point_loop", 0.1 },
	{ "emote_give_loop", 0.2 },
	{ "explain_loop", 0.6 },
	{ "emote_r_gesture_loop", 0.3 },
	{ "emote_inspectscreen", 0.8 },
	{ "emote_cheer_loop", 0.2 },
}

-- (the bones' x is up and y forward; the head's model has y up and z forward)
local HEAD_TURN = sm.quat.angleAxis( math.rad( -120 ), sm.vec3.new( 1, 1, 1 ):normalize() )
local CANISTER_TURN = sm.quat.angleAxis( math.rad( 90 ), sm.vec3.new( 0, 1, 0 ) )

local function Flat( v )
	return sm.vec3.new( v.x, v.y, 0 )
end

local function IsNight()
	local time = sm.game.getTimeOfDay() % 1
	return time < TOURIST_NIGHT[2] or time > TOURIST_NIGHT[1]
end


-- Unit (server) -------------------------------------------------------------------

TouristUnit = class( nil )

function TouristUnit.server_onCreate( self )
	-- (params: one that just moved closer, see sv_step)
	local moved = self.params or {}
	self.sv = { pose = moved.pose or math.random( #POSES ), near = false, seen = moved.pose ~= nil, nextMove = moved.nextMove or 0 }
	self.unit:setMovementType( "stand" )
end

-- What everyone sees: the pose, and whether it's glowing or about to blow
function TouristUnit.sv_show( self )
	local character = self.unit.character
	if character and sm.exists( character ) then
		sm.event.sendToCharacter( character, "sv_e_show", { pose = self.sv.pose, near = self.sv.near, armed = self.sv.blowAt ~= nil } )
	end
end

function TouristUnit.server_onFixedUpdate( self )
	local character = self.unit.character
	if self.sv.gone or not character or not sm.exists( character ) then return end
	local tick = sm.game.getCurrentTick()
	if not self.sv.shown then
		self.sv.shown = true
		self:sv_show()
	end
	if self.sv.blowAt then
		if tick >= self.sv.blowAt then self:sv_blow() end
		return
	end
	-- (each looks round four times a second, not all on the same tick: cheap)
	if ( tick + self.unit.id * 3 ) % 10 ~= 0 then return end
	local position = character.worldPosition
	local world = character:getWorld()
	local nearest, nearestDistance, watched
	for _, player in ipairs( sm.player.getAllPlayers() ) do
		local other = player.character
		if other and sm.exists( other ) and other:getWorld() == world then
			local toMe = position - other.worldPosition
			local distance = toMe:length()
			if not nearestDistance or distance < nearestDistance then
				nearest, nearestDistance = other, distance
			end
			-- (from a little behind them: the driving camera sits back there. Walls
			-- don't count, so it's never caught moving)
			local look = other.direction
			local fromCamera = toMe + look * 6
			if distance < 12 or ( distance < TOURIST_SEEN_DISTANCE and fromCamera:normalize():dot( look ) > TOURIST_SEEN_ANGLE ) then
				watched = true
			end
		end
	end
	if not nearest then return end
	-- Somebody on foot walked into it
	if nearestDistance < TOURIST_TOUCH_DISTANCE and not nearest:getLockingInteractable() then
		self:sv_arm( TOURIST_FUSE_TICKS )
		return
	end
	local near = nearestDistance < TOURIST_GLOW_DISTANCE
	if near ~= self.sv.near then
		self.sv.near = near
		self:sv_show()
	end
	if watched then
		self.sv.seen = true
	elseif self.sv.seen and tick >= self.sv.nextMove and nearestDistance < TOURIST_MOVE_DISTANCE then
		self.sv.nextMove = tick + math.random( TOURIST_MOVE_TICKS[1], TOURIST_MOVE_TICKS[2] )
		self:sv_shift( nearest, nearestDistance )
	end
end

-- Nobody's looking: a new pose, turned to whoever's nearest, and closer in the dark
function TouristUnit.sv_shift( self, target, distance )
	local character = self.unit.character
	local toTarget = Flat( target.worldPosition - character.worldPosition ):safeNormalize( sm.vec3.new( 0, 1, 0 ) )
	self.unit:setFacingDirection( toTarget )
	if math.random() < 0.5 then
		self.sv.pose = math.random( #POSES )
	end
	if IsNight() then
		local step = math.min( TOURIST_STEP[1] + math.random() * ( TOURIST_STEP[2] - TOURIST_STEP[1] ), distance - TOURIST_KEEP_AWAY )
		if step > 0.5 and self:sv_step( toTarget, step ) then return end
	end
	self:sv_show()
end

-- A little further on, if the way is clear and the ground's about level. A fixed
-- character can't be moved, so this one goes and the same one is put down there
-- (nobody's looking).
function TouristUnit.sv_step( self, direction, distance )
	local character = self.unit.character
	local from = character.worldPosition
	local by = direction * distance
	if sm.physics.raycast( from, from + direction * ( distance + 0.8 ), character ) then return false end
	local hit, result = sm.physics.raycast( from + by + sm.vec3.new( 0, 0, 1 ), from + by - sm.vec3.new( 0, 0, 3 ), character )
	if not hit or result.type ~= "terrainSurface" then return false end
	self.sv.gone = true
	local yaw = math.atan2( -direction.x, direction.y ) -- (from the +y axis)
	sm.unit.createUnit( TOURIST_UNIT, result.pointWorld + sm.vec3.new( 0, 0, TOURIST_STAND_HEIGHT ), yaw, { pose = self.sv.pose, nextMove = self.sv.nextMove } )
	self.unit:destroy()
	return true
end

-- Set off: ticks for this long, then blows up
function TouristUnit.sv_arm( self, ticks )
	if self.sv.gone or self.sv.blowAt then return end
	self.sv.blowAt = sm.game.getCurrentTick() + ticks
	self:sv_show()
end

function TouristUnit.sv_e_arm( self, params )
	self:sv_arm( params.ticks )
end

-- A glowstick landed by them: they all turn to it, then go off one by one
function TouristUnit.sv_e_lure( self, params )
	local character = self.unit.character
	if self.sv.gone or self.sv.blowAt or not character or not sm.exists( character ) then return end
	self.unit:setFacingDirection( Flat( params.position - character.worldPosition ):safeNormalize( sm.vec3.new( 0, 1, 0 ) ) )
	self:sv_arm( math.random( TOURIST_LURE_TICKS[1], TOURIST_LURE_TICKS[2] ) )
end

function TouristUnit.sv_blow( self )
	if self.sv.gone then return end
	self.sv.gone = true
	local character = self.unit.character
	local position = character.worldPosition
	for _, unit in ipairs( sm.unit.getAllUnits( character:getWorld() ) ) do
		local other = unit ~= self.unit and unit.character
		if other and sm.exists( other ) and other:getCharacterType() == TOURIST_UNIT
			and ( other.worldPosition - position ):length() < TOURIST_CHAIN_DISTANCE then
			sm.event.sendToUnit( unit, "sv_e_arm", { ticks = math.random( TOURIST_CHAIN_TICKS[1], TOURIST_CHAIN_TICKS[2] ) } )
		end
	end
	local loot = { { uuid = sm.uuid.new( "628b2d61-5ceb-43e9-8334-a4135566df7a" ), quantity = math.random( 2, 5 ) } } -- (plastic)
	if math.random() < TOURIST_CIRCUIT_CHANCE then
		loot[#loot + 1] = { uuid = sm.uuid.new( "f152e4df-bc40-44fb-8d20-3b3ff70cdfe3" ), quantity = 1 } -- (circuit board)
	end
	SpawnLoot( self.unit, loot )
	local blast = TOURIST_BLAST
	sm.physics.explode( position, blast.level, blast.radius, blast.pushRadius, blast.push, "PropaneTank - ExplosionSmall", nil, nil, nil, 0 )
	-- (people are hurt here: the blast itself only reaches as far as it breaks
	-- things. Sitting in a car, the car takes it)
	for _, player in ipairs( sm.player.getAllPlayers() ) do
		local other = player.character
		if other and sm.exists( other ) and other:getWorld() == character:getWorld() and not other:isSeated()
			and ( other.worldPosition - position ):length() < blast.damageRadius then
			sm.event.sendToPlayer( player, "sv_e_receiveDamage", { damage = blast.damage, source = "shock" } )
		end
	end
	self.unit:destroy()
end

function TouristUnit.server_onProjectile( self )
	self:sv_arm( TOURIST_FUSE_TICKS )
end

function TouristUnit.server_onMelee( self )
	self:sv_arm( TOURIST_FUSE_TICKS )
end

function TouristUnit.server_onExplosion( self )
	self:sv_arm( math.random( TOURIST_CHAIN_TICKS[1], TOURIST_CHAIN_TICKS[2] ) )
end

-- A car (or anything loose) bumping into it
function TouristUnit.server_onCollision( self, other )
	if self.sv.gone or self.sv.blowAt then return end
	if type( other ) == "Shape" and sm.exists( other ) and other.body:isDynamic() and other.body.velocity:length() > 0.5 then
		self:sv_arm( TOURIST_CAR_FUSE_TICKS )
	end
end


-- Character (client) ---------------------------------------------------------------

TouristCharacter = class( nil )

function TouristCharacter.server_onCreate( self )
	self.sv = {}
end

function TouristCharacter.sv_e_show( self, params )
	-- (its cell can unload in the same tick)
	if not self.character or not sm.exists( self.character ) then return end
	self.network:setClientData( params )
end

function TouristCharacter.client_onCreate( self )
	self.cl = { state = { pose = 1 }, beat = 0 }
end

function TouristCharacter.client_onClientDataUpdate( self, data )
	self.cl.state = data
end

function TouristCharacter.client_onGraphicsLoaded( self )
	self.cl.loaded = true
	self.cl.head = sm.effect.createEffect( "PacificScrap - TouristHead", self.character, "jnt_head" )
	self.cl.head:setOffsetPosition( TOURIST_HEAD_OFFSET )
	self.cl.head:setOffsetRotation( HEAD_TURN )
	self.cl.head:setScale( sm.vec3.new( 1.15, 1.15, 1.15 ) )
	self.cl.head:start()
	self.cl.canister = sm.effect.createEffect( "ShapeRenderable", self.character, "jnt_spine3" )
	self.cl.canister:setParameter( "uuid", CANISTER )
	self.cl.canister:setScale( sm.vec3.new( 0.13, 0.13, 0.13 ) )
	self.cl.canister:setOffsetPosition( TOURIST_CANISTER_OFFSET )
	self.cl.canister:setOffsetRotation( CANISTER_TURN )
	self.cl.canister:start()
	self.cl.glow = sm.effect.createEffect( "PacificScrap - TouristGlow", self.character, "jnt_spine3" )
	self.cl.glow:setOffsetPosition( TOURIST_GLOW_OFFSET )
end

function TouristCharacter.client_onGraphicsUnloaded( self )
	self.cl.loaded = false
	for _, name in ipairs( { "head", "canister", "glow" } ) do
		if self.cl[name] and sm.exists( self.cl[name] ) then self.cl[name]:destroy() end
		self.cl[name] = nil
	end
end

function TouristCharacter.client_onDestroy( self )
	self:client_onGraphicsUnloaded()
end

-- Held in its pose (every frame, or the game's own idle breathes through)
function TouristCharacter.client_onUpdate( self, dt )
	if not self.cl.loaded then return end
	local state = self.cl.state
	local pose = POSES[state.pose] or POSES[1]
	if self.cl.posed and self.cl.posed ~= pose[1] then
		self.character:updateAnimation( self.cl.posed, 0, 0 )
	end
	self.cl.posed = pose[1]
	self.character:updateAnimation( pose[1], pose[2], 1 )
	-- The warning: a steady red glow up close, flashing and ticking once it's set off
	local lit = state.near or state.armed
	if lit and not self.cl.glow:isPlaying() then
		self.cl.glow:start()
		self.cl.glow:setParameter( "intensity", TOURIST_GLOW[1] )
	elseif not lit and self.cl.glow:isPlaying() then
		self.cl.glow:stop()
	end
	if state.armed then
		self.cl.beat = self.cl.beat - dt
		if self.cl.beat <= 0 then
			self.cl.beat = 0.2
			self.cl.bright = not self.cl.bright
			self.cl.glow:setParameter( "intensity", self.cl.bright and TOURIST_GLOW[2] or 0.1 )
			if self.cl.bright then sm.effect.playEffect( "Button - On", self.character.worldPosition ) end
		end
	end
end
