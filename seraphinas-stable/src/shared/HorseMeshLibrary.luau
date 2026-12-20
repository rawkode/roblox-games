--!strict

-- Anatomical horse sculpt: cross-sections and recipes for every mesh on a horse.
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

-- Origin: barrel centre. Withers near z = -0.9, dipped back, croup near z = 1.3.
local BODY: Surface = {
	Axis = "Z",
	Rings = {
		{ -1.98, -0.04, 0.05, 0.05, 0.05 },
		{ -1.94, -0.04, 0.22, 0.24, 0.22 },
		{ -1.83, -0.03, 0.45, 0.46, 0.42 },
		{ -1.64, 0.00, 0.64, 0.62, 0.57 },
		{ -1.30, 0.04, 0.76, 0.77, 0.65, 1.9, 2.1 },
		{ -0.95, 0.04, 0.83, 0.83, 0.69, 1.7, 2.1 },
		{ -0.60, 0.02, 0.80, 0.83, 0.74, 1.8, 2.1 },
		{ -0.20, 0.00, 0.73, 0.82, 0.78, 2.1, 2.1 },
		{ 0.25, 0.00, 0.70, 0.79, 0.79, 2.2, 2.1 },
		{ 0.65, 0.02, 0.73, 0.73, 0.76, 2.2, 2.0 },
		{ 1.00, 0.06, 0.75, 0.68, 0.73, 2.1, 2.0 },
		{ 1.35, 0.10, 0.73, 0.65, 0.71, 2.1, 2.0 },
		{ 1.68, 0.12, 0.63, 0.60, 0.63 },
		{ 1.92, 0.12, 0.47, 0.50, 0.49 },
		{ 2.06, 0.10, 0.27, 0.30, 0.29 },
		{ 2.12, 0.09, 0.05, 0.05, 0.05 },
	},
	Bumps = {
		{ 0.28, -0.26, -1.84, 0.24, 0.05 }, -- pectorals
		{ 0.62, 0.16, -1.20, 0.34, 0.05 }, -- shoulder blade
		{ 0.62, 0.36, 0.98, 0.22, 0.035 }, -- point of hip
	},
	Shade = function(p: Vector3): number
		local belly = math.clamp((-p.Y - 0.25) / 0.6, 0, 1)
		return 1 - 0.20 * belly - 0.05 * gauss(p.Z, -0.78, 0.16) - 0.05 * gauss(p.Z, 0.72, 0.18)
	end,
}

-- Origin: base-of-neck joint, spine up +Y, throat toward -Z, crest toward +Z
local NECK: Surface = {
	Axis = "Y",
	Rings = {
		{ -0.62, 0.00, 0.10, 0.10, 0.10 },
		{ -0.52, 0.00, 0.42, 0.48, 0.34 },
		{ -0.28, 0.00, 0.74, 0.70, 0.52 },
		{ 0.02, 0.00, 0.75, 0.72, 0.50, 2, 1.7 },
		{ 0.35, 0.00, 0.60, 0.64, 0.42, 2, 1.65 },
		{ 0.70, 0.00, 0.45, 0.54, 0.35, 2, 1.65 },
		{ 1.05, 0.01, 0.38, 0.47, 0.30, 2, 1.7 },
		{ 1.38, 0.03, 0.34, 0.41, 0.265, 2, 1.8 },
		{ 1.62, 0.05, 0.28, 0.33, 0.23 },
		{ 1.78, 0.06, 0.15, 0.18, 0.14 },
		{ 1.84, 0.06, 0.04, 0.04, 0.04 },
	},
	Shade = function(p: Vector3): number
		return 1 - 0.12 * math.clamp(-p.Z / 0.5, 0, 1)
	end,
}

-- Origin: centre of the skull between the eyes and jaw. Poll at +Z, nose tip at -Z.
local HEAD: Surface = {
	Axis = "Z",
	Rings = {
		{ -1.26, -0.13, 0.03, 0.03, 0.03 },
		{ -1.23, -0.12, 0.10, 0.12, 0.12 },
		{ -1.14, -0.10, 0.165, 0.18, 0.18, 2.2, 2 },
		{ -1.02, -0.08, 0.195, 0.205, 0.205, 2.3, 2 },
		{ -0.86, -0.06, 0.20, 0.205, 0.19, 2.4, 2 },
		{ -0.64, -0.03, 0.23, 0.22, 0.205, 2.4, 1.9 },
		{ -0.42, 0.00, 0.28, 0.28, 0.255, 2.4, 1.8 },
		{ -0.22, 0.02, 0.325, 0.36, 0.305, 2.3, 1.8 },
		{ -0.02, 0.03, 0.35, 0.44, 0.325, 2.1, 1.9 },
		{ 0.18, 0.02, 0.355, 0.44, 0.31 },
		{ 0.38, 0.01, 0.31, 0.34, 0.255 },
		{ 0.53, 0.00, 0.20, 0.21, 0.17 },
		{ 0.60, 0.00, 0.04, 0.04, 0.04 },
	},
	Bumps = {
		{ 0.27, 0.19, -0.15, 0.11, 0.045 }, -- brow ridge
		{ 0.30, -0.16, 0.10, 0.20, 0.035 }, -- round jowl
		{ 0.17, -0.02, -1.10, 0.08, 0.035 }, -- nostril rim
		{ 0.00, -0.24, -1.12, 0.08, 0.02 }, -- chin
	},
	Shade = function(p: Vector3): number
		local mouth = if p.Z < -0.92
			then gauss(p.Y, -0.17 - (p.Z + 1.2) * 0.12, 0.028) * 0.45
			else 0
		local cheekHollow = 0.12 * gauss(p.Z, -0.45, 0.16) * gauss(p.Y, -0.02, 0.12)
		return 1 - mouth - cheekHollow - 0.10 * math.clamp(-p.Y / 0.45, 0, 1)
	end,
}

-- Origin: hip joint (elbow height is about y = -0.2)
local FRONT_UPPER: Surface = {
	Axis = "Y",
	Rings = {
		{ -1.52, 0.00, 0.05, 0.05, 0.05 },
		{ -1.46, 0.00, 0.12, 0.12, 0.12 },
		{ -1.34, 0.01, 0.165, 0.15, 0.155 },
		{ -1.16, 0.00, 0.160, 0.165, 0.150 },
		{ -0.84, 0.00, 0.205, 0.215, 0.180 },
		{ -0.48, 0.00, 0.290, 0.320, 0.235 },
		{ -0.15, -0.02, 0.400, 0.440, 0.265 },
		{ 0.20, -0.04, 0.460, 0.480, 0.250 },
		{ 0.52, -0.06, 0.380, 0.420, 0.180 },
		{ 0.74, -0.08, 0.200, 0.220, 0.090 },
		{ 0.80, -0.08, 0.040, 0.040, 0.040 },
	},
	Shade = function(p: Vector3): number
		return 1 - 0.12 * math.clamp(-p.Y / 1.3, 0, 1)
	end,
}

-- Origin: hip joint. Stifle forward, gaskin sweeping back to the hock.
local HIND_UPPER: Surface = {
	Axis = "Y",
	Rings = {
		{ -1.26, -0.38, 0.05, 0.05, 0.05 },
		{ -1.20, -0.38, 0.12, 0.13, 0.11 },
		{ -1.06, -0.37, 0.155, 0.215, 0.145 },
		{ -0.90, -0.28, 0.185, 0.225, 0.155 },
		{ -0.66, -0.14, 0.270, 0.280, 0.205 },
		{ -0.40, -0.03, 0.410, 0.400, 0.260 },
		{ -0.10, 0.02, 0.520, 0.540, 0.300 },
		{ 0.22, 0.00, 0.520, 0.600, 0.285 },
		{ 0.52, -0.04, 0.400, 0.500, 0.200 },
		{ 0.74, -0.08, 0.200, 0.240, 0.090 },
		{ 0.80, -0.08, 0.040, 0.040, 0.040 },
	},
	Shade = function(p: Vector3): number
		return 1 - 0.12 * math.clamp(-p.Y / 1.1, 0, 1)
	end,
}

local function cannonShade(p: Vector3): number
	return 1 - 0.14 * math.clamp((p.Z - 0.03) / 0.12, 0, 1)
end

-- Origin: carpus (front knee). The ground is FRONT_KNEE_HEIGHT below.
local FRONT_LOWER: Surface = {
	Axis = "Y",
	Rings = {
		{ -1.14, 0.12, 0.10, 0.10, 0.10 },
		{ -1.06, 0.10, 0.135, 0.140, 0.140 },
		{ -0.97, 0.05, 0.110, 0.135, 0.117 },
		{ -0.88, 0.01, 0.120, 0.165, 0.130 },
		{ -0.79, 0.00, 0.130, 0.180, 0.138 },
		{ -0.64, 0.00, 0.105, 0.145, 0.110 },
		{ -0.32, 0.00, 0.110, 0.145, 0.112 },
		{ -0.14, 0.00, 0.155, 0.155, 0.142 },
		{ 0.02, 0.01, 0.180, 0.160, 0.165 },
		{ 0.13, 0.01, 0.130, 0.120, 0.125 },
		{ 0.18, 0.01, 0.040, 0.040, 0.040 },
	},
	Shade = cannonShade,
}

-- Origin: hock. The ground is HIND_HOCK_HEIGHT below.
local HIND_LOWER: Surface = {
	Axis = "Y",
	Rings = {
		{ -1.42, 0.12, 0.10, 0.10, 0.10 },
		{ -1.34, 0.10, 0.135, 0.140, 0.140 },
		{ -1.25, 0.05, 0.110, 0.135, 0.117 },
		{ -1.16, 0.01, 0.120, 0.165, 0.130 },
		{ -1.07, 0.00, 0.130, 0.180, 0.138 },
		{ -0.90, 0.00, 0.108, 0.148, 0.110 },
		{ -0.44, 0.00, 0.112, 0.152, 0.114 },
		{ -0.18, 0.00, 0.140, 0.170, 0.135 },
		{ 0.01, 0.00, 0.160, 0.185, 0.146 },
		{ 0.14, 0.00, 0.110, 0.140, 0.105 },
		{ 0.21, 0.00, 0.040, 0.050, 0.040 },
	},
	Shade = cannonShade,
}

-- Origin: ground directly under the knee or hock
local HOOF: Surface = {
	Axis = "Y",
	Rings = {
		{ 0.00, 0.14, 0.255, 0.200, 0.225, 2, 2.4 },
		{ 0.02, 0.14, 0.255, 0.200, 0.225, 2, 2.4 },
		{ 0.15, 0.12, 0.205, 0.185, 0.195, 2, 2.2 },
		{ 0.24, 0.11, 0.170, 0.175, 0.170 },
		{ 0.27, 0.11, 0.155, 0.160, 0.155 },
		{ 0.29, 0.11, 0.080, 0.080, 0.080 },
	},
	Shade = function(p: Vector3): number
		return 0.82 + 0.18 * math.clamp(p.Y / 0.27, 0, 1) + 0.05 * math.sin(p.Y * 90)
	end,
}

-- =============================================================================
-- Recipes
-- =============================================================================

local MANE_LOCKS = 9
local MANE_TILT = rad(40)

local function buildManeLock(index: number): (Sculpt) -> ()
	return function(sculpt: Sculpt)
		local t = (index - 1) / (MANE_LOCKS - 1)
		local root = 1.62 - t * 1.66
		local length = 0.98 - 0.34 * t * t + (if index % 2 == 0 then 0.07 else 0)
		local crest = SculptKit.Interpolate(NECK.Rings, root, 4, 0)
			- SculptKit.Interpolate(NECK.Rings, root, 2, 0)
		local path = {
			{ root + 0.05, rad(-112), 0.06, 0.03 },
			{ root + 0.02, rad(-88), 0.14, 0.085 },
		}
		-- Gravity pulls each lock straight down while the neck itself leans forward
		for i, f in { 0.22, 0.45, 0.68, 0.88, 1.0 } do
			local s = f * length
			local along = root - math.cos(MANE_TILT) * s + math.sin(i * 1.9 + index) * 0.018
			local u = -crest + math.sin(MANE_TILT) * s
			table.insert(path, {
				along,
				SculptKit.AngleAtHeight(NECK, along, u, 1),
				({ 0.15, 0.145, 0.12, 0.07, 0.012 })[i],
				({ 0.085, 0.08, 0.065, 0.04, 0.012 })[i],
			})
		end
		SculptKit.Ribbon(sculpt, NECK, path, 14, 16, 3)
	end
end

local function buildEar(outer: boolean): (Sculpt) -> ()
	-- Curled leaf, open toward -Z. Origin: base of the ear.
	return function(sculpt: Sculpt)
		local height = if outer then 0.46 else 0.38
		local function wall(radiusScale: number, push: number): (number, number) -> Vector3
			return function(v: number, w: number): Vector3
				local leaf = math.max(0.06, math.sin(math.pi * (0.24 + 0.76 * v)) ^ 0.75)
				local radius = 0.115 * leaf * radiusScale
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
				local along = -0.10 - 0.10 * v + (w * 2 - 1) * half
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
	{ -0.30, -24 },
	{ -0.62, -20 },
	{ -0.90, -18 },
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
			SculptKit.Band(sculpt, HEAD, -1.255, -0.90, 0.006, 9, 22)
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
			SculptKit.Skin(sculpt, HOOF, 6, 16)
		end,
	},
	{
		Name = "FrontSock",
		Build = function(sculpt)
			SculptKit.Band(sculpt, FRONT_LOWER, -1.13, -0.46, 0.008, 12, 14)
		end,
	},
	{
		Name = "HindSock",
		Build = function(sculpt)
			SculptKit.Band(sculpt, HIND_LOWER, -1.41, -0.60, 0.008, 12, 14)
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
		-- Parted fringe falling between the ears onto the forehead
		Name = "Forelock",
		Build = function(sculpt)
			for i, lean in { -14, 10, -2 } do
				SculptKit.Ribbon(sculpt, HEAD, {
					{ 0.46, rad(90), 0.08, 0.05 },
					{ 0.28, rad(90 + lean * 0.5), 0.10, 0.07 },
					{ 0.04, rad(90 + lean), 0.085, 0.055 },
					{ -0.20 - i * 0.03, rad(90 + lean * 1.5), 0.05, 0.035 },
					{ -0.36 - i * 0.04, rad(90 + lean * 1.8), 0.010, 0.010 },
				}, 9, 10, 2)
			end
		end,
	},
	{
		-- Origin: dock of the tail
		Name = "Tail",
		Build = function(sculpt)
			SculptKit.Limb(sculpt, {
				{ 0, 0.06, -0.16, 0.08 },
				{ 0, 0.04, 0.06, 0.10 },
				{ 0, -0.22, 0.24, 0.14, 0.13 },
				{ 0, -0.70, 0.32, 0.20, 0.17 },
				{ 0, -1.25, 0.33, 0.22, 0.18 },
				{ 0, -1.80, 0.28, 0.16, 0.14 },
				{ 0.02, -2.25, 0.20, 0.02, 0.02 },
			}, 16, 18, 6)
		end,
	},
	{
		Name = "TailStrand",
		Build = function(sculpt)
			SculptKit.Limb(sculpt, {
				{ 0, 0.00, 0.08, 0.04 },
				{ 0.06, -0.26, 0.30, 0.09, 0.07 },
				{ 0.13, -0.75, 0.39, 0.13, 0.10 },
				{ 0.15, -1.30, 0.38, 0.12, 0.10 },
				{ 0.10, -1.78, 0.30, 0.07, 0.06 },
				{ 0.06, -2.10, 0.22, 0.012, 0.012 },
			}, 13, 12, 4)
		end,
	},
	{
		-- Origin: base of the horn
		Name = "Horn",
		Build = function(sculpt)
			SculptKit.Tube(sculpt, 32, 14, function(v, phi)
				local radius = 0.115 * (1 - v) + 0.008
				local groove = math.cos((phi + v * math.pi * 7) * 2)
				radius *= 1 + 0.10 * groove
				return Vector3.new(math.cos(phi) * radius, v * 1.30 - 0.06, math.sin(phi) * radius),
					0.88 + 0.12 * groove
			end)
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
	{ Name = "SaddlePad", Build = drape(BODY, -0.66, 0.62, 66, 0.045, 0.012, 10, 17) },
	{ Name = "SaddlePadTrim", Build = drape(BODY, -0.70, 0.66, 69, 0.034, 0.010, 10, 17) },
	{
		-- Raised pommel, scooped seat and high cantle
		Name = "Saddle",
		Build = function(sculpt)
			local function outline(u: number, v: number): (number, number)
				local edge = math.abs(1 - 2 * v)
				local waist = 1 - 0.26 * gauss(u, 0.45, 0.22)
				local z = (-0.48 + 1.02 * u) * (1 - 0.14 * edge * edge)
				return z, rad(90 + 46 * waist * (1 - 2 * v))
			end
			SculptKit.Sheet(sculpt, 13, 13, function(u, v)
				local z, angle = outline(u, v)
				local crown = math.cos((v - 0.5) * math.pi)
				local rise = 0.19 * gauss(u, 0.08, 0.13) + 0.26 * gauss(u, 0.95, 0.15)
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
			SculptKit.Band(sculpt, BODY, -0.52, -0.34, 0.028, 4, 28)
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
			SculptKit.Band(sculpt, HEAD, -0.68, -0.60, 0.018, 3, 26)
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
				{ -0.22, rad(90), 0.075, 0.014 },
				{ -0.60, rad(91), 0.060, 0.014 },
				{ -0.92, rad(88), 0.080, 0.022 },
				{ -1.08, rad(88), 0.085, 0.022 },
				{ -1.18, rad(88), 0.03, 0.020 },
			}, 24, 10)
		end,
	},
	{
		Name = "PintoPatches",
		Build = buildBodyPatches({
			{ -0.98, 28, 0.46, 46 },
			{ 0.62, 62, 0.50, 44 },
			{ -0.35, 168, 0.42, 48 },
			{ 1.10, 128, 0.46, 38 },
			{ -1.42, 196, 0.30, 34 },
			{ 0.40, -22, 0.36, 26 },
		}, 0.010, 0.26),
	},
	{
		Name = "NeckPatch",
		Build = function(sculpt)
			SculptKit.Patch(sculpt, NECK, 0.62, rad(176), 0.36, rad(52), 0.010, 0.24, 2)
			SculptKit.Patch(sculpt, NECK, 0.40, rad(24), 0.30, rad(36), 0.010, 0.24, 5)
		end,
	},
	{
		Name = "RumpBlanket",
		Build = buildBodyPatches({ { 1.18, 90, 0.78, 84 } }, 0.010, 0.08),
	},
	{
		Name = "RumpSpots",
		Build = buildBodyPatches(scatter(15, 0.62, 1.80, 12, 86, 0.085), 0.016, 0.12),
	},
	{
		Name = "Dapples",
		Build = buildBodyPatches(scatter(20, -1.30, 1.75, -8, 74, 0.13), 0.005, 0.10),
	},
	{
		Name = "StarMarks",
		Build = buildBodyPatches(scatter(16, 0.1, 1.85, 4, 80, 0.038), 0.014, 0.0),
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
			SculptKit.Band(sculpt, NECK, 0.74, 0.86, 0.035, 4, 22)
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
			SculptKit.Band(sculpt, FRONT_LOWER, -1.12, -0.70, 0.016, 8, 14)
		end,
	},
}

for i = 1, MANE_LOCKS do
	table.insert(recipes, { Name = "ManeLock" .. i, Build = buildManeLock(i) })
end

local HorseMeshLibrary = SculptKit.CreateLibrary(recipes)

local Anatomy = {
	MANE_LOCKS = MANE_LOCKS,
	-- Standing height of the hip joint at breed scale 1.0
	HIP_HEIGHT = 2.59,
	FRONT_KNEE_HEIGHT = 1.22,
	HIND_HOCK_HEIGHT = 1.50,
	HIND_HOCK_SETBACK = 0.38,
}

return {
	Anatomy = Anatomy,
	MeshNames = HorseMeshLibrary.MeshNames,
	BuildMeshData = HorseMeshLibrary.BuildMeshData,
	ValidateMeshData = SculptKit.Validate,
	Preload = HorseMeshLibrary.Preload,
	IsAvailable = HorseMeshLibrary.IsAvailable,
	Place = HorseMeshLibrary.Place,
	SetRuntimeOverridesForTests = HorseMeshLibrary.SetRuntimeOverridesForTests,
	ResetForTests = HorseMeshLibrary.ResetForTests,
}
