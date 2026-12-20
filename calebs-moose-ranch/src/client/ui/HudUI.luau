--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CareLogic = require(Shared:WaitForChild("CareLogic"))
local Config = require(Shared:WaitForChild("Config"))
local Icons = require(Shared:WaitForChild("Icons"))
local MooseCatalog = require(Shared:WaitForChild("MooseCatalog"))
local Types = require(Shared:WaitForChild("Types"))

local MoosePortrait = require(script.Parent.MoosePortrait)
local Theme = require(script.Parent.Theme)

type UIDeps = Theme.UIDeps
type PlayerData = Types.PlayerData
type MooseData = Types.MooseData

local HudUI = {}

local TOAST_DURATION = 3.5
local MAX_TOASTS = 4

local initialized = false

local function getBondProgress(bondXP: number, bondLevel: number): (number, string)
	local thresholds = Config.BOND_XP_THRESHOLDS
	local maxLevel = math.min(Config.BOND_MAX_LEVEL, #thresholds)
	local label = Icons.Bond .. " " .. tostring(bondLevel)
	if bondLevel >= maxLevel then
		return 1, label
	end
	local currentFloor = thresholds[bondLevel] or 0
	local nextThreshold = thresholds[bondLevel + 1] or (currentFloor + 50)
	local span = math.max(1, nextThreshold - currentFloor)
	local earned = math.max(0, bondXP - currentFloor)
	return math.clamp(earned / span, 0, 1), label
end

local function resolveToastColors(kind: string?): (Color3, Color3)
	if kind == "error" then
		return Theme.Danger, Theme.White
	elseif kind == "warning" then
		return Theme.WarmGold, Theme.Ink
	elseif kind == "reward" or kind == "bond" then
		return Theme.WarmGold, Theme.Ink
	elseif kind == "success" then
		return Theme.ForestPine, Theme.White
	else
		return Theme.Cream, Theme.Ink
	end
end

local function buildPineconeBadgeIcon(parent: Instance): Frame
	local badge = Instance.new("Frame")
	badge.Name = "CoinIcon"
	badge.BackgroundColor3 = Theme.WarmGold
	badge.BorderSizePixel = 0
	badge.Size = UDim2.fromOffset(24, 24)
	badge.Parent = parent
	Theme.AddCorner(badge, Theme.RadiusPill)
	Theme.AddStroke(badge, Theme.HoneyWood, 1.5, 0.35)

	-- Stylized geometric pinecone silhouette (3 tiered diamond/pill layers)
	local tiers = {
		{ y = 5, w = 8, h = 5 },
		{ y = 9, w = 12, h = 6 },
		{ y = 14, w = 10, h = 5 },
	}
	for idx, tier in tiers do
		local scale = Instance.new("Frame")
		scale.Name = "Scale_" .. tostring(idx)
		scale.BackgroundColor3 = Theme.HoneyWoodDark
		scale.BorderSizePixel = 0
		scale.AnchorPoint = Vector2.new(0.5, 0)
		scale.Position = UDim2.new(0.5, 0, 0, tier.y)
		scale.Size = UDim2.fromOffset(tier.w, tier.h)
		scale.Parent = badge
		Theme.AddCorner(scale, 3)
	end

	return badge
end

function HudUI.Init(deps: UIDeps)
	if initialized then
		return
	end
	initialized = true

	local gui = Theme.CreateScreenGui("CalebHudUI", 10)

	-- Top bar container
	local topBar = Instance.new("Frame")
	topBar.Name = "TopBar"
	topBar.BackgroundTransparency = 1
	topBar.AnchorPoint = Vector2.new(0.5, 0)
	topBar.Position = UDim2.new(0.5, 0, 0, 10)
	topBar.Size = UDim2.new(1, -20, 0, 56)
	topBar.Parent = gui

	local topLayout = Instance.new("UIListLayout")
	topLayout.FillDirection = Enum.FillDirection.Horizontal
	topLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	topLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	topLayout.Padding = UDim.new(0, 8)
	topLayout.SortOrder = Enum.SortOrder.LayoutOrder
	topLayout.Parent = topBar

	-- Pinecones currency pill
	local coinPill = Theme.CreateCard(topBar, {
		Name = "CoinPill",
		BackgroundColor3 = Theme.Cream,
		StrokeColor = Theme.WarmGold,
		StrokeThickness = 2.2,
		StrokeTransparency = 0.05,
		CornerRadius = Theme.RadiusPill,
		Size = UDim2.fromOffset(0, 38),
		LayoutOrder = 1,
	})
	coinPill.AutomaticSize = Enum.AutomaticSize.X
	Theme.AddPadding(coinPill, 4, 4, 8, 12)

	local coinLayout = Instance.new("UIListLayout")
	coinLayout.FillDirection = Enum.FillDirection.Horizontal
	coinLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	coinLayout.Padding = UDim.new(0, 6)
	coinLayout.Parent = coinPill

	buildPineconeBadgeIcon(coinPill)

	local coinAmount = Instance.new("TextLabel")
	coinAmount.Name = "CoinAmount"
	coinAmount.BackgroundTransparency = 1
	coinAmount.AutomaticSize = Enum.AutomaticSize.X
	coinAmount.Size = UDim2.fromScale(0, 1)
	coinAmount.Font = Theme.FontHeading
	coinAmount.Text = "0"
	coinAmount.TextColor3 = Theme.Ink
	coinAmount.TextSize = 20
	coinAmount.Parent = coinPill

	local addCoinsBtn = Theme.CreateButton(coinPill, "+", {
		Name = "AddCoinsButton",
		BackgroundColor3 = Theme.WarmGold,
		TextColor3 = Theme.Ink,
		Size = UDim2.fromOffset(22, 22),
		CornerRadius = Theme.RadiusPill,
		TextSize = 15,
		StrokeThickness = 1,
		StrokeTransparency = 0.55,
	})
	addCoinsBtn.MouseButton1Click:Connect(function()
		deps.OpenPanel("RobuxShop")
	end)

	-- Action buttons strip
	local actionsFrame = Theme.CreateCard(topBar, {
		Name = "ActionsBar",
		BackgroundColor3 = Theme.Cream,
		StrokeColor = Theme.HoneyWood,
		StrokeThickness = 2,
		StrokeTransparency = 0.25,
		CornerRadius = Theme.RadiusPill,
		Size = UDim2.fromOffset(0, 54),
		LayoutOrder = 2,
	})
	actionsFrame.AutomaticSize = Enum.AutomaticSize.X
	Theme.AddPadding(actionsFrame, 4, 4, 6, 6)

	local actionsLayout = Instance.new("UIListLayout")
	actionsLayout.FillDirection = Enum.FillDirection.Horizontal
	actionsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	actionsLayout.Padding = UDim.new(0, 5)
	actionsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	actionsLayout.Parent = actionsFrame

	local function makeTopBtn(
		name: string,
		icon: string,
		color: Color3,
		order: number,
		onClick: () -> ()
	): TextButton
		local btn = Theme.CreateButton(actionsFrame, icon, {
			Name = name .. "Button",
			BackgroundColor3 = Theme.Tint(color),
			TextColor3 = Theme.Ink,
			Size = UDim2.fromOffset(46, 46),
			CornerRadius = Theme.RadiusPill,
			TextSize = 26,
			LayoutOrder = order,
			StrokeThickness = 1,
			StrokeTransparency = 0.65,
		})
		btn.AutomaticSize = Enum.AutomaticSize.X
		Theme.AddPadding(btn, 0, 0, 9, 9)
		btn.MouseButton1Click:Connect(onClick)
		return btn
	end

	makeTopBtn("Ranch", Icons.Moose, Theme.HoneyWood, 1, function()
		deps.OpenPanel("Ranch")
	end)
	makeTopBtn("Adopt", Icons.Adopt, Theme.BerryCoral, 2, function()
		deps.OpenPanel("Adoption")
	end)
	makeTopBtn("Gear", Icons.Shop, Theme.ForestPine, 3, function()
		deps.OpenPanel("GearShop")
	end)
	makeTopBtn("Shop", "R$", Theme.WarmGold, 4, function()
		deps.OpenPanel("RobuxShop")
	end)
	makeTopBtn("Whistle", Icons.Whistle, Theme.CreekBlue, 5, function()
		local active = deps.State.GetActiveMoose()
		if deps.Remotes.WhistleMoose then
			deps.Remotes.WhistleMoose:FireServer({
				MooseId = if active then active.Id else nil,
			})
		end
	end)
	makeTopBtn("Home", Icons.Home, Theme.AuroraViolet, 6, function()
		if deps.Remotes.TeleportHome then
			deps.Remotes.TeleportHome:FireServer()
		end
	end)

	-- Toast notification stack (top-center below top bar)
	local toastStack = Instance.new("Frame")
	toastStack.Name = "ToastStack"
	toastStack.ZIndex = 5
	toastStack.BackgroundTransparency = 1
	toastStack.AnchorPoint = Vector2.new(0.5, 0)
	toastStack.Position = UDim2.new(0.5, 0, 0, 74)
	toastStack.Size = UDim2.new(0.85, 0, 0, 200)
	toastStack.Parent = gui

	local toastConstraint = Instance.new("UISizeConstraint")
	toastConstraint.MaxSize = Vector2.new(380, 220)
	toastConstraint.Parent = toastStack

	local toastLayout = Instance.new("UIListLayout")
	toastLayout.FillDirection = Enum.FillDirection.Vertical
	toastLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	toastLayout.VerticalAlignment = Enum.VerticalAlignment.Top
	toastLayout.Padding = UDim.new(0, 6)
	toastLayout.SortOrder = Enum.SortOrder.LayoutOrder
	toastLayout.Parent = toastStack

	local toastOrder = 0
	local function showToast(raw: any)
		local message: string
		local kind: string? = nil
		local icon: string? = nil
		if type(raw) == "string" then
			message = raw
		elseif type(raw) == "table" and type(raw.Message) == "string" then
			message = raw.Message
			kind = if type(raw.Kind) == "string" then raw.Kind else nil
			icon = if type(raw.Icon) == "string" then raw.Icon else nil
		else
			return
		end
		if message == "" then
			return
		end

		-- Enforce stack cap
		local existing: { GuiObject } = {}
		for _, child in toastStack:GetChildren() do
			if child:IsA("Frame") then
				table.insert(existing, child)
			end
		end
		if #existing >= MAX_TOASTS then
			table.sort(existing, function(a, b)
				return a.LayoutOrder < b.LayoutOrder
			end)
			existing[1]:Destroy()
		end

		toastOrder += 1
		local bgColor, textColor = resolveToastColors(kind)

		local toast = Instance.new("Frame")
		toast.Name = "Toast"
		toast.BackgroundColor3 = bgColor
		toast.BackgroundTransparency = 1
		toast.BorderSizePixel = 0
		toast.AutomaticSize = Enum.AutomaticSize.Y
		toast.Size = UDim2.fromScale(1, 0)
		toast.LayoutOrder = toastOrder
		toast.Parent = toastStack

		Theme.AddCorner(toast, Theme.RadiusMedium)
		local stroke = Theme.AddStroke(toast, Theme.HoneyWood, 1.8, 1)
		Theme.AddPadding(toast, 8, 8, 14, 14)

		-- The picture carries the message; the words beside it are for grown-ups
		local picture = Instance.new("TextLabel")
		picture.Name = "Icon"
		picture.BackgroundTransparency = 1
		picture.Size = UDim2.fromOffset(84, 44)
		picture.Font = Theme.FontHeading
		picture.Text = icon or Icons.Kinds[kind or "info"] or Icons.Kinds.info
		picture.TextColor3 = textColor
		picture.TextSize = 36
		picture.TextTransparency = 1
		picture.Parent = toast

		local label = Instance.new("TextLabel")
		label.Name = "Message"
		label.BackgroundTransparency = 1
		label.AutomaticSize = Enum.AutomaticSize.Y
		label.Position = UDim2.fromOffset(92, 0)
		label.Size = UDim2.new(1, -92, 0, 44)
		label.Font = Theme.FontBody
		label.Text = message
		label.TextColor3 = textColor
		label.TextSize = 12
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextWrapped = true
		label.TextTransparency = 1
		label.Parent = toast

		-- Fade in
		TweenService:Create(toast, TweenInfo.new(0.2), { BackgroundTransparency = 0.04 }):Play()
		TweenService:Create(stroke, TweenInfo.new(0.2), { Transparency = 0.3 }):Play()
		TweenService:Create(label, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()
		TweenService:Create(picture, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()

		-- Fade out and destroy after duration
		task.delay(TOAST_DURATION, function()
			if not toast.Parent then
				return
			end
			TweenService:Create(toast, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
			TweenService:Create(stroke, TweenInfo.new(0.35), { Transparency = 1 }):Play()
			TweenService:Create(label, TweenInfo.new(0.35), { TextTransparency = 1 }):Play()
			TweenService:Create(picture, TweenInfo.new(0.35), { TextTransparency = 1 }):Play()
			task.delay(0.4, function()
				if toast.Parent then
					toast:Destroy()
				end
			end)
		end)
	end

	-- Bottom-left Active Moose mini-card
	local mooseCardBtn = Instance.new("TextButton")
	mooseCardBtn.Name = "ActiveMooseCard"
	mooseCardBtn.AutoButtonColor = false
	mooseCardBtn.Text = ""
	mooseCardBtn.BackgroundColor3 = Theme.Cream
	mooseCardBtn.BorderSizePixel = 0
	mooseCardBtn.AnchorPoint = Vector2.new(0, 1)
	mooseCardBtn.Position = UDim2.new(0, 14, 1, -14)
	mooseCardBtn.Size = UDim2.fromScale(0.32, 0.22)
	mooseCardBtn.Visible = false
	mooseCardBtn.Parent = gui

	Theme.AddCorner(mooseCardBtn, Theme.RadiusLarge)
	Theme.AddStroke(mooseCardBtn, Theme.HoneyWood, 2.2, 0.22)
	Theme.AddPadding(mooseCardBtn, 10, 10, 10, 10)

	local cardConstraint = Instance.new("UISizeConstraint")
	cardConstraint.MinSize = Vector2.new(230, 162)
	cardConstraint.MaxSize = Vector2.new(270, 176)
	cardConstraint.Parent = mooseCardBtn

	mooseCardBtn.MouseButton1Click:Connect(function()
		deps.OpenPanel("Ranch")
	end)

	local cardLayout = Instance.new("UIListLayout")
	cardLayout.FillDirection = Enum.FillDirection.Vertical
	cardLayout.Padding = UDim.new(0, 5)
	cardLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cardLayout.Parent = mooseCardBtn

	-- Header row: swatch + name/breed + mood pill
	local headerRow = Instance.new("Frame")
	headerRow.BackgroundTransparency = 1
	headerRow.Size = UDim2.new(1, 0, 0, 52)
	headerRow.LayoutOrder = 1
	headerRow.Parent = mooseCardBtn

	local swatchSlot = Instance.new("Frame")
	swatchSlot.Name = "SwatchSlot"
	swatchSlot.BackgroundTransparency = 1
	swatchSlot.Size = UDim2.fromOffset(52, 52)
	swatchSlot.Parent = headerRow

	local nameCol = Instance.new("Frame")
	nameCol.BackgroundTransparency = 1
	nameCol.Position = UDim2.fromOffset(60, 0)
	nameCol.Size = UDim2.new(1, -118, 1, 0)
	nameCol.Parent = headerRow

	local mooseNameLbl = Instance.new("TextLabel")
	mooseNameLbl.BackgroundTransparency = 1
	mooseNameLbl.Size = UDim2.new(1, 0, 0, 22)
	mooseNameLbl.Font = Theme.FontHeading
	mooseNameLbl.Text = ""
	mooseNameLbl.TextColor3 = Theme.Ink
	mooseNameLbl.TextSize = 16
	mooseNameLbl.TextXAlignment = Enum.TextXAlignment.Left
	mooseNameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	mooseNameLbl.Parent = nameCol

	local breedNameLbl = Instance.new("TextLabel")
	breedNameLbl.BackgroundTransparency = 1
	breedNameLbl.Position = UDim2.fromOffset(0, 21)
	breedNameLbl.Size = UDim2.new(1, 0, 0, 16)
	breedNameLbl.Font = Theme.FontBody
	breedNameLbl.Text = ""
	breedNameLbl.TextColor3 = Theme.MutedInk
	breedNameLbl.TextSize = 11
	breedNameLbl.TextXAlignment = Enum.TextXAlignment.Left
	breedNameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	breedNameLbl.Parent = nameCol

	local moodLabel = Instance.new("TextLabel")
	moodLabel.Name = "Mood"
	moodLabel.BackgroundTransparency = 1
	moodLabel.AnchorPoint = Vector2.new(1, 0.5)
	moodLabel.Position = UDim2.fromScale(1, 0.5)
	moodLabel.Size = UDim2.fromOffset(48, 48)
	moodLabel.Font = Theme.FontHeading
	moodLabel.TextColor3 = Theme.Ink
	moodLabel.TextSize = 38
	moodLabel.Text = ""
	moodLabel.Parent = headerRow

	-- Bond progress bar
	local bondBar = Theme.CreateProgressBar(mooseCardBtn, Theme.AuroraTeal, 20, "")
	bondBar.Container.LayoutOrder = 2

	-- 4 compact stat bars in a 2x2 grid
	local statsGrid = Instance.new("Frame")
	statsGrid.Name = "StatsGrid"
	statsGrid.BackgroundTransparency = 1
	statsGrid.Size = UDim2.new(1, 0, 0, 56)
	statsGrid.LayoutOrder = 3
	statsGrid.Parent = mooseCardBtn

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(0.485, 0, 0, 26)
	gridLayout.CellPadding = UDim2.new(0.03, 0, 0, 4)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = statsGrid

	local function makeMiniStat(icon: string, order: number)
		local row = Instance.new("Frame")
		row.BackgroundTransparency = 1
		row.LayoutOrder = order
		row.Parent = statsGrid

		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.Size = UDim2.new(0, 28, 1, 0)
		lbl.Font = Theme.FontBold
		lbl.Text = icon
		lbl.TextColor3 = Theme.MutedInk
		lbl.TextSize = 20
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Parent = row

		local barWrap = Instance.new("Frame")
		barWrap.BackgroundTransparency = 1
		barWrap.AnchorPoint = Vector2.new(1, 0.5)
		barWrap.Position = UDim2.fromScale(1, 0.5)
		barWrap.Size = UDim2.new(1, -32, 0, 14)
		barWrap.Parent = row

		return Theme.CreateProgressBar(barWrap, Theme.ForestPine, 14, nil)
	end

	local hungerBar = makeMiniStat(Icons.Feed, 1)
	local cleanBar = makeMiniStat(Icons.Brush, 2)
	local waterBar = makeMiniStat(Icons.Water, 3)
	local happyBar = makeMiniStat(Icons.Pet, 4)

	local lastSwatchKey = ""

	local function refresh()
		local data: PlayerData? = deps.State.GetData()
		if not data then
			coinAmount.Text = "0"
			mooseCardBtn.Visible = false
			return
		end

		coinAmount.Text = Theme.FormatCoins(data.Coins)

		local isMounted = deps.State.GetMountedMooseId() ~= nil
		local activeMoose: MooseData? = deps.State.GetActiveMoose()
		if not data.HasClaimedStarter or isMounted or not activeMoose then
			mooseCardBtn.Visible = false
			return
		end

		mooseCardBtn.Visible = true
		mooseNameLbl.Text = activeMoose.Name

		local breed = MooseCatalog.BreedsById[activeMoose.BreedId]
		breedNameLbl.Text = if breed then breed.Name else activeMoose.BreedId

		local mood = CareLogic.GetMood(activeMoose.Stats)
		moodLabel.Text = Icons.Mood[mood] or Icons.Mood.Content

		local bondRatio, bondText =
			getBondProgress(activeMoose.Stats.BondXP, activeMoose.Stats.BondLevel)
		bondBar.SetProgress(bondRatio, bondText, Theme.AuroraTeal)

		local stats = activeMoose.Stats
		hungerBar.SetProgress(stats.Hunger / 100, nil, Theme.GetStatColor(stats.Hunger))
		cleanBar.SetProgress(stats.Cleanliness / 100, nil, Theme.GetStatColor(stats.Cleanliness))
		waterBar.SetProgress(stats.Thirst / 100, nil, Theme.GetStatColor(stats.Thirst))
		happyBar.SetProgress(stats.Happiness / 100, nil, Theme.GetStatColor(stats.Happiness))

		local swatchKey = table.concat({
			activeMoose.BreedId,
			activeMoose.CoatId,
			activeMoose.AntlerId,
			activeMoose.MarkingId,
		}, "|")
		if swatchKey ~= lastSwatchKey then
			lastSwatchKey = swatchKey
			Theme.ClearChildren(swatchSlot)
			MoosePortrait.Create(swatchSlot, activeMoose, 52)
		end
	end

	deps.State.OnStateChanged(refresh)
	deps.State.OnNotification(showToast)
	if deps.Riding and deps.Riding.OnRidingChanged then
		deps.Riding.OnRidingChanged(refresh)
	end

	-- Keep top bar crisp and ActiveMooseCard clear of the mobile thumbstick on narrow screens
	local camera = workspace.CurrentCamera
	if camera then
		local function updateViewport()
			local w = camera.ViewportSize.X
			-- Sits at the top on anything narrower than a full desktop, clear of the care bar
			if w < 1260 then
				mooseCardBtn.AnchorPoint = Vector2.new(0, 0)
				mooseCardBtn.Position = UDim2.fromOffset(10, 74)
			else
				mooseCardBtn.AnchorPoint = Vector2.new(0, 1)
				mooseCardBtn.Position = UDim2.new(0, 14, 1, -14)
			end
		end
		updateViewport()
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateViewport)
	end

	refresh()
end

return HudUI
