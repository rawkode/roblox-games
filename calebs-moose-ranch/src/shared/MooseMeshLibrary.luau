--!strict

-- Anatomical moose sculpt: cross-sections and recipes for every mesh on a moose.
-- Coordinates are studs at breed scale 1.0 with forward = -Z, up = +Y, right = +X.

local SculptKit = require(script.Parent.SculptKit)

type Surface = SculptKit.Surface
type Sculpt = SculptKit.Sculpt

local rad = math.rad

local function gauss(value: number, centre: number, width: number): number
	local d = (value - centre) / width
	return math.exp(-d * d)
end

-- =============================================================================
-- Surfaces
-- =============================================================================

-- Origin: barrel centre. Tall muscular hump at z = -0.95, sloping back to low hindquarters.
local BODY: Surface = {
	Axis = "Z",
	Rings = {
		{ -1.98, -0.06, 0.05, 0.05, 0.05 },
		{ -1.94, -0.06, 0.24, 0.26, 0.23 },
		{ -1.82, -0.04, 0.50, 0.52, 0.43 },
		{ -1.56, 0.00, 0.80, 0.76, 0.59, 1.8, 2 },
		{ -1.25, 0.02, 1.08, 0.90, 0.70, 1.6, 2 },
		{ -0.92, 0.02, 1.22, 0.95, 0.76, 1.5, 2 },
		{ -0.55, 0.02, 1.11, 0.93, 0.80, 1.55, 2 },
		{ -0.15, 0.00, 0.91, 0.90, 0.83, 1.8, 2 },
		{ 0.30, 0.00, 0.80, 0.83, 0.83, 2, 2 },
		{ 0.72, 0.02, 0.75, 0.74, 0.79, 2, 2 },
		{ 1.10, 0.04, 0.72, 0.66, 0.74, 2, 2 },
		{ 1.45, 0.06, 0.64, 0.60, 0.67 },
		{ 1.74, 0.06, 0.50, 0.50, 0.54 },
		{ 1.94, 0.05, 0.32, 0.34, 0.35 },
		{ 2.02, 0.04, 0.05, 0.05, 0.05 },
	},
	Bumps = {
		{ 0.30, -0.28, -1.82, 0.26, 0.05 }, -- brisket
		{ 0.66, 0.18, -1.12, 0.38, 0.06 }, -- shoulder blade
		{ 0.62, 0.34, 1.02, 0.22, 0.04 }, -- point of hip
	},
	Shade = function(p: Vector3): number
		local belly = math.clamp((-p.Y - 0.2) / 0.7, 0, 1)
		return 1 - 0.22 * belly - 0.05 * gauss(p.Z, -0.62, 0.18) - 0.05 * gauss(p.Z, 0.76, 0.18)
	end,
}

-- Origin: base-of-neck joint, spine up +Y, throat toward -Z, crest toward +Z
local NECK: Surface = {
	Axis = "Y",
	Rings = {
		{ -0.62, 0.00, 0.10, 0.10, 0.10 },
		{ -0.52, 0.00, 0.46, 0.52, 0.36 },
		{ -0.28, 0.00, 0.78, 0.76, 0.54 },
		{ 0.02, 0.00, 0.78, 0.78, 0.53, 2, 1.8 },
		{ 0.35, 0.00, 0.66, 0.70, 0.46, 2, 1.75 },
		{ 0.70, 0.00, 0.56, 0.60, 0.39, 2, 1.75 },
		{ 1.02, 0.01, 0.48, 0.50, 0.335, 2, 1.8 },
		{ 1.28, 0.03, 0.39, 0.41, 0.28, 2, 1.9 },
		{ 1.46, 0.05, 0.27, 0.30, 0.22 },
		{ 1.56, 0.06, 0.13, 0.16, 0.12 },
		{ 1.60, 0.06, 0.04, 0.04, 0.04 },
	},
	Shade = function(p: Vector3): number
		return 1 - 0.14 * math.clamp(-p.Z / 0.5, 0, 1)
	end,
}

-- Origin: centre of the skull. Long face with a broad, drooping, overhanging upper lip.
local HEAD: Surface = {
	Axis = "Z",
	Rings = {
		{ -1.50, -0.25, 0.04, 0.04, 0.04 },
		{ -1.47, -0.25, 0.14, 0.16, 0.17 },
		{ -1.38, -0.22, 0.24, 0.25, 0.265, 2.2, 2.2 },
		{ -1.22, -0.16, 0.30, 0.28, 0.305, 2.2, 2.2 },
		{ -1.02, -0.10, 0.31, 0.27, 0.295, 2.2, 2.1 },
		{ -0.78, -0.05, 0.28, 0.25, 0.250, 2.3, 2 },
		{ -0.52, -0.02, 0.275, 0.27, 0.245, 2.3, 1.9 },
		{ -0.26, 0.00, 0.31, 0.35, 0.285, 2.3, 1.8 },
		{ -0.02, 0.01, 0.335, 0.42, 0.320, 2.2, 1.9 },
		{ 0.20, 0.01, 0.335, 0.42, 0.310 },
		{ 0.40, 0.00, 0.30, 0.33, 0.260 },
		{ 0.55, 0.00, 0.20, 0.21, 0.170 },
		{ 0.62, 0.00, 0.04, 0.04, 0.04 },
	},
	Bumps = {
		{ 0.27, 0.17, -0.18, 0.11, 0.045 }, -- brow ridge
		{ 0.30, -0.16, 0.10, 0.20, 0.035 }, -- jowl
		{ 0.25, -0.14, -1.34, 0.10, 0.030 }, -- nostril flare
		{ 0.00, -0.46, -1.10, 0.13, 0.035 }, -- chin
	},
	Shade = function(p: Vector3): number
		local mouth = if p.Z < -0.98 then gauss(p.Y, -0.33 - (p.Z + 1.3) * 0.10, 0.03) * 0.42 else 0
		local cheekHollow = 0.12 * gauss(p.Z, -0.58, 0.18) * gauss(p.Y, -0.02, 0.14)
		return 1 - mouth - cheekHollow - 0.10 * math.clamp(-p.Y / 0.45, 0, 1)
	end,
}

-- Origin: hip joint
local FRONT_UPPER: Surface = {
	Axis = "Y",
	Rings = {
		{ -1.50, 0.00, 0.05, 0.05, 0.05 },
		{ -1.44, 0.00, 0.12, 0.12, 0.12 },
		{ -1.32, 0.01, 0.165, 0.15, 0.155 },
		{ -1.14, 0.00, 0.160, 0.165, 0.148 },
		{ -0.82, 0.00, 0.205, 0.215, 0.180 },
		{ -0.46, 0.00, 0.300, 0.330, 0.240 },
		{ -0.12, -0.02, 0.420, 0.460, 0.280 },
		{ 0.24, -0.04, 0.480, 0.520, 0.270 },
		{ 0.60, -0.06, 0.400, 0.440, 0.195 },
		{ 0.84, -0.08, 0.210, 0.230, 0.095 },
		{ 0.90, -0.08, 0.040, 0.040, 0.040 },
	},
	Shade = function(p: Vector3): number
		return 1 - 0.14 * math.clamp(-p.Y / 1.3, 0, 1)
	end,
}

-- Origin: hip joint. Stifle forward, gaskin sweeping back to the hock.
local HIND_UPPER: Surface = {
	Axis = "Y",
	Rings = {
		{ -1.32, -0.38, 0.05, 0.05, 0.05 },
		{ -1.26, -0.38, 0.12, 0.13, 0.11 },
		{ -1.11, -0.37, 0.155, 0.205, 0.145 },
		{ -0.94, -0.28, 0.185, 0.225, 0.155 },
		{ -0.69, -0.14, 0.265, 0.275, 0.205 },
		{ -0.42, -0.03, 0.400, 0.390, 0.260 },
		{ -0.10, 0.02, 0.510, 0.530, 0.300 },
		{ 0.22, 0.00, 0.510, 0.580, 0.285 },
		{ 0.52, -0.04, 0.390, 0.480, 0.200 },
		{ 0.74, -0.08, 0.200, 0.240, 0.090 },
		{ 0.80, -0.08, 0.040, 0.040, 0.040 },
	},
	Shade = function(p: Vector3): number
		return 1 - 0.14 * math.clamp(-p.Y / 1.1, 0, 1)
	end,
}

local function cannonShade(p: Vector3): number
	return 1 - 0.14 * math.clamp((p.Z - 0.03) / 0.12, 0, 1)
end

-- Cannon, fetlock and pastern below a joint `height` above the ground
local function lowerLeg(height: number, joint: { { number } }): Surface
	local rings = {
		{ 0.08 - height, 0.12, 0.10, 0.10, 0.10 },
		{ 0.16 - height, 0.10, 0.130, 0.135, 0.140 },
		{ 0.25 - height, 0.05, 0.108, 0.130, 0.115 },
		{ 0.34 - height, 0.01, 0.118, 0.160, 0.128 },
		{ 0.43 - height, 0.00, 0.128, 0.172, 0.135 },
		{ 0.60 - height, 0.00, 0.104, 0.142, 0.108 },
	}
	for _, ring in joint do
		table.insert(rings, ring)
	end
	return { Axis = "Y", Rings = rings, Shade = cannonShade }
end

local FRONT_KNEE_HEIGHT, HIND_HOCK_HEIGHT = 1.42, 1.62

local FRONT_LOWER = lowerLeg(FRONT_KNEE_HEIGHT, {
	{ -0.34, 0.00, 0.108, 0.142, 0.110 },
	{ -0.14, 0.00, 0.155, 0.155, 0.142 },
	{ 0.02, 0.01, 0.180, 0.160, 0.165 },
	{ 0.13, 0.01, 0.130, 0.120, 0.125 },
	{ 0.18, 0.01, 0.040, 0.040, 0.040 },
})

local HIND_LOWER = lowerLeg(HIND_HOCK_HEIGHT, {
	{ -0.46, 0.00, 0.110, 0.148, 0.112 },
	{ -0.18, 0.00, 0.140, 0.165, 0.135 },
	{ 0.01, 0.00, 0.160, 0.185, 0.146 },
	{ 0.14, 0.00, 0.110, 0.140, 0.105 },
	{ 0.21, 0.00, 0.040, 0.050, 0.040 },
})

-- =============================================================================
-- Recipes
-- =============================================================================

-- One pointed half of a cloven hoof with a flat sole. Origin: ground under the knee or hock.
local function buildToe(sculpt: Sculpt, side: number)
	SculptKit.Tube(sculpt, 5, 12, function(v, phi)
		local y = v * 0.28
		local taper = 1 - 0.30 * v
		local forward = math.max(0, -math.sin(phi))
		local x = math.cos(phi) * 0.105 * taper * (1 - 0.45 * forward * forward)
		local z = math.sin(phi) * (if math.sin(phi) < 0 then 0.30 - 0.12 * v else 0.17) * taper
		return Vector3.new(side * (0.108 - 0.02 * v) + x, y, z - 0.13), 0.80 + 0.20 * v
	end)
end

-- Antlers are modelled for either side; origin at the pedicle, +Y up, outward along `side`
local function palmPoint(side: number, u: number, v: number, lift: number): Vector3
	local w = v * 2 - 1
	local half = 0.10 + 0.46 * math.sin(math.min(1, 0.06 + u * 0.80) * math.pi * 0.62) ^ 1.2
	local scallop = if u > 0.5 then 0.05 * (u - 0.5) * 2 * math.cos(w * math.pi * 4) else 0
	local reach = u * (1.20 - 0.26 * w * w) + scallop
	-- Curls upward away from the skull and is cupped front to back
	local rise = 0.08 + 0.50 * reach ^ 1.8 + 0.16 * w * w * u
	return Vector3.new(side * (0.40 + reach), rise + lift, w * half + 0.14 * u)
end

local function buildBeam(side: number, length: number): (Sculpt) -> ()
	return function(sculpt: Sculpt)
		SculptKit.Limb(sculpt, {
			{ side * -0.08, -0.12, 0, 0.085 },
			{ side * 0.02, -0.02, 0, 0.105 },
			{ side * length * 0.5, 0.07, 0.01, 0.080 },
			{ side * length, 0.12, 0.02, 0.080, 0.095 },
			{ side * (length + 0.14), 0.15, 0.02, 0.035, 0.05 },
		}, 14, 10, 4)
	end
end

local function buildPalm(side: number): (Sculpt) -> ()
	return function(sculpt: Sculpt)
		SculptKit.Sheet(sculpt, 12, 19, function(u, v)
			return palmPoint(side, u, v, 0.045 - 0.030 * u)
		end, function(u, v)
			return palmPoint(side, u, v, -0.045 + 0.030 * u)
		end, function(u, v)
			return 0.88 + 0.12 * math.cos((v - 0.5) * 26 * (0.3 + u))
		end)
	end
end

local function addTine(
	sculpt: Sculpt,
	root: Vector3,
	direction: Vector3,
	length: number,
	radius: number
)
	local aim = direction.Unit
	local back, middle, tip = root - aim * 0.16, root + aim * length * 0.5, root + aim * length
	-- Tips sweep upward
	tip += Vector3.new(0, length * 0.16, 0)
	SculptKit.Limb(sculpt, {
		{ back.X, back.Y, back.Z, radius * 0.35 },
		{ root.X, root.Y, root.Z, radius * 0.9 },
		{ middle.X, middle.Y, middle.Z, radius * 0.68 },
		{ tip.X, tip.Y, tip.Z, 0.010 },
	}, 6, 6)
end

-- Points along the palm's outer rim. Odd and even tines are separate meshes so that
-- multi-coloured finishes can alternate.
local function buildRimTines(
	side: number,
	parity: number,
	count: number,
	size: number
): (Sculpt) -> ()
	return function(sculpt: Sculpt)
		for i = 1, count do
			if i % 2 ~= parity then
				continue
			end
			local v = 0.04 + 0.92 * (i - 1) / (count - 1)
			local w = v * 2 - 1
			local root = palmPoint(side, 0.95, v, 0)
			local length = size * (0.30 + 0.14 * math.cos(w * 1.4))
			addTine(
				sculpt,
				root,
				Vector3.new(side * (0.80 - 0.35 * math.abs(w)), 0.85, w * 0.75),
				length,
				0.062
			)
		end
	end
end

-- Forward-reaching brow fork
local function buildBrowTines(side: number, size: number): (Sculpt) -> ()
	return function(sculpt: Sculpt)
		addTine(
			sculpt,
			Vector3.new(side * 0.34, 0.11, -0.04),
			Vector3.new(side * 0.20, 0.30, -1),
			0.62 * size,
			0.07
		)
		addTine(
			sculpt,
			Vector3.new(side * 0.56, 0.17, -0.14),
			Vector3.new(side * 0.55, 0.45, -1),
			0.50 * size,
			0.06
		)
	end
end

local function buildForkBeam(side: number): (Sculpt) -> ()
	return function(sculpt: Sculpt)
		SculptKit.Limb(sculpt, {
			{ side * 0.36, 0.10, 0.02, 0.07 },
			{ side * 0.66, 0.20, 0.05, 0.085 },
			{ side * 0.96, 0.44, 0.08, 0.075 },
			{ side * 1.12, 0.82, 0.08, 0.050 },
			{ side * 1.16, 1.16, 0.04, 0.010 },
		}, 18, 10, 4)
	end
end

local function buildForkTines(side: number): (Sculpt) -> ()
	return function(sculpt: Sculpt)
		addTine(
			sculpt,
			Vector3.new(side * 0.86, 0.34, 0.06),
			Vector3.new(side * 0.15, 0.9, -0.55),
			0.56,
			0.06
		)
		addTine(
			sculpt,
			Vector3.new(side * 1.04, 0.60, 0.08),
			Vector3.new(side * 0.45, 0.8, 0.50),
			0.48,
			0.055
		)
	end
end

local function buildBud(side: number): (Sculpt) -> ()
	return function(sculpt: Sculpt)
		SculptKit.Limb(sculpt, {
			{ side * 0.20, 0.06, 0.01, 0.10 },
			{ side * 0.34, 0.16, 0.00, 0.135 },
			{ side * 0.42, 0.36, -0.02, 0.135 },
			{ side * 0.46, 0.56, -0.04, 0.095 },
			{ side * 0.46, 0.64, -0.04, 0.02 },
		}, 14, 12)
	end
end

local function buildEar(outer: boolean): (Sculpt) -> ()
	-- Curled leaf, open toward -Z. Origin: base of the ear.
	return function(sculpt: Sculpt)
		local height = if outer then 0.66 else 0.56
		local function wall(radiusScale: number, push: number): (number, number) -> Vector3
			return function(v: number, w: number): Vector3
				local leaf = math.max(0.06, math.sin(math.pi * (0.24 + 0.76 * v)) ^ 0.75)
				local radius = 0.155 * leaf * radiusScale
				local wrap = rad(125 - 45 * v)
				local a = (w * 2 - 1) * wrap
				return Vector3.new(
					math.sin(a) * radius,
					v * height + (if outer then 0 else 0.03),
					math.cos(a) * radius * 0.9 + push - 0.05 * v * v
				)
			end
		end
		local skin, lining = if outer then 1.0 else 0.80, if outer then 0.82 else 0.70
		SculptKit.Sheet(sculpt, 8, 9, wall(skin, 0), wall(lining, if outer then -0.008 else -0.012))
	end
end

local function buildBodyPatches(spots: { { number } }, lift: number, wobble: number): (Sculpt) -> ()
	return function(sculpt: Sculpt)
		for i, s in spots do
			SculptKit.Patch(sculpt, BODY, s[1], rad(s[2]), s[3], rad(s[4]), lift, wobble, i)
		end
	end
end

-- Even, repeatable scatter over both flanks: { z, angle, radius along, radius angle }
local function scatter(
	count: number,
	z0: number,
	z1: number,
	low: number,
	high: number,
	size: number
): { { number } }
	local spots = table.create(count * 2)
	for i = 1, count do
		local u, v = (i * 0.7548777) % 1, (i * 0.5698403) % 1
		local angle = low + (high - low) * v
		local radius = size * (0.7 + 0.6 * ((i * 0.3819) % 1))
		local z = z0 + (z1 - z0) * u
		table.insert(spots, { z, angle, radius, radius * 76 })
		table.insert(spots, { z + 0.05, 180 - angle + 6, radius, radius * 76 })
	end
	return spots
end

local function buildFlap(side: number): (Sculpt) -> ()
	return function(sculpt: Sculpt)
		local function at(lift: number): (number, number) -> Vector3
			return function(v: number, w: number): Vector3
				local half = 0.34
					* math.sqrt(math.max(0.02, 1 - math.max(0, (v - 0.55) / 0.46) ^ 2))
				local along = 0.10 - 0.10 * v + (w * 2 - 1) * half
				local angle = rad(58 - 66 * v)
				return SculptKit.Point(
					BODY,
					along,
					if side > 0 then angle else math.pi - angle,
					lift
				)
			end
		end
		SculptKit.Sheet(sculpt, 10, 8, at(0.10), at(0.055))
	end
end

local function buildStrap(
	surface: Surface,
	side: number,
	points: { { number } },
	width: number,
	height: number
): (Sculpt) -> ()
	return function(sculpt: Sculpt)
		local path = table.create(#points)
		for i, p in points do
			local angle = rad(p[2])
			path[i] = { p[1], if side > 0 then angle else math.pi - angle, width, height }
		end
		SculptKit.Ribbon(sculpt, surface, path, 18, 8)
	end
end

local function drape(
	surface: Surface,
	z0: number,
	z1: number,
	halfAngle: number,
	outer: number,
	inner: number,
	rows: number,
	cols: number
): (Sculpt) -> ()
	return function(sculpt: Sculpt)
		local function at(lift: number): (number, number) -> Vector3
			return function(u: number, v: number): Vector3
				return SculptKit.Point(
					surface,
					z0 + (z1 - z0) * u,
					rad(90 + halfAngle * (1 - 2 * v)),
					lift
				)
			end
		end
		SculptKit.Sheet(sculpt, rows, cols, at(outer), at(inner))
	end
end

local CHEEK_STRAP = {
	{ 0.24, 66 },
	{ 0.17, 22 },
	{ 0.00, -14 },
	{ -0.34, -24 },
	{ -0.74, -20 },
	{ -1.06, -22 },
}

local recipes: { SculptKit.Recipe } = {
	{
		Name = "Body",
		Build = function(sculpt)
			SculptKit.Skin(sculpt, BODY, 32, 24)
		end,
	},
	{
		Name = "Neck",
		Build = function(sculpt)
			SculptKit.Skin(sculpt, NECK, 16, 20)
		end,
	},
	{
		Name = "Head",
		Build = function(sculpt)
			SculptKit.Skin(sculpt, HEAD, 28, 22)
		end,
	},
	{
		Name = "Muzzle",
		Build = function(sculpt)
			SculptKit.Band(sculpt, HEAD, -1.495, -0.96, 0.006, 9, 22)
		end,
	},
	{
		Name = "Orb",
		Build = function(sculpt)
			SculptKit.Tube(sculpt, 7, 10, function(v, phi)
				local a = math.pi * (0.04 + 0.92 * v)
				return Vector3.new(
					math.cos(phi) * math.sin(a),
					math.cos(a),
					math.sin(phi) * math.sin(a)
				) * 0.5,
					1
			end)
		end,
	},
	{ Name = "Ear", Build = buildEar(true) },
	{ Name = "EarLining", Build = buildEar(false) },
	{
		Name = "FrontUpperLeg",
		Build = function(sculpt)
			SculptKit.Skin(sculpt, FRONT_UPPER, 16, 14)
		end,
	},
	{
		Name = "HindUpperLeg",
		Build = function(sculpt)
			SculptKit.Skin(sculpt, HIND_UPPER, 16, 14)
		end,
	},
	{
		Name = "FrontLowerLeg",
		Build = function(sculpt)
			SculptKit.Skin(sculpt, FRONT_LOWER, 17, 12)
		end,
	},
	{
		Name = "HindLowerLeg",
		Build = function(sculpt)
			SculptKit.Skin(sculpt, HIND_LOWER, 17, 12)
		end,
	},
	{
		Name = "Hoof",
		Build = function(sculpt)
			buildToe(sculpt, -1)
			buildToe(sculpt, 1)
		end,
	},
	{
		Name = "FrontSock",
		Build = function(sculpt)
			SculptKit.Band(sculpt, FRONT_LOWER, -1.33, -0.30, 0.008, 12, 14)
		end,
	},
	{
		Name = "HindSock",
		Build = function(sculpt)
			SculptKit.Band(sculpt, HIND_LOWER, -1.53, -0.42, 0.008, 12, 14)
		end,
	},
	{
		-- Long hair spilling from the fetlock over the hoof. Origin: ground under the joint.
		Name = "Feather",
		Build = function(sculpt)
			for i = 0, 8 do
				local a = rad(-20 + i * 27.5)
				local x, z = math.cos(a), math.sin(a)
				local drop = if i % 2 == 0 then 0.06 else 0.11
				SculptKit.Limb(sculpt, {
					{ x * 0.08, 0.66, z * 0.09 + 0.02, 0.05 },
					{ x * 0.11, 0.46, z * 0.13 + 0.01, 0.075, 0.07 },
					{ x * 0.18, 0.24, z * 0.21 - 0.05, 0.080, 0.06 },
					{ x * 0.24, drop, z * 0.28 - 0.08, 0.012 },
				}, 5, 6, 2)
			end
		end,
	},
	{
		-- Bristly ridge of long guard hair over the hump
		Name = "HumpRuff",
		Build = function(sculpt)
			for i, lean in { -16, 16, 0 } do
				SculptKit.Ribbon(sculpt, BODY, {
					{ -1.62, rad(90 + lean * 0.6), 0.04, 0.02 },
					{ -1.30, rad(90 + lean), 0.15, 0.065 },
					{ -0.85, rad(90 + lean * 1.1), 0.18, 0.085 },
					{ -0.35, rad(90 + lean), 0.14, 0.060 },
					{ 0.10 + i * 0.08, rad(90 + lean * 0.4), 0.02, 0.012 },
				}, 12, 12, 4)
			end
		end,
	},
	{
		Name = "NeckRuff",
		Build = function(sculpt)
			for _, lean in { -20, 20, 0 } do
				SculptKit.Ribbon(sculpt, NECK, {
					{ 1.42, rad(-90 + lean * 0.5), 0.05, 0.02 },
					{ 1.05, rad(-90 + lean), 0.12, 0.060 },
					{ 0.55, rad(-90 + lean), 0.15, 0.070 },
					{ 0.10, rad(-90 + lean * 0.8), 0.14, 0.050 },
					{ -0.25, rad(-90 + lean * 0.5), 0.04, 0.015 },
				}, 11, 12, 4)
			end
		end,
	},
	{
		-- The dewlap hanging from the throat. Origin: where it meets the neck, -Y straight down.
		Name = "Bell",
		Build = function(sculpt)
			SculptKit.Limb(sculpt, {
				{ 0, 0.22, 0.02, 0.10, 0.22 },
				{ 0, 0.00, 0.00, 0.13, 0.24 },
				{ 0, -0.26, -0.01, 0.12, 0.19 },
				{ 0, -0.52, 0.00, 0.10, 0.13 },
				{ 0, -0.78, 0.02, 0.07, 0.08 },
				{ 0, -0.98, 0.04, 0.012, 0.012 },
			}, 20, 14, 5)
		end,
	},
	{
		-- Short stubby tail. Origin: dock.
		Name = "Tail",
		Build = function(sculpt)
			SculptKit.Limb(sculpt, {
				{ 0, 0.06, -0.14, 0.09 },
				{ 0, 0.00, 0.04, 0.13, 0.11 },
				{ 0, -0.22, 0.12, 0.15, 0.11 },
				{ 0, -0.44, 0.13, 0.10, 0.08 },
				{ 0, -0.58, 0.12, 0.015, 0.015 },
			}, 14, 14, 5)
		end,
	},
	{
		-- Unit flight feather: quill root at the origin, tip one stud toward +Z
		Name = "WingFeather",
		Build = function(sculpt)
			SculptKit.Tube(sculpt, 6, 6, function(v, phi)
				local width = 0.5
					* math.min(1, 0.22 + v * 3)
					* math.sqrt(math.max(0.004, 1 - v ^ 5))
				local x = math.cos(phi) * width
				local camber = 0.10 * math.sin(v * math.pi) - 0.5 * x * x
				local vane = 0.10 * (1 - 0.6 * v)
				return Vector3.new(x, camber + math.sin(phi) * vane, v),
					0.90 + 0.10 * math.cos(x * 34 + v * 22)
			end)
		end,
	},
	{ Name = "SaddlePad", Build = drape(BODY, -0.46, 0.84, 62, 0.045, 0.012, 10, 17) },
	{ Name = "SaddlePadTrim", Build = drape(BODY, -0.50, 0.88, 65, 0.034, 0.010, 10, 17) },
	{
		-- Raised pommel, scooped seat and high cantle
		Name = "Saddle",
		Build = function(sculpt)
			local function outline(u: number, v: number): (number, number)
				local edge = math.abs(1 - 2 * v)
				local waist = 1 - 0.26 * gauss(u, 0.45, 0.22)
				local z = (-0.28 + 1.02 * u) * (1 - 0.14 * edge * edge)
				return z, rad(90 + 46 * waist * (1 - 2 * v))
			end
			SculptKit.Sheet(sculpt, 13, 13, function(u, v)
				local z, angle = outline(u, v)
				local crown = math.cos((v - 0.5) * math.pi)
				local rise = 0.10 * gauss(u, 0.08, 0.13) + 0.28 * gauss(u, 0.95, 0.15)
				return SculptKit.Point(BODY, z, angle, 0.105 + (0.05 + rise) * crown)
			end, function(u, v)
				local z, angle = outline(u, v)
				return SculptKit.Point(BODY, z, angle, 0.04)
			end)
		end,
	},
	{ Name = "SaddleFlapL", Build = buildFlap(-1) },
	{ Name = "SaddleFlapR", Build = buildFlap(1) },
	{
		Name = "Girth",
		Build = function(sculpt)
			SculptKit.Band(sculpt, BODY, -0.30, -0.12, 0.028, 4, 28)
		end,
	},
	{
		Name = "StirrupIron",
		Build = function(sculpt)
			SculptKit.Loop(sculpt, 0.14, 0.12, 0.022, 2.8)
		end,
	},
	{
		Name = "BitRing",
		Build = function(sculpt)
			SculptKit.Loop(sculpt, 0.065, 0.065, 0.014, 2)
		end,
	},
	{
		Name = "Noseband",
		Build = function(sculpt)
			SculptKit.Band(sculpt, HEAD, -0.80, -0.71, 0.018, 3, 26)
		end,
	},
	{ Name = "Browband", Build = drape(HEAD, 0.08, 0.15, 62, 0.022, -0.02, 4, 17) },
	{ Name = "Crownpiece", Build = drape(HEAD, 0.22, 0.29, 34, 0.022, -0.02, 4, 11) },
	{ Name = "CheekStrapL", Build = buildStrap(HEAD, -1, CHEEK_STRAP, 0.032, 0.018) },
	{ Name = "CheekStrapR", Build = buildStrap(HEAD, 1, CHEEK_STRAP, 0.032, 0.018) },
	{
		Name = "Blaze",
		Build = function(sculpt)
			SculptKit.Ribbon(sculpt, HEAD, {
				{ 0.16, rad(90), 0.02, 0.012 },
				{ 0.04, rad(90), 0.085, 0.014 },
				{ -0.30, rad(90), 0.075, 0.014 },
				{ -0.76, rad(91), 0.065, 0.014 },
				{ -1.10, rad(88), 0.095, 0.022 },
				{ -1.28, rad(88), 0.085, 0.022 },
				{ -1.40, rad(88), 0.02, 0.018 },
			}, 24, 10)
		end,
	},
	{
		Name = "WoodlandPatches",
		Build = buildBodyPatches({
			{ -1.00, 24, 0.46, 40 },
			{ 0.66, 60, 0.50, 42 },
			{ -0.40, 166, 0.44, 42 },
			{ 1.08, 128, 0.44, 38 },
			{ 0.40, -22, 0.36, 26 },
		}, 0.010, 0.26),
	},
	{
		Name = "BirchSpots",
		Build = buildBodyPatches(scatter(13, -1.35, 1.75, -18, 74, 0.15), 0.008, 0.22),
	},
	{
		Name = "ShimmerMarks",
		Build = buildBodyPatches(scatter(18, -1.40, 1.75, 0, 76, 0.042), 0.014, 0.0),
	},
	{
		Name = "Dapples",
		Build = buildBodyPatches(scatter(20, -1.30, 1.75, -8, 74, 0.13), 0.005, 0.10),
	},
	{
		Name = "MudSplashes",
		Build = buildBodyPatches({
			{ -0.90, -38, 0.26, 20 },
			{ 0.30, -30, 0.34, 22 },
			{ 0.92, -14, 0.18, 16 },
			{ -0.55, 214, 0.32, 22 },
			{ 0.66, 208, 0.28, 24 },
			{ 1.30, 190, 0.15, 14 },
		}, 0.014, 0.34),
	},
	{
		Name = "Collar",
		Build = function(sculpt)
			SculptKit.Band(sculpt, NECK, 0.70, 0.83, 0.045, 4, 22)
		end,
	},
	{
		-- Soft-cornered leather pouch, one stud on each side
		Name = "Pouch",
		Build = function(sculpt)
			SculptKit.Skin(sculpt, {
				Axis = "Y",
				Rings = {
					{ -0.50, 0, 0.10, 0.10, 0.10, 3, 3 },
					{ -0.47, 0, 0.36, 0.36, 0.34, 4, 4 },
					{ -0.36, 0, 0.47, 0.47, 0.48, 5, 5 },
					{ 0.10, 0, 0.50, 0.50, 0.50, 5, 5 },
					{ 0.38, 0, 0.47, 0.47, 0.42, 5, 5 },
					{ 0.47, 0, 0.36, 0.36, 0.28, 4, 4 },
					{ 0.50, 0, 0.10, 0.10, 0.08, 3, 3 },
				},
			}, 9, 16)
		end,
	},
	{
		Name = "MudSock",
		Build = function(sculpt)
			SculptKit.Band(sculpt, FRONT_LOWER, -1.32, -0.88, 0.016, 8, 14)
		end,
	},
}

for _, side in { -1, 1 } do
	local tag = if side < 0 then "L" else "R"
	for name, build in
		{
			AntlerBeam = buildBeam(side, 0.44),
			AntlerPalm = buildPalm(side),
			AntlerBrow = buildBrowTines(side, 1),
			AntlerTinesA = buildRimTines(side, 1, 7, 1),
			AntlerTinesB = buildRimTines(side, 0, 7, 1),
			RoyalTinesA = buildRimTines(side, 1, 9, 1.4),
			RoyalTinesB = buildRimTines(side, 0, 9, 1.4),
			AntlerFork = buildForkBeam(side),
			AntlerForkTines = buildForkTines(side),
			AntlerBud = buildBud(side),
		}
	do
		table.insert(recipes, { Name = name .. tag, Build = build })
	end
end
-- Dictionary iteration order is unspecified; a fixed order keeps baking deterministic
table.sort(recipes, function(a, b)
	return a.Name < b.Name
end)

local MooseMeshLibrary = SculptKit.CreateLibrary(recipes)

local Anatomy = {
	-- Standing height of the hip joint at breed scale 1.0
	HIP_HEIGHT = 2.77,
	FRONT_KNEE_HEIGHT = FRONT_KNEE_HEIGHT,
	HIND_HOCK_HEIGHT = HIND_HOCK_HEIGHT,
	HIND_HOCK_SETBACK = 0.38,
}

return {
	Anatomy = Anatomy,
	MeshNames = MooseMeshLibrary.MeshNames,
	BuildMeshData = MooseMeshLibrary.BuildMeshData,
	ValidateMeshData = SculptKit.Validate,
	Preload = MooseMeshLibrary.Preload,
	IsAvailable = MooseMeshLibrary.IsAvailable,
	Place = MooseMeshLibrary.Place,
	SetRuntimeOverridesForTests = MooseMeshLibrary.SetRuntimeOverridesForTests,
	ResetForTests = MooseMeshLibrary.ResetForTests,
}
