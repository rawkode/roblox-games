--!strict

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local SchoolCircuitLogic = require(ReplicatedStorage.Shared.SchoolCircuitLogic)

local WorldBuilder = {}

-- Warm Cozy Northern Pine Woods palette
local COLORS = {
	Grass = Color3.fromRGB(92, 146, 78),
	GrassHill = Color3.fromRGB(76, 128, 66),
	GrassPaddock = Color3.fromRGB(106, 160, 86),
	Cobble = Color3.fromRGB(178, 174, 164),
	CobbleBorder = Color3.fromRGB(142, 138, 128),
	Dirt = Color3.fromRGB(154, 118, 82),
	Sand = Color3.fromRGB(216, 190, 142),
	Water = Color3.fromRGB(72, 164, 212),
	RiverStone = Color3.fromRGB(138, 142, 140),
	LodgeCedar = Color3.fromRGB(146, 68, 48),
	BarnTimber = Color3.fromRGB(124, 82, 50),
	BarnDarkWood = Color3.fromRGB(78, 50, 32),
	BarnFloor = Color3.fromRGB(146, 112, 76),
	Cream = Color3.fromRGB(246, 238, 222),
	LogFence = Color3.fromRGB(144, 102, 66),
	RoofShingle = Color3.fromRGB(78, 62, 52),
	PineWall = Color3.fromRGB(74, 116, 86),
	PineWallDark = Color3.fromRGB(52, 86, 64),
	WillowGreen = Color3.fromRGB(122, 174, 92),
	Gold = Color3.fromRGB(255, 206, 68),
	LanternGlow = Color3.fromRGB(255, 222, 148),
	Iron = Color3.fromRGB(56, 56, 62),
	PineDark = Color3.fromRGB(44, 92, 58),
	PineMid = Color3.fromRGB(58, 112, 68),
	SpruceBlue = Color3.fromRGB(56, 102, 92),
	BirchGold = Color3.fromRGB(238, 188, 76),
	BirchAmber = Color3.fromRGB(224, 146, 68),
	BirchBark = Color3.fromRGB(234, 228, 216),
	Trunk = Color3.fromRGB(94, 64, 42),
	LilyPad = Color3.fromRGB(74, 148, 78),
	Cattail = Color3.fromRGB(112, 68, 42),
}

local HURDLE_COLORS = {
	Color3.fromRGB(223, 110, 90), -- Campfire coral
	Color3.fromRGB(92, 179, 217), -- Creek blue
	Color3.fromRGB(242, 191, 68), -- Golden pinecone
	Color3.fromRGB(142, 122, 214), -- Aurora violet
	Color3.fromRGB(94, 203, 176), -- Aurora teal
	Color3.fromRGB(63, 138, 91), -- Evergreen pine
}

local WILDFLOWER_COLORS = {
	Color3.fromRGB(250, 218, 96),
	Color3.fromRGB(238, 132, 104),
	Color3.fromRGB(148, 202, 244),
	Color3.fromRGB(246, 242, 232),
	Color3.fromRGB(192, 158, 238),
}

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	canCollide: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = if canCollide == nil then true else canCollide
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function makeMarker(parent: Instance, name: string, cframe: CFrame, size: Vector3?): Part
	local part = makePart(
		parent,
		name,
		size or Vector3.new(2, 1, 2),
		cframe,
		Color3.fromRGB(255, 255, 255),
		Enum.Material.SmoothPlastic,
		false
	)
	part.Transparency = 1
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	return part
end

local function addSurfaceText(
	part: Part,
	face: Enum.NormalId,
	labelName: string,
	text: string,
	textColor: Color3,
	bgColor: Color3?,
	bgTransparency: number?
): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SurfaceGui"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0.25
	gui.AlwaysOnTop = false
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Name = labelName
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = bgColor or Color3.fromRGB(255, 255, 255)
	label.BackgroundTransparency = if bgTransparency ~= nil then bgTransparency else 1
	label.BorderSizePixel = 0
	label.Font = Enum.Font.FredokaOne
	label.Text = text
	label.TextColor3 = textColor
	label.TextScaled = true
	label.TextWrapped = true
	label.Parent = gui

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0.06, 0)
	padding.PaddingRight = UDim.new(0.06, 0)
	padding.PaddingTop = UDim.new(0.1, 0)
	padding.PaddingBottom = UDim.new(0.1, 0)
	padding.Parent = label

	return label
end

local function addPrompt(
	parent: BasePart,
	actionText: string,
	objectText: string,
	attrs: { [string]: any }?
): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = 12
	prompt.HoldDuration = 0
	if attrs then
		for k, v in attrs do
			prompt:SetAttribute(k, v)
		end
	end
	prompt.Parent = parent
	return prompt
end

local function addLantern(parent: Instance, name: string, position: Vector3, withPost: boolean)
	if withPost then
		makePart(
			parent,
			name .. "_Post",
			Vector3.new(0.55, 6.2, 0.55),
			CFrame.new(position.X, 3.1, position.Z),
			COLORS.BarnDarkWood,
			Enum.Material.Wood
		)
		makePart(
			parent,
			name .. "_Cap",
			Vector3.new(1.3, 0.35, 1.3),
			CFrame.new(position.X, 7.1, position.Z),
			COLORS.Iron,
			Enum.Material.Metal
		)
	end

	local lampY = if withPost then 6.5 else position.Y
	local lamp = makePart(
		parent,
		name,
		Vector3.new(0.85, 1.0, 0.85),
		CFrame.new(position.X, lampY, position.Z),
		COLORS.LanternGlow,
		Enum.Material.Neon,
		false
	)
	lamp.CastShadow = false

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 214, 140)
	light.Brightness = 1.65
	light.Range = 24
	light.Shadows = false
	light.Parent = lamp
end

local function addWildflowerCluster(parent: Instance, center: Vector3, count: number, seed: number)
	local rng = Random.new(seed)
	local bush = makePart(
		parent,
		"FernShrub",
		Vector3.new(2.5, 0.95, 2.5),
		CFrame.new(center.X, 0.42, center.Z),
		Color3.fromRGB(64, 122, 62),
		Enum.Material.Grass,
		false
	)
	local bushMesh = Instance.new("SpecialMesh")
	bushMesh.MeshType = Enum.MeshType.Sphere
	bushMesh.Parent = bush
	bush.CastShadow = false

	for i = 1, count do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(0.3, 1.3)
		local flower = makePart(
			parent,
			"Wildflower_" .. tostring(i),
			Vector3.new(0.55, 0.55, 0.55),
			CFrame.new(center.X + math.cos(angle) * dist, 0.85, center.Z + math.sin(angle) * dist),
			WILDFLOWER_COLORS[rng:NextInteger(1, #WILDFLOWER_COLORS)],
			Enum.Material.SmoothPlastic,
			false
		)
		flower.Shape = Enum.PartType.Ball
		flower.CastShadow = false
	end
end

local function addWillowBundle(parent: Instance, name: string, cframe: CFrame, size: Vector3?)
	local s = size or Vector3.new(3.2, 1.8, 1.9)
	local bundle = makePart(parent, name, s, cframe, COLORS.WillowGreen, Enum.Material.Grass)
	makePart(
		parent,
		name .. "_Tie1",
		Vector3.new(0.14, s.Y + 0.06, s.Z + 0.06),
		cframe * CFrame.new(-s.X * 0.25, 0, 0),
		COLORS.BarnTimber,
		Enum.Material.Wood,
		false
	)
	makePart(
		parent,
		name .. "_Tie2",
		Vector3.new(0.14, s.Y + 0.06, s.Z + 0.06),
		cframe * CFrame.new(s.X * 0.25, 0, 0),
		COLORS.BarnTimber,
		Enum.Material.Wood,
		false
	)
	return bundle
end

local function addFenceSegment(
	parent: Instance,
	baseCF: CFrame,
	p1: Vector3,
	p2: Vector3,
	color: Color3,
	postHeight: number,
	includeEndPost: boolean
)
	local diff = p2 - p1
	local len = diff.Magnitude
	if len < 0.5 then
		return
	end

	local steps = math.max(1, math.round(len / 9))
	for i = 0, steps - 1 do
		local t0 = i / steps
		local t1 = (i + 1) / steps
		local a = p1:Lerp(p2, t0)
		local b = p1:Lerp(p2, t1)
		local mid = (a + b) * 0.5
		local segLen = (b - a).Magnitude
		local segCF = baseCF * CFrame.lookAt(mid, b)

		makePart(
			parent,
			"FencePost",
			Vector3.new(0.65, postHeight, 0.65),
			baseCF * CFrame.new(a.X, postHeight * 0.5, a.Z),
			color,
			Enum.Material.Wood
		)

		makePart(
			parent,
			"FenceRailTop",
			Vector3.new(0.32, 0.36, segLen),
			segCF * CFrame.new(0, postHeight * 0.80, 0),
			color,
			Enum.Material.Wood
		)
		makePart(
			parent,
			"FenceRailMid",
			Vector3.new(0.32, 0.36, segLen),
			segCF * CFrame.new(0, postHeight * 0.44, 0),
			color,
			Enum.Material.Wood
		)
	end

	if includeEndPost then
		makePart(
			parent,
			"FencePost",
			Vector3.new(0.65, postHeight, 0.65),
			baseCF * CFrame.new(p2.X, postHeight * 0.5, p2.Z),
			color,
			Enum.Material.Wood
		)
	end
end

local function addGabledRoof(
	parent: Instance,
	baseCF: CFrame,
	width: number,
	depth: number,
	eaveY: number,
	peakHeight: number,
	roofColor: Color3,
	trimColor: Color3
)
	local halfW = width * 0.5 + 1.6
	local slopeLen = math.sqrt(halfW * halfW + peakHeight * peakHeight)
	local pitch = math.atan2(peakHeight, halfW)
	local roofDepth = depth + 2.8

	local leftCF = baseCF
		* CFrame.new(-halfW * 0.5, eaveY + peakHeight * 0.5, 0)
		* CFrame.Angles(0, 0, pitch)
	makePart(
		parent,
		"RoofLeft",
		Vector3.new(slopeLen, 0.65, roofDepth),
		leftCF,
		roofColor,
		Enum.Material.Slate
	)

	local rightCF = baseCF
		* CFrame.new(halfW * 0.5, eaveY + peakHeight * 0.5, 0)
		* CFrame.Angles(0, 0, -pitch)
	makePart(
		parent,
		"RoofRight",
		Vector3.new(slopeLen, 0.65, roofDepth),
		rightCF,
		roofColor,
		Enum.Material.Slate
	)

	makePart(
		parent,
		"RoofRidge",
		Vector3.new(1.1, 0.9, roofDepth + 0.3),
		baseCF * CFrame.new(0, eaveY + peakHeight + 0.15, 0),
		trimColor,
		Enum.Material.Wood
	)
end

local function addGableTriangle(
	parent: Instance,
	baseCF: CFrame,
	width: number,
	eaveY: number,
	peakHeight: number,
	zOffset: number,
	thickness: number,
	color: Color3
)
	local steps = 5
	for i = 0, steps - 1 do
		local frac = (i + 0.5) / steps
		local rowW = width * (1 - frac)
		local rowH = peakHeight / steps
		makePart(
			parent,
			"Gable",
			Vector3.new(rowW, rowH + 0.1, thickness),
			baseCF * CFrame.new(0, eaveY + i * rowH + rowH * 0.5, zOffset),
			color,
			Enum.Material.WoodPlanks
		)
	end
end

local function addNorthernPine(parent: Instance, pos: Vector3, scale: number, blueSpruce: boolean)
	local tree = Instance.new("Model")
	tree.Name = if blueSpruce then "BlueSpruceTree" else "NorthernPineTree"
	tree.Parent = parent

	makePart(
		tree,
		"Trunk",
		Vector3.new(1.8 * scale, 7.6 * scale, 1.8 * scale),
		CFrame.new(pos.X, 3.8 * scale, pos.Z),
		COLORS.Trunk,
		Enum.Material.Wood
	)

	local colA = if blueSpruce then COLORS.SpruceBlue else COLORS.PineDark
	local colB = if blueSpruce then COLORS.PineMid else COLORS.PineMid

	local tiers = {
		{ Y = 7.4, W = 10.0, H = 5.6, Color = colA },
		{ Y = 11.6, W = 8.0, H = 5.2, Color = colB },
		{ Y = 15.4, W = 5.6, H = 4.6, Color = colA },
		{ Y = 18.6, W = 3.2, H = 3.8, Color = colB },
	}
	for idx, tier in tiers do
		local layer = makePart(
			tree,
			"Foliage_" .. tostring(idx),
			Vector3.new(tier.W * scale, tier.H * scale, tier.W * scale),
			CFrame.new(pos.X, tier.Y * scale, pos.Z) * CFrame.Angles(0, idx * 0.785, 0),
			tier.Color,
			Enum.Material.Grass,
			false
		)
		layer.CastShadow = true
	end
end

local function addGoldenBirchTree(parent: Instance, pos: Vector3, scale: number, tint: Color3)
	local tree = Instance.new("Model")
	tree.Name = "GoldenBirchTree"
	tree.Parent = parent

	makePart(
		tree,
		"Trunk",
		Vector3.new(1.45 * scale, 8.6 * scale, 1.45 * scale),
		CFrame.new(pos.X, 4.3 * scale, pos.Z),
		COLORS.BirchBark,
		Enum.Material.Wood
	)

	local puffs = {
		{ Offset = Vector3.new(0, 10.8, 0), Size = 8.2 },
		{ Offset = Vector3.new(-3.0, 9.4, 1.4), Size = 5.6 },
		{ Offset = Vector3.new(3.0, 9.6, -1.5), Size = 5.8 },
		{ Offset = Vector3.new(1.4, 10.0, 2.7), Size = 5.2 },
		{ Offset = Vector3.new(-1.8, 10.2, -2.4), Size = 5.0 },
	}
	for idx, puff in puffs do
		local ball = makePart(
			tree,
			"Canopy_" .. tostring(idx),
			Vector3.new(puff.Size * scale, puff.Size * 0.85 * scale, puff.Size * scale),
			CFrame.new(pos + puff.Offset * scale),
			tint,
			Enum.Material.SmoothPlastic,
			false
		)
		local puffMesh = Instance.new("SpecialMesh")
		puffMesh.MeshType = Enum.MeshType.Sphere
		puffMesh.Parent = ball
	end
end

local function configureLighting()
	Lighting.ClockTime = 15.8
	Lighting.Brightness = 2.25
	Lighting.GlobalShadows = true
	Lighting.Ambient = Color3.fromRGB(114, 110, 98)
	Lighting.OutdoorAmbient = Color3.fromRGB(152, 144, 126)
	Lighting.EnvironmentDiffuseScale = 0.65
	Lighting.EnvironmentSpecularScale = 0.5
	Lighting.ShadowSoftness = 0.35

	for _, name in { "CalebAtmosphere", "CalebBloom", "CalebSunRays" } do
		local existing = Lighting:FindFirstChild(name)
		if existing then
			existing:Destroy()
		end
	end
	for _, child in Lighting:GetChildren() do
		if child:IsA("Atmosphere") or child:IsA("BloomEffect") or child:IsA("SunRaysEffect") then
			child:Destroy()
		end
	end

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = "CalebAtmosphere"
	atmosphere.Density = 0.26
	atmosphere.Offset = 0.24
	atmosphere.Color = Color3.fromRGB(246, 226, 188)
	atmosphere.Decay = Color3.fromRGB(218, 198, 162)
	atmosphere.Glare = 0.22
	atmosphere.Haze = 0.8
	atmosphere.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Name = "CalebBloom"
	bloom.Intensity = 0.34
	bloom.Size = 24
	bloom.Threshold = 1.6
	bloom.Parent = Lighting

	local sunRays = Instance.new("SunRaysEffect")
	sunRays.Name = "CalebSunRays"
	sunRays.Intensity = 0.09
	sunRays.Spread = 0.65
	sunRays.Parent = Lighting
end

local function clearPreviousWorld()
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate then
		baseplate:Destroy()
	end

	for _, name in
		{
			"CalebWorld",
			"RanchPlots",
			"ArenaHurdles",
			"SchoolMarkers",
			"TrailCoins",
			"Moose",
			"FX",
		}
	do
		local existing = Workspace:FindFirstChild(name)
		if existing then
			existing:Destroy()
		end
	end
end

local function buildGroundAndPerimeter(worldFolder: Folder)
	-- Lush 900x8x900 northern pine clearing ground with top surface at Y = 0
	makePart(
		worldFolder,
		"PineClearingGround",
		Vector3.new(900, 8, 900),
		CFrame.new(0, -4, 0),
		COLORS.Grass,
		Enum.Material.Grass
	)

	-- Rolling forested northern hills outside trail loop (radius 305..400)
	local hillsFolder = Instance.new("Folder")
	hillsFolder.Name = "Hills"
	hillsFolder.Parent = worldFolder

	local hillRng = Random.new(42)
	for i = 1, 22 do
		local angle = ((i - 1) / 22) * math.pi * 2 + hillRng:NextNumber(-0.08, 0.08)
		local dist = hillRng:NextNumber(305, 398)
		local width = hillRng:NextNumber(78, 134)
		local height = hillRng:NextNumber(28, 58)
		local hill = makePart(
			hillsFolder,
			"Hill_" .. tostring(i),
			Vector3.new(width, height, width * hillRng:NextNumber(0.85, 1.2)),
			CFrame.new(math.cos(angle) * dist, height * 0.14 - 2, math.sin(angle) * dist)
				* CFrame.Angles(0, hillRng:NextNumber(0, math.pi), 0),
			if i % 2 == 0 then COLORS.GrassHill else COLORS.Grass,
			Enum.Material.Grass,
			true
		)
		local hillMesh = Instance.new("SpecialMesh")
		hillMesh.MeshType = Enum.MeshType.Sphere
		hillMesh.Parent = hill
	end

	-- Tall Northern Pines, Blue Spruces & Golden Birch trees strictly outside trail loop
	local treesFolder = Instance.new("Folder")
	treesFolder.Name = "Trees"
	treesFolder.Parent = worldFolder

	local birchPalette = {
		COLORS.BirchGold,
		COLORS.BirchAmber,
	}

	local treeRng = Random.new(2026)
	local treeCount = 54
	for i = 1, treeCount do
		local angle = ((i - 1) / treeCount) * math.pi * 2 + treeRng:NextNumber(-0.04, 0.04)
		local x = math.cos(angle) * treeRng:NextNumber(258, 352)
		local z = math.sin(angle) * treeRng:NextNumber(258, 352)
		if math.abs(x) < 16 and z < -230 then
			x += if x >= 0 then 28 else -28
		end

		local scale = treeRng:NextNumber(0.95, 1.55)
		if i % 4 == 0 then
			addGoldenBirchTree(
				treesFolder,
				Vector3.new(x, 0, z),
				scale * 0.92,
				birchPalette[treeRng:NextInteger(1, #birchPalette)]
			)
		else
			addNorthernPine(treesFolder, Vector3.new(x, 0, z), scale, i % 3 == 0)
		end
	end
end

-- Top heights of the flat ground overlays. Surfaces that overlap at the same height flicker as the
-- camera moves, so each layer sits visibly above the ones it can cross. None of them collide.
local GROUND_LAYER = {
	Path = 0.05,
	TrailLow = 0.06,
	TrailHigh = 0.11,
	PlazaCurb = 0.10,
	PlazaCobble = 0.15,
	PlazaMedallion = 0.20,
}
local PLAZA_PATH_RADIUS = 29.6

local function buildPathSpoke(parent: Instance, p1: Vector3, p2: Vector3, width: number)
	local diff = p2 - p1
	local len = diff.Magnitude
	if len < 1 then
		return
	end
	local mid = (p1 + p2) * 0.5
	local cf = CFrame.lookAt(Vector3.new(mid.X, 0, mid.Z), Vector3.new(p2.X, 0, p2.Z))
	makePart(
		parent,
		"PathSpoke",
		Vector3.new(width, GROUND_LAYER.Path * 2, len),
		cf,
		COLORS.Dirt,
		Enum.Material.Ground,
		false
	)
end

-- Starts a path under the plaza's curb ring instead of beneath the cobbles
local function buildPlazaPath(parent: Instance, from: Vector3, to: Vector3, width: number)
	local direction = (to - from).Unit
	local along = from:Dot(direction)
	local reach = math.sqrt(along * along - from:Dot(from) + PLAZA_PATH_RADIUS ^ 2) - along
	buildPathSpoke(parent, from + direction * reach, to, width)
end

local function buildPlaza(worldFolder: Folder)
	local plazaPos = Config.WORLD_POSITIONS.Plaza
	local origin = Vector3.new(plazaPos[1], plazaPos[2], plazaPos[3])

	local plaza = Instance.new("Model")
	plaza.Name = "CentralPlaza"
	plaza.Parent = worldFolder

	local curb = makePart(
		plaza,
		"CobbleCurb",
		Vector3.new(GROUND_LAYER.PlazaCurb * 2, 62, 62),
		CFrame.new(origin.X, 0.0, origin.Z) * CFrame.Angles(0, 0, math.rad(90)),
		COLORS.CobbleBorder,
		Enum.Material.Cobblestone,
		false
	)
	curb.Shape = Enum.PartType.Cylinder

	local cobble = makePart(
		plaza,
		"CobbleCircle",
		Vector3.new(GROUND_LAYER.PlazaCobble * 2, 58, 58),
		CFrame.new(origin.X, 0.0, origin.Z) * CFrame.Angles(0, 0, math.rad(90)),
		COLORS.Cobble,
		Enum.Material.Cobblestone,
		false
	)
	cobble.Shape = Enum.PartType.Cylinder

	local centerPad = makePart(
		plaza,
		"CenterMedallion",
		Vector3.new(GROUND_LAYER.PlazaMedallion * 2, 12, 12),
		CFrame.new(origin.X, 0.0, origin.Z) * CFrame.Angles(0, 0, math.rad(90)),
		COLORS.Cream,
		Enum.Material.SmoothPlastic,
		false
	)
	centerPad.Shape = Enum.PartType.Cylinder

	-- SpawnLocation at (0, 0.5, 10) facing toward plaza center/welcome arch
	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "SpawnLocation"
	spawnLoc.Size = Vector3.new(10, 1, 10)
	spawnLoc.CFrame = CFrame.lookAt(Vector3.new(0, 0.5, 10), Vector3.new(0, 0.5, 0))
	spawnLoc.Anchored = true
	spawnLoc.Neutral = true
	spawnLoc.Duration = 0
	spawnLoc.Transparency = 1
	spawnLoc.CanCollide = false
	spawnLoc.Parent = plaza

	-- Grand timber ranch welcome arch at north edge of plaza
	local archZ = -24
	local archPostX = 11.5
	makePart(
		plaza,
		"WelcomeArch_PostL",
		Vector3.new(1.5, 13.4, 1.5),
		CFrame.new(-archPostX, 6.7, archZ),
		COLORS.BarnDarkWood,
		Enum.Material.Wood
	)
	makePart(
		plaza,
		"WelcomeArch_PostR",
		Vector3.new(1.5, 13.4, 1.5),
		CFrame.new(archPostX, 6.7, archZ),
		COLORS.BarnDarkWood,
		Enum.Material.Wood
	)
	makePart(
		plaza,
		"WelcomeArch_Beam",
		Vector3.new(27, 1.6, 1.8),
		CFrame.new(0, 13.5, archZ),
		COLORS.BarnDarkWood,
		Enum.Material.Wood
	)
	makePart(
		plaza,
		"WelcomeArch_Roof",
		Vector3.new(29, 0.85, 3.4),
		CFrame.new(0, 14.6, archZ),
		COLORS.RoofShingle,
		Enum.Material.Slate
	)
	local signBoard = makePart(
		plaza,
		"WelcomeSign",
		Vector3.new(20, 3.8, 0.65),
		CFrame.new(0, 12.8, archZ),
		COLORS.Cream,
		Enum.Material.WoodPlanks
	)
	addSurfaceText(
		signBoard,
		Enum.NormalId.Back,
		"Label",
		"Caleb's Moose Ranch",
		COLORS.BarnDarkWood,
		COLORS.Cream,
		0
	)
	addSurfaceText(
		signBoard,
		Enum.NormalId.Front,
		"LabelBack",
		"Caleb's Moose Ranch",
		COLORS.BarnDarkWood,
		COLORS.Cream,
		0
	)

	addLantern(plaza, "ArchLanternL", Vector3.new(-archPostX + 1.6, 11.6, archZ + 0.6), false)
	addLantern(plaza, "ArchLanternR", Vector3.new(archPostX - 1.6, 11.6, archZ + 0.6), false)

	local lanternAngles = { 30, 60, 120, 150, 210, 330 }
	for idx, deg in lanternAngles do
		local rad = math.rad(deg)
		addLantern(
			plaza,
			"PlazaLantern_" .. tostring(idx),
			Vector3.new(math.cos(rad) * 28, 0, math.sin(rad) * 28),
			true
		)
	end

	local flowerAngles = { 0, 90, 180, 240, 300 }
	for idx, deg in flowerAngles do
		local rad = math.rad(deg)
		local pos = Vector3.new(math.cos(rad) * 23, 0, math.sin(rad) * 23)
		addWildflowerCluster(plaza, pos, 5, 100 + idx)
	end

	-- Dirt spoke paths connecting Plaza to Adoption Lodge, Gear Shop, Arena, and Plots
	local adoptionPos = Config.WORLD_POSITIONS.AdoptionLodge
	local shopPos = Config.WORLD_POSITIONS.GearShop
	local arenaPos = Config.WORLD_POSITIONS.Arena
	buildPlazaPath(
		plaza,
		Vector3.new(-16, 0, -16),
		Vector3.new(adoptionPos[1], 0, adoptionPos[3]),
		8
	)
	buildPlazaPath(plaza, Vector3.new(16, 0, -16), Vector3.new(shopPos[1], 0, shopPos[3]), 8)
	buildPlazaPath(plaza, Vector3.new(0, 0, -24), Vector3.new(arenaPos[1], 0, arenaPos[3] + 35), 11)

	for _, deg in Config.PLOT_ANGLES_DEG do
		local rad = math.rad(deg)
		local startPt = Vector3.new(math.cos(rad) * 28, 0, math.sin(rad) * 28)
		local endPt = Vector3.new(
			math.cos(rad) * (Config.PLOT_RADIUS - 14),
			0,
			math.sin(rad) * (Config.PLOT_RADIUS - 14)
		)
		buildPlazaPath(plaza, startPt, endPt, 7)
	end
end

local function buildAdoptionLodge(worldFolder: Folder)
	local posArr = Config.WORLD_POSITIONS.AdoptionLodge
	local basePos = Vector3.new(posArr[1], posArr[2], posArr[3])
	local baseCF = CFrame.lookAt(basePos, Vector3.new(0, 0, 0))

	local lodge = Instance.new("Model")
	lodge.Name = "AdoptionLodge"
	lodge.Parent = worldFolder

	makePart(
		lodge,
		"Floor",
		Vector3.new(36, 0.24, 24),
		baseCF * CFrame.new(0, 0.12, 0),
		COLORS.BarnFloor,
		Enum.Material.WoodPlanks,
		false
	)

	makePart(
		lodge,
		"BackWall",
		Vector3.new(36, 12, 1.2),
		baseCF * CFrame.new(0, 6, 11.4),
		COLORS.LodgeCedar,
		Enum.Material.WoodPlanks
	)
	makePart(
		lodge,
		"LeftWall",
		Vector3.new(1.2, 12, 24),
		baseCF * CFrame.new(-17.4, 6, 0),
		COLORS.LodgeCedar,
		Enum.Material.WoodPlanks
	)
	makePart(
		lodge,
		"RightWall",
		Vector3.new(1.2, 12, 24),
		baseCF * CFrame.new(17.4, 6, 0),
		COLORS.LodgeCedar,
		Enum.Material.WoodPlanks
	)
	makePart(
		lodge,
		"FrontWallL",
		Vector3.new(9, 12, 1.2),
		baseCF * CFrame.new(-13.5, 6, -11.4),
		COLORS.LodgeCedar,
		Enum.Material.WoodPlanks
	)
	makePart(
		lodge,
		"FrontWallR",
		Vector3.new(9, 12, 1.2),
		baseCF * CFrame.new(13.5, 6, -11.4),
		COLORS.LodgeCedar,
		Enum.Material.WoodPlanks
	)
	makePart(
		lodge,
		"FrontHeader",
		Vector3.new(19, 2.2, 1.3),
		baseCF * CFrame.new(0, 10.9, -11.4),
		COLORS.BarnDarkWood,
		Enum.Material.Wood
	)

	for _, xSign in { -1, 1 } do
		for _, zSign in { -1, 1 } do
			makePart(
				lodge,
				"CornerTimber",
				Vector3.new(1.6, 12.2, 1.6),
				baseCF * CFrame.new(xSign * 17.5, 6.1, zSign * 11.5),
				COLORS.BarnDarkWood,
				Enum.Material.Wood
			)
		end
	end

	addGableTriangle(lodge, baseCF, 36, 12, 7.5, -11.4, 1.1, COLORS.LodgeCedar)
	addGableTriangle(lodge, baseCF, 36, 12, 7.5, 11.4, 1.1, COLORS.LodgeCedar)
	addGabledRoof(lodge, baseCF, 36, 24, 12, 7.5, COLORS.RoofShingle, COLORS.BarnDarkWood)

	-- Decorative golden moose antler crest above the lodge sign
	for _, side in { -1, 1 } do
		makePart(
			lodge,
			"CrestAntler_" .. (if side < 0 then "L" else "R"),
			Vector3.new(3.4, 0.5, 0.4),
			baseCF * CFrame.new(side * 2.1, 16.6, -12.1) * CFrame.Angles(0, 0, math.rad(side * 22)),
			COLORS.Gold,
			Enum.Material.SmoothPlastic,
			false
		)
	end

	local sign = makePart(
		lodge,
		"LodgeSign",
		Vector3.new(18, 3.0, 0.5),
		baseCF * CFrame.new(0, 14.2, -12.1),
		COLORS.Cream,
		Enum.Material.WoodPlanks
	)
	addSurfaceText(
		sign,
		Enum.NormalId.Front,
		"Label",
		"Moose Adoption Lodge",
		COLORS.LodgeCedar,
		COLORS.Cream,
		0
	)

	addLantern(lodge, "AdoptionLanternL", (baseCF * CFrame.new(-10.2, 9.5, -12.8)).Position, false)
	addLantern(lodge, "AdoptionLanternR", (baseCF * CFrame.new(10.2, 9.5, -12.8)).Position, false)

	-- 3 showcase preview stalls & PreviewSpawn_1..3 markers
	local dividerXs = { -6, 6 }
	for _, dx in dividerXs do
		makePart(
			lodge,
			"PreviewDivider",
			Vector3.new(0.6, 4.2, 10),
			baseCF * CFrame.new(dx, 2.2, 5.5),
			COLORS.LogFence,
			Enum.Material.Wood
		)
	end
	local previewXs = { -11.5, 0, 11.5 }
	for i, px in previewXs do
		local spawnCF = baseCF * CFrame.new(px, 0.25, 5.2)
		makeMarker(lodge, "PreviewSpawn_" .. tostring(i), spawnCF, Vector3.new(2, 1, 2))
		makePart(
			lodge,
			"PreviewRail_" .. tostring(i),
			Vector3.new(9.5, 2.6, 0.45),
			baseCF * CFrame.new(px, 1.4, 0.4),
			COLORS.LogFence,
			Enum.Material.Wood
		)
		addWillowBundle(
			lodge,
			"PreviewWillow_" .. tostring(i),
			baseCF * CFrame.new(px + 2.6, 1.0, 9.2),
			Vector3.new(2.4, 1.4, 1.5)
		)
	end

	-- Interactive AdoptionDesk near entrance
	local desk = makePart(
		lodge,
		"AdoptionDesk",
		Vector3.new(6.8, 3.2, 2.6),
		baseCF * CFrame.new(0, 1.6, -12.2),
		COLORS.BarnTimber,
		Enum.Material.WoodPlanks
	)
	makePart(
		lodge,
		"AdoptionDeskTop",
		Vector3.new(7.4, 0.4, 3.1),
		baseCF * CFrame.new(0, 3.3, -12.2),
		COLORS.Cream,
		Enum.Material.Wood
	)
	addPrompt(desk, "Adopt a Moose", "Moose Adoption Lodge", { OpenPanel = "Adoption" })

	addWildflowerCluster(lodge, (baseCF * CFrame.new(-15, 0, -14.2)).Position, 5, 201)
	addWildflowerCluster(lodge, (baseCF * CFrame.new(15, 0, -14.2)).Position, 5, 202)
end

local function buildGearShop(worldFolder: Folder)
	local posArr = Config.WORLD_POSITIONS.GearShop
	local basePos = Vector3.new(posArr[1], posArr[2], posArr[3])
	local baseCF = CFrame.lookAt(basePos, Vector3.new(0, 0, 0))

	local shop = Instance.new("Model")
	shop.Name = "GearShop"
	shop.Parent = worldFolder

	makePart(
		shop,
		"Deck",
		Vector3.new(28, 0.36, 20),
		baseCF * CFrame.new(0, 0.18, 0),
		COLORS.BarnFloor,
		Enum.Material.WoodPlanks,
		false
	)

	makePart(
		shop,
		"BackWall",
		Vector3.new(28, 10.5, 1.1),
		baseCF * CFrame.new(0, 5.4, 9.4),
		COLORS.PineWall,
		Enum.Material.WoodPlanks
	)
	makePart(
		shop,
		"LeftWall",
		Vector3.new(1.1, 10.5, 20),
		baseCF * CFrame.new(-13.4, 5.4, 0),
		COLORS.PineWall,
		Enum.Material.WoodPlanks
	)
	makePart(
		shop,
		"RightWall",
		Vector3.new(1.1, 10.5, 20),
		baseCF * CFrame.new(13.4, 5.4, 0),
		COLORS.PineWall,
		Enum.Material.WoodPlanks
	)

	for _, xSign in { -1, 1 } do
		makePart(
			shop,
			"FrontPost",
			Vector3.new(1.2, 10.5, 1.2),
			baseCF * CFrame.new(xSign * 13.3, 5.4, -9.2),
			COLORS.BarnDarkWood,
			Enum.Material.Wood
		)
	end

	addGableTriangle(shop, baseCF, 28, 10.5, 5.5, -9.2, 0.9, COLORS.PineWallDark)
	addGableTriangle(shop, baseCF, 28, 10.5, 5.5, 9.4, 0.9, COLORS.PineWallDark)
	addGabledRoof(shop, baseCF, 28, 20, 10.5, 5.5, COLORS.PineWallDark, COLORS.Cream)

	-- Striped evergreen/cream awning over the counter
	local stripeCount = 7
	local stripeWidth = 28 / stripeCount
	for i = 0, stripeCount - 1 do
		local sx = -14 + stripeWidth * (i + 0.5)
		makePart(
			shop,
			"AwningStripe_" .. tostring(i + 1),
			Vector3.new(stripeWidth, 0.35, 5.6),
			baseCF * CFrame.new(sx, 8.9, -11.4) * CFrame.Angles(math.rad(-20), 0, 0),
			if i % 2 == 0 then COLORS.Cream else COLORS.PineWall,
			Enum.Material.Fabric
		)
	end

	local sign = makePart(
		shop,
		"ShopSign",
		Vector3.new(17, 2.8, 0.5),
		baseCF * CFrame.new(0, 12.6, -10.1),
		COLORS.Cream,
		Enum.Material.WoodPlanks
	)
	addSurfaceText(
		sign,
		Enum.NormalId.Front,
		"Label",
		"Gear & Feed Shop",
		COLORS.PineWallDark,
		COLORS.Cream,
		0
	)

	addLantern(shop, "ShopLanternL", (baseCF * CFrame.new(-11.2, 8.5, -10.5)).Position, false)
	addLantern(shop, "ShopLanternR", (baseCF * CFrame.new(11.2, 8.5, -10.5)).Position, false)

	local counter = makePart(
		shop,
		"ShopCounter",
		Vector3.new(14, 3.2, 2.8),
		baseCF * CFrame.new(0, 1.8, -7.2),
		COLORS.BarnTimber,
		Enum.Material.WoodPlanks
	)
	makePart(
		shop,
		"ShopCounterTop",
		Vector3.new(14.8, 0.4, 3.4),
		baseCF * CFrame.new(0, 3.55, -7.2),
		COLORS.Cream,
		Enum.Material.Wood
	)
	addPrompt(counter, "Shop Gear & Treats", "Gear & Feed Shop", { OpenPanel = "GearShop" })

	-- Moose treat crates on counter (Apples, Wild Berries, Golden Maple)
	local crateSpecs = {
		{
			Name = "AppleCrate",
			Offset = Vector3.new(-4.5, 4.3, -7.2),
			ItemColor = Color3.fromRGB(224, 72, 66),
		},
		{
			Name = "BerryCrate",
			Offset = Vector3.new(0, 4.3, -7.2),
			ItemColor = Color3.fromRGB(142, 86, 188),
		},
		{
			Name = "MapleCrate",
			Offset = Vector3.new(4.5, 4.3, -7.2),
			ItemColor = Color3.fromRGB(246, 188, 72),
		},
	}
	for _, spec in crateSpecs do
		makePart(
			shop,
			spec.Name,
			Vector3.new(2.2, 1.1, 1.8),
			baseCF * CFrame.new(spec.Offset),
			COLORS.BarnTimber,
			Enum.Material.Wood
		)
		for j = -1, 1 do
			local treat = makePart(
				shop,
				spec.Name .. "_Item" .. tostring(j + 2),
				Vector3.new(0.55, 0.55, 0.55),
				baseCF * CFrame.new(spec.Offset + Vector3.new(j * 0.58, 0.65, 0)),
				spec.ItemColor,
				Enum.Material.SmoothPlastic,
				false
			)
			treat.Shape = Enum.PartType.Ball
		end
	end

	-- Display shelf on back wall with colorful blankets
	makePart(
		shop,
		"DisplayShelf",
		Vector3.new(18, 0.5, 2.2),
		baseCF * CFrame.new(0, 4.5, 7.6),
		COLORS.Cream,
		Enum.Material.Wood
	)
	local blanketColors = {
		Color3.fromRGB(214, 88, 92),
		Color3.fromRGB(66, 146, 98),
		Color3.fromRGB(92, 198, 178),
		Color3.fromRGB(116, 184, 236),
		Color3.fromRGB(242, 198, 84),
	}
	for idx, col in blanketColors do
		makePart(
			shop,
			"BlanketDisplay_" .. tostring(idx),
			Vector3.new(2.5, 1.6, 1.4),
			baseCF * CFrame.new(-7.2 + (idx - 1) * 3.6, 5.5, 7.6),
			col,
			Enum.Material.Fabric
		)
	end

	addWillowBundle(shop, "ShopWillow_1", baseCF * CFrame.new(-10.5, 0.9, -12.6))
	addWillowBundle(shop, "ShopWillow_2", baseCF * CFrame.new(-10.5, 2.7, -12.6))
	addWillowBundle(shop, "ShopWillow_3", baseCF * CFrame.new(10.5, 0.9, -12.6))

	addWildflowerCluster(shop, (baseCF * CFrame.new(15.5, 0, -10.5)).Position, 5, 301)
end

local function buildHurdle(
	parent: Instance,
	index: number,
	cframe: CFrame,
	accentColor: Color3
): Model
	local hurdle = Instance.new("Model")
	hurdle.Name = "Hurdle_" .. tostring(index)
	hurdle.Parent = parent

	local span = 12
	local halfSpan = span * 0.5

	for _, side in { -1, 1 } do
		local x = side * (halfSpan + 0.5)
		local suffix = if side == -1 then "Left" else "Right"
		local post = makePart(
			hurdle,
			"Wing" .. suffix,
			Vector3.new(0.85, 5.0, 0.85),
			cframe * CFrame.new(x, 2.5, 0),
			COLORS.BarnTimber,
			Enum.Material.Wood
		)
		makePart(
			hurdle,
			"Foot" .. suffix,
			Vector3.new(1.1, 0.5, 3.4),
			cframe * CFrame.new(x, 0.25, 0),
			COLORS.BarnDarkWood,
			Enum.Material.Wood
		)
		makePart(
			hurdle,
			"WingBoard" .. suffix,
			Vector3.new(0.4, 3.2, 2.2),
			cframe * CFrame.new(x + side * 1.1, 1.85, 0),
			accentColor,
			Enum.Material.Wood
		)
		local cap = makePart(
			hurdle,
			"Cap" .. suffix,
			Vector3.new(1.0, 0.9, 1.0),
			cframe * CFrame.new(x, 5.25, 0),
			accentColor,
			Enum.Material.SmoothPlastic
		)
		cap.Shape = Enum.PartType.Ball
		makePart(
			hurdle,
			"Box" .. suffix,
			Vector3.new(1.8, 0.9, 1.2),
			cframe * CFrame.new(x + side * 1.2, 0.45, 0),
			COLORS.BarnDarkWood,
			Enum.Material.Wood
		)
		post.Parent = hurdle
	end

	-- Two colorful striped log rails (top rail at Y = 2.6 -> cleanly jumpable by every moose)
	local railHeights = { 1.45, 2.6 }
	local stripeCount = 5
	local stripeLen = span / stripeCount
	for rIdx, ry in railHeights do
		for s = 0, stripeCount - 1 do
			local sx = -halfSpan + stripeLen * (s + 0.5)
			local stripeColor = if s % 2 == 0 then accentColor else COLORS.Cream
			makePart(
				hurdle,
				"Rail_" .. tostring(rIdx) .. "_" .. tostring(s + 1),
				Vector3.new(stripeLen, 0.48, 0.48),
				cframe * CFrame.new(sx, ry, 0),
				stripeColor,
				Enum.Material.SmoothPlastic
			)
		end
	end

	local trigger = makePart(
		hurdle,
		"JumpTrigger",
		Vector3.new(12, 7, 4),
		cframe * CFrame.new(0, 3.65, 0),
		Color3.fromRGB(255, 255, 0),
		Enum.Material.SmoothPlastic,
		false
	)
	trigger.Transparency = 1
	trigger.CanTouch = true
	trigger.CanQuery = false
	trigger.CastShadow = false
	trigger:SetAttribute("HurdleId", index)

	return hurdle
end

local function buildArena(worldFolder: Folder)
	local arenaPos = Config.WORLD_POSITIONS.Arena
	local center = Vector3.new(arenaPos[1], arenaPos[2], arenaPos[3])
	local baseCF = CFrame.new(center)

	local arena = Instance.new("Model")
	arena.Name = "WoodlandArena"
	arena.Parent = worldFolder

	local halfW = 45
	local halfD = 35
	local gateHalf = 10

	makePart(
		arena,
		"SandFloor",
		Vector3.new(90, 0.3, 70),
		CFrame.new(center.X, 0.0, center.Z),
		COLORS.Sand,
		Enum.Material.Sand,
		false
	)

	-- Rustic split-rail log fencing with wide 20-stud South and North gates
	addFenceSegment(
		arena,
		baseCF,
		Vector3.new(-halfW, 0, -halfD),
		Vector3.new(-halfW, 0, halfD),
		COLORS.LogFence,
		4.3,
		true
	)
	addFenceSegment(
		arena,
		baseCF,
		Vector3.new(halfW, 0, -halfD),
		Vector3.new(halfW, 0, halfD),
		COLORS.LogFence,
		4.3,
		true
	)
	addFenceSegment(
		arena,
		baseCF,
		Vector3.new(-halfW, 0, halfD),
		Vector3.new(-gateHalf, 0, halfD),
		COLORS.LogFence,
		4.3,
		true
	)
	addFenceSegment(
		arena,
		baseCF,
		Vector3.new(gateHalf, 0, halfD),
		Vector3.new(halfW, 0, halfD),
		COLORS.LogFence,
		4.3,
		true
	)
	addFenceSegment(
		arena,
		baseCF,
		Vector3.new(-halfW, 0, -halfD),
		Vector3.new(-gateHalf, 0, -halfD),
		COLORS.LogFence,
		4.3,
		true
	)
	addFenceSegment(
		arena,
		baseCF,
		Vector3.new(gateHalf, 0, -halfD),
		Vector3.new(halfW, 0, -halfD),
		COLORS.LogFence,
		4.3,
		true
	)

	for _, zSide in { -1, 1 } do
		for _, xSide in { -1, 1 } do
			local gx = xSide * gateHalf
			local gz = zSide * halfD
			makePart(
				arena,
				"GatePost",
				Vector3.new(1.15, 6.2, 1.15),
				baseCF * CFrame.new(gx, 3.1, gz),
				COLORS.BarnDarkWood,
				Enum.Material.Wood
			)
			addLantern(
				arena,
				"ArenaGateLantern",
				(baseCF * CFrame.new(gx, 6.6, gz)).Position,
				false
			)
		end
	end

	-- 6 Show-Jumping Woodland Hurdles inside Workspace.ArenaHurdles
	local hurdlesFolder = Instance.new("Folder")
	hurdlesFolder.Name = "ArenaHurdles"
	hurdlesFolder.Parent = Workspace

	local hurdleLayouts = {
		{ Offset = Vector3.new(-24, 0.15, 14), Yaw = 12 },
		{ Offset = Vector3.new(-24, 0.15, -14), Yaw = -12 },
		{ Offset = Vector3.new(0, 0.15, -2), Yaw = 90 },
		{ Offset = Vector3.new(24, 0.15, -14), Yaw = 12 },
		{ Offset = Vector3.new(24, 0.15, 14), Yaw = -12 },
		{ Offset = Vector3.new(0, 0.15, 18), Yaw = 0 },
	}
	for i = 1, Config.HURDLE_COUNT do
		local layout = hurdleLayouts[((i - 1) % #hurdleLayouts) + 1]
		local hurdleCF = baseCF
			* CFrame.new(layout.Offset)
			* CFrame.Angles(0, math.rad(layout.Yaw), 0)
		buildHurdle(hurdlesFolder, i, hurdleCF, HURDLE_COLORS[((i - 1) % #HURDLE_COLORS) + 1])
	end

	-- 8 Trail School Letter Markers inside Workspace.SchoolMarkers (A, K, E, H, C, M, B, F)
	local markersFolder = Instance.new("Folder")
	markersFolder.Name = "SchoolMarkers"
	markersFolder.Parent = Workspace

	for idx, marker in SchoolCircuitLogic.Markers do
		local pos = center + Vector3.new(marker.Offset[1], 0, marker.Offset[3])
		local markerColor = Color3.fromRGB(marker.Color[1], marker.Color[2], marker.Color[3])
		local markerModel = Instance.new("Model")
		markerModel.Name = "Marker_" .. marker.Letter
		markerModel:SetAttribute("Letter", marker.Letter)
		markerModel:SetAttribute("MarkerIndex", idx)
		markerModel:SetAttribute("MarkerName", marker.Name)
		markerModel.Parent = markersFolder

		local ringPad = makePart(
			markerModel,
			"RingPad",
			Vector3.new(0.16, 10, 10),
			CFrame.new(pos.X, 0.22, pos.Z) * CFrame.Angles(0, 0, math.rad(90)),
			COLORS.Cream,
			Enum.Material.SmoothPlastic,
			false
		)
		ringPad.Shape = Enum.PartType.Cylinder
		ringPad.Transparency = 0.25
		ringPad:SetAttribute("Letter", marker.Letter)
		ringPad:SetAttribute("MarkerIndex", idx)

		local ringAccent = makePart(
			markerModel,
			"RingAccent",
			Vector3.new(0.18, 8.6, 8.6),
			CFrame.new(pos.X, 0.27, pos.Z) * CFrame.Angles(0, 0, math.rad(90)),
			markerColor,
			Enum.Material.SmoothPlastic,
			false
		)
		ringAccent.Shape = Enum.PartType.Cylinder
		ringAccent.Transparency = 0.55

		local beacon = makePart(
			markerModel,
			"BeaconColumn",
			Vector3.new(16, 3.6, 3.6),
			CFrame.new(pos.X, 8.2, pos.Z) * CFrame.Angles(0, 0, math.rad(90)),
			markerColor,
			Enum.Material.Neon,
			false
		)
		beacon.Shape = Enum.PartType.Cylinder
		beacon.Transparency = 1
		beacon.CastShadow = false

		local stepGui = Instance.new("BillboardGui")
		stepGui.Name = "StepBillboard"
		stepGui.Enabled = false
		stepGui.Adornee = beacon
		stepGui.Size = UDim2.fromOffset(140, 42)
		stepGui.StudsOffset = Vector3.new(0, 3, 0)
		stepGui.AlwaysOnTop = true
		stepGui.MaxDistance = 140
		stepGui.Parent = beacon

		local stepLabel = Instance.new("TextLabel")
		stepLabel.Name = "Label"
		stepLabel.BackgroundTransparency = 1
		stepLabel.Size = UDim2.fromScale(1, 1)
		stepLabel.Font = Enum.Font.FredokaOne
		stepLabel.Text = ""
		stepLabel.TextColor3 = COLORS.Gold
		stepLabel.TextStrokeColor3 = COLORS.BarnDarkWood
		stepLabel.TextStrokeTransparency = 0.2
		stepLabel.TextScaled = true
		stepLabel.Parent = stepGui

		local outward = Vector3.new(pos.X - center.X, 0, pos.Z - center.Z)
		outward = if outward.Magnitude > 0.01 then outward.Unit else Vector3.new(0, 0, 1)
		local postPos = pos + outward * 5.2
		local postCF = CFrame.lookAt(postPos, Vector3.new(center.X, postPos.Y, center.Z))

		local postModel = Instance.new("Model")
		postModel.Name = "LetterPost"
		postModel.Parent = markerModel

		makePart(
			postModel,
			"Post",
			Vector3.new(0.45, 4.6, 0.45),
			postCF * CFrame.new(0, 2.3, 0),
			COLORS.BarnDarkWood,
			Enum.Material.Wood
		)
		local letterBoard = makePart(
			postModel,
			"LetterBoard",
			Vector3.new(2.6, 2.6, 0.35),
			postCF * CFrame.new(0, 4.8, 0),
			COLORS.Cream,
			Enum.Material.WoodPlanks
		)
		makePart(
			postModel,
			"LetterTrim",
			Vector3.new(2.7, 0.35, 0.42),
			postCF * CFrame.new(0, 6.2, 0),
			markerColor,
			Enum.Material.SmoothPlastic
		)
		addSurfaceText(
			letterBoard,
			Enum.NormalId.Front,
			"LabelFront",
			marker.Letter,
			COLORS.BarnDarkWood,
			COLORS.Cream,
			0
		)
		addSurfaceText(
			letterBoard,
			Enum.NormalId.Back,
			"LabelBack",
			marker.Letter,
			COLORS.BarnDarkWood,
			COLORS.Cream,
			0
		)
	end

	-- TrailSchoolBoard outside the Arena South Gate
	local boardCF = baseCF * CFrame.new(-14.5, 0, halfD + 3.5)
	local boardModel = Instance.new("Model")
	boardModel.Name = "TrailSchoolBoard"
	boardModel.Parent = arena

	makePart(
		boardModel,
		"PostL",
		Vector3.new(0.48, 5.4, 0.48),
		boardCF * CFrame.new(-2.4, 2.7, 0),
		COLORS.BarnDarkWood,
		Enum.Material.Wood
	)
	makePart(
		boardModel,
		"PostR",
		Vector3.new(0.48, 5.4, 0.48),
		boardCF * CFrame.new(2.4, 2.7, 0),
		COLORS.BarnDarkWood,
		Enum.Material.Wood
	)
	local boardPanel = makePart(
		boardModel,
		"BoardPanel",
		Vector3.new(5.6, 2.8, 0.35),
		boardCF * CFrame.new(0, 4.1, 0),
		COLORS.Cream,
		Enum.Material.WoodPlanks
	)
	makePart(
		boardModel,
		"BoardTrim",
		Vector3.new(5.85, 0.36, 0.44),
		boardCF * CFrame.new(0, 5.6, 0),
		COLORS.Gold,
		Enum.Material.SmoothPlastic
	)
	addSurfaceText(
		boardPanel,
		Enum.NormalId.Front,
		"LabelFront",
		"Trail School\nMemory Circuit",
		COLORS.BarnDarkWood,
		COLORS.Cream,
		0
	)
	addSurfaceText(
		boardPanel,
		Enum.NormalId.Back,
		"LabelBack",
		"Trail School\nMemory Circuit",
		COLORS.BarnDarkWood,
		COLORS.Cream,
		0
	)
	addPrompt(boardPanel, "Trail School Test", "Trail Memory Circuit", {
		OpenPanel = "SchoolCircuit",
		Action = "OpenPanel",
		Panel = "SchoolCircuit",
	})
end

local function trailPoint(t: number): Vector3
	local theta = t * math.pi * 2
	local radius = 218 + 10 * math.sin(2 * theta) + 6 * math.cos(3 * theta)
	return Vector3.new(math.cos(theta) * radius, 0, math.sin(theta) * radius)
end

local function buildTrailCreekAndPinecones(worldFolder: Folder)
	local trailFolder = Instance.new("Model")
	trailFolder.Name = "ScenicPineTrail"
	trailFolder.Parent = worldFolder

	-- Bridge sits at t = 0.75 (north side, behind Woodland Arena)
	local bridgeT = 0.75
	local bridgeCenter = trailPoint(bridgeT)
	local bridgePrev = trailPoint(bridgeT - 0.005)
	local bridgeNext = trailPoint(bridgeT + 0.005)
	local bridgeDir = Vector3.new(bridgeNext.X - bridgePrev.X, 0, bridgeNext.Z - bridgePrev.Z).Unit
	local bridgeRight = bridgeDir:Cross(Vector3.new(0, 1, 0)).Unit
	local bridgeCF = CFrame.lookAt(bridgeCenter, bridgeCenter + bridgeDir)

	local arenaPos = Config.WORLD_POSITIONS.Arena
	buildPathSpoke(
		trailFolder,
		Vector3.new(arenaPos[1], 0, arenaPos[3] - 35),
		Vector3.new(bridgeCenter.X, 0, bridgeCenter.Z + 12),
		10
	)

	-- Trail dirt segments (64 overlapping smooth segments)
	local segCount = 64
	for i = 0, segCount - 1 do
		local t0 = i / segCount
		local t1 = (i + 1) / segCount
		local p0 = trailPoint(t0)
		local p1 = trailPoint(t1)
		local mid = (p0 + p1) * 0.5
		local distFromBridge = (mid - bridgeCenter).Magnitude

		if distFromBridge > 24 then
			local len = (p1 - p0).Magnitude
			-- Neighbours overlap at the joints, so alternate segments sit slightly higher
			local trailTop = if i % 2 == 0 then GROUND_LAYER.TrailLow else GROUND_LAYER.TrailHigh
			local segCF =
				CFrame.lookAt(Vector3.new(mid.X, 0.0, mid.Z), Vector3.new(p1.X, 0.0, p1.Z))
			makePart(
				trailFolder,
				"TrailSeg_" .. tostring(i + 1),
				Vector3.new(16, trailTop * 2, len + 3.5),
				segCF,
				COLORS.Dirt,
				Enum.Material.Ground,
				false
			)

			if i % 8 == 2 then
				local postOffset = (mid - Vector3.new(0, 0, 0)).Unit * 10.2
				local postPos = Vector3.new(mid.X + postOffset.X, 0, mid.Z + postOffset.Z)
				addLantern(trailFolder, "TrailLantern_" .. tostring(i), postPos, true)
			end
		end
	end

	-- Sparkling blue Moose Creek with river stones, lily pads, and cattails!
	local creekFolder = Instance.new("Model")
	creekFolder.Name = "MooseCreek"
	creekFolder.Parent = worldFolder

	local creekLen = 156
	local creekWidth = 16
	local creekCF = CFrame.lookAt(bridgeCenter, bridgeCenter + bridgeRight)
	makePart(
		creekFolder,
		"CreekWater",
		Vector3.new(creekWidth, 0.18, creekLen),
		creekCF * CFrame.new(0, 0.02, 0),
		COLORS.Water,
		Enum.Material.Glass,
		false
	).Transparency =
		0.22

	local stoneRng = Random.new(808)
	for i = 1, 24 do
		local along = stoneRng:NextNumber(-creekLen * 0.46, creekLen * 0.46)
		if math.abs(along) > 12 then
			for _, side in { -1, 1 } do
				local bankOffset = side * (creekWidth * 0.5 + stoneRng:NextNumber(0.2, 1.5))
				local s = stoneRng:NextNumber(1.4, 2.8)
				local stone = makePart(
					creekFolder,
					"BankStone",
					Vector3.new(s, s * 0.5, s * 1.15),
					creekCF
						* CFrame.new(bankOffset, s * 0.15, along)
						* CFrame.Angles(0, stoneRng:NextNumber(0, 3.14), 0),
					COLORS.RiverStone,
					Enum.Material.Slate,
					false
				)
				local stoneMesh = Instance.new("SpecialMesh")
				stoneMesh.MeshType = Enum.MeshType.Sphere
				stoneMesh.Parent = stone

				-- Occasional cattail reeds on the creek bank
				if i % 3 == 0 then
					local reedBase = creekCF * CFrame.new(bankOffset * 1.06, 0, along + 1.1)
					makePart(
						creekFolder,
						"CattailStem",
						Vector3.new(0.18, 3.2, 0.18),
						reedBase * CFrame.new(0, 1.6, 0),
						COLORS.PineMid,
						Enum.Material.Grass,
						false
					)
					makePart(
						creekFolder,
						"CattailHead",
						Vector3.new(0.32, 0.85, 0.32),
						reedBase * CFrame.new(0, 2.9, 0),
						COLORS.Cattail,
						Enum.Material.SmoothPlastic,
						false
					)
				end
			end

			-- Floating lily pads (moose's favorite creek snack!)
			if i % 2 == 0 then
				local padX = stoneRng:NextNumber(-creekWidth * 0.34, creekWidth * 0.34)
				local pad = makePart(
					creekFolder,
					"LilyPad_" .. tostring(i),
					Vector3.new(0.10, 2.2, 2.2),
					creekCF * CFrame.new(padX, 0.14, along) * CFrame.Angles(0, 0, math.rad(90)),
					COLORS.LilyPad,
					Enum.Material.Grass,
					false
				)
				pad.Shape = Enum.PartType.Cylinder
			end
		end
	end

	-- Gentle-ramp wooden timber bridge over Moose Creek
	local bridgeModel = Instance.new("Model")
	bridgeModel.Name = "WoodenBridge"
	bridgeModel.Parent = worldFolder

	local deckY = 2.2
	local deckLen = 18
	local rampRun = 16
	local bridgeW = 18
	local rampLen = math.sqrt(rampRun * rampRun + deckY * deckY)
	local rampPitch = math.atan2(deckY, rampRun)

	makePart(
		bridgeModel,
		"BridgeDeck",
		Vector3.new(bridgeW, 0.7, deckLen),
		bridgeCF * CFrame.new(0, deckY - 0.35, 0),
		COLORS.BarnTimber,
		Enum.Material.WoodPlanks
	)

	for _, zSign in { -1, 1 } do
		local rampCenterZ = zSign * (deckLen * 0.5 + rampRun * 0.5)
		local rampCF = bridgeCF
			* CFrame.new(0, deckY * 0.5 - 0.35, rampCenterZ)
			* CFrame.Angles(zSign * rampPitch, 0, 0)
		makePart(
			bridgeModel,
			if zSign == -1 then "BridgeRampN" else "BridgeRampS",
			Vector3.new(bridgeW, 0.7, rampLen + 0.5),
			rampCF,
			COLORS.BarnTimber,
			Enum.Material.WoodPlanks
		)
	end

	for _, xSign in { -1, 1 } do
		local rx = xSign * (bridgeW * 0.5 - 0.45)
		makePart(
			bridgeModel,
			"BridgeRailTop",
			Vector3.new(0.45, 0.4, deckLen),
			bridgeCF * CFrame.new(rx, deckY + 2.8, 0),
			COLORS.BarnDarkWood,
			Enum.Material.Wood
		)
		makePart(
			bridgeModel,
			"BridgeRailMid",
			Vector3.new(0.4, 0.35, deckLen),
			bridgeCF * CFrame.new(rx, deckY + 1.4, 0),
			COLORS.BarnDarkWood,
			Enum.Material.Wood
		)
		for _, pz in { -deckLen * 0.5, 0, deckLen * 0.5 } do
			makePart(
				bridgeModel,
				"BridgePost",
				Vector3.new(0.75, 3.6, 0.75),
				bridgeCF * CFrame.new(rx, deckY + 1.6, pz),
				COLORS.BarnDarkWood,
				Enum.Material.Wood
			)
		end

		for _, zSign in { -1, 1 } do
			local rampCenterZ = zSign * (deckLen * 0.5 + rampRun * 0.5)
			local rampRailCF = bridgeCF
				* CFrame.new(rx, deckY * 0.5 + 2.5, rampCenterZ)
				* CFrame.Angles(zSign * rampPitch, 0, 0)
			makePart(
				bridgeModel,
				"BridgeRampRail",
				Vector3.new(0.4, 0.38, rampLen),
				rampRailCF,
				COLORS.BarnDarkWood,
				Enum.Material.Wood
			)
			makePart(
				bridgeModel,
				"BridgeEndPost",
				Vector3.new(0.75, 3.3, 0.75),
				bridgeCF * CFrame.new(rx, 1.5, zSign * (deckLen * 0.5 + rampRun)),
				COLORS.BarnDarkWood,
				Enum.Material.Wood
			)
		end

		for _, pz in { -deckLen * 0.45, deckLen * 0.45 } do
			makePart(
				bridgeModel,
				"BridgePiling",
				Vector3.new(1.1, deckY + 1.0, 1.1),
				bridgeCF * CFrame.new(rx, (deckY - 1.0) * 0.5, pz),
				COLORS.BarnDarkWood,
				Enum.Material.Wood
			)
		end
	end

	-- 16 Golden Trail Pinecones inside Workspace.TrailCoins
	local coinsFolder = Instance.new("Folder")
	coinsFolder.Name = "TrailCoins"
	coinsFolder.Parent = Workspace

	for i = 1, Config.TRAIL_COIN_COUNT do
		local t = (i - 1) / Config.TRAIL_COIN_COUNT
		local p = trailPoint(t)
		local pNext = trailPoint(t + 0.005)
		local distFromBridge = (p - bridgeCenter).Magnitude
		local coinY = 3.2
		if distFromBridge < 11 then
			coinY = deckY + 3.2
		elseif distFromBridge < 26 then
			local frac = 1 - ((distFromBridge - 11) / 15)
			coinY = 3.2 + deckY * math.clamp(frac, 0, 1)
		end

		local lookCF =
			CFrame.lookAt(Vector3.new(p.X, coinY, p.Z), Vector3.new(pNext.X, coinY, pNext.Z))
		local coin = makePart(
			coinsFolder,
			"Coin_" .. tostring(i),
			Vector3.new(0.55, 2.7, 2.7),
			lookCF * CFrame.Angles(0, math.rad(90), 0),
			COLORS.Gold,
			Enum.Material.Neon,
			false
		)
		coin.Shape = Enum.PartType.Cylinder
		coin.CanTouch = true
		coin.CanQuery = false
		coin.CastShadow = false
		coin:SetAttribute("CoinIndex", i)

		local light = Instance.new("PointLight")
		light.Color = COLORS.Gold
		light.Brightness = 1.2
		light.Range = 14
		light.Shadows = false
		light.Parent = coin
	end
end

local function buildPersonalPlot(plotsFolder: Folder, plotIndex: number, angleDeg: number)
	local rad = math.rad(angleDeg)
	local radius = Config.PLOT_RADIUS
	local x = math.cos(rad) * radius
	local z = math.sin(rad) * radius
	local baseCF = CFrame.lookAt(Vector3.new(x, 0, z), Vector3.new(0, 0, 0))

	local plot = Instance.new("Model")
	plot.Name = "Plot_" .. tostring(plotIndex)
	plot:SetAttribute("PlotIndex", plotIndex)
	plot:SetAttribute("OwnerUserId", 0)
	plot.Parent = plotsFolder

	local barnW = 42
	local barnD = 27
	local halfW = barnW * 0.5
	local halfD = barnD * 0.5
	local aisleHalf = 7
	local eaveY = 12.5
	local peakH = 7.2

	makePart(
		plot,
		"BarnFloor",
		Vector3.new(barnW, 0.16, barnD),
		baseCF * CFrame.new(0, 0.0, 0),
		COLORS.BarnFloor,
		Enum.Material.WoodPlanks,
		false
	)

	makePart(
		plot,
		"WestWall",
		Vector3.new(1.0, eaveY, barnD),
		baseCF * CFrame.new(-halfW + 0.5, eaveY * 0.5, 0),
		COLORS.BarnTimber,
		Enum.Material.WoodPlanks
	)
	makePart(
		plot,
		"EastWall",
		Vector3.new(1.0, eaveY, barnD),
		baseCF * CFrame.new(halfW - 0.5, eaveY * 0.5, 0),
		COLORS.BarnTimber,
		Enum.Material.WoodPlanks
	)

	local wingW = halfW - aisleHalf
	for _, zSide in { -1, 1 } do
		local wz = zSide * (halfD - 0.5)
		makePart(
			plot,
			"WingEndWallL",
			Vector3.new(wingW, eaveY, 1.0),
			baseCF * CFrame.new(-(aisleHalf + wingW * 0.5), eaveY * 0.5, wz),
			COLORS.BarnTimber,
			Enum.Material.WoodPlanks
		)
		makePart(
			plot,
			"WingEndWallR",
			Vector3.new(wingW, eaveY, 1.0),
			baseCF * CFrame.new(aisleHalf + wingW * 0.5, eaveY * 0.5, wz),
			COLORS.BarnTimber,
			Enum.Material.WoodPlanks
		)
		for _, xSide in { -1, 1 } do
			makePart(
				plot,
				"TrimPost",
				Vector3.new(1.3, eaveY + 0.2, 1.3),
				baseCF * CFrame.new(xSide * (halfW - 0.5), eaveY * 0.5, wz),
				COLORS.BarnDarkWood,
				Enum.Material.Wood
			)
			makePart(
				plot,
				"AislePost",
				Vector3.new(1.1, eaveY + 0.2, 1.1),
				baseCF * CFrame.new(xSide * aisleHalf, eaveY * 0.5, wz),
				COLORS.BarnDarkWood,
				Enum.Material.Wood
			)
		end
		makePart(
			plot,
			"AisleHeader",
			Vector3.new(aisleHalf * 2 + 1.2, 2.0, 1.2),
			baseCF * CFrame.new(0, eaveY - 1.0, wz),
			COLORS.BarnDarkWood,
			Enum.Material.Wood
		)
	end

	addGableTriangle(plot, baseCF, barnW, eaveY, peakH, -halfD + 0.5, 0.9, COLORS.BarnTimber)
	addGableTriangle(plot, baseCF, barnW, eaveY, peakH, halfD - 0.5, 0.9, COLORS.BarnTimber)
	addGabledRoof(plot, baseCF, barnW, barnD, eaveY, peakH, COLORS.RoofShingle, COLORS.BarnDarkWood)

	addLantern(plot, "AisleLantern_Front", (baseCF * CFrame.new(0, 10.6, -9)).Position, false)
	addLantern(plot, "AisleLantern_Back", (baseCF * CFrame.new(0, 10.6, 9)).Position, false)

	local plotSign = makePart(
		plot,
		"PlotSign",
		Vector3.new(16, 3.2, 0.6),
		baseCF * CFrame.new(0, 13.8, -halfD - 0.6),
		COLORS.Cream,
		Enum.Material.WoodPlanks
	)
	addSurfaceText(
		plotSign,
		Enum.NormalId.Front,
		"Label",
		"Available Ranch",
		COLORS.BarnDarkWood,
		COLORS.Cream,
		0
	)

	-- 6 Moose Stalls inside Stalls.Stall_1..6
	local stallsFolder = Instance.new("Folder")
	stallsFolder.Name = "Stalls"
	stallsFolder.Parent = plot

	local stallZPositions = { -9, 0, 9 }
	for stallIndex = 1, Config.MAX_STALLS do
		local isLeft = stallIndex <= 3
		local slotRow = if isLeft then stallIndex else stallIndex - 3
		local xSide = if isLeft then -1 else 1
		local stallCenterX = xSide * (aisleHalf + wingW * 0.5)
		local stallCenterZ = stallZPositions[slotRow]
		local doorwayX = xSide * aisleHalf

		local stallModel = Instance.new("Model")
		stallModel.Name = "Stall_" .. tostring(stallIndex)
		stallModel.Parent = stallsFolder

		local spawnWorld = (baseCF * CFrame.new(stallCenterX, 0.08, stallCenterZ)).Position
		local aisleWorld = (baseCF * CFrame.new(0, 0.08, stallCenterZ)).Position
		local spawnCF = CFrame.lookAt(spawnWorld, aisleWorld)
		makeMarker(stallModel, "SpawnPoint", spawnCF, Vector3.new(2, 1, 2))

		local doorFaceCF =
			CFrame.lookAt((baseCF * CFrame.new(doorwayX, 0, stallCenterZ)).Position, aisleWorld)
		makePart(
			stallModel,
			"HalfDoor",
			Vector3.new(3.6, 3.6, 0.45),
			doorFaceCF * CFrame.new(-3.8, 1.85, -1.9) * CFrame.Angles(0, math.rad(72), 0),
			COLORS.BarnDarkWood,
			Enum.Material.WoodPlanks,
			false
		)
		makePart(
			stallModel,
			"DoorPostA",
			Vector3.new(0.65, 9.2, 0.65),
			doorFaceCF * CFrame.new(-4.1, 4.6, 0),
			COLORS.LogFence,
			Enum.Material.Wood
		)
		makePart(
			stallModel,
			"DoorPostB",
			Vector3.new(0.65, 9.2, 0.65),
			doorFaceCF * CFrame.new(4.1, 4.6, 0),
			COLORS.LogFence,
			Enum.Material.Wood
		)

		local nameplate = makePart(
			stallModel,
			"Nameplate",
			Vector3.new(5.8, 1.35, 0.35),
			doorFaceCF * CFrame.new(0, 8.6, -0.2),
			COLORS.Cream,
			Enum.Material.WoodPlanks
		)
		local isLockedDefault = stallIndex > Config.STARTING_STALLS
		addSurfaceText(
			nameplate,
			Enum.NormalId.Front,
			"Label",
			if isLockedDefault
				then "Stall " .. tostring(stallIndex) .. " (Locked)"
				else "Stall " .. tostring(stallIndex) .. " (Empty)",
			COLORS.BarnDarkWood,
			COLORS.Cream,
			0
		)

		local lockedGate = makePart(
			stallModel,
			"LockedGate",
			Vector3.new(7.8, 4.4, 0.35),
			doorFaceCF * CFrame.new(0, 5.8, 0),
			COLORS.Iron,
			Enum.Material.Metal,
			isLockedDefault
		)
		lockedGate.Transparency = if isLockedDefault then 0 else 1
		local lockGui = Instance.new("SurfaceGui")
		lockGui.Name = "LockGui"
		lockGui.Face = Enum.NormalId.Front
		lockGui.Enabled = isLockedDefault
		lockGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		lockGui.PixelsPerStud = 25
		lockGui.Parent = lockedGate

		local lockLabel = Instance.new("TextLabel")
		lockLabel.Name = "LockLabel"
		lockLabel.Size = UDim2.fromScale(1, 1)
		lockLabel.BackgroundTransparency = 1
		lockLabel.Font = Enum.Font.FredokaOne
		lockLabel.Text = "LOCKED"
		lockLabel.TextColor3 = COLORS.Gold
		lockLabel.TextScaled = true
		lockLabel.Parent = lockGui

		-- Yucky MuckPile (hidden until the moose stall gets stinky)
		local muckPile = Instance.new("Model")
		muckPile.Name = "MuckPile"
		muckPile.Parent = stallModel

		local muckCF = spawnCF * CFrame.new(2.2, 0.08, -2.1)
		local muckPuddle = makePart(
			muckPile,
			"MuckPuddle",
			Vector3.new(2.6, 0.08, 2.2),
			muckCF,
			Color3.fromRGB(82, 66, 36),
			Enum.Material.Mud,
			false
		)
		muckPuddle.Transparency = 1

		local muckCore = makePart(
			muckPile,
			"MuckCore",
			Vector3.new(1.35, 0.72, 1.35),
			muckCF * CFrame.new(0, 0.3, 0),
			Color3.fromRGB(98, 68, 38),
			Enum.Material.Mud,
			false
		)
		muckCore.Transparency = 1
		local coreMesh = Instance.new("SpecialMesh")
		coreMesh.MeshType = Enum.MeshType.Sphere
		coreMesh.Parent = muckCore

		local lumpOffsets = {
			{ x = -0.62, y = 0.22, z = -0.35, s = Vector3.new(0.85, 0.52, 0.85), alt = true },
			{ x = 0.58, y = 0.20, z = -0.28, s = Vector3.new(0.75, 0.46, 0.75), alt = false },
			{ x = -0.28, y = 0.24, z = 0.54, s = Vector3.new(0.95, 0.56, 0.82), alt = false },
			{ x = 0.48, y = 0.18, z = 0.45, s = Vector3.new(0.65, 0.42, 0.65), alt = true },
		}
		for lumpIdx, lump in lumpOffsets do
			local lumpPart = makePart(
				muckPile,
				"MuckLump_" .. tostring(lumpIdx),
				lump.s,
				muckCF * CFrame.new(lump.x, lump.y, lump.z),
				if lump.alt then Color3.fromRGB(78, 54, 30) else Color3.fromRGB(98, 68, 38),
				Enum.Material.Mud,
				false
			)
			lumpPart.Transparency = 1
			local lumpMesh = Instance.new("SpecialMesh")
			lumpMesh.MeshType = Enum.MeshType.Sphere
			lumpMesh.Parent = lumpPart
		end

		local stinkEmitter = Instance.new("ParticleEmitter")
		stinkEmitter.Name = "StinkEmitter"
		stinkEmitter.Enabled = false
		stinkEmitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
		stinkEmitter.Color =
			ColorSequence.new(Color3.fromRGB(138, 184, 58), Color3.fromRGB(178, 198, 96))
		stinkEmitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.4),
			NumberSequenceKeypoint.new(1, 1.3),
		})
		stinkEmitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		stinkEmitter.Lifetime = NumberRange.new(1.2, 2.0)
		stinkEmitter.Speed = NumberRange.new(0.8, 1.6)
		stinkEmitter.Acceleration = Vector3.new(0, 1.5, 0)
		stinkEmitter.Rate = 7
		stinkEmitter.Parent = muckCore

		local fliesEmitter = Instance.new("ParticleEmitter")
		fliesEmitter.Name = "FliesEmitter"
		fliesEmitter.Enabled = false
		fliesEmitter.Color = ColorSequence.new(Color3.fromRGB(36, 32, 26))
		fliesEmitter.Size = NumberSequence.new(0.14)
		fliesEmitter.Lifetime = NumberRange.new(0.5, 0.9)
		fliesEmitter.Speed = NumberRange.new(1.5, 3.0)
		fliesEmitter.SpreadAngle = Vector2.new(180, 180)
		fliesEmitter.Rate = 10
		fliesEmitter.Parent = muckCore

		local stinkSign = Instance.new("BillboardGui")
		stinkSign.Name = "StinkSign"
		stinkSign.Enabled = false
		stinkSign.Adornee = muckCore
		stinkSign.Size = UDim2.fromOffset(170, 34)
		stinkSign.StudsOffset = Vector3.new(0, 2.2, 0)
		stinkSign.AlwaysOnTop = true
		stinkSign.MaxDistance = 42
		stinkSign.Parent = muckCore

		local stinkLabel = Instance.new("TextLabel")
		stinkLabel.Name = "Label"
		stinkLabel.BackgroundTransparency = 1
		stinkLabel.Size = UDim2.fromScale(1, 1)
		stinkLabel.Font = Enum.Font.FredokaOne
		stinkLabel.Text = "Ew! Stinky Stall!"
		stinkLabel.TextColor3 = Color3.fromRGB(202, 232, 92)
		stinkLabel.TextStrokeColor3 = Color3.fromRGB(58, 42, 22)
		stinkLabel.TextStrokeTransparency = 0.2
		stinkLabel.TextScaled = true
		stinkLabel.Parent = stinkSign

		local muckPrompt = addPrompt(muckCore, "Muck Out! (Ew!)", "Stinky Moose Pile", {
			Action = "MuckStall",
			StallIndex = stallIndex,
		})
		muckPrompt.Name = "MuckPrompt"
		muckPrompt.HoldDuration = Config.MUCK_HOLD_DURATION
		muckPrompt.Enabled = false
	end

	-- Interior stall divider walls
	for _, xSide in { -1, 1 } do
		local divX = xSide * (aisleHalf + wingW * 0.5)
		for _, divZ in { -4.5, 4.5 } do
			makePart(
				plot,
				"StallDivider",
				Vector3.new(wingW - 0.8, 5.2, 0.55),
				baseCF * CFrame.new(divX, 2.6, divZ),
				COLORS.BarnDarkWood,
				Enum.Material.WoodPlanks
			)
		end
	end

	-- Attached fenced woodland paddock behind the barn
	local paddockZStart = halfD
	local paddockZEnd = 42
	makePart(
		plot,
		"PaddockGrass",
		Vector3.new(barnW, 0.12, paddockZEnd - paddockZStart),
		baseCF * CFrame.new(0, 0.0, (paddockZStart + paddockZEnd) * 0.5),
		COLORS.GrassPaddock,
		Enum.Material.Grass,
		false
	)

	addFenceSegment(
		plot,
		baseCF,
		Vector3.new(-halfW, 0, paddockZStart),
		Vector3.new(-halfW, 0, paddockZEnd),
		COLORS.LogFence,
		4.0,
		true
	)
	addFenceSegment(
		plot,
		baseCF,
		Vector3.new(halfW, 0, paddockZStart),
		Vector3.new(halfW, 0, paddockZEnd),
		COLORS.LogFence,
		4.0,
		true
	)
	addFenceSegment(
		plot,
		baseCF,
		Vector3.new(-halfW, 0, paddockZEnd),
		Vector3.new(-8, 0, paddockZEnd),
		COLORS.LogFence,
		4.0,
		true
	)
	addFenceSegment(
		plot,
		baseCF,
		Vector3.new(8, 0, paddockZEnd),
		Vector3.new(halfW, 0, paddockZEnd),
		COLORS.LogFence,
		4.0,
		true
	)

	local paddockPointsFolder = Instance.new("Folder")
	paddockPointsFolder.Name = "PaddockPoints"
	paddockPointsFolder.Parent = plot

	local paddockCoords = {
		Vector3.new(-11, 0.25, 22),
		Vector3.new(11, 0.25, 22),
		Vector3.new(-11, 0.25, 34),
		Vector3.new(11, 0.25, 34),
	}
	for i, pt in paddockCoords do
		makeMarker(paddockPointsFolder, "PaddockPoint_" .. tostring(i), baseCF * CFrame.new(pt))
	end

	local plotSpawnPos = (baseCF * CFrame.new(0, 0.5, -21)).Position
	local lookInsidePos = (baseCF * CFrame.new(0, 0.5, 0)).Position
	makeMarker(plot, "PlotSpawn", CFrame.lookAt(plotSpawnPos, lookInsidePos), Vector3.new(2, 1, 2))

	-- Willow Twig Bin (front-left)
	local twigBin = makePart(
		plot,
		"TwigBin",
		Vector3.new(4.4, 2.2, 2.6),
		baseCF * CFrame.new(-15.5, 1.1, -17.5),
		COLORS.BarnTimber,
		Enum.Material.WoodPlanks
	)
	makePart(
		plot,
		"TwigBinFill",
		Vector3.new(3.8, 0.9, 2.0),
		baseCF * CFrame.new(-15.5, 2.25, -17.5),
		COLORS.WillowGreen,
		Enum.Material.Grass,
		false
	)
	addPrompt(twigBin, "Get Free Willow Twigs", "Willow Twig Bin", { Action = "TwigBin" })

	-- MuckWheelbarrow + leaning shovel beside TwigBin
	local barrowModel = Instance.new("Model")
	barrowModel.Name = "MuckWheelbarrow"
	barrowModel.Parent = plot
	local barrowCF = baseCF * CFrame.new(-15.5, 0, -22.5) * CFrame.Angles(0, math.rad(18), 0)
	makePart(
		barrowModel,
		"Tub",
		Vector3.new(2.2, 1.1, 3.0),
		barrowCF * CFrame.new(0, 1.25, 0),
		COLORS.BarnTimber,
		Enum.Material.WoodPlanks
	)
	makePart(
		barrowModel,
		"TubRim",
		Vector3.new(2.45, 0.2, 3.25),
		barrowCF * CFrame.new(0, 1.8, 0),
		COLORS.BarnDarkWood,
		Enum.Material.Wood
	)
	local wheel = makePart(
		barrowModel,
		"Wheel",
		Vector3.new(0.35, 1.1, 1.1),
		barrowCF * CFrame.new(0, 0.55, -1.65),
		COLORS.Iron,
		Enum.Material.Metal
	)
	wheel.Shape = Enum.PartType.Cylinder
	makePart(
		barrowModel,
		"HandleL",
		Vector3.new(0.22, 0.22, 2.2),
		barrowCF * CFrame.new(-0.85, 1.05, 2.15),
		COLORS.BarnDarkWood,
		Enum.Material.Wood
	)
	makePart(
		barrowModel,
		"HandleR",
		Vector3.new(0.22, 0.22, 2.2),
		barrowCF * CFrame.new(0.85, 1.05, 2.15),
		COLORS.BarnDarkWood,
		Enum.Material.Wood
	)
	makePart(
		barrowModel,
		"LegL",
		Vector3.new(0.22, 0.85, 0.22),
		barrowCF * CFrame.new(-0.85, 0.42, 0.9),
		COLORS.BarnDarkWood,
		Enum.Material.Wood
	)
	makePart(
		barrowModel,
		"LegR",
		Vector3.new(0.22, 0.85, 0.22),
		barrowCF * CFrame.new(0.85, 0.42, 0.9),
		COLORS.BarnDarkWood,
		Enum.Material.Wood
	)
	makePart(
		barrowModel,
		"ShovelHandle",
		Vector3.new(0.16, 3.8, 0.16),
		barrowCF * CFrame.new(1.35, 1.85, 0.2) * CFrame.Angles(0, 0, math.rad(-14)),
		COLORS.BarnDarkWood,
		Enum.Material.Wood,
		false
	)
	makePart(
		barrowModel,
		"ShovelBlade",
		Vector3.new(0.85, 1.0, 0.12),
		barrowCF * CFrame.new(1.75, 0.55, 0.2) * CFrame.Angles(0, 0, math.rad(-14)),
		COLORS.Iron,
		Enum.Material.Metal,
		false
	)

	-- WaterTrough (front-right)
	local waterTrough = makePart(
		plot,
		"WaterTrough",
		Vector3.new(4.6, 1.8, 2.4),
		baseCF * CFrame.new(15.5, 0.9, -17.5),
		COLORS.BarnDarkWood,
		Enum.Material.WoodPlanks
	)
	makePart(
		plot,
		"WaterSurface",
		Vector3.new(4.0, 0.25, 1.85),
		baseCF * CFrame.new(15.5, 1.78, -17.5),
		COLORS.Water,
		Enum.Material.Glass,
		false
	).Transparency =
		0.25
	addPrompt(waterTrough, "Water Moose", "Creek Water Trough", { Action = "WaterTrough" })

	-- RanchBoard (standing notice board front-right next to walkway)
	local boardCF = baseCF * CFrame.new(10.5, 0, -23.5)
	makePart(
		plot,
		"RanchBoardPostL",
		Vector3.new(0.45, 4.6, 0.45),
		boardCF * CFrame.new(-1.8, 2.3, 0),
		COLORS.BarnDarkWood,
		Enum.Material.Wood
	)
	makePart(
		plot,
		"RanchBoardPostR",
		Vector3.new(0.45, 4.6, 0.45),
		boardCF * CFrame.new(1.8, 2.3, 0),
		COLORS.BarnDarkWood,
		Enum.Material.Wood
	)
	local ranchBoard = makePart(
		plot,
		"RanchBoard",
		Vector3.new(3.8, 2.6, 0.45),
		boardCF * CFrame.new(0, 3.3, 0),
		COLORS.Cream,
		Enum.Material.WoodPlanks
	)
	addSurfaceText(
		ranchBoard,
		Enum.NormalId.Front,
		"Label",
		"Manage\nRanch",
		COLORS.BarnDarkWood,
		COLORS.Cream,
		0
	)
	makePart(
		plot,
		"RanchBoardCap",
		Vector3.new(4.6, 0.45, 1.2),
		boardCF * CFrame.new(0, 4.8, 0),
		COLORS.RoofShingle,
		Enum.Material.Slate
	)
	addPrompt(ranchBoard, "Manage Ranch", "Ranch Board", { OpenPanel = "Ranch" })

	addLantern(plot, "PlotLanternL", (baseCF * CFrame.new(-8.6, 0, -16.2)).Position, true)
	addLantern(plot, "PlotLanternR", (baseCF * CFrame.new(8.6, 0, -16.2)).Position, true)
	addWildflowerCluster(
		plot,
		(baseCF * CFrame.new(-19, 0, -15.6)).Position,
		4,
		500 + plotIndex * 2
	)
	addWildflowerCluster(plot, (baseCF * CFrame.new(19, 0, -15.6)).Position, 4, 501 + plotIndex * 2)
end

local function buildRanchPlots()
	local plotsFolder = Instance.new("Folder")
	plotsFolder.Name = "RanchPlots"
	plotsFolder.Parent = Workspace

	for i, angleDeg in Config.PLOT_ANGLES_DEG do
		if i <= Config.PLOT_COUNT then
			buildPersonalPlot(plotsFolder, i, angleDeg)
		end
	end
end

function WorldBuilder.BuildWorld()
	configureLighting()
	clearPreviousWorld()

	local worldFolder = Instance.new("Folder")
	worldFolder.Name = "CalebWorld"
	worldFolder.Parent = Workspace

	buildGroundAndPerimeter(worldFolder)
	buildPlaza(worldFolder)
	buildAdoptionLodge(worldFolder)
	buildGearShop(worldFolder)
	buildArena(worldFolder)
	buildTrailCreekAndPinecones(worldFolder)
	buildRanchPlots()

	local mooseFolder = Instance.new("Folder")
	mooseFolder.Name = "Moose"
	mooseFolder.Parent = Workspace

	local fxFolder = Instance.new("Folder")
	fxFolder.Name = "FX"
	fxFolder.Parent = Workspace
end

return WorldBuilder
