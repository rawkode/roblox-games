--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local EconomyLogic = require(Shared:WaitForChild("EconomyLogic"))
local MooseCatalog = require(Shared:WaitForChild("MooseCatalog"))
local Types = require(Shared:WaitForChild("Types"))

local Theme = require(script.Parent.Theme)

type UIDeps = Theme.UIDeps
type PlayerData = Types.PlayerData

local AdoptionUI = {}

local initialized = false
local isOpen = false
local shell: Theme.ModalShell? = nil
local storedDeps: UIDeps? = nil

local activeCategory: string = "Realistic"
local selectedBreedId: string = MooseCatalog.Breeds[1].Id
local selectedCoatId: string = MooseCatalog.Breeds[1].DefaultCoatId
local selectedMarkingId: string = MooseCatalog.Breeds[1].DefaultMarkingId
local selectedAntlerId: string = MooseCatalog.Breeds[1].DefaultAntlerId
local nameDraft: string = ""

-- UI references
local realisticTabBtn: TextButton? = nil
local magicalTabBtn: TextButton? = nil
local breedListScroll: ScrollingFrame? = nil
local previewSlot: Frame? = nil
local previewBreedTitle: TextLabel? = nil
local previewBreedDesc: TextLabel? = nil
local stallStatusBadge: Frame? = nil
local coinsPillLabel: TextLabel? = nil
local nameInput: TextBox? = nil
local customScroll: ScrollingFrame? = nil
local breakdownLabel: TextLabel? = nil
local adoptBtn: TextButton? = nil

local function selectBreed(breedId: string)
	local breed = MooseCatalog.BreedsById[breedId]
	if not breed then
		return
	end
	selectedBreedId = breed.Id
	selectedCoatId = breed.DefaultCoatId
	selectedMarkingId = breed.DefaultMarkingId
	selectedAntlerId = breed.DefaultAntlerId
end

local function updateFooter()
	local deps = storedDeps
	if not deps then
		return
	end
	local data: PlayerData? = deps.State.GetData()
	local breed = MooseCatalog.BreedsById[selectedBreedId]
	local coat = MooseCatalog.CoatsById[selectedCoatId]
	local marking = MooseCatalog.MarkingsById[selectedMarkingId]
	local antler = MooseCatalog.AntlerFinishesById[selectedAntlerId]
	if not breed or not coat or not marking or not antler then
		return
	end

	local isOwner = deps.State.IsOwner()
	local isOwnerOnly = breed.OwnerOnly == true
	local total = EconomyLogic.CalculateAdoptionCost(
		selectedBreedId,
		selectedCoatId,
		selectedMarkingId,
		selectedAntlerId
	) or (breed.Price + coat.Price + marking.Price + antler.Price)
	if isOwnerOnly and isOwner then
		total = 0
	end

	if breakdownLabel then
		if isOwnerOnly and isOwner then
			breakdownLabel.Text = "Owner Exclusive — FREE for Caleb!"
		elseif isOwnerOnly then
			breakdownLabel.Text = "Exclusive moose reserved for Caleb (the game owner)."
		else
			breakdownLabel.Text = string.format(
				"Base %s + Coat %s + Mark %s + Antlers %s  =  %s Pinecones",
				Theme.FormatCoins(breed.Price),
				Theme.FormatCoins(coat.Price),
				Theme.FormatCoins(marking.Price),
				Theme.FormatCoins(antler.Price),
				Theme.FormatCoins(total)
			)
		end
	end

	if coinsPillLabel then
		coinsPillLabel.Text = "Balance: " .. Theme.FormatCoins(if data then data.Coins else 0)
	end

	local hasFreeStall = if data then EconomyLogic.HasFreeStall(data) else false
	local usedCount = if data then #data.Moose else 0
	local unlockedCount = if data then data.UnlockedStalls else Config.STARTING_STALLS
	if stallStatusBadge then
		local lbl = stallStatusBadge:FindFirstChild("Label") :: TextLabel?
		if lbl then
			lbl.Text = string.format("Stalls: %d / %d used", usedCount, unlockedCount)
			lbl.TextColor3 = Theme.White
		end
		stallStatusBadge.BackgroundColor3 = if hasFreeStall then Theme.ForestPine else Theme.Danger
	end

	local canAfford = data ~= nil and data.Coins >= total
	if adoptBtn then
		if isOwnerOnly and not isOwner then
			adoptBtn.Text = "Caleb Only"
			Theme.SetButtonStyle(adoptBtn, Theme.AuroraViolet, Theme.White, false)
		elseif isOwnerOnly and isOwner and hasFreeStall then
			adoptBtn.Text = "Adopt Free!"
			Theme.SetButtonStyle(adoptBtn, Theme.BerryCoral, Theme.White, true)
		elseif not hasFreeStall then
			adoptBtn.Text = "No Free Stall"
			Theme.SetButtonStyle(adoptBtn, Theme.Danger, Theme.White, false)
		elseif not canAfford then
			adoptBtn.Text = string.format("Need %s", Theme.FormatCoins(total))
			Theme.SetButtonStyle(adoptBtn, Theme.WarmGold, Theme.Ink, false)
		else
			adoptBtn.Text = string.format("Adopt Moose (%s)", Theme.FormatCoins(total))
			Theme.SetButtonStyle(adoptBtn, Theme.ForestPine, Theme.White, true)
		end
	end
end

local function updatePreview()
	local breed = MooseCatalog.BreedsById[selectedBreedId]
	local coat = MooseCatalog.CoatsById[selectedCoatId]
	local marking = MooseCatalog.MarkingsById[selectedMarkingId]
	local antler = MooseCatalog.AntlerFinishesById[selectedAntlerId]
	if not breed then
		return
	end

	if previewSlot then
		Theme.ClearChildren(previewSlot)
		Theme.CreateSwatchPreview(
			previewSlot,
			if coat then coat.Color else { 112, 74, 48 },
			if antler then antler.Color else { 154, 124, 92 },
			if marking and marking.Id ~= "solid" then marking.AccentColor else nil,
			58,
			breed.Category == "Magical"
		)
	end
	if previewBreedTitle then
		previewBreedTitle.Text = breed.Name
	end
	if previewBreedDesc then
		previewBreedDesc.Text = breed.Description
	end
end

local rebuildAll: () -> ()

local function rebuildBreedList()
	local list = breedListScroll
	if not list then
		return
	end
	Theme.ClearChildren(list)

	if realisticTabBtn then
		Theme.SetButtonStyle(
			realisticTabBtn,
			if activeCategory == "Realistic" then Theme.HoneyWood else Theme.CreamDark,
			if activeCategory == "Realistic" then Theme.White else Theme.Ink,
			true
		)
	end
	if magicalTabBtn then
		Theme.SetButtonStyle(
			magicalTabBtn,
			if activeCategory == "Magical" then Theme.AuroraViolet else Theme.CreamDark,
			if activeCategory == "Magical" then Theme.White else Theme.Ink,
			true
		)
	end

	local order = 0
	for _, breed in MooseCatalog.Breeds do
		if breed.Category ~= activeCategory then
			continue
		end
		order += 1
		local isSelected = breed.Id == selectedBreedId
		local defCoat = MooseCatalog.CoatsById[breed.DefaultCoatId]
		local defAntler = MooseCatalog.AntlerFinishesById[breed.DefaultAntlerId]

		local card = Instance.new("TextButton")
		card.Name = "Breed_" .. breed.Id
		card.AutoButtonColor = false
		card.Text = ""
		card.BackgroundColor3 = if isSelected then Theme.CreamLight else Theme.Cream
		card.BorderSizePixel = 0
		card.Size = UDim2.new(1, 0, 0, 96)
		card.LayoutOrder = order
		card.Parent = list

		Theme.AddCorner(card, Theme.RadiusMedium)
		Theme.AddStroke(
			card,
			if isSelected
				then Theme.WarmGold
				elseif breed.Category == "Magical" then Theme.AuroraTeal
				else Theme.HoneyWood,
			if isSelected then 3 else 1.6,
			if isSelected then 0 else 0.42
		)
		Theme.AddPadding(card, 8, 8, 8, 8)

		local swatchHolder = Instance.new("Frame")
		swatchHolder.BackgroundTransparency = 1
		swatchHolder.Size = UDim2.fromOffset(48, 48)
		swatchHolder.Parent = card
		Theme.CreateSwatchPreview(
			swatchHolder,
			if defCoat then defCoat.Color else { 112, 74, 48 },
			if defAntler then defAntler.Color else { 154, 124, 92 },
			nil,
			48,
			breed.Category == "Magical"
		)

		local info = Instance.new("Frame")
		info.BackgroundTransparency = 1
		info.Position = UDim2.fromOffset(56, 0)
		info.Size = UDim2.new(1, -56, 1, 0)
		info.Parent = card

		local bName = Instance.new("TextLabel")
		bName.BackgroundTransparency = 1
		bName.Size = UDim2.new(1, -64, 0, 20)
		bName.Font = Theme.FontHeading
		bName.Text = breed.Name
		bName.TextColor3 = Theme.Ink
		bName.TextSize = 14
		bName.TextXAlignment = Enum.TextXAlignment.Left
		bName.TextTruncate = Enum.TextTruncate.AtEnd
		bName.Parent = info

		local isOwner = if storedDeps then storedDeps.State.IsOwner() else false
		local priceLbl = Instance.new("TextLabel")
		priceLbl.BackgroundTransparency = 1
		priceLbl.AnchorPoint = Vector2.new(1, 0)
		priceLbl.Position = UDim2.fromScale(1, 0)
		priceLbl.Size = UDim2.fromOffset(78, 20)
		priceLbl.Font = Theme.FontHeading
		if breed.OwnerOnly then
			priceLbl.Text = if isOwner then "FREE" else "Owner Only"
			priceLbl.TextColor3 = if isOwner then Theme.BerryCoral else Theme.AuroraViolet
		else
			priceLbl.Text = Theme.FormatCoins(breed.Price)
			priceLbl.TextColor3 = Theme.HoneyWood
		end
		priceLbl.TextSize = if breed.OwnerOnly then 11 else 13
		priceLbl.TextXAlignment = Enum.TextXAlignment.Right
		priceLbl.Parent = info

		-- Mini trait badges
		local tags = Instance.new("Frame")
		tags.BackgroundTransparency = 1
		tags.Position = UDim2.fromOffset(0, 21)
		tags.Size = UDim2.new(1, 0, 0, 20)
		tags.Parent = info

		local tLayout = Instance.new("UIListLayout")
		tLayout.FillDirection = Enum.FillDirection.Horizontal
		tLayout.Padding = UDim.new(0, 4)
		tLayout.Parent = tags

		if breed.OwnerOnly then
			local oBadge =
				Theme.CreateBadge(tags, "Owner Exclusive", Theme.BerryCoral, Theme.White, 0)
			oBadge.Size = UDim2.fromOffset(0, 18)
		end
		if breed.Category == "Magical" then
			local mBadge = Theme.CreateBadge(tags, "Magical", Theme.AuroraViolet, Theme.White, 1)
			mBadge.Size = UDim2.fromOffset(0, 18)
		end
		if breed.HasRoyalCrown then
			local cBadge = Theme.CreateBadge(tags, "Crown", Theme.WarmGold, Theme.Ink, 2)
			cBadge.Size = UDim2.fromOffset(0, 18)
		elseif breed.HasGlowingAntlers then
			local gBadge = Theme.CreateBadge(tags, "Glowing", Theme.AuroraTeal, Theme.Ink, 2)
			gBadge.Size = UDim2.fromOffset(0, 18)
		end
		if breed.HasWings then
			local wBadge = Theme.CreateBadge(tags, "Glide", Theme.CreekBlue, Theme.White, 3)
			wBadge.Size = UDim2.fromOffset(0, 18)
		end

		-- Stat bars
		local statsRow = Instance.new("Frame")
		statsRow.BackgroundTransparency = 1
		statsRow.Position = UDim2.fromOffset(0, 44)
		statsRow.Size = UDim2.new(1, 0, 0, 34)
		statsRow.Parent = info

		local sLayout = Instance.new("UIGridLayout")
		sLayout.CellSize = UDim2.new(0.48, 0, 0, 14)
		sLayout.CellPadding = UDim2.new(0.04, 0, 0, 4)
		sLayout.Parent = statsRow

		local function makeStatMini(lblText: string, val: number, maxVal: number, color: Color3)
			local wrap = Instance.new("Frame")
			wrap.BackgroundTransparency = 1
			wrap.Parent = statsRow

			local l = Instance.new("TextLabel")
			l.BackgroundTransparency = 1
			l.Size = UDim2.fromOffset(28, 14)
			l.Font = Theme.FontBold
			l.Text = lblText
			l.TextColor3 = Theme.MutedInk
			l.TextSize = 9
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.Parent = wrap

			local bWrap = Instance.new("Frame")
			bWrap.BackgroundTransparency = 1
			bWrap.AnchorPoint = Vector2.new(1, 0.5)
			bWrap.Position = UDim2.fromScale(1, 0.5)
			bWrap.Size = UDim2.new(1, -29, 0, 8)
			bWrap.Parent = wrap

			local bar = Theme.CreateProgressBar(bWrap, color, 8, nil)
			bar.SetProgress(math.clamp(val / maxVal, 0, 1), nil, color)
		end

		makeStatMini("Spd", breed.Stats.TopSpeed, 50, Theme.CreekBlue)
		makeStatMini("Jmp", breed.Stats.JumpPower, 65, Theme.BerryCoral)
		makeStatMini("Stm", breed.Stats.Stamina, 145, Theme.ForestPine)

		card.MouseButton1Click:Connect(function()
			selectBreed(breed.Id)
			rebuildAll()
		end)
	end
end

local function makeSectionHeader(parent: Instance, text: string, order: number)
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Size = UDim2.new(1, 0, 0, 20)
	lbl.LayoutOrder = order
	lbl.Font = Theme.FontHeading
	lbl.Text = text
	lbl.TextColor3 = Theme.Ink
	lbl.TextSize = 14
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = parent
end

local function rebuildCustomPanel()
	local scroll = customScroll
	if not scroll then
		return
	end
	Theme.ClearChildren(scroll)

	-- 1. Coat Color grid
	makeSectionHeader(scroll, "Coat Color", 1)
	local coatGrid = Instance.new("Frame")
	coatGrid.Name = "CoatGrid"
	coatGrid.BackgroundTransparency = 1
	coatGrid.AutomaticSize = Enum.AutomaticSize.Y
	coatGrid.Size = UDim2.fromScale(1, 0)
	coatGrid.LayoutOrder = 2
	coatGrid.Parent = scroll

	local cgLayout = Instance.new("UIGridLayout")
	cgLayout.CellSize = UDim2.fromOffset(78, 54)
	cgLayout.CellPadding = UDim2.fromOffset(6, 6)
	cgLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cgLayout.Parent = coatGrid

	for idx, coat in MooseCatalog.Coats do
		local isSel = coat.Id == selectedCoatId
		local tile = Instance.new("TextButton")
		tile.Name = "Coat_" .. coat.Id
		tile.AutoButtonColor = false
		tile.Text = ""
		tile.BackgroundColor3 = if isSel then Theme.CreamLight else Theme.Cream
		tile.BorderSizePixel = 0
		tile.LayoutOrder = idx
		tile.Parent = coatGrid
		Theme.AddCorner(tile, Theme.RadiusSmall)
		Theme.AddStroke(
			tile,
			if isSel
				then Theme.WarmGold
				elseif coat.Category == "Magical" then Theme.AuroraTeal
				else Theme.HoneyWood,
			if isSel then 2.8 else 1.2,
			if isSel then 0 else 0.5
		)

		local dot = Instance.new("Frame")
		dot.BackgroundColor3 = Theme.RgbToColor3(coat.Color)
		dot.BorderSizePixel = 0
		dot.AnchorPoint = Vector2.new(0.5, 0)
		dot.Position = UDim2.new(0.5, 0, 0, 5)
		dot.Size = UDim2.fromOffset(22, 22)
		dot.Parent = tile
		Theme.AddCorner(dot, Theme.RadiusPill)
		Theme.AddStroke(dot, Theme.Ink, 1, 0.72)

		local cLbl = Instance.new("TextLabel")
		cLbl.BackgroundTransparency = 1
		cLbl.Position = UDim2.fromOffset(2, 27)
		cLbl.Size = UDim2.new(1, -4, 0, 13)
		cLbl.Font = Theme.FontBold
		cLbl.Text = coat.Name
		cLbl.TextColor3 = Theme.Ink
		cLbl.TextSize = 8
		cLbl.TextTruncate = Enum.TextTruncate.AtEnd
		cLbl.Parent = tile

		local pLbl = Instance.new("TextLabel")
		pLbl.BackgroundTransparency = 1
		pLbl.Position = UDim2.fromOffset(2, 39)
		pLbl.Size = UDim2.new(1, -4, 0, 12)
		pLbl.Font = Theme.FontBody
		pLbl.Text = if coat.Price == 0 then "Free" else ("+" .. tostring(coat.Price))
		pLbl.TextColor3 = if coat.Category == "Magical"
			then Color3.fromRGB(58, 136, 126)
			else Theme.MutedInk
		pLbl.TextSize = 9
		pLbl.Parent = tile

		tile.MouseButton1Click:Connect(function()
			selectedCoatId = coat.Id
			rebuildCustomPanel()
			updatePreview()
			updateFooter()
		end)
	end

	-- 2. Markings selector pills
	makeSectionHeader(scroll, "Marking", 3)
	local markFrame = Instance.new("Frame")
	markFrame.Name = "MarkingsRow"
	markFrame.BackgroundTransparency = 1
	markFrame.AutomaticSize = Enum.AutomaticSize.Y
	markFrame.Size = UDim2.fromScale(1, 0)
	markFrame.LayoutOrder = 4
	markFrame.Parent = scroll

	local mgLayout = Instance.new("UIGridLayout")
	mgLayout.CellSize = UDim2.fromOffset(108, 34)
	mgLayout.CellPadding = UDim2.fromOffset(6, 6)
	mgLayout.SortOrder = Enum.SortOrder.LayoutOrder
	mgLayout.Parent = markFrame

	for idx, marking in MooseCatalog.Markings do
		local isSel = marking.Id == selectedMarkingId
		local label = if marking.Price == 0
			then marking.Name
			else string.format("%s (+%d)", marking.Name, marking.Price)
		local btn = Theme.CreateButton(markFrame, label, {
			Name = "Marking_" .. marking.Id,
			BackgroundColor3 = if isSel then Theme.WarmGold else Theme.CreamDark,
			TextColor3 = Theme.Ink,
			CornerRadius = Theme.RadiusPill,
			TextSize = 10,
			TextWrapped = true,
			LayoutOrder = idx,
			StrokeColor = if isSel then Theme.HoneyWoodDark else Theme.HoneyWood,
			StrokeThickness = if isSel then 2 else 1,
			StrokeTransparency = if isSel then 0.1 else 0.55,
		})
		btn.MouseButton1Click:Connect(function()
			selectedMarkingId = marking.Id
			rebuildCustomPanel()
			updatePreview()
			updateFooter()
		end)
	end

	-- 3. Antler Finish grid
	makeSectionHeader(scroll, "Antler Finish", 5)
	local antlerGrid = Instance.new("Frame")
	antlerGrid.Name = "AntlerGrid"
	antlerGrid.BackgroundTransparency = 1
	antlerGrid.AutomaticSize = Enum.AutomaticSize.Y
	antlerGrid.Size = UDim2.fromScale(1, 0)
	antlerGrid.LayoutOrder = 6
	antlerGrid.Parent = scroll

	local anLayout = Instance.new("UIGridLayout")
	anLayout.CellSize = UDim2.fromOffset(82, 54)
	anLayout.CellPadding = UDim2.fromOffset(6, 6)
	anLayout.SortOrder = Enum.SortOrder.LayoutOrder
	anLayout.Parent = antlerGrid

	for idx, antler in MooseCatalog.AntlerFinishes do
		local isSel = antler.Id == selectedAntlerId
		local tile = Instance.new("TextButton")
		tile.Name = "Antler_" .. antler.Id
		tile.AutoButtonColor = false
		tile.Text = ""
		tile.BackgroundColor3 = if isSel then Theme.CreamLight else Theme.Cream
		tile.BorderSizePixel = 0
		tile.LayoutOrder = idx
		tile.Parent = antlerGrid
		Theme.AddCorner(tile, Theme.RadiusSmall)
		Theme.AddStroke(
			tile,
			if isSel
				then Theme.WarmGold
				elseif antler.Category == "Magical" then Theme.AuroraTeal
				else Theme.HoneyWood,
			if isSel then 2.8 else 1.2,
			if isSel then 0 else 0.5
		)

		local swatch = Instance.new("Frame")
		swatch.BackgroundColor3 = Theme.RgbToColor3(antler.Color)
		swatch.BorderSizePixel = 0
		swatch.AnchorPoint = Vector2.new(0.5, 0)
		swatch.Position = UDim2.new(0.5, 0, 0, 5)
		swatch.Size = UDim2.fromOffset(22, 22)
		swatch.ClipsDescendants = true
		swatch.Parent = tile
		Theme.AddCorner(swatch, Theme.RadiusPill)
		Theme.AddStroke(swatch, Theme.Ink, 1, 0.72)

		local hi = Instance.new("Frame")
		hi.BackgroundColor3 = Theme.RgbToColor3(antler.HighlightColor)
		hi.BorderSizePixel = 0
		hi.AnchorPoint = Vector2.new(1, 0)
		hi.Position = UDim2.fromScale(1, 0)
		hi.Size = UDim2.fromScale(0.45, 1)
		hi.Parent = swatch

		local aLbl = Instance.new("TextLabel")
		aLbl.BackgroundTransparency = 1
		aLbl.Position = UDim2.fromOffset(2, 27)
		aLbl.Size = UDim2.new(1, -4, 0, 13)
		aLbl.Font = Theme.FontBold
		aLbl.Text = antler.Name
		aLbl.TextColor3 = Theme.Ink
		aLbl.TextSize = 8
		aLbl.TextTruncate = Enum.TextTruncate.AtEnd
		aLbl.Parent = tile

		local pLbl = Instance.new("TextLabel")
		pLbl.BackgroundTransparency = 1
		pLbl.Position = UDim2.fromOffset(2, 39)
		pLbl.Size = UDim2.new(1, -4, 0, 12)
		pLbl.Font = Theme.FontBody
		pLbl.Text = if antler.Price == 0 then "Free" else ("+" .. tostring(antler.Price))
		pLbl.TextColor3 = if antler.Category == "Magical"
			then Color3.fromRGB(58, 136, 126)
			else Theme.MutedInk
		pLbl.TextSize = 9
		pLbl.Parent = tile

		tile.MouseButton1Click:Connect(function()
			selectedAntlerId = antler.Id
			rebuildCustomPanel()
			updatePreview()
			updateFooter()
		end)
	end
end

rebuildAll = function()
	if not isOpen then
		return
	end
	rebuildBreedList()
	rebuildCustomPanel()
	updatePreview()
	updateFooter()
end

function AdoptionUI.Open(context: any?)
	if not shell then
		return
	end
	if type(context) == "table" then
		if type(context.Category) == "string" then
			if context.Category == "Magical" or context.Category == "Realistic" then
				activeCategory = context.Category
			end
		end
		if type(context.BreedId) == "string" and MooseCatalog.BreedsById[context.BreedId] then
			local targetBreed = MooseCatalog.BreedsById[context.BreedId]
			activeCategory = targetBreed.Category
			selectBreed(targetBreed.Id)
		end
	end
	isOpen = true
	shell.Overlay.Visible = true
	shell.PlayOpenAnim()
	rebuildAll()
end

function AdoptionUI.Close()
	isOpen = false
	if shell then
		shell.Overlay.Visible = false
	end
end

function AdoptionUI.IsOpen(): boolean
	return isOpen
end

function AdoptionUI.Init(deps: UIDeps)
	if initialized then
		return AdoptionUI
	end
	initialized = true
	storedDeps = deps

	local gui = Theme.CreateScreenGui("CalebAdoptionModal", 26)
	local createdShell = Theme.MakeModalShell(
		gui,
		"Moose Adoption Lodge",
		Theme.BerryCoral,
		function()
			deps.OpenPanel(nil)
		end,
		{
			Name = "AdoptionOverlay",
			Size = UDim2.fromScale(0.92, 0.88),
			MaxSize = Vector2.new(920, 620),
			MinSize = Vector2.new(310, 380),
		}
	)
	shell = createdShell

	-- Main split container
	local split = Instance.new("Frame")
	split.Name = "SplitContainer"
	split.BackgroundTransparency = 1
	split.Size = UDim2.new(1, 0, 1, -66)
	split.Parent = createdShell.Body

	-- Left column: Category tabs + Breed list
	local leftCol = Instance.new("Frame")
	leftCol.Name = "BreedColumn"
	leftCol.BackgroundTransparency = 1
	leftCol.Size = UDim2.new(0.41, -6, 1, 0)
	leftCol.Parent = split

	local tabRow = Instance.new("Frame")
	tabRow.BackgroundTransparency = 1
	tabRow.Size = UDim2.new(1, 0, 0, 36)
	tabRow.Parent = leftCol

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.Parent = tabRow

	local rBtn = Theme.CreateButton(tabRow, "Realistic (7)", {
		Name = "RealisticTab",
		BackgroundColor3 = Theme.HoneyWood,
		Size = UDim2.new(0.5, -3, 1, 0),
		CornerRadius = Theme.RadiusPill,
		TextSize = 13,
	})
	rBtn.MouseButton1Click:Connect(function()
		activeCategory = "Realistic"
		for _, breed in MooseCatalog.Breeds do
			if breed.Category == "Realistic" then
				selectBreed(breed.Id)
				break
			end
		end
		rebuildAll()
	end)
	realisticTabBtn = rBtn

	local mBtn = Theme.CreateButton(tabRow, "Magical (4)", {
		Name = "MagicalTab",
		BackgroundColor3 = Theme.CreamDark,
		TextColor3 = Theme.Ink,
		Size = UDim2.new(0.5, -3, 1, 0),
		CornerRadius = Theme.RadiusPill,
		TextSize = 13,
	})
	mBtn.MouseButton1Click:Connect(function()
		activeCategory = "Magical"
		for _, breed in MooseCatalog.Breeds do
			if breed.Category == "Magical" then
				selectBreed(breed.Id)
				break
			end
		end
		rebuildAll()
	end)
	magicalTabBtn = mBtn

	local bScroll = Instance.new("ScrollingFrame")
	bScroll.Name = "BreedScroll"
	bScroll.BackgroundTransparency = 1
	bScroll.BorderSizePixel = 0
	bScroll.Position = UDim2.fromOffset(0, 44)
	bScroll.Size = UDim2.new(1, 0, 1, -44)
	bScroll.CanvasSize = UDim2.fromScale(0, 0)
	bScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	bScroll.ScrollBarThickness = 5
	bScroll.ScrollBarImageColor3 = Theme.HoneyWood
	bScroll.Parent = leftCol
	Theme.AddPadding(bScroll, 2, 6, 2, 8)

	local bListLayout = Instance.new("UIListLayout")
	bListLayout.FillDirection = Enum.FillDirection.Vertical
	bListLayout.Padding = UDim.new(0, 8)
	bListLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bListLayout.Parent = bScroll
	breedListScroll = bScroll

	-- Right column: Live customization
	local rightCol = Theme.CreateCard(split, {
		Name = "CustomizeColumn",
		BackgroundColor3 = Theme.CreamLight,
		StrokeColor = Theme.HoneyWood,
		StrokeThickness = 1.6,
		StrokeTransparency = 0.45,
		CornerRadius = Theme.RadiusMedium,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.59, -6, 1, 0),
	})
	Theme.AddPadding(rightCol, 10, 10, 12, 12)

	-- Preview Header
	local previewHeader = Instance.new("Frame")
	previewHeader.BackgroundTransparency = 1
	previewHeader.Size = UDim2.new(1, 0, 0, 64)
	previewHeader.Parent = rightCol

	local pSlot = Instance.new("Frame")
	pSlot.BackgroundTransparency = 1
	pSlot.Size = UDim2.fromOffset(58, 58)
	pSlot.Parent = previewHeader
	previewSlot = pSlot

	local pInfo = Instance.new("Frame")
	pInfo.BackgroundTransparency = 1
	pInfo.Position = UDim2.fromOffset(68, 0)
	pInfo.Size = UDim2.new(1, -68, 1, 0)
	pInfo.Parent = previewHeader

	local pTitle = Instance.new("TextLabel")
	pTitle.BackgroundTransparency = 1
	pTitle.Size = UDim2.new(1, -120, 0, 22)
	pTitle.Font = Theme.FontHeading
	pTitle.Text = ""
	pTitle.TextColor3 = Theme.Ink
	pTitle.TextSize = 18
	pTitle.TextXAlignment = Enum.TextXAlignment.Left
	pTitle.TextTruncate = Enum.TextTruncate.AtEnd
	pTitle.Parent = pInfo
	previewBreedTitle = pTitle

	local pBadge = Theme.CreateBadge(pInfo, "Stalls: 0 / 2 used", Theme.ForestPine, Theme.White)
	pBadge.AnchorPoint = Vector2.new(1, 0)
	pBadge.Position = UDim2.fromScale(1, 0)
	stallStatusBadge = pBadge

	local pDesc = Instance.new("TextLabel")
	pDesc.BackgroundTransparency = 1
	pDesc.Position = UDim2.fromOffset(0, 23)
	pDesc.Size = UDim2.new(1, 0, 0, 36)
	pDesc.Font = Theme.FontBody
	pDesc.Text = ""
	pDesc.TextColor3 = Theme.MutedInk
	pDesc.TextSize = 11
	pDesc.TextWrapped = true
	pDesc.TextXAlignment = Enum.TextXAlignment.Left
	pDesc.TextYAlignment = Enum.TextYAlignment.Top
	pDesc.Parent = pInfo
	previewBreedDesc = pDesc

	-- Moose Name input row
	local nameRow = Instance.new("Frame")
	nameRow.BackgroundTransparency = 1
	nameRow.Position = UDim2.fromOffset(0, 68)
	nameRow.Size = UDim2.new(1, 0, 0, 34)
	nameRow.Parent = rightCol

	local nLbl = Instance.new("TextLabel")
	nLbl.BackgroundTransparency = 1
	nLbl.Size = UDim2.fromOffset(52, 34)
	nLbl.Font = Theme.FontHeading
	nLbl.Text = "Name:"
	nLbl.TextColor3 = Theme.Ink
	nLbl.TextSize = 14
	nLbl.TextXAlignment = Enum.TextXAlignment.Left
	nLbl.Parent = nameRow

	local nBox = Instance.new("TextBox")
	nBox.Name = "AdoptNameInput"
	nBox.BackgroundColor3 = Theme.Cream
	nBox.BorderSizePixel = 0
	nBox.Position = UDim2.fromOffset(54, 0)
	nBox.Size = UDim2.new(1, -54, 1, 0)
	nBox.Font = Theme.FontBold
	nBox.PlaceholderText = "Name your new moose..."
	nBox.PlaceholderColor3 = Theme.MutedInk
	nBox.Text = nameDraft
	nBox.TextColor3 = Theme.Ink
	nBox.TextSize = 14
	nBox.ClearTextOnFocus = false
	nBox.Parent = nameRow
	Theme.AddCorner(nBox, Theme.RadiusSmall)
	Theme.AddStroke(nBox, Theme.HoneyWood, 1.4, 0.4)
	Theme.AddPadding(nBox, 2, 2, 8, 8)
	nBox:GetPropertyChangedSignal("Text"):Connect(function()
		if #nBox.Text > Config.MAX_MOOSE_NAME_LENGTH then
			nBox.Text = string.sub(nBox.Text, 1, Config.MAX_MOOSE_NAME_LENGTH)
		end
		nameDraft = nBox.Text
	end)
	nameInput = nBox

	-- Scrollable customization options
	local cScroll = Instance.new("ScrollingFrame")
	cScroll.Name = "CustomScroll"
	cScroll.BackgroundTransparency = 1
	cScroll.BorderSizePixel = 0
	cScroll.Position = UDim2.fromOffset(0, 110)
	cScroll.Size = UDim2.new(1, 0, 1, -110)
	cScroll.CanvasSize = UDim2.fromScale(0, 0)
	cScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	cScroll.ScrollBarThickness = 5
	cScroll.ScrollBarImageColor3 = Theme.HoneyWood
	cScroll.Parent = rightCol
	Theme.AddPadding(cScroll, 2, 8, 2, 8)

	local cLayout = Instance.new("UIListLayout")
	cLayout.FillDirection = Enum.FillDirection.Vertical
	cLayout.Padding = UDim.new(0, 8)
	cLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cLayout.Parent = cScroll
	customScroll = cScroll

	-- Sticky bottom footer with live cost breakdown & Adopt CTA
	local footer = Theme.CreateCard(createdShell.Body, {
		Name = "AdoptionFooter",
		BackgroundColor3 = Theme.CreamDark,
		StrokeColor = Theme.HoneyWood,
		StrokeThickness = 1.6,
		StrokeTransparency = 0.4,
		CornerRadius = Theme.RadiusMedium,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 56),
	})
	Theme.AddPadding(footer, 6, 6, 12, 12)

	local bLabel = Instance.new("TextLabel")
	bLabel.BackgroundTransparency = 1
	bLabel.Size = UDim2.new(1, -295, 0, 22)
	bLabel.Font = Theme.FontBold
	bLabel.Text = ""
	bLabel.TextColor3 = Theme.Ink
	bLabel.TextSize = 12
	bLabel.TextXAlignment = Enum.TextXAlignment.Left
	bLabel.TextTruncate = Enum.TextTruncate.AtEnd
	bLabel.Parent = footer
	breakdownLabel = bLabel

	local cLabel = Instance.new("TextLabel")
	cLabel.BackgroundTransparency = 1
	cLabel.Position = UDim2.fromOffset(0, 22)
	cLabel.Size = UDim2.new(1, -295, 0, 18)
	cLabel.Font = Theme.FontBody
	cLabel.Text = "Balance: 0"
	cLabel.TextColor3 = Theme.MutedInk
	cLabel.TextSize = 11
	cLabel.TextXAlignment = Enum.TextXAlignment.Left
	cLabel.Parent = footer
	coinsPillLabel = cLabel

	local shopBtn = Theme.CreateButton(footer, "Shop", {
		Name = "OpenRobuxShopButton",
		BackgroundColor3 = Theme.WarmGold,
		TextColor3 = Theme.Ink,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -203, 0.5, 0),
		Size = UDim2.fromOffset(82, 36),
		CornerRadius = Theme.RadiusPill,
		TextSize = 12,
	})
	shopBtn.MouseButton1Click:Connect(function()
		deps.OpenPanel("RobuxShop")
	end)

	local aBtn = Theme.CreateButton(footer, "Adopt Moose", {
		Name = "AdoptSubmitButton",
		BackgroundColor3 = Theme.ForestPine,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(195, 40),
		CornerRadius = Theme.RadiusPill,
		TextSize = 14,
	})
	aBtn.MouseButton1Click:Connect(function()
		local data: PlayerData? = deps.State.GetData()
		local breed = MooseCatalog.BreedsById[selectedBreedId]
		if not data or not breed then
			return
		end
		local isOwner = deps.State.IsOwner()
		local isOwnerOnly = breed.OwnerOnly == true
		if isOwnerOnly and not isOwner then
			return
		end
		local hasFreeStall = EconomyLogic.HasFreeStall(data)
		local total = EconomyLogic.CalculateAdoptionCost(
			selectedBreedId,
			selectedCoatId,
			selectedMarkingId,
			selectedAntlerId
		)
		if isOwnerOnly and isOwner then
			total = 0
		end
		if not hasFreeStall or not total or data.Coins < total then
			return
		end

		local chosenName =
			string.gsub(if nameInput then nameInput.Text else nameDraft, "^%s*(.-)%s*$", "%1")
		if chosenName == "" then
			chosenName = breed.Name
		end

		if deps.Remotes.AdoptMoose then
			deps.Remotes.AdoptMoose:FireServer({
				BreedId = selectedBreedId,
				CoatId = selectedCoatId,
				MarkingId = selectedMarkingId,
				AntlerId = selectedAntlerId,
				Name = chosenName,
			})
		end
		nameDraft = ""
		if nameInput then
			nameInput.Text = ""
		end
		deps.OpenPanel(nil)
	end)
	adoptBtn = aBtn

	-- Responsive stacking for narrow mobile screens
	local camera = workspace.CurrentCamera
	if camera then
		local function updateResponsive()
			local isNarrow = camera.ViewportSize.X < 620
			if isNarrow then
				leftCol.Size = UDim2.new(1, 0, 0.36, -4)
				leftCol.Position = UDim2.fromScale(0, 0)
				rightCol.AnchorPoint = Vector2.new(0, 1)
				rightCol.Position = UDim2.fromScale(0, 1)
				rightCol.Size = UDim2.new(1, 0, 0.64, -4)
			else
				leftCol.Size = UDim2.new(0.41, -6, 1, 0)
				leftCol.Position = UDim2.fromScale(0, 0)
				rightCol.AnchorPoint = Vector2.new(1, 0)
				rightCol.Position = UDim2.fromScale(1, 0)
				rightCol.Size = UDim2.new(0.59, -6, 1, 0)
			end
		end
		updateResponsive()
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsive)
	end

	deps.State.OnStateChanged(function()
		if isOpen then
			rebuildBreedList()
			updateFooter()
		end
	end)

	return AdoptionUI
end

return AdoptionUI
