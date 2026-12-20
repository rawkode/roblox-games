--!strict

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Icons = require(ReplicatedStorage.Shared.Icons)
local MooseCatalog = require(ReplicatedStorage.Shared.MooseCatalog)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SoundConfig = require(script.Parent.SoundConfig)

type RemoteMap = Remotes.RemoteMap

export type CareFXPayload = {
	MooseId: string,
	Action: string,
	TreatId: string?,
	CoinsEarned: number?,
	BondGained: number?,
	LeveledUp: boolean?,
	NewBondLevel: number?,
	PlayerUserId: number?,
	Position: { number }?,
}

local CareFXController = {}

local initialized = false

local ACTION_ICONS: { [string]: string } = {
	Brush = Icons.Brush .. Icons.Magic,
	Hooves = Icons.Hooves .. Icons.Speed,
	Water = Icons.Water,
	Pet = Icons.Pet,
	Feed = Icons.Feed,
	Hurdle = Icons.Jump .. Icons.Party,
	Adopt = Icons.Moose .. Icons.Party,
	Whistle = Icons.Moose .. Icons.Speed,
	Muck = Icons.Clean .. Icons.Magic,
	CircuitComplete = Icons.Party,
}

local ACTION_COLORS: { [string]: Color3 } = {
	Brush = Color3.fromRGB(255, 232, 148),
	Hooves = Color3.fromRGB(242, 200, 112),
	Water = Color3.fromRGB(132, 212, 255),
	Pet = Color3.fromRGB(255, 174, 152),
	Feed = Color3.fromRGB(168, 236, 174),
	Hurdle = Color3.fromRGB(255, 224, 102),
	Adopt = Color3.fromRGB(178, 238, 224),
	Whistle = Color3.fromRGB(182, 228, 255),
	Muck = Color3.fromRGB(168, 218, 92),
	CircuitComplete = Color3.fromRGB(255, 224, 102),
}

local function findMooseModel(mooseId: string?): Model?
	if not mooseId or mooseId == "" then
		return nil
	end
	local mooseFolder = Workspace:FindFirstChild("Moose")
	if not mooseFolder then
		return nil
	end
	local model = mooseFolder:FindFirstChild("Moose_" .. mooseId)
	if model and model:IsA("Model") then
		return model
	end
	return nil
end

local function emitExisting(moose: Model, emitterName: string, count: number)
	local found = moose:FindFirstChild(emitterName, true)
	if found and found:IsA("ParticleEmitter") then
		found:Emit(count)
	end
end

local function spawnBurst(
	parentPart: BasePart,
	offset: Vector3,
	colorStart: Color3,
	colorEnd: Color3,
	sizeStart: number,
	speedMin: number,
	speedMax: number,
	count: number,
	acceleration: Vector3
)
	local attachment = Instance.new("Attachment")
	attachment.Name = "TempCareFXAttachment"
	attachment.Position = offset
	attachment.Parent = parentPart

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "TempCareFXEmitter"
	emitter.Enabled = false
	emitter.Color = ColorSequence.new(colorStart, colorEnd)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, sizeStart),
		NumberSequenceKeypoint.new(0.7, sizeStart * 0.75),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(0.75, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.55, 1.05)
	emitter.Speed = NumberRange.new(speedMin, speedMax)
	emitter.SpreadAngle = Vector2.new(70, 70)
	emitter.Acceleration = acceleration
	emitter.LightEmission = 0.65
	emitter.Rate = 0
	emitter.Parent = attachment

	emitter:Emit(count)
	Debris:AddItem(attachment, 1.8)
end

local function spawnFloatingPopup(
	adornee: BasePart,
	iconText: string,
	subText: string?,
	accentColor: Color3,
	startHeight: number
)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "CarePopup"
	billboard.Adornee = adornee
	billboard.Size = UDim2.fromOffset(220, if subText and subText ~= "" then 78 else 52)
	billboard.StudsOffset = Vector3.new(0, startHeight, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 85
	billboard.Parent = adornee

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 48)
	title.Font = Enum.Font.FredokaOne
	title.Text = iconText
	title.TextSize = 40
	title.TextColor3 = accentColor
	title.TextStrokeColor3 = Color3.fromRGB(62, 42, 30)
	title.TextStrokeTransparency = 0.25
	title.Parent = billboard

	local subLabel: TextLabel? = nil
	if subText and subText ~= "" then
		local sub = Instance.new("TextLabel")
		sub.Name = "SubText"
		sub.BackgroundTransparency = 1
		sub.Position = UDim2.fromOffset(0, 48)
		sub.Size = UDim2.new(1, 0, 0, 22)
		sub.Font = Enum.Font.GothamBold
		sub.Text = subText
		sub.TextSize = 20
		sub.TextColor3 = Color3.fromRGB(255, 248, 238)
		sub.TextStrokeColor3 = Color3.fromRGB(62, 42, 30)
		sub.TextStrokeTransparency = 0.3
		sub.Parent = billboard
		subLabel = sub
	end

	local riseTween = TweenService:Create(
		billboard,
		TweenInfo.new(1.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ StudsOffset = Vector3.new(0, startHeight + 3.4, 0) }
	)
	riseTween:Play()

	task.delay(0.65, function()
		if not billboard.Parent then
			return
		end
		local fadeInfo = TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(title, fadeInfo, {
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}):Play()
		if subLabel then
			TweenService:Create(subLabel, fadeInfo, {
				TextTransparency = 1,
				TextStrokeTransparency = 1,
			}):Play()
		end
	end)

	Debris:AddItem(billboard, 1.65)
end

local function handleCareFX(payload: any)
	if typeof(payload) ~= "table" then
		return
	end

	local fx = payload :: CareFXPayload
	local action = if typeof(fx.Action) == "string" then fx.Action else ""
	if action ~= "" then
		SoundConfig.Play(action)
	end
	if fx.LeveledUp then
		SoundConfig.Play("LevelUp")
	end

	local moose = findMooseModel(fx.MooseId)

	-- Handle Muck FX even if the stall is empty or moose is out in the paddock
	if action == "Muck" then
		local anchorPart: BasePart? = nil
		if type(fx.Position) == "table" and #fx.Position >= 3 then
			local tempAnchor = Instance.new("Part")
			tempAnchor.Name = "TempMuckFXAnchor"
			tempAnchor.Size = Vector3.new(1, 1, 1)
			tempAnchor.Transparency = 1
			tempAnchor.CanCollide = false
			tempAnchor.Anchored = true
			tempAnchor.Position = Vector3.new(fx.Position[1], fx.Position[2], fx.Position[3])
			tempAnchor.Parent = Workspace
			Debris:AddItem(tempAnchor, 2.5)
			anchorPart = tempAnchor
		elseif moose then
			local mRoot = moose:FindFirstChild("HumanoidRootPart")
			anchorPart = if mRoot and mRoot:IsA("BasePart")
				then mRoot
				else moose.PrimaryPart or moose:FindFirstChildWhichIsA("BasePart")
		end

		if anchorPart then
			local muckAnchor = anchorPart
			-- Burst 1: yucky brown-green splat
			spawnBurst(
				muckAnchor,
				Vector3.new(0, 0.3, 0),
				Color3.fromRGB(118, 84, 42),
				Color3.fromRGB(146, 194, 68),
				0.55,
				5,
				12,
				26,
				Vector3.new(0, -14, 0)
			)
			-- Burst 2: fresh pine-clean sparkle
			task.delay(0.25, function()
				if muckAnchor.Parent then
					spawnBurst(
						muckAnchor,
						Vector3.new(0, 0.8, 0),
						Color3.fromRGB(255, 244, 152),
						Color3.fromRGB(154, 232, 186),
						0.42,
						4,
						9,
						20,
						Vector3.new(0, 3.5, 0)
					)
				end
			end)

			local rewardParts: { string } = {}
			if typeof(fx.CoinsEarned) == "number" and fx.CoinsEarned > 0 then
				table.insert(rewardParts, "+" .. tostring(fx.CoinsEarned) .. Icons.Coin)
			end
			if typeof(fx.BondGained) == "number" and fx.BondGained > 0 then
				table.insert(rewardParts, "+" .. tostring(fx.BondGained) .. Icons.Bond)
			end
			spawnFloatingPopup(
				muckAnchor,
				ACTION_ICONS.Muck,
				table.concat(rewardParts, "  "),
				ACTION_COLORS.Muck,
				2.6
			)
		end

		local localPlayer = Players.LocalPlayer
		if localPlayer and fx.PlayerUserId == localPlayer.UserId then
			local char = localPlayer.Character
			local head = if char then char:FindFirstChild("Head") else nil
			if head and head:IsA("BasePart") then
				spawnFloatingPopup(head, Icons.Muck, nil, Color3.fromRGB(186, 232, 92), 2.0)
			end
		end

		if fx.LeveledUp and moose then
			local mRoot = moose:FindFirstChild("HumanoidRootPart")
			local mAdornee: BasePart? = if mRoot and mRoot:IsA("BasePart")
				then mRoot
				else moose.PrimaryPart or moose:FindFirstChildWhichIsA("BasePart")
			if mAdornee then
				local startH = math.max(5.8, mAdornee.Size.Y * 0.72 + 3.2)
				spawnFloatingPopup(
					mAdornee,
					Icons.Bond .. " " .. tostring(fx.NewBondLevel or ""),
					Icons.Party,
					Color3.fromRGB(255, 224, 96),
					startH + 1.9
				)
			end
		end
		return
	end

	if not moose then
		return
	end

	local root = moose:FindFirstChild("HumanoidRootPart")
	local adornee: BasePart? = if root and root:IsA("BasePart")
		then root
		else moose.PrimaryPart or moose:FindFirstChildWhichIsA("BasePart")
	if not adornee then
		return
	end

	local bodyPart = moose:FindFirstChild("Torso")
	local fxPart: BasePart = if bodyPart and bodyPart:IsA("BasePart") then bodyPart else adornee

	-- Trigger existing moose particle emitters.
	if action == "Brush" then
		emitExisting(moose, "SparkleEmitter", 24)
	elseif action == "Hurdle" then
		emitExisting(moose, "SparkleEmitter", 30)
	elseif action == "CircuitComplete" then
		SoundConfig.Play("LevelUp")
		emitExisting(moose, "SparkleEmitter", 36)
		emitExisting(moose, "HeartEmitter", 16)
	elseif action == "Adopt" then
		emitExisting(moose, "SparkleEmitter", 36)
		emitExisting(moose, "HeartEmitter", 14)
	elseif action == "Whistle" then
		emitExisting(moose, "SparkleEmitter", 18)
	elseif action == "Pet" then
		emitExisting(moose, "HeartEmitter", 18)
	elseif action == "Feed" then
		emitExisting(moose, "HeartEmitter", 14)
	elseif action == "Hooves" then
		emitExisting(moose, "SparkleEmitter", 14)
	end

	-- Extra brief celebratory particle bursts attached to moose body.
	if action == "Water" then
		spawnBurst(
			fxPart,
			Vector3.new(0, 1.2, 0),
			Color3.fromRGB(168, 226, 255),
			Color3.fromRGB(255, 255, 255),
			0.35,
			4,
			9,
			22,
			Vector3.new(0, 3, 0)
		)
	elseif action == "Hooves" then
		spawnBurst(
			adornee,
			Vector3.new(0, -(adornee.Size.Y * 0.42), 0),
			Color3.fromRGB(255, 222, 118),
			Color3.fromRGB(224, 198, 152),
			0.45,
			3,
			8,
			20,
			Vector3.new(0, 2, 0)
		)
	elseif action == "Hurdle" then
		spawnBurst(
			fxPart,
			Vector3.new(0, 0.8, 0),
			Color3.fromRGB(255, 232, 112),
			Color3.fromRGB(132, 226, 196),
			0.42,
			6,
			13,
			28,
			Vector3.new(0, -4, 0)
		)
	elseif action == "CircuitComplete" then
		spawnBurst(
			fxPart,
			Vector3.new(0, 1.4, 0),
			Color3.fromRGB(255, 232, 118),
			Color3.fromRGB(132, 226, 196),
			0.5,
			7,
			15,
			34,
			Vector3.new(0, -2, 0)
		)
	elseif action == "Adopt" then
		spawnBurst(
			fxPart,
			Vector3.new(0, 1.4, 0),
			Color3.fromRGB(132, 226, 196),
			Color3.fromRGB(255, 228, 134),
			0.45,
			5,
			12,
			30,
			Vector3.new(0, 1, 0)
		)
	end

	if fx.LeveledUp then
		emitExisting(moose, "SparkleEmitter", 28)
		spawnBurst(
			fxPart,
			Vector3.new(0, 1.8, 0),
			Color3.fromRGB(255, 228, 108),
			Color3.fromRGB(255, 255, 255),
			0.5,
			6,
			13,
			26,
			Vector3.new(0, 4, 0)
		)
	end

	-- Animated floating BillboardGui popup above moose.
	local iconText = ACTION_ICONS[action] or Icons.Party
	if action == "Feed" and fx.TreatId then
		local treat = MooseCatalog.TreatsById[fx.TreatId]
		if treat then
			iconText = Icons.Treats[treat.Id] or Icons.Feed
		end
	end

	local rewardParts: { string } = {}
	if typeof(fx.CoinsEarned) == "number" and fx.CoinsEarned > 0 then
		table.insert(rewardParts, "+" .. tostring(fx.CoinsEarned) .. Icons.Coin)
	end
	if typeof(fx.BondGained) == "number" and fx.BondGained > 0 then
		table.insert(rewardParts, "+" .. tostring(fx.BondGained) .. Icons.Bond)
	end
	local subText = table.concat(rewardParts, "  ")
	local accentColor = ACTION_COLORS[action] or Color3.fromRGB(255, 236, 178)
	local startHeight = math.max(5.8, adornee.Size.Y * 0.72 + 3.2)

	spawnFloatingPopup(adornee, iconText, subText, accentColor, startHeight)

	if fx.LeveledUp then
		local levelLabel = Icons.Bond .. " " .. tostring(fx.NewBondLevel or "")
		spawnFloatingPopup(
			adornee,
			levelLabel,
			Icons.Party,
			Color3.fromRGB(255, 224, 96),
			startHeight + 1.9
		)
	end
end

local function setCoinLocalVisible(coin: Instance, visible: boolean)
	if coin:IsA("BasePart") then
		coin.Transparency = if visible then 0 else 1
	end
	for _, desc in coin:GetDescendants() do
		if desc:IsA("BasePart") or desc:IsA("Decal") or desc:IsA("Texture") then
			(desc :: any).Transparency = if visible then 0 else 1
		elseif
			desc:IsA("Light")
			or desc:IsA("BillboardGui")
			or desc:IsA("SurfaceGui")
			or desc:IsA("ParticleEmitter")
		then
			(desc :: any).Enabled = visible
		end
	end
end

local function handleTrailCoinCollected(payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	local coinIndex = payload.CoinIndex
	if typeof(coinIndex) ~= "number" then
		return
	end
	local respawnSeconds = if typeof(payload.RespawnSeconds) == "number"
		then math.max(1, payload.RespawnSeconds)
		else Config.TRAIL_COIN_RESPAWN

	SoundConfig.Play("Coin")

	local folder = Workspace:FindFirstChild("TrailCoins")
	if not folder then
		return
	end
	local coin = folder:FindFirstChild("Coin_" .. tostring(math.floor(coinIndex)))
	if not coin then
		return
	end

	setCoinLocalVisible(coin, false)

	local coinPart: BasePart? = if coin:IsA("BasePart")
		then coin
		else coin:FindFirstChildWhichIsA("BasePart")
	if coinPart then
		spawnBurst(
			coinPart,
			Vector3.zero,
			Color3.fromRGB(255, 224, 96),
			Color3.fromRGB(255, 250, 200),
			0.45,
			4,
			10,
			22,
			Vector3.new(0, 2, 0)
		)
		spawnFloatingPopup(
			coinPart,
			string.format("+%d%s", Config.TRAIL_COIN_REWARD, Icons.Coin),
			nil,
			Color3.fromRGB(255, 224, 96),
			2.4
		)
	end

	task.delay(respawnSeconds, function()
		if coin.Parent then
			setCoinLocalVisible(coin, true)
		end
	end)
end

local function startCoinSpinner()
	local spinAngle = 0
	local baseCFrames: { [BasePart]: CFrame } = {}
	RunService.RenderStepped:Connect(function(dt: number)
		local folder = Workspace:FindFirstChild("TrailCoins")
		if not folder then
			return
		end
		spinAngle += dt * 1.9
		local rot = CFrame.Angles(0, spinAngle, 0)
		for _, child in folder:GetChildren() do
			if child:IsA("BasePart") then
				local baseCF = baseCFrames[child]
				if not baseCF then
					baseCF = child.CFrame
					baseCFrames[child] = baseCF
				end
				if child.Transparency < 1 then
					child.CFrame = CFrame.new(baseCF.Position) * rot * baseCF.Rotation
				end
			end
		end
	end)
end

function CareFXController.Init(remotes: RemoteMap)
	if initialized then
		return
	end
	initialized = true

	remotes.CareFX.OnClientEvent:Connect(handleCareFX)
	remotes.TrailCoinCollected.OnClientEvent:Connect(handleTrailCoinCollected)
	startCoinSpinner()
end

return CareFXController
