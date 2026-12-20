--!strict

-- Procedural sculpted 3D equine mesh library.
-- Layer A (pure Luau): lofted-spline & closed-shell mesh generators that output
-- unit-normalized ([-0.5, 0.5]^3) closed manifold meshes with smooth area-weighted
-- vertex normals and verified outward CCW winding. Runs headlessly in Lune.
-- Layer B (Roblox runtime): bakes each mesh once via EditableMesh ->
-- CreateDataModelContentAsync -> CreateMeshPartAsync -> em:Destroy() so zero
-- EditableMesh budget is retained and MeshParts replicate natively with LODs.

local HorseMeshLibrary = {}

export type MeshData = {
	Name: string,
	Vertices: { Vector3 },
	Normals: { Vector3 },
	Triangles: { { number } },
	MinBounds: Vector3,
	MaxBounds: Vector3,
}

type LoftRing = {
	Center: Vector3,
	Rx: number,
	Ry: number,
	TopPinch: number?,
	BottomPinch: number?,
	TopFlat: number?,
	TopDip: number?,
	SuperPower: number?,
	Twist: number?,
	RidgeAmp: number?,
	RidgeFreq: number?,
	BackScale: number?,
	FrontScale: number?,
	CapBulge: number?,
}

HorseMeshLibrary.MeshNames = {
	"Body",
	"Neck",
	"Head",
	"Muzzle",
	"Ear",
	"FrontUpperLeg",
	"HindUpperLeg",
	"LowerLeg",
	"Hoof",
	"ManeLock",
	"Tail",
	"Horn",
	"WingFeather",
	"SaddlePad",
	"SaddleTree",
	"FeatherTuft",
}

local preloaded = false
local available = false
local templates: { [string]: BasePart } = {}
local assetServiceOverride: any = nil
local contentApiOverride: any = nil

local function signedPow(val: number, p: number): number
	if val == 0 then
		return 0
	end
	local s = if val < 0 then -1 else 1
	return s * (math.abs(val) ^ p)
end

local function normalizeMesh(
	name: string,
	vertices: { Vector3 },
	triangles: { { number } }
): MeshData
	local minV = Vector3.new(math.huge, math.huge, math.huge)
	local maxV = Vector3.new(-math.huge, -math.huge, -math.huge)

	for _, v in vertices do
		minV = Vector3.new(math.min(minV.X, v.X), math.min(minV.Y, v.Y), math.min(minV.Z, v.Z))
		maxV = Vector3.new(math.max(maxV.X, v.X), math.max(maxV.Y, v.Y), math.max(maxV.Z, v.Z))
	end

	local center = (minV + maxV) * 0.5
	local rawExtent = maxV - minV
	local extX = math.max(rawExtent.X, 1e-4)
	local extY = math.max(rawExtent.Y, 1e-4)
	local extZ = math.max(rawExtent.Z, 1e-4)

	local normVerts = table.create(#vertices)
	local outMin = Vector3.new(math.huge, math.huge, math.huge)
	local outMax = Vector3.new(-math.huge, -math.huge, -math.huge)

	for i, v in vertices do
		local nv =
			Vector3.new((v.X - center.X) / extX, (v.Y - center.Y) / extY, (v.Z - center.Z) / extZ)
		normVerts[i] = nv
		outMin = Vector3.new(
			math.min(outMin.X, nv.X),
			math.min(outMin.Y, nv.Y),
			math.min(outMin.Z, nv.Z)
		)
		outMax = Vector3.new(
			math.max(outMax.X, nv.X),
			math.max(outMax.Y, nv.Y),
			math.max(outMax.Z, nv.Z)
		)
	end

	-- Accumulate smooth area-weighted vertex normals in normalized mesh space
	local accum = table.create(#normVerts, Vector3.zero)
	for _, tri in triangles do
		local i1, i2, i3 = tri[1], tri[2], tri[3]
		local p1 = normVerts[i1]
		local p2 = normVerts[i2]
		local p3 = normVerts[i3]
		local faceN = (p2 - p1):Cross(p3 - p1)
		accum[i1] += faceN
		accum[i2] += faceN
		accum[i3] += faceN
	end

	local normals = table.create(#normVerts)
	for i, n in accum do
		local mag = n.Magnitude
		if mag > 1e-6 then
			normals[i] = n / mag
		else
			normals[i] = Vector3.yAxis
		end
	end

	return {
		Name = name,
		Vertices = normVerts,
		Normals = normals,
		Triangles = triangles,
		MinBounds = outMin,
		MaxBounds = outMax,
	}
end

local function computeRingFrame(
	tangent: Vector3,
	hintUp: Vector3,
	hintRight: Vector3?
): (Vector3, Vector3, Vector3)
	local tMag = tangent.Magnitude
	local t = if tMag > 1e-6 then tangent / tMag else Vector3.zAxis

	local r: Vector3
	local u: Vector3

	if hintRight then
		local projR = hintRight - t * hintRight:Dot(t)
		if projR.Magnitude < 1e-4 then
			projR = hintUp:Cross(t)
		end
		r = projR.Unit
		u = t:Cross(r).Unit
	else
		local refUp = hintUp
		if math.abs(t:Dot(refUp)) > 0.92 then
			refUp = Vector3.zAxis
			if math.abs(t:Dot(refUp)) > 0.92 then
				refUp = Vector3.xAxis
			end
		end
		r = refUp:Cross(t).Unit
		u = t:Cross(r).Unit
	end

	-- Guarantee right-handed frame (R x U) . T > 0 so CCW side/cap winding is strictly outward
	if r:Cross(u):Dot(t) < 0 then
		r = -r
	end

	return r, u, t
end

local function sampleLoftProfile(ring: LoftRing, theta: number): (number, number)
	local power = ring.SuperPower or 2.0
	local exp = 2.0 / power
	local twist = ring.Twist or 0
	local ang = theta + twist

	local c = math.cos(theta)
	local s = math.sin(theta)
	local x = signedPow(c, exp) * ring.Rx
	local y = signedPow(s, exp) * ring.Ry

	local topFactor = math.max(0, s)
	local botFactor = math.max(0, -s)

	if ring.TopPinch and ring.TopPinch ~= 0 then
		x *= 1 - ring.TopPinch * (topFactor ^ 1.35)
	end
	if ring.BottomPinch and ring.BottomPinch ~= 0 then
		x *= 1 - ring.BottomPinch * (botFactor ^ 1.35)
	end
	if ring.TopFlat and ring.TopFlat ~= 0 then
		y -= ring.TopFlat * (topFactor ^ 2.1) * ring.Ry
	end
	if ring.TopDip and ring.TopDip ~= 0 then
		local centerWeight = math.max(0, 1 - math.abs(c) * 2.2)
		y -= ring.TopDip * (topFactor ^ 1.8) * centerWeight * ring.Ry
	end
	if ring.FrontScale and s > 0 then
		y *= 1 + (ring.FrontScale - 1) * topFactor
	end
	if ring.BackScale and s < 0 then
		y *= 1 + (ring.BackScale - 1) * botFactor
	end
	if ring.RidgeAmp and ring.RidgeFreq and ring.RidgeAmp ~= 0 then
		local ripple = 1 + ring.RidgeAmp * math.cos(ang * ring.RidgeFreq)
		x *= ripple
		y *= ripple
	end

	return x, y
end

local function buildLoftMesh(
	name: string,
	rings: { LoftRing },
	radialSegments: number,
	hintUp: Vector3,
	hintRight: Vector3?,
	flatCaps: boolean?
): MeshData
	local ringCount = #rings
	local n = radialSegments
	local vertices: { Vector3 } = {}
	local triangles: { { number } } = {}

	local frames: { { R: Vector3, U: Vector3, T: Vector3 } } = table.create(ringCount)
	for i = 1, ringCount do
		local tVec: Vector3
		if i == 1 then
			tVec = rings[2].Center - rings[1].Center
		elseif i == ringCount then
			tVec = rings[ringCount].Center - rings[ringCount - 1].Center
		else
			tVec = rings[i + 1].Center - rings[i - 1].Center
		end
		local r, u, t = computeRingFrame(tVec, hintUp, hintRight)
		frames[i] = { R = r, U = u, T = t }
	end

	local ringStartIdx: { number } = table.create(ringCount)
	for i = 1, ringCount do
		local ring = rings[i]
		local fr = frames[i]
		ringStartIdx[i] = #vertices + 1
		for j = 1, n do
			local theta = (j - 1) * (math.pi * 2 / n)
			local xl, yl = sampleLoftProfile(ring, theta)
			local pos = ring.Center + fr.R * xl + fr.U * yl
			table.insert(vertices, pos)
		end
	end

	-- Connect adjacent rings with outward CCW side quads
	for i = 1, ringCount - 1 do
		local s0 = ringStartIdx[i]
		local s1 = ringStartIdx[i + 1]
		for j = 1, n do
			local jNext = (j % n) + 1
			local a = s0 + (j - 1)
			local b = s0 + (jNext - 1)
			local c = s1 + (jNext - 1)
			local d = s1 + (j - 1)
			table.insert(triangles, { a, b, c })
			table.insert(triangles, { a, c, d })
		end
	end

	-- Start cap (outward normal -T)
	local startBulge = if flatCaps
		then 0.004
		else (rings[1].CapBulge or (math.min(rings[1].Rx, rings[1].Ry) * 0.42))
	local startCenterPos = rings[1].Center - frames[1].T * startBulge
	table.insert(vertices, startCenterPos)
	local vStart = #vertices
	local sFirst = ringStartIdx[1]
	for j = 1, n do
		local jNext = (j % n) + 1
		table.insert(triangles, { vStart, sFirst + (jNext - 1), sFirst + (j - 1) })
	end

	-- End cap (outward normal +T)
	local endBulge = if flatCaps
		then 0.004
		else (
			rings[ringCount].CapBulge or (math.min(rings[ringCount].Rx, rings[ringCount].Ry) * 0.42)
		)
	local endCenterPos = rings[ringCount].Center + frames[ringCount].T * endBulge
	table.insert(vertices, endCenterPos)
	local vEnd = #vertices
	local sLast = ringStartIdx[ringCount]
	for j = 1, n do
		local jNext = (j % n) + 1
		table.insert(triangles, { vEnd, sLast + (j - 1), sLast + (jNext - 1) })
	end

	return normalizeMesh(name, vertices, triangles)
end

local function buildClosedShellMesh(
	name: string,
	rows: number,
	cols: number,
	outerGrid: { { Vector3 } },
	innerGrid: { { Vector3 } }
): MeshData
	local vertices: { Vector3 } = {}
	local triangles: { { number } } = {}

	local outerIdx: { { number } } = table.create(rows)
	local innerIdx: { { number } } = table.create(rows)

	for r = 1, rows do
		outerIdx[r] = table.create(cols)
		innerIdx[r] = table.create(cols)
		for c = 1, cols do
			table.insert(vertices, outerGrid[r][c])
			outerIdx[r][c] = #vertices
		end
	end
	for r = 1, rows do
		for c = 1, cols do
			table.insert(vertices, innerGrid[r][c])
			innerIdx[r][c] = #vertices
		end
	end

	-- Outer surface (+Y outward when row=+Z, col=+X)
	for r = 1, rows - 1 do
		for c = 1, cols - 1 do
			local a = outerIdx[r][c]
			local b = outerIdx[r + 1][c]
			local cc = outerIdx[r + 1][c + 1]
			local d = outerIdx[r][c + 1]
			table.insert(triangles, { a, b, cc })
			table.insert(triangles, { a, cc, d })
		end
	end

	-- Inner surface (reversed winding so normals face inward/down)
	for r = 1, rows - 1 do
		for c = 1, cols - 1 do
			local a = innerIdx[r][c]
			local b = innerIdx[r + 1][c]
			local cc = innerIdx[r + 1][c + 1]
			local d = innerIdx[r][c + 1]
			table.insert(triangles, { a, cc, b })
			table.insert(triangles, { a, d, cc })
		end
	end

	-- Front rim (r = 1, outward -Z)
	for c = 1, cols - 1 do
		local o0 = outerIdx[1][c]
		local o1 = outerIdx[1][c + 1]
		local i0 = innerIdx[1][c]
		local i1 = innerIdx[1][c + 1]
		table.insert(triangles, { o0, o1, i1 })
		table.insert(triangles, { o0, i1, i0 })
	end

	-- Back rim (r = rows, outward +Z)
	for c = 1, cols - 1 do
		local o0 = outerIdx[rows][c]
		local o1 = outerIdx[rows][c + 1]
		local i0 = innerIdx[rows][c]
		local i1 = innerIdx[rows][c + 1]
		table.insert(triangles, { o1, o0, i0 })
		table.insert(triangles, { o1, i0, i1 })
	end

	-- Left rim (c = 1, outward -X)
	for r = 1, rows - 1 do
		local o0 = outerIdx[r][1]
		local o1 = outerIdx[r + 1][1]
		local i0 = innerIdx[r][1]
		local i1 = innerIdx[r + 1][1]
		table.insert(triangles, { o0, i0, i1 })
		table.insert(triangles, { o0, i1, o1 })
	end

	-- Right rim (c = cols, outward +X)
	for r = 1, rows - 1 do
		local o0 = outerIdx[r][cols]
		local o1 = outerIdx[r + 1][cols]
		local i0 = innerIdx[r][cols]
		local i1 = innerIdx[r + 1][cols]
		table.insert(triangles, { o0, o1, i1 })
		table.insert(triangles, { o0, i1, i0 })
	end

	return normalizeMesh(name, vertices, triangles)
end

-- =============================================================================
-- 16 Anatomically Sculpted Equine Mesh Recipes
-- Coordinate conventions: forward = -Z, up = +Y, right = +X
-- =============================================================================

local function buildBodyMesh(): MeshData
	local rings: { LoftRing } = {
		{
			Center = Vector3.new(0, 0.00, -0.50),
			Rx = 0.14,
			Ry = 0.16,
			BottomPinch = 0.22,
			CapBulge = 0.06,
		},
		{ Center = Vector3.new(0, 0.01, -0.44), Rx = 0.31, Ry = 0.30, BottomPinch = 0.18 },
		{
			Center = Vector3.new(0, 0.02, -0.35),
			Rx = 0.42,
			Ry = 0.38,
			BottomPinch = 0.16,
			TopPinch = 0.12,
		},
		{
			Center = Vector3.new(0, 0.05, -0.26),
			Rx = 0.46,
			Ry = 0.42,
			TopPinch = 0.22,
			BottomPinch = 0.12,
			SuperPower = 2.15,
		},
		{
			Center = Vector3.new(0, 0.08, -0.17),
			Rx = 0.47,
			Ry = 0.45,
			TopPinch = 0.30,
			BottomPinch = 0.08,
			SuperPower = 2.15,
		},
		{
			Center = Vector3.new(0, 0.06, -0.08),
			Rx = 0.49,
			Ry = 0.45,
			TopPinch = 0.18,
			TopFlat = 0.06,
			SuperPower = 2.20,
		},
		{
			Center = Vector3.new(0, 0.01, 0.02),
			Rx = 0.50,
			Ry = 0.44,
			TopFlat = 0.10,
			TopDip = 0.06,
			SuperPower = 2.22,
		},
		{
			Center = Vector3.new(0, 0.01, 0.12),
			Rx = 0.48,
			Ry = 0.42,
			TopFlat = 0.10,
			TopDip = 0.08,
			SuperPower = 2.15,
		},
		{
			Center = Vector3.new(0, 0.04, 0.21),
			Rx = 0.43,
			Ry = 0.37,
			TopFlat = 0.08,
			TopDip = 0.09,
			BottomPinch = 0.08,
		},
		{
			Center = Vector3.new(0, 0.07, 0.30),
			Rx = 0.47,
			Ry = 0.41,
			TopFlat = 0.08,
			TopDip = 0.12,
			SuperPower = 2.15,
		},
		{
			Center = Vector3.new(0, 0.08, 0.38),
			Rx = 0.46,
			Ry = 0.40,
			TopDip = 0.11,
			SuperPower = 2.10,
		},
		{ Center = Vector3.new(0, 0.05, 0.45), Rx = 0.38, Ry = 0.33, TopDip = 0.08 },
		{ Center = Vector3.new(0, 0.01, 0.50), Rx = 0.24, Ry = 0.21, CapBulge = 0.06 },
	}
	return buildLoftMesh("Body", rings, 16, Vector3.yAxis, nil, false)
end

local function buildNeckMesh(): MeshData
	-- Spine runs along +Y (base at chest -0.50 up to poll +0.50), arched crest on +Z (+U), throat on -Z (-U)
	local rings: { LoftRing } = {
		{
			Center = Vector3.new(0, -0.50, 0.08),
			Rx = 0.38,
			Ry = 0.42,
			FrontScale = 1.08,
			CapBulge = 0.08,
		},
		{ Center = Vector3.new(0, -0.38, 0.05), Rx = 0.37, Ry = 0.44, BackScale = 1.06 },
		{
			Center = Vector3.new(0, -0.24, 0.02),
			Rx = 0.35,
			Ry = 0.44,
			FrontScale = 1.12,
			TopPinch = 0.10,
		},
		{
			Center = Vector3.new(0, -0.10, -0.01),
			Rx = 0.33,
			Ry = 0.42,
			FrontScale = 1.16,
			TopPinch = 0.16,
		},
		{
			Center = Vector3.new(0, 0.04, -0.02),
			Rx = 0.30,
			Ry = 0.38,
			FrontScale = 1.18,
			TopPinch = 0.20,
		},
		{
			Center = Vector3.new(0, 0.18, -0.02),
			Rx = 0.27,
			Ry = 0.34,
			FrontScale = 1.16,
			TopPinch = 0.22,
		},
		{
			Center = Vector3.new(0, 0.31, 0.00),
			Rx = 0.24,
			Ry = 0.30,
			FrontScale = 1.10,
			TopPinch = 0.20,
		},
		{
			Center = Vector3.new(0, 0.42, 0.04),
			Rx = 0.21,
			Ry = 0.25,
			TopPinch = 0.16,
		},
		{ Center = Vector3.new(0, 0.50, 0.08), Rx = 0.17, Ry = 0.19, CapBulge = 0.05 },
	}
	return buildLoftMesh("Neck", rings, 14, Vector3.zAxis, nil, false)
end

local function buildHeadMesh(): MeshData
	-- Spine runs from poll/cranium (+0.50) forward toward nasal bridge tip (-0.50); +U = +Y (up)
	local rings: { LoftRing } = {
		{ Center = Vector3.new(0, 0.14, 0.48), Rx = 0.22, Ry = 0.20, CapBulge = 0.07 },
		{
			Center = Vector3.new(0, 0.10, 0.38),
			Rx = 0.36,
			Ry = 0.34,
			TopFlat = 0.08,
			BottomPinch = 0.10,
		},
		{
			Center = Vector3.new(0, 0.02, 0.25),
			Rx = 0.44,
			Ry = 0.45,
			FrontScale = 1.04,
			BackScale = 1.24,
			BottomPinch = 0.14,
			SuperPower = 2.1,
		},
		{
			Center = Vector3.new(0, -0.02, 0.12),
			Rx = 0.45,
			Ry = 0.42,
			BackScale = 1.18,
			TopFlat = 0.10,
			BottomPinch = 0.18,
		},
		{
			Center = Vector3.new(0, -0.01, -0.01),
			Rx = 0.39,
			Ry = 0.34,
			TopFlat = 0.14,
			BottomPinch = 0.22,
		},
		{
			Center = Vector3.new(0, -0.01, -0.14),
			Rx = 0.32,
			Ry = 0.27,
			TopFlat = 0.14,
			BottomPinch = 0.20,
		},
		{
			Center = Vector3.new(0, -0.03, -0.27),
			Rx = 0.27,
			Ry = 0.23,
			TopFlat = 0.10,
			BottomPinch = 0.16,
		},
		{
			Center = Vector3.new(0, -0.05, -0.39),
			Rx = 0.24,
			Ry = 0.21,
			BottomPinch = 0.12,
		},
		{ Center = Vector3.new(0, -0.07, -0.49), Rx = 0.21, Ry = 0.19, CapBulge = 0.04 },
	}
	return buildLoftMesh("Head", rings, 14, Vector3.yAxis, nil, false)
end

local function buildMuzzleMesh(): MeshData
	-- Continues smoothly off front of head (+0.50) down to soft snout & chin (-0.50); +U = +Y (up)
	local rings: { LoftRing } = {
		{ Center = Vector3.new(0, 0.02, 0.48), Rx = 0.36, Ry = 0.36, CapBulge = 0.06 },
		{ Center = Vector3.new(0, 0.01, 0.30), Rx = 0.40, Ry = 0.40, SuperPower = 2.15 },
		{ Center = Vector3.new(0, 0.00, 0.10), Rx = 0.44, Ry = 0.42, SuperPower = 2.2 },
		{
			Center = Vector3.new(0, -0.01, -0.10),
			Rx = 0.46,
			Ry = 0.42,
			TopFlat = 0.08,
			BottomPinch = 0.14,
			SuperPower = 2.2,
		},
		{
			Center = Vector3.new(0, -0.03, -0.28),
			Rx = 0.40,
			Ry = 0.36,
			BottomPinch = 0.18,
		},
		{
			Center = Vector3.new(0, -0.05, -0.42),
			Rx = 0.28,
			Ry = 0.25,
			BottomPinch = 0.18,
		},
		{ Center = Vector3.new(0, -0.06, -0.50), Rx = 0.14, Ry = 0.12, CapBulge = 0.04 },
	}
	return buildLoftMesh("Muzzle", rings, 12, Vector3.yAxis, nil, false)
end

local function buildEarMesh(): MeshData
	-- Cupped tulip-petal equine ear tapering upward to a soft alert tip; +U = -Z (forward cup)
	local rings: { LoftRing } = {
		{ Center = Vector3.new(0, -0.48, 0.06), Rx = 0.28, Ry = 0.22, CapBulge = 0.04 },
		{ Center = Vector3.new(0, -0.32, 0.05), Rx = 0.36, Ry = 0.28, TopDip = 0.22 },
		{
			Center = Vector3.new(0, -0.14, 0.03),
			Rx = 0.40,
			Ry = 0.28,
			TopDip = 0.30,
			BackScale = 1.15,
		},
		{
			Center = Vector3.new(0, 0.05, 0.01),
			Rx = 0.36,
			Ry = 0.24,
			TopDip = 0.28,
			BackScale = 1.12,
		},
		{ Center = Vector3.new(0, 0.22, -0.01), Rx = 0.26, Ry = 0.18, TopDip = 0.18 },
		{ Center = Vector3.new(0, 0.36, -0.03), Rx = 0.15, Ry = 0.12 },
		{ Center = Vector3.new(0, 0.47, -0.05), Rx = 0.06, Ry = 0.05, CapBulge = 0.04 },
	}
	return buildLoftMesh("Ear", rings, 10, Vector3.new(0, 0, -1), nil, false)
end

local function buildFrontUpperLegMesh(): MeshData
	-- Broad muscular shoulder/forearm tapering smoothly into knee (carpus); +U = -Z (front)
	local rings: { LoftRing } = {
		{ Center = Vector3.new(0, 0.48, -0.04), Rx = 0.36, Ry = 0.42, CapBulge = 0.08 },
		{
			Center = Vector3.new(0, 0.32, -0.05),
			Rx = 0.43,
			Ry = 0.48,
			FrontScale = 1.10,
			SuperPower = 2.15,
		},
		{ Center = Vector3.new(0, 0.14, -0.02), Rx = 0.40, Ry = 0.44, SuperPower = 2.1 },
		{ Center = Vector3.new(0, -0.04, 0.00), Rx = 0.34, Ry = 0.36 },
		{ Center = Vector3.new(0, -0.22, 0.01), Rx = 0.27, Ry = 0.29 },
		{ Center = Vector3.new(0, -0.36, 0.00), Rx = 0.25, Ry = 0.27 },
		{ Center = Vector3.new(0, -0.44, -0.01), Rx = 0.28, Ry = 0.30 },
		{ Center = Vector3.new(0, -0.50, 0.00), Rx = 0.23, Ry = 0.25, CapBulge = 0.04 },
	}
	return buildLoftMesh("FrontUpperLeg", rings, 12, Vector3.new(0, 0, -1), nil, false)
end

local function buildHindUpperLegMesh(): MeshData
	-- Authentic muscular thigh, forward stifle (-Z), tapering gaskin, backward-swept hock (+Z); +U = -Z (front)
	local rings: { LoftRing } = {
		{ Center = Vector3.new(0, 0.48, -0.04), Rx = 0.38, Ry = 0.46, CapBulge = 0.08 },
		{
			Center = Vector3.new(0, 0.32, -0.08),
			Rx = 0.46,
			Ry = 0.52,
			BackScale = 1.16,
			SuperPower = 2.15,
		},
		{
			Center = Vector3.new(0, 0.14, -0.10),
			Rx = 0.45,
			Ry = 0.49,
			FrontScale = 1.16,
			BackScale = 1.12,
		},
		{ Center = Vector3.new(0, -0.04, -0.02), Rx = 0.36, Ry = 0.39, FrontScale = 1.14 },
		{ Center = Vector3.new(0, -0.20, 0.08), Rx = 0.28, Ry = 0.32 },
		{ Center = Vector3.new(0, -0.34, 0.18), Rx = 0.24, Ry = 0.30, BackScale = 1.24 },
		{ Center = Vector3.new(0, -0.44, 0.23), Rx = 0.25, Ry = 0.31, BackScale = 1.30 },
		{ Center = Vector3.new(0, -0.50, 0.18), Rx = 0.21, Ry = 0.24, CapBulge = 0.04 },
	}
	return buildLoftMesh("HindUpperLeg", rings, 12, Vector3.new(0, 0, -1), nil, false)
end

local function buildLowerLegMesh(): MeshData
	-- Slender cannon bone with rear tendon (+Z), rounded fetlock bulb, forward-sloping pastern (-Z); +U = -Z
	local rings: { LoftRing } = {
		{ Center = Vector3.new(0, 0.48, 0.06), Rx = 0.32, Ry = 0.34, CapBulge = 0.05 },
		{ Center = Vector3.new(0, 0.34, 0.06), Rx = 0.27, Ry = 0.30, BackScale = 1.12 },
		{ Center = Vector3.new(0, 0.16, 0.06), Rx = 0.24, Ry = 0.28, BackScale = 1.16 },
		{ Center = Vector3.new(0, -0.02, 0.06), Rx = 0.24, Ry = 0.28, BackScale = 1.16 },
		{ Center = Vector3.new(0, -0.16, 0.05), Rx = 0.31, Ry = 0.34, BackScale = 1.24 },
		{ Center = Vector3.new(0, -0.26, 0.00), Rx = 0.28, Ry = 0.30 },
		{ Center = Vector3.new(0, -0.37, -0.08), Rx = 0.24, Ry = 0.25 },
		{ Center = Vector3.new(0, -0.47, -0.14), Rx = 0.27, Ry = 0.28, CapBulge = 0.03 },
	}
	return buildLoftMesh("LowerLeg", rings, 12, Vector3.new(0, 0, -1), nil, false)
end

local function buildHoofMesh(): MeshData
	-- Conical-oblique hoof capsule flaring outward and forward (-Z) to a flat sole; +U = -Z (toe)
	local rings: { LoftRing } = {
		{ Center = Vector3.new(0, 0.48, 0.08), Rx = 0.34, Ry = 0.34, SuperPower = 2.1 },
		{ Center = Vector3.new(0, 0.26, 0.04), Rx = 0.38, Ry = 0.38, SuperPower = 2.15 },
		{ Center = Vector3.new(0, 0.00, 0.00), Rx = 0.43, Ry = 0.43, SuperPower = 2.2 },
		{ Center = Vector3.new(0, -0.26, -0.04), Rx = 0.47, Ry = 0.47, SuperPower = 2.25 },
		{
			Center = Vector3.new(0, -0.48, -0.08),
			Rx = 0.50,
			Ry = 0.50,
			BottomPinch = 0.08,
			SuperPower = 2.3,
		},
	}
	return buildLoftMesh("Hoof", rings, 14, Vector3.new(0, 0, -1), nil, true)
end

local function buildManeLockMesh(): MeshData
	-- Flowing S-curved hair lock with gentle longitudinal wave ridges
	local rings: { LoftRing } = {
		{ Center = Vector3.new(0, 0.48, -0.04), Rx = 0.28, Ry = 0.30, CapBulge = 0.05 },
		{
			Center = Vector3.new(0, 0.32, 0.02),
			Rx = 0.40,
			Ry = 0.42,
			RidgeAmp = 0.08,
			RidgeFreq = 4,
		},
		{
			Center = Vector3.new(0, 0.14, 0.08),
			Rx = 0.42,
			Ry = 0.44,
			RidgeAmp = 0.09,
			RidgeFreq = 4,
		},
		{
			Center = Vector3.new(0, -0.06, 0.07),
			Rx = 0.36,
			Ry = 0.38,
			RidgeAmp = 0.08,
			RidgeFreq = 4,
		},
		{
			Center = Vector3.new(0, -0.26, 0.01),
			Rx = 0.26,
			Ry = 0.26,
			RidgeAmp = 0.06,
			RidgeFreq = 4,
		},
		{ Center = Vector3.new(0, -0.40, -0.04), Rx = 0.15, Ry = 0.15 },
		{ Center = Vector3.new(0, -0.49, -0.08), Rx = 0.06, Ry = 0.06, CapBulge = 0.03 },
	}
	return buildLoftMesh("ManeLock", rings, 10, Vector3.zAxis, Vector3.xAxis, false)
end

local function buildTailMesh(): MeshData
	-- Arched equine tail dock cascading down into a lush flowing S-wave plume
	local rings: { LoftRing } = {
		{ Center = Vector3.new(0, 0.48, -0.18), Rx = 0.19, Ry = 0.20, CapBulge = 0.05 },
		{ Center = Vector3.new(0, 0.44, -0.02), Rx = 0.24, Ry = 0.26 },
		{
			Center = Vector3.new(0, 0.32, 0.11),
			Rx = 0.32,
			Ry = 0.34,
			RidgeAmp = 0.08,
			RidgeFreq = 5,
		},
		{
			Center = Vector3.new(0, 0.14, 0.18),
			Rx = 0.42,
			Ry = 0.42,
			RidgeAmp = 0.10,
			RidgeFreq = 5,
		},
		{
			Center = Vector3.new(0, -0.06, 0.17),
			Rx = 0.45,
			Ry = 0.44,
			RidgeAmp = 0.11,
			RidgeFreq = 5,
		},
		{
			Center = Vector3.new(0, -0.24, 0.10),
			Rx = 0.38,
			Ry = 0.36,
			RidgeAmp = 0.09,
			RidgeFreq = 5,
		},
		{
			Center = Vector3.new(0, -0.38, 0.05),
			Rx = 0.24,
			Ry = 0.24,
			RidgeAmp = 0.06,
			RidgeFreq = 5,
		},
		{ Center = Vector3.new(0, -0.49, 0.02), Rx = 0.09, Ry = 0.09, CapBulge = 0.04 },
	}
	return buildLoftMesh("Tail", rings, 12, Vector3.zAxis, Vector3.xAxis, false)
end

local function buildHornMesh(): MeshData
	-- Tapered conical unicorn horn with 3 continuous helical spiral flutes
	local count = 14
	local rings: { LoftRing } = table.create(count)
	for i = 1, count do
		local t = (i - 1) / (count - 1)
		local r = math.max(0.035, (1 - t) * 0.42 + 0.025)
		rings[i] = {
			Center = Vector3.new(0, -0.48 + t * 0.96, 0),
			Rx = r,
			Ry = r,
			Twist = t * math.pi * 4.5,
			RidgeAmp = 0.18 * (1 - t * 0.35),
			RidgeFreq = 3,
			CapBulge = if i == 1 or i == count then 0.03 else nil,
		}
	end
	return buildLoftMesh("Horn", rings, 12, Vector3.zAxis, Vector3.xAxis, false)
end

local function buildWingFeatherMesh(): MeshData
	-- Smooth cambered flight feather tapering from quill root to rounded tip
	local rings: { LoftRing } = {
		{ Center = Vector3.new(0, 0.00, -0.48), Rx = 0.14, Ry = 0.22, CapBulge = 0.04 },
		{ Center = Vector3.new(0, 0.04, -0.30), Rx = 0.34, Ry = 0.34 },
		{ Center = Vector3.new(0, 0.06, -0.10), Rx = 0.46, Ry = 0.34 },
		{ Center = Vector3.new(0, 0.05, 0.12), Rx = 0.48, Ry = 0.30 },
		{ Center = Vector3.new(0, 0.02, 0.30), Rx = 0.38, Ry = 0.24 },
		{ Center = Vector3.new(0, -0.02, 0.42), Rx = 0.24, Ry = 0.16 },
		{ Center = Vector3.new(0, -0.04, 0.49), Rx = 0.10, Ry = 0.09, CapBulge = 0.03 },
	}
	return buildLoftMesh("WingFeather", rings, 10, Vector3.yAxis, Vector3.xAxis, false)
end

local function buildSaddlePadMesh(): MeshData
	-- Closed thickened curved blanket draping smoothly over the barrel cross-section
	local rows = 7
	local cols = 13
	local outerGrid: { { Vector3 } } = table.create(rows)
	local innerGrid: { { Vector3 } } = table.create(rows)
	local thickness = 0.055

	for r = 1, rows do
		outerGrid[r] = table.create(cols)
		innerGrid[r] = table.create(cols)
		local v = (r - 1) / (rows - 1)
		local z = (v - 0.5) * 1.0
		-- Subtle withers rise toward front (-Z)
		local spineLift = math.max(0, 0.5 - v) * 0.08
		for c = 1, cols do
			local u = (c - 1) / (cols - 1)
			local angle = (u - 0.5) * math.rad(154)
			local ox = math.sin(angle) * 0.50
			local oy = math.cos(angle) * 0.48 + spineLift
			local nx = math.sin(angle)
			local ny = math.cos(angle)
			outerGrid[r][c] = Vector3.new(ox, oy, z)
			innerGrid[r][c] = Vector3.new(ox - nx * thickness, oy - ny * thickness, z)
		end
	end

	return buildClosedShellMesh("SaddlePad", rows, cols, outerGrid, innerGrid)
end

local function buildSaddleTreeMesh(): MeshData
	-- Closed thickened English saddle contour: raised pommel (-Z), dipped seat, elevated cantle (+Z)
	local rows = 9
	local cols = 11
	local outerGrid: { { Vector3 } } = table.create(rows)
	local innerGrid: { { Vector3 } } = table.create(rows)
	local thickness = 0.075

	for r = 1, rows do
		outerGrid[r] = table.create(cols)
		innerGrid[r] = table.create(cols)
		local v = (r - 1) / (rows - 1) -- 0 = front pommel, 1 = rear cantle
		local z = (v - 0.5) * 1.0
		-- Seat curve: high pommel, scooped seat at v=0.45, taller curved cantle at v=1
		local seatCurve = ((v - 0.46) ^ 2) * 0.85 + (if v > 0.6 then ((v - 0.6) ^ 2) * 0.45 else 0)
		local widthFactor = 0.72 + 0.28 * math.sin(v * math.pi)
		for c = 1, cols do
			local u = (c - 1) / (cols - 1)
			local angle = (u - 0.5) * math.rad(126)
			local s = math.sin(angle)
			local cs = math.cos(angle)
			local ox = s * 0.48 * widthFactor
			-- Pommel & cantle stay tallest along spine centerline
			local endBoost = seatCurve * (0.45 + 0.55 * cs)
			local oy = cs * 0.34 + endBoost
			outerGrid[r][c] = Vector3.new(ox, oy, z)
			innerGrid[r][c] = Vector3.new(ox - s * thickness, oy - cs * thickness, z)
		end
	end

	return buildClosedShellMesh("SaddleTree", rows, cols, outerGrid, innerGrid)
end

local function buildFeatherTuftMesh(): MeshData
	-- Sweeping heel feathering lock fanning outward toward the hoof
	local rings: { LoftRing } = {
		{ Center = Vector3.new(0, 0.48, -0.10), Rx = 0.20, Ry = 0.20, CapBulge = 0.04 },
		{
			Center = Vector3.new(0, 0.28, -0.02),
			Rx = 0.34,
			Ry = 0.30,
			RidgeAmp = 0.10,
			RidgeFreq = 4,
		},
		{
			Center = Vector3.new(0, 0.04, 0.08),
			Rx = 0.44,
			Ry = 0.38,
			RidgeAmp = 0.12,
			RidgeFreq = 4,
		},
		{
			Center = Vector3.new(0, -0.22, 0.14),
			Rx = 0.46,
			Ry = 0.34,
			RidgeAmp = 0.12,
			RidgeFreq = 4,
		},
		{ Center = Vector3.new(0, -0.40, 0.14), Rx = 0.32, Ry = 0.22 },
		{ Center = Vector3.new(0, -0.49, 0.12), Rx = 0.12, Ry = 0.09, CapBulge = 0.03 },
	}
	return buildLoftMesh("FeatherTuft", rings, 10, Vector3.zAxis, Vector3.xAxis, false)
end

local BUILDERS: { [string]: () -> MeshData } = {
	Body = buildBodyMesh,
	Neck = buildNeckMesh,
	Head = buildHeadMesh,
	Muzzle = buildMuzzleMesh,
	Ear = buildEarMesh,
	FrontUpperLeg = buildFrontUpperLegMesh,
	HindUpperLeg = buildHindUpperLegMesh,
	LowerLeg = buildLowerLegMesh,
	Hoof = buildHoofMesh,
	ManeLock = buildManeLockMesh,
	Tail = buildTailMesh,
	Horn = buildHornMesh,
	WingFeather = buildWingFeatherMesh,
	SaddlePad = buildSaddlePadMesh,
	SaddleTree = buildSaddleTreeMesh,
	FeatherTuft = buildFeatherTuftMesh,
}

function HorseMeshLibrary.BuildMeshData(meshName: string): MeshData
	local fn = BUILDERS[meshName]
	if not fn then
		error("Unknown horse mesh name: " .. tostring(meshName))
	end
	return fn()
end

local function isFinite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

function HorseMeshLibrary.ValidateMeshData(data: MeshData): (boolean, string, number)
	local vertCount = #data.Vertices
	local triCount = #data.Triangles
	if vertCount < 4 then
		return false, "Too few vertices", 0
	end
	if triCount < 4 then
		return false, "Too few triangles", 0
	end
	if #data.Normals ~= vertCount then
		return false, "Normals count does not match vertices count", 0
	end

	for i, v in data.Vertices do
		if not (isFinite(v.X) and isFinite(v.Y) and isFinite(v.Z)) then
			return false, string.format("Non-finite vertex at index %d", i), 0
		end
		if math.abs(v.X) > 0.505 or math.abs(v.Y) > 0.505 or math.abs(v.Z) > 0.505 then
			return false, string.format("Vertex %d outside unit AABB: %s", i, tostring(v)), 0
		end
	end

	for i, n in data.Normals do
		if not (isFinite(n.X) and isFinite(n.Y) and isFinite(n.Z)) then
			return false, string.format("Non-finite normal at index %d", i), 0
		end
		local mag = n.Magnitude
		if mag < 0.95 or mag > 1.05 then
			return false, string.format("Normal %d not unit length (mag=%.4f)", i, mag), 0
		end
	end

	local signedVolume6 = 0
	for i, tri in data.Triangles do
		local a, b, c = tri[1], tri[2], tri[3]
		if a < 1 or a > vertCount or b < 1 or b > vertCount or c < 1 or c > vertCount then
			return false, string.format("Triangle %d has out-of-range index", i), 0
		end
		local p0 = data.Vertices[a]
		local p1 = data.Vertices[b]
		local p2 = data.Vertices[c]
		local cross = (p1 - p0):Cross(p2 - p0)
		if cross.Magnitude * 0.5 <= 1e-9 then
			return false, string.format("Degenerate triangle at index %d", i), 0
		end
		signedVolume6 += p0:Dot(p1:Cross(p2))
	end

	local signedVolume = signedVolume6 / 6
	if signedVolume <= 0 then
		return false,
			string.format("Inverted or zero signed volume (%.6f)", signedVolume),
			signedVolume
	end

	return true, "ok", signedVolume
end

-- =============================================================================
-- Layer B: Roblox EditableMesh -> Static DataModel Content Bake-Then-Destroy
-- =============================================================================

local function getRuntimeApis(): (any, any)
	local svc = assetServiceOverride
	if not svc then
		local ok, found = pcall(function()
			return game:GetService("AssetService")
		end)
		if ok then
			svc = found
		end
	end

	local contentApi = contentApiOverride
	if not contentApi then
		-- selene: allow(undefined_variable)
		local ContentGlobal: any = Content
		contentApi = ContentGlobal
	end

	return svc, contentApi
end

local function bakeMeshToPart(assetService: any, contentApi: any, data: MeshData): BasePart?
	local okEm, em = pcall(function()
		return assetService:CreateEditableMesh()
	end)
	if not okEm or not em then
		return nil
	end

	local okBuild = pcall(function()
		local vids = table.create(#data.Vertices)
		for i, v in data.Vertices do
			vids[i] = em:AddVertex(v)
		end

		local nids = table.create(#data.Normals)
		for i, n in data.Normals do
			nids[i] = em:AddNormal(n)
		end

		for _, tri in data.Triangles do
			local i1, i2, i3 = tri[1], tri[2], tri[3]
			local fid = em:AddTriangle(vids[i1], vids[i2], vids[i3])
			em:SetFaceNormals(fid, { nids[i1], nids[i2], nids[i3] })
		end

		if em.RemoveUnused then
			pcall(function()
				em:RemoveUnused()
			end)
		end
	end)

	if not okBuild then
		pcall(function()
			em:Destroy()
		end)
		return nil
	end

	local liveContent = contentApi.fromObject(em)
	local bakedContent: any = nil
	if assetService.CreateDataModelContentAsync then
		local okBake, result = pcall(function()
			return assetService:CreateDataModelContentAsync(liveContent)
		end)
		if okBake and result ~= nil then
			bakedContent = result
		end
	end

	local meshContent = if bakedContent ~= nil then bakedContent else liveContent
	local opts = {
		CollisionFidelity = Enum.CollisionFidelity.Box,
		RenderFidelity = Enum.RenderFidelity.Precise,
		FluidFidelity = Enum.FluidFidelity.UseCollisionGeometry,
	}

	local okPart, meshPart = pcall(function()
		return assetService:CreateMeshPartAsync(meshContent, opts)
	end)

	if not okPart or not meshPart then
		pcall(function()
			em:Destroy()
		end)
		return nil
	end

	-- Only destroy EditableMesh when static baked content succeeded so live fallback keeps rendering
	if bakedContent ~= nil then
		pcall(function()
			em:Destroy()
		end)
	end

	meshPart.Name = data.Name
	meshPart.Color = Color3.new(1, 1, 1)
	meshPart.Material = Enum.Material.SmoothPlastic
	meshPart.Anchored = false
	meshPart.CanCollide = false
	meshPart.Massless = true
	meshPart.CastShadow = true
	return meshPart
end

function HorseMeshLibrary.Preload(): boolean
	if preloaded then
		return available
	end
	preloaded = true
	available = false
	table.clear(templates)

	local assetService, contentApi = getRuntimeApis()
	if not assetService or not contentApi then
		return false
	end
	if not assetService.CreateEditableMesh or not assetService.CreateMeshPartAsync then
		return false
	end
	if not contentApi.fromObject then
		return false
	end

	-- Probe sequentially starting with Body so at most 1 EditableMesh is ever alive
	local probeName = HorseMeshLibrary.MeshNames[1]
	local probeData = HorseMeshLibrary.BuildMeshData(probeName)
	local probePart = bakeMeshToPart(assetService, contentApi, probeData)
	if not probePart then
		return false
	end
	templates[probeName] = probePart

	for i = 2, #HorseMeshLibrary.MeshNames do
		local meshName = HorseMeshLibrary.MeshNames[i]
		local data = HorseMeshLibrary.BuildMeshData(meshName)
		local part = bakeMeshToPart(assetService, contentApi, data)
		if part then
			templates[meshName] = part
		end
	end

	available = true
	return true
end

function HorseMeshLibrary.IsAvailable(): boolean
	return available
end

function HorseMeshLibrary.CreatePart(
	meshName: string,
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material?,
	parent: Instance
): BasePart?
	if not preloaded then
		HorseMeshLibrary.Preload()
	end
	if not available then
		return nil
	end
	local template = templates[meshName]
	if not template then
		return nil
	end

	local part = template:Clone()
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Anchored = false
	part.CanCollide = false
	part.Massless = true
	part.CastShadow = true
	part.Parent = parent
	return part
end

function HorseMeshLibrary.SetRuntimeOverridesForTests(assetServiceMock: any, contentMock: any)
	assetServiceOverride = assetServiceMock
	contentApiOverride = contentMock
end

function HorseMeshLibrary.ResetForTests()
	preloaded = false
	available = false
	table.clear(templates)
	assetServiceOverride = nil
	contentApiOverride = nil
end

return HorseMeshLibrary
