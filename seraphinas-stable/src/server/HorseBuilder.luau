--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CareLogic = require(Shared:WaitForChild("CareLogic"))
local Config = require(Shared:WaitForChild("Config"))
local HorseCatalog = require(Shared:WaitForChild("HorseCatalog"))
local Types = require(Shared:WaitForChild("Types"))

type HorseData = Types.HorseData
type HorseStats = Types.HorseStats
type TackData = Types.TackData
type BreedInfo = Types.BreedInfo
type CoatInfo = Types.CoatInfo
type MarkingInfo = Types.MarkingInfo
type ManeInfo = Types.ManeInfo
type RGB = Types.RGB

local HorseBuilder = {}

local MOOD_STYLE: { [string]: { Icon: string, Color: Color3 } } = {
	Thriving = { Icon = "✨", Color = Color3.fromRGB(255, 224, 128) },
	Happy = { Icon = "💛", Color = Color3.fromRGB(168, 238, 176) },
	Content = { Icon = "🌿", Color = Color3.fromRGB(186, 220, 248) },
	["Needs Care"] = { Icon = "💧", Color = Color3.fromRGB(255, 176, 152) },
}

local PASTEL_RAINBOW_PALETTE: { Color3 } = {
	Color3.fromRGB(252, 180, 214),
	Color3.fromRGB(255, 214, 172),
	Color3.fromRGB(255, 244, 178),
	Color3.fromRGB(178, 242, 212),
	Color3.fromRGB(164, 228, 250),
	Color3.fromRGB(208, 184, 252),
}

local ROSE_GOLD_PALETTE: { Color3 } = {
	Color3.fromRGB(232, 154, 146),
	Color3.fromRGB(246, 184, 176),
	Color3.fromRGB(252, 216, 182),
	Color3.fromRGB(255, 232, 206),
}

local STARLIGHT_VIOLET_PALETTE: { Color3 } = {
	Color3.fromRGB(108, 74, 194),
	Color3.fromRGB(142, 108, 228),
	Color3.fromRGB(184, 150, 252),
	Color3.fromRGB(224, 210, 255),
}

local function rgbToColor3(rgb: RGB?): Color3
	if not rgb then
		return Color3.fromRGB(255, 255, 255)
	end
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function lerpColor(a: Color3, b: Color3, t: number): Color3
	return a:Lerp(b, math.clamp(t, 0, 1))
end

local function getManeSegmentColor(
	mane: ManeInfo,
	index: number,
	count: number
): (Color3, Enum.Material)
	if mane.Id == "pastel_rainbow" then
		local idx = ((index - 1) % #PASTEL_RAINBOW_PALETTE) + 1
		return PASTEL_RAINBOW_PALETTE[idx], Enum.Material.SmoothPlastic
	elseif mane.Id == "rose_gold" then
		local idx = ((index - 1) % #ROSE_GOLD_PALETTE) + 1
		local mat = if index % 2 == 0 then Enum.Material.Metal else Enum.Material.SmoothPlastic
		return ROSE_GOLD_PALETTE[idx], mat
	elseif mane.Id == "starlight_violet" then
		local idx = ((index - 1) % #STARLIGHT_VIOLET_PALETTE) + 1
		local mat = if index % 3 == 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic
		return STARLIGHT_VIOLET_PALETTE[idx], mat
	end

	local base = rgbToColor3(mane.Color)
	local hi = rgbToColor3(mane.HighlightColor)
	local t = if count > 1 then (index - 1) / (count - 1) else 0
	return lerpColor(base, hi, (t * 0.65) + (if index % 2 == 0 then 0.2 else 0)),
		Enum.Material.SmoothPlastic
end

local function getHorsesFolder(): Folder
	local existing = Workspace:FindFirstChild("Horses")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "Horses"
	folder.Parent = Workspace
	return folder
end

local function getBreed(breedId: string): BreedInfo
	return HorseCatalog.BreedsById[breedId] or HorseCatalog.Breeds[1]
end

local function getCoat(coatId: string): CoatInfo
	return HorseCatalog.CoatsById[coatId] or HorseCatalog.Coats[1]
end

local function getMarking(markingId: string): MarkingInfo
	return HorseCatalog.MarkingsById[markingId] or HorseCatalog.Markings[1]
end

local function getMane(maneId: string): ManeInfo
	return HorseCatalog.ManesById[maneId] or HorseCatalog.Manes[1]
end

local function createPart(
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	parent: Instance
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Shape = shape or Enum.PartType.Block
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CastShadow = true
	part.Anchored = false
	part.CanCollide = false
	part.Massless = true
	part.Parent = parent
	return part
end

local function createSpecialPart(
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material?,
	meshType: Enum.MeshType,
	parent: Instance
): Part
	local part = createPart(name, size, color, material, Enum.PartType.Block, parent)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = meshType
	mesh.Parent = part
	return part
end

local function weldParts(part0: BasePart, part1: BasePart, offsetCFrame: CFrame): Weld
	part1.CFrame = part0.CFrame * offsetCFrame
	local weld = Instance.new("Weld")
	weld.Name = part1.Name .. "_Weld"
	weld.Part0 = part0
	weld.Part1 = part1
	weld.C0 = offsetCFrame
	weld.C1 = CFrame.new()
	weld.Parent = part1
	return weld
end

local function createMotor(
	name: string,
	part0: BasePart,
	part1: BasePart,
	c0: CFrame,
	c1: CFrame
): Motor6D
	part1.CFrame = part0.CFrame * c0 * c1:Inverse()
	local motor = Instance.new("Motor6D")
	motor.Name = name
	motor.Part0 = part0
	motor.Part1 = part1
	motor.C0 = c0
	motor.C1 = c1
	motor.Parent = part0
	return motor
end

local function ensurePhysicsRig(model: Model, hrp: BasePart, seatOffsetY: number, torso: BasePart)
	local centerAtt = hrp:FindFirstChild("CenterAttachment")
	if not (centerAtt and centerAtt:IsA("Attachment")) then
		centerAtt = Instance.new("Attachment")
		centerAtt.Name = "CenterAttachment"
		centerAtt.Parent = hrp
	end

	local ridingVel = hrp:FindFirstChild("RidingVelocity")
	if not (ridingVel and ridingVel:IsA("LinearVelocity")) then
		local lv = Instance.new("LinearVelocity")
		lv.Name = "RidingVelocity"
		lv.Attachment0 = centerAtt :: Attachment
		lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
		lv.PrimaryTangentAxis = Vector3.xAxis
		lv.SecondaryTangentAxis = Vector3.zAxis
		lv.PlaneVelocity = Vector2.zero
		lv.MaxForce = 60000
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.Enabled = false
		lv.Parent = hrp
	end

	local ridingOri = hrp:FindFirstChild("RidingOrientation")
	if not (ridingOri and ridingOri:IsA("AlignOrientation")) then
		local ao = Instance.new("AlignOrientation")
		ao.Name = "RidingOrientation"
		ao.Attachment0 = centerAtt :: Attachment
		ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
		ao.MaxTorque = 120000
		ao.Responsiveness = 18
		ao.CFrame = hrp.CFrame
		ao.Enabled = false
		ao.Parent = hrp
	end

	local existingSeat = model:FindFirstChild("RiderSeat")
	if not (existingSeat and existingSeat:IsA("Seat")) then
		local seat = Instance.new("Seat")
		seat.Name = "RiderSeat"
		seat.Size = Vector3.new(1.8, 0.5, 1.8)
		seat.Transparency = 1
		seat.CanCollide = false
		seat.Massless = true
		seat.Anchored = false
		seat.Disabled = true
		seat.TopSurface = Enum.SurfaceType.Smooth
		seat.BottomSurface = Enum.SurfaceType.Smooth
		seat.Parent = model
		weldParts(torso, seat, CFrame.new(0, seatOffsetY, 0.08))
	end
end

local function ensureEmitters(
	hrp: BasePart,
	breed: BreedInfo,
	isStarry: boolean,
	hrpHalfH: number,
	bodyLen: number
)
	local centerAtt = hrp:FindFirstChild("CenterAttachment")
	if not (centerAtt and centerAtt:IsA("Attachment")) then
		centerAtt = Instance.new("Attachment")
		centerAtt.Name = "CenterAttachment"
		centerAtt.Parent = hrp
	end

	if not hrp:FindFirstChild("HeartEmitter", true) then
		local hearts = Instance.new("ParticleEmitter")
		hearts.Name = "HeartEmitter"
		hearts.Enabled = false
		hearts.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		hearts.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 138, 186)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 184, 214)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 224, 236)),
		})
		hearts.LightEmission = 0.65
		hearts.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(0.4, 0.55),
			NumberSequenceKeypoint.new(1, 0),
		})
		hearts.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.7, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		})
		hearts.Lifetime = NumberRange.new(0.8, 1.35)
		hearts.Speed = NumberRange.new(2.2, 4.2)
		hearts.SpreadAngle = Vector2.new(38, 38)
		hearts.Acceleration = Vector3.new(0, 2.2, 0)
		hearts.Rate = 8
		hearts.Parent = centerAtt
	end

	if not hrp:FindFirstChild("SparkleEmitter", true) then
		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Name = "SparkleEmitter"
		sparkle.Enabled = breed.Category == "Magical" or isStarry
		sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparkle.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 250, 212)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(214, 236, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 206, 238)),
		})
		sparkle.LightEmission = 0.85
		sparkle.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.35, 0.34),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparkle.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.3),
			NumberSequenceKeypoint.new(1, 1),
		})
		sparkle.Lifetime = NumberRange.new(0.9, 1.6)
		sparkle.Speed = NumberRange.new(0.4, 1.3)
		sparkle.SpreadAngle = Vector2.new(180, 180)
		sparkle.Rate = if breed.Category == "Magical" then 5 else 3
		sparkle.Parent = centerAtt
	end

	if (breed.SparkleAura or isStarry) and not hrp:FindFirstChild("AuraEmitter", true) then
		local aura = Instance.new("ParticleEmitter")
		aura.Name = "AuraEmitter"
		aura.Enabled = true
		aura.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		if breed.Id == "starlight_alicorn" then
			aura.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(186, 152, 255)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 240, 178)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(168, 224, 255)),
			})
		elseif breed.Id == "seraphinas_pony" then
			aura.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(252, 180, 214)),
				ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 232, 148)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(172, 240, 212)),
				ColorSequenceKeypoint.new(0.75, Color3.fromRGB(164, 224, 252)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(208, 180, 255)),
			})
		else
			aura.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 198, 228)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 246, 196)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 232, 255)),
			})
		end
		aura.LightEmission = 0.9
		aura.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.4, 0.42),
			NumberSequenceKeypoint.new(1, 0),
		})
		aura.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		aura.Lifetime = NumberRange.new(1.2, 2.2)
		aura.Speed = NumberRange.new(0.6, 1.5)
		aura.SpreadAngle = Vector2.new(180, 180)
		aura.Acceleration = Vector3.new(0, 0.6, 0)
		aura.Rate = if breed.Id == "seraphinas_pony" then 8 else 6
		aura.Parent = centerAtt
	end

	local dustAtt = hrp:FindFirstChild("DustAttachment")
	if not (dustAtt and dustAtt:IsA("Attachment")) then
		dustAtt = Instance.new("Attachment")
		dustAtt.Name = "DustAttachment"
		dustAtt.Position = Vector3.new(0, -hrpHalfH + 0.18, bodyLen * 0.25)
		dustAtt.Parent = hrp
	end

	if not hrp:FindFirstChild("HoofDustEmitter", true) then
		local dust = Instance.new("ParticleEmitter")
		dust.Name = "HoofDustEmitter"
		dust.Enabled = false
		dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
		dust.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(224, 206, 178)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(240, 230, 210)),
		})
		dust.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.4),
			NumberSequenceKeypoint.new(0.5, 0.95),
			NumberSequenceKeypoint.new(1, 1.35),
		})
		dust.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45),
			NumberSequenceKeypoint.new(0.6, 0.72),
			NumberSequenceKeypoint.new(1, 1),
		})
		dust.Lifetime = NumberRange.new(0.45, 0.75)
		dust.Speed = NumberRange.new(1.5, 3.8)
		dust.SpreadAngle = Vector2.new(45, 25)
		dust.Acceleration = Vector3.new(0, 1.2, 0)
		dust.Rate = 18
		dust.Parent = dustAtt
	end
end

local function createOverheadGui(model: Model, adornee: BasePart, offsetY: number): BillboardGui
	local existing = model:FindFirstChild("NameTag")
	if existing and existing:IsA("BillboardGui") then
		return existing
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "NameTag"
	gui.Adornee = adornee
	gui.Size = UDim2.fromOffset(170, 52)
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	gui.MaxDistance = 65
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.Parent = model

	local bg = Instance.new("Frame")
	bg.Name = "Card"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(36, 26, 42)
	bg.BackgroundTransparency = 0.25
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = bg

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Color = Color3.fromRGB(255, 232, 200)
	stroke.Transparency = 0.45
	stroke.Parent = bg

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "HorseName"
	nameLabel.Size = UDim2.new(1, -12, 0, 24)
	nameLabel.Position = UDim2.fromOffset(6, 4)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.FredokaOne
	nameLabel.TextColor3 = Color3.fromRGB(255, 250, 240)
	nameLabel.TextScaled = true
	nameLabel.Text = "Horse"
	nameLabel.Parent = bg

	local subLabel = Instance.new("TextLabel")
	subLabel.Name = "StatusText"
	subLabel.Size = UDim2.new(1, -12, 0, 18)
	subLabel.Position = UDim2.fromOffset(6, 29)
	subLabel.BackgroundTransparency = 1
	subLabel.Font = Enum.Font.GothamBold
	subLabel.TextColor3 = Color3.fromRGB(255, 224, 128)
	subLabel.TextScaled = true
	subLabel.Text = "Bond Lv 1 • ✨ Thriving"
	subLabel.Parent = bg

	return gui
end

local function buildMarkings(
	model: Model,
	marking: MarkingInfo,
	coat: CoatInfo,
	torso: BasePart,
	chest: BasePart,
	rump: BasePart,
	neck: BasePart,
	head: BasePart,
	lowerLegs: { [string]: BasePart },
	bodyW: number,
	bodyH: number,
	bodyLen: number,
	neckLen: number,
	headLen: number,
	headW: number,
	headH: number,
	legThick: number,
	lowerLen: number
)
	if marking.Id == "solid" then
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = "Markings"
	folder.Parent = model

	local accent = rgbToColor3(marking.AccentColor)
	local secondary = rgbToColor3(coat.SecondaryColor)

	if marking.Id == "white_socks" then
		local sockHeight = lowerLen * 0.56
		for prefix, lowerLeg in lowerLegs do
			local sock = createPart(
				prefix .. "_Sock",
				Vector3.new(legThick * 0.96, sockHeight, legThick * 0.96),
				accent,
				Enum.Material.SmoothPlastic,
				Enum.PartType.Block,
				folder
			)
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Cylinder
			mesh.Parent = sock
			-- Cylinder axis is X, rotate around Z so it runs along Y
			local sizeCopy = sock.Size
			sock.Size = Vector3.new(sizeCopy.Y, sizeCopy.X, sizeCopy.Z)
			weldParts(
				lowerLeg,
				sock,
				CFrame.new(0, -lowerLen * 0.22, 0) * CFrame.Angles(0, 0, math.rad(90))
			)
		end
	elseif marking.Id == "face_blaze" then
		local blaze = createSpecialPart(
			"FaceBlaze",
			Vector3.new(headW * 0.30, headH * 0.72, headLen * 0.14),
			accent,
			Enum.Material.SmoothPlastic,
			Enum.MeshType.Sphere,
			folder
		)
		weldParts(
			head,
			blaze,
			CFrame.new(0, -headH * 0.04, -headLen * 0.45) * CFrame.Angles(math.rad(14), 0, 0)
		)
		local snip = createSpecialPart(
			"FaceSnip",
			Vector3.new(headW * 0.26, headH * 0.22, headLen * 0.18),
			accent,
			Enum.Material.SmoothPlastic,
			Enum.MeshType.Sphere,
			folder
		)
		weldParts(head, snip, CFrame.new(0, -headH * 0.30, -headLen * 0.66))
	elseif marking.Id == "pinto_patches" then
		local patches = {
			{
				torso,
				Vector3.new(bodyW * 0.48, bodyH * 0.62, bodyLen * 0.30),
				CFrame.new(bodyW * 0.30, bodyH * 0.08, -bodyLen * 0.04),
			},
			{
				torso,
				Vector3.new(bodyW * 0.44, bodyH * 0.52, bodyLen * 0.26),
				CFrame.new(-bodyW * 0.32, bodyH * 0.14, bodyLen * 0.14),
			},
			{
				chest,
				Vector3.new(bodyW * 0.45, bodyH * 0.45, bodyLen * 0.16),
				CFrame.new(-bodyW * 0.18, 0.05, -bodyLen * 0.14),
			},
			{
				rump,
				Vector3.new(bodyW * 0.50, bodyH * 0.48, bodyLen * 0.18),
				CFrame.new(bodyW * 0.16, 0.10, bodyLen * 0.12),
			},
			{
				neck,
				Vector3.new(bodyW * 0.36, neckLen * 0.42, bodyW * 0.46),
				CFrame.new(bodyW * 0.14, 0, -0.02),
			},
		}
		for i, info in patches do
			local p = createSpecialPart(
				"PintoPatch_" .. i,
				info[2] :: Vector3,
				accent,
				Enum.Material.SmoothPlastic,
				Enum.MeshType.Sphere,
				folder
			)
			weldParts(info[1] :: BasePart, p, info[3] :: CFrame)
		end
	elseif marking.Id == "appaloosa_spots" then
		local blanket = createSpecialPart(
			"AppaloosaBlanket",
			Vector3.new(bodyW * 1.03, bodyH * 0.72, bodyLen * 0.40),
			Color3.fromRGB(244, 240, 232),
			Enum.Material.SmoothPlastic,
			Enum.MeshType.Sphere,
			folder
		)
		weldParts(torso, blanket, CFrame.new(0, bodyH * 0.18, bodyLen * 0.24))

		local spotColor = if coat.Id == "snow_white" then accent else secondary
		local offsets = {
			{ -0.26, 0.30, 0.20, 0.22 },
			{ 0.24, 0.24, 0.28, 0.20 },
			{ -0.06, 0.36, 0.34, 0.18 },
			{ 0.38, 0.12, 0.16, 0.19 },
			{ -0.36, 0.16, 0.32, 0.17 },
			{ 0.10, 0.20, 0.42, 0.20 },
			{ -0.18, 0.10, 0.12, 0.15 },
			{ 0.32, 0.04, 0.34, 0.16 },
		}
		for i, o in offsets do
			local d = o[4] * bodyW
			local spot = createSpecialPart(
				"AppaloosaSpot_" .. i,
				Vector3.new(d, d * 0.85, d * 0.95),
				spotColor,
				Enum.Material.SmoothPlastic,
				Enum.MeshType.Sphere,
				folder
			)
			weldParts(torso, spot, CFrame.new(o[1] * bodyW, o[2] * bodyH, o[3] * bodyLen))
		end
	elseif marking.Id == "dapples" then
		local dappleColor = lerpColor(rgbToColor3(coat.Color), accent, 0.72)
		local offsets = {
			{ 0.47, 0.12, -0.14 },
			{ 0.48, -0.04, 0.08 },
			{ 0.45, 0.18, 0.24 },
			{ -0.47, 0.10, -0.10 },
			{ -0.48, -0.06, 0.12 },
			{ -0.45, 0.16, 0.26 },
			{ 0.32, 0.30, 0.02 },
			{ -0.30, 0.28, 0.06 },
			{ 0.36, 0.22, -0.26 },
			{ -0.36, 0.20, -0.24 },
		}
		for i, o in offsets do
			local d = bodyW * 0.18
			local dapple = createSpecialPart(
				"Dapple_" .. i,
				Vector3.new(d * 0.7, d, d * 1.15),
				dappleColor,
				Enum.Material.SmoothPlastic,
				Enum.MeshType.Sphere,
				folder
			)
			weldParts(torso, dapple, CFrame.new(o[1] * bodyW, o[2] * bodyH, o[3] * bodyLen))
		end
	elseif marking.Id == "starry_shimmer" then
		local starOffsets = {
			{ 0.47, 0.22, 0.16, 0.13 },
			{ 0.48, 0.06, 0.28, 0.10 },
			{ 0.46, 0.28, 0.34, 0.11 },
			{ 0.45, 0.16, -0.18, 0.09 },
			{ -0.47, 0.20, 0.20, 0.13 },
			{ -0.48, 0.04, 0.30, 0.10 },
			{ -0.46, 0.28, 0.36, 0.11 },
			{ -0.45, 0.14, -0.14, 0.09 },
			{ 0.18, 0.46, 0.26, 0.10 },
			{ -0.16, 0.46, 0.32, 0.10 },
		}
		for i, o in starOffsets do
			local sz = o[4] * bodyW
			local star = createSpecialPart(
				"StarMark_" .. i,
				Vector3.new(sz, sz, sz),
				accent,
				Enum.Material.Neon,
				Enum.MeshType.Sphere,
				folder
			)
			weldParts(torso, star, CFrame.new(o[1] * bodyW, o[2] * bodyH, o[3] * bodyLen))
		end
	end
end

local function buildTackAndAccessories(
	model: Model,
	torso: BasePart,
	neck: BasePart,
	head: BasePart,
	tailRoot: BasePart,
	bodyW: number,
	bodyH: number,
	bodyLen: number,
	neckLen: number,
	headLen: number,
	headW: number,
	headH: number,
	maneThick: number
)
	local tackFolder = Instance.new("Folder")
	tackFolder.Name = "Tack"
	tackFolder.Parent = model

	local defaultSaddle = rgbToColor3(HorseCatalog.TackColorsById.saddle_brown.Color)
	local defaultBlanket = rgbToColor3(HorseCatalog.TackColorsById.ebony.Color)
	local defaultBridle = rgbToColor3(HorseCatalog.TackColorsById.saddle_brown.Color)

	-- Saddle Blanket
	local blanket = createPart(
		"Blanket",
		Vector3.new(bodyW * 1.08, bodyH * 0.62, bodyLen * 0.34),
		defaultBlanket,
		Enum.Material.Fabric,
		Enum.PartType.Block,
		tackFolder
	)
	blanket:SetAttribute("TackSlot", "Blanket")
	weldParts(torso, blanket, CFrame.new(0, bodyH * 0.24, 0.04))

	local blanketTrim = createPart(
		"BlanketTrim",
		Vector3.new(bodyW * 1.10, 0.10, bodyLen * 0.355),
		Color3.fromRGB(246, 224, 152),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block,
		tackFolder
	)
	weldParts(torso, blanketTrim, CFrame.new(0, bodyH * -0.05, 0.04))

	-- Saddle
	local saddle = createPart(
		"Saddle",
		Vector3.new(bodyW * 0.96, 0.26, bodyLen * 0.26),
		defaultSaddle,
		Enum.Material.Leather,
		Enum.PartType.Block,
		tackFolder
	)
	saddle:SetAttribute("TackSlot", "Saddle")
	weldParts(torso, saddle, CFrame.new(0, bodyH * 0.56, 0.04))

	local saddleFlapL = createPart(
		"SaddleFlapL",
		Vector3.new(0.14, bodyH * 0.44, bodyLen * 0.20),
		defaultSaddle,
		Enum.Material.Leather,
		Enum.PartType.Block,
		tackFolder
	)
	saddleFlapL:SetAttribute("TackSlot", "Saddle")
	weldParts(torso, saddleFlapL, CFrame.new(-bodyW * 0.52, bodyH * 0.28, 0.02))

	local saddleFlapR = createPart(
		"SaddleFlapR",
		Vector3.new(0.14, bodyH * 0.44, bodyLen * 0.20),
		defaultSaddle,
		Enum.Material.Leather,
		Enum.PartType.Block,
		tackFolder
	)
	saddleFlapR:SetAttribute("TackSlot", "Saddle")
	weldParts(torso, saddleFlapR, CFrame.new(bodyW * 0.52, bodyH * 0.28, 0.02))

	local pommel = createSpecialPart(
		"SaddlePommel",
		Vector3.new(bodyW * 0.72, 0.30, 0.24),
		defaultSaddle,
		Enum.Material.Leather,
		Enum.MeshType.Sphere,
		tackFolder
	)
	pommel:SetAttribute("TackSlot", "Saddle")
	weldParts(torso, pommel, CFrame.new(0, bodyH * 0.64, -bodyLen * 0.11))

	local cantle = createSpecialPart(
		"SaddleCantle",
		Vector3.new(bodyW * 0.76, 0.32, 0.22),
		defaultSaddle,
		Enum.Material.Leather,
		Enum.MeshType.Sphere,
		tackFolder
	)
	cantle:SetAttribute("TackSlot", "Saddle")
	weldParts(torso, cantle, CFrame.new(0, bodyH * 0.66, bodyLen * 0.18))

	local girth = createPart(
		"SaddleGirth",
		Vector3.new(bodyW * 1.07, 0.14, 0.22),
		defaultSaddle,
		Enum.Material.Leather,
		Enum.PartType.Block,
		tackFolder
	)
	girth:SetAttribute("TackSlot", "Saddle")
	weldParts(torso, girth, CFrame.new(0, -bodyH * 0.47, -bodyLen * 0.06))

	for _, side in { -1, 1 } do
		local tag = if side < 0 then "L" else "R"
		local strap = createPart(
			"StirrupStrap" .. tag,
			Vector3.new(0.07, bodyH * 0.48, 0.09),
			defaultSaddle,
			Enum.Material.Leather,
			Enum.PartType.Block,
			tackFolder
		)
		strap:SetAttribute("TackSlot", "Saddle")
		weldParts(torso, strap, CFrame.new(side * bodyW * 0.56, bodyH * 0.05, -0.02))

		local iron = createPart(
			"StirrupIron" .. tag,
			Vector3.new(0.09, 0.22, 0.24),
			Color3.fromRGB(214, 218, 224),
			Enum.Material.Metal,
			Enum.PartType.Block,
			tackFolder
		)
		weldParts(torso, iron, CFrame.new(side * bodyW * 0.57, -bodyH * 0.19, -0.02))
	end

	-- Bridle
	local noseband = createPart(
		"BridleNoseband",
		Vector3.new(headW * 0.96, 0.10, headLen * 0.16),
		defaultBridle,
		Enum.Material.Leather,
		Enum.PartType.Block,
		tackFolder
	)
	noseband:SetAttribute("TackSlot", "Bridle")
	weldParts(head, noseband, CFrame.new(0, -headH * 0.20, -headLen * 0.42))

	local browband = createPart(
		"BridleBrowband",
		Vector3.new(headW * 1.06, 0.10, 0.10),
		defaultBridle,
		Enum.Material.Leather,
		Enum.PartType.Block,
		tackFolder
	)
	browband:SetAttribute("TackSlot", "Bridle")
	weldParts(head, browband, CFrame.new(0, headH * 0.30, -headLen * 0.24))

	for _, side in { -1, 1 } do
		local tag = if side < 0 then "L" else "R"
		local cheek = createPart(
			"BridleCheek" .. tag,
			Vector3.new(0.08, headH * 0.56, 0.09),
			defaultBridle,
			Enum.Material.Leather,
			Enum.PartType.Block,
			tackFolder
		)
		cheek:SetAttribute("TackSlot", "Bridle")
		weldParts(
			head,
			cheek,
			CFrame.new(side * headW * 0.50, 0.04, -headLen * 0.24)
				* CFrame.Angles(math.rad(-26), 0, 0)
		)

		local bitRing = createSpecialPart(
			"BridleBit" .. tag,
			Vector3.new(0.10, 0.20, 0.20),
			Color3.fromRGB(232, 212, 148),
			Enum.Material.Metal,
			Enum.MeshType.Sphere,
			tackFolder
		)
		weldParts(head, bitRing, CFrame.new(side * headW * 0.48, -headH * 0.26, -headLen * 0.46))

		local rein = createPart(
			"BridleRein" .. tag,
			Vector3.new(0.06, 0.06, neckLen * 1.15),
			defaultBridle,
			Enum.Material.Leather,
			Enum.PartType.Block,
			tackFolder
		)
		rein:SetAttribute("TackSlot", "Bridle")
		weldParts(
			neck,
			rein,
			CFrame.new(side * bodyW * 0.30, 0.14, -0.05) * CFrame.Angles(math.rad(-18), 0, 0)
		)
	end

	-- Accessories Folder (built once, visibility toggled in ApplyTack)
	local accRoot = Instance.new("Folder")
	accRoot.Name = "Accessories"
	accRoot.Parent = model

	local function registerAccPart(part: BasePart, baseTransparency: number?)
		part:SetAttribute("BaseTransparency", baseTransparency or 0)
		part.Transparency = 1
	end

	-- 1. mane_bows
	local bowsFolder = Instance.new("Folder")
	bowsFolder.Name = "Acc_mane_bows"
	bowsFolder.Parent = accRoot
	local bowColors = {
		Color3.fromRGB(252, 158, 196),
		Color3.fromRGB(255, 214, 164),
		Color3.fromRGB(184, 224, 255),
	}
	for i = 1, 3 do
		local c = bowColors[i]
		local yOff = neckLen * (0.28 - (i - 1) * 0.28)
		local zOff = bodyW * 0.26 * maneThick
		local bowCenter = createSpecialPart(
			"ManeBowCenter_" .. i,
			Vector3.new(0.20, 0.18, 0.18),
			c,
			Enum.Material.SmoothPlastic,
			Enum.MeshType.Sphere,
			bowsFolder
		)
		registerAccPart(bowCenter, 0)
		weldParts(neck, bowCenter, CFrame.new(0, yOff, zOff))

		for _, side in { -1, 1 } do
			local loop = createSpecialPart(
				"ManeBowLoop_" .. i .. "_" .. (if side < 0 then "L" else "R"),
				Vector3.new(0.26, 0.18, 0.12),
				c,
				Enum.Material.SmoothPlastic,
				Enum.MeshType.Sphere,
				bowsFolder
			)
			registerAccPart(loop, 0)
			weldParts(
				neck,
				loop,
				CFrame.new(side * 0.18, yOff, zOff) * CFrame.Angles(0, 0, math.rad(side * 16))
			)
		end
	end
	local tailBow = createSpecialPart(
		"TailBow",
		Vector3.new(0.46, 0.26, 0.22),
		Color3.fromRGB(252, 158, 196),
		Enum.Material.SmoothPlastic,
		Enum.MeshType.Sphere,
		bowsFolder
	)
	registerAccPart(tailBow, 0)
	weldParts(tailRoot, tailBow, CFrame.new(0, -0.10, 0.16))

	-- 2. flower_crown
	local crownFolder = Instance.new("Folder")
	crownFolder.Name = "Acc_flower_crown"
	crownFolder.Parent = accRoot
	local flowerPalette = {
		Color3.fromRGB(255, 224, 112),
		Color3.fromRGB(255, 168, 198),
		Color3.fromRGB(255, 250, 242),
		Color3.fromRGB(204, 178, 255),
		Color3.fromRGB(168, 232, 208),
	}
	local vine = createPart(
		"FlowerVine",
		Vector3.new(headW * 1.12, 0.12, headW * 0.65),
		Color3.fromRGB(108, 178, 98),
		Enum.Material.Grass,
		Enum.PartType.Block,
		crownFolder
	)
	registerAccPart(vine, 0)
	weldParts(head, vine, CFrame.new(0, headH * 0.48, -headLen * 0.08))
	for i = 1, 5 do
		local t = (i - 3) / 2
		local bloom = createSpecialPart(
			"Flower_" .. i,
			Vector3.new(0.28, 0.28, 0.22),
			flowerPalette[i],
			Enum.Material.SmoothPlastic,
			Enum.MeshType.Sphere,
			crownFolder
		)
		registerAccPart(bloom, 0)
		weldParts(
			head,
			bloom,
			CFrame.new(t * headW * 0.46, headH * 0.56 + (1 - math.abs(t)) * 0.08, -headLen * 0.26)
		)
		local center = createSpecialPart(
			"FlowerCenter_" .. i,
			Vector3.new(0.11, 0.11, 0.12),
			Color3.fromRGB(255, 206, 72),
			Enum.Material.SmoothPlastic,
			Enum.MeshType.Sphere,
			crownFolder
		)
		registerAccPart(center, 0)
		weldParts(
			head,
			center,
			CFrame.new(t * headW * 0.46, headH * 0.57 + (1 - math.abs(t)) * 0.08, -headLen * 0.34)
		)
	end

	-- 3. starlight_ribbon
	local ribbonFolder = Instance.new("Folder")
	ribbonFolder.Name = "Acc_starlight_ribbon"
	ribbonFolder.Parent = accRoot
	local neckCollar = createPart(
		"StarlightCollar",
		Vector3.new(bodyW * 0.58, 0.20, bodyW * 0.62),
		Color3.fromRGB(184, 152, 255),
		Enum.Material.Neon,
		Enum.PartType.Block,
		ribbonFolder
	)
	registerAccPart(neckCollar, 0.12)
	weldParts(neck, neckCollar, CFrame.new(0, -neckLen * 0.26, 0))

	local pendant = createSpecialPart(
		"StarlightPendant",
		Vector3.new(0.28, 0.28, 0.16),
		Color3.fromRGB(255, 240, 162),
		Enum.Material.Neon,
		Enum.MeshType.Sphere,
		ribbonFolder
	)
	registerAccPart(pendant, 0)
	weldParts(neck, pendant, CFrame.new(0, -neckLen * 0.30, -bodyW * 0.34))

	local ribbonTail = createPart(
		"StarlightTailRibbon",
		Vector3.new(0.16, 1.05, 0.08),
		Color3.fromRGB(184, 152, 255),
		Enum.Material.Neon,
		Enum.PartType.Block,
		ribbonFolder
	)
	registerAccPart(ribbonTail, 0.18)
	weldParts(tailRoot, ribbonTail, CFrame.new(0, -0.58, 0.18) * CFrame.Angles(math.rad(16), 0, 0))

	local ribbonEmitter = Instance.new("ParticleEmitter")
	ribbonEmitter.Name = "RibbonSparkle"
	ribbonEmitter.Enabled = false
	ribbonEmitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	ribbonEmitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(204, 178, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 244, 176)),
	})
	ribbonEmitter.LightEmission = 0.9
	ribbonEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.5, 0.26),
		NumberSequenceKeypoint.new(1, 0),
	})
	ribbonEmitter.Lifetime = NumberRange.new(0.7, 1.2)
	ribbonEmitter.Speed = NumberRange.new(0.3, 1.0)
	ribbonEmitter.SpreadAngle = Vector2.new(180, 180)
	ribbonEmitter.Rate = 6
	ribbonEmitter.Parent = neckCollar

	-- 4. saddlebags
	local bagFolder = Instance.new("Folder")
	bagFolder.Name = "Acc_saddlebags"
	bagFolder.Parent = accRoot
	local bagLeather = Color3.fromRGB(146, 98, 58)
	local bagBrass = Color3.fromRGB(232, 198, 108)
	for _, side in { -1, 1 } do
		local tag = if side < 0 then "L" else "R"
		local bag = createPart(
			"Saddlebag_" .. tag,
			Vector3.new(0.36, 0.72, 0.92),
			bagLeather,
			Enum.Material.Leather,
			Enum.PartType.Block,
			bagFolder
		)
		registerAccPart(bag, 0)
		weldParts(
			torso,
			bag,
			CFrame.new(side * (bodyW * 0.56 + 0.14), bodyH * 0.14, bodyLen * 0.22)
		)

		local flap = createPart(
			"SaddlebagFlap_" .. tag,
			Vector3.new(0.40, 0.24, 0.94),
			lerpColor(bagLeather, Color3.fromRGB(98, 62, 34), 0.35),
			Enum.Material.Leather,
			Enum.PartType.Block,
			bagFolder
		)
		registerAccPart(flap, 0)
		weldParts(
			torso,
			flap,
			CFrame.new(side * (bodyW * 0.56 + 0.15), bodyH * 0.38, bodyLen * 0.22)
		)

		local buckle = createPart(
			"SaddlebagBuckle_" .. tag,
			Vector3.new(0.08, 0.16, 0.16),
			bagBrass,
			Enum.Material.Metal,
			Enum.PartType.Block,
			bagFolder
		)
		registerAccPart(buckle, 0)
		weldParts(
			torso,
			buckle,
			CFrame.new(side * (bodyW * 0.56 + 0.34), bodyH * 0.24, bodyLen * 0.22)
		)
	end
end

local function buildMudSpots(
	model: Model,
	torso: BasePart,
	lowerLegs: { [string]: BasePart },
	bodyW: number,
	bodyH: number,
	bodyLen: number,
	legThick: number
)
	local mudFolder = Instance.new("Folder")
	mudFolder.Name = "MudSpots"
	mudFolder.Parent = model

	local mudColor = Color3.fromRGB(108, 78, 52)
	local bodyOffsets = {
		{ 0.48, -0.26, -0.14, 0.24 },
		{ 0.49, -0.18, 0.18, 0.28 },
		{ -0.48, -0.24, -0.06, 0.26 },
		{ -0.49, -0.30, 0.24, 0.22 },
		{ 0.14, -0.42, 0.08, 0.32 },
	}
	for i, o in bodyOffsets do
		local sz = o[4] * bodyW
		local spot = createSpecialPart(
			"MudBody_" .. i,
			Vector3.new(sz * 0.55, sz * 0.85, sz * 1.15),
			mudColor,
			Enum.Material.Mud,
			Enum.MeshType.Sphere,
			mudFolder
		)
		spot.Transparency = 1
		weldParts(torso, spot, CFrame.new(o[1] * bodyW, o[2] * bodyH, o[3] * bodyLen))
	end

	for prefix, lowerLeg in lowerLegs do
		local legMud = createSpecialPart(
			"MudLeg_" .. prefix,
			Vector3.new(legThick * 0.96, legThick * 0.95, legThick * 0.96),
			mudColor,
			Enum.Material.Mud,
			Enum.MeshType.Sphere,
			mudFolder
		)
		legMud.Transparency = 1
		weldParts(lowerLeg, legMud, CFrame.new(0, -0.22, 0))
	end
end

local function buildWing(
	model: Model,
	torso: BasePart,
	side: number,
	coatColor: Color3,
	accentColor: Color3,
	isMagical: boolean,
	bodyW: number,
	bodyH: number
)
	local prefix = if side < 0 then "LeftWing" else "RightWing"
	local wingMat = if isMagical then Enum.Material.SmoothPlastic else Enum.Material.SmoothPlastic
	local tipColor = lerpColor(coatColor, Color3.fromRGB(255, 252, 248), 0.72)

	-- Root wing arm part attached via Motor6D (pivot near shoulder)
	local wingRoot = createPart(
		prefix,
		Vector3.new(1.15, 0.30, 0.68),
		coatColor,
		wingMat,
		Enum.PartType.Block,
		model
	)
	local rootMesh = Instance.new("SpecialMesh")
	rootMesh.MeshType = Enum.MeshType.Sphere
	rootMesh.Parent = wingRoot

	local jointOffset = CFrame.new(side * bodyW * 0.44, bodyH * 0.38, -0.18)
	local pivotInWing = CFrame.new(-side * 0.48, 0, 0)
	createMotor(prefix .. "Joint", torso, wingRoot, jointOffset, pivotInWing)

	-- Layered sculpted feathers radiating back and outward
	local featherSpecs = {
		{
			x = 0.62,
			y = 0.08,
			z = 0.22,
			len = 1.65,
			w = 0.38,
			yaw = 18,
			pitch = 6,
			roll = 8,
			c = tipColor,
		},
		{
			x = 0.95,
			y = 0.14,
			z = 0.34,
			len = 2.05,
			w = 0.40,
			yaw = 26,
			pitch = 8,
			roll = 12,
			c = accentColor,
		},
		{
			x = 1.24,
			y = 0.18,
			z = 0.46,
			len = 2.30,
			w = 0.36,
			yaw = 34,
			pitch = 10,
			roll = 15,
			c = tipColor,
		},
		{
			x = 1.48,
			y = 0.20,
			z = 0.56,
			len = 2.15,
			w = 0.32,
			yaw = 42,
			pitch = 12,
			roll = 18,
			c = accentColor,
		},
		{
			x = 0.42,
			y = 0.02,
			z = 0.34,
			len = 1.30,
			w = 0.36,
			yaw = 10,
			pitch = 4,
			roll = 4,
			c = coatColor,
		},
		{
			x = 0.72,
			y = 0.12,
			z = 0.08,
			len = 1.40,
			w = 0.34,
			yaw = 22,
			pitch = 4,
			roll = 10,
			c = coatColor,
		},
	}
	for i, f in featherSpecs do
		local feather = createSpecialPart(
			prefix .. "_Feather_" .. i,
			Vector3.new(f.w, 0.16, f.len),
			f.c,
			wingMat,
			Enum.MeshType.Sphere,
			model
		)
		weldParts(
			wingRoot,
			feather,
			CFrame.new(side * f.x, f.y, f.z)
				* CFrame.Angles(math.rad(f.pitch), math.rad(side * f.yaw), math.rad(side * f.roll))
		)
	end
end

local function buildProceduralModel(
	breed: BreedInfo,
	coat: CoatInfo,
	marking: MarkingInfo,
	mane: ManeInfo,
	spawnCFrame: CFrame,
	modelName: string,
	includeGameplayRig: boolean
): (Model, BasePart, BasePart, BasePart, number, number)
	local s = breed.Scale
	local bodyLen = 4.15 * s.BodyLength
	local bodyH = 1.90 * s.BodyHeight
	local bodyW = 1.80 * s.BodyWidth
	local legLen = 2.60 * s.LegLength
	local legThick = 0.50 * s.LegThickness
	local neckLen = 1.75 * s.NeckLength
	local headScale = s.HeadScale
	local maneThick = s.ManeThickness

	local hoofH = math.max(0.28, legLen * 0.13)
	local lowerH = legLen * 0.42
	local upperH = legLen * 0.48

	-- Bottom-up vertical layout guarantees hooves rest exactly at ground Y = 0
	local kneeY = hoofH + lowerH * 0.88
	local hipY = kneeY + upperH * 0.86
	local torsoCenterY = hipY + bodyH * 0.28
	local hrpHeight = torsoCenterY + bodyH * 0.54
	local hrpHalfH = hrpHeight * 0.5

	local model = Instance.new("Model")
	model.Name = modelName

	-- Invisible physics root sitting cleanly on ground CFrame (bottom at spawnCFrame.Y)
	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = Vector3.new(bodyW * 1.12, hrpHeight, bodyLen * 1.04)
	hrp.Transparency = 1
	hrp.Anchored = true
	hrp.CanCollide = includeGameplayRig
	hrp.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.02, 0, 1, 1)
	hrp.TopSurface = Enum.SurfaceType.Smooth
	hrp.BottomSurface = Enum.SurfaceType.Smooth
	hrp.CFrame = spawnCFrame * CFrame.new(0, hrpHalfH, 0)
	hrp.Parent = model
	model.PrimaryPart = hrp

	local coatColor = rgbToColor3(coat.Color)
	local secondaryCoat = rgbToColor3(coat.SecondaryColor)
	local hoofColor = Color3.fromRGB(52, 42, 38)
	local featherColor = lerpColor(coatColor, Color3.fromRGB(248, 244, 236), 0.7)
	local eyeColor = Color3.fromRGB(26, 20, 28)
	local muzzleColor = lerpColor(coatColor, Color3.fromRGB(238, 204, 190), 0.36)
	if coat.Id == "black" or coat.Id == "midnight_starlight" then
		muzzleColor = lerpColor(coatColor, Color3.fromRGB(118, 102, 128), 0.45)
	end

	-- Main Torso (forward is -Z!)
	local torso = createSpecialPart(
		"Torso",
		Vector3.new(bodyW, bodyH, bodyLen * 0.88),
		coatColor,
		Enum.Material.SmoothPlastic,
		Enum.MeshType.Sphere,
		model
	)
	local torsoLocalY = torsoCenterY - hrpHalfH
	createMotor("RootJoint", hrp, torso, CFrame.new(0, torsoLocalY, 0), CFrame.new())

	-- Sculpted rounded Chest (-Z) and Rump (+Z) for adorable curved silhouette
	local chest = createSpecialPart(
		"Chest",
		Vector3.new(bodyW * 0.94, bodyH * 0.92, bodyLen * 0.36),
		coatColor,
		Enum.Material.SmoothPlastic,
		Enum.MeshType.Sphere,
		model
	)
	weldParts(torso, chest, CFrame.new(0, bodyH * 0.04, -bodyLen * 0.28))

	local rump = createSpecialPart(
		"Rump",
		Vector3.new(bodyW * 0.98, bodyH * 0.95, bodyLen * 0.38),
		coatColor,
		Enum.Material.SmoothPlastic,
		Enum.MeshType.Sphere,
		model
	)
	weldParts(torso, rump, CFrame.new(0, bodyH * 0.06, bodyLen * 0.28))

	-- Neck (pivots upward and forward toward -Z)
	local neckW = bodyW * 0.48
	local neckD = bodyW * 0.56
	local neck = createSpecialPart(
		"Neck",
		Vector3.new(neckW, neckLen, neckD),
		coatColor,
		Enum.Material.SmoothPlastic,
		Enum.MeshType.Sphere,
		model
	)
	local neckBaseC0 = CFrame.new(0, bodyH * 0.28, -bodyLen * 0.33)
		* CFrame.Angles(math.rad(-32), 0, 0)
	local neckBaseC1 = CFrame.new(0, -neckLen * 0.40, 0)
	createMotor("NeckJoint", torso, neck, neckBaseC0, neckBaseC1)

	-- Mane crest segments along the back (+Z side) of the neck
	local maneCount = 5
	for i = 1, maneCount do
		local t = (i - 1) / (maneCount - 1)
		local segColor, segMat = getManeSegmentColor(mane, i, maneCount)
		local seg = createSpecialPart(
			"Mane_" .. i,
			Vector3.new(neckW * 0.46 * maneThick, neckLen * 0.30, neckD * 0.56 * maneThick),
			segColor,
			segMat,
			Enum.MeshType.Sphere,
			model
		)
		local yOff = neckLen * (0.38 - t * 0.72)
		local zOff = neckD * 0.36 + (t * 0.06)
		weldParts(neck, seg, CFrame.new(0, yOff, zOff) * CFrame.Angles(math.rad(16), 0, 0))
	end

	-- Head (faces -Z!)
	local headW = 1.05 * headScale
	local headH = 1.00 * headScale
	local headLen = 1.72 * headScale
	local head = createSpecialPart(
		"Head",
		Vector3.new(headW, headH, headLen * 0.80),
		coatColor,
		Enum.Material.SmoothPlastic,
		Enum.MeshType.Sphere,
		model
	)
	-- Undo part of neck tilt so head sits gracefully angled slightly forward-down
	local headC0 = CFrame.new(0, neckLen * 0.44, -neckD * 0.08) * CFrame.Angles(math.rad(16), 0, 0)
	local headC1 = CFrame.new(0, 0, headLen * 0.16)
	createMotor("HeadJoint", neck, head, headC0, headC1)

	-- Muzzle (snout extending forward along -Z)
	local muzzle = createSpecialPart(
		"Muzzle",
		Vector3.new(headW * 0.68, headH * 0.62, headLen * 0.52),
		muzzleColor,
		Enum.Material.SmoothPlastic,
		Enum.MeshType.Sphere,
		model
	)
	weldParts(
		head,
		muzzle,
		CFrame.new(0, -headH * 0.18, -headLen * 0.48) * CFrame.Angles(math.rad(-8), 0, 0)
	)

	-- Halter chin attachment for lead rope Beam
	local leadAtt = Instance.new("Attachment")
	leadAtt.Name = "LeadAttachment"
	leadAtt.Position = Vector3.new(0, -headH * 0.30, -headLen * 0.08)
	leadAtt.Axis = Vector3.new(0, -1, 0)
	leadAtt.Parent = muzzle

	-- Cute tiny nostrils
	for _, side in { -1, 1 } do
		local nostril = createSpecialPart(
			if side < 0 then "LeftNostril" else "RightNostril",
			Vector3.new(0.08 * headScale, 0.11 * headScale, 0.08 * headScale),
			Color3.fromRGB(48, 34, 38),
			Enum.Material.SmoothPlastic,
			Enum.MeshType.Sphere,
			model
		)
		weldParts(muzzle, nostril, CFrame.new(side * headW * 0.16, headH * 0.04, -headLen * 0.23))
	end

	-- Expressive glossy eyes with specular shine dot
	for _, side in { -1, 1 } do
		local name = if side < 0 then "LeftEye" else "RightEye"
		local eye = createSpecialPart(
			name,
			Vector3.new(0.20 * headScale, 0.26 * headScale, 0.22 * headScale),
			eyeColor,
			Enum.Material.Glass,
			Enum.MeshType.Sphere,
			model
		)
		weldParts(head, eye, CFrame.new(side * headW * 0.39, headH * 0.14, -headLen * 0.18))

		local shine = createSpecialPart(
			name .. "Shine",
			Vector3.new(0.07 * headScale, 0.08 * headScale, 0.07 * headScale),
			Color3.fromRGB(255, 255, 255),
			Enum.Material.Neon,
			Enum.MeshType.Sphere,
			model
		)
		weldParts(
			eye,
			shine,
			CFrame.new(side * 0.04 * headScale, 0.05 * headScale, -0.07 * headScale)
		)
	end

	-- Forelock tuft on brow
	local forelockColor, forelockMat = getManeSegmentColor(mane, 1, maneCount)
	local forelock = createSpecialPart(
		"Forelock",
		Vector3.new(headW * 0.42 * maneThick, headH * 0.38, headLen * 0.26),
		forelockColor,
		forelockMat,
		Enum.MeshType.Sphere,
		model
	)
	weldParts(
		head,
		forelock,
		CFrame.new(0, headH * 0.34, -headLen * 0.30) * CFrame.Angles(math.rad(-22), 0, 0)
	)

	-- Articulated Ears
	for _, side in { -1, 1 } do
		local earName = if side < 0 then "LeftEar" else "RightEar"
		local ear = createSpecialPart(
			earName,
			Vector3.new(0.24 * headScale, 0.62 * headScale, 0.22 * headScale),
			coatColor,
			Enum.Material.SmoothPlastic,
			Enum.MeshType.Sphere,
			model
		)
		createMotor(
			earName .. "Joint",
			head,
			ear,
			CFrame.new(side * headW * 0.30, headH * 0.42, headLen * 0.08)
				* CFrame.Angles(math.rad(-10), 0, math.rad(side * -16)),
			CFrame.new(0, -0.26 * headScale, 0)
		)

		local innerEar = createSpecialPart(
			earName .. "Inner",
			Vector3.new(0.12 * headScale, 0.38 * headScale, 0.12 * headScale),
			Color3.fromRGB(240, 184, 194),
			Enum.Material.SmoothPlastic,
			Enum.MeshType.Sphere,
			model
		)
		weldParts(ear, innerEar, CFrame.new(0, 0, -0.06 * headScale))
	end

	-- Magical spiral horn (Unicorn / Starlight Alicorn)
	if breed.HasHorn then
		local hornColor = if breed.Id == "starlight_alicorn"
			then Color3.fromRGB(255, 240, 174)
			else Color3.fromRGB(255, 232, 196)
		local hornBase = createSpecialPart(
			"Horn",
			Vector3.new(0.26 * headScale, 0.36 * headScale, 0.26 * headScale),
			hornColor,
			Enum.Material.Neon,
			Enum.MeshType.Sphere,
			model
		)
		weldParts(
			head,
			hornBase,
			CFrame.new(0, headH * 0.46, -headLen * 0.24) * CFrame.Angles(math.rad(-32), 0, 0)
		)

		for i = 1, 5 do
			local frac = i / 5
			local rad = (0.24 - frac * 0.18) * headScale
			local segColor = lerpColor(hornColor, Color3.fromRGB(255, 255, 240), frac * 0.5)
			local seg = createSpecialPart(
				"HornSeg_" .. i,
				Vector3.new(rad, 0.26 * headScale, rad),
				segColor,
				Enum.Material.Neon,
				Enum.MeshType.Sphere,
				model
			)
			weldParts(hornBase, seg, CFrame.new(0, i * 0.19 * headScale, 0))
		end

		local hornGlow = Instance.new("PointLight")
		hornGlow.Name = "HornGlow"
		hornGlow.Color = if breed.Id == "starlight_alicorn"
			then Color3.fromRGB(214, 190, 255)
			else Color3.fromRGB(255, 224, 244)
		hornGlow.Brightness = 0.85
		hornGlow.Range = 7.5
		hornGlow.Shadows = false
		hornGlow.Parent = hornBase
	end

	-- Royal golden crown for Seraphina's exclusive Shetland pony
	if breed.Id == "seraphinas_pony" then
		local crownBand = createPart(
			"SeraphinaCrownBand",
			Vector3.new(headW * 0.52, 0.12 * headScale, headW * 0.52),
			Color3.fromRGB(252, 208, 86),
			Enum.Material.Metal,
			Enum.PartType.Block,
			model
		)
		weldParts(
			head,
			crownBand,
			CFrame.new(0, headH * 0.44, -headLen * 0.04) * CFrame.Angles(math.rad(-10), 0, 0)
		)

		local peakOffsets = {
			{ x = -headW * 0.18, y = 0.13 * headScale, z = -headW * 0.16, h = 0.22 },
			{ x = 0, y = 0.17 * headScale, z = -headW * 0.20, h = 0.30 },
			{ x = headW * 0.18, y = 0.13 * headScale, z = -headW * 0.16, h = 0.22 },
		}
		for i, offset in peakOffsets do
			local peak = createSpecialPart(
				"SeraphinaCrownPeak_" .. tostring(i),
				Vector3.new(0.14 * headScale, offset.h * headScale, 0.12 * headScale),
				Color3.fromRGB(255, 220, 108),
				Enum.Material.Metal,
				Enum.MeshType.Wedge,
				model
			)
			weldParts(crownBand, peak, CFrame.new(offset.x, offset.y, offset.z))
		end

		local crownGem = createSpecialPart(
			"SeraphinaCrownGem",
			Vector3.new(0.12 * headScale, 0.14 * headScale, 0.10 * headScale),
			Color3.fromRGB(255, 148, 202),
			Enum.Material.Neon,
			Enum.MeshType.Sphere,
			model
		)
		weldParts(crownBand, crownGem, CFrame.new(0, 0.06 * headScale, -headW * 0.27))

		local gemLight = Instance.new("PointLight")
		gemLight.Name = "CrownGemGlow"
		gemLight.Color = Color3.fromRGB(255, 186, 224)
		gemLight.Brightness = 0.6
		gemLight.Range = 6
		gemLight.Shadows = false
		gemLight.Parent = crownGem
	end

	-- Articulated Tail (+Z rear)
	local tailRootColor, tailRootMat = getManeSegmentColor(mane, 1, 4)
	local tailRoot = createSpecialPart(
		"TailRoot",
		Vector3.new(0.46 * maneThick, 0.96, 0.46 * maneThick),
		tailRootColor,
		tailRootMat,
		Enum.MeshType.Sphere,
		model
	)
	createMotor(
		"TailJoint",
		torso,
		tailRoot,
		CFrame.new(0, bodyH * 0.22, bodyLen * 0.44) * CFrame.Angles(math.rad(-26), 0, 0),
		CFrame.new(0, 0.36, 0)
	)

	local tailMidColor, tailMidMat = getManeSegmentColor(mane, 2, 4)
	local tailMid = createSpecialPart(
		"TailMid",
		Vector3.new(0.56 * maneThick, 1.15, 0.50 * maneThick),
		tailMidColor,
		tailMidMat,
		Enum.MeshType.Sphere,
		model
	)
	weldParts(tailRoot, tailMid, CFrame.new(0, -0.78, 0.10) * CFrame.Angles(math.rad(-8), 0, 0))

	local tailTipColor, tailTipMat = getManeSegmentColor(mane, 3, 4)
	local tailTip = createSpecialPart(
		"TailTip",
		Vector3.new(0.44 * maneThick, 1.05, 0.42 * maneThick),
		tailTipColor,
		tailTipMat,
		Enum.MeshType.Sphere,
		model
	)
	weldParts(tailRoot, tailTip, CFrame.new(0, -1.52, 0.16) * CFrame.Angles(math.rad(-4), 0, 0))

	-- Extra lush side tail strands for multi-tone magical manes
	if mane.Category == "Magical" then
		for i, side in { -1, 1 } do
			local strandColor, strandMat = getManeSegmentColor(mane, i + 2, 5)
			local strand = createSpecialPart(
				"TailStrand_" .. (if side < 0 then "L" else "R"),
				Vector3.new(0.28 * maneThick, 1.48, 0.26 * maneThick),
				strandColor,
				strandMat,
				Enum.MeshType.Sphere,
				model
			)
			weldParts(
				tailRoot,
				strand,
				CFrame.new(side * 0.18 * maneThick, -0.96, 0.08)
					* CFrame.Angles(math.rad(-6), 0, math.rad(side * 9))
			)
		end
	end

	-- 4 Articulated Legs (FL, FR, BL, BR)
	local legX = bodyW * 0.34
	local frontZ = -bodyLen * 0.28
	local backZ = bodyLen * 0.27
	local hipOffsetY = hipY - torsoCenterY
	local lowerLegs: { [string]: BasePart } = {}

	local legSpecs = {
		{ Prefix = "FL", x = -legX, z = frontZ },
		{ Prefix = "FR", x = legX, z = frontZ },
		{ Prefix = "BL", x = -legX, z = backZ },
		{ Prefix = "BR", x = legX, z = backZ },
	}

	for _, spec in legSpecs do
		local isBack = spec.Prefix == "BL" or spec.Prefix == "BR"
		local upperW = if isBack then legThick * 1.16 else legThick * 1.02
		local upper = createSpecialPart(
			spec.Prefix .. "_UpperLeg",
			Vector3.new(upperW, upperH, upperW * 1.08),
			coatColor,
			Enum.Material.SmoothPlastic,
			Enum.MeshType.Sphere,
			model
		)
		createMotor(
			spec.Prefix .. "_Hip",
			torso,
			upper,
			CFrame.new(spec.x, hipOffsetY, spec.z),
			CFrame.new(0, upperH * 0.42, 0)
		)

		local lower = createSpecialPart(
			spec.Prefix .. "_LowerLeg",
			Vector3.new(legThick * 0.86, lowerH, legThick * 0.88),
			lerpColor(coatColor, secondaryCoat, 0.25),
			Enum.Material.SmoothPlastic,
			Enum.MeshType.Sphere,
			model
		)
		createMotor(
			spec.Prefix .. "_Knee",
			upper,
			lower,
			CFrame.new(0, -upperH * 0.44, 0),
			CFrame.new(0, lowerH * 0.44, 0)
		)
		lowerLegs[spec.Prefix] = lower

		local hoof = createPart(
			spec.Prefix .. "_Hoof",
			Vector3.new(legThick * 0.96, hoofH, legThick * 1.04),
			hoofColor,
			Enum.Material.Slate,
			Enum.PartType.Block,
			model
		)
		local hoofMesh = Instance.new("SpecialMesh")
		hoofMesh.MeshType = Enum.MeshType.Cylinder
		hoofMesh.Parent = hoof
		local hs = hoof.Size
		hoof.Size = Vector3.new(hs.Y, hs.X, hs.Z)
		-- Place hoof bottom at exact Y = 0 in rest pose
		local lowerRestCenterY = kneeY - lowerH * 0.44
		local hoofLocalOffsetY = (hoofH * 0.5) - lowerRestCenterY
		weldParts(
			lower,
			hoof,
			CFrame.new(0, hoofLocalOffsetY, -0.02) * CFrame.Angles(0, 0, math.rad(90))
		)

		if s.FeatheredHooves then
			local feather = createSpecialPart(
				spec.Prefix .. "_Feather",
				Vector3.new(legThick * 1.18, hoofH * 1.65, legThick * 1.24),
				featherColor,
				Enum.Material.SmoothPlastic,
				Enum.MeshType.Sphere,
				model
			)
			weldParts(lower, feather, CFrame.new(0, hoofLocalOffsetY + hoofH * 0.72, 0.06))
		end
	end

	-- Articulated Wings (Pegasus / Starlight Alicorn)
	if breed.HasWings then
		local wingBaseColor = if breed.Id == "starlight_alicorn"
			then lerpColor(coatColor, Color3.fromRGB(164, 146, 232), 0.45)
			else lerpColor(coatColor, Color3.fromRGB(252, 250, 255), 0.55)
		local wingAccent = if breed.Id == "starlight_alicorn"
			then Color3.fromRGB(232, 214, 255)
			else Color3.fromRGB(240, 248, 255)
		buildWing(
			model,
			torso,
			-1,
			wingBaseColor,
			wingAccent,
			breed.Category == "Magical",
			bodyW,
			bodyH
		)
		buildWing(
			model,
			torso,
			1,
			wingBaseColor,
			wingAccent,
			breed.Category == "Magical",
			bodyW,
			bodyH
		)
	end

	-- Markings
	buildMarkings(
		model,
		marking,
		coat,
		torso,
		chest,
		rump,
		neck,
		head,
		lowerLegs,
		bodyW,
		bodyH,
		bodyLen,
		neckLen,
		headLen,
		headW,
		headH,
		legThick,
		lowerH
	)

	if includeGameplayRig then
		buildTackAndAccessories(
			model,
			torso,
			neck,
			head,
			tailRoot,
			bodyW,
			bodyH,
			bodyLen,
			neckLen,
			headLen,
			headW,
			headH,
			maneThick
		)
		buildMudSpots(model, torso, lowerLegs, bodyW, bodyH, bodyLen, legThick)
		ensurePhysicsRig(model, hrp, bodyH * 0.62, torso)
		ensureEmitters(hrp, breed, marking.Id == "starry_shimmer", hrpHalfH, bodyLen)
	elseif breed.SparkleAura or marking.Id == "starry_shimmer" then
		ensureEmitters(hrp, breed, marking.Id == "starry_shimmer", hrpHalfH, bodyLen)
	end

	return model, hrp, torso, head, hrpHalfH, headScale
end

function HorseBuilder.ApplyTack(model: Model, tackData: TackData?)
	if not model or not tackData then
		return
	end

	local saddleEntry = HorseCatalog.TackColorsById[tackData.SaddleColorId]
		or HorseCatalog.TackColorsById[Config.DEFAULT_TACK.SaddleColorId]
	local blanketEntry = HorseCatalog.TackColorsById[tackData.BlanketColorId]
		or HorseCatalog.TackColorsById[Config.DEFAULT_TACK.BlanketColorId]
	local bridleEntry = HorseCatalog.TackColorsById[tackData.BridleColorId]
		or HorseCatalog.TackColorsById[Config.DEFAULT_TACK.BridleColorId]

	local saddleColor = rgbToColor3(saddleEntry.Color)
	local blanketColor = rgbToColor3(blanketEntry.Color)
	local bridleColor = rgbToColor3(bridleEntry.Color)

	local tackFolder = model:FindFirstChild("Tack")
	if tackFolder then
		for _, child in tackFolder:GetDescendants() do
			if child:IsA("BasePart") then
				local slot = child:GetAttribute("TackSlot")
				if slot == "Saddle" then
					child.Color = saddleColor
				elseif slot == "Blanket" then
					child.Color = blanketColor
				elseif slot == "Bridle" then
					child.Color = bridleColor
				end
			end
		end
	end

	local activeAcc = tackData.AccessoryId or "none"
	local accRoot = model:FindFirstChild("Accessories")
	if accRoot then
		for _, folder in accRoot:GetChildren() do
			local expectedName = "Acc_" .. activeAcc
			local isVisible = folder.Name == expectedName
			for _, desc in folder:GetDescendants() do
				if desc:IsA("BasePart") then
					local baseT = desc:GetAttribute("BaseTransparency")
					local targetT = if typeof(baseT) == "number" then baseT else 0
					desc.Transparency = if isVisible then targetT else 1
				elseif desc:IsA("ParticleEmitter") then
					desc.Enabled = isVisible
				end
			end
		end
	end
end

function HorseBuilder.ApplyCareVisuals(model: Model, stats: HorseStats?)
	if not model or not stats then
		return
	end

	local isDirty = stats.Cleanliness < 45
	local mudFolder = model:FindFirstChild("MudSpots")
	if mudFolder then
		for _, desc in mudFolder:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.Transparency = if isDirty then 0.1 else 1
			end
		end
	end

	local sparkleEmitter = model:FindFirstChild("SparkleEmitter", true)
	if sparkleEmitter and sparkleEmitter:IsA("ParticleEmitter") then
		local isMagical = model:GetAttribute("IsMagical") == true
		local isStarry = model:GetAttribute("MarkingId") == "starry_shimmer"
		local isClean = stats.Cleanliness >= 85
		sparkleEmitter.Enabled = isClean or isMagical or isStarry
		sparkleEmitter.Rate = if isClean and isMagical then 8 elseif isClean then 5 else 3
	end
end

function HorseBuilder.UpdateOverhead(model: Model, horseData: HorseData)
	local gui = model:FindFirstChild("NameTag")
	if not (gui and gui:IsA("BillboardGui")) then
		return
	end

	local card = gui:FindFirstChild("Card")
	if not card then
		return
	end

	local nameLabel = card:FindFirstChild("HorseName")
	if nameLabel and nameLabel:IsA("TextLabel") then
		nameLabel.Text = horseData.Name
	end

	local statusLabel = card:FindFirstChild("StatusText")
	if statusLabel and statusLabel:IsA("TextLabel") then
		local mood = CareLogic.GetMood(horseData.Stats)
		local style = MOOD_STYLE[mood] or MOOD_STYLE.Content
		local bondLevel = horseData.Stats.BondLevel
		statusLabel.Text = string.format("Bond Lv %d • %s %s", bondLevel, style.Icon, mood)
		statusLabel.TextColor3 = style.Color
	end
end

function HorseBuilder.SyncAttributes(model: Model, horseData: HorseData)
	local breed = getBreed(horseData.BreedId)
	local stats = horseData.Stats

	model:SetAttribute("HorseId", horseData.Id)
	model:SetAttribute("HorseName", horseData.Name)
	model:SetAttribute("BreedId", horseData.BreedId)
	model:SetAttribute("CoatId", horseData.CoatId)
	model:SetAttribute("MarkingId", horseData.MarkingId)
	model:SetAttribute("ManeId", horseData.ManeId)
	model:SetAttribute("Location", horseData.Location)
	model:SetAttribute("StallIndex", horseData.StallIndex)
	model:SetAttribute("Hunger", stats.Hunger)
	model:SetAttribute("Cleanliness", stats.Cleanliness)
	model:SetAttribute("Thirst", stats.Thirst)
	model:SetAttribute("Happiness", stats.Happiness)
	model:SetAttribute("BondLevel", stats.BondLevel)
	model:SetAttribute("BondXP", stats.BondXP)
	model:SetAttribute("HoofBuffUntil", stats.HoofBuffUntil)
	model:SetAttribute("CanGlide", breed.CanGlide)
	model:SetAttribute("IsMagical", breed.Category == "Magical")
	model:SetAttribute("HasHorn", breed.HasHorn)
	model:SetAttribute("HasWings", breed.HasWings)
	model:SetAttribute("OwnerOnly", breed.OwnerOnly == true)
	-- Store base breed top speed; RidingController applies care and hoof modifiers once.
	model:SetAttribute("MaxSpeed", breed.Stats.TopSpeed)
	model:SetAttribute("StaminaMax", breed.Stats.Stamina)
	model:SetAttribute("JumpPower", breed.Stats.JumpPower)
end

function HorseBuilder.BuildHorse(
	horseData: HorseData,
	ownerUserId: number,
	spawnCFrame: CFrame
): Model
	local breed = getBreed(horseData.BreedId)
	local coat = getCoat(horseData.CoatId)
	local marking = getMarking(horseData.MarkingId)
	local mane = getMane(horseData.ManeId)

	local horsesFolder = getHorsesFolder()
	local modelName = "Horse_" .. horseData.Id

	-- Optional Studio mesh override hook
	local customFolder = ReplicatedStorage:FindFirstChild("CustomHorses")
	local customTemplate = if customFolder
		then customFolder:FindFirstChild(breed.CustomModelName)
		else nil

	local model: Model
	local hrp: BasePart
	local torso: BasePart
	local head: BasePart
	local overheadOffsetY: number

	if customTemplate and customTemplate:IsA("Model") then
		model = customTemplate:Clone()
		model.Name = modelName

		local existingRoot = model:FindFirstChild("HumanoidRootPart")
		if existingRoot and existingRoot:IsA("BasePart") then
			hrp = existingRoot
		elseif model.PrimaryPart then
			hrp = model.PrimaryPart
		else
			local anyPart = model:FindFirstChildWhichIsA("BasePart", true)
			if anyPart then
				hrp = anyPart
			else
				local fallback = Instance.new("Part")
				fallback.Name = "HumanoidRootPart"
				fallback.Size = Vector3.new(2, 4, 4.4)
				fallback.Transparency = 1
				fallback.Anchored = true
				fallback.CanCollide = true
				fallback.Parent = model
				hrp = fallback
			end
		end
		model.PrimaryPart = hrp
		hrp.Anchored = true

		local bodyH = 1.90 * breed.Scale.BodyHeight
		local bodyLen = 4.15 * breed.Scale.BodyLength
		torso = (model:FindFirstChild("Torso") :: BasePart?) or hrp
		head = (model:FindFirstChild("Head") :: BasePart?) or torso
		ensurePhysicsRig(model, hrp, bodyH * 0.62, torso)
		ensureEmitters(hrp, breed, marking.Id == "starry_shimmer", hrp.Size.Y * 0.5, bodyLen)
		model:PivotTo(spawnCFrame * CFrame.new(0, hrp.Size.Y * 0.5, 0))
		overheadOffsetY = 2.6 * breed.Scale.HeadScale + 0.8
	else
		local builtModel, builtHrp, builtTorso, builtHead, _, headScale =
			buildProceduralModel(breed, coat, marking, mane, spawnCFrame, modelName, true)
		model = builtModel
		hrp = builtHrp
		torso = builtTorso
		head = builtHead
		overheadOffsetY = 2.0 * headScale
			+ (if breed.HasHorn then 1.3 elseif breed.Id == "seraphinas_pony" then 1.15 else 0.75)
	end

	-- Initial attributes before syncing dynamic stats
	model:SetAttribute("OwnerUserId", ownerUserId)
	model:SetAttribute("RiderUserId", 0)
	model:SetAttribute("LeaderUserId", 0)
	model:SetAttribute("AnimState", "Idle")

	HorseBuilder.SyncAttributes(model, horseData)
	HorseBuilder.ApplyTack(model, horseData.Tack)
	HorseBuilder.ApplyCareVisuals(model, horseData.Stats)

	createOverheadGui(model, head, overheadOffsetY)
	HorseBuilder.UpdateOverhead(model, horseData)

	model.Parent = horsesFolder
	return model
end

function HorseBuilder.BuildPreviewHorse(
	breedId: string,
	coatId: string,
	markingId: string,
	maneId: string,
	spawnCFrame: CFrame,
	parent: Instance?
): Model
	local breed = getBreed(breedId)
	local coat = getCoat(coatId)
	local marking = getMarking(markingId)
	local mane = getMane(maneId)

	local model, _, _, _, _, _ =
		buildProceduralModel(breed, coat, marking, mane, spawnCFrame, "Preview_" .. breed.Id, false)
	model:SetAttribute("BreedId", breed.Id)
	model:SetAttribute("CoatId", coat.Id)
	model:SetAttribute("MarkingId", marking.Id)
	model:SetAttribute("ManeId", mane.Id)
	model:SetAttribute("IsMagical", breed.Category == "Magical")
	model:SetAttribute("HasHorn", breed.HasHorn)
	model:SetAttribute("HasWings", breed.HasWings)
	model:SetAttribute("OwnerOnly", breed.OwnerOnly == true)
	model:SetAttribute("AnimState", "Idle")

	if parent then
		model.Parent = parent
	end
	return model
end

return HorseBuilder
