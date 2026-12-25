-- The Deep Zone's look (docs/deep-zone.md): rocks and crystals in composed
-- groups, and where its glass ground glows.
--
-- The server picks where the groups stand when it makes a zone (PlaceDeep, from
-- ZoneLayout in layouts.lua) and puts only that in the world's data, packed in
-- a short text (PackDeep). The terrain script (terrain.lua) builds each group's
-- pieces from its seed, so every player gets the same rocks. The rocks are the
-- game's own models with our colours (Terrain/make_deep_rocks.py).
-- Loaded by layouts.lua and terrain.lua. How many, how big: DEEP_* in layouts.lua.

-- (the game's models are 4 units to a metre)
local MODEL_SCALE = 0.25
local DEEP_ROCK_COLOUR, DEEP_CRYSTAL_COLOUR = "30315cff", "38e0c8ff" -- (the same as in make_deep_rocks.py)

-- uuid: in Terrain/make_deep_rocks.py. radius: metres from its middle to its
-- side at scale 1. top: metres from its middle to its top (the standing ones)
DEEP_MODELS = {
	tall = { uuid = "0b0dd6a8-5d1c-4e0f-9a51-6b1f0c7e2a01", radius = 16, top = 27 },   -- a standing rock, 35 m
	thin = { uuid = "0b0dd6a8-5d1c-4e0f-9a51-6b1f0c7e2a02", radius = 12, top = 22 },   -- a thinner one, 29 m
	block = { uuid = "0b0dd6a8-5d1c-4e0f-9a51-6b1f0c7e2a03", radius = 21, top = 20 },  -- a wide one, 38 m
	island = { uuid = "0b0dd6a8-5d1c-4e0f-9a51-6b1f0c7e2a04", radius = 21 }, -- a hanging rock, 28 m
	slab = { uuid = "0b0dd6a8-5d1c-4e0f-9a51-6b1f0c7e2a05", radius = 23 },   -- a flat one, 10 m
	drop = { uuid = "0b0dd6a8-5d1c-4e0f-9a51-6b1f0c7e2a06", radius = 16 },   -- one pointing down, 40 m
	chip = { uuid = "0b0dd6a8-5d1c-4e0f-9a51-6b1f0c7e2a07", radius = 11 },   -- a small one, 18 m
	spire = { uuid = "0b0dd6a8-5d1c-4e0f-9a51-6b1f0c7e2a11", radius = 1.6, top = 6.5, crystal = true }, -- one crystal, 7 m
	cluster = { uuid = "0b0dd6a8-5d1c-4e0f-9a51-6b1f0c7e2a12", radius = 3, top = 7, crystal = true }, -- a few together, 7 m
}

-- Small random numbers of its own, from the group's seed: the same for every
-- player, whatever else rolls. r() is 0 to 1, r( a, b ) between a and b.
local function Roller( seed )
	local s = ( seed * 7919 + 104729 ) % 2147483647
	return function( a, b )
		s = ( s * 48271 ) % 2147483647
		local t = s / 2147483647
		return a and a + ( b - a ) * t or t
	end
end

-- The groups: one big shape, a middle one, a few small, never evenly spread.
-- piece( model, forward, side, height, scale, stretch, yaw, lean )
--   metres from the group's middle (height above the ground: under it if below
--   10, else it hangs), size, how much taller than wide, degrees
-- reach: metres from its middle that anything solid on the ground stands in
DEEP_GROUPS = {
	-- Over a road: a tall rock whose top has come off and hangs above it, a
	-- smaller one across, and a slab hanging high over the road between them
	-- (forward = along the road; nothing on the ground within 13 m of its middle)
	gate = { reach = 42, build = function( piece, r )
		piece( "tall", 0, 27, -3, 0.82, r( 1.25, 1.45 ), r( 0, 360 ), r( -4, -1 ) )
		piece( "chip", r( -2, 2 ), 28, r( 37, 40 ), 0.8, 1, r( 0, 360 ), r( 8, 16 ) )
		piece( "thin", r( -7, 7 ), -25, -3, 0.8, r( 0.95, 1.2 ), r( 0, 360 ), r( 1, 4 ) )
		-- (upside down: it bends down at its ends, an arch)
		piece( "slab", 0, -3, r( 42, 45 ), 0.85, 1.2, r( 0, 360 ), r( 172, 186 ) )
		piece( "chip", r( 26, 36 ), -34, r( 54, 62 ), 0.3, 1, r( 0, 360 ), r( -20, 20 ) )
		piece( "cluster", 6, 34, -0.8, 1.5, 1, r( 0, 360 ), 10 )
		piece( "spire", -9, 32, -0.6, 1.0, 1, r( 0, 360 ), 16 )
	end },
	-- A mesa that has let go of its top: one huge rock just above it, then
	-- smaller and smaller ones climbing away in a curve
	stair = { reach = 32, build = function( piece, r )
		piece( "block", 0, 0, 6, r( 1.15, 1.35 ), r( 0.85, 1.0 ), r( 0, 360 ), r( -5, 5 ) )
		piece( "thin", 21, -9, -4, 0.6, 1.1, r( 0, 360 ), r( 6, 12 ) )
		local turn, side = r( 0, 360 ), r() < 0.5 and -1 or 1
		piece( "drop", 4, 3, r( 82, 88 ), r( 1.05, 1.2 ), 0.85, r( 0, 360 ), r( 4, 10 ) )
		local d, h, size = 32, 84, 0.62
		for i = 1, 4 do
			local a = math.rad( turn + side * i * 27 )
			piece( i % 2 == 0 and "chip" or "island", math.cos( a ) * d, math.sin( a ) * d, h, size, 1, r( 0, 360 ), r( 10, 30 ) )
			d, h, size = d + 15 + i * 4, h + 10 + i * 4, size * 0.62
		end
		piece( "cluster", -24, 12, -1, 1.6, 1, r( 0, 360 ), 12 )
	end },
	-- A family of standing rocks, tall, middle and short, each with its own
	-- broken top hanging over it
	family = { reach = 44, build = function( piece, r )
		piece( "tall", 0, 0, -3, r( 0.85, 1.0 ), r( 1.4, 1.6 ), r( 0, 360 ), r( -4, 4 ) )
		piece( "chip", r( -3, 3 ), r( -3, 3 ), r( 58, 62 ), r( 0.95, 1.1 ), 1, r( 0, 360 ), r( 6, 18 ) )
		piece( "thin", 21, 9, -3, r( 0.8, 0.9 ), r( 1.2, 1.4 ), r( 0, 360 ), r( 3, 8 ) )
		piece( "chip", 24, 11, r( 38, 41 ), 0.5, 1, r( 0, 360 ), r( -20, 20 ) )
		piece( "thin", 34, 20, -3, r( 0.45, 0.55 ), 1.1, r( 0, 360 ), r( 8, 14 ) )
		piece( "island", -14, 16, r( 74, 84 ), 0.34, 1, r( 0, 360 ), r( -16, 16 ) )
	end },
	-- Hanging rocks alone, high up: nothing on the ground under them
	lone = { reach = 0, build = function( piece, r )
		local size = r( 0.7, 1.25 )
		piece( r() < 0.5 and "drop" or "island", 0, 0, r( 78, 108 ), size, 1, r( 0, 360 ), r( -10, 10 ) )
		local a = r( 0, 2 * math.pi )
		piece( "chip", math.cos( a ) * 34 * size, math.sin( a ) * 34 * size, r( 60, 84 ), size * 0.5, 1, r( 0, 360 ), r( -25, 25 ) )
		piece( "chip", math.cos( a + 0.5 ) * 50 * size, math.sin( a + 0.5 ) * 50 * size, r( 72, 96 ), size * 0.24, 1, r( 0, 360 ), r( -25, 25 ) )
	end },
	-- A crystal field, in the middle of a Surge (ZoneSurge.lua): they lean out
	-- from the biggest
	field = { reach = 16, build = function( piece, r )
		piece( "cluster", 0, 0, -1, r( 2.1, 2.5 ), 1, r( 0, 360 ), 0 )
		for i = 1, 6 do
			local a = i * 60 + r( -14, 14 )
			local d = r( 7, 11 )
			piece( i % 2 == 0 and "spire" or "cluster", math.cos( math.rad( a ) ) * d, math.sin( math.rad( a ) ) * d, -0.7, r( 0.7, 1.2 ), r( 1, 1.25 ), r( 0, 360 ), 18 )
		end
	end },
	-- The Heart: a crystal to be seen across the zone. Its tip has broken off
	-- and hangs above it; smaller ones lean away from its foot; rocks of very
	-- different sizes circle it on one tilted ring. (forward = towards the road:
	-- left open, that's where its anchor stands)
	heart = { reach = 30, build = function( piece, r )
		-- (its crown: three tall ones grown together, each leaning its own way)
		piece( "spire", 0, 0, -5, 6.6, 1.5, r( 0, 360 ), 3 )
		piece( "spire", -5, 6, -4, 5.0, 1.25, r( 0, 360 ), 13 )
		piece( "spire", -4, -7, -4, 4.2, 1.15, r( 0, 360 ), 17 )
		piece( "spire", 1, 1, r( 65, 67 ), 2.6, 1.15, r( 0, 360 ), 12 )
		piece( "chip", -5, -3, 74, 0.13, 1, r( 0, 360 ), 20 )
		piece( "spire", 3, 3, 86, 1.0, 1, r( 0, 360 ), 26 )
		-- (round its foot: clumps of small ones, thick at the back, none in front)
		for i, one in ipairs( { { 13, 3.2, 26 }, { 18, 1.9, 36 }, { 12, 3.6, 22 }, { 20, 1.5, 40 }, { 14, 3.0, 28 }, { 19, 2.1, 34 }, { 13, 2.6, 30 } } ) do
			local a = math.rad( ( { 78, 108, 140, 172, 204, 242, 280 } )[i] + r( -7, 7 ) )
			piece( i % 2 == 1 and "cluster" or "spire", math.cos( a ) * one[1], math.sin( a ) * one[1], -2, one[2], r( 1, 1.3 ), r( 0, 360 ), one[3] )
		end
		local turn = r( 0, 360 )
		for i, size in ipairs( { 0.95, 0.42, 0.16, 0.3, 0.12, 0.6, 0.2 } ) do
			local a = math.rad( turn + ( { 0, 34, 58, 130, 152, 215, 245 } )[i] )
			local d = r( 42, 48 )
			piece( ( { "drop", "chip", "chip", "island", "chip", "island", "chip" } )[i], math.cos( a ) * d, math.sin( a ) * d,
				( i == 1 and 66 or 52 ) + math.cos( a - math.rad( turn ) ) * 14, size, 1, r( 0, 360 ), r( 6, 28 ) )
		end
	end },
}

-- A group's pieces: { model, x, y (world metres), z (above the ground), scale,
-- stretch, yaw, lean, leanDir, hangs }
function DeepPieces( group )
	local list, r = {}, Roller( group.seed )
	local turn = math.rad( group.yaw or 0 )
	local c, s = math.cos( turn ), math.sin( turn )
	DEEP_GROUPS[group.kind].build( function( model, forward, side, height, scale, stretch, yaw, lean )
		list[#list + 1] = { model = model, x = group.x + forward * c - side * s, y = group.y + forward * s + side * c, z = height,
			scale = scale, stretch = stretch, yaw = yaw, lean = lean, leanDir = math.deg( math.atan2( side, forward ) ) + ( group.yaw or 0 ), hangs = height >= 10 }
	end, r )
	return list
end

-- { kind, x, y, yaw, seed, surge = radius or nil } lists to a short text and back
local KINDS = { "gate", "stair", "family", "lone", "field", "heart" }
function PackDeep( groups )
	local parts = {}
	for _, g in ipairs( groups ) do
		local kind
		for i, name in ipairs( KINDS ) do if name == g.kind then kind = i end end
		parts[#parts + 1] = string.format( "%d,%d,%d,%d,%d,%d", kind, g.x, g.y, g.yaw, g.seed, g.surge or 0 )
	end
	return table.concat( parts, ";" )
end

function UnpackDeep( text )
	local groups = {}
	for kind, x, y, yaw, seed, surge in ( text or "" ):gmatch( "(%d+),(-?%d+),(-?%d+),(-?%d+),(%d+),(%d+)" ) do
		surge = tonumber( surge )
		groups[#groups + 1] = { kind = KINDS[tonumber( kind )], x = tonumber( x ), y = tonumber( y ), yaw = tonumber( yaw ), seed = tonumber( seed ),
			surge = surge > 0 and surge or nil }
	end
	return groups
end

-- Where the Heart's anchor stands: this far from its middle, on the road's side
function DeepHeartSpot( group, distance )
	local a = math.rad( group.yaw )
	return group.x + math.cos( a ) * distance, group.y + math.sin( a ) * distance
end

-- Whether something of a group stands on the ground here (the Tourists, the
-- fixed anomalies: they look only at the terrain, so they could end up inside)
function DeepBlocked( groups, x, y, margin )
	for _, g in ipairs( groups or {} ) do
		local reach = math.max( DEEP_GROUPS[g.kind].reach, g.surge or 0 )
		local dx, dy = x - g.x, y - g.y
		if reach > 0 and dx * dx + dy * dy < ( reach + ( margin or 0 ) ) ^ 2 then return true end
	end
	return false
end


-- Whether none of a group's hanging rocks is over a cell that blocked( x, y ) says is taken
function DeepClearAbove( group, blocked )
	for _, p in ipairs( DeepPieces( group ) ) do
		if p.hangs then
			local r = DEEP_MODELS[p.model].radius * p.scale + 2
			for cy = math.floor( ( p.y - r ) / 64 ), math.floor( ( p.y + r ) / 64 ) do
				for cx = math.floor( ( p.x - r ) / 64 ), math.floor( ( p.x + r ) / 64 ) do
					if blocked( cx, cy ) then return false end
				end
			end
		end
	end
	return true
end


-- Terrain (terrain.lua) ----------------------------------------------------------

local CELL = 64
local VEIN_NEAR = 30 -- metres round a group the ground glows more
local s_text, s_groups, s_cells, s_near

local function Prepare( text )
	if s_text == text then return end
	s_text, s_groups, s_cells, s_near = text, UnpackDeep( text ), {}, {}
	for _, group in ipairs( s_groups ) do
		for _, piece in ipairs( DeepPieces( group ) ) do
			local key = math.floor( piece.x / CELL ) .. "," .. math.floor( piece.y / CELL )
			s_cells[key] = s_cells[key] or {}
			piece.group = group
			table.insert( s_cells[key], piece )
		end
	end
end

-- The groups whose glow reaches a cell (worked out once per cell)
local function NearCell( cx, cy )
	local key = ( cy + 512 ) * 1024 + cx + 512
	local near = s_near[key]
	if not near then
		near = {}
		for _, g in ipairs( s_groups ) do
			local reach = math.max( DEEP_GROUPS[g.kind].reach * 0.7, g.surge or 0 )
			if g.kind ~= "lone" then
				local dx = math.max( cx * CELL - g.x, 0, g.x - ( cx + 1 ) * CELL )
				local dy = math.max( cy * CELL - g.y, 0, g.y - ( cy + 1 ) * CELL )
				if dx * dx + dy * dy < ( reach + VEIN_NEAR ) ^ 2 then
					near[#near + 1] = { x = g.x, y = g.y, reach = reach, strength = g.surge and 1 or 0.55, surge = g.surge }
				end
			end
		end
		s_near[key] = near
	end
	return near
end

local function Smooth( t )
	t = math.max( math.min( t, 1 ), 0 )
	return t * t * ( 3 - 2 * t )
end

-- How much the ground glows here, 0 to 1: long winding streaks across the
-- glass, and thick round the crystals, so they lead to them
function DeepVeins( text, x, y, seed )
	Prepare( text )
	local n = sm.noise.perlinNoise2d( x / 120, y / 120, seed + 6011 ) + 0.35 * sm.noise.perlinNoise2d( x / 37, y / 37, seed + 6029 )
	-- (a streak runs where the noise crosses zero; patches where it doesn't reach)
	local streak = 1 - Smooth( ( math.abs( n ) - 0.02 ) / 0.13 )
	local where = Smooth( ( sm.noise.perlinNoise2d( x / 260, y / 260, seed + 6047 ) + 0.28 ) / 0.4 )
	local glow = streak * where * 0.95
	-- (round the groups it's broken up the same way, solid only close in)
	local broken = 0.35 + 0.65 * Smooth( 0.5 + 1.1 * sm.noise.perlinNoise2d( x / 17, y / 17, seed + 6053 ) )
	for _, g in ipairs( NearCell( math.floor( x / CELL ), math.floor( y / CELL ) ) ) do
		local dx, dy = x - g.x, y - g.y
		local d = math.sqrt( dx * dx + dy * dy )
		if d < g.reach + VEIN_NEAR then
			local near = Smooth( 1 - ( d - g.reach * 0.45 ) / ( g.reach * 0.55 + VEIN_NEAR ) )
			glow = math.max( glow, g.strength * near * ( near * near + ( 1 - near * near ) * broken ) )
		end
	end
	return glow
end

-- How much of the tile's own bumps is left here: none in a Surge's circle, so
-- its ring shows and you can walk or drive about in it
local LEVEL_BLEND = 12 -- metres outside the circle they come back over
function DeepBumps( text, x, y )
	Prepare( text )
	local left = 1
	for _, g in ipairs( NearCell( math.floor( x / CELL ), math.floor( y / CELL ) ) ) do
		if g.surge then
			local dx, dy = x - g.x, y - g.y
			left = math.min( left, Smooth( ( math.sqrt( dx * dx + dy * dy ) - g.surge ) / LEVEL_BLEND ) )
		end
	end
	return left
end

-- Trees and bushes don't grow where a group stands (nor in a Surge's circle)
function DeepClear( text, x, y )
	Prepare( text )
	for _, g in ipairs( s_groups ) do
		local reach = g.surge and g.surge + LEVEL_BLEND or DEEP_GROUPS[g.kind].reach * 0.8
		local dx, dy = x - g.x, y - g.y
		if g.kind ~= "gate" and dx * dx + dy * dy < reach * reach then return true end
	end
	return false
end

-- The rocks of one cell, as the terrain wants its assets. heightAt( x, y ): the
-- ground there. (The models are Y-up: stood up first, then turned, then leaned.)
function DeepAssetsInCell( text, cellX, cellY, heightAt )
	Prepare( text )
	local assets = {}
	for _, p in ipairs( s_cells[cellX .. "," .. cellY] or {} ) do
		local ground = heightAt( p.x, p.y )
		local stretch = p.stretch
		if not p.hangs then
			-- (on a slope: down to the lowest ground under it, so no side floats,
			-- and that much taller, so it still stands as high)
			local middle = ground
			-- (the thin crystals: just their foot)
			local r = DEEP_MODELS[p.model].radius * p.scale * ( DEEP_MODELS[p.model].crystal and 0.8 or 0.95 )
			for a = 0, 315, 45 do
				ground = math.min( ground, heightAt( p.x + math.cos( math.rad( a ) ) * r, p.y + math.sin( math.rad( a ) ) * r ) )
			end
			stretch = stretch + ( middle - ground ) / ( DEEP_MODELS[p.model].top * p.scale )
		else
			-- (never lower than over its group's middle: a road can climb under it)
			ground = math.max( ground, heightAt( p.group.x, p.group.y ) )
			-- (nor than over the highest ground right under it)
			local r = DEEP_MODELS[p.model].radius * p.scale * 0.8
			for a = 0, 270, 90 do
				ground = math.max( ground, heightAt( p.x + math.cos( math.rad( a ) ) * r, p.y + math.sin( math.rad( a ) ) * r ) )
			end
		end
		local lean = math.rad( p.leanDir )
		local scale = p.scale * MODEL_SCALE
		assets[#assets + 1] = {
			uuid = sm.uuid.new( DEEP_MODELS[p.model].uuid ),
			pos = sm.vec3.new( p.x - cellX * CELL, p.y - cellY * CELL, ground + p.z ),
			rot = sm.quat.angleAxis( math.rad( p.lean ), sm.vec3.new( -math.sin( lean ), math.cos( lean ), 0 ) )
				* sm.quat.angleAxis( math.rad( p.yaw ), sm.vec3.new( 0, 0, 1 ) )
				* sm.quat.angleAxis( math.rad( 90 ), sm.vec3.new( 1, 0, 0 ) ),
			scale = sm.vec3.new( scale, scale * stretch, scale ),
			colors = DEEP_MODELS[p.model].crystal and { rock = sm.color.new( DEEP_CRYSTAL_COLOUR ) } or { Color01 = sm.color.new( DEEP_ROCK_COLOUR ) }, tags = {},
		}
	end
	return assets
end
