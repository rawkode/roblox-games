--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local EconomyLogic = require(Shared:WaitForChild("EconomyLogic"))
local Icons = require(Shared:WaitForChild("Icons"))
local MooseCatalog = require(Shared:WaitForChild("MooseCatalog"))
local Types = require(Shared:WaitForChild("Types"))

local MoosePortrait = require(script.Parent.MoosePortrait)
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
		breakdownLabel.Text = if isOwnerOnly
			then Icons.Crown .. " " .. (if isOwner then Icons.Gift else Icons.Locked)
			else Icons.Price(total)
	end

	if coinsPillLabel then
		coinsPillLabel.Text = Icons.Coin .. " " .. Theme.FormatCoins(if data then data.Coins else 0)
	end

	local hasFreeStall = if data then EconomyLogic.HasFreeStall(data) else false
	local usedCount = if data then #data.Moose else 0
	local unlockedCount = if data then data.UnlockedStalls else Config.STARTING_STALLS
	if stallStatusBadge then
		local lbl = stallStatusBadge:FindFirstChild("Label") :: TextLabel?
		if lbl then
			lbl.Text = string.format("%s %d/%d", Icons.Stall, usedCount, unlockedCount)
			lbl.TextColor3 = Theme.White
		end
		stallStatusBadge.BackgroundColor3 = if hasFreeStall then Theme.ForestPine else Theme.Danger
	end

	local canAfford = data ~= nil and data.Coins >= total
	if adoptBtn then
		if isOwnerOnly and not isOwner then
			adoptBtn.Text = Icons.Crown .. Icons.Locked
			Theme.SetButtonStyle(adoptBtn, Theme.AuroraViolet, Theme.White, false)
		elseif isOwnerOnly and isOwner and hasFreeStall then
			adoptBtn.Text = Icons.Adopt .. Icons.Gift
			Theme.SetButtonStyle(adoptBtn, Theme.BerryCoral, Theme.White, true)
		elseif not hasFreeStall then
			adoptBtn.Text = Icons.Stall .. Icons.No
			Theme.SetButtonStyle(adoptBtn, Theme.Danger, Theme.White, false)
		elseif not canAfford then
			adoptBtn.Text = Icons.Coin .. Icons.No
			Theme.SetButtonStyle(adoptBtn, Theme.WarmGold, Theme.Ink, false)
		else
			adoptBtn.Text = Icons.Adopt .. Icons.Yes
			Theme.SetButtonStyle(adoptBtn, Theme.ForestPine, Theme.White, true)
		end
	end
end

local function updatePreview()
	local breed = MooseCatalog.BreedsById[selectedBreedId]
	if not breed then
		return
	end

	if previewSlot then
		Theme.ClearChildren(previewSlot)
		MoosePortrait.Create(previewSlot, {
			BreedId = selectedBreedId,
			CoatId = selectedCoatId,
			MarkingId = selectedMarkingId,
			AntlerId = selectedAntlerId,
		}, 104)
	end
	if previewBreedTitle then
		previewBreedTitle.Text = breed.Name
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
			if activeCategory == "Realistic" then Theme.WarmGold else Theme.CreamDark,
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

		local card = Instance.new("TextButton")
		card.Name = "Breed_" .. breed.Id
		card.AutoButtonColor = false
		card.Text = ""
		card.BackgroundColor3 = if isSelected then Theme.CreamLight else Theme.Cream
		card.BorderSizePixel = 0
		card.Size = UDim2.new(1, 0, 0, 108)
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
		swatchHolder.Size = UDim2.fromOffset(88, 88)
		swatchHolder.Parent = card
		MoosePortrait.Create(swatchHolder, {
			BreedId = breed.Id,
			CoatId = breed.DefaultCoatId,
			MarkingId = breed.DefaultMarkingId,
			AntlerId = breed.DefaultAntlerId,
		}, 88)

		local info = Instance.new("Frame")
		info.BackgroundTransparency = 1
		info.Position = UDim2.fromOffset(98, 0)
		info.Size = UDim2.new(1, -98, 1, 0)
		info.Parent = card

		local isOwner = if storedDeps then storedDeps.State.IsOwner() else false
		local priceLbl = Instance.new("TextLabel")
		priceLbl.BackgroundTransparency = 1
		priceLbl.Size = UDim2.new(1, 0, 0, 28)
		priceLbl.Font = Theme.FontHeading
		if breed.OwnerOnly then
			priceLbl.Text = Icons.Crown .. (if isOwner then Icons.Gift else Icons.Locked)
			priceLbl.TextColor3 = if isOwner then Theme.BerryCoral else Theme.AuroraViolet
		else
			priceLbl.Text = Icons.Price(breed.Price)
			priceLbl.TextColor3 = Theme.HoneyWood
		end
		priceLbl.TextSize = 20
		priceLbl.TextXAlignment = Enum.TextXAlignment.Left
		priceLbl.Parent = info

		if breed.CanGlide then
			local glideLbl = Instance.new("TextLabel")
			glideLbl.Name = "CanGlide"
			glideLbl.BackgroundTransparency = 1
			glideLbl.AnchorPoint = Vector2.new(1, 0)
			glideLbl.Position = UDim2.fromScale(1, 0)
			glideLbl.Size = UDim2.fromOffset(32, 28)
			glideLbl.Font = Theme.FontHeading
			glideLbl.Text = Icons.Glide
			glideLbl.TextSize = 24
			glideLbl.Parent = info
		end

		-- Stat bars
		local statsRow = Instance.new("Frame")
		statsRow.BackgroundTransparency = 1
		statsRow.Position = UDim2.fromOffset(0, 32)
		statsRow.Size = UDim2.new(1, 0, 0, 58)
		statsRow.Parent = info

		local sLayout = Instance.new("UIGridLayout")
		sLayout.CellSize = UDim2.new(1, 0, 0, 17)
		sLayout.CellPadding = UDim2.fromOffset(0, 3)
		sLayout.Parent = statsRow

		local function makeStatMini(icon: string, val: number, maxVal: number, color: Color3)
			local wrap = Instance.new("Frame")
			wrap.BackgroundTransparency = 1
			wrap.Parent = statsRow

			local l = Instance.new("TextLabel")
			l.BackgroundTransparency = 1
			l.Size = UDim2.fromOffset(26, 17)
			l.Font = Theme.FontBold
			l.Text = icon
			l.TextColor3 = Theme.MutedInk
			l.TextSize = 15
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.Parent = wrap

			local bWrap = Instance.new("Frame")
			bWrap.BackgroundTransparency = 1
			bWrap.AnchorPoint = Vector2.new(1, 0.5)
			bWrap.Position = UDim2.fromScale(1, 0.5)
			bWrap.Size = UDim2.new(1, -30, 0, 11)
			bWrap.Parent = wrap

			local bar = Theme.CreateProgressBar(bWrap, color, 11, nil)
			bar.SetProgress(math.clamp(val / maxVal, 0, 1), nil, color)
		end

		makeStatMini(Icons.Speed, breed.Stats.TopSpeed, 50, Theme.CreekBlue)
		makeStatMini(Icons.Jump, breed.Stats.JumpPower, 65, Theme.BerryCoral)
		makeStatMini(Icons.Stamina, breed.Stats.Stamina, 145, Theme.ForestPine)

		card.MouseButton1Click:Connect(function()
			selectBreed(breed.Id)
			rebuildAll()
		end)
	end
end

local function optionLabel(price: number, isSelected: boolean): string
	if isSelected then
		return Icons.Yes
	end
	return if price == 0 then "" else Icons.Price(price)
end

local function rebuildCustomPanel()
	local scroll = customScroll
	if not scroll then
		return
	end
	Theme.ClearChildren(scroll)

	-- 1. Coat Color grid
	local coatGrid = Instance.new("Frame")
	coatGrid.Name = "CoatGrid"
	coatGrid.BackgroundTransparency = 1
	coatGrid.AutomaticSize = Enum.AutomaticSize.Y
	coatGrid.Size = UDim2.fromScale(1, 0)
	coatGrid.LayoutOrder = 2
	coatGrid.Parent = scroll

	local cgLayout = Instance.new("UIGridLayout")
	cgLayout.CellSize = UDim2.fromOffset(64, 66)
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
		dot.Size = UDim2.fromOffset(36, 36)
		dot.Parent = tile
		Theme.AddCorner(dot, Theme.RadiusPill)
		Theme.AddStroke(dot, Theme.Ink, 1, 0.72)

		local pLbl = Instance.new("TextLabel")
		pLbl.BackgroundTransparency = 1
		pLbl.Position = UDim2.fromOffset(2, 44)
		pLbl.Size = UDim2.new(1, -4, 0, 18)
		pLbl.Font = Theme.FontHeading
		pLbl.Text = optionLabel(coat.Price, isSel)
		pLbl.TextColor3 = if coat.Category == "Magical"
			then Color3.fromRGB(58, 136, 126)
			else Theme.MutedInk
		pLbl.TextSize = 14
		pLbl.Parent = tile

		tile.MouseButton1Click:Connect(function()
			selectedCoatId = coat.Id
			rebuildCustomPanel()
			updatePreview()
			updateFooter()
		end)
	end

	-- 2. Markings selector pills
	local markFrame = Instance.new("Frame")
	markFrame.Name = "MarkingsRow"
	markFrame.BackgroundTransparency = 1
	markFrame.AutomaticSize = Enum.AutomaticSize.Y
	markFrame.Size = UDim2.fromScale(1, 0)
	markFrame.LayoutOrder = 4
	markFrame.Parent = scroll

	local mgLayout = Instance.new("UIGridLayout")
	mgLayout.CellSize = UDim2.fromOffset(88, 106)
	mgLayout.CellPadding = UDim2.fromOffset(6, 6)
	mgLayout.SortOrder = Enum.SortOrder.LayoutOrder
	mgLayout.Parent = markFrame

	for idx, marking in MooseCatalog.Markings do
		local isSel = marking.Id == selectedMarkingId
		local btn = Theme.CreateButton(markFrame, "", {
			Name = "Marking_" .. marking.Id,
			BackgroundColor3 = if isSel then Theme.CreamLight else Theme.Cream,
			CornerRadius = Theme.RadiusSmall,
			LayoutOrder = idx,
			StrokeColor = if isSel then Theme.WarmGold else Theme.HoneyWood,
			StrokeThickness = if isSel then 2.8 else 1.2,
			StrokeTransparency = if isSel then 0 else 0.5,
		})
		local picture = Instance.new("Frame")
		picture.BackgroundTransparency = 1
		picture.AnchorPoint = Vector2.new(0.5, 0)
		picture.Position = UDim2.new(0.5, 0, 0, 5)
		picture.Size = UDim2.fromOffset(76, 76)
		picture.Parent = btn
		MoosePortrait.Create(picture, {
			BreedId = selectedBreedId,
			CoatId = selectedCoatId,
			MarkingId = marking.Id,
			AntlerId = selectedAntlerId,
		}, 76)
		local mLbl = Instance.new("TextLabel")
		mLbl.BackgroundTransparency = 1
		mLbl.Position = UDim2.fromOffset(2, 84)
		mLbl.Size = UDim2.new(1, -4, 0, 18)
		mLbl.Font = Theme.FontHeading
		mLbl.Text = optionLabel(marking.Price, isSel)
		mLbl.TextColor3 = Theme.MutedInk
		mLbl.TextSize = 14
		mLbl.Parent = btn
		btn.MouseButton1Click:Connect(function()
			selectedMarkingId = marking.Id
			rebuildCustomPanel()
			updatePreview()
			updateFooter()
		end)
	end

	-- 3. Antler Finish grid
	local antlerGrid = Instance.new("Frame")
	antlerGrid.Name = "AntlerGrid"
	antlerGrid.BackgroundTransparency = 1
	antlerGrid.AutomaticSize = Enum.AutomaticSize.Y
	antlerGrid.Size = UDim2.fromScale(1, 0)
	antlerGrid.LayoutOrder = 6
	antlerGrid.Parent = scroll

	local anLayout = Instance.new("UIGridLayout")
	anLayout.CellSize = UDim2.fromOffset(64, 66)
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
		swatch.Size = UDim2.fromOffset(36, 36)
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

		local pLbl = Instance.new("TextLabel")
		pLbl.BackgroundTransparency = 1
		pLbl.Position = UDim2.fromOffset(2, 44)
		pLbl.Size = UDim2.new(1, -4, 0, 18)
		pLbl.Font = Theme.FontHeading
		pLbl.Text = optionLabel(antler.Price, isSel)
		pLbl.TextColor3 = if antler.Category == "Magical"
			then Color3.fromRGB(58, 136, 126)
			else Theme.MutedInk
		pLbl.TextSize = 14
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
	local createdShell = Theme.MakeModalShell(gui, Icons.Adopt, Theme.BerryCoral, function()
		deps.OpenPanel(nil)
	end, {
		Name = "AdoptionOverlay",
		Size = UDim2.fromScale(0.92, 0.88),
		MaxSize = Vector2.new(920, 620),
		MinSize = Vector2.new(310, 380),
	})
	shell = createdShell

	-- Main split container
	local split = Instance.new("Frame")
	split.Name = "SplitContainer"
	split.BackgroundTransparency = 1
	split.Size = UDim2.new(1, 0, 1, -74)
	split.Parent = createdShell.Body

	-- Left column: Category tabs + Breed list
	local leftCol = Instance.new("Frame")
	leftCol.Name = "BreedColumn"
	leftCol.BackgroundTransparency = 1
	leftCol.Size = UDim2.new(0.41, -6, 1, 0)
	leftCol.Parent = split

	local tabRow = Instance.new("Frame")
	tabRow.BackgroundTransparency = 1
	tabRow.Size = UDim2.new(1, 0, 0, 44)
	tabRow.Parent = leftCol

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.Parent = tabRow

	local rBtn = Theme.CreateButton(tabRow, Icons.Moose, {
		Name = "RealisticTab",
		BackgroundColor3 = Theme.WarmGold,
		Size = UDim2.new(0.5, -3, 1, 0),
		CornerRadius = Theme.RadiusPill,
		TextSize = 24,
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

	local mBtn = Theme.CreateButton(tabRow, Icons.Moose .. Icons.Magic, {
		Name = "MagicalTab",
		BackgroundColor3 = Theme.CreamDark,
		TextColor3 = Theme.Ink,
		Size = UDim2.new(0.5, -3, 1, 0),
		CornerRadius = Theme.RadiusPill,
		TextSize = 24,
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
	bScroll.Position = UDim2.fromOffset(0, 52)
	bScroll.Size = UDim2.new(1, 0, 1, -52)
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
	previewHeader.Size = UDim2.new(1, 0, 0, 108)
	previewHeader.Parent = rightCol

	local pSlot = Instance.new("Frame")
	pSlot.BackgroundTransparency = 1
	pSlot.Size = UDim2.fromOffset(104, 104)
	pSlot.Parent = previewHeader
	previewSlot = pSlot

	local pInfo = Instance.new("Frame")
	pInfo.BackgroundTransparency = 1
	pInfo.Position = UDim2.fromOffset(116, 0)
	pInfo.Size = UDim2.new(1, -116, 1, 0)
	pInfo.Parent = previewHeader

	local pTitle = Instance.new("TextLabel")
	pTitle.BackgroundTransparency = 1
	pTitle.Size = UDim2.new(1, 0, 0, 22)
	pTitle.Font = Theme.FontHeading
	pTitle.Text = ""
	pTitle.TextColor3 = Theme.Ink
	pTitle.TextSize = 15
	pTitle.TextXAlignment = Enum.TextXAlignment.Left
	pTitle.TextTruncate = Enum.TextTruncate.AtEnd
	pTitle.Parent = pInfo
	previewBreedTitle = pTitle

	local pBadge = Theme.CreateBadge(pInfo, Icons.Stall, Theme.ForestPine, Theme.White)
	pBadge.Position = UDim2.fromOffset(0, 28)
	stallStatusBadge = pBadge

	-- Moose Name input row
	local nameRow = Instance.new("Frame")
	nameRow.BackgroundTransparency = 1
	nameRow.Position = UDim2.fromOffset(0, 62)
	nameRow.Size = UDim2.new(1, 0, 0, 34)
	nameRow.Parent = pInfo

	local nLbl = Instance.new("TextLabel")
	nLbl.BackgroundTransparency = 1
	nLbl.Size = UDim2.fromOffset(32, 34)
	nLbl.Font = Theme.FontHeading
	nLbl.Text = Icons.Name
	nLbl.TextColor3 = Theme.Ink
	nLbl.TextSize = 22
	nLbl.TextXAlignment = Enum.TextXAlignment.Left
	nLbl.Parent = nameRow

	local nBox = Instance.new("TextBox")
	nBox.Name = "AdoptNameInput"
	nBox.BackgroundColor3 = Theme.Cream
	nBox.BorderSizePixel = 0
	nBox.Position = UDim2.fromOffset(36, 0)
	nBox.Size = UDim2.new(1, -36, 1, 0)
	nBox.Font = Theme.FontBold
	nBox.PlaceholderText = ""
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
	cScroll.Position = UDim2.fromOffset(0, 116)
	cScroll.Size = UDim2.new(1, 0, 1, -116)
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
		Size = UDim2.new(1, 0, 0, 66),
	})
	Theme.AddPadding(footer, 6, 6, 12, 12)

	local bLabel = Instance.new("TextLabel")
	bLabel.BackgroundTransparency = 1
	bLabel.Size = UDim2.new(1, -240, 0, 30)
	bLabel.Font = Theme.FontBold
	bLabel.Text = ""
	bLabel.TextColor3 = Theme.Ink
	bLabel.TextSize = 24
	bLabel.TextXAlignment = Enum.TextXAlignment.Left
	bLabel.TextTruncate = Enum.TextTruncate.AtEnd
	bLabel.Parent = footer
	breakdownLabel = bLabel

	local cLabel = Instance.new("TextLabel")
	cLabel.BackgroundTransparency = 1
	cLabel.Position = UDim2.fromOffset(0, 32)
	cLabel.Size = UDim2.new(1, -240, 0, 20)
	cLabel.Font = Theme.FontBody
	cLabel.Text = ""
	cLabel.TextColor3 = Theme.MutedInk
	cLabel.TextSize = 14
	cLabel.TextXAlignment = Enum.TextXAlignment.Left
	cLabel.Parent = footer
	coinsPillLabel = cLabel

	local shopBtn = Theme.CreateButton(footer, "R$", {
		Name = "OpenRobuxShopButton",
		BackgroundColor3 = Theme.WarmGold,
		TextColor3 = Theme.Ink,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -164, 0.5, 0),
		Size = UDim2.fromOffset(60, 44),
		CornerRadius = Theme.RadiusPill,
		TextSize = 18,
	})
	shopBtn.MouseButton1Click:Connect(function()
		deps.OpenPanel("RobuxShop")
	end)

	local aBtn = Theme.CreateButton(footer, Icons.Adopt, {
		Name = "AdoptSubmitButton",
		BackgroundColor3 = Theme.ForestPine,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(152, 50),
		CornerRadius = Theme.RadiusPill,
		TextSize = 28,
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
