--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CareLogic = require(Shared:WaitForChild("CareLogic"))
local Config = require(Shared:WaitForChild("Config"))
local HorseCatalog = require(Shared:WaitForChild("HorseCatalog"))
local HorseMeshLibrary = require(Shared:WaitForChild("HorseMeshLibrary"))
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

local function createWedgePart(
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material?,
	parent: Instance
): WedgePart
	local part = Instance.new("WedgePart")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CastShadow = true
	part.Anchored = false
	part.CanCollide = false
	part.Massless = true
	part.Parent = parent
	return part
end

local function createSculpted(
	meshName: string,
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material?,
	parent: Instance,
	fallbackShape: Enum.PartType?
): (BasePart, boolean)
	local meshPart = HorseMeshLibrary.CreatePart(meshName, name, size, color, material, parent)
	if meshPart then
		return meshPart, true
	end
	return createPart(name, size, color, material, fallbackShape or Enum.PartType.Block, parent),
		false
end

local function createAnchorPart(name: string, size: Vector3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Transparency = 1
	part.CastShadow = false
	part.Anchored = false
	part.CanCollide = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function createCylY(
	name: string,
	lengthY: number,
	diameter: number,
	color: Color3,
	material: Enum.Material?,
	parent: Instance
): Part
	-- Roblox PartType.Cylinder runs along local X; callers rotate CFrame.Angles(0, 0, pi/2)
	return createPart(
		name,
		Vector3.new(lengthY, diameter, diameter),
		color,
		material,
		Enum.PartType.Cylinder,
		parent
	)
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
	lowerLen: number,
	isMeshMode: boolean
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
		for prefix, lowerLeg in lowerLegs do
			if isMeshMode then
				local sock = HorseMeshLibrary.CreatePart(
					"LowerLeg",
					prefix .. "_Sock",
					Vector3.new(
						lowerLeg.Size.X * 1.06,
						lowerLeg.Size.Y * 0.62,
						lowerLeg.Size.Z * 1.06
					),
					accent,
					Enum.Material.SmoothPlastic,
					folder
				)
				if sock then
					weldParts(lowerLeg, sock, CFrame.new(0, -lowerLeg.Size.Y * 0.19, 0))
				end
			else
				local sockHeight = lowerLen * 0.62
				local sock = createCylY(
					prefix .. "_Sock",
					sockHeight,
					legThick * 0.68,
					accent,
					Enum.Material.SmoothPlastic,
					folder
				)
				weldParts(
					lowerLeg,
					sock,
					CFrame.new(0, -lowerLen * 0.20, 0) * CFrame.Angles(0, 0, math.pi * 0.5)
				)
			end
		end
	elseif marking.Id == "face_blaze" then
		local blaze = createPart(
			"FaceBlaze",
			Vector3.new(headW * 0.26, headH * 0.40, 0.06),
			accent,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Block,
			folder
		)
		weldParts(
			head,
			blaze,
			CFrame.new(0, headH * 0.06, -headLen * (if isMeshMode then 0.25 else 0.23))
				* CFrame.Angles(math.rad(-14), 0, 0)
		)

		local bridgeBlaze = createPart(
			"FaceBridgeBlaze",
			Vector3.new(headW * 0.20, 0.06, headLen * 0.44),
			accent,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Block,
			folder
		)
		weldParts(
			head,
			bridgeBlaze,
			CFrame.new(0, headH * 0.13, -headLen * 0.36) * CFrame.Angles(math.rad(-14), 0, 0)
		)

		local snip = createPart(
			"FaceSnip",
			Vector3.new(0.05, headW * 0.20, headW * 0.20),
			accent,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder,
			folder
		)
		weldParts(
			head,
			snip,
			CFrame.new(0, -headH * 0.12, -headLen * (if isMeshMode then 0.66 else 0.70))
				* CFrame.Angles(0, math.pi * 0.5, 0)
		)
	elseif marking.Id == "pinto_patches" then
		local patchSpecs = {
			{
				parent = torso,
				dia = bodyH * 0.56,
				cf = CFrame.new(bodyW * 0.47, bodyH * 0.06, -bodyLen * 0.05),
			},
			{
				parent = torso,
				dia = bodyH * 0.48,
				cf = CFrame.new(-bodyW * 0.47, bodyH * 0.10, bodyLen * 0.10),
			},
			{
				parent = chest,
				dia = bodyH * 0.40,
				cf = CFrame.new(-bodyW * 0.42, bodyH * 0.00, 0),
			},
			{
				parent = rump,
				dia = bodyH * 0.46,
				cf = CFrame.new(bodyW * 0.44, bodyH * 0.06, 0.02),
			},
			{
				parent = neck,
				dia = bodyW * 0.34,
				cf = CFrame.new(bodyW * 0.21, neckLen * 0.05, -0.02),
			},
		}
		for i, info in patchSpecs do
			local p = createPart(
				"PintoPatch_" .. i,
				Vector3.new(0.05, info.dia, info.dia),
				accent,
				Enum.Material.SmoothPlastic,
				Enum.PartType.Cylinder,
				folder
			)
			weldParts(info.parent, p, info.cf)
		end
	elseif marking.Id == "appaloosa_spots" then
		local blanket: BasePart? = nil
		if isMeshMode then
			blanket = HorseMeshLibrary.CreatePart(
				"SaddlePad",
				"AppaloosaBlanket",
				Vector3.new(bodyW * 0.96, bodyH * 0.54, bodyLen * 0.34),
				Color3.fromRGB(244, 240, 232),
				Enum.Material.SmoothPlastic,
				folder
			)
		end
		if not blanket then
			blanket = createPart(
				"AppaloosaBlanket",
				Vector3.new(bodyW * 0.94, bodyH * 0.54, bodyLen * 0.30),
				Color3.fromRGB(244, 240, 232),
				Enum.Material.SmoothPlastic,
				Enum.PartType.Block,
				folder
			)
		end
		weldParts(rump, blanket :: BasePart, CFrame.new(0, bodyH * 0.16, 0.02))

		local spotColor = if coat.Id == "snow_white" then accent else secondary
		local offsets = {
			{ 0.46, 0.16, -0.08, 0.15 },
			{ 0.46, 0.00, 0.06, 0.13 },
			{ 0.45, 0.24, 0.10, 0.12 },
			{ -0.46, 0.14, -0.05, 0.14 },
			{ -0.46, 0.02, 0.08, 0.12 },
			{ -0.45, 0.26, 0.02, 0.12 },
			{ 0.18, 0.41, 0.02, 0.12 },
			{ -0.18, 0.41, -0.04, 0.13 },
		}
		for i, o in offsets do
			local sz = o[4] * bodyW
			local isTop = math.abs(o[1]) < 0.35
			local spot = createPart(
				"AppaloosaSpot_" .. i,
				Vector3.new(0.05, sz, sz),
				spotColor,
				Enum.Material.SmoothPlastic,
				Enum.PartType.Cylinder,
				folder
			)
			weldParts(
				rump,
				spot,
				CFrame.new(o[1] * bodyW, o[2] * bodyH, o[3] * bodyLen)
					* (if isTop then CFrame.Angles(0, 0, math.pi * 0.5) else CFrame.new())
			)
		end
	elseif marking.Id == "dapples" then
		local dappleColor = lerpColor(rgbToColor3(coat.Color), accent, 0.68)
		local offsets = {
			{ 0.48, 0.12, -0.14 },
			{ 0.485, -0.03, 0.04 },
			{ 0.48, 0.15, 0.18 },
			{ -0.48, 0.10, -0.10 },
			{ -0.485, -0.05, 0.08 },
			{ -0.48, 0.16, 0.20 },
			{ 0.47, -0.16, -0.04 },
			{ -0.47, -0.14, -0.02 },
		}
		for i, o in offsets do
			local d = bodyW * 0.16
			local dapple = createPart(
				"Dapple_" .. i,
				Vector3.new(0.04, d, d),
				dappleColor,
				Enum.Material.SmoothPlastic,
				Enum.PartType.Cylinder,
				folder
			)
			weldParts(torso, dapple, CFrame.new(o[1] * bodyW, o[2] * bodyH, o[3] * bodyLen))
		end
	elseif marking.Id == "starry_shimmer" then
		local starOffsets = {
			{ 0.48, 0.20, 0.16, 0.11 },
			{ 0.485, 0.02, 0.24, 0.09 },
			{ 0.48, 0.26, 0.30, 0.10 },
			{ 0.48, 0.10, -0.16, 0.08 },
			{ -0.48, 0.18, 0.20, 0.11 },
			{ -0.485, 0.00, 0.26, 0.09 },
			{ -0.48, 0.24, 0.32, 0.10 },
			{ -0.48, 0.10, -0.12, 0.08 },
		}
		for i, o in starOffsets do
			local sz = o[4] * bodyW
			local star = createPart(
				"StarMark_" .. i,
				Vector3.new(0.04, sz, sz),
				accent,
				Enum.Material.Neon,
				Enum.PartType.Cylinder,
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
	maneThick: number,
	isMeshMode: boolean
)
	local tackFolder = Instance.new("Folder")
	tackFolder.Name = "Tack"
	tackFolder.Parent = model

	local defaultSaddle = rgbToColor3(HorseCatalog.TackColorsById.saddle_brown.Color)
	local defaultBlanket = rgbToColor3(HorseCatalog.TackColorsById.ebony.Color)
	local defaultBridle = rgbToColor3(HorseCatalog.TackColorsById.saddle_brown.Color)

	-- Saddle Blanket (contoured SaddlePad mesh hugs rounded barrel seamlessly)
	local blanket, usedPadMesh = createSculpted(
		"SaddlePad",
		"Blanket",
		Vector3.new(bodyW * 1.07, bodyH * 0.62, bodyLen * 0.34),
		defaultBlanket,
		Enum.Material.Fabric,
		tackFolder,
		Enum.PartType.Block
	)
	blanket:SetAttribute("TackSlot", "Blanket")
	weldParts(torso, blanket, CFrame.new(0, bodyH * (if usedPadMesh then 0.25 else 0.20), 0.02))

	if usedPadMesh then
		local blanketTrim = HorseMeshLibrary.CreatePart(
			"SaddlePad",
			"BlanketTrim",
			Vector3.new(bodyW * 1.09, bodyH * 0.635, bodyLen * 0.355),
			Color3.fromRGB(246, 224, 152),
			Enum.Material.SmoothPlastic,
			tackFolder
		)
		if blanketTrim then
			weldParts(torso, blanketTrim, CFrame.new(0, bodyH * 0.23, 0.02))
		end
	else
		local blanketTrim = createPart(
			"BlanketTrim",
			Vector3.new(bodyW * 1.04, 0.08, bodyLen * 0.375),
			Color3.fromRGB(246, 224, 152),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Block,
			tackFolder
		)
		weldParts(torso, blanketTrim, CFrame.new(0, bodyH * -0.06, 0.02))
	end

	-- English Saddle (contoured SaddleTree mesh with arched pommel, dipped seat & cantle)
	local saddle, usedSaddleMesh = createSculpted(
		"SaddleTree",
		"Saddle",
		Vector3.new(bodyW * 0.96, bodyH * 0.44, bodyLen * 0.28),
		defaultSaddle,
		Enum.Material.Leather,
		tackFolder,
		Enum.PartType.Block
	)
	saddle:SetAttribute("TackSlot", "Saddle")
	if usedSaddleMesh then
		weldParts(torso, saddle, CFrame.new(0, bodyH * 0.40, 0.02))
	else
		saddle.Size = Vector3.new(bodyW * 0.90, 0.20, bodyLen * 0.26)
		weldParts(torso, saddle, CFrame.new(0, bodyH * 0.49, 0.02))

		local pommel = createWedgePart(
			"SaddlePommel",
			Vector3.new(bodyW * 0.68, 0.24, 0.24),
			defaultSaddle,
			Enum.Material.Leather,
			tackFolder
		)
		pommel:SetAttribute("TackSlot", "Saddle")
		weldParts(
			torso,
			pommel,
			CFrame.new(0, bodyH * 0.56, -bodyLen * 0.09) * CFrame.Angles(0, math.pi, 0)
		)

		local cantle = createWedgePart(
			"SaddleCantle",
			Vector3.new(bodyW * 0.72, 0.26, 0.24),
			defaultSaddle,
			Enum.Material.Leather,
			tackFolder
		)
		cantle:SetAttribute("TackSlot", "Saddle")
		weldParts(torso, cantle, CFrame.new(0, bodyH * 0.58, bodyLen * 0.13))
	end

	for _, side in { -1, 1 } do
		local tag = if side < 0 then "L" else "R"
		local flap = createPart(
			"SaddleFlap" .. tag,
			Vector3.new(0.09, bodyH * 0.42, bodyLen * 0.19),
			defaultSaddle,
			Enum.Material.Leather,
			Enum.PartType.Block,
			tackFolder
		)
		flap:SetAttribute("TackSlot", "Saddle")
		weldParts(
			torso,
			flap,
			CFrame.new(side * bodyW * 0.51, bodyH * 0.19, 0.02)
				* CFrame.Angles(0, 0, math.rad(side * 10))
		)

		local strap = createPart(
			"StirrupStrap" .. tag,
			Vector3.new(0.05, bodyH * 0.46, 0.07),
			defaultSaddle,
			Enum.Material.Leather,
			Enum.PartType.Block,
			tackFolder
		)
		strap:SetAttribute("TackSlot", "Saddle")
		weldParts(
			torso,
			strap,
			CFrame.new(side * bodyW * 0.54, bodyH * 0.02, -0.02)
				* CFrame.Angles(0, 0, math.rad(side * 6))
		)

		local iron = createPart(
			"StirrupIron" .. tag,
			Vector3.new(0.07, 0.19, 0.21),
			Color3.fromRGB(214, 218, 224),
			Enum.Material.Metal,
			Enum.PartType.Block,
			tackFolder
		)
		weldParts(torso, iron, CFrame.new(side * bodyW * 0.56, -bodyH * 0.21, -0.02))
	end

	local girth = createPart(
		"SaddleGirth",
		Vector3.new(bodyW * 1.00, 0.11, 0.19),
		defaultSaddle,
		Enum.Material.Leather,
		Enum.PartType.Block,
		tackFolder
	)
	girth:SetAttribute("TackSlot", "Saddle")
	weldParts(torso, girth, CFrame.new(0, -bodyH * 0.41, -bodyLen * 0.06))

	-- Bridle (snugly fitted to sculpted Head & Muzzle)
	local noseband = createPart(
		"BridleNoseband",
		Vector3.new(headW * 0.64, 0.07, headLen * 0.08),
		defaultBridle,
		Enum.Material.Leather,
		Enum.PartType.Block,
		tackFolder
	)
	noseband:SetAttribute("TackSlot", "Bridle")
	weldParts(
		head,
		noseband,
		CFrame.new(0, -headH * 0.13, -headLen * (if isMeshMode then 0.44 else 0.46))
	)

	local browband = createPart(
		"BridleBrowband",
		Vector3.new(headW * 0.90, 0.07, 0.07),
		defaultBridle,
		Enum.Material.Leather,
		Enum.PartType.Block,
		tackFolder
	)
	browband:SetAttribute("TackSlot", "Bridle")
	weldParts(
		head,
		browband,
		CFrame.new(0, headH * 0.24, -headLen * (if isMeshMode then 0.18 else 0.21))
	)

	for _, side in { -1, 1 } do
		local tag = if side < 0 then "L" else "R"
		local cheek = createPart(
			"BridleCheek" .. tag,
			Vector3.new(0.055, headH * 0.07, headLen * 0.44),
			defaultBridle,
			Enum.Material.Leather,
			Enum.PartType.Block,
			tackFolder
		)
		cheek:SetAttribute("TackSlot", "Bridle")
		weldParts(
			head,
			cheek,
			CFrame.new(side * headW * 0.36, -headH * 0.02, -headLen * 0.32)
				* CFrame.Angles(math.rad(-24), 0, 0)
		)

		local bitRing = createPart(
			"BridleBit" .. tag,
			Vector3.new(0.06, 0.16, 0.16),
			Color3.fromRGB(232, 212, 148),
			Enum.Material.Metal,
			Enum.PartType.Cylinder,
			tackFolder
		)
		weldParts(head, bitRing, CFrame.new(side * headW * 0.29, -headH * 0.17, -headLen * 0.56))

		local rein = createPart(
			"BridleRein" .. tag,
			Vector3.new(0.045, 0.045, neckLen * 1.12),
			defaultBridle,
			Enum.Material.Leather,
			Enum.PartType.Block,
			tackFolder
		)
		rein:SetAttribute("TackSlot", "Bridle")
		weldParts(
			neck,
			rein,
			CFrame.new(side * bodyW * 0.26, neckLen * 0.20, -0.02)
				* CFrame.Angles(math.rad(-22), 0, 0)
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
		local yOff = neckLen * (0.40 - (i - 1) * 0.28)
		local zOff = bodyW * 0.30 * maneThick
		local bowCenter = createPart(
			"ManeBowCenter_" .. i,
			Vector3.new(0.14, 0.14, 0.14),
			c,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball,
			bowsFolder
		)
		registerAccPart(bowCenter, 0)
		weldParts(neck, bowCenter, CFrame.new(0.08, yOff, zOff))

		for _, side in { -1, 1 } do
			local loop = createWedgePart(
				"ManeBowLoop_" .. i .. "_" .. (if side < 0 then "L" else "R"),
				Vector3.new(0.10, 0.18, 0.24),
				c,
				Enum.Material.SmoothPlastic,
				bowsFolder
			)
			registerAccPart(loop, 0)
			weldParts(
				neck,
				loop,
				CFrame.new(0.08 + side * 0.16, yOff, zOff)
					* CFrame.Angles(0, math.rad(side * 90), math.rad(side * 12))
			)
		end
	end
	local tailBow = createPart(
		"TailBow",
		Vector3.new(0.38, 0.18, 0.14),
		Color3.fromRGB(252, 158, 196),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block,
		bowsFolder
	)
	registerAccPart(tailBow, 0)
	weldParts(tailRoot, tailBow, CFrame.new(0, -0.06, 0.16))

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
		Vector3.new(headW * 0.94, 0.09, headLen * 0.20),
		Color3.fromRGB(108, 178, 98),
		Enum.Material.Grass,
		Enum.PartType.Block,
		crownFolder
	)
	registerAccPart(vine, 0)
	weldParts(head, vine, CFrame.new(0, headH * 0.39, -headLen * 0.08))
	for i = 1, 5 do
		local t = (i - 3) / 2
		local bloom = createPart(
			"Flower_" .. i,
			Vector3.new(0.08, 0.22, 0.22),
			flowerPalette[i],
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder,
			crownFolder
		)
		registerAccPart(bloom, 0)
		weldParts(
			head,
			bloom,
			CFrame.new(t * headW * 0.36, headH * 0.44 + (1 - math.abs(t)) * 0.07, -headLen * 0.19)
				* CFrame.Angles(0, math.pi * 0.5, 0)
		)
		local center = createPart(
			"FlowerCenter_" .. i,
			Vector3.new(0.09, 0.09, 0.09),
			Color3.fromRGB(255, 206, 72),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball,
			crownFolder
		)
		registerAccPart(center, 0)
		weldParts(
			head,
			center,
			CFrame.new(t * headW * 0.36, headH * 0.44 + (1 - math.abs(t)) * 0.07, -headLen * 0.22)
		)
	end

	-- 3. starlight_ribbon
	local ribbonFolder = Instance.new("Folder")
	ribbonFolder.Name = "Acc_starlight_ribbon"
	ribbonFolder.Parent = accRoot
	local neckCollar = createCylY(
		"StarlightCollar",
		0.16,
		bodyW * 0.62,
		Color3.fromRGB(184, 152, 255),
		Enum.Material.Neon,
		ribbonFolder
	)
	registerAccPart(neckCollar, 0.12)
	weldParts(
		neck,
		neckCollar,
		CFrame.new(0, -neckLen * 0.16, 0) * CFrame.Angles(0, 0, math.pi * 0.5)
	)

	local pendant = createPart(
		"StarlightPendant",
		Vector3.new(0.22, 0.22, 0.12),
		Color3.fromRGB(255, 240, 162),
		Enum.Material.Neon,
		Enum.PartType.Block,
		ribbonFolder
	)
	registerAccPart(pendant, 0)
	weldParts(
		neck,
		pendant,
		CFrame.new(0, -neckLen * 0.20, -bodyW * 0.34) * CFrame.Angles(0, 0, math.rad(45))
	)

	local ribbonTail = createPart(
		"StarlightTailRibbon",
		Vector3.new(0.14, 1.05, 0.06),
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
			Vector3.new(0.32, 0.64, 0.84),
			bagLeather,
			Enum.Material.Leather,
			Enum.PartType.Block,
			bagFolder
		)
		registerAccPart(bag, 0)
		weldParts(
			torso,
			bag,
			CFrame.new(side * (bodyW * 0.50 + 0.14), bodyH * 0.12, bodyLen * 0.22)
		)

		local flap = createPart(
			"SaddlebagFlap_" .. tag,
			Vector3.new(0.36, 0.22, 0.86),
			lerpColor(bagLeather, Color3.fromRGB(98, 62, 34), 0.35),
			Enum.Material.Leather,
			Enum.PartType.Block,
			bagFolder
		)
		registerAccPart(flap, 0)
		weldParts(
			torso,
			flap,
			CFrame.new(side * (bodyW * 0.50 + 0.15), bodyH * 0.34, bodyLen * 0.22)
		)

		local buckle = createPart(
			"SaddlebagBuckle_" .. tag,
			Vector3.new(0.07, 0.14, 0.14),
			bagBrass,
			Enum.Material.Metal,
			Enum.PartType.Block,
			bagFolder
		)
		registerAccPart(buckle, 0)
		weldParts(
			torso,
			buckle,
			CFrame.new(side * (bodyW * 0.50 + 0.31), bodyH * 0.22, bodyLen * 0.22)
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
	legThick: number,
	isMeshMode: boolean
)
	local mudFolder = Instance.new("Folder")
	mudFolder.Name = "MudSpots"
	mudFolder.Parent = model

	local mudColor = Color3.fromRGB(108, 78, 52)
	local bodyOffsets = {
		{ 0.47, -0.22, -0.14, 0.24 },
		{ 0.47, -0.14, 0.16, 0.28 },
		{ -0.47, -0.20, -0.06, 0.26 },
		{ -0.47, -0.26, 0.20, 0.22 },
	}
	for i, o in bodyOffsets do
		local sz = o[4] * bodyW
		local spot = createPart(
			"MudBody_" .. i,
			Vector3.new(0.05, sz, sz),
			mudColor,
			Enum.Material.Mud,
			Enum.PartType.Cylinder,
			mudFolder
		)
		spot.Transparency = 1
		weldParts(torso, spot, CFrame.new(o[1] * bodyW, o[2] * bodyH, o[3] * bodyLen))
	end

	for prefix, lowerLeg in lowerLegs do
		if isMeshMode then
			local legMud = HorseMeshLibrary.CreatePart(
				"LowerLeg",
				"MudLeg_" .. prefix,
				Vector3.new(lowerLeg.Size.X * 1.08, lowerLeg.Size.Y * 0.34, lowerLeg.Size.Z * 1.08),
				mudColor,
				Enum.Material.Mud,
				mudFolder
			)
			if legMud then
				legMud.Transparency = 1
				weldParts(lowerLeg, legMud, CFrame.new(0, -lowerLeg.Size.Y * 0.32, 0))
			end
		else
			local legMud = createCylY(
				"MudLeg_" .. prefix,
				0.34,
				legThick * 0.72,
				mudColor,
				Enum.Material.Mud,
				mudFolder
			)
			legMud.Transparency = 1
			weldParts(
				lowerLeg,
				legMud,
				CFrame.new(0, -0.24, 0) * CFrame.Angles(0, 0, math.pi * 0.5)
			)
		end
	end
end

local function buildWing(
	model: Model,
	torso: BasePart,
	side: number,
	coatColor: Color3,
	accentColor: Color3,
	_isMagical: boolean,
	bodyW: number,
	bodyH: number
)
	local prefix = if side < 0 then "LeftWing" else "RightWing"
	local tipColor = lerpColor(coatColor, Color3.fromRGB(255, 252, 248), 0.72)

	-- Sculpted wing shoulder arm attached via Motor6D (pivot near withers/shoulder)
	local wingRoot = createSculpted(
		"WingFeather",
		prefix,
		Vector3.new(1.18, 0.24, 0.48),
		coatColor,
		Enum.Material.SmoothPlastic,
		model,
		Enum.PartType.Block
	)
	local jointOffset = CFrame.new(side * bodyW * 0.40, bodyH * 0.34, -0.22)
	local pivotInWing = CFrame.new(-side * 0.50, 0, 0)
	createMotor(prefix .. "Joint", torso, wingRoot, jointOffset, pivotInWing)

	-- Sculpted fanned WingFeather meshes (smooth cambered plumage)
	local featherSpecs = {
		{
			x = 0.44,
			y = 0.04,
			z = 0.26,
			len = 1.44,
			w = 0.34,
			yaw = 10,
			pitch = 6,
			roll = 5,
			c = coatColor,
		},
		{
			x = 0.68,
			y = 0.08,
			z = 0.36,
			len = 1.80,
			w = 0.36,
			yaw = 18,
			pitch = 8,
			roll = 8,
			c = tipColor,
		},
		{
			x = 0.94,
			y = 0.12,
			z = 0.46,
			len = 2.12,
			w = 0.36,
			yaw = 26,
			pitch = 10,
			roll = 11,
			c = accentColor,
		},
		{
			x = 1.20,
			y = 0.16,
			z = 0.54,
			len = 2.38,
			w = 0.34,
			yaw = 34,
			pitch = 11,
			roll = 14,
			c = tipColor,
		},
		{
			x = 1.44,
			y = 0.18,
			z = 0.60,
			len = 2.18,
			w = 0.30,
			yaw = 42,
			pitch = 12,
			roll = 17,
			c = accentColor,
		},
		{
			x = 1.64,
			y = 0.18,
			z = 0.64,
			len = 1.82,
			w = 0.26,
			yaw = 49,
			pitch = 12,
			roll = 20,
			c = tipColor,
		},
		{
			x = 0.72,
			y = 0.10,
			z = 0.08,
			len = 1.28,
			w = 0.32,
			yaw = 20,
			pitch = 4,
			roll = 8,
			c = coatColor,
		},
	}
	for i, f in featherSpecs do
		local feather, usedMesh = createSculpted(
			"WingFeather",
			prefix .. "_Feather_" .. i,
			Vector3.new(f.w, 0.14, f.len),
			f.c,
			Enum.Material.SmoothPlastic,
			model,
			Enum.PartType.Block
		)
		local extraRot = if usedMesh then CFrame.new() else CFrame.Angles(0, math.pi, 0)
		weldParts(
			wingRoot,
			feather,
			CFrame.new(side * f.x, f.y, f.z)
				* CFrame.Angles(math.rad(f.pitch), math.rad(side * f.yaw), math.rad(side * f.roll))
				* extraRot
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
	local bodyLen = 4.30 * s.BodyLength
	local bodyH = 1.62 * s.BodyHeight
	local bodyW = 1.56 * s.BodyWidth
	local legLen = 2.85 * s.LegLength
	local legThick = 0.40 * s.LegThickness
	local neckLen = 1.95 * s.NeckLength
	local headScale = s.HeadScale
	local maneThick = s.ManeThickness

	local hoofH = math.max(0.28, legLen * 0.11)
	local pasternH = legLen * 0.11
	local lowerH = legLen * 0.36
	local upperH = legLen * 0.44

	-- Bottom-up vertical layout guarantees hooves rest exactly at ground Y = 0
	local kneeY = hoofH + pasternH * 0.88 + lowerH * 0.90
	local hipY = kneeY + upperH * 0.86
	local torsoCenterY = hipY + bodyH * 0.24
	local hrpHeight = torsoCenterY + bodyH * 0.56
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
	local hoofColor = Color3.fromRGB(48, 39, 36)
	local featherColor = lerpColor(coatColor, Color3.fromRGB(248, 244, 236), 0.7)
	local eyeColor = Color3.fromRGB(24, 18, 22)
	local muzzleColor = lerpColor(coatColor, Color3.fromRGB(210, 178, 162), 0.30)
	if coat.Id == "black" or coat.Id == "midnight_starlight" then
		muzzleColor = lerpColor(coatColor, Color3.fromRGB(108, 96, 118), 0.42)
	end

	-- Main Barrel / Torso (forward is -Z!)
	local torso, isMeshMode = createSculpted(
		"Body",
		"Torso",
		Vector3.new(bodyW * 1.04, bodyH * 1.06, bodyLen * 1.02),
		coatColor,
		Enum.Material.SmoothPlastic,
		model,
		Enum.PartType.Block
	)
	local torsoLocalY = torsoCenterY - hrpHalfH
	createMotor("RootJoint", hrp, torso, CFrame.new(0, torsoLocalY, 0), CFrame.new())

	local chest: BasePart
	local rump: BasePart
	if isMeshMode then
		-- Seamless Body mesh already includes chest, withers, ribcage, tucked flank & croup.
		-- Keep lightweight invisible anchors for markings and contract checks.
		local withersAnchor = createAnchorPart(
			"Withers",
			Vector3.new(bodyW * 0.55, bodyH * 0.25, bodyLen * 0.26),
			model
		)
		weldParts(torso, withersAnchor, CFrame.new(0, bodyH * 0.44, -bodyLen * 0.17))

		chest = createAnchorPart(
			"Chest",
			Vector3.new(bodyW * 0.86, bodyH * 0.80, bodyLen * 0.24),
			model
		)
		weldParts(torso, chest, CFrame.new(0, 0, -bodyLen * 0.36))

		rump =
			createAnchorPart("Rump", Vector3.new(bodyW * 0.88, bodyH * 0.82, bodyLen * 0.26), model)
		weldParts(torso, rump, CFrame.new(0, bodyH * 0.04, bodyLen * 0.32))
	else
		-- Upgraded non-blocky fallback: rounded barrel with 4-edge bevels & cylindrical chest/rump
		torso.Size = Vector3.new(bodyW * 0.90, bodyH * 0.80, bodyLen * 0.56)

		for _, side in { -1, 1 } do
			local tag = if side < 0 then "L" else "R"
			local topBevel = createWedgePart(
				"RibBevel" .. tag,
				Vector3.new(bodyLen * 0.56, bodyH * 0.22, bodyW * 0.18),
				coatColor,
				Enum.Material.SmoothPlastic,
				model
			)
			weldParts(
				torso,
				topBevel,
				CFrame.new(side * bodyW * 0.38, bodyH * 0.40, 0)
					* CFrame.Angles(0, if side > 0 then -math.pi * 0.5 else math.pi * 0.5, 0)
			)

			local botBevel = createWedgePart(
				"BellyBevel" .. tag,
				Vector3.new(bodyLen * 0.54, bodyH * 0.18, bodyW * 0.16),
				lerpColor(coatColor, secondaryCoat, 0.10),
				Enum.Material.SmoothPlastic,
				model
			)
			weldParts(
				torso,
				botBevel,
				CFrame.new(side * bodyW * 0.36, -bodyH * 0.39, 0)
					* CFrame.Angles(0, if side > 0 then -math.pi * 0.5 else math.pi * 0.5, math.pi)
			)
		end

		local underbelly = createWedgePart(
			"Underbelly",
			Vector3.new(bodyW * 0.80, bodyH * 0.22, bodyLen * 0.54),
			lerpColor(coatColor, secondaryCoat, 0.12),
			Enum.Material.SmoothPlastic,
			model
		)
		weldParts(torso, underbelly, CFrame.new(0, -bodyH * 0.44, 0) * CFrame.Angles(math.pi, 0, 0))

		local withers = createWedgePart(
			"Withers",
			Vector3.new(bodyW * 0.58, bodyH * 0.30, bodyLen * 0.28),
			coatColor,
			Enum.Material.SmoothPlastic,
			model
		)
		weldParts(
			torso,
			withers,
			CFrame.new(0, bodyH * 0.50, -bodyLen * 0.20) * CFrame.Angles(0, math.pi, 0)
		)

		chest = createPart(
			"Chest",
			Vector3.new(bodyLen * 0.34, bodyH * 0.88, bodyW * 0.90),
			coatColor,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder,
			model
		)
		weldParts(
			torso,
			chest,
			CFrame.new(0, bodyH * 0.02, -bodyLen * 0.28) * CFrame.Angles(0, math.pi * 0.5, 0)
		)

		rump = createPart(
			"Rump",
			Vector3.new(bodyLen * 0.36, bodyH * 0.90, bodyW * 0.92),
			coatColor,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder,
			model
		)
		weldParts(
			torso,
			rump,
			CFrame.new(0, bodyH * 0.05, bodyLen * 0.28) * CFrame.Angles(0, math.pi * 0.5, 0)
		)
	end

	-- Arched Equine Neck
	local neckW = bodyW * 0.46
	local neckD = bodyW * 0.64
	local neck: BasePart
	if isMeshMode then
		local builtNeck = HorseMeshLibrary.CreatePart(
			"Neck",
			"Neck",
			Vector3.new(bodyW * 0.54, neckLen * 1.12, bodyW * 0.74),
			coatColor,
			Enum.Material.SmoothPlastic,
			model
		)
		neck = builtNeck :: BasePart
		createMotor(
			"NeckJoint",
			torso,
			neck,
			CFrame.new(0, bodyH * 0.24, -bodyLen * 0.33) * CFrame.Angles(math.rad(-34), 0, 0),
			CFrame.new(0, -neckLen * 0.30, 0)
		)
	else
		neck = createAnchorPart("Neck", Vector3.new(neckW, neckLen, neckD), model)
		createMotor(
			"NeckJoint",
			torso,
			neck,
			CFrame.new(0, bodyH * 0.26, -bodyLen * 0.34) * CFrame.Angles(math.rad(-36), 0, 0),
			CFrame.new(0, -neckLen * 0.28, 0)
		)

		local neckCyl = createCylY(
			"NeckVisual",
			neckLen * 1.05,
			neckD * 0.86,
			coatColor,
			Enum.Material.SmoothPlastic,
			model
		)
		weldParts(neck, neckCyl, CFrame.Angles(0, 0, math.pi * 0.5))

		local neckCrest = createWedgePart(
			"NeckCrest",
			Vector3.new(neckW * 0.72, neckLen * 0.76, neckD * 0.34),
			coatColor,
			Enum.Material.SmoothPlastic,
			model
		)
		weldParts(
			neck,
			neckCrest,
			CFrame.new(0, neckLen * 0.16, neckD * 0.30) * CFrame.Angles(math.rad(-8), math.pi, 0)
		)
	end

	-- Flowing layered Mane: overlapping sculpted ManeLock meshes (or WedgeParts in fallback)
	local maneCount = if isMeshMode then 7 else 6
	for i = 1, maneCount do
		local t = (i - 1) / (maneCount - 1)
		local segColor, segMat = getManeSegmentColor(mane, i, maneCount)
		local crestLock = createSculpted(
			"ManeLock",
			"ManeCrest_" .. i,
			Vector3.new(
				neckW * (0.42 - t * 0.06) * maneThick,
				neckLen * 0.42,
				neckD * (0.44 - t * 0.08) * maneThick
			),
			segColor,
			segMat,
			model,
			Enum.PartType.Block
		)
		local yOff = neckLen * (0.50 - t * 0.80)
		local zOff = neckD * (0.36 + t * 0.10)
		weldParts(neck, crestLock, CFrame.new(0, yOff, zOff) * CFrame.Angles(math.rad(16), 0, 0))
	end

	local drapeCount = if isMeshMode then 6 else 5
	for i = 1, drapeCount do
		local t = (i - 1) / (drapeCount - 1)
		local segColor, segMat = getManeSegmentColor(mane, i, drapeCount)
		local drape = createSculpted(
			"ManeLock",
			"ManeDrape_" .. i,
			Vector3.new(0.16 * maneThick, neckLen * 0.46, neckD * 0.38 * maneThick),
			segColor,
			segMat,
			model,
			Enum.PartType.Block
		)
		local yOff = neckLen * (0.46 - t * 0.72)
		local xOff = neckW * (0.40 - t * 0.05) + 0.05 * maneThick
		local zOff = neckD * (0.28 + t * 0.08)
		weldParts(
			neck,
			drape,
			CFrame.new(xOff, yOff, zOff) * CFrame.Angles(math.rad(20), math.rad(-10), math.rad(-16))
		)
	end

	-- Sculpted Equine Head, Nasal Bridge, Muzzle & Chin (faces -Z!)
	local headW = 0.84 * headScale
	local headH = 0.86 * headScale
	local headLen = 1.88 * headScale
	local head: BasePart
	local muzzle: BasePart

	if isMeshMode then
		local builtHead = HorseMeshLibrary.CreatePart(
			"Head",
			"Head",
			Vector3.new(headW * 0.96, headH * 0.94, headLen * 0.74),
			coatColor,
			Enum.Material.SmoothPlastic,
			model
		)
		head = builtHead :: BasePart
		createMotor(
			"HeadJoint",
			neck,
			head,
			CFrame.new(0, neckLen * 0.52, -neckD * 0.14) * CFrame.Angles(math.rad(-8), 0, 0),
			CFrame.new(0, headH * 0.10, headLen * 0.20)
		)

		local nasalAnchor = createAnchorPart(
			"NasalBridge",
			Vector3.new(headW * 0.56, headH * 0.36, headLen * 0.42),
			model
		)
		weldParts(head, nasalAnchor, CFrame.new(0, headH * 0.04, -headLen * 0.24))

		local builtMuzzle = HorseMeshLibrary.CreatePart(
			"Muzzle",
			"Muzzle",
			Vector3.new(headW * 0.54, headH * 0.48, headLen * 0.46),
			muzzleColor,
			Enum.Material.SmoothPlastic,
			model
		)
		muzzle = builtMuzzle :: BasePart
		weldParts(head, muzzle, CFrame.new(0, -headH * 0.14, -headLen * 0.50))
	else
		head = createPart(
			"Head",
			Vector3.new(headW * 0.88, headH * 0.76, headLen * 0.44),
			coatColor,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Block,
			model
		)
		createMotor(
			"HeadJoint",
			neck,
			head,
			CFrame.new(0, neckLen * 0.56, -neckD * 0.12) * CFrame.Angles(math.rad(-4), 0, 0),
			CFrame.new(0, headH * 0.08, headLen * 0.16)
		)

		local cheekJaw = createPart(
			"CheekJaw",
			Vector3.new(headW * 0.94, headH * 0.54, headW * 0.54),
			coatColor,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder,
			model
		)
		weldParts(head, cheekJaw, CFrame.new(0, -headH * 0.14, headLen * 0.04))

		local nasalBridge = createWedgePart(
			"NasalBridge",
			Vector3.new(headW * 0.62, headH * 0.44, headLen * 0.56),
			coatColor,
			Enum.Material.SmoothPlastic,
			model
		)
		weldParts(head, nasalBridge, CFrame.new(0, headH * 0.08, -headLen * 0.38))

		muzzle = createPart(
			"Muzzle",
			Vector3.new(headLen * 0.36, headH * 0.42, headW * 0.52),
			muzzleColor,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder,
			model
		)
		weldParts(
			head,
			muzzle,
			CFrame.new(0, -headH * 0.16, -headLen * 0.52) * CFrame.Angles(0, math.pi * 0.5, 0)
		)
	end

	-- Halter chin attachment for lead rope Beam
	local leadAtt = Instance.new("Attachment")
	leadAtt.Name = "LeadAttachment"
	leadAtt.Position = Vector3.new(0, -headH * 0.24, -headLen * 0.06)
	leadAtt.Axis = Vector3.new(0, -1, 0)
	leadAtt.Parent = muzzle

	-- Subtle sculpted oval nostrils on outer snout
	for _, side in { -1, 1 } do
		local nostril = createPart(
			if side < 0 then "LeftNostril" else "RightNostril",
			Vector3.new(0.08 * headScale, 0.10 * headScale, 0.12 * headScale),
			Color3.fromRGB(36, 26, 30),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball,
			model
		)
		weldParts(muzzle, nostril, CFrame.new(side * headW * 0.22, headH * 0.03, -headLen * 0.10))
	end

	-- Glossy dark eyes with catchlight and brow ridge
	for _, side in { -1, 1 } do
		local name = if side < 0 then "LeftEye" else "RightEye"
		local eye = createPart(
			name,
			Vector3.new(0.16 * headScale, 0.18 * headScale, 0.18 * headScale),
			eyeColor,
			Enum.Material.Glass,
			Enum.PartType.Ball,
			model
		)
		weldParts(
			head,
			eye,
			CFrame.new(
				side * headW * (if isMeshMode then 0.37 else 0.42),
				headH * 0.13,
				-headLen * 0.08
			)
		)

		local shine = createPart(
			name .. "Shine",
			Vector3.new(0.045 * headScale, 0.045 * headScale, 0.045 * headScale),
			Color3.fromRGB(255, 255, 255),
			Enum.Material.Neon,
			Enum.PartType.Ball,
			model
		)
		weldParts(
			eye,
			shine,
			CFrame.new(side * 0.045 * headScale, 0.04 * headScale, -0.05 * headScale)
		)

		local brow = createWedgePart(
			name .. "Brow",
			Vector3.new(0.10 * headScale, 0.07 * headScale, 0.22 * headScale),
			coatColor,
			Enum.Material.SmoothPlastic,
			model
		)
		weldParts(
			head,
			brow,
			CFrame.new(
				side * headW * (if isMeshMode then 0.35 else 0.40),
				headH * 0.23,
				-headLen * 0.09
			)
		)
	end

	-- Sweeping Forelock draping naturally between the ears
	local forelockColor, forelockMat = getManeSegmentColor(mane, 1, maneCount)
	local forelock = createSculpted(
		"ManeLock",
		"Forelock",
		Vector3.new(headW * 0.34 * maneThick, headH * 0.48, headLen * 0.18),
		forelockColor,
		forelockMat,
		model,
		Enum.PartType.Block
	)
	weldParts(
		head,
		forelock,
		CFrame.new(0, headH * 0.28, -headLen * (if isMeshMode then 0.18 else 0.24))
			* CFrame.Angles(math.rad(-22), 0, 0)
	)

	-- Cupped Tulip-Petal Equine Ears
	for _, side in { -1, 1 } do
		local earName = if side < 0 then "LeftEar" else "RightEar"
		local ear = createSculpted(
			"Ear",
			earName,
			Vector3.new(0.22 * headScale, 0.66 * headScale, 0.26 * headScale),
			coatColor,
			Enum.Material.SmoothPlastic,
			model,
			Enum.PartType.Block
		)
		createMotor(
			earName .. "Joint",
			head,
			ear,
			CFrame.new(
				side * headW * 0.26,
				headH * 0.36,
				headLen * (if isMeshMode then 0.12 else 0.08)
			) * CFrame.Angles(math.rad(-10), math.rad(side * -10), math.rad(side * -14)),
			CFrame.new(0, -0.28 * headScale, 0)
		)

		local innerEar = createSculpted(
			"Ear",
			earName .. "Inner",
			Vector3.new(0.11 * headScale, 0.42 * headScale, 0.12 * headScale),
			Color3.fromRGB(232, 178, 188),
			Enum.Material.SmoothPlastic,
			model,
			Enum.PartType.Block
		)
		weldParts(ear, innerEar, CFrame.new(0, -0.04 * headScale, -0.06 * headScale))
	end

	-- Magical helical spiral Horn (Unicorn / Starlight Alicorn)
	if breed.HasHorn then
		local hornColor = if breed.Id == "starlight_alicorn"
			then Color3.fromRGB(255, 240, 174)
			else Color3.fromRGB(255, 232, 196)
		local hornBase, usedHornMesh = createSculpted(
			"Horn",
			"Horn",
			Vector3.new(0.24 * headScale, 1.38 * headScale, 0.24 * headScale),
			hornColor,
			Enum.Material.Neon,
			model,
			Enum.PartType.Block
		)
		if usedHornMesh then
			weldParts(
				head,
				hornBase,
				CFrame.new(0, headH * 0.68, -headLen * 0.26) * CFrame.Angles(math.rad(-32), 0, 0)
			)
		else
			hornBase.Size = Vector3.new(0.20 * headScale, 0.30 * headScale, 0.20 * headScale)
			weldParts(
				head,
				hornBase,
				CFrame.new(0, headH * 0.42, -headLen * 0.20) * CFrame.Angles(math.rad(-28), 0, 0)
			)
			for i = 1, 5 do
				local frac = i / 5
				local diam = (0.18 - frac * 0.13) * headScale
				local segColor = lerpColor(hornColor, Color3.fromRGB(255, 255, 240), frac * 0.5)
				local seg = createCylY(
					"HornSeg_" .. i,
					0.24 * headScale,
					diam,
					segColor,
					Enum.Material.Neon,
					model
				)
				weldParts(
					hornBase,
					seg,
					CFrame.new(0, i * 0.18 * headScale, 0) * CFrame.Angles(0, 0, math.pi * 0.5)
				)
			end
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
		local crownBand = createAnchorPart(
			"SeraphinaCrownBand",
			Vector3.new(headW * 0.56, 0.11 * headScale, headW * 0.56),
			model
		)
		weldParts(
			head,
			crownBand,
			CFrame.new(0, headH * 0.40, -headLen * 0.04) * CFrame.Angles(math.rad(-8), 0, 0)
		)

		local bandVisual = createCylY(
			"SeraphinaCrownBandVisual",
			0.11 * headScale,
			headW * 0.56,
			Color3.fromRGB(252, 208, 86),
			Enum.Material.Metal,
			model
		)
		weldParts(crownBand, bandVisual, CFrame.Angles(0, 0, math.pi * 0.5))

		local peakOffsets = {
			{ x = -headW * 0.19, y = 0.13 * headScale, z = -headW * 0.16, h = 0.22 },
			{ x = 0, y = 0.17 * headScale, z = -headW * 0.20, h = 0.30 },
			{ x = headW * 0.19, y = 0.13 * headScale, z = -headW * 0.16, h = 0.22 },
		}
		for i, offset in peakOffsets do
			local peak = createWedgePart(
				"SeraphinaCrownPeak_" .. tostring(i),
				Vector3.new(0.11 * headScale, offset.h * headScale, 0.11 * headScale),
				Color3.fromRGB(255, 220, 108),
				Enum.Material.Metal,
				model
			)
			weldParts(crownBand, peak, CFrame.new(offset.x, offset.y, offset.z))
		end

		local crownGem = createPart(
			"SeraphinaCrownGem",
			Vector3.new(0.11 * headScale, 0.11 * headScale, 0.08 * headScale),
			Color3.fromRGB(255, 148, 202),
			Enum.Material.Neon,
			Enum.PartType.Ball,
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

	-- Lush Flowing Arched Tail (+Z rear)
	local tailRootColor, tailRootMat = getManeSegmentColor(mane, 1, 4)
	local tailRoot: BasePart
	if isMeshMode then
		local builtTail = HorseMeshLibrary.CreatePart(
			"Tail",
			"TailRoot",
			Vector3.new(0.56 * maneThick, 2.38, 0.68 * maneThick),
			tailRootColor,
			tailRootMat,
			model
		)
		tailRoot = builtTail :: BasePart
		createMotor(
			"TailJoint",
			torso,
			tailRoot,
			CFrame.new(0, bodyH * 0.25, bodyLen * 0.44) * CFrame.Angles(math.rad(-14), 0, 0),
			CFrame.new(0, 1.02, -0.10)
		)

		for i, side in { -1, 1 } do
			local strandColor, strandMat =
				getManeSegmentColor(mane, if mane.Category == "Magical" then i + 2 else 2, 5)
			local strand = HorseMeshLibrary.CreatePart(
				"Tail",
				"TailStrand_" .. (if side < 0 then "L" else "R"),
				Vector3.new(0.36 * maneThick, 2.15, 0.44 * maneThick),
				strandColor,
				strandMat,
				model
			)
			if strand then
				weldParts(
					tailRoot,
					strand,
					CFrame.new(side * 0.14 * maneThick, -0.06, 0.06)
						* CFrame.Angles(math.rad(4), 0, math.rad(side * 7))
				)
			end
		end
	else
		tailRoot = createAnchorPart(
			"TailRoot",
			Vector3.new(0.32 * maneThick, 0.72, 0.32 * maneThick),
			model
		)
		createMotor(
			"TailJoint",
			torso,
			tailRoot,
			CFrame.new(0, bodyH * 0.24, bodyLen * 0.44) * CFrame.Angles(math.rad(-20), 0, 0),
			CFrame.new(0, 0.30, 0)
		)

		local tailRootVisual =
			createCylY("TailRootVisual", 0.72, 0.32 * maneThick, tailRootColor, tailRootMat, model)
		weldParts(tailRoot, tailRootVisual, CFrame.Angles(0, 0, math.pi * 0.5))

		local tailMidColor, tailMidMat = getManeSegmentColor(mane, 2, 4)
		local tailMid = createWedgePart(
			"TailMid",
			Vector3.new(0.42 * maneThick, 1.18, 0.46 * maneThick),
			tailMidColor,
			tailMidMat,
			model
		)
		weldParts(
			tailRoot,
			tailMid,
			CFrame.new(0, -0.82, 0.14) * CFrame.Angles(math.rad(-8), math.pi, 0)
		)

		local tailTipColor, tailTipMat = getManeSegmentColor(mane, 3, 4)
		local tailTip = createWedgePart(
			"TailTip",
			Vector3.new(0.32 * maneThick, 1.12, 0.36 * maneThick),
			tailTipColor,
			tailTipMat,
			model
		)
		weldParts(tailRoot, tailTip, CFrame.new(0, -1.78, 0.22) * CFrame.Angles(math.pi, 0, 0))
	end

	-- 4 Athletic Sculpted Equine Legs (FL, FR, BL, BR)
	local legX = bodyW * 0.34
	local frontZ = -bodyLen * 0.30
	local backZ = bodyLen * 0.30
	local hipOffsetY = hipY - torsoCenterY
	local lowerLegs: { [string]: BasePart } = {}
	local lowerMeshH = lowerH + pasternH * 0.96

	local legSpecs = {
		{ Prefix = "FL", x = -legX, z = frontZ },
		{ Prefix = "FR", x = legX, z = frontZ },
		{ Prefix = "BL", x = -legX, z = backZ },
		{ Prefix = "BR", x = legX, z = backZ },
	}

	for _, spec in legSpecs do
		local isBack = spec.Prefix == "BL" or spec.Prefix == "BR"
		local upper: BasePart
		local lower: BasePart
		local lowerRestCenterY: number
		local hoof: BasePart

		if isMeshMode then
			local meshName = if isBack then "HindUpperLeg" else "FrontUpperLeg"
			local upperSize = if isBack
				then Vector3.new(legThick * 1.32, upperH * 1.10, legThick * 1.56)
				else Vector3.new(legThick * 1.18, upperH * 1.08, legThick * 1.24)
			local builtUpper = HorseMeshLibrary.CreatePart(
				meshName,
				spec.Prefix .. "_UpperLeg",
				upperSize,
				coatColor,
				Enum.Material.SmoothPlastic,
				model
			)
			upper = builtUpper :: BasePart
			createMotor(
				spec.Prefix .. "_Hip",
				torso,
				upper,
				CFrame.new(spec.x, hipOffsetY, spec.z),
				CFrame.new(0, upperH * 0.42, 0)
			)

			local builtLower = HorseMeshLibrary.CreatePart(
				"LowerLeg",
				spec.Prefix .. "_LowerLeg",
				Vector3.new(legThick * 0.72, lowerMeshH, legThick * 0.90),
				lerpColor(coatColor, secondaryCoat, 0.25),
				Enum.Material.SmoothPlastic,
				model
			)
			lower = builtLower :: BasePart
			createMotor(
				spec.Prefix .. "_Knee",
				upper,
				lower,
				CFrame.new(0, -upperH * 0.44, if isBack then legThick * 0.24 else 0),
				CFrame.new(0, lowerMeshH * 0.46, 0)
			)
			lowerRestCenterY = kneeY - lowerMeshH * 0.46
			lowerLegs[spec.Prefix] = lower

			local hoofLocalOffsetY = (hoofH * 0.5) - lowerRestCenterY
			local builtHoof = HorseMeshLibrary.CreatePart(
				"Hoof",
				spec.Prefix .. "_Hoof",
				Vector3.new(legThick * 0.92, hoofH, legThick * 1.04),
				hoofColor,
				Enum.Material.Slate,
				model
			)
			hoof = builtHoof :: BasePart
			weldParts(lower, hoof, CFrame.new(0, hoofLocalOffsetY, -legThick * 0.14))

			if s.FeatheredHooves then
				local feather = HorseMeshLibrary.CreatePart(
					"FeatherTuft",
					spec.Prefix .. "_Feather",
					Vector3.new(legThick * 0.94, hoofH * 2.4, legThick * 0.86),
					featherColor,
					Enum.Material.SmoothPlastic,
					model
				)
				if feather then
					weldParts(
						lower,
						feather,
						CFrame.new(0, hoofLocalOffsetY + hoofH * 0.95, legThick * 0.16)
					)
				end
			end
		else
			-- Upgraded cylindrical fallback with upright rig anchors and angled hind hock
			local upperDiam = if isBack then legThick * 1.24 else legThick * 1.06
			upper = createAnchorPart(
				spec.Prefix .. "_UpperLeg",
				Vector3.new(upperDiam, upperH, upperDiam),
				model
			)
			createMotor(
				spec.Prefix .. "_Hip",
				torso,
				upper,
				CFrame.new(spec.x, hipOffsetY, spec.z),
				CFrame.new(0, upperH * 0.42, 0)
			)

			local upperVisual = createCylY(
				spec.Prefix .. "_UpperVisual",
				upperH,
				upperDiam,
				coatColor,
				Enum.Material.SmoothPlastic,
				model
			)
			weldParts(
				upper,
				upperVisual,
				CFrame.Angles(math.rad(if isBack then -10 else 0), 0, math.pi * 0.5)
			)

			local kneeCap = createPart(
				spec.Prefix .. "_KneeCap",
				Vector3.new(legThick * 0.78, legThick * 0.74, legThick * 0.82),
				lerpColor(coatColor, secondaryCoat, 0.16),
				Enum.Material.SmoothPlastic,
				Enum.PartType.Ball,
				model
			)
			weldParts(upper, kneeCap, CFrame.new(0, -upperH * 0.44, if isBack then 0.08 else -0.02))

			lower = createAnchorPart(
				spec.Prefix .. "_LowerLeg",
				Vector3.new(legThick * 0.62, lowerH, legThick * 0.62),
				model
			)
			createMotor(
				spec.Prefix .. "_Knee",
				upper,
				lower,
				CFrame.new(0, -upperH * 0.44, if isBack then 0.06 else 0),
				CFrame.new(0, lowerH * 0.46, 0)
			)

			local lowerVisual = createCylY(
				spec.Prefix .. "_LowerVisual",
				lowerH,
				legThick * 0.62,
				lerpColor(coatColor, secondaryCoat, 0.25),
				Enum.Material.SmoothPlastic,
				model
			)
			weldParts(lower, lowerVisual, CFrame.Angles(0, 0, math.pi * 0.5))

			lowerRestCenterY = kneeY - lowerH * 0.46
			lowerLegs[spec.Prefix] = lower

			local fetlock = createPart(
				spec.Prefix .. "_Fetlock",
				Vector3.new(legThick * 0.66, legThick * 0.54, legThick * 0.68),
				lerpColor(coatColor, secondaryCoat, 0.28),
				Enum.Material.SmoothPlastic,
				Enum.PartType.Ball,
				model
			)
			weldParts(lower, fetlock, CFrame.new(0, -lowerH * 0.46, 0))

			local pastern = createCylY(
				spec.Prefix .. "_Pastern",
				pasternH * 1.15,
				legThick * 0.54,
				lerpColor(coatColor, secondaryCoat, 0.30),
				Enum.Material.SmoothPlastic,
				model
			)
			weldParts(
				lower,
				pastern,
				CFrame.new(0, -lowerH * 0.48 - pasternH * 0.38, -0.08)
					* CFrame.Angles(math.rad(-22), 0, math.pi * 0.5)
			)

			local hoofLocalOffsetY = (hoofH * 0.5) - lowerRestCenterY
			hoof = createCylY(
				spec.Prefix .. "_Hoof",
				hoofH,
				legThick * 0.88,
				hoofColor,
				Enum.Material.Slate,
				model
			)
			weldParts(
				lower,
				hoof,
				CFrame.new(0, hoofLocalOffsetY, -0.11) * CFrame.Angles(0, 0, math.pi * 0.5)
			)

			if s.FeatheredHooves then
				local feather = createWedgePart(
					spec.Prefix .. "_Feather",
					Vector3.new(legThick * 0.88, hoofH * 2.1, legThick * 0.62),
					featherColor,
					Enum.Material.SmoothPlastic,
					model
				)
				weldParts(
					lower,
					feather,
					CFrame.new(0, hoofLocalOffsetY + hoofH * 0.82, 0.14)
						* CFrame.Angles(0, math.pi, 0)
				)
			end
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
		lowerH,
		isMeshMode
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
			maneThick,
			isMeshMode
		)
		buildMudSpots(model, torso, lowerLegs, bodyW, bodyH, bodyLen, legThick, isMeshMode)
		ensurePhysicsRig(model, hrp, bodyH * 0.56, torso)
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
