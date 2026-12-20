--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CareLogic = require(Shared:WaitForChild("CareLogic"))
local Config = require(Shared:WaitForChild("Config"))
local Icons = require(Shared:WaitForChild("Icons"))
local MooseCatalog = require(Shared:WaitForChild("MooseCatalog"))
local Types = require(Shared:WaitForChild("Types"))

local MooseSculpt = require(script.Parent:WaitForChild("MooseSculpt"))
local RigParts = require(script.Parent:WaitForChild("RigParts"))

local createMotor = RigParts.Motor
local createPart = RigParts.Part
local createWedgePart = RigParts.Wedge
local lerpColor = RigParts.LerpColor
local weldParts = RigParts.Weld

type MooseData = Types.MooseData
type MooseStats = Types.MooseStats
type TackData = Types.TackData
type BreedInfo = Types.BreedInfo
type CoatInfo = Types.CoatInfo
type MarkingInfo = Types.MarkingInfo
type AntlerFinishInfo = Types.AntlerFinishInfo
type RGB = Types.RGB

local MooseBuilder = {}

local MOOD_STYLE: { [string]: { Icon: string, Color: Color3 } } = {
	Thriving = { Icon = Icons.Mood.Thriving, Color = Color3.fromRGB(255, 224, 128) },
	Happy = { Icon = Icons.Mood.Happy, Color = Color3.fromRGB(168, 238, 176) },
	Content = { Icon = Icons.Mood.Content, Color = Color3.fromRGB(186, 220, 248) },
	["Needs Care"] = { Icon = Icons.Mood["Needs Care"], Color = Color3.fromRGB(255, 176, 152) },
}

local AURORA_PRISM_PALETTE: { Color3 } = {
	Color3.fromRGB(118, 240, 206),
	Color3.fromRGB(142, 226, 250),
	Color3.fromRGB(184, 186, 252),
	Color3.fromRGB(154, 244, 178),
	Color3.fromRGB(246, 232, 146),
}

local ROYAL_GOLD_PALETTE: { Color3 } = {
	Color3.fromRGB(242, 186, 68),
	Color3.fromRGB(255, 214, 98),
	Color3.fromRGB(255, 234, 146),
	Color3.fromRGB(252, 204, 84),
}

local STARLIGHT_VIOLET_PALETTE: { Color3 } = {
	Color3.fromRGB(114, 82, 204),
	Color3.fromRGB(148, 114, 234),
	Color3.fromRGB(188, 158, 254),
	Color3.fromRGB(224, 212, 255),
}

local function rgbToColor3(rgb: RGB?): Color3
	if not rgb then
		return Color3.fromRGB(255, 255, 255)
	end
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function getAntlerSegmentStyle(
	antlerFinish: AntlerFinishInfo,
	breed: BreedInfo,
	index: number,
	count: number
): (Color3, Enum.Material)
	if breed.Id == "calebs_king_moose" then
		local idx = ((index - 1) % #ROYAL_GOLD_PALETTE) + 1
		local mat = if index % 2 == 0 then Enum.Material.Neon else Enum.Material.Metal
		return ROYAL_GOLD_PALETTE[idx], mat
	end

	if antlerFinish.Id == "aurora_prism" then
		local idx = ((index - 1) % #AURORA_PRISM_PALETTE) + 1
		local mat = if breed.HasGlowingAntlers or index % 2 == 0
			then Enum.Material.Neon
			else Enum.Material.SmoothPlastic
		return AURORA_PRISM_PALETTE[idx], mat
	elseif antlerFinish.Id == "rose_gold" then
		local idx = ((index - 1) % #ROYAL_GOLD_PALETTE) + 1
		local mat = if breed.HasGlowingAntlers
			then Enum.Material.Neon
			elseif index % 2 == 0 then Enum.Material.Metal
			else Enum.Material.SmoothPlastic
		return ROYAL_GOLD_PALETTE[idx], mat
	elseif antlerFinish.Id == "starlight_violet" then
		local idx = ((index - 1) % #STARLIGHT_VIOLET_PALETTE) + 1
		local mat = if breed.HasGlowingAntlers or index % 3 == 0
			then Enum.Material.Neon
			else Enum.Material.SmoothPlastic
		return STARLIGHT_VIOLET_PALETTE[idx], mat
	end

	local base = rgbToColor3(antlerFinish.Color)
	local hi = rgbToColor3(antlerFinish.HighlightColor)
	local t = if count > 1 then (index - 1) / (count - 1) else 0
	local col = lerpColor(base, hi, (t * 0.65) + (if index % 2 == 0 then 0.16 else 0))
	local mat = if breed.HasGlowingAntlers then Enum.Material.Neon else Enum.Material.SmoothPlastic
	return col, mat
end

local function getMooseFolder(): Folder
	local existing = Workspace:FindFirstChild("Moose")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "Moose"
	folder.Parent = Workspace
	return folder
end

local function getBreed(breedId: string): BreedInfo
	return MooseCatalog.BreedsById[breedId] or MooseCatalog.Breeds[1]
end

local function getCoat(coatId: string): CoatInfo
	return MooseCatalog.CoatsById[coatId] or MooseCatalog.Coats[1]
end

local function getMarking(markingId: string): MarkingInfo
	return MooseCatalog.MarkingsById[markingId] or MooseCatalog.Markings[1]
end

local function getAntlerFinish(antlerId: string): AntlerFinishInfo
	return MooseCatalog.AntlerFinishesById[antlerId] or MooseCatalog.AntlerFinishes[1]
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
		weldParts(torso, seat, CFrame.new(0, seatOffsetY, 0.16))
	end
end

local function ensureEmitters(
	hrp: BasePart,
	breed: BreedInfo,
	isAurora: boolean,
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
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 146, 128)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 206, 134)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 238, 198)),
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
		sparkle.Enabled = breed.Category == "Magical" or isAurora
		sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparkle.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(168, 250, 224)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 238, 152)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(164, 222, 255)),
		})
		sparkle.LightEmission = 0.85
		sparkle.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.35, 0.36),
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

	if (breed.SparkleAura or isAurora) and not hrp:FindFirstChild("AuraEmitter", true) then
		local aura = Instance.new("ParticleEmitter")
		aura.Name = "AuraEmitter"
		aura.Enabled = true
		aura.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		if breed.Id == "aurora_moose" then
			aura.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(118, 244, 206)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(178, 152, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(144, 222, 255)),
			})
		elseif breed.Id == "calebs_king_moose" then
			aura.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 222, 92)),
				ColorSequenceKeypoint.new(0.3, Color3.fromRGB(116, 246, 202)),
				ColorSequenceKeypoint.new(0.65, Color3.fromRGB(132, 214, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 238, 148)),
			})
		else
			aura.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(138, 244, 214)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 242, 174)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(168, 226, 255)),
			})
		end
		aura.LightEmission = 0.9
		aura.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.4, 0.44),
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
		aura.Rate = if breed.Id == "calebs_king_moose" then 9 else 6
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
			ColorSequenceKeypoint.new(0, Color3.fromRGB(196, 176, 144)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(224, 212, 188)),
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
	gui.Size = UDim2.fromOffset(174, 52)
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	gui.MaxDistance = 65
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.Parent = model

	local bg = Instance.new("Frame")
	bg.Name = "Card"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(30, 38, 30)
	bg.BackgroundTransparency = 0.22
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = bg

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Color = Color3.fromRGB(242, 212, 148)
	stroke.Transparency = 0.4
	stroke.Parent = bg

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "MooseName"
	nameLabel.Size = UDim2.new(1, -12, 0, 24)
	nameLabel.Position = UDim2.fromOffset(6, 4)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.FredokaOne
	nameLabel.TextColor3 = Color3.fromRGB(255, 250, 240)
	nameLabel.TextScaled = true
	nameLabel.Text = "Moose"
	nameLabel.Parent = bg

	local subLabel = Instance.new("TextLabel")
	subLabel.Name = "StatusText"
	subLabel.Size = UDim2.new(1, -12, 0, 18)
	subLabel.Position = UDim2.fromOffset(6, 29)
	subLabel.BackgroundTransparency = 1
	subLabel.Font = Enum.Font.GothamBold
	subLabel.TextColor3 = Color3.fromRGB(255, 224, 128)
	subLabel.TextScaled = true
	subLabel.Text = Icons.Bond .. " 1  " .. Icons.Mood.Thriving
	subLabel.Parent = bg

	return gui
end

local function buildAntlers(
	model: Model,
	head: BasePart,
	breed: BreedInfo,
	antlerFinish: AntlerFinishInfo,
	headW: number,
	headH: number,
	headLen: number,
	headScale: number
): (BasePart?, BasePart?)
	local antlerFolder = Instance.new("Folder")
	antlerFolder.Name = "Antlers"
	antlerFolder.Parent = model

	local aScale = breed.Scale.AntlerScale * headScale
	local style = breed.AntlerStyle
	local leftAnchor: BasePart? = nil
	local rightAnchor: BasePart? = nil

	for _, side in { -1, 1 } do
		local tag = if side < 0 then "L" else "R"
		local baseCol, baseMat = getAntlerSegmentStyle(antlerFinish, breed, 1, 5)
		local midCol, midMat = getAntlerSegmentStyle(antlerFinish, breed, 2, 5)
		local tipCol, tipMat = getAntlerSegmentStyle(antlerFinish, breed, 4, 5)

		-- Antler pedicle/beam rising slightly outward from skull behind brow
		local beam = createPart(
			"AntlerBeam_" .. tag,
			Vector3.new(0.42 * aScale, 0.16 * aScale, 0.16 * aScale),
			baseCol,
			baseMat,
			Enum.PartType.Block,
			antlerFolder
		)
		weldParts(
			head,
			beam,
			CFrame.new(side * (headW * 0.38 + 0.16 * aScale), headH * 0.44, headLen * 0.04)
				* CFrame.Angles(math.rad(-8), math.rad(side * -14), math.rad(side * 24))
		)
		if side < 0 then
			leftAnchor = beam
		else
			rightAnchor = beam
		end

		if style == "buds" then
			-- Cute little fuzzy velvet buds for Woodland Calf
			local budTip = createWedgePart(
				"AntlerBud_" .. tag,
				Vector3.new(0.16 * aScale, 0.40 * aScale, 0.18 * aScale),
				midCol,
				midMat,
				antlerFolder
			)
			weldParts(
				beam,
				budTip,
				CFrame.new(side * 0.14 * aScale, 0.22 * aScale, -0.02 * aScale)
					* CFrame.Angles(math.rad(-10), 0, math.rad(side * -12))
			)
		elseif style == "forked" then
			-- Sturdy young bull forked antlers with brow prong & twin upward tines
			local outerBeam = createPart(
				"AntlerOuter_" .. tag,
				Vector3.new(0.58 * aScale, 0.16 * aScale, 0.22 * aScale),
				midCol,
				midMat,
				Enum.PartType.Block,
				antlerFolder
			)
			weldParts(
				beam,
				outerBeam,
				CFrame.new(side * 0.42 * aScale, 0.12 * aScale, -0.04 * aScale)
					* CFrame.Angles(math.rad(-6), math.rad(side * -10), math.rad(side * 18))
			)

			local browProng = createWedgePart(
				"AntlerBrow_" .. tag,
				Vector3.new(0.12 * aScale, 0.46 * aScale, 0.16 * aScale),
				tipCol,
				tipMat,
				antlerFolder
			)
			weldParts(
				outerBeam,
				browProng,
				CFrame.new(side * 0.02 * aScale, 0.16 * aScale, -0.22 * aScale)
					* CFrame.Angles(math.rad(-34), 0, math.rad(side * -10))
			)

			local forkTines = {
				{ x = 0.16, y = 0.34, z = 0.04, h = 0.62, pitch = -10, roll = -12 },
				{ x = 0.30, y = 0.30, z = -0.10, h = 0.56, pitch = -22, roll = -24 },
				{ x = 0.24, y = 0.28, z = 0.18, h = 0.48, pitch = 12, roll = -18 },
			}
			for tIdx, tine in forkTines do
				local tCol, tMat = getAntlerSegmentStyle(antlerFinish, breed, tIdx + 2, 5)
				local prong = createWedgePart(
					"AntlerTine_" .. tag .. "_" .. tostring(tIdx),
					Vector3.new(0.12 * aScale, tine.h * aScale, 0.15 * aScale),
					tCol,
					tMat,
					antlerFolder
				)
				weldParts(
					outerBeam,
					prong,
					CFrame.new(side * tine.x * aScale, tine.y * aScale, tine.z * aScale)
						* CFrame.Angles(math.rad(tine.pitch), 0, math.rad(side * tine.roll))
				)
			end
		else
			-- Iconic broad palmate moose paddle + fanned upward crown tines!
			local isRoyal = style == "royal_crown"
			local palmW = (if isRoyal then 1.18 else 0.96) * aScale
			local palmD = (if isRoyal then 0.98 else 0.80) * aScale
			local palmT = 0.14 * aScale

			local palm = createPart(
				"AntlerPalm_" .. tag,
				Vector3.new(palmW, palmT, palmD),
				midCol,
				midMat,
				Enum.PartType.Block,
				antlerFolder
			)
			weldParts(
				beam,
				palm,
				CFrame.new(side * (0.20 * aScale + palmW * 0.46), 0.22 * aScale, -0.06 * aScale)
					* CFrame.Angles(math.rad(-14), math.rad(side * -10), math.rad(side * 24))
			)

			-- Sculpted curved outer scoop bevel on paddle
			local scoop = createWedgePart(
				"AntlerScoop_" .. tag,
				Vector3.new(palmD * 0.88, 0.30 * aScale, palmW * 0.44),
				midCol,
				midMat,
				antlerFolder
			)
			weldParts(
				palm,
				scoop,
				CFrame.new(side * palmW * 0.38, 0.14 * aScale, 0)
					* CFrame.Angles(0, if side > 0 then -math.pi * 0.5 else math.pi * 0.5, 0)
			)

			-- Forward brow fork (iconic double-tine moose brow palm)
			for bIdx = 1, 2 do
				local bCol, bMat = getAntlerSegmentStyle(antlerFinish, breed, bIdx + 1, 6)
				local brow = createWedgePart(
					"AntlerBrow_" .. tag .. "_" .. tostring(bIdx),
					Vector3.new(0.11 * aScale, (0.56 - (bIdx - 1) * 0.10) * aScale, 0.15 * aScale),
					bCol,
					bMat,
					antlerFolder
				)
				weldParts(
					palm,
					brow,
					CFrame.new(
						side * (-palmW * 0.12 + (bIdx - 1) * 0.22 * aScale),
						0.18 * aScale,
						-palmD * 0.52
					)
						* CFrame.Angles(math.rad(-42), math.rad(side * -14), math.rad(side * -12))
				)
			end

			-- Sweeping pointed upward tines along the outer rim of the paddle
			local tineCount = if isRoyal then 6 else 5
			for tIdx = 1, tineCount do
				local frac = (tIdx - 1) / (tineCount - 1)
				local tCol, tMat = getAntlerSegmentStyle(antlerFinish, breed, tIdx, tineCount)
				local zPos = (-0.44 + frac * 0.92) * palmD
				local xPos = side * (palmW * (0.42 + math.sin(frac * math.pi) * 0.14))
				local tineH = (0.52 + math.sin(frac * math.pi) * 0.38)
					* (if isRoyal then 1.18 else 1.0)
					* aScale
				local tinePitch = -24 + frac * 42
				local tineRoll = -18 - math.sin(frac * math.pi) * 16

				local tine = createWedgePart(
					"AntlerTine_" .. tag .. "_" .. tostring(tIdx),
					Vector3.new(0.11 * aScale, tineH, 0.15 * aScale),
					tCol,
					tMat,
					antlerFolder
				)
				weldParts(
					palm,
					tine,
					CFrame.new(xPos, tineH * 0.42, zPos)
						* CFrame.Angles(math.rad(tinePitch), 0, math.rad(side * tineRoll))
				)
			end

			if breed.HasGlowingAntlers then
				local antlerLight = Instance.new("PointLight")
				antlerLight.Name = "AntlerGlow_" .. tag
				antlerLight.Color = if isRoyal
					then Color3.fromRGB(255, 220, 118)
					elseif breed.Id == "aurora_moose" then Color3.fromRGB(168, 224, 255)
					else Color3.fromRGB(142, 246, 214)
				antlerLight.Brightness = if isRoyal then 1.0 else 0.8
				antlerLight.Range = if isRoyal then 9.5 else 7.5
				antlerLight.Shadows = false
				antlerLight.Parent = palm
			end
		end
	end

	return leftAnchor, rightAnchor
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

	if marking.Id == "pale_stockings" then
		local sockHeight = lowerLen * 0.72
		for prefix, lowerLeg in lowerLegs do
			local sock = createPart(
				prefix .. "_Stocking",
				Vector3.new(legThick * 0.66, sockHeight, legThick * 0.70),
				accent,
				Enum.Material.SmoothPlastic,
				Enum.PartType.Block,
				folder
			)
			weldParts(lowerLeg, sock, CFrame.new(0, -lowerLen * 0.16, 0))
		end
	elseif marking.Id == "face_blaze" then
		local blaze = createPart(
			"FaceBlaze",
			Vector3.new(headW * 0.30, headH * 0.42, 0.06),
			accent,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Block,
			folder
		)
		weldParts(head, blaze, CFrame.new(0, headH * 0.06, -headLen * 0.23))

		local bridgeBlaze = createWedgePart(
			"FaceBridgeBlaze",
			Vector3.new(headW * 0.24, headH * 0.44, headLen * 0.56),
			accent,
			Enum.Material.SmoothPlastic,
			folder
		)
		weldParts(head, bridgeBlaze, CFrame.new(0, headH * 0.09, -headLen * 0.39))

		local snip = createPart(
			"FaceSnip",
			Vector3.new(headW * 0.28, headH * 0.18, 0.06),
			accent,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Block,
			folder
		)
		weldParts(head, snip, CFrame.new(0, -headH * 0.12, -headLen * 0.74))
	elseif marking.Id == "woodland_patches" then
		local patchSpecs = {
			{
				parent = torso,
				size = Vector3.new(0.05, bodyH * 0.52, bodyLen * 0.22),
				cf = CFrame.new(bodyW * 0.48, bodyH * 0.08, -bodyLen * 0.04),
			},
			{
				parent = torso,
				size = Vector3.new(0.05, bodyH * 0.44, bodyLen * 0.20),
				cf = CFrame.new(-bodyW * 0.48, bodyH * 0.12, bodyLen * 0.10),
			},
			{
				parent = chest,
				size = Vector3.new(0.05, bodyH * 0.36, bodyLen * 0.16),
				cf = CFrame.new(-bodyW * 0.46, bodyH * 0.02, -0.02),
			},
			{
				parent = rump,
				size = Vector3.new(0.05, bodyH * 0.42, bodyLen * 0.18),
				cf = CFrame.new(bodyW * 0.47, bodyH * 0.08, 0.02),
			},
			{
				parent = neck,
				size = Vector3.new(0.05, neckLen * 0.32, bodyW * 0.34),
				cf = CFrame.new(bodyW * 0.24, neckLen * 0.05, -0.02),
			},
		}
		for i, info in patchSpecs do
			local p = createPart(
				"WoodlandPatch_" .. i,
				info.size,
				accent,
				Enum.Material.SmoothPlastic,
				Enum.PartType.Block,
				folder
			)
			weldParts(info.parent, p, info.cf)
		end

		local flankWedge = createWedgePart(
			"WoodlandFlankWedge",
			Vector3.new(0.05, bodyH * 0.28, bodyLen * 0.16),
			accent,
			Enum.Material.SmoothPlastic,
			folder
		)
		weldParts(
			torso,
			flankWedge,
			CFrame.new(bodyW * 0.48, -bodyH * 0.18, bodyLen * 0.06) * CFrame.Angles(math.pi, 0, 0)
		)
	elseif marking.Id == "birch_spots" then
		local blanket = createPart(
			"BirchBlanket",
			Vector3.new(bodyW * 0.94, bodyH * 0.56, bodyLen * 0.30),
			Color3.fromRGB(244, 240, 232),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Block,
			folder
		)
		weldParts(rump, blanket, CFrame.new(0, bodyH * 0.12, 0.02))

		local spotColor = if coat.Id == "snow_white" then accent else secondary
		local offsets = {
			{ 0.48, 0.18, -0.08, 0.14 },
			{ 0.48, 0.02, 0.06, 0.12 },
			{ 0.48, 0.26, 0.10, 0.11 },
			{ -0.48, 0.16, -0.05, 0.13 },
			{ -0.48, 0.04, 0.08, 0.11 },
			{ -0.48, 0.28, 0.02, 0.12 },
			{ 0.20, 0.42, 0.02, 0.11 },
			{ -0.18, 0.42, -0.04, 0.12 },
		}
		for i, o in offsets do
			local sz = o[4] * bodyW
			local isTop = math.abs(o[1]) < 0.35
			local size = if isTop then Vector3.new(sz, 0.04, sz) else Vector3.new(0.04, sz, sz)
			local spot = createPart(
				"BirchSpot_" .. i,
				size,
				spotColor,
				Enum.Material.SmoothPlastic,
				Enum.PartType.Block,
				folder
			)
			weldParts(
				rump,
				spot,
				CFrame.new(o[1] * bodyW, o[2] * bodyH, o[3] * bodyLen)
					* (
						if isTop
							then CFrame.Angles(0, math.rad(45), 0)
							else CFrame.Angles(math.rad(45), 0, 0)
					)
			)
		end
	elseif marking.Id == "frost_dapples" then
		local dappleColor = lerpColor(rgbToColor3(coat.Color), accent, 0.65)
		local offsets = {
			{ 0.485, 0.14, -0.14 },
			{ 0.485, -0.02, 0.04 },
			{ 0.485, 0.16, 0.18 },
			{ -0.485, 0.12, -0.10 },
			{ -0.485, -0.04, 0.08 },
			{ -0.485, 0.18, 0.20 },
			{ 0.485, -0.14, -0.04 },
			{ -0.485, -0.12, -0.02 },
		}
		for i, o in offsets do
			local d = bodyW * 0.13
			local dapple = createPart(
				"FrostDapple_" .. i,
				Vector3.new(0.04, d, d),
				dappleColor,
				Enum.Material.SmoothPlastic,
				Enum.PartType.Block,
				folder
			)
			weldParts(
				torso,
				dapple,
				CFrame.new(o[1] * bodyW, o[2] * bodyH, o[3] * bodyLen)
					* CFrame.Angles(math.rad(45), 0, 0)
			)
		end
	elseif marking.Id == "aurora_shimmer" then
		local starOffsets = {
			{ 0.48, 0.22, 0.16, 0.11 },
			{ 0.48, 0.04, 0.24, 0.09 },
			{ 0.48, 0.28, 0.30, 0.10 },
			{ 0.48, 0.12, -0.16, 0.08 },
			{ -0.48, 0.20, 0.20, 0.11 },
			{ -0.48, 0.02, 0.26, 0.09 },
			{ -0.48, 0.26, 0.32, 0.10 },
			{ -0.48, 0.12, -0.12, 0.08 },
		}
		for i, o in starOffsets do
			local sz = o[4] * bodyW
			local star = createPart(
				"AuroraMark_" .. i,
				Vector3.new(0.04, sz, sz),
				accent,
				Enum.Material.Neon,
				Enum.PartType.Block,
				folder
			)
			weldParts(
				torso,
				star,
				CFrame.new(o[1] * bodyW, o[2] * bodyH, o[3] * bodyLen)
					* CFrame.Angles(math.rad(45), 0, 0)
			)
		end
	end
end

local function buildTack(
	model: Model,
	torso: BasePart,
	neck: BasePart,
	head: BasePart,
	bodyW: number,
	bodyH: number,
	bodyLen: number,
	neckLen: number,
	headLen: number,
	headW: number,
	headH: number
)
	local tackFolder = Instance.new("Folder")
	tackFolder.Name = "Tack"
	tackFolder.Parent = model

	local defaultSaddle = rgbToColor3(MooseCatalog.TackColorsById.saddle_brown.Color)
	local defaultBlanket = rgbToColor3(MooseCatalog.TackColorsById.ebony.Color)
	local defaultBridle = rgbToColor3(MooseCatalog.TackColorsById.saddle_brown.Color)

	-- Saddle Blanket (fitted neatly behind the moose shoulder hump)
	local blanket = createPart(
		"Blanket",
		Vector3.new(bodyW * 1.02, bodyH * 0.56, bodyLen * 0.36),
		defaultBlanket,
		Enum.Material.Fabric,
		Enum.PartType.Block,
		tackFolder
	)
	blanket:SetAttribute("TackSlot", "Blanket")
	weldParts(torso, blanket, CFrame.new(0, bodyH * 0.20, 0.12))

	local blanketTrim = createPart(
		"BlanketTrim",
		Vector3.new(bodyW * 1.04, 0.08, bodyLen * 0.375),
		Color3.fromRGB(246, 224, 152),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block,
		tackFolder
	)
	weldParts(torso, blanketTrim, CFrame.new(0, bodyH * -0.06, 0.12))

	-- Saddle (sculpted pommel & cantle wedges)
	local saddle = createPart(
		"Saddle",
		Vector3.new(bodyW * 0.90, 0.20, bodyLen * 0.26),
		defaultSaddle,
		Enum.Material.Leather,
		Enum.PartType.Block,
		tackFolder
	)
	saddle:SetAttribute("TackSlot", "Saddle")
	weldParts(torso, saddle, CFrame.new(0, bodyH * 0.49, 0.12))

	local saddleFlapL = createPart(
		"SaddleFlapL",
		Vector3.new(0.11, bodyH * 0.44, bodyLen * 0.20),
		defaultSaddle,
		Enum.Material.Leather,
		Enum.PartType.Block,
		tackFolder
	)
	saddleFlapL:SetAttribute("TackSlot", "Saddle")
	weldParts(torso, saddleFlapL, CFrame.new(-bodyW * 0.49, bodyH * 0.24, 0.12))

	local saddleFlapR = createPart(
		"SaddleFlapR",
		Vector3.new(0.11, bodyH * 0.44, bodyLen * 0.20),
		defaultSaddle,
		Enum.Material.Leather,
		Enum.PartType.Block,
		tackFolder
	)
	saddleFlapR:SetAttribute("TackSlot", "Saddle")
	weldParts(torso, saddleFlapR, CFrame.new(bodyW * 0.49, bodyH * 0.24, 0.12))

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
		CFrame.new(0, bodyH * 0.56, 0.10 - bodyLen * 0.09) * CFrame.Angles(0, math.pi, 0)
	)

	local cantle = createWedgePart(
		"SaddleCantle",
		Vector3.new(bodyW * 0.72, 0.26, 0.24),
		defaultSaddle,
		Enum.Material.Leather,
		tackFolder
	)
	cantle:SetAttribute("TackSlot", "Saddle")
	weldParts(torso, cantle, CFrame.new(0, bodyH * 0.58, 0.10 + bodyLen * 0.13))

	local girth = createPart(
		"SaddleGirth",
		Vector3.new(bodyW * 1.00, 0.12, 0.20),
		defaultSaddle,
		Enum.Material.Leather,
		Enum.PartType.Block,
		tackFolder
	)
	girth:SetAttribute("TackSlot", "Saddle")
	weldParts(torso, girth, CFrame.new(0, -bodyH * 0.41, 0.04))

	for _, side in { -1, 1 } do
		local tag = if side < 0 then "L" else "R"
		local strap = createPart(
			"StirrupStrap" .. tag,
			Vector3.new(0.06, bodyH * 0.48, 0.08),
			defaultSaddle,
			Enum.Material.Leather,
			Enum.PartType.Block,
			tackFolder
		)
		strap:SetAttribute("TackSlot", "Saddle")
		weldParts(torso, strap, CFrame.new(side * bodyW * 0.52, bodyH * 0.04, 0.08))

		local iron = createPart(
			"StirrupIron" .. tag,
			Vector3.new(0.08, 0.20, 0.22),
			Color3.fromRGB(214, 218, 224),
			Enum.Material.Metal,
			Enum.PartType.Block,
			tackFolder
		)
		weldParts(torso, iron, CFrame.new(side * bodyW * 0.53, -bodyH * 0.20, 0.08))
	end

	-- Woodland Halter / Bridle fitted to broader moose snout
	local noseband = createPart(
		"BridleNoseband",
		Vector3.new(headW * 0.80, 0.09, headLen * 0.09),
		defaultBridle,
		Enum.Material.Leather,
		Enum.PartType.Block,
		tackFolder
	)
	noseband:SetAttribute("TackSlot", "Bridle")
	weldParts(head, noseband, CFrame.new(0, -headH * 0.12, -headLen * 0.48))

	local browband = createPart(
		"BridleBrowband",
		Vector3.new(headW * 0.96, 0.09, 0.09),
		defaultBridle,
		Enum.Material.Leather,
		Enum.PartType.Block,
		tackFolder
	)
	browband:SetAttribute("TackSlot", "Bridle")
	weldParts(head, browband, CFrame.new(0, headH * 0.24, -headLen * 0.20))

	for _, side in { -1, 1 } do
		local tag = if side < 0 then "L" else "R"
		local cheek = createPart(
			"BridleCheek" .. tag,
			Vector3.new(0.06, headH * 0.08, headLen * 0.46),
			defaultBridle,
			Enum.Material.Leather,
			Enum.PartType.Block,
			tackFolder
		)
		cheek:SetAttribute("TackSlot", "Bridle")
		weldParts(
			head,
			cheek,
			CFrame.new(side * headW * 0.41, -headH * 0.01, -headLen * 0.34)
				* CFrame.Angles(math.rad(-22), 0, 0)
		)

		local bitRing = createPart(
			"BridleBit" .. tag,
			Vector3.new(0.07, 0.16, 0.16),
			Color3.fromRGB(232, 212, 148),
			Enum.Material.Metal,
			Enum.PartType.Block,
			tackFolder
		)
		weldParts(
			head,
			bitRing,
			CFrame.new(side * headW * 0.36, -headH * 0.16, -headLen * 0.56)
				* CFrame.Angles(math.rad(45), 0, 0)
		)

		local rein = createPart(
			"BridleRein" .. tag,
			Vector3.new(0.05, 0.05, neckLen * 1.16),
			defaultBridle,
			Enum.Material.Leather,
			Enum.PartType.Block,
			tackFolder
		)
		rein:SetAttribute("TackSlot", "Bridle")
		weldParts(
			neck,
			rein,
			CFrame.new(side * bodyW * 0.29, neckLen * 0.16, -0.02)
				* CFrame.Angles(math.rad(-26), 0, 0)
		)
	end
end

-- Where wearable accessories sit, which differs between sculpted and primitive bodies
type AccessoryFit = {
	TailBow: CFrame,
	Garland: CFrame,
	GarlandWidth: number,
	Pendant: CFrame,
	Bedroll: CFrame,
	BuildCollar: (parent: Instance, color: Color3) -> BasePart,
	BuildPouch: (parent: Instance, name: string, size: Vector3, color: Color3) -> BasePart,
}

local function buildAccessories(
	model: Model,
	torso: BasePart,
	neck: BasePart,
	head: BasePart,
	tailRoot: BasePart,
	leftAntler: BasePart?,
	rightAntler: BasePart?,
	bodyW: number,
	bodyH: number,
	bodyLen: number,
	headScale: number,
	fit: AccessoryFit
)
	-- Accessories Folder (built once, visibility toggled in ApplyTack)
	local accRoot = Instance.new("Folder")
	accRoot.Name = "Accessories"
	accRoot.Parent = model

	local function registerAccPart(part: BasePart, baseTransparency: number?)
		part:SetAttribute("BaseTransparency", baseTransparency or 0)
		part.Transparency = 1
	end

	-- 1. antler_ribbons (festive forest-and-gold bows & trailing ribbons on antlers + tail)
	local ribbonsFolder = Instance.new("Folder")
	ribbonsFolder.Name = "Acc_antler_ribbons"
	ribbonsFolder.Parent = accRoot
	local ribbonRed = Color3.fromRGB(230, 86, 82)
	local ribbonGold = Color3.fromRGB(248, 204, 88)
	for _, entry in
		{
			{ part = leftAntler or head, side = -1, tag = "L" },
			{ part = rightAntler or head, side = 1, tag = "R" },
		}
	do
		local knot = createPart(
			"AntlerRibbonKnot_" .. entry.tag,
			Vector3.new(0.18 * headScale, 0.18 * headScale, 0.18 * headScale),
			ribbonRed,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Block,
			ribbonsFolder
		)
		registerAccPart(knot, 0)
		weldParts(entry.part, knot, CFrame.new(entry.side * 0.22 * headScale, 0.02, 0))

		local loopA = createWedgePart(
			"AntlerRibbonLoopA_" .. entry.tag,
			Vector3.new(0.10, 0.20, 0.26),
			ribbonRed,
			Enum.Material.SmoothPlastic,
			ribbonsFolder
		)
		registerAccPart(loopA, 0)
		weldParts(knot, loopA, CFrame.new(0, 0.08, -0.16) * CFrame.Angles(0, 0, math.rad(14)))

		local streamer = createPart(
			"AntlerRibbonTail_" .. entry.tag,
			Vector3.new(0.08, 0.62, 0.12),
			ribbonGold,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Block,
			ribbonsFolder
		)
		registerAccPart(streamer, 0)
		weldParts(knot, streamer, CFrame.new(0, -0.34, 0.04) * CFrame.Angles(math.rad(12), 0, 0))
	end
	local tailBow = createPart(
		"TailRibbonBow",
		Vector3.new(0.32, 0.16, 0.14),
		ribbonRed,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block,
		ribbonsFolder
	)
	registerAccPart(tailBow, 0)
	weldParts(tailRoot, tailBow, fit.TailBow)

	-- 2. pine_wreath (evergreen brow garland with golden pinecones & red berries)
	local wreathFolder = Instance.new("Folder")
	wreathFolder.Name = "Acc_pine_wreath"
	wreathFolder.Parent = accRoot
	local vine = createPart(
		"PineGarland",
		Vector3.new(fit.GarlandWidth, 0.13, 0.40),
		Color3.fromRGB(58, 126, 72),
		Enum.Material.Grass,
		Enum.PartType.Block,
		wreathFolder
	)
	registerAccPart(vine, 0)
	weldParts(head, vine, fit.Garland)

	local wreathPalette = {
		Color3.fromRGB(224, 72, 68),
		Color3.fromRGB(242, 194, 78),
		Color3.fromRGB(162, 108, 56),
		Color3.fromRGB(242, 194, 78),
		Color3.fromRGB(224, 72, 68),
	}
	for i = 1, 5 do
		local t = (i - 3) / 2
		local charm = createPart(
			"PineCharm_" .. tostring(i),
			Vector3.new(0.20, 0.20, 0.11),
			wreathPalette[i],
			Enum.Material.SmoothPlastic,
			Enum.PartType.Block,
			wreathFolder
		)
		registerAccPart(charm, 0)
		weldParts(
			head,
			charm,
			fit.Garland
				* CFrame.new(t * fit.GarlandWidth * 0.42, 0.05 + (1 - math.abs(t)) * 0.06, -0.21)
				* CFrame.Angles(0, 0, math.rad(45))
		)
	end

	-- 3. aurora_lanterns (glowing northern-lights crystals hanging from antlers + neck collar)
	local lanternFolder = Instance.new("Folder")
	lanternFolder.Name = "Acc_aurora_lanterns"
	lanternFolder.Parent = accRoot
	local neckCollar = fit.BuildCollar(lanternFolder, Color3.fromRGB(108, 228, 198))
	registerAccPart(neckCollar, 0.12)

	local pendant = createPart(
		"AuroraPendant",
		Vector3.new(0.24, 0.24, 0.12),
		Color3.fromRGB(255, 240, 152),
		Enum.Material.Neon,
		Enum.PartType.Block,
		lanternFolder
	)
	registerAccPart(pendant, 0)
	weldParts(neck, pendant, fit.Pendant * CFrame.Angles(0, 0, math.rad(45)))

	for _, entry in
		{
			{ part = leftAntler or head, side = -1, tag = "L" },
			{ part = rightAntler or head, side = 1, tag = "R" },
		}
	do
		local cord = createPart(
			"AuroraCord_" .. entry.tag,
			Vector3.new(0.05, 0.34, 0.05),
			Color3.fromRGB(242, 206, 118),
			Enum.Material.Metal,
			Enum.PartType.Block,
			lanternFolder
		)
		registerAccPart(cord, 0)
		weldParts(entry.part, cord, CFrame.new(entry.side * 0.36 * headScale, -0.18, 0))

		local crystal = createPart(
			"AuroraLantern_" .. entry.tag,
			Vector3.new(0.20, 0.28, 0.20),
			if entry.side < 0 then Color3.fromRGB(122, 244, 212) else Color3.fromRGB(168, 186, 255),
			Enum.Material.Neon,
			Enum.PartType.Block,
			lanternFolder
		)
		registerAccPart(crystal, 0.08)
		weldParts(cord, crystal, CFrame.new(0, -0.24, 0) * CFrame.Angles(0, math.rad(45), 0))
	end

	local auroraEmitter = Instance.new("ParticleEmitter")
	auroraEmitter.Name = "AuroraSparkle"
	auroraEmitter.Enabled = false
	auroraEmitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	auroraEmitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(118, 244, 212)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 242, 168)),
	})
	auroraEmitter.LightEmission = 0.9
	auroraEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.5, 0.28),
		NumberSequenceKeypoint.new(1, 0),
	})
	auroraEmitter.Lifetime = NumberRange.new(0.7, 1.2)
	auroraEmitter.Speed = NumberRange.new(0.3, 1.0)
	auroraEmitter.SpreadAngle = Vector2.new(180, 180)
	auroraEmitter.Rate = 6
	auroraEmitter.Parent = neckCollar

	-- 4. trail_packs (ranger saddlebags + rolled camp blanket)
	local bagFolder = Instance.new("Folder")
	bagFolder.Name = "Acc_trail_packs"
	bagFolder.Parent = accRoot
	local bagLeather = Color3.fromRGB(134, 86, 50)
	local bagBrass = Color3.fromRGB(236, 202, 108)
	for _, side in { -1, 1 } do
		local tag = if side < 0 then "L" else "R"
		local bag = fit.BuildPouch(
			bagFolder,
			"TrailPack_" .. tag,
			Vector3.new(0.34, 0.66, 0.86),
			bagLeather
		)
		registerAccPart(bag, 0)
		weldParts(
			torso,
			bag,
			CFrame.new(side * (bodyW * 0.50 + 0.14), bodyH * 0.12, bodyLen * 0.24)
		)

		local flap = fit.BuildPouch(
			bagFolder,
			"TrailPackFlap_" .. tag,
			Vector3.new(0.38, 0.22, 0.88),
			lerpColor(bagLeather, Color3.fromRGB(88, 54, 30), 0.35)
		)
		registerAccPart(flap, 0)
		weldParts(
			torso,
			flap,
			CFrame.new(side * (bodyW * 0.50 + 0.15), bodyH * 0.34, bodyLen * 0.24)
		)

		local buckle = createPart(
			"TrailPackBuckle_" .. tag,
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
			CFrame.new(side * (bodyW * 0.50 + 0.32), bodyH * 0.22, bodyLen * 0.24)
		)
	end
	local bedroll = createPart(
		"CampBedroll",
		Vector3.new(bodyW * 0.86, 0.28, 0.30),
		Color3.fromRGB(64, 134, 88),
		Enum.Material.Fabric,
		Enum.PartType.Block,
		bagFolder
	)
	registerAccPart(bedroll, 0)
	weldParts(torso, bedroll, fit.Bedroll)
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

	local mudColor = Color3.fromRGB(98, 70, 44)
	local bodyOffsets = {
		{ 0.485, -0.22, -0.14, 0.22 },
		{ 0.485, -0.14, 0.16, 0.26 },
		{ -0.485, -0.20, -0.06, 0.24 },
		{ -0.485, -0.26, 0.20, 0.20 },
	}
	for i, o in bodyOffsets do
		local sz = o[4] * bodyW
		local spot = createPart(
			"MudBody_" .. i,
			Vector3.new(0.04, sz * 0.72, sz * 1.15),
			mudColor,
			Enum.Material.Mud,
			Enum.PartType.Block,
			mudFolder
		)
		spot.Transparency = 1
		weldParts(
			torso,
			spot,
			CFrame.new(o[1] * bodyW, o[2] * bodyH, o[3] * bodyLen)
				* CFrame.Angles(math.rad((i % 2 == 0 and 12 or -14)), 0, 0)
		)
	end

	for prefix, lowerLeg in lowerLegs do
		local legMud = createPart(
			"MudLeg_" .. prefix,
			Vector3.new(legThick * 0.68, 0.34, legThick * 0.72),
			mudColor,
			Enum.Material.Mud,
			Enum.PartType.Block,
			mudFolder
		)
		legMud.Transparency = 1
		weldParts(lowerLeg, legMud, CFrame.new(0, -0.24, 0))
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

	local wingRoot = createPart(
		prefix,
		Vector3.new(1.22, 0.22, 0.44),
		coatColor,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block,
		model
	)
	local jointOffset = CFrame.new(side * bodyW * 0.44, bodyH * 0.36, -0.14)
	local pivotInWing = CFrame.new(-side * 0.50, 0, 0)
	createMotor(prefix .. "Joint", torso, wingRoot, jointOffset, pivotInWing)

	local featherSpecs = {
		{
			x = 0.44,
			y = 0.04,
			z = 0.26,
			len = 1.44,
			w = 0.30,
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
			w = 0.32,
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
			w = 0.32,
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
			w = 0.30,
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
			w = 0.26,
			yaw = 42,
			pitch = 12,
			roll = 17,
			c = accentColor,
		},
		{
			x = 1.64,
			y = 0.18,
			z = 0.64,
			len = 1.80,
			w = 0.22,
			yaw = 49,
			pitch = 12,
			roll = 20,
			c = tipColor,
		},
		{
			x = 0.72,
			y = 0.10,
			z = 0.08,
			len = 1.26,
			w = 0.28,
			yaw = 20,
			pitch = 4,
			roll = 8,
			c = coatColor,
		},
	}
	for i, f in featherSpecs do
		local feather = createWedgePart(
			prefix .. "_Feather_" .. i,
			Vector3.new(f.w, 0.12, f.len),
			f.c,
			Enum.Material.SmoothPlastic,
			model
		)
		weldParts(
			wingRoot,
			feather,
			CFrame.new(side * f.x, f.y, f.z)
				* CFrame.Angles(math.rad(f.pitch), math.rad(side * f.yaw), math.rad(side * f.roll))
				* CFrame.Angles(0, math.pi, 0)
		)
	end
end

type Layout = {
	BodyW: number,
	BodyH: number,
	BodyLen: number,
	NeckLen: number,
	HeadW: number,
	HeadH: number,
	HeadLen: number,
	LegThick: number,
	UpperH: number,
	LowerH: number,
	PasternH: number,
	HoofH: number,
	KneeY: number,
	HipY: number,
	TorsoCenterY: number,
	HrpHalfH: number,
}

type PrimitiveBody = {
	Torso: BasePart,
	Chest: BasePart,
	Rump: BasePart,
	Neck: BasePart,
	Head: BasePart,
	TailRoot: BasePart,
	AntlerL: BasePart?,
	AntlerR: BasePart?,
	LowerLegs: { [string]: BasePart },
}

-- Simple-shape moose used when the experience does not allow runtime meshes
local function buildPrimitiveBody(
	model: Model,
	hrp: BasePart,
	breed: BreedInfo,
	coat: CoatInfo,
	antlerFinish: AntlerFinishInfo,
	layout: Layout
): PrimitiveBody
	local s = breed.Scale
	local bodyW, bodyH, bodyLen = layout.BodyW, layout.BodyH, layout.BodyLen
	local neckLen, legThick = layout.NeckLen, layout.LegThick
	local upperH, lowerH = layout.UpperH, layout.LowerH
	local pasternH, hoofH = layout.PasternH, layout.HoofH
	local kneeY, hipY, torsoCenterY = layout.KneeY, layout.HipY, layout.TorsoCenterY
	local hrpHalfH, headScale = layout.HrpHalfH, s.HeadScale
	local coatColor = rgbToColor3(coat.Color)
	local secondaryCoat = rgbToColor3(coat.SecondaryColor)
	local ruffColor = lerpColor(secondaryCoat, rgbToColor3(antlerFinish.Color), 0.22)
	local hoofColor = Color3.fromRGB(44, 36, 32)
	local shaggyColor = lerpColor(coatColor, Color3.fromRGB(236, 232, 224), 0.55)
	local eyeColor = Color3.fromRGB(24, 18, 20)
	local muzzleColor = lerpColor(coatColor, Color3.fromRGB(168, 134, 114), 0.28)
	if coat.Id == "midnight_bark" or coat.Id == "midnight_aurora" then
		muzzleColor = lerpColor(coatColor, Color3.fromRGB(98, 92, 108), 0.42)
	end

	-- Main Barrel / Torso (forward is -Z!), sculpted rounded-bevel moose body
	local torso = createPart(
		"Torso",
		Vector3.new(bodyW * 0.96, bodyH * 0.86, bodyLen * 0.56),
		coatColor,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block,
		model
	)
	local torsoLocalY = torsoCenterY - hrpHalfH
	createMotor("RootJoint", hrp, torso, CFrame.new(0, torsoLocalY, 0), CFrame.new())

	for _, side in { -1, 1 } do
		local tag = if side < 0 then "L" else "R"
		local bevel = createWedgePart(
			"RibBevel" .. tag,
			Vector3.new(bodyLen * 0.56, bodyH * 0.22, bodyW * 0.18),
			coatColor,
			Enum.Material.SmoothPlastic,
			model
		)
		weldParts(
			torso,
			bevel,
			CFrame.new(side * bodyW * 0.41, bodyH * 0.42, 0)
				* CFrame.Angles(0, if side > 0 then -math.pi * 0.5 else math.pi * 0.5, 0)
		)
	end

	-- Lower belly taper
	local underbelly = createWedgePart(
		"Underbelly",
		Vector3.new(bodyW * 0.86, bodyH * 0.24, bodyLen * 0.54),
		lerpColor(coatColor, secondaryCoat, 0.16),
		Enum.Material.SmoothPlastic,
		model
	)
	weldParts(torso, underbelly, CFrame.new(0, -bodyH * 0.44, 0) * CFrame.Angles(math.pi, 0, 0))

	-- Iconic Moose Shoulder Hump (tall broad muscular withers hump above front legs!)
	local shoulderHump = createPart(
		"ShoulderHump",
		Vector3.new(bodyW * 0.78, bodyH * 0.34, bodyLen * 0.26),
		coatColor,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block,
		model
	)
	weldParts(torso, shoulderHump, CFrame.new(0, bodyH * 0.48, -bodyLen * 0.22))

	local humpSlopeBack = createWedgePart(
		"HumpSlopeBack",
		Vector3.new(bodyW * 0.72, bodyH * 0.34, bodyLen * 0.26),
		coatColor,
		Enum.Material.SmoothPlastic,
		model
	)
	weldParts(
		torso,
		humpSlopeBack,
		CFrame.new(0, bodyH * 0.48, -bodyLen * 0.02) * CFrame.Angles(0, math.pi, 0)
	)

	local humpSlopeFront = createWedgePart(
		"HumpSlopeFront",
		Vector3.new(bodyW * 0.72, bodyH * 0.28, bodyLen * 0.18),
		coatColor,
		Enum.Material.SmoothPlastic,
		model
	)
	weldParts(torso, humpSlopeFront, CFrame.new(0, bodyH * 0.46, -bodyLen * 0.38))

	-- Muscular deep Moose Chest (-Z)
	local chest = createPart(
		"Chest",
		Vector3.new(bodyW * 0.94, bodyH * 0.88, bodyLen * 0.24),
		coatColor,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block,
		model
	)
	weldParts(torso, chest, CFrame.new(0, bodyH * 0.04, -bodyLen * 0.32))

	local chestSlope = createWedgePart(
		"ChestSlope",
		Vector3.new(bodyW * 0.84, bodyH * 0.56, bodyLen * 0.16),
		secondaryCoat,
		Enum.Material.SmoothPlastic,
		model
	)
	weldParts(
		chest,
		chestSlope,
		CFrame.new(0, -bodyH * 0.16, -bodyLen * 0.16) * CFrame.Angles(0, 0, math.pi)
	)

	-- Sloping Moose Hindquarters / Rump (+Z)
	local rump = createPart(
		"Rump",
		Vector3.new(bodyW * 0.90, bodyH * 0.82, bodyLen * 0.24),
		coatColor,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block,
		model
	)
	weldParts(torso, rump, CFrame.new(0, -bodyH * 0.01, bodyLen * 0.32))

	local croupSlope = createWedgePart(
		"CroupSlope",
		Vector3.new(bodyW * 0.84, bodyH * 0.26, bodyLen * 0.22),
		coatColor,
		Enum.Material.SmoothPlastic,
		model
	)
	weldParts(
		rump,
		croupSlope,
		CFrame.new(0, bodyH * 0.38, bodyLen * 0.04) * CFrame.Angles(0, math.pi, 0)
	)

	local hindSlope = createWedgePart(
		"HindSlope",
		Vector3.new(bodyW * 0.82, bodyH * 0.52, bodyLen * 0.16),
		coatColor,
		Enum.Material.SmoothPlastic,
		model
	)
	weldParts(
		rump,
		hindSlope,
		CFrame.new(0, -bodyH * 0.15, bodyLen * 0.17) * CFrame.Angles(math.pi, 0, 0)
	)

	-- Powerful Sturdy Moose Neck (tilted forward like a real moose!)
	local neckW = bodyW * 0.52
	local neckD = bodyW * 0.68
	local neck = createPart(
		"Neck",
		Vector3.new(neckW, neckLen * 0.68, neckD),
		coatColor,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block,
		model
	)
	local neckBaseC0 = CFrame.new(0, bodyH * 0.24, -bodyLen * 0.36)
		* CFrame.Angles(math.rad(-52), 0, 0)
	local neckBaseC1 = CFrame.new(0, -neckLen * 0.26, 0)
	createMotor("NeckJoint", torso, neck, neckBaseC0, neckBaseC1)

	local neckUpper = createPart(
		"NeckUpper",
		Vector3.new(neckW * 0.82, neckLen * 0.54, neckD * 0.78),
		coatColor,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block,
		model
	)
	weldParts(
		neck,
		neckUpper,
		CFrame.new(0, neckLen * 0.38, -neckD * 0.04) * CFrame.Angles(math.rad(-6), 0, 0)
	)

	local neckCrest = createWedgePart(
		"NeckCrest",
		Vector3.new(neckW * 0.76, neckLen * 0.76, neckD * 0.34),
		coatColor,
		Enum.Material.SmoothPlastic,
		model
	)
	weldParts(
		neck,
		neckCrest,
		CFrame.new(0, neckLen * 0.18, neckD * 0.34) * CFrame.Angles(math.rad(-6), math.pi, 0)
	)

	-- Shaggy bristly moose neck/shoulder ruff tufts
	for i = 1, 4 do
		local t = (i - 1) / 3
		local ruff = createWedgePart(
			"ShoulderRuff_" .. tostring(i),
			Vector3.new(neckW * 0.44, neckLen * 0.28, neckD * 0.34),
			ruffColor,
			Enum.Material.SmoothPlastic,
			model
		)
		weldParts(
			neck,
			ruff,
			CFrame.new(0, neckLen * (0.48 - t * 0.70), neckD * (0.38 + t * 0.08))
				* CFrame.Angles(math.rad(14), math.pi, 0)
		)
	end

	-- Iconic Moose Head with Roman Nose, Broad Overhanging Snout, and Hanging Bell (Dewlap)!
	local headW, headH, headLen = layout.HeadW, layout.HeadH, layout.HeadLen
	local head = createPart(
		"Head",
		Vector3.new(headW * 0.92, headH * 0.78, headLen * 0.42),
		coatColor,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block,
		model
	)
	local headC0 = CFrame.new(0, neckLen * 0.56, -neckD * 0.10) * CFrame.Angles(math.rad(14), 0, 0)
	local headC1 = CFrame.new(0, headH * 0.08, headLen * 0.16)
	createMotor("HeadJoint", neck, head, headC0, headC1)

	-- Cheek / Jaw
	local cheekJaw = createPart(
		"CheekJaw",
		Vector3.new(headW * 0.94, headH * 0.54, headLen * 0.34),
		coatColor,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block,
		model
	)
	weldParts(head, cheekJaw, CFrame.new(0, -headH * 0.14, headLen * 0.04))

	-- Hanging Moose Bell (Dewlap!) right beneath the throat/jaw
	local bellTop = createPart(
		"MooseBell",
		Vector3.new(headW * 0.26, headH * 0.46, headLen * 0.18),
		secondaryCoat,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block,
		model
	)
	weldParts(
		neck,
		bellTop,
		CFrame.new(0, neckLen * 0.24, -neckD * 0.48) * CFrame.Angles(math.rad(52), 0, 0)
	)
	local bellTip = createWedgePart(
		"MooseBellTip",
		Vector3.new(headW * 0.22, headH * 0.38, headLen * 0.16),
		ruffColor,
		Enum.Material.SmoothPlastic,
		model
	)
	weldParts(bellTop, bellTip, CFrame.new(0, -headH * 0.38, 0) * CFrame.Angles(math.pi, 0, 0))

	-- Long sloped moose nasal bridge
	local nasalBridge = createWedgePart(
		"NasalBridge",
		Vector3.new(headW * 0.74, headH * 0.48, headLen * 0.58),
		coatColor,
		Enum.Material.SmoothPlastic,
		model
	)
	weldParts(head, nasalBridge, CFrame.new(0, headH * 0.08, -headLen * 0.38))

	-- Iconic Broad Bulbous Moose Snout / Muzzle (named "Muzzle" for LeadAttachment)
	local muzzle = createPart(
		"Muzzle",
		Vector3.new(headW * 0.78, headH * 0.56, headLen * 0.42),
		muzzleColor,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block,
		model
	)
	weldParts(head, muzzle, CFrame.new(0, -headH * 0.14, -headLen * 0.54))

	-- Overhanging bulbous upper moose nose dome
	local snoutDome = createWedgePart(
		"SnoutDome",
		Vector3.new(headW * 0.74, headH * 0.28, headLen * 0.38),
		muzzleColor,
		Enum.Material.SmoothPlastic,
		model
	)
	weldParts(muzzle, snoutDome, CFrame.new(0, headH * 0.32, -headLen * 0.04))

	local snoutLip = createWedgePart(
		"SnoutOverhang",
		Vector3.new(headW * 0.72, headH * 0.26, headLen * 0.18),
		muzzleColor,
		Enum.Material.SmoothPlastic,
		model
	)
	weldParts(
		muzzle,
		snoutLip,
		CFrame.new(0, -headH * 0.08, -headLen * 0.25) * CFrame.Angles(0, 0, math.pi)
	)

	local chin = createWedgePart(
		"Chin",
		Vector3.new(headW * 0.56, headH * 0.18, headLen * 0.30),
		muzzleColor,
		Enum.Material.SmoothPlastic,
		model
	)
	weldParts(muzzle, chin, CFrame.new(0, -headH * 0.30, 0.06) * CFrame.Angles(math.pi, 0, 0))

	-- Halter chin attachment for lead rope Beam
	local leadAtt = Instance.new("Attachment")
	leadAtt.Name = "LeadAttachment"
	leadAtt.Position = Vector3.new(0, -headH * 0.30, -headLen * 0.06)
	leadAtt.Axis = Vector3.new(0, -1, 0)
	leadAtt.Parent = muzzle

	-- Wide moose nostrils on outer bulbous snout
	for _, side in { -1, 1 } do
		local nostril = createPart(
			if side < 0 then "LeftNostril" else "RightNostril",
			Vector3.new(0.06 * headScale, 0.14 * headScale, 0.18 * headScale),
			Color3.fromRGB(38, 28, 30),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Block,
			model
		)
		weldParts(
			muzzle,
			nostril,
			CFrame.new(side * headW * 0.38, headH * 0.04, -headLen * 0.12)
				* CFrame.Angles(math.rad(-10), math.rad(side * 12), 0)
		)
	end

	-- Expressive glossy dark eyes with friendly brow ridge
	for _, side in { -1, 1 } do
		local name = if side < 0 then "LeftEye" else "RightEye"
		local eye = createPart(
			name,
			Vector3.new(0.09 * headScale, 0.19 * headScale, 0.22 * headScale),
			eyeColor,
			Enum.Material.Glass,
			Enum.PartType.Block,
			model
		)
		weldParts(
			head,
			eye,
			CFrame.new(side * headW * 0.44, headH * 0.12, -headLen * 0.12)
				* CFrame.Angles(math.rad(-8), 0, 0)
		)

		local shine = createPart(
			name .. "Shine",
			Vector3.new(0.04 * headScale, 0.05 * headScale, 0.06 * headScale),
			Color3.fromRGB(255, 255, 255),
			Enum.Material.Neon,
			Enum.PartType.Block,
			model
		)
		weldParts(
			eye,
			shine,
			CFrame.new(side * 0.03 * headScale, 0.04 * headScale, -0.05 * headScale)
		)

		local brow = createWedgePart(
			name .. "Brow",
			Vector3.new(0.11 * headScale, 0.09 * headScale, 0.26 * headScale),
			coatColor,
			Enum.Material.SmoothPlastic,
			model
		)
		weldParts(head, brow, CFrame.new(side * headW * 0.42, headH * 0.25, -headLen * 0.12))
	end

	-- Large expressive flared Moose Ears (WedgeParts)
	for _, side in { -1, 1 } do
		local earName = if side < 0 then "LeftEar" else "RightEar"
		local ear = createWedgePart(
			earName,
			Vector3.new(0.20 * headScale, 0.78 * headScale, 0.30 * headScale),
			coatColor,
			Enum.Material.SmoothPlastic,
			model
		)
		createMotor(
			earName .. "Joint",
			head,
			ear,
			CFrame.new(side * headW * 0.36, headH * 0.34, headLen * 0.12)
				* CFrame.Angles(math.rad(-14), 0, math.rad(side * -34)),
			CFrame.new(0, -0.32 * headScale, 0)
		)

		local innerEar = createWedgePart(
			earName .. "Inner",
			Vector3.new(0.10 * headScale, 0.52 * headScale, 0.12 * headScale),
			Color3.fromRGB(224, 178, 170),
			Enum.Material.SmoothPlastic,
			model
		)
		weldParts(ear, innerEar, CFrame.new(0, -0.04 * headScale, -0.08 * headScale))
	end

	-- Iconic Sculpted Moose Antlers!
	local leftAntler, rightAntler =
		buildAntlers(model, head, breed, antlerFinish, headW, headH, headLen, headScale)

	-- Cute Short Fluffy Moose Tail (+Z rear)
	local tailRoot = createPart(
		"TailRoot",
		Vector3.new(0.30, 0.44, 0.26),
		coatColor,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Block,
		model
	)
	createMotor(
		"TailJoint",
		torso,
		tailRoot,
		CFrame.new(0, bodyH * 0.16, bodyLen * 0.44) * CFrame.Angles(math.rad(-22), 0, 0),
		CFrame.new(0, 0.18, 0)
	)

	local tailTip = createWedgePart(
		"TailTuft",
		Vector3.new(0.32, 0.42, 0.28),
		ruffColor,
		Enum.Material.SmoothPlastic,
		model
	)
	weldParts(tailRoot, tailTip, CFrame.new(0, -0.34, 0.06) * CFrame.Angles(math.pi, 0, 0))

	-- 4 Tall Athletic Moose Legs (FL, FR, BL, BR) with Cloven Hooves
	local legX = bodyW * 0.34
	local frontZ = -bodyLen * 0.30
	local backZ = bodyLen * 0.30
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
		local upperW = if isBack then legThick * 1.24 else legThick * 1.08
		local upperD = if isBack then legThick * 1.42 else legThick * 1.16
		local upper = createPart(
			spec.Prefix .. "_UpperLeg",
			Vector3.new(upperW, upperH, upperD),
			coatColor,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Block,
			model
		)
		createMotor(
			spec.Prefix .. "_Hip",
			torso,
			upper,
			CFrame.new(spec.x, hipOffsetY, spec.z),
			CFrame.new(0, upperH * 0.42, 0)
		)

		local muscleSlope = createWedgePart(
			spec.Prefix .. (if isBack then "_ThighSlope" else "_ShoulderSlope"),
			Vector3.new(upperW * 0.94, upperH * 0.72, legThick * 0.56),
			coatColor,
			Enum.Material.SmoothPlastic,
			model
		)
		if isBack then
			weldParts(
				upper,
				muscleSlope,
				CFrame.new(0, upperH * 0.08, upperD * 0.46) * CFrame.Angles(math.pi, 0, 0)
			)
		else
			weldParts(
				upper,
				muscleSlope,
				CFrame.new(0, upperH * 0.14, -upperD * 0.36) * CFrame.Angles(0, 0, math.pi)
			)
		end

		local kneeCap = createPart(
			spec.Prefix .. "_KneeCap",
			Vector3.new(legThick * 0.80, legThick * 0.72, legThick * 0.84),
			lerpColor(coatColor, secondaryCoat, 0.16),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Block,
			model
		)
		weldParts(upper, kneeCap, CFrame.new(0, -upperH * 0.44, if isBack then 0.04 else -0.02))

		-- Tall slender moose lower leg (naturally slightly lighter like real moose legs!)
		local lower = createPart(
			spec.Prefix .. "_LowerLeg",
			Vector3.new(legThick * 0.60, lowerH, legThick * 0.64),
			lerpColor(coatColor, Color3.fromRGB(218, 206, 188), 0.24),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Block,
			model
		)
		createMotor(
			spec.Prefix .. "_Knee",
			upper,
			lower,
			CFrame.new(0, -upperH * 0.44, 0),
			CFrame.new(0, lowerH * 0.46, 0)
		)
		lowerLegs[spec.Prefix] = lower

		local fetlock = createPart(
			spec.Prefix .. "_Fetlock",
			Vector3.new(legThick * 0.66, legThick * 0.50, legThick * 0.70),
			lerpColor(coatColor, secondaryCoat, 0.22),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Block,
			model
		)
		weldParts(lower, fetlock, CFrame.new(0, -lowerH * 0.46, 0))

		local lowerRestCenterY = kneeY - lowerH * 0.46
		local pastern = createPart(
			spec.Prefix .. "_Pastern",
			Vector3.new(legThick * 0.54, pasternH * 1.15, legThick * 0.56),
			lerpColor(coatColor, secondaryCoat, 0.26),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Block,
			model
		)
		weldParts(
			lower,
			pastern,
			CFrame.new(0, -lowerH * 0.48 - pasternH * 0.38, -0.08)
				* CFrame.Angles(math.rad(-22), 0, 0)
		)

		-- Cloven Two-Toed Moose Hoof resting flat at exact ground Y = 0
		local hoofLocalOffsetY = (hoofH * 0.5) - lowerRestCenterY
		local hoof = createPart(
			spec.Prefix .. "_Hoof",
			Vector3.new(legThick * 0.88, hoofH, legThick * 0.76),
			hoofColor,
			Enum.Material.Slate,
			Enum.PartType.Block,
			model
		)
		weldParts(lower, hoof, CFrame.new(0, hoofLocalOffsetY, -0.10))

		for _, toeSide in { -1, 1 } do
			local toe = createWedgePart(
				spec.Prefix .. "_ClovenToe" .. (if toeSide < 0 then "L" else "R"),
				Vector3.new(legThick * 0.38, hoofH, legThick * 0.46),
				hoofColor,
				Enum.Material.Slate,
				model
			)
			weldParts(hoof, toe, CFrame.new(toeSide * legThick * 0.23, 0, -legThick * 0.56))
		end

		-- Optional winter shaggy leg tufts (Alaskan Giant, Shiras, Calf, King Moose)
		if s.ShaggyHooves then
			local tuft = createWedgePart(
				spec.Prefix .. "_ShaggyTuft",
				Vector3.new(legThick * 0.86, hoofH * 2.0, legThick * 0.58),
				shaggyColor,
				Enum.Material.SmoothPlastic,
				model
			)
			weldParts(
				lower,
				tuft,
				CFrame.new(0, hoofLocalOffsetY + hoofH * 0.82, 0.14) * CFrame.Angles(0, math.pi, 0)
			)

			for _, fSide in { -1, 1 } do
				local sideTuft = createWedgePart(
					spec.Prefix .. "_ShaggySide" .. (if fSide < 0 then "L" else "R"),
					Vector3.new(0.10, hoofH * 1.55, legThick * 0.52),
					shaggyColor,
					Enum.Material.SmoothPlastic,
					model
				)
				weldParts(
					lower,
					sideTuft,
					CFrame.new(fSide * legThick * 0.42, hoofLocalOffsetY + hoofH * 0.62, 0.04)
						* CFrame.Angles(0, math.pi, math.rad(fSide * 10))
				)
			end
		end
	end

	return {
		Torso = torso,
		Chest = chest,
		Rump = rump,
		Neck = neck,
		Head = head,
		TailRoot = tailRoot,
		AntlerL = leftAntler,
		AntlerR = rightAntler,
		LowerLegs = lowerLegs,
	}
end

-- Royal Golden Crown for Caleb's King Moose!
local function buildRoyalCrown(
	model: Model,
	head: BasePart,
	headW: number,
	headScale: number,
	offset: CFrame
)
	local crownBand = createPart(
		"CalebCrownBand",
		Vector3.new(headW * 0.62, 0.13 * headScale, headW * 0.58),
		Color3.fromRGB(252, 208, 78),
		Enum.Material.Metal,
		Enum.PartType.Block,
		model
	)
	weldParts(head, crownBand, offset)

	local peakOffsets = {
		{ x = -headW * 0.21, y = 0.16 * headScale, z = -headW * 0.18, h = 0.26 },
		{ x = 0, y = 0.21 * headScale, z = -headW * 0.22, h = 0.36 },
		{ x = headW * 0.21, y = 0.16 * headScale, z = -headW * 0.18, h = 0.26 },
	}
	for i, peakOffset in peakOffsets do
		local peak = createWedgePart(
			"CalebCrownPeak_" .. tostring(i),
			Vector3.new(0.13 * headScale, peakOffset.h * headScale, 0.13 * headScale),
			Color3.fromRGB(255, 224, 108),
			Enum.Material.Metal,
			model
		)
		weldParts(crownBand, peak, CFrame.new(peakOffset.x, peakOffset.y, peakOffset.z))
	end

	local crownGem = createPart(
		"CalebCrownGem",
		Vector3.new(0.13 * headScale, 0.13 * headScale, 0.09 * headScale),
		Color3.fromRGB(110, 246, 204),
		Enum.Material.Neon,
		Enum.PartType.Block,
		model
	)
	weldParts(
		crownBand,
		crownGem,
		CFrame.new(0, 0.07 * headScale, -headW * 0.30) * CFrame.Angles(0, 0, math.rad(45))
	)

	local gemLight = Instance.new("PointLight")
	gemLight.Name = "CrownGemGlow"
	gemLight.Color = Color3.fromRGB(124, 248, 210)
	gemLight.Brightness = 0.7
	gemLight.Range = 7
	gemLight.Shadows = false
	gemLight.Parent = crownGem
end

local function buildProceduralModel(
	breed: BreedInfo,
	coat: CoatInfo,
	marking: MarkingInfo,
	antlerFinish: AntlerFinishInfo,
	spawnCFrame: CFrame,
	modelName: string,
	includeGameplayRig: boolean
): (Model, BasePart, BasePart, BasePart, number, number)
	local s = breed.Scale
	local bodyLen = 4.25 * s.BodyLength
	local bodyH = 1.72 * s.BodyHeight
	local bodyW = 1.66 * s.BodyWidth
	local legLen = 3.05 * s.LegLength -- Moose have signature tall legs!
	local legThick = 0.40 * s.LegThickness
	local neckLen = 1.68 * s.NeckLength -- Sturdy moose neck
	local headScale = s.HeadScale

	local hoofH = math.max(0.28, legLen * 0.10)
	local pasternH = legLen * 0.10
	local lowerH = legLen * 0.38
	local upperH = legLen * 0.44

	-- Bottom-up vertical layout guarantees hooves rest exactly at ground Y = 0
	local kneeY = hoofH + pasternH * 0.88 + lowerH * 0.90
	local hipY = kneeY + upperH * 0.86
	local torsoCenterY = hipY + bodyH * 0.24
	local hrpHeight = torsoCenterY + bodyH * 0.62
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
	local headW = 0.90 * headScale
	local headH = 0.92 * headScale
	local headLen = 2.08 * headScale
	local isShimmering = marking.Id == "aurora_shimmer"
	local wingBaseColor = if breed.Id == "aurora_moose"
		then lerpColor(coatColor, Color3.fromRGB(122, 224, 212), 0.45)
		else lerpColor(coatColor, Color3.fromRGB(244, 250, 255), 0.55)
	local wingAccent = if breed.Id == "aurora_moose"
		then Color3.fromRGB(186, 226, 255)
		else Color3.fromRGB(234, 246, 255)

	local torso: BasePart
	local neck: BasePart
	local head: BasePart
	local tailRoot: BasePart
	local leftAntler: BasePart?
	local rightAntler: BasePart?
	local accessoryFit: AccessoryFit
	local royalCrownOffset: CFrame

	if MooseSculpt.IsAvailable() then
		local scales =
			MooseSculpt.ComputeScales(bodyW, bodyH, bodyLen, neckLen, headScale, legThick, hipY)
		local body = MooseSculpt.BuildBody(
			model,
			hrp,
			torsoCenterY - hrpHalfH,
			hipY - torsoCenterY,
			scales,
			{
				Coat = coatColor,
				-- Moose legs are noticeably paler than the body
				Points = lerpColor(coatColor, Color3.fromRGB(206, 194, 176), 0.34),
				Muzzle = lerpColor(coatColor, Color3.fromRGB(112, 92, 82), 0.40),
				Ruff = lerpColor(coatColor, secondaryCoat, 0.55),
				Shaggy = lerpColor(coatColor, Color3.fromRGB(236, 232, 224), 0.55),
			},
			s.ShaggyHooves
		)
		local isRoyal = breed.AntlerStyle == "royal_crown"
		local glowColor: Color3? = nil
		if breed.HasGlowingAntlers then
			glowColor = if isRoyal
				then Color3.fromRGB(255, 220, 118)
				elseif breed.Id == "aurora_moose" then Color3.fromRGB(168, 224, 255)
				else Color3.fromRGB(142, 246, 214)
		end
		MooseSculpt.BuildAntlers(
			model,
			body,
			breed.AntlerStyle,
			s.AntlerScale * headScale,
			function(index: number, count: number): (Color3, Enum.Material)
				return getAntlerSegmentStyle(antlerFinish, breed, index, count)
			end,
			glowColor,
			if isRoyal then 1.0 else 0.8,
			if isRoyal then 9.5 else 7.5
		)
		torso, neck, head, tailRoot = body.Torso, body.Neck, body.Head, body.TailRoot
		leftAntler, rightAntler = body.AntlerL, body.AntlerR

		if breed.HasWings then
			local tipColor = lerpColor(wingBaseColor, Color3.fromRGB(255, 252, 248), 0.72)
			for _, side in { -1, 1 } do
				MooseSculpt.BuildWing(
					model,
					torso,
					side,
					scales,
					wingBaseColor,
					tipColor,
					wingAccent
				)
			end
		end
		MooseSculpt.BuildMarkings(
			model,
			body,
			scales,
			marking.Id,
			coatColor,
			rgbToColor3(marking.AccentColor)
		)
		if includeGameplayRig then
			MooseSculpt.BuildTack(
				model,
				body,
				scales,
				rgbToColor3(MooseCatalog.TackColorsById.saddle_brown.Color),
				rgbToColor3(MooseCatalog.TackColorsById.ebony.Color),
				rgbToColor3(MooseCatalog.TackColorsById.saddle_brown.Color)
			)
			MooseSculpt.BuildMud(model, body, scales)
		end
		accessoryFit = MooseSculpt.ComputeAccessoryFit(body, scales)
		royalCrownOffset = CFrame.new(Vector3.new(0, 0.37, 0.06) * headScale)
			* CFrame.Angles(math.rad(14), 0, 0)
	else
		local body = buildPrimitiveBody(model, hrp, breed, coat, antlerFinish, {
			BodyW = bodyW,
			BodyH = bodyH,
			BodyLen = bodyLen,
			NeckLen = neckLen,
			HeadW = headW,
			HeadH = headH,
			HeadLen = headLen,
			LegThick = legThick,
			UpperH = upperH,
			LowerH = lowerH,
			PasternH = pasternH,
			HoofH = hoofH,
			KneeY = kneeY,
			HipY = hipY,
			TorsoCenterY = torsoCenterY,
			HrpHalfH = hrpHalfH,
		})
		torso, neck, head, tailRoot = body.Torso, body.Neck, body.Head, body.TailRoot
		leftAntler, rightAntler = body.AntlerL, body.AntlerR

		if breed.HasWings then
			for _, side in { -1, 1 } do
				buildWing(
					model,
					torso,
					side,
					wingBaseColor,
					wingAccent,
					breed.Category == "Magical",
					bodyW,
					bodyH
				)
			end
		end
		buildMarkings(
			model,
			marking,
			coat,
			torso,
			body.Chest,
			body.Rump,
			neck,
			head,
			body.LowerLegs,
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
			buildTack(
				model,
				torso,
				neck,
				head,
				bodyW,
				bodyH,
				bodyLen,
				neckLen,
				headLen,
				headW,
				headH
			)
			buildMudSpots(model, torso, body.LowerLegs, bodyW, bodyH, bodyLen, legThick)
		end
		accessoryFit = {
			TailBow = CFrame.new(0, -0.02, 0.16),
			Garland = CFrame.new(0, headH * 0.40, -headLen * 0.12),
			GarlandWidth = headW * 1.02,
			Pendant = CFrame.new(0, -neckLen * 0.18, -bodyW * 0.38),
			Bedroll = CFrame.new(0, bodyH * 0.52, bodyLen * 0.28),
			BuildCollar = function(parent: Instance, color: Color3): BasePart
				local collar = createPart(
					"AuroraCollar",
					Vector3.new(bodyW * 0.56, 0.18, bodyW * 0.68),
					color,
					Enum.Material.Neon,
					Enum.PartType.Block,
					parent
				)
				weldParts(neck, collar, CFrame.new(0, -neckLen * 0.12, 0))
				return collar
			end,
			BuildPouch = function(
				parent: Instance,
				name: string,
				size: Vector3,
				color: Color3
			): BasePart
				return createPart(
					name,
					size,
					color,
					Enum.Material.Leather,
					Enum.PartType.Block,
					parent
				)
			end,
		}
		royalCrownOffset = CFrame.new(0, headH * 0.44, -headLen * 0.06)
			* CFrame.Angles(math.rad(-6), 0, 0)
	end

	if breed.HasRoyalCrown then
		buildRoyalCrown(model, head, headW, headScale, royalCrownOffset)
	end

	if includeGameplayRig then
		buildAccessories(
			model,
			torso,
			neck,
			head,
			tailRoot,
			leftAntler,
			rightAntler,
			bodyW,
			bodyH,
			bodyLen,
			headScale,
			accessoryFit
		)
		ensurePhysicsRig(model, hrp, bodyH * 0.56, torso)
	end
	if includeGameplayRig or breed.SparkleAura or isShimmering then
		ensureEmitters(hrp, breed, isShimmering, hrpHalfH, bodyLen)
	end

	return model, hrp, torso, head, hrpHalfH, headScale
end

function MooseBuilder.ApplyTack(model: Model, tackData: TackData?)
	if not model or not tackData then
		return
	end

	local saddleEntry = MooseCatalog.TackColorsById[tackData.SaddleColorId]
		or MooseCatalog.TackColorsById[Config.DEFAULT_TACK.SaddleColorId]
	local blanketEntry = MooseCatalog.TackColorsById[tackData.BlanketColorId]
		or MooseCatalog.TackColorsById[Config.DEFAULT_TACK.BlanketColorId]
	local bridleEntry = MooseCatalog.TackColorsById[tackData.BridleColorId]
		or MooseCatalog.TackColorsById[Config.DEFAULT_TACK.BridleColorId]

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

function MooseBuilder.ApplyCareVisuals(model: Model, stats: MooseStats?)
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
		local isAurora = model:GetAttribute("MarkingId") == "aurora_shimmer"
		local isClean = stats.Cleanliness >= 85
		sparkleEmitter.Enabled = isClean or isMagical or isAurora
		sparkleEmitter.Rate = if isClean and isMagical then 8 elseif isClean then 5 else 3
	end
end

function MooseBuilder.UpdateOverhead(model: Model, mooseData: MooseData)
	local gui = model:FindFirstChild("NameTag")
	if not (gui and gui:IsA("BillboardGui")) then
		return
	end

	local card = gui:FindFirstChild("Card")
	if not card then
		return
	end

	local nameLabel = card:FindFirstChild("MooseName")
	if nameLabel and nameLabel:IsA("TextLabel") then
		nameLabel.Text = mooseData.Name
	end

	local statusLabel = card:FindFirstChild("StatusText")
	if statusLabel and statusLabel:IsA("TextLabel") then
		local mood = CareLogic.GetMood(mooseData.Stats)
		local style = MOOD_STYLE[mood] or MOOD_STYLE.Content
		local bondLevel = mooseData.Stats.BondLevel
		statusLabel.Text = string.format("%s %d  %s", Icons.Bond, bondLevel, style.Icon)
		statusLabel.TextColor3 = style.Color
	end
end

function MooseBuilder.SyncAttributes(model: Model, mooseData: MooseData)
	local breed = getBreed(mooseData.BreedId)
	local stats = mooseData.Stats

	model:SetAttribute("MooseId", mooseData.Id)
	model:SetAttribute("MooseName", mooseData.Name)
	model:SetAttribute("BreedId", mooseData.BreedId)
	model:SetAttribute("CoatId", mooseData.CoatId)
	model:SetAttribute("MarkingId", mooseData.MarkingId)
	model:SetAttribute("AntlerId", mooseData.AntlerId)
	model:SetAttribute("Location", mooseData.Location)
	model:SetAttribute("StallIndex", mooseData.StallIndex)
	model:SetAttribute("Hunger", stats.Hunger)
	model:SetAttribute("Cleanliness", stats.Cleanliness)
	model:SetAttribute("Thirst", stats.Thirst)
	model:SetAttribute("Happiness", stats.Happiness)
	model:SetAttribute("BondLevel", stats.BondLevel)
	model:SetAttribute("BondXP", stats.BondXP)
	model:SetAttribute("HoofBuffUntil", stats.HoofBuffUntil)
	model:SetAttribute("CanGlide", breed.CanGlide)
	model:SetAttribute("IsMagical", breed.Category == "Magical")
	model:SetAttribute("HasGlowingAntlers", breed.HasGlowingAntlers)
	model:SetAttribute("HasRoyalCrown", breed.HasRoyalCrown)
	model:SetAttribute("HasWings", breed.HasWings)
	model:SetAttribute("OwnerOnly", breed.OwnerOnly == true)
	-- Store base breed top speed; RidingController applies care and hoof modifiers once.
	model:SetAttribute("MaxSpeed", breed.Stats.TopSpeed)
	model:SetAttribute("StaminaMax", breed.Stats.Stamina)
	model:SetAttribute("JumpPower", breed.Stats.JumpPower)
end

function MooseBuilder.BuildMoose(
	mooseData: MooseData,
	ownerUserId: number,
	spawnCFrame: CFrame
): Model
	local breed = getBreed(mooseData.BreedId)
	local coat = getCoat(mooseData.CoatId)
	local marking = getMarking(mooseData.MarkingId)
	local antlerFinish = getAntlerFinish(mooseData.AntlerId)

	local mooseFolder = getMooseFolder()
	local modelName = "Moose_" .. mooseData.Id

	-- Optional Studio mesh override hook
	local customFolder = ReplicatedStorage:FindFirstChild("CustomMoose")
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
				fallback.Size = Vector3.new(2.2, 4.4, 4.4)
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
		local bodyLen = 4.25 * breed.Scale.BodyLength
		torso = (model:FindFirstChild("Torso") :: BasePart?) or hrp
		head = (model:FindFirstChild("Head") :: BasePart?) or torso
		ensurePhysicsRig(model, hrp, bodyH * 0.60, torso)
		ensureEmitters(hrp, breed, marking.Id == "aurora_shimmer", hrp.Size.Y * 0.5, bodyLen)
		model:PivotTo(spawnCFrame * CFrame.new(0, hrp.Size.Y * 0.5, 0))
		overheadOffsetY = 3.2 * breed.Scale.HeadScale + 0.8
	else
		local builtModel, builtHrp, builtTorso, builtHead, _, headScale =
			buildProceduralModel(breed, coat, marking, antlerFinish, spawnCFrame, modelName, true)
		model = builtModel
		hrp = builtHrp
		torso = builtTorso
		head = builtHead
		overheadOffsetY = 2.4 * headScale + (breed.Scale.AntlerScale * 1.15)
	end

	model:SetAttribute("OwnerUserId", ownerUserId)
	model:SetAttribute("RiderUserId", 0)
	model:SetAttribute("LeaderUserId", 0)
	model:SetAttribute("AnimState", "Idle")

	MooseBuilder.SyncAttributes(model, mooseData)
	MooseBuilder.ApplyTack(model, mooseData.Tack)
	MooseBuilder.ApplyCareVisuals(model, mooseData.Stats)

	createOverheadGui(model, head, overheadOffsetY)
	MooseBuilder.UpdateOverhead(model, mooseData)

	model.Parent = mooseFolder
	return model
end

function MooseBuilder.BuildPreviewMoose(
	breedId: string,
	coatId: string,
	markingId: string,
	antlerId: string,
	spawnCFrame: CFrame,
	parent: Instance?
): Model
	local breed = getBreed(breedId)
	local coat = getCoat(coatId)
	local marking = getMarking(markingId)
	local antlerFinish = getAntlerFinish(antlerId)

	local model = buildProceduralModel(
		breed,
		coat,
		marking,
		antlerFinish,
		spawnCFrame,
		"PreviewMoose_" .. breed.Id,
		false
	)
	model:SetAttribute("BreedId", breed.Id)
	model:SetAttribute("AnimState", "Idle")
	model:SetAttribute("IsPreview", true)
	model.Parent = parent or getMooseFolder()
	return model
end

return MooseBuilder
