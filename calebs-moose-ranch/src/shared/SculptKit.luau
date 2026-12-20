--!strict

-- Procedural sculpting toolkit for smooth animal meshes.
--
-- A Surface is a stack of anatomical cross-sections along one axis, interpolated with a
-- cubic spline. Skin, tack, hair and markings are all generated from the same Surface, so
-- anything draped over an animal follows its contours exactly.
--
-- Meshes are authored in "design space": studs at breed scale 1.0, relative to the joint or
-- body centre they hang from. Place() scales design space per breed and records where the
-- design origin ended up (the SculptOrigin attribute), because a MeshPart's own origin is
-- always the centre of its bounding box.
--
-- Geometry code is pure Luau and runs headlessly in Lune. Only Preload() needs Roblox.

local SculptKit = {}

export type Surface = {
	-- "Z": sections run front (-Z) to back (+Z), and U points up (+Y).
	-- "Y": sections run vertically, and U points forward (-Z).
	Axis: string,
	-- { along, centre, extent toward +U, extent toward -U, half width, +U power?, -U power? }
	-- sorted by ascending `along`. A power of 2 is an ellipse; higher is boxier.
	Rings: { { number } },
	-- Muscle and bone landmarks: { x, y, z, radius, amount }, mirrored across X.
	Bumps: { { number } }?,
	Shade: ((Vector3) -> number)?,
}

export type Sculpt = {
	Vertices: { Vector3 },
	Shades: { number },
	Triangles: { { number } },
	-- Explicit normals for vertices that should shade like the surface beneath them
	Normals: { [number]: Vector3 },
}

export type MeshData = {
	Name: string,
	Vertices: { Vector3 },
	Normals: { Vector3 },
	Shades: { number },
	Triangles: { { number } },
	-- Design-space bounding box of the unit-normalized mesh
	Center: Vector3,
	Extent: Vector3,
}

export type Recipe = {
	Name: string,
	Build: (Sculpt) -> (),
}

local TAU = math.pi * 2
local MIN_EXTENT = 0.004

local function signedPow(value: number, power: number): number
	if value == 0 then
		return 0
	end
	return math.sign(value) * math.abs(value) ^ power
end

-- Cubic interpolation through a list of rows keyed by their first column
function SculptKit.Interpolate(
	rows: { { number } },
	at: number,
	column: number,
	default: number
): number
	local count = #rows
	local function value(i: number): number
		return rows[i][column] or default
	end
	if at <= rows[1][1] then
		return value(1)
	end
	if at >= rows[count][1] then
		return value(count)
	end

	local i = 1
	while rows[i + 1][1] < at do
		i += 1
	end
	local function slope(k: number): number
		local lo, hi = math.max(1, k - 1), math.min(count, k + 1)
		return (value(hi) - value(lo)) / (rows[hi][1] - rows[lo][1])
	end
	local width = rows[i + 1][1] - rows[i][1]
	local t = (at - rows[i][1]) / width
	local t2, t3 = t * t, t * t * t
	return (2 * t3 - 3 * t2 + 1) * value(i)
		+ (t3 - 2 * t2 + t) * width * slope(i)
		+ (3 * t2 - 2 * t3) * value(i + 1)
		+ (t3 - t2) * width * slope(i + 1)
end

-- Point on a surface. theta = 0 is +X, pi/2 is +U. `lift` offsets outward from the skin.
function SculptKit.Point(surface: Surface, along: number, theta: number, lift: number): Vector3
	local rings = surface.Rings
	local c, s = math.cos(theta), math.sin(theta)
	local isUpper = s >= 0
	local centre = SculptKit.Interpolate(rings, along, 2, 0)
	local extent =
		math.max(MIN_EXTENT, SculptKit.Interpolate(rings, along, if isUpper then 3 else 4, 0))
	local halfWidth = math.max(MIN_EXTENT, SculptKit.Interpolate(rings, along, 5, 0))
	local power = SculptKit.Interpolate(rings, along, if isUpper then 6 else 7, 2)

	local ux = signedPow(c, 2 / power)
	local uy = signedPow(s, 2 / power)
	local nx = signedPow(ux, power - 1) / halfWidth
	local ny = signedPow(uy, power - 1) / extent
	local mag = math.max(1e-6, math.sqrt(nx * nx + ny * ny))
	nx /= mag
	ny /= mag

	local function toSpace(x: number, u: number): Vector3
		if surface.Axis == "Z" then
			return Vector3.new(x, u, along)
		end
		return Vector3.new(x, along, -u)
	end

	local x, u = ux * halfWidth, centre + uy * extent
	local offset = lift
	if surface.Bumps then
		local at = toSpace(x, u)
		for _, b in surface.Bumps do
			for _, side in { -1, 1 } do
				local d = (at - Vector3.new(b[1] * side, b[2], b[3])).Magnitude / b[4]
				if d < 3 then
					offset += b[5] * math.exp(-d * d)
				end
			end
		end
	end
	return toSpace(x + nx * offset, u + ny * offset)
end

-- Angle on the section at `along` whose U coordinate is `u`, on the +X (side = 1) or -X side
function SculptKit.AngleAtHeight(surface: Surface, along: number, u: number, side: number): number
	local rel = u - SculptKit.Interpolate(surface.Rings, along, 2, 0)
	local isUpper = rel >= 0
	local extent = math.max(
		MIN_EXTENT,
		SculptKit.Interpolate(surface.Rings, along, if isUpper then 3 else 4, 0)
	)
	local power = SculptKit.Interpolate(surface.Rings, along, if isUpper then 6 else 7, 2)
	local ratio = math.clamp(math.abs(rel) / extent, 0, 1)
	local angle = math.asin(ratio ^ (power / 2)) * (if isUpper then 1 else -1)
	return if side >= 0 then angle else math.pi - angle
end

local function shadeAt(surface: Surface, position: Vector3): number
	return if surface.Shade then surface.Shade(position) else 1
end

-- =============================================================================
-- Closed, outward-facing primitives. Each call appends one component to the sculpt.
-- =============================================================================

local function addVertex(sculpt: Sculpt, position: Vector3, shade: number): number
	table.insert(sculpt.Vertices, position)
	table.insert(sculpt.Shades, math.clamp(shade, 0, 1))
	return #sculpt.Vertices
end

local function orientOutward(sculpt: Sculpt, firstTriangle: number)
	local volume = 0
	local origin = sculpt.Vertices[sculpt.Triangles[firstTriangle][1]]
	for i = firstTriangle, #sculpt.Triangles do
		local t = sculpt.Triangles[i]
		local a = sculpt.Vertices[t[1]] - origin
		local b = sculpt.Vertices[t[2]] - origin
		local c = sculpt.Vertices[t[3]] - origin
		volume += a:Dot(b:Cross(c))
	end
	if volume < 0 then
		for i = firstTriangle, #sculpt.Triangles do
			local t = sculpt.Triangles[i]
			t[2], t[3] = t[3], t[2]
		end
	end
end

-- Capped tube: fn(row 0..1, angle) returns a position and shade
function SculptKit.Tube(
	sculpt: Sculpt,
	rows: number,
	segments: number,
	fn: (number, number) -> (Vector3, number)
)
	local first = #sculpt.Triangles + 1
	local starts = table.create(rows)
	local centres = table.create(rows)
	local shades = table.create(rows)
	for r = 1, rows do
		starts[r] = #sculpt.Vertices
		local sum, shadeSum = Vector3.zero, 0
		for j = 0, segments - 1 do
			local position, shade = fn((r - 1) / (rows - 1), j / segments * TAU)
			addVertex(sculpt, position, shade)
			sum += position
			shadeSum += shade
		end
		centres[r] = sum / segments
		shades[r] = shadeSum / segments
	end
	for r = 1, rows - 1 do
		for j = 1, segments do
			local k = j % segments + 1
			local a, b = starts[r] + j, starts[r] + k
			local c, d = starts[r + 1] + k, starts[r + 1] + j
			table.insert(sculpt.Triangles, { a, b, c })
			table.insert(sculpt.Triangles, { a, c, d })
		end
	end
	local head = addVertex(sculpt, centres[1], shades[1])
	local tail = addVertex(sculpt, centres[rows], shades[rows])
	for j = 1, segments do
		local k = j % segments + 1
		table.insert(sculpt.Triangles, { head, starts[1] + k, starts[1] + j })
		table.insert(sculpt.Triangles, { tail, starts[rows] + j, starts[rows] + k })
	end
	orientOutward(sculpt, first)
end

-- Skin of a whole surface
function SculptKit.Skin(sculpt: Sculpt, surface: Surface, rows: number, segments: number)
	local rings = surface.Rings
	local a0, a1 = rings[1][1], rings[#rings][1]
	SculptKit.Tube(sculpt, rows, segments, function(v, theta)
		-- Denser rows near both ends keep the caps round
		local eased = 0.5 * v + 0.25 * (1 - math.cos(v * math.pi))
		local p = SculptKit.Point(surface, a0 + (a1 - a0) * eased, theta, 0)
		return p, shadeAt(surface, p)
	end)
end

-- Band wrapped fully around a surface between two sections (girths, socks, muzzles)
function SculptKit.Band(
	sculpt: Sculpt,
	surface: Surface,
	a0: number,
	a1: number,
	lift: number,
	rows: number,
	segments: number
)
	SculptKit.Tube(sculpt, rows + 2, segments, function(v, theta)
		local row = math.round(v * (rows + 1))
		local along = a0 + (a1 - a0) * math.clamp((row - 1) / (rows - 1), 0, 1)
		-- The first and last rows tuck under the skin to close the band's edges
		local edge = row == 0 or row == rows + 1
		local p = SculptKit.Point(surface, along, theta, if edge then -0.02 else lift)
		return p, shadeAt(surface, p)
	end)
end

-- Ribbon of elliptical cross-section laid along a path of { along, theta, half width, height }
function SculptKit.Ribbon(
	sculpt: Sculpt,
	surface: Surface,
	path: { { number } },
	rows: number,
	segments: number,
	strands: number?
)
	local keyed = table.create(#path)
	for i, p in path do
		keyed[i] = { (i - 1) / (#path - 1), p[1], p[2], p[3], p[4] }
	end
	SculptKit.Tube(sculpt, rows, segments, function(v, phi)
		local function at(t: number): Vector3
			return SculptKit.Point(
				surface,
				SculptKit.Interpolate(keyed, t, 2, 0),
				SculptKit.Interpolate(keyed, t, 3, 0),
				0
			)
		end
		local along = SculptKit.Interpolate(keyed, v, 2, 0)
		local theta = SculptKit.Interpolate(keyed, v, 3, 0)
		local width = math.max(MIN_EXTENT, SculptKit.Interpolate(keyed, v, 4, 0))
		local height = math.max(MIN_EXTENT, SculptKit.Interpolate(keyed, v, 5, 0))
		local centre = at(v)
		local outward = (SculptKit.Point(surface, along, theta, 0.05) - centre).Unit
		local tangent = at(math.min(1, v + 0.02)) - at(math.max(0, v - 0.02))
		local across = tangent:Cross(outward).Unit
		local shade = 1
		if strands then
			-- Alternating ridges and darker grooves read as combed hair
			local groove = math.cos(math.cos(phi) * math.pi * strands)
			height *= 1 + 0.22 * groove
			shade = 0.86 + 0.14 * groove
		end
		return centre + across * (math.cos(phi) * width) + outward * (math.sin(phi) * height), shade
	end)
end

local function skinNormal(surface: Surface, along: number, theta: number): Vector3
	local here = SculptKit.Point(surface, along, theta, 0)
	local dAlong = SculptKit.Point(surface, along + 0.01, theta, 0) - here
	local dTheta = SculptKit.Point(surface, along, theta + 0.01, 0) - here
	local normal = dAlong:Cross(dTheta).Unit
	local outward = SculptKit.Point(surface, along, theta, 0.05) - here
	return if normal:Dot(outward) < 0 then -normal else normal
end

-- Soft-edged blotch lying on a surface. Wobble gives natural, uneven outlines.
function SculptKit.Patch(
	sculpt: Sculpt,
	surface: Surface,
	along: number,
	theta: number,
	radiusAlong: number,
	radiusTheta: number,
	lift: number,
	wobble: number,
	seed: number
)
	local isLarge = radiusAlong > 0.2
	local rings, segments = if isLarge then 4 else 2, if isLarge then 24 else 8
	local first = #sculpt.Triangles + 1
	local function place(rho: number, phi: number, height: number): number
		local w = 1
			+ wobble
				* (0.6 * math.sin(phi * 2 + seed * 1.7) + 0.4 * math.sin(phi * 3 + seed * 2.9) + 0.25 * math.sin(
					phi * 5 + seed * 4.3
				))
		local p = SculptKit.Point(
			surface,
			along + rho * radiusAlong * w * math.cos(phi),
			theta + rho * radiusTheta * w * math.sin(phi),
			height
		)
		local index = addVertex(sculpt, p, shadeAt(surface, p))
		if height > -0.1 then
			sculpt.Normals[index] = skinNormal(
				surface,
				along + rho * radiusAlong * w * math.cos(phi),
				theta + rho * radiusTheta * w * math.sin(phi)
			)
		end
		return index
	end
	-- The rim dips just under the skin; small marks use a shallower dip to keep their size
	local rim = if isLarge then -0.02 else -0.006
	local centre = place(0, 0, lift)
	local starts = table.create(rings)
	for r = 1, rings do
		starts[r] = #sculpt.Vertices
		for j = 0, segments - 1 do
			place(r / rings, j / segments * TAU, if r == rings then rim else lift)
		end
	end
	local under = place(0, 0, -0.12)
	for j = 1, segments do
		local k = j % segments + 1
		table.insert(sculpt.Triangles, { centre, starts[1] + j, starts[1] + k })
		for r = 1, rings - 1 do
			local a, b = starts[r] + j, starts[r] + k
			local c, d = starts[r + 1] + k, starts[r + 1] + j
			table.insert(sculpt.Triangles, { a, c, b })
			table.insert(sculpt.Triangles, { a, d, c })
		end
		table.insert(sculpt.Triangles, { under, starts[rings] + k, starts[rings] + j })
	end
	orientOutward(sculpt, first)
end

-- Closed sheet with thickness. Both callbacks take row and column fractions in 0..1.
function SculptKit.Sheet(
	sculpt: Sculpt,
	rows: number,
	cols: number,
	outer: (number, number) -> Vector3,
	inner: (number, number) -> Vector3,
	shade: ((number, number) -> number)?
)
	local first = #sculpt.Triangles + 1
	local grids = {}
	for g, fn in { outer, inner } do
		grids[g] = table.create(rows)
		for r = 1, rows do
			grids[g][r] = table.create(cols)
			for c = 1, cols do
				local u, v = (r - 1) / (rows - 1), (c - 1) / (cols - 1)
				grids[g][r][c] = addVertex(sculpt, fn(u, v), if shade then shade(u, v) else 1)
			end
		end
	end
	local function quad(a: number, b: number, c: number, d: number)
		table.insert(sculpt.Triangles, { a, b, c })
		table.insert(sculpt.Triangles, { a, c, d })
	end
	local o, i = grids[1], grids[2]
	for r = 1, rows - 1 do
		for c = 1, cols - 1 do
			quad(o[r][c], o[r + 1][c], o[r + 1][c + 1], o[r][c + 1])
			quad(i[r][c], i[r][c + 1], i[r + 1][c + 1], i[r + 1][c])
		end
		quad(o[r][1], i[r][1], i[r + 1][1], o[r + 1][1])
		quad(o[r][cols], o[r + 1][cols], i[r + 1][cols], i[r][cols])
	end
	for c = 1, cols - 1 do
		quad(o[1][c], o[1][c + 1], i[1][c + 1], i[1][c])
		quad(o[rows][c], i[rows][c], i[rows][c + 1], o[rows][c + 1])
	end
	orientOutward(sculpt, first)
end

-- Ring of wire radius `thickness` in the YZ plane (stirrup irons, bit rings)
function SculptKit.Loop(
	sculpt: Sculpt,
	radiusY: number,
	radiusZ: number,
	thickness: number,
	power: number
)
	local around, wire = 16, 6
	local first = #sculpt.Triangles + 1
	local base = #sculpt.Vertices
	for j = 0, around - 1 do
		local t = j / around * TAU
		local y = signedPow(math.sin(t), 2 / power)
		local z = signedPow(math.cos(t), 2 / power)
		for k = 0, wire - 1 do
			local w = k / wire * TAU
			local r = math.cos(w) * thickness
			addVertex(
				sculpt,
				Vector3.new(math.sin(w) * thickness, y * (radiusY + r), z * (radiusZ + r)),
				1
			)
		end
	end
	for j = 0, around - 1 do
		for k = 0, wire - 1 do
			local j2, k2 = (j + 1) % around, (k + 1) % wire
			local a, b = base + j * wire + k + 1, base + j * wire + k2 + 1
			local c, d = base + j2 * wire + k2 + 1, base + j2 * wire + k + 1
			table.insert(sculpt.Triangles, { a, b, c })
			table.insert(sculpt.Triangles, { a, c, d })
		end
	end
	orientOutward(sculpt, first)
end

-- Tapered round limb through { x, y, z, radiusX, radiusZ } points (hair, tines, quills).
-- `strands` adds combed-hair ridges.
function SculptKit.Limb(
	sculpt: Sculpt,
	points: { { number } },
	rows: number,
	segments: number,
	strands: number?
)
	local keyed = table.create(#points)
	for i, p in points do
		keyed[i] = { (i - 1) / (#points - 1), p[1], p[2], p[3], p[4], p[5] or p[4] }
	end
	local function centreAt(v: number): Vector3
		return Vector3.new(
			SculptKit.Interpolate(keyed, v, 2, 0),
			SculptKit.Interpolate(keyed, v, 3, 0),
			SculptKit.Interpolate(keyed, v, 4, 0)
		)
	end
	SculptKit.Tube(sculpt, rows, segments, function(v, phi)
		local tangent = (centreAt(math.min(1, v + 0.02)) - centreAt(math.max(0, v - 0.02))).Unit
		local reference = if math.abs(tangent.X) > 0.8 then Vector3.yAxis else Vector3.xAxis
		local side = (reference - tangent * reference:Dot(tangent)).Unit
		local front = side:Cross(tangent)
		local rx = math.max(MIN_EXTENT, SculptKit.Interpolate(keyed, v, 5, 0))
		local rz = math.max(MIN_EXTENT, SculptKit.Interpolate(keyed, v, 6, 0))
		local shade = 1
		if strands then
			local groove = math.cos(phi * strands + v * 2.4)
			rx *= 1 + 0.10 * groove
			rz *= 1 + 0.10 * groove
			shade = 0.84 + 0.16 * groove
		end
		return centreAt(v) + side * (math.cos(phi) * rx) + front * (math.sin(phi) * rz), shade
	end)
end

-- =============================================================================
-- Finishing & validation
-- =============================================================================

function SculptKit.Finish(name: string, sculpt: Sculpt): MeshData
	local low = Vector3.new(math.huge, math.huge, math.huge)
	local high = -low
	for _, v in sculpt.Vertices do
		low = Vector3.new(math.min(low.X, v.X), math.min(low.Y, v.Y), math.min(low.Z, v.Z))
		high = Vector3.new(math.max(high.X, v.X), math.max(high.Y, v.Y), math.max(high.Z, v.Z))
	end
	local centre, extent = (low + high) * 0.5, high - low

	local accumulated = table.create(#sculpt.Vertices, Vector3.zero)
	for _, t in sculpt.Triangles do
		local a, b, c = sculpt.Vertices[t[1]], sculpt.Vertices[t[2]], sculpt.Vertices[t[3]]
		local faceNormal = (b - a):Cross(c - a)
		for _, index in t do
			accumulated[index] += faceNormal
		end
	end

	local vertices = table.create(#sculpt.Vertices)
	local normals = table.create(#sculpt.Vertices)
	for i, v in sculpt.Vertices do
		local p = v - centre
		vertices[i] = Vector3.new(p.X / extent.X, p.Y / extent.Y, p.Z / extent.Z)
		-- Normals transform by the inverse scale, so they are correct again once resized
		local n = sculpt.Normals[i] or accumulated[i]
		n = Vector3.new(n.X * extent.X, n.Y * extent.Y, n.Z * extent.Z)
		normals[i] = if n.Magnitude > 1e-12 then n.Unit else Vector3.yAxis
	end

	return {
		Name = name,
		Vertices = vertices,
		Normals = normals,
		Shades = sculpt.Shades,
		Triangles = sculpt.Triangles,
		Center = centre,
		Extent = extent,
	}
end

local function isFinite(v: Vector3): boolean
	local sum = v.X + v.Y + v.Z
	return sum == sum and math.abs(sum) ~= math.huge
end

-- Checks bounds, normals, volume, and that every edge is shared by two opposed triangles
function SculptKit.Validate(data: MeshData): (boolean, string)
	local count = #data.Vertices
	if count < 4 or #data.Normals ~= count or #data.Shades ~= count then
		return false, "Vertex attribute counts do not match"
	end
	for i, v in data.Vertices do
		if not isFinite(v) or math.max(math.abs(v.X), math.abs(v.Y), math.abs(v.Z)) > 0.501 then
			return false, string.format("Vertex %d is outside the unit box", i)
		end
		local n = data.Normals[i]
		if not isFinite(n) or math.abs(n.Magnitude - 1) > 0.01 then
			return false, string.format("Normal %d is not unit length", i)
		end
	end

	local edges: { [number]: number } = {}
	local volume = 0
	for _, t in data.Triangles do
		for k = 1, 3 do
			local key = t[k] * (count + 1) + t[k % 3 + 1]
			edges[key] = (edges[key] or 0) + 1
		end
		local a, b, c = data.Vertices[t[1]], data.Vertices[t[2]], data.Vertices[t[3]]
		volume += a:Dot(b:Cross(c))
	end
	if volume <= 0 then
		return false, "Triangles face inward"
	end
	for key, uses in edges do
		local from, to = key // (count + 1), key % (count + 1)
		if uses ~= 1 or edges[to * (count + 1) + from] ~= 1 then
			return false, string.format("Edge %d-%d is not closed", from, to)
		end
	end
	return true, "ok"
end

-- =============================================================================
-- Design-space placement
-- =============================================================================

-- CFrame of a part's design origin relative to the part itself
function SculptKit.OriginOf(part: BasePart): CFrame
	local origin = part:GetAttribute("SculptOrigin")
	return if typeof(origin) == "Vector3" then CFrame.new(origin) else CFrame.new()
end

-- =============================================================================
-- Runtime baking
-- =============================================================================

local function bake(assetService: any, contentApi: any, data: MeshData): BasePart?
	local editable: any = nil
	local ok, result = pcall(function(): any
		editable = assetService:CreateEditableMesh()
		local vertexIds = table.create(#data.Vertices)
		local normalIds = table.create(#data.Vertices)
		local colorIds = table.create(#data.Vertices)
		local shadeIds: { [number]: number } = {}
		for i, v in data.Vertices do
			vertexIds[i] = editable:AddVertex(v)
			normalIds[i] = editable:AddNormal(data.Normals[i])
			local level = math.round(math.clamp(data.Shades[i], 0, 1) * 48)
			if not shadeIds[level] then
				local value = level / 48
				shadeIds[level] = editable:AddColor(Color3.new(value, value, value), 1)
			end
			colorIds[i] = shadeIds[level]
		end
		for _, t in data.Triangles do
			local a, b, c = t[1], t[2], t[3]
			local face = editable:AddTriangle(vertexIds[a], vertexIds[b], vertexIds[c])
			editable:SetFaceNormals(face, { normalIds[a], normalIds[b], normalIds[c] })
			editable:SetFaceColors(face, { colorIds[a], colorIds[b], colorIds[c] })
		end

		-- Content that points at a live EditableMesh is not replicated to players, so only
		-- baked DataModel content is usable from the server.
		local status, content =
			assetService:CreateDataModelContentAsync(contentApi.fromObject(editable))
		if status ~= Enum.CreateContentResult.Success then
			error("CreateDataModelContentAsync returned " .. tostring(status))
		end
		return assetService:CreateMeshPartAsync(content, {
			CollisionFidelity = Enum.CollisionFidelity.Box,
			RenderFidelity = Enum.RenderFidelity.Automatic,
			FluidFidelity = Enum.FluidFidelity.UseCollisionGeometry,
		})
	end)
	if editable then
		pcall(function()
			editable:Destroy()
		end)
	end
	if not ok then
		warn(string.format("[SculptKit] Could not bake %s: %s", data.Name, tostring(result)))
		return nil
	end
	return result
end

function SculptKit.CreateLibrary(recipes: { Recipe })
	local library = { MeshNames = {} :: { string } }
	local builders: { [string]: (Sculpt) -> () } = {}
	for _, recipe in recipes do
		table.insert(library.MeshNames, recipe.Name)
		builders[recipe.Name] = recipe.Build
	end

	type Template = { Part: BasePart, Center: Vector3, Extent: Vector3 }
	local templates: { [string]: Template } = {}
	local preloaded, available = false, false
	local assetServiceOverride: any, contentOverride: any = nil, nil

	function library.BuildMeshData(name: string): MeshData
		local build = builders[name]
		if not build then
			error("Unknown mesh name: " .. tostring(name))
		end
		local sculpt: Sculpt = { Vertices = {}, Shades = {}, Triangles = {}, Normals = {} }
		build(sculpt)
		return SculptKit.Finish(name, sculpt)
	end

	-- Bakes every template. All meshes must succeed, otherwise builders use primitive shapes,
	-- so an animal is never assembled from a partial set.
	function library.Preload(): boolean
		if preloaded then
			return available
		end
		preloaded = true

		local assetService = assetServiceOverride
		if not assetService then
			local ok, service = pcall(function()
				return game:GetService("AssetService")
			end)
			assetService = if ok then service else nil
		end
		-- selene: allow(undefined_variable)
		local contentApi = contentOverride or (Content :: any)
		if not assetService or not contentApi then
			return false
		end

		for _, name in library.MeshNames do
			local data = library.BuildMeshData(name)
			local part = bake(assetService, contentApi, data)
			if not part then
				table.clear(templates)
				warn(
					"[SculptKit] Sculpted animals are disabled; using simple shapes. Turn on "
						.. "'Allow Mesh / Image APIs' under Experience Settings > Security."
				)
				return false
			end
			templates[name] = { Part = part, Center = data.Center, Extent = data.Extent }
		end
		available = true
		return true
	end

	function library.IsAvailable(): boolean
		return library.Preload()
	end

	-- Clones a sculpted part scaled from design space. Requires IsAvailable().
	function library.Place(
		meshName: string,
		partName: string,
		scale: Vector3,
		color: Color3,
		material: Enum.Material,
		parent: Instance
	): BasePart
		local template = templates[meshName]
		if not template then
			error("Sculpted mesh is not available: " .. tostring(meshName))
		end
		local part = template.Part:Clone()
		part.Name = partName
		part.Size = template.Extent * scale
		part:SetAttribute("SculptOrigin", -template.Center * scale)
		part.Color = color
		part.Material = material
		part.Anchored = false
		part.CanCollide = false
		part.Massless = true
		part.CastShadow = true
		part.Parent = parent
		return part
	end

	function library.SetRuntimeOverridesForTests(assetService: any, content: any)
		assetServiceOverride = assetService
		contentOverride = content
	end

	function library.ResetForTests()
		preloaded, available = false, false
		table.clear(templates)
		assetServiceOverride, contentOverride = nil, nil
	end

	return library
end

return SculptKit
