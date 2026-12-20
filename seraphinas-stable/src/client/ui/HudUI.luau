--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CareLogic = require(Shared:WaitForChild("CareLogic"))
local Config = require(Shared:WaitForChild("Config"))
local HorseCatalog = require(Shared:WaitForChild("HorseCatalog"))
local Types = require(Shared:WaitForChild("Types"))

local Theme = require(script.Parent.Theme)

type UIDeps = Theme.UIDeps
type PlayerData = Types.PlayerData
type HorseData = Types.HorseData

local HudUI = {}

local TOAST_DURATION = 3.5
local MAX_TOASTS = 4

local initialized = false

local function getBondProgress(bondXP: number, bondLevel: number): (number, string)
	local thresholds = Config.BOND_XP_THRESHOLDS
	local maxLevel = math.min(Config.BOND_MAX_LEVEL, #thresholds)
	if bondLevel >= maxLevel then
		return 1, string.format("Bond Lv %d  •  MAX", bondLevel)
	end
	local currentFloor = thresholds[bondLevel] or 0
	local nextThreshold = thresholds[bondLevel + 1] or (currentFloor + 50)
	local span = math.max(1, nextThreshold - currentFloor)
	local earned = math.max(0, bondXP - currentFloor)
	return math.clamp(earned / span, 0, 1),
		string.format("Bond Lv %d  (%d/%d)", bondLevel, math.floor(earned), math.floor(span))
end

local function resolveToastColors(kind: string?): (Color3, Color3)
	if kind == "error" then
		return Theme.Danger, Theme.White
	elseif kind == "warning" then
		return Theme.WarmGold, Theme.Ink
	elseif kind == "reward" or kind == "bond" then
		return Theme.WarmGold, Theme.Ink
	elseif kind == "success" then
		return Theme.MeadowSage, Theme.White
	else
		return Theme.Cream, Theme.Ink
	end
end

function HudUI.Init(deps: UIDeps)
	if initialized then
		return
	end
	initialized = true

	local gui = Theme.CreateScreenGui("SeraphinaHudUI", 10)

	-- Top bar container
	local topBar = Instance.new("Frame")
	topBar.Name = "TopBar"
	topBar.BackgroundTransparency = 1
	topBar.AnchorPoint = Vector2.new(0.5, 0)
	topBar.Position = UDim2.new(0.5, 0, 0, 10)
	topBar.Size = UDim2.new(1, -20, 0, 44)
	topBar.Parent = gui

	local topLayout = Instance.new("UIListLayout")
	topLayout.FillDirection = Enum.FillDirection.Horizontal
	topLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	topLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	topLayout.Padding = UDim.new(0, 8)
	topLayout.SortOrder = Enum.SortOrder.LayoutOrder
	topLayout.Parent = topBar

	-- Horseshoe coins pill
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

	local coinIcon = Instance.new("Frame")
	coinIcon.Name = "CoinIcon"
	coinIcon.BackgroundColor3 = Theme.WarmGold
	coinIcon.BorderSizePixel = 0
	coinIcon.Size = UDim2.fromOffset(24, 24)
	coinIcon.Parent = coinPill
	Theme.AddCorner(coinIcon, Theme.RadiusPill)
	Theme.AddStroke(coinIcon, Theme.HoneyWood, 1.5, 0.35)

	local coinGlyph = Instance.new("TextLabel")
	coinGlyph.BackgroundTransparency = 1
	coinGlyph.Size = UDim2.fromScale(1, 1)
	coinGlyph.Font = Theme.FontHeading
	coinGlyph.Text = "U"
	coinGlyph.Rotation = 180
	coinGlyph.TextColor3 = Theme.HoneyWoodDark
	coinGlyph.TextSize = 14
	coinGlyph.Parent = coinIcon

	local coinAmount = Instance.new("TextLabel")
	coinAmount.Name = "CoinAmount"
	coinAmount.BackgroundTransparency = 1
	coinAmount.AutomaticSize = Enum.AutomaticSize.X
	coinAmount.Size = UDim2.fromScale(0, 1)
	coinAmount.Font = Theme.FontHeading
	coinAmount.Text = "0"
	coinAmount.TextColor3 = Theme.Ink
	coinAmount.TextSize = 17
	coinAmount.Parent = coinPill

	local coinSub = Instance.new("TextLabel")
	coinSub.Name = "CoinLabel"
	coinSub.BackgroundTransparency = 1
	coinSub.AutomaticSize = Enum.AutomaticSize.X
	coinSub.Size = UDim2.fromScale(0, 1)
	coinSub.Font = Theme.FontBold
	coinSub.Text = "Horseshoes"
	coinSub.TextColor3 = Theme.MutedInk
	coinSub.TextSize = 11
	coinSub.Parent = coinPill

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
		Size = UDim2.fromOffset(0, 38),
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
		label: string,
		color: Color3,
		order: number,
		onClick: () -> ()
	): TextButton
		local btn = Theme.CreateButton(actionsFrame, label, {
			Name = label .. "Button",
			BackgroundColor3 = color,
			TextColor3 = if color == Theme.WarmGold then Theme.Ink else Theme.White,
			Size = UDim2.fromOffset(0, 28),
			CornerRadius = Theme.RadiusPill,
			TextSize = 13,
			LayoutOrder = order,
			StrokeThickness = 1,
			StrokeTransparency = 0.65,
		})
		btn.AutomaticSize = Enum.AutomaticSize.X
		Theme.AddPadding(btn, 0, 0, 10, 10)
		btn.MouseButton1Click:Connect(onClick)
		return btn
	end

	makeTopBtn("Stable", Theme.HoneyWood, 1, function()
		deps.OpenPanel("Stable")
	end)
	makeTopBtn("Adopt", Theme.SoftRose, 2, function()
		deps.OpenPanel("Adoption")
	end)
	makeTopBtn("Tack", Theme.MeadowSage, 3, function()
		deps.OpenPanel("TackShop")
	end)
	makeTopBtn("Shop", Theme.WarmGold, 4, function()
		deps.OpenPanel("RobuxShop")
	end)
	makeTopBtn("Whistle", Theme.SkyBlue, 5, function()
		local active = deps.State.GetActiveHorse()
		if deps.Remotes.WhistleHorse then
			deps.Remotes.WhistleHorse:FireServer({
				HorseId = if active then active.Id else nil,
			})
		end
	end)
	makeTopBtn("Home", Theme.Lavender, 6, function()
		if deps.Remotes.TeleportHome then
			deps.Remotes.TeleportHome:FireServer()
		end
	end)

	-- Toast notification stack (top-center below top bar)
	local toastStack = Instance.new("Frame")
	toastStack.Name = "ToastStack"
	toastStack.BackgroundTransparency = 1
	toastStack.AnchorPoint = Vector2.new(0.5, 0)
	toastStack.Position = UDim2.new(0.5, 0, 0, 62)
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
		if type(raw) == "string" then
			message = raw
		elseif type(raw) == "table" and type(raw.Message) == "string" then
			message = raw.Message
			kind = if type(raw.Kind) == "string" then raw.Kind else nil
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

		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.AutomaticSize = Enum.AutomaticSize.Y
		label.Size = UDim2.fromScale(1, 0)
		label.Font = Theme.FontBold
		label.Text = message
		label.TextColor3 = textColor
		label.TextSize = 14
		label.TextWrapped = true
		label.TextTransparency = 1
		label.Parent = toast

		-- Fade in
		TweenService:Create(toast, TweenInfo.new(0.2), { BackgroundTransparency = 0.04 }):Play()
		TweenService:Create(stroke, TweenInfo.new(0.2), { Transparency = 0.3 }):Play()
		TweenService:Create(label, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()

		-- Fade out and destroy after duration
		task.delay(TOAST_DURATION, function()
			if not toast.Parent then
				return
			end
			TweenService:Create(toast, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
			TweenService:Create(stroke, TweenInfo.new(0.35), { Transparency = 1 }):Play()
			TweenService:Create(label, TweenInfo.new(0.35), { TextTransparency = 1 }):Play()
			task.delay(0.4, function()
				if toast.Parent then
					toast:Destroy()
				end
			end)
		end)
	end

	-- Bottom-left Active Horse mini-card
	local horseCardBtn = Instance.new("TextButton")
	horseCardBtn.Name = "ActiveHorseCard"
	horseCardBtn.AutoButtonColor = false
	horseCardBtn.Text = ""
	horseCardBtn.BackgroundColor3 = Theme.Cream
	horseCardBtn.BorderSizePixel = 0
	horseCardBtn.AnchorPoint = Vector2.new(0, 1)
	horseCardBtn.Position = UDim2.new(0, 14, 1, -14)
	horseCardBtn.Size = UDim2.fromScale(0.32, 0.22)
	horseCardBtn.Visible = false
	horseCardBtn.Parent = gui

	Theme.AddCorner(horseCardBtn, Theme.RadiusLarge)
	Theme.AddStroke(horseCardBtn, Theme.HoneyWood, 2.2, 0.22)
	Theme.AddPadding(horseCardBtn, 10, 10, 10, 10)

	local cardConstraint = Instance.new("UISizeConstraint")
	cardConstraint.MinSize = Vector2.new(210, 128)
	cardConstraint.MaxSize = Vector2.new(260, 150)
	cardConstraint.Parent = horseCardBtn

	horseCardBtn.MouseButton1Click:Connect(function()
		deps.OpenPanel("Stable")
	end)

	local cardLayout = Instance.new("UIListLayout")
	cardLayout.FillDirection = Enum.FillDirection.Vertical
	cardLayout.Padding = UDim.new(0, 5)
	cardLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cardLayout.Parent = horseCardBtn

	-- Header row: swatch + name/breed + mood pill
	local headerRow = Instance.new("Frame")
	headerRow.BackgroundTransparency = 1
	headerRow.Size = UDim2.new(1, 0, 0, 42)
	headerRow.LayoutOrder = 1
	headerRow.Parent = horseCardBtn

	local swatchSlot = Instance.new("Frame")
	swatchSlot.Name = "SwatchSlot"
	swatchSlot.BackgroundTransparency = 1
	swatchSlot.Size = UDim2.fromOffset(40, 40)
	swatchSlot.Parent = headerRow

	local nameCol = Instance.new("Frame")
	nameCol.BackgroundTransparency = 1
	nameCol.Position = UDim2.fromOffset(48, 0)
	nameCol.Size = UDim2.new(1, -118, 1, 0)
	nameCol.Parent = headerRow

	local horseNameLbl = Instance.new("TextLabel")
	horseNameLbl.BackgroundTransparency = 1
	horseNameLbl.Size = UDim2.new(1, 0, 0, 22)
	horseNameLbl.Font = Theme.FontHeading
	horseNameLbl.Text = ""
	horseNameLbl.TextColor3 = Theme.Ink
	horseNameLbl.TextSize = 16
	horseNameLbl.TextXAlignment = Enum.TextXAlignment.Left
	horseNameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	horseNameLbl.Parent = nameCol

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

	local moodBadge = Theme.CreateBadge(headerRow, "Happy", Theme.MeadowSage, Theme.White)
	moodBadge.AnchorPoint = Vector2.new(1, 0.5)
	moodBadge.Position = UDim2.fromScale(1, 0.42)
	local moodLabel = moodBadge:FindFirstChild("Label") :: TextLabel

	-- Bond progress bar
	local bondBar = Theme.CreateProgressBar(horseCardBtn, Theme.Lavender, 15, "Bond Lv 1")
	bondBar.Container.LayoutOrder = 2

	-- 4 compact stat bars in a 2x2 grid
	local statsGrid = Instance.new("Frame")
	statsGrid.Name = "StatsGrid"
	statsGrid.BackgroundTransparency = 1
	statsGrid.Size = UDim2.new(1, 0, 0, 44)
	statsGrid.LayoutOrder = 3
	statsGrid.Parent = horseCardBtn

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(0.485, 0, 0, 19)
	gridLayout.CellPadding = UDim2.new(0.03, 0, 0, 4)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = statsGrid

	local function makeMiniStat(statName: string, order: number)
		local row = Instance.new("Frame")
		row.BackgroundTransparency = 1
		row.LayoutOrder = order
		row.Parent = statsGrid

		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.Size = UDim2.new(0, 40, 1, 0)
		lbl.Font = Theme.FontBold
		lbl.Text = statName
		lbl.TextColor3 = Theme.MutedInk
		lbl.TextSize = 10
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Parent = row

		local barWrap = Instance.new("Frame")
		barWrap.BackgroundTransparency = 1
		barWrap.AnchorPoint = Vector2.new(1, 0.5)
		barWrap.Position = UDim2.fromScale(1, 0.5)
		barWrap.Size = UDim2.new(1, -42, 0, 10)
		barWrap.Parent = row

		return Theme.CreateProgressBar(barWrap, Theme.MeadowSage, 10, nil)
	end

	local hungerBar = makeMiniStat("Hunger", 1)
	local cleanBar = makeMiniStat("Clean", 2)
	local waterBar = makeMiniStat("Water", 3)
	local happyBar = makeMiniStat("Happy", 4)

	local lastSwatchKey = ""

	local function refresh()
		local data: PlayerData? = deps.State.GetData()
		if not data then
			coinAmount.Text = "0"
			horseCardBtn.Visible = false
			return
		end

		coinAmount.Text = Theme.FormatCoins(data.Coins)

		local isMounted = deps.State.GetMountedHorseId() ~= nil
		local activeHorse: HorseData? = deps.State.GetActiveHorse()
		if not data.HasClaimedStarter or isMounted or not activeHorse then
			horseCardBtn.Visible = false
			return
		end

		horseCardBtn.Visible = true
		horseNameLbl.Text = activeHorse.Name

		local breed = HorseCatalog.BreedsById[activeHorse.BreedId]
		local coat = HorseCatalog.CoatsById[activeHorse.CoatId]
		local mane = HorseCatalog.ManesById[activeHorse.ManeId]
		local marking = HorseCatalog.MarkingsById[activeHorse.MarkingId]
		breedNameLbl.Text = if breed then breed.Name else activeHorse.BreedId

		local mood = CareLogic.GetMood(activeHorse.Stats)
		moodBadge.BackgroundColor3 = Theme.GetMoodColor(mood)
		moodLabel.Text = mood
		moodLabel.TextColor3 = if mood == "Content" then Theme.Ink else Theme.White

		local bondRatio, bondText =
			getBondProgress(activeHorse.Stats.BondXP, activeHorse.Stats.BondLevel)
		bondBar.SetProgress(bondRatio, bondText, Theme.Lavender)

		local stats = activeHorse.Stats
		hungerBar.SetProgress(stats.Hunger / 100, nil, Theme.GetStatColor(stats.Hunger))
		cleanBar.SetProgress(stats.Cleanliness / 100, nil, Theme.GetStatColor(stats.Cleanliness))
		waterBar.SetProgress(stats.Thirst / 100, nil, Theme.GetStatColor(stats.Thirst))
		happyBar.SetProgress(stats.Happiness / 100, nil, Theme.GetStatColor(stats.Happiness))

		local swatchKey = table.concat({
			activeHorse.BreedId,
			activeHorse.CoatId,
			activeHorse.ManeId,
			activeHorse.MarkingId,
		}, "|")
		if swatchKey ~= lastSwatchKey then
			lastSwatchKey = swatchKey
			Theme.ClearChildren(swatchSlot)
			Theme.CreateSwatchPreview(
				swatchSlot,
				if coat then coat.Color else { 200, 160, 120 },
				if mane then mane.Color else { 80, 50, 40 },
				if marking and marking.Id ~= "solid" then marking.AccentColor else nil,
				40,
				if breed then breed.Category == "Magical" else false
			)
		end
	end

	deps.State.OnStateChanged(refresh)
	deps.State.OnNotification(showToast)
	if deps.Riding and deps.Riding.OnRidingChanged then
		deps.Riding.OnRidingChanged(refresh)
	end

	-- Keep top bar crisp and ActiveHorseCard clear of the mobile thumbstick on narrow screens
	local camera = workspace.CurrentCamera
	if camera then
		local function updateViewport()
			local w = camera.ViewportSize.X
			coinSub.Visible = w >= 560
			if w < 680 then
				horseCardBtn.AnchorPoint = Vector2.new(0, 0)
				horseCardBtn.Position = UDim2.fromOffset(10, 62)
			else
				horseCardBtn.AnchorPoint = Vector2.new(0, 1)
				horseCardBtn.Position = UDim2.new(0, 14, 1, -14)
			end
		end
		updateViewport()
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateViewport)
	end

	refresh()
end

return HudUI
