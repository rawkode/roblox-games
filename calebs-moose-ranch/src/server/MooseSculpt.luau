--!strict

-- Assembles a moose from the anatomical meshes in MooseMeshLibrary. Offsets are design-space
-- studs multiplied by the breed's scale, so every breed keeps the same joints and tack fit.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MooseMeshLibrary = require(Shared:WaitForChild("MooseMeshLibrary"))

local RigParts = require(script.Parent:WaitForChild("RigParts"))

local MooseSculpt = {}

local Anatomy = MooseMeshLibrary.Anatomy
local SMOOTH = Enum.Material.SmoothPlastic
local LEATHER = Enum.Material.Leather

export type Scales = {
	Body: Vector3,
	Neck: Vector3,
	Head: Vector3,
	Leg: Vector3,
	Tail: Vector3,
}

export type Palette = {
	Coat: Color3,
	Points: Color3,
	Muzzle: Color3,
	Ruff: Color3,
	Shaggy: Color3,
}

export type Body = {
	Torso: BasePart,
	Neck: BasePart,
	Head: BasePart,
	Muzzle: BasePart,
	AntlerL: BasePart?,
	AntlerR: BasePart?,
	TailRoot: BasePart,
	UpperLegs: { [string]: BasePart },
	LowerLegs: { [string]: BasePart },
}

MooseSculpt.IsAvailable = MooseMeshLibrary.IsAvailable

function MooseSculpt.ComputeScales(
	bodyW: number,
	bodyH: number,
	bodyLen: number,
	neckLen: number,
	headScale: number,
	legThick: number,
	hipHeight: number
): Scales
	local body = Vector3.new(bodyW / 1.66, bodyH / 1.72, bodyLen / 4.25)
	local leg = legThick / 0.40
	local rise = hipHeight / Anatomy.HIP_HEIGHT
	return {
		Body = body,
		Neck = Vector3.new(body.X, neckLen / 1.68, body.Y),
		Head = Vector3.one * headScale,
		Leg = Vector3.new(leg, rise, leg),
		Tail = Vector3.new(body.X, math.min(1, rise), body.X),
	}
end

-- Welds a mesh that was generated on the same surface as `base`, so no offset is needed
local function overlay(
	meshName: string,
	partName: string,
	base: BasePart,
	scale: Vector3,
	color: Color3,
	material: Enum.Material,
	parent: Instance
): BasePart
	local part = MooseMeshLibrary.Place(meshName, partName, scale, color, material, parent)
	RigParts.Weld(base, part, CFrame.new())
	return part
end

function MooseSculpt.BuildBody(
	model: Model,
	hrp: BasePart,
	torsoOffsetY: number,
	hipOffsetY: number,
	scales: Scales,
	palette: Palette,
	shaggyHooves: boolean
): Body
	local place = MooseMeshLibrary.Place
	local coat = palette.Coat
	local b, n, h, l = scales.Body, scales.Neck, scales.Head, scales.Leg

	local torso = place("Body", "Torso", b, coat, SMOOTH, model)
	RigParts.Motor("RootJoint", hrp, torso, CFrame.new(0, torsoOffsetY, 0), CFrame.new())

	local neck = place("Neck", "Neck", n, coat, SMOOTH, model)
	RigParts.Motor(
		"NeckJoint",
		torso,
		neck,
		CFrame.new(Vector3.new(0, 0.30, -1.34) * b) * CFrame.Angles(math.rad(-58), 0, 0),
		CFrame.new()
	)

	local head = place("Head", "Head", h, coat, SMOOTH, model)
	RigParts.Motor(
		"HeadJoint",
		neck,
		head,
		CFrame.new(Vector3.new(0, 1.34, -0.02) * n) * CFrame.Angles(math.rad(24), 0, 0),
		CFrame.new(Vector3.new(0, -0.06, 0.34) * h)
	)

	local muzzle = overlay("Muzzle", "Muzzle", head, h, palette.Muzzle, SMOOTH, model)
	local leadAttachment = Instance.new("Attachment")
	leadAttachment.Name = "LeadAttachment"
	leadAttachment.Position = Vector3.new(0, -0.30, 0.10) * h
	leadAttachment.Axis = -Vector3.yAxis
	leadAttachment.Parent = muzzle

	overlay("HumpRuff", "ShoulderHump", torso, b, palette.Ruff, SMOOTH, model)
	overlay("NeckRuff", "NeckRuff", neck, n, palette.Ruff, SMOOTH, model)
	local bell = place("Bell", "MooseBell", h, palette.Ruff, SMOOTH, model)
	-- Undo the forward lean of the neck so the bell hangs straight down
	RigParts.Weld(
		neck,
		bell,
		CFrame.new(Vector3.new(0, 0.98, -0.40) * n) * CFrame.Angles(math.rad(58), 0, 0)
	)

	for _, side in { -1, 1 } do
		local name = if side < 0 then "Left" else "Right"
		local s = h.X

		local eye = place(
			"Orb",
			name .. "Eye",
			Vector3.new(0.13, 0.15, 0.19) * s,
			Color3.fromRGB(32, 20, 16),
			SMOOTH,
			model
		)
		eye.Reflectance = 0.12
		RigParts.Weld(
			head,
			eye,
			CFrame.new(Vector3.new(side * 0.283, 0.095, -0.19) * s)
				* CFrame.Angles(math.rad(-4), math.rad(side * 10), 0)
		)
		local lid = place(
			"Orb",
			name .. "Eyelid",
			Vector3.new(0.14, 0.085, 0.22) * s,
			RigParts.LerpColor(coat, Color3.new(), 0.16),
			SMOOTH,
			model
		)
		RigParts.Weld(
			head,
			lid,
			CFrame.new(Vector3.new(side * 0.272, 0.167, -0.185) * s)
				* CFrame.Angles(math.rad(4), math.rad(side * 10), 0)
		)
		local shine = place(
			"Orb",
			name .. "EyeShine",
			Vector3.one * 0.030 * s,
			Color3.new(1, 1, 1),
			Enum.Material.Neon,
			model
		)
		RigParts.Weld(eye, shine, CFrame.new(Vector3.new(side * 0.052, 0.035, -0.035) * s))

		local nostril = place(
			"Orb",
			name .. "Nostril",
			Vector3.new(0.07, 0.11, 0.16) * s,
			RigParts.LerpColor(palette.Muzzle, Color3.fromRGB(20, 12, 14), 0.85),
			SMOOTH,
			model
		)
		RigParts.Weld(
			head,
			nostril,
			CFrame.new(Vector3.new(side * 0.272, -0.15, -1.35) * s)
				* CFrame.Angles(math.rad(30), math.rad(side * 16), 0)
		)

		local ear = place("Ear", name .. "Ear", h, coat, SMOOTH, model)
		RigParts.Motor(
			name .. "EarJoint",
			head,
			ear,
			CFrame.new(Vector3.new(side * 0.22, 0.20, 0.42) * s)
				* CFrame.Angles(math.rad(22), math.rad(side * -35), math.rad(side * -48)),
			CFrame.new()
		)
		overlay(
			"EarLining",
			name .. "EarInner",
			ear,
			h,
			RigParts.LerpColor(coat, Color3.fromRGB(196, 148, 140), 0.55),
			SMOOTH,
			model
		)
	end

	local tail = place("Tail", "TailRoot", b, palette.Coat, SMOOTH, model)
	RigParts.Motor(
		"TailJoint",
		torso,
		tail,
		CFrame.new(Vector3.new(0, 0.32, 1.92) * b),
		CFrame.new()
	)

	local upperLegs: { [string]: BasePart } = {}
	local lowerLegs: { [string]: BasePart } = {}
	for _, prefix in { "FL", "FR", "BL", "BR" } do
		local isFront = string.sub(prefix, 1, 1) == "F"
		local side = if string.sub(prefix, 2, 2) == "L" then -1 else 1
		local kneeHeight = if isFront then Anatomy.FRONT_KNEE_HEIGHT else Anatomy.HIND_HOCK_HEIGHT
		local setback = if isFront then 0 else Anatomy.HIND_HOCK_SETBACK

		local upper = place(
			if isFront then "FrontUpperLeg" else "HindUpperLeg",
			prefix .. "_UpperLeg",
			l,
			coat,
			SMOOTH,
			model
		)
		RigParts.Motor(
			prefix .. "_Hip",
			torso,
			upper,
			CFrame.new(
				side * (if isFront then 0.45 else 0.46) * b.X,
				hipOffsetY,
				(if isFront then -1.26 else 1.28) * b.Z
			),
			CFrame.new()
		)
		upperLegs[prefix] = upper

		local lower = place(
			if isFront then "FrontLowerLeg" else "HindLowerLeg",
			prefix .. "_LowerLeg",
			l,
			palette.Points,
			SMOOTH,
			model
		)
		RigParts.Motor(
			prefix .. "_Knee",
			upper,
			lower,
			CFrame.new(Vector3.new(0, kneeHeight - Anatomy.HIP_HEIGHT, setback) * l),
			CFrame.new()
		)
		lowerLegs[prefix] = lower

		local ground = CFrame.new(0, -kneeHeight * l.Y, 0)
		local hoof = place("Hoof", prefix .. "_Hoof", l, Color3.fromRGB(52, 44, 40), SMOOTH, model)
		RigParts.Weld(lower, hoof, ground)
		if shaggyHooves then
			local feather =
				place("Feather", prefix .. "_ShaggyTuft", l, palette.Shaggy, SMOOTH, model)
			RigParts.Weld(lower, feather, ground)
		end
	end

	return {
		Torso = torso,
		Neck = neck,
		Head = head,
		Muzzle = muzzle,
		TailRoot = tail,
		UpperLegs = upperLegs,
		LowerLegs = lowerLegs,
	}
end

-- Antlers are level with the ground in the rest pose even though the skull tilts forward
function MooseSculpt.BuildAntlers(
	model: Model,
	body: Body,
	style: string,
	size: number,
	segment: (index: number, count: number) -> (Color3, Enum.Material),
	glowColor: Color3?,
	glowBrightness: number,
	glowRange: number
)
	local folder = Instance.new("Folder")
	folder.Name = "Antlers"
	folder.Parent = model
	local isRoyal = style == "royal_crown"
	local scale = Vector3.one * size
	local skull = body.Head.Size.X / 0.68

	for _, side in { -1, 1 } do
		local tag = if side < 0 then "L" else "R"
		local beamColor, beamMaterial = segment(1, 5)
		local beam = MooseMeshLibrary.Place(
			"AntlerBeam" .. tag,
			"AntlerBeam_" .. tag,
			scale,
			beamColor,
			beamMaterial,
			folder
		)
		RigParts.Weld(
			body.Head,
			beam,
			CFrame.new(Vector3.new(side * 0.20, 0.26, 0.26) * skull)
				* CFrame.Angles(math.rad(34), 0, 0)
				* CFrame.Angles(0, math.rad(side * -8), math.rad(side * 6))
		)
		if side < 0 then
			body.AntlerL = beam
		else
			body.AntlerR = beam
		end

		local function add(meshName: string, partName: string, index: number): BasePart
			local color, material = segment(index, 5)
			return overlay(
				meshName .. tag,
				partName .. "_" .. tag,
				beam,
				scale,
				color,
				material,
				folder
			)
		end
		local main: BasePart
		if style == "buds" then
			main = add("AntlerBud", "AntlerBud", 2)
		elseif style == "forked" then
			main = add("AntlerFork", "AntlerOuter", 2)
			add("AntlerForkTines", "AntlerTines", 4)
			add("AntlerBrow", "AntlerBrow", 3)
		else
			main = add("AntlerPalm", "AntlerPalm", 2)
			add("AntlerBrow", "AntlerBrow", 3)
			add(if isRoyal then "RoyalTinesA" else "AntlerTinesA", "AntlerTinesA", 4)
			add(if isRoyal then "RoyalTinesB" else "AntlerTinesB", "AntlerTinesB", 5)
		end
		if glowColor then
			local light = Instance.new("PointLight")
			light.Name = "AntlerGlow_" .. tag
			light.Color = glowColor
			light.Brightness = glowBrightness
			light.Range = glowRange
			light.Shadows = false
			light.Parent = main
		end
	end
end

function MooseSculpt.BuildWing(
	model: Model,
	torso: BasePart,
	side: number,
	scales: Scales,
	baseColor: Color3,
	tipColor: Color3,
	accentColor: Color3
)
	local prefix = if side < 0 then "LeftWing" else "RightWing"
	local arm = MooseMeshLibrary.Place(
		"Orb",
		prefix,
		Vector3.new(1.90, 0.26, 0.42),
		baseColor,
		SMOOTH,
		model
	)
	RigParts.Motor(
		prefix .. "Joint",
		torso,
		arm,
		CFrame.new(Vector3.new(side * 0.62, 0.50, -0.72) * scales.Body),
		CFrame.new(-side * 0.80, 0, 0)
	)

	-- Long primaries fan out from the arm, with two shorter rows of coverts layered on top
	local rows = {
		{ Count = 9, Length = 2.25, Width = 0.40, Lift = 0.00, Color = tipColor },
		{ Count = 8, Length = 1.35, Width = 0.36, Lift = 0.07, Color = accentColor },
		{ Count = 7, Length = 0.75, Width = 0.32, Lift = 0.13, Color = baseColor },
	}
	local index = 0
	for _, row in rows do
		for i = 1, row.Count do
			index += 1
			local t = (i - 1) / (row.Count - 1)
			local length = row.Length * (0.72 + 0.42 * math.sin(math.pi * (0.15 + 0.65 * t)))
			local feather = MooseMeshLibrary.Place(
				"WingFeather",
				prefix .. "_Feather_" .. index,
				Vector3.new(row.Width, 0.32, length),
				row.Color,
				SMOOTH,
				model
			)
			RigParts.Weld(
				arm,
				feather,
				CFrame.new(side * (-0.72 + 1.58 * t), row.Lift - 0.03 * t, -0.02)
					* CFrame.Angles(
						math.rad(2),
						math.rad(side * (2 + 66 * t * t)),
						math.rad(side * -6)
					)
			)
		end
	end
end

function MooseSculpt.BuildMarkings(
	model: Model,
	body: Body,
	scales: Scales,
	markingId: string,
	coat: Color3,
	accent: Color3
)
	if markingId == "solid" then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "Markings"
	folder.Parent = model

	local function onBody(meshName: string, color: Color3, material: Enum.Material?)
		local part =
			overlay(meshName, meshName, body.Torso, scales.Body, color, material or SMOOTH, folder)
		part.CastShadow = false
	end

	if markingId == "pale_stockings" then
		for prefix, lowerLeg in body.LowerLegs do
			local isFront = string.sub(prefix, 1, 1) == "F"
			overlay(
				if isFront then "FrontSock" else "HindSock",
				prefix .. "_Sock",
				lowerLeg,
				scales.Leg,
				accent,
				SMOOTH,
				folder
			)
		end
	elseif markingId == "face_blaze" then
		overlay("Blaze", "FaceBlaze", body.Head, scales.Head, accent, SMOOTH, folder)
	elseif markingId == "woodland_patches" then
		onBody("WoodlandPatches", accent)
	elseif markingId == "birch_spots" then
		onBody("BirchSpots", accent)
	elseif markingId == "frost_dapples" then
		onBody("Dapples", RigParts.LerpColor(coat, accent, 0.45))
	elseif markingId == "aurora_shimmer" then
		onBody("ShimmerMarks", accent, Enum.Material.Neon)
	end
end

-- Straight leather segments between world positions, welded to one part
local function rope(
	base: BasePart,
	name: string,
	points: { Vector3 },
	diameter: number,
	color: Color3,
	parent: Instance
)
	local origin = RigParts.OriginCFrame(base)
	for i = 1, #points - 1 do
		local a, c = points[i], points[i + 1]
		local segment = RigParts.Cylinder(
			if i == 1 then name else name .. "_" .. i,
			(c - a).Magnitude + diameter * 0.5,
			diameter,
			color,
			LEATHER,
			parent
		)
		segment:SetAttribute("TackSlot", "Bridle")
		local along = CFrame.lookAt((a + c) * 0.5, c) * CFrame.Angles(0, math.pi * 0.5, 0)
		RigParts.Weld(base, segment, origin:ToObjectSpace(along))
	end
end

function MooseSculpt.BuildTack(
	model: Model,
	body: Body,
	scales: Scales,
	saddleColor: Color3,
	blanketColor: Color3,
	bridleColor: Color3
)
	local folder = Instance.new("Folder")
	folder.Name = "Tack"
	folder.Parent = model

	local metal = Color3.fromRGB(206, 208, 214)
	local function tack(
		meshName: string,
		partName: string,
		base: BasePart,
		scale: Vector3,
		slot: string,
		color: Color3,
		material: Enum.Material
	)
		overlay(meshName, partName, base, scale, color, material, folder):SetAttribute(
			"TackSlot",
			slot
		)
	end

	local torso, head = body.Torso, body.Head
	local b, h = scales.Body, scales.Head
	overlay(
		"SaddlePadTrim",
		"BlanketTrim",
		torso,
		b,
		Color3.fromRGB(232, 212, 158),
		Enum.Material.Fabric,
		folder
	)
	tack("SaddlePad", "Blanket", torso, b, "Blanket", blanketColor, Enum.Material.Fabric)
	tack("Girth", "SaddleGirth", torso, b, "Saddle", saddleColor, LEATHER)
	tack("SaddleFlapL", "SaddleFlapL", torso, b, "Saddle", saddleColor, LEATHER)
	tack("SaddleFlapR", "SaddleFlapR", torso, b, "Saddle", saddleColor, LEATHER)
	tack("Saddle", "Saddle", torso, b, "Saddle", saddleColor, LEATHER)

	for _, side in { -1, 1 } do
		local tag = if side < 0 then "L" else "R"
		local strap = RigParts.Part(
			"StirrupStrap" .. tag,
			Vector3.new(0.03, 0.62 * b.Y, 0.075),
			saddleColor,
			LEATHER,
			Enum.PartType.Block,
			folder
		)
		strap:SetAttribute("TackSlot", "Saddle")
		RigParts.Weld(
			torso,
			strap,
			CFrame.new(Vector3.new(side * 0.955, 0.10, 0.05) * b)
				* CFrame.Angles(0, 0, math.rad(side * 3))
		)
		local iron = MooseMeshLibrary.Place(
			"StirrupIron",
			"StirrupIron" .. tag,
			Vector3.one,
			metal,
			Enum.Material.Metal,
			folder
		)
		RigParts.Weld(torso, iron, CFrame.new(Vector3.new(side * 0.95, -0.32, 0.05) * b))
	end

	tack("Noseband", "BridleNoseband", head, h, "Bridle", bridleColor, LEATHER)
	tack("Browband", "BridleBrowband", head, h, "Bridle", bridleColor, LEATHER)
	tack("Crownpiece", "BridleCrownpiece", head, h, "Bridle", bridleColor, LEATHER)
	for _, side in { -1, 1 } do
		local tag = if side < 0 then "L" else "R"
		tack("CheekStrap" .. tag, "BridleCheek" .. tag, head, h, "Bridle", bridleColor, LEATHER)

		local bit = MooseMeshLibrary.Place(
			"BitRing",
			"BridleBit" .. tag,
			h,
			metal,
			Enum.Material.Metal,
			folder
		)
		RigParts.Weld(head, bit, CFrame.new(Vector3.new(side * 0.300, -0.20, -1.08) * h))

		-- Reins run from the bit, along the neck, to rest just ahead of the pommel
		local headOrigin = RigParts.OriginCFrame(head)
		local neckOrigin = RigParts.OriginCFrame(body.Neck)
		local torsoOrigin = RigParts.OriginCFrame(torso)
		rope(body.Neck, "BridleRein" .. tag, {
			headOrigin * (Vector3.new(side * 0.305, -0.22, -1.06) * h),
			neckOrigin * (Vector3.new(side * 0.55, 0.42, 0.10) * scales.Neck),
			torsoOrigin * (Vector3.new(side * 0.44, 0.96, -0.80) * b),
			torsoOrigin * (Vector3.new(0, 1.12, -0.30) * b),
		}, 0.045, bridleColor, folder)
	end
end

function MooseSculpt.ComputeAccessoryFit(body: Body, scales: Scales)
	local n, b = scales.Neck, scales.Body
	return {
		TailBow = CFrame.new(Vector3.new(0, 0.00, 0.16) * b),
		Garland = CFrame.new(Vector3.new(0, 0.36, 0.02) * scales.Head)
			* CFrame.Angles(math.rad(14), 0, 0),
		GarlandWidth = 0.60 * scales.Head.X,
		Pendant = CFrame.new(Vector3.new(0, 0.60, -0.66) * n),
		Bedroll = CFrame.new(Vector3.new(0, 0.85, 1.16) * b),
		BuildCollar = function(parent: Instance, color: Color3): BasePart
			return overlay(
				"Collar",
				"AuroraCollar",
				body.Neck,
				n,
				color,
				Enum.Material.Neon,
				parent
			)
		end,
		BuildPouch = function(
			parent: Instance,
			name: string,
			size: Vector3,
			color: Color3
		): BasePart
			return MooseMeshLibrary.Place("Pouch", name, size, color, LEATHER, parent)
		end,
	}
end

function MooseSculpt.BuildMud(model: Model, body: Body, scales: Scales)
	local folder = Instance.new("Folder")
	folder.Name = "MudSpots"
	folder.Parent = model

	local mudColor = Color3.fromRGB(98, 72, 48)
	local mud = Enum.Material.Mud
	overlay("MudSplashes", "MudBody", body.Torso, scales.Body, mudColor, mud, folder).Transparency =
		1
	for prefix, lowerLeg in body.LowerLegs do
		local sock = MooseMeshLibrary.Place(
			"MudSock",
			"MudLeg_" .. prefix,
			scales.Leg,
			mudColor,
			mud,
			folder
		)
		sock.Transparency = 1
		local isFront = string.sub(prefix, 1, 1) == "F"
		local drop = if isFront then 0 else Anatomy.FRONT_KNEE_HEIGHT - Anatomy.HIND_HOCK_HEIGHT
		RigParts.Weld(lowerLeg, sock, CFrame.new(0, drop * scales.Leg.Y, 0))
	end
end

return MooseSculpt
