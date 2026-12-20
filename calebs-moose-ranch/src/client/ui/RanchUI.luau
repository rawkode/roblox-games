--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CareLogic = require(Shared:WaitForChild("CareLogic"))
local Config = require(Shared:WaitForChild("Config"))
local EconomyLogic = require(Shared:WaitForChild("EconomyLogic"))
local MooseCatalog = require(Shared:WaitForChild("MooseCatalog"))
local Types = require(Shared:WaitForChild("Types"))

local Theme = require(script.Parent.Theme)

type UIDeps = Theme.UIDeps
type PlayerData = Types.PlayerData

local RanchUI = {}

local initialized = false
local isOpen = false
local shell: Theme.ModalShell? = nil
local storedDeps: UIDeps? = nil

local stallsSummaryLabel: TextLabel? = nil
local unlockStallBtn: TextButton? = nil
local instantUnlockBtn: TextButton? = nil
local mooseListScroll: ScrollingFrame? = nil
local nameDrafts: { [string]: string } = {}
local lastRenderKey = ""

local function rebuild()
	local deps = storedDeps
	if not deps or not isOpen then
		return
	end
	local data: PlayerData? = deps.State.GetData()
	local list = mooseListScroll
	local summary = stallsSummaryLabel
	local unlockBtn = unlockStallBtn
	local instantBtn = instantUnlockBtn
	if not data or not list or not summary or not unlockBtn then
		return
	end

	local mooseCount = #data.Moose
	local isOwner = deps.State.IsOwner()
	summary.Text = string.format(
		"Stalls: %d / %d unlocked  •  %d / %d occupied",
		data.UnlockedStalls,
		Config.MAX_STALLS,
		mooseCount,
		data.UnlockedStalls
	)

	local canUnlock, nextStall, cost, _err = EconomyLogic.CanUnlockNextStall(data)
	if not nextStall or not cost then
		unlockBtn.Text = "All Stalls Unlocked"
		Theme.SetButtonStyle(unlockBtn, Theme.ForestPine, Theme.White, false)
		if instantBtn then
			instantBtn.Visible = false
		end
	elseif canUnlock then
		unlockBtn.Text = string.format("Unlock #%d (%s)", nextStall, Theme.FormatCoins(cost))
		Theme.SetButtonStyle(unlockBtn, Theme.WarmGold, Theme.Ink, true)
		if instantBtn then
			instantBtn.Visible = true
			instantBtn.Text = if isOwner then "Instant (Free)" else "Instant (R$)"
			Theme.SetButtonStyle(
				instantBtn,
				if isOwner then Theme.BerryCoral else Theme.AuroraViolet,
				Theme.White,
				true
			)
		end
	else
		unlockBtn.Text = string.format("Unlock #%d (%s)", nextStall, Theme.FormatCoins(cost))
		Theme.SetButtonStyle(unlockBtn, Theme.WarmGold, Theme.Ink, false)
		if instantBtn then
			instantBtn.Visible = true
			instantBtn.Text = if isOwner then "Instant (Free)" else "Instant (R$)"
			Theme.SetButtonStyle(
				instantBtn,
				if isOwner then Theme.BerryCoral else Theme.AuroraViolet,
				Theme.White,
				true
			)
		end
	end

	Theme.ClearChildren(list)

	if mooseCount == 0 then
		local empty = Theme.CreateCard(list, {
			Name = "EmptyState",
			BackgroundColor3 = Theme.CreamLight,
			StrokeThickness = 1.5,
			StrokeTransparency = 0.5,
			Size = UDim2.new(1, 0, 0, 90),
		})
		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.Font = Theme.FontHeading
		lbl.Text = "Your ranch is waiting for its first moose!"
		lbl.TextColor3 = Theme.MutedInk
		lbl.TextSize = 16
		lbl.Parent = empty
		return
	end

	for idx, moose in data.Moose do
		local breed = MooseCatalog.BreedsById[moose.BreedId]
		local coat = MooseCatalog.CoatsById[moose.CoatId]
		local antler = MooseCatalog.AntlerFinishesById[moose.AntlerId]
		local marking = MooseCatalog.MarkingsById[moose.MarkingId]
		local mood = CareLogic.GetMood(moose.Stats)
		local isActive = data.ActiveMooseId == moose.Id

		local card = Theme.CreateCard(list, {
			Name = "MooseCard_" .. moose.Id,
			BackgroundColor3 = if isActive then Theme.CreamLight else Theme.Cream,
			StrokeColor = if isActive then Theme.WarmGold else Theme.HoneyWood,
			StrokeThickness = if isActive then 2.6 else 1.8,
			StrokeTransparency = if isActive then 0.05 else 0.4,
			CornerRadius = Theme.RadiusMedium,
			Size = UDim2.new(1, 0, 0, 128),
			LayoutOrder = idx,
		})
		Theme.AddPadding(card, 10, 10, 12, 12)

		local cLayout = Instance.new("UIListLayout")
		cLayout.FillDirection = Enum.FillDirection.Vertical
		cLayout.Padding = UDim.new(0, 7)
		cLayout.SortOrder = Enum.SortOrder.LayoutOrder
		cLayout.Parent = card

		-- Top info row
		local infoRow = Instance.new("Frame")
		infoRow.BackgroundTransparency = 1
		infoRow.Size = UDim2.new(1, 0, 0, 50)
		infoRow.LayoutOrder = 1
		infoRow.Parent = card

		local swatchWrap = Instance.new("Frame")
		swatchWrap.BackgroundTransparency = 1
		swatchWrap.Size = UDim2.fromOffset(48, 48)
		swatchWrap.Parent = infoRow

		Theme.CreateSwatchPreview(
			swatchWrap,
			if coat then coat.Color else { 112, 74, 48 },
			if antler then antler.Color else { 154, 124, 92 },
			if marking and marking.Id ~= "solid" then marking.AccentColor else nil,
			48,
			if breed then breed.Category == "Magical" else false
		)

		local textCol = Instance.new("Frame")
		textCol.BackgroundTransparency = 1
		textCol.Position = UDim2.fromOffset(58, 0)
		textCol.Size = UDim2.new(1, -58, 1, 0)
		textCol.Parent = infoRow

		local titleLine = Instance.new("TextLabel")
		titleLine.BackgroundTransparency = 1
		titleLine.Size = UDim2.new(1, 0, 0, 22)
		titleLine.Font = Theme.FontHeading
		titleLine.Text =
			string.format("%s  (%s)", moose.Name, if breed then breed.Name else moose.BreedId)
		titleLine.TextColor3 = Theme.Ink
		titleLine.TextSize = 16
		titleLine.TextXAlignment = Enum.TextXAlignment.Left
		titleLine.TextTruncate = Enum.TextTruncate.AtEnd
		titleLine.Parent = textCol

		local badgesRow = Instance.new("Frame")
		badgesRow.BackgroundTransparency = 1
		badgesRow.Position = UDim2.fromOffset(0, 25)
		badgesRow.Size = UDim2.new(1, 0, 0, 22)
		badgesRow.Parent = textCol

		local bLayout = Instance.new("UIListLayout")
		bLayout.FillDirection = Enum.FillDirection.Horizontal
		bLayout.Padding = UDim.new(0, 6)
		bLayout.SortOrder = Enum.SortOrder.LayoutOrder
		bLayout.Parent = badgesRow

		local locText = if moose.Location == "paddock"
			then "Paddock"
			else string.format("Stall #%d", moose.StallIndex)
		Theme.CreateBadge(
			badgesRow,
			locText,
			if moose.Location == "paddock" then Theme.ForestPine else Theme.CreamDark,
			if moose.Location == "paddock" then Theme.White else Theme.Ink,
			1
		)
		Theme.CreateBadge(
			badgesRow,
			mood,
			Theme.GetMoodColor(mood),
			if mood == "Content" then Theme.Ink else Theme.White,
			2
		)
		Theme.CreateBadge(
			badgesRow,
			string.format("Bond Lv %d", moose.Stats.BondLevel),
			Theme.AuroraViolet,
			Theme.White,
			3
		)
		if isActive then
			Theme.CreateBadge(badgesRow, "Active", Theme.WarmGold, Theme.Ink, 4)
		end
		if deps.State.IsStallDirty(moose.StallIndex) then
			Theme.CreateBadge(
				badgesRow,
				"Stinky! Muck Out",
				Color3.fromRGB(122, 152, 56),
				Theme.White,
				5
			)
		end
		if deps.State.GetLedMooseId() == moose.Id then
			Theme.CreateBadge(badgesRow, "Leading", Color3.fromRGB(208, 152, 76), Theme.White, 6)
		end

		-- Controls row: Rename input + Save + To Stall + Paddock + Call + Gear
		local controlsRow = Instance.new("Frame")
		controlsRow.BackgroundTransparency = 1
		controlsRow.Size = UDim2.new(1, 0, 0, 40)
		controlsRow.LayoutOrder = 2
		controlsRow.Parent = card

		local ctrlLayout = Instance.new("UIListLayout")
		ctrlLayout.FillDirection = Enum.FillDirection.Horizontal
		ctrlLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		ctrlLayout.Padding = UDim.new(0, 6)
		ctrlLayout.SortOrder = Enum.SortOrder.LayoutOrder
		ctrlLayout.Parent = controlsRow

		local renameBox = Instance.new("TextBox")
		renameBox.Name = "RenameInput"
		renameBox.BackgroundColor3 = Theme.CreamLight
		renameBox.BorderSizePixel = 0
		renameBox.Size = UDim2.new(0.24, 0, 0, 34)
		renameBox.LayoutOrder = 1
		renameBox.Font = Theme.FontBold
		renameBox.PlaceholderText = "Moose name..."
		renameBox.PlaceholderColor3 = Theme.MutedInk
		renameBox.Text = nameDrafts[moose.Id] or moose.Name
		renameBox.TextColor3 = Theme.Ink
		renameBox.TextSize = 13
		renameBox.ClearTextOnFocus = false
		renameBox.Parent = controlsRow
		Theme.AddCorner(renameBox, Theme.RadiusSmall)
		Theme.AddStroke(renameBox, Theme.HoneyWood, 1.4, 0.45)
		Theme.AddPadding(renameBox, 2, 2, 8, 8)

		local boxConstraint = Instance.new("UISizeConstraint")
		boxConstraint.MinSize = Vector2.new(74, 34)
		boxConstraint.MaxSize = Vector2.new(180, 34)
		boxConstraint.Parent = renameBox

		renameBox:GetPropertyChangedSignal("Text"):Connect(function()
			if #renameBox.Text > Config.MAX_MOOSE_NAME_LENGTH then
				renameBox.Text = string.sub(renameBox.Text, 1, Config.MAX_MOOSE_NAME_LENGTH)
			end
			nameDrafts[moose.Id] = renameBox.Text
		end)

		local saveBtn = Theme.CreateButton(controlsRow, "Save", {
			Name = "SaveNameButton",
			BackgroundColor3 = Theme.HoneyWood,
			Size = UDim2.fromOffset(50, 34),
			CornerRadius = Theme.RadiusSmall,
			TextSize = 12,
			LayoutOrder = 2,
		})
		saveBtn.MouseButton1Click:Connect(function()
			local trimmed = string.gsub(renameBox.Text, "^%s*(.-)%s*$", "%1")
			if trimmed == "" then
				return
			end
			nameDrafts[moose.Id] = nil
			if deps.Remotes.RenameMoose then
				deps.Remotes.RenameMoose:FireServer({
					MooseId = moose.Id,
					Name = trimmed,
				})
			end
		end)

		local toStallBtn = Theme.CreateButton(controlsRow, "To Stall", {
			Name = "ReturnToStallButton",
			BackgroundColor3 = Theme.HoneyWoodDark,
			TextColor3 = Theme.White,
			Size = UDim2.fromOffset(68, 34),
			CornerRadius = Theme.RadiusSmall,
			TextSize = 12,
			LayoutOrder = 3,
		})
		toStallBtn.MouseButton1Click:Connect(function()
			if deps.Remotes.ReturnMooseToStall then
				deps.Remotes.ReturnMooseToStall:FireServer({
					MooseId = moose.Id,
				})
			end
		end)

		local inPaddock = moose.Location == "paddock"
		local toPaddockBtn =
			Theme.CreateButton(controlsRow, if inPaddock then "In Paddock" else "Paddock", {
				Name = "ToPaddockButton",
				BackgroundColor3 = if inPaddock then Theme.DisabledBg else Theme.CreekBlue,
				TextColor3 = if inPaddock then Theme.DisabledText else Theme.White,
				Size = UDim2.fromOffset(72, 34),
				CornerRadius = Theme.RadiusSmall,
				TextSize = 11,
				LayoutOrder = 4,
			})
		toPaddockBtn.Active = not inPaddock
		toPaddockBtn.MouseButton1Click:Connect(function()
			if inPaddock then
				return
			end
			if deps.Remotes.SetMooseLocation then
				deps.Remotes.SetMooseLocation:FireServer({
					MooseId = moose.Id,
					Location = "paddock",
				})
			end
		end)

		local callBtn = Theme.CreateButton(controlsRow, "Call", {
			Name = "CallMooseButton",
			BackgroundColor3 = Theme.ForestPine,
			Size = UDim2.fromOffset(52, 34),
			CornerRadius = Theme.RadiusSmall,
			TextSize = 12,
			LayoutOrder = 5,
		})
		callBtn.MouseButton1Click:Connect(function()
			deps.State.SetSelectedMooseId(moose.Id)
			if deps.Remotes.WhistleMoose then
				deps.Remotes.WhistleMoose:FireServer({ MooseId = moose.Id })
			end
			deps.OpenPanel(nil)
		end)

		local gearBtn = Theme.CreateButton(controlsRow, "Gear", {
			Name = "OpenGearButton",
			BackgroundColor3 = Theme.AuroraViolet,
			Size = UDim2.fromOffset(52, 34),
			CornerRadius = Theme.RadiusSmall,
			TextSize = 12,
			LayoutOrder = 6,
		})
		gearBtn.MouseButton1Click:Connect(function()
			deps.OpenPanel("GearShop", { MooseId = moose.Id })
		end)
	end
end

local function computeRenderKey(data: PlayerData?): string
	if not data then
		return ""
	end
	local parts = {
		tostring(data.Coins),
		tostring(data.UnlockedStalls),
		tostring(data.ActiveMooseId or ""),
		tostring(if storedDeps then (storedDeps.State.GetLedMooseId() or "") else ""),
		tostring(if storedDeps then storedDeps.State.IsOwner() else false),
	}
	for _, m in data.Moose do
		local dirtyFlag = if storedDeps and storedDeps.State.IsStallDirty(m.StallIndex)
			then "dirty"
			else "clean"
		table.insert(
			parts,
			string.format(
				"%s|%s|%s|%s|%d|%d|%s",
				m.Id,
				m.Name,
				m.Location,
				CareLogic.GetMood(m.Stats),
				m.Stats.BondLevel,
				m.StallIndex,
				dirtyFlag
			)
		)
	end
	return table.concat(parts, ";")
end

function RanchUI.Open(_context: any?)
	if not shell then
		return
	end
	isOpen = true
	shell.Overlay.Visible = true
	shell.PlayOpenAnim()
	lastRenderKey = ""
	rebuild()
end

function RanchUI.Close()
	isOpen = false
	if shell then
		shell.Overlay.Visible = false
	end
end

function RanchUI.IsOpen(): boolean
	return isOpen
end

function RanchUI.Init(deps: UIDeps)
	if initialized then
		return RanchUI
	end
	initialized = true
	storedDeps = deps

	local gui = Theme.CreateScreenGui("CalebRanchModal", 25)
	local createdShell = Theme.MakeModalShell(gui, "My Ranch", Theme.HoneyWood, function()
		deps.OpenPanel(nil)
	end, {
		Name = "RanchOverlay",
		Size = UDim2.fromScale(0.9, 0.84),
		MaxSize = Vector2.new(780, 560),
		MinSize = Vector2.new(300, 340),
	})
	shell = createdShell

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.FillDirection = Enum.FillDirection.Vertical
	bodyLayout.Padding = UDim.new(0, 10)
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Parent = createdShell.Body

	-- Summary & Unlock Stall header bar
	local topCard = Theme.CreateCard(createdShell.Body, {
		Name = "StallSummaryBar",
		BackgroundColor3 = Theme.CreamDark,
		StrokeColor = Theme.HoneyWood,
		StrokeThickness = 1.5,
		StrokeTransparency = 0.45,
		CornerRadius = Theme.RadiusMedium,
		Size = UDim2.new(1, 0, 0, 56),
		LayoutOrder = 1,
	})
	Theme.AddPadding(topCard, 6, 6, 12, 12)

	local summaryLbl = Instance.new("TextLabel")
	summaryLbl.BackgroundTransparency = 1
	summaryLbl.Size = UDim2.new(1, -304, 1, 0)
	summaryLbl.Font = Theme.FontHeading
	summaryLbl.Text = "Stalls: 2 / 6 unlocked"
	summaryLbl.TextColor3 = Theme.Ink
	summaryLbl.TextSize = 15
	summaryLbl.TextXAlignment = Enum.TextXAlignment.Left
	summaryLbl.TextTruncate = Enum.TextTruncate.AtEnd
	summaryLbl.Parent = topCard
	stallsSummaryLabel = summaryLbl

	local btnRow = Instance.new("Frame")
	btnRow.Name = "StallUnlockButtons"
	btnRow.BackgroundTransparency = 1
	btnRow.AnchorPoint = Vector2.new(1, 0.5)
	btnRow.Position = UDim2.fromScale(1, 0.5)
	btnRow.Size = UDim2.fromOffset(296, 38)
	btnRow.Parent = topCard

	local btnRowLayout = Instance.new("UIListLayout")
	btnRowLayout.FillDirection = Enum.FillDirection.Horizontal
	btnRowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	btnRowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	btnRowLayout.Padding = UDim.new(0, 6)
	btnRowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	btnRowLayout.Parent = btnRow

	local unlockBtn = Theme.CreateButton(btnRow, "Unlock Stall", {
		Name = "UnlockStallButton",
		BackgroundColor3 = Theme.WarmGold,
		TextColor3 = Theme.Ink,
		Size = UDim2.fromOffset(162, 36),
		CornerRadius = Theme.RadiusPill,
		TextSize = 12,
		LayoutOrder = 1,
	})
	unlockBtn.MouseButton1Click:Connect(function()
		local data: PlayerData? = deps.State.GetData()
		if not data then
			return
		end
		local canUnlock = EconomyLogic.CanUnlockNextStall(data)
		if not canUnlock then
			return
		end
		if deps.Remotes.UnlockStall then
			deps.Remotes.UnlockStall:FireServer()
		end
	end)
	unlockStallBtn = unlockBtn

	local instantBtn = Theme.CreateButton(btnRow, "Instant (R$)", {
		Name = "InstantUnlockButton",
		BackgroundColor3 = Theme.AuroraViolet,
		TextColor3 = Theme.White,
		Size = UDim2.fromOffset(124, 36),
		CornerRadius = Theme.RadiusPill,
		TextSize = 12,
		LayoutOrder = 2,
	})
	instantBtn.MouseButton1Click:Connect(function()
		local data: PlayerData? = deps.State.GetData()
		if not data or data.UnlockedStalls >= Config.MAX_STALLS then
			return
		end
		if deps.Remotes.RequestProductPurchase then
			deps.Remotes.RequestProductPurchase:FireServer({
				ProductKey = "unlock_next_stall",
			})
		end
	end)
	instantUnlockBtn = instantBtn

	-- Scrollable moose list
	local list = Instance.new("ScrollingFrame")
	list.Name = "MooseList"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Size = UDim2.new(1, 0, 1, -60)
	list.CanvasSize = UDim2.fromScale(0, 0)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 6
	list.ScrollBarImageColor3 = Theme.HoneyWood
	list.LayoutOrder = 2
	list.Parent = createdShell.Body
	Theme.AddPadding(list, 2, 6, 2, 8)

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.Padding = UDim.new(0, 8)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = list
	mooseListScroll = list

	deps.State.OnStateChanged(function()
		if not isOpen then
			return
		end
		local key = computeRenderKey(deps.State.GetData())
		if key ~= lastRenderKey then
			lastRenderKey = key
			rebuild()
		end
	end)

	return RanchUI
end

return RanchUI
