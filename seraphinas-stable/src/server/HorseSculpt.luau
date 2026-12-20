--!strict

-- Assembles a horse from the anatomical meshes in HorseMeshLibrary. Offsets are design-space
-- studs multiplied by the breed's scale, so every breed keeps the same joints and tack fit.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HorseMeshLibrary = require(Shared:WaitForChild("HorseMeshLibrary"))

local RigParts = require(script.Parent:WaitForChild("RigParts"))

local HorseSculpt = {}

local Anatomy = HorseMeshLibrary.Anatomy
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
	Feather: Color3,
	-- Colour and material of one hair section out of `count`
	Hair: (index: number, count: number) -> (Color3, Enum.Material),
}

export type Body = {
	Torso: BasePart,
	Neck: BasePart,
	Head: BasePart,
	Muzzle: BasePart,
	TailRoot: BasePart,
	UpperLegs: { [string]: BasePart },
	LowerLegs: { [string]: BasePart },
}

HorseSculpt.IsAvailable = HorseMeshLibrary.IsAvailable

function HorseSculpt.ComputeScales(
	bodyW: number,
	bodyH: number,
	bodyLen: number,
	neckLen: number,
	headScale: number,
	legThick: number,
	hipHeight: number
): Scales
	local body = Vector3.new(bodyW / 1.56, bodyH / 1.62, bodyLen / 4.30)
	local leg = legThick / 0.40
	local rise = hipHeight / Anatomy.HIP_HEIGHT
	return {
		Body = body,
		Neck = Vector3.new(body.X, neckLen / 1.95, body.Y),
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
	local part = HorseMeshLibrary.Place(meshName, partName, scale, color, material, parent)
	RigParts.Weld(base, part, CFrame.new())
	return part
end

function HorseSculpt.BuildBody(
	model: Model,
	hrp: BasePart,
	torsoOffsetY: number,
	hipOffsetY: number,
	scales: Scales,
	palette: Palette,
	maneThickness: number,
	featheredHooves: boolean
): Body
	local place = HorseMeshLibrary.Place
	local coat = palette.Coat
	local b, n, h, l = scales.Body, scales.Neck, scales.Head, scales.Leg

	local torso = place("Body", "Torso", b, coat, SMOOTH, model)
	RigParts.Motor("RootJoint", hrp, torso, CFrame.new(0, torsoOffsetY, 0), CFrame.new())

	local neck = place("Neck", "Neck", n, coat, SMOOTH, model)
	RigParts.Motor(
		"NeckJoint",
		torso,
		neck,
		CFrame.new(Vector3.new(0, 0.34, -1.36) * b) * CFrame.Angles(math.rad(-40), 0, 0),
		CFrame.new()
	)

	local head = place("Head", "Head", h, coat, SMOOTH, model)
	RigParts.Motor(
		"HeadJoint",
		neck,
		head,
		CFrame.new(Vector3.new(0, 1.56, -0.02) * n) * CFrame.Angles(math.rad(-4), 0, 0),
		CFrame.new(Vector3.new(0, -0.06, 0.34) * h)
	)

	local muzzle = overlay("Muzzle", "Muzzle", head, h, palette.Muzzle, SMOOTH, model)
	local leadAttachment = Instance.new("Attachment")
	leadAttachment.Name = "LeadAttachment"
	leadAttachment.Position = Vector3.new(0, -0.22, 0.10) * h
	leadAttachment.Axis = -Vector3.yAxis
	leadAttachment.Parent = muzzle

	-- Hair volume grows outward from the crest without lifting off it
	local hairScale = n
		* Vector3.new(1 + (maneThickness - 1) * 0.22, 1, 1 + (maneThickness - 1) * 0.10)
	for i = 1, Anatomy.MANE_LOCKS do
		local color, material = palette.Hair(i, Anatomy.MANE_LOCKS)
		overlay("ManeLock" .. i, "ManeLock_" .. i, neck, hairScale, color, material, model)
	end
	local forelockColor, forelockMaterial = palette.Hair(1, Anatomy.MANE_LOCKS)
	overlay("Forelock", "Forelock", head, h, forelockColor, forelockMaterial, model)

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
			CFrame.new(Vector3.new(side * 0.290, 0.115, -0.15) * s)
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
			CFrame.new(Vector3.new(side * 0.278, 0.187, -0.145) * s)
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
			Vector3.new(0.05, 0.11, 0.075) * s,
			RigParts.LerpColor(palette.Muzzle, Color3.fromRGB(20, 12, 14), 0.85),
			SMOOTH,
			model
		)
		RigParts.Weld(
			head,
			nostril,
			CFrame.new(Vector3.new(side * 0.192, -0.035, -1.11) * s)
				* CFrame.Angles(math.rad(32), math.rad(side * 24), 0)
		)

		local ear = place("Ear", name .. "Ear", h, coat, SMOOTH, model)
		RigParts.Motor(
			name .. "EarJoint",
			head,
			ear,
			CFrame.new(Vector3.new(side * 0.175, 0.28, 0.33) * s)
				* CFrame.Angles(math.rad(16), math.rad(side * -22), math.rad(side * -12)),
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

	local tailScale = scales.Tail * Vector3.new(maneThickness, 1, maneThickness)
	local tailColor, tailMaterial = palette.Hair(1, 4)
	local tail = place("Tail", "TailRoot", tailScale, tailColor, tailMaterial, model)
	RigParts.Motor(
		"TailJoint",
		torso,
		tail,
		CFrame.new(Vector3.new(0, 0.42, 1.98) * b),
		CFrame.new()
	)
	for i, side in { -1, 1 } do
		local color, material = palette.Hair(i + 1, 4)
		local strand = place(
			"TailStrand",
			"TailStrand_" .. (if side < 0 then "L" else "R"),
			tailScale,
			color,
			material,
			model
		)
		-- The strand mesh leans toward +X; a half turn about its length would flip it forward,
		-- so the left strand is angled across instead.
		RigParts.Weld(
			tail,
			strand,
			if side > 0
				then CFrame.new()
				else CFrame.new(-0.20 * tailScale.X, 0, -0.02) * CFrame.Angles(
					0,
					math.rad(-14),
					0
				)
		)
	end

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
				side * (if isFront then 0.43 else 0.44) * b.X,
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
		local hoof = place("Hoof", prefix .. "_Hoof", l, Color3.fromRGB(62, 52, 46), SMOOTH, model)
		RigParts.Weld(lower, hoof, ground)
		if featheredHooves then
			local feather =
				place("Feather", prefix .. "_Feather", l, palette.Feather, SMOOTH, model)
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

function HorseSculpt.BuildHorn(
	model: Model,
	head: BasePart,
	scales: Scales,
	color: Color3
): BasePart
	local horn =
		HorseMeshLibrary.Place("Horn", "Horn", scales.Head, color, Enum.Material.Neon, model)
	RigParts.Weld(
		head,
		horn,
		CFrame.new(Vector3.new(0, 0.36, -0.06) * scales.Head) * CFrame.Angles(math.rad(-24), 0, 0)
	)
	return horn
end

function HorseSculpt.BuildWing(
	model: Model,
	torso: BasePart,
	side: number,
	scales: Scales,
	baseColor: Color3,
	tipColor: Color3,
	accentColor: Color3
)
	local prefix = if side < 0 then "LeftWing" else "RightWing"
	local arm = HorseMeshLibrary.Place(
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
		CFrame.new(Vector3.new(side * 0.56, 0.52, -0.72) * scales.Body),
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
			local feather = HorseMeshLibrary.Place(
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

function HorseSculpt.BuildMarkings(
	model: Model,
	body: Body,
	scales: Scales,
	markingId: string,
	coat: Color3,
	secondary: Color3,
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

	if markingId == "white_socks" then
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
	elseif markingId == "pinto_patches" then
		onBody("PintoPatches", accent)
		overlay("NeckPatch", "NeckPatch", body.Neck, scales.Neck, accent, SMOOTH, folder)
	elseif markingId == "appaloosa_spots" then
		local isPale = coat.R + coat.G + coat.B > 2.6
		onBody("RumpBlanket", Color3.fromRGB(244, 240, 232))
		onBody("RumpSpots", if isPale then accent else secondary)
	elseif markingId == "dapples" then
		onBody("Dapples", RigParts.LerpColor(coat, accent, 0.4))
	elseif markingId == "starry_shimmer" then
		onBody("StarMarks", accent, Enum.Material.Neon)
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

function HorseSculpt.BuildTack(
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
			CFrame.new(Vector3.new(side * 0.915, 0.10, -0.16) * b)
				* CFrame.Angles(0, 0, math.rad(side * 3))
		)
		local iron = HorseMeshLibrary.Place(
			"StirrupIron",
			"StirrupIron" .. tag,
			Vector3.one,
			metal,
			Enum.Material.Metal,
			folder
		)
		RigParts.Weld(torso, iron, CFrame.new(Vector3.new(side * 0.91, -0.32, -0.16) * b))
	end

	tack("Noseband", "BridleNoseband", head, h, "Bridle", bridleColor, LEATHER)
	tack("Browband", "BridleBrowband", head, h, "Bridle", bridleColor, LEATHER)
	tack("Crownpiece", "BridleCrownpiece", head, h, "Bridle", bridleColor, LEATHER)
	for _, side in { -1, 1 } do
		local tag = if side < 0 then "L" else "R"
		tack("CheekStrap" .. tag, "BridleCheek" .. tag, head, h, "Bridle", bridleColor, LEATHER)

		local bit = HorseMeshLibrary.Place(
			"BitRing",
			"BridleBit" .. tag,
			h,
			metal,
			Enum.Material.Metal,
			folder
		)
		RigParts.Weld(head, bit, CFrame.new(Vector3.new(side * 0.215, -0.14, -0.92) * h))

		-- Reins run from the bit, along the neck, to rest just ahead of the pommel
		local headOrigin = RigParts.OriginCFrame(head)
		local neckOrigin = RigParts.OriginCFrame(body.Neck)
		local torsoOrigin = RigParts.OriginCFrame(torso)
		rope(body.Neck, "BridleRein" .. tag, {
			headOrigin * (Vector3.new(side * 0.22, -0.16, -0.90) * h),
			neckOrigin * (Vector3.new(side * 0.50, 0.42, 0.10) * scales.Neck),
			torsoOrigin * (Vector3.new(side * 0.30, 0.90, -0.72) * b),
			torsoOrigin * (Vector3.new(0, 0.98, -0.60) * b),
		}, 0.045, bridleColor, folder)
	end
end

function HorseSculpt.ComputeAccessoryFit(body: Body, scales: Scales, maneThickness: number)
	local n = scales.Neck
	local volume = (maneThickness - 1) * 0.08
	local function crest(along: number, depth: number): CFrame
		return CFrame.new(Vector3.new(0.10, along, depth + volume) * n)
	end
	return {
		Bows = { crest(1.34, 0.46), crest(0.86, 0.58), crest(0.38, 0.72) },
		TailBow = CFrame.new(Vector3.new(0, -0.06, 0.30) * scales.Tail),
		TailRibbon = CFrame.new(Vector3.new(0, -0.66, 0.56) * scales.Tail)
			* CFrame.Angles(math.rad(-4), 0, 0),
		Crown = CFrame.new(Vector3.new(0, 0.40, 0.13) * scales.Head)
			* CFrame.Angles(math.rad(12), 0, 0),
		CrownWidth = 0.56 * scales.Head.X,
		Pendant = CFrame.new(Vector3.new(0, 0.72, -0.52) * n),
		BuildCollar = function(parent: Instance, color: Color3): BasePart
			return overlay(
				"Collar",
				"StarlightCollar",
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
			return HorseMeshLibrary.Place("Pouch", name, size, color, LEATHER, parent)
		end,
	}
end

function HorseSculpt.BuildMud(model: Model, body: Body, scales: Scales)
	local folder = Instance.new("Folder")
	folder.Name = "MudSpots"
	folder.Parent = model

	local mudColor = Color3.fromRGB(98, 72, 48)
	local mud = Enum.Material.Mud
	overlay("MudSplashes", "MudBody", body.Torso, scales.Body, mudColor, mud, folder).Transparency =
		1
	for prefix, lowerLeg in body.LowerLegs do
		local sock = HorseMeshLibrary.Place(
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

return HorseSculpt
