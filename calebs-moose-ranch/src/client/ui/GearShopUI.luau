--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyLogic = require(Shared:WaitForChild("EconomyLogic"))
local Icons = require(Shared:WaitForChild("Icons"))
local MonetizationConfig = require(Shared:WaitForChild("MonetizationConfig"))
local MonetizationLogic = require(Shared:WaitForChild("MonetizationLogic"))
local MooseCatalog = require(Shared:WaitForChild("MooseCatalog"))
local Types = require(Shared:WaitForChild("Types"))

local MoosePortrait = require(script.Parent.MoosePortrait)
local Theme = require(script.Parent.Theme)

type UIDeps = Theme.UIDeps
type PlayerData = Types.PlayerData
type MooseData = Types.MooseData
type TackData = Types.TackData

local GearShopUI = {}

local initialized = false
local isOpen = false
local shell: Theme.ModalShell? = nil
local storedDeps: UIDeps? = nil

local activeTab: string = "Treats"
local selectedMooseId: string? = nil

type PendingEquip = {
	MooseId: string,
	ItemType: string, -- "Color" | "Accessory"
	ItemId: string,
	Slot: string, -- "SaddleColorId" | "BlanketColorId" | "BridleColorId" | "AccessoryId"
}
local pendingEquip: PendingEquip? = nil

-- UI references
local treatsTabBtn: TextButton? = nil
local gearTabBtn: TextButton? = nil
local coinsLabel: TextLabel? = nil
local contentScroll: ScrollingFrame? = nil

local function cloneTack(tack: TackData): TackData
	return {
		SaddleColorId = tack.SaddleColorId,
		BlanketColorId = tack.BlanketColorId,
		BridleColorId = tack.BridleColorId,
		AccessoryId = tack.AccessoryId,
	}
end

local function ensureValidMoose(data: PlayerData): MooseData?
	if selectedMooseId then
		for _, m in data.Moose do
			if m.Id == selectedMooseId then
				return m
			end
		end
	end
	if data.ActiveMooseId then
		for _, m in data.Moose do
			if m.Id == data.ActiveMooseId then
				selectedMooseId = m.Id
				return m
			end
		end
	end
	if #data.Moose > 0 then
		selectedMooseId = data.Moose[1].Id
		return data.Moose[1]
	end
	selectedMooseId = nil
	return nil
end

local function makeSectionTitle(parent: Instance, text: string, order: number)
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Size = UDim2.new(1, 0, 0, 36)
	lbl.LayoutOrder = order
	lbl.Font = Theme.FontHeading
	lbl.Text = text
	lbl.TextColor3 = Theme.Ink
	lbl.TextSize = 30
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = parent
end

local function equipTackSlot(moose: MooseData, slot: string, itemId: string)
	local deps = storedDeps
	if not deps or not deps.Remotes.UpdateMooseTack then
		return
	end
	local updated = cloneTack(moose.Tack)
	if slot == "SaddleColorId" then
		updated.SaddleColorId = itemId
	elseif slot == "BlanketColorId" then
		updated.BlanketColorId = itemId
	elseif slot == "BridleColorId" then
		updated.BridleColorId = itemId
	elseif slot == "AccessoryId" then
		updated.AccessoryId = itemId
	end
	deps.Remotes.UpdateMooseTack:FireServer({
		MooseId = moose.Id,
		Tack = updated,
	})
end

local rebuild: () -> ()

local function buildTreatsTab(parent: ScrollingFrame, data: PlayerData)
	local deps = storedDeps
	if not deps then
		return
	end

	local treatBundle = MonetizationConfig.ProductsById["treat_bundle"]
	if treatBundle then
		local isOwner = deps.State.IsOwner()
		local bundleCard = Theme.CreateCard(parent, {
			Name = "TreatBundleCard",
			BackgroundColor3 = Color3.fromRGB(255, 244, 218),
			StrokeColor = Theme.WarmGold,
			StrokeThickness = 2.2,
			StrokeTransparency = 0.1,
			CornerRadius = Theme.RadiusMedium,
			Size = UDim2.new(1, 0, 0, 74),
			LayoutOrder = 0,
		})
		Theme.AddPadding(bundleCard, 10, 10, 12, 12)

		local bTitle = Instance.new("TextLabel")
		bTitle.BackgroundTransparency = 1
		bTitle.Size = UDim2.new(1, -150, 0, 22)
		bTitle.Font = Theme.FontHeading
		bTitle.Text = treatBundle.Name
		bTitle.TextColor3 = Theme.Ink
		bTitle.TextSize = 15
		bTitle.TextXAlignment = Enum.TextXAlignment.Left
		bTitle.TextTruncate = Enum.TextTruncate.AtEnd
		bTitle.Parent = bundleCard

		local bDesc = Instance.new("TextLabel")
		bDesc.BackgroundTransparency = 1
		bDesc.Position = UDim2.fromOffset(0, 23)
		bDesc.Size = UDim2.new(1, -150, 0, 26)
		bDesc.Font = Theme.FontBold
		bDesc.Text = treatBundle.Description
		bDesc.TextColor3 = Theme.MutedInk
		bDesc.TextSize = 11
		bDesc.TextWrapped = true
		bDesc.TextXAlignment = Enum.TextXAlignment.Left
		bDesc.Parent = bundleCard

		local bundleBtn = Theme.CreateButton(bundleCard, if isOwner then Icons.Gift else "R$", {
			Name = "BuyTreatBundleButton",
			BackgroundColor3 = if isOwner then Theme.BerryCoral else Theme.WarmGold,
			TextColor3 = if isOwner then Theme.White else Theme.Ink,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(136, 36),
			CornerRadius = Theme.RadiusPill,
			TextSize = 12,
		})
		bundleBtn.MouseButton1Click:Connect(function()
			if deps.Remotes.RequestProductPurchase then
				deps.Remotes.RequestProductPurchase:FireServer({
					ProductKey = "treat_bundle",
				})
			end
		end)
	end

	for idx, treat in MooseCatalog.Treats do
		local ownedCount = if treat.Infinite then -1 else (data.Treats[treat.Id] or 0)
		local card = Theme.CreateCard(parent, {
			Name = "TreatCard_" .. treat.Id,
			BackgroundColor3 = Theme.CreamLight,
			StrokeColor = Theme.HoneyWood,
			StrokeThickness = 1.6,
			StrokeTransparency = 0.42,
			CornerRadius = Theme.RadiusMedium,
			Size = UDim2.new(1, 0, 0, 92),
			LayoutOrder = idx,
		})
		Theme.AddPadding(card, 10, 10, 12, 12)

		local picture = Instance.new("TextLabel")
		picture.Name = "Picture"
		picture.BackgroundColor3 = Theme.RgbToColor3(treat.Color):Lerp(Theme.White, 0.55)
		picture.BorderSizePixel = 0
		picture.AnchorPoint = Vector2.new(0, 0.5)
		picture.Position = UDim2.fromScale(0, 0.5)
		picture.Size = UDim2.fromOffset(68, 68)
		picture.Font = Theme.FontHeading
		picture.Text = Icons.Treats[treat.Id] or Icons.Feed
		picture.TextSize = 44
		picture.Parent = card
		Theme.AddCorner(picture, Theme.RadiusMedium)
		Theme.AddStroke(picture, Theme.HoneyWood, 1.8, 0.35)

		local infoCol = Instance.new("Frame")
		infoCol.BackgroundTransparency = 1
		infoCol.Position = UDim2.fromOffset(80, 0)
		infoCol.Size = UDim2.new(1, -300, 1, 0)
		infoCol.Parent = card

		local ownedLbl = Instance.new("TextLabel")
		ownedLbl.BackgroundTransparency = 1
		ownedLbl.Size = UDim2.fromScale(1, 1)
		ownedLbl.Font = Theme.FontHeading
		ownedLbl.Text = if treat.Infinite then "∞" else "× " .. tostring(ownedCount)
		ownedLbl.TextColor3 = Theme.ForestPine
		ownedLbl.TextSize = 28
		ownedLbl.TextXAlignment = Enum.TextXAlignment.Left
		ownedLbl.Parent = infoCol

		-- Buy actions on right
		local buyRow = Instance.new("Frame")
		buyRow.BackgroundTransparency = 1
		buyRow.AnchorPoint = Vector2.new(1, 0.5)
		buyRow.Position = UDim2.fromScale(1, 0.5)
		buyRow.Size = UDim2.fromOffset(216, 56)
		buyRow.Parent = card

		local bLayout = Instance.new("UIListLayout")
		bLayout.FillDirection = Enum.FillDirection.Horizontal
		bLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
		bLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		bLayout.Padding = UDim.new(0, 6)
		bLayout.Parent = buyRow

		if treat.Infinite then
			Theme.CreateBadge(buyRow, Icons.Gift, Theme.WarmGold, Theme.Ink)
		else
			local buy1Cost = treat.Price
			local buy5Cost = treat.Price * 5

			local btn1 = Theme.CreateButton(buyRow, "1 = " .. Icons.Price(buy1Cost), {
				Name = "Buy1_" .. treat.Id,
				BackgroundColor3 = Theme.ForestPine,
				Size = UDim2.fromOffset(104, 50),
				CornerRadius = Theme.RadiusPill,
				TextSize = 18,
			})
			Theme.SetButtonStyle(btn1, Theme.ForestPine, Theme.White, data.Coins >= buy1Cost)
			btn1.MouseButton1Click:Connect(function()
				if data.Coins < buy1Cost or not deps.Remotes.BuyTreat then
					return
				end
				deps.Remotes.BuyTreat:FireServer({ TreatId = treat.Id, Quantity = 1 })
			end)

			local btn5 = Theme.CreateButton(buyRow, "5 = " .. Icons.Price(buy5Cost), {
				Name = "Buy5_" .. treat.Id,
				BackgroundColor3 = Theme.WarmGold,
				TextColor3 = Theme.Ink,
				Size = UDim2.fromOffset(104, 50),
				CornerRadius = Theme.RadiusPill,
				TextSize = 18,
			})
			Theme.SetButtonStyle(btn5, Theme.WarmGold, Theme.Ink, data.Coins >= buy5Cost)
			btn5.MouseButton1Click:Connect(function()
				if data.Coins < buy5Cost or not deps.Remotes.BuyTreat then
					return
				end
				deps.Remotes.BuyTreat:FireServer({ TreatId = treat.Id, Quantity = 5 })
			end)
		end
	end
end

local function buildColorSection(
	parent: ScrollingFrame,
	data: PlayerData,
	moose: MooseData,
	part: MoosePortrait.TackPart,
	slot: string,
	equippedId: string,
	orderBase: number
)
	local deps = storedDeps
	if not deps then
		return
	end

	local guideRow = Instance.new("Frame")
	guideRow.Name = slot .. "Guide"
	guideRow.BackgroundTransparency = 1
	guideRow.Size = UDim2.new(1, 0, 0, 84)
	guideRow.LayoutOrder = orderBase
	guideRow.Parent = parent
	local equippedColor = MooseCatalog.TackColorsById[equippedId]
	MoosePortrait.CreateTackGuide(
		guideRow,
		part,
		Theme.RgbToColor3(if equippedColor then equippedColor.Color else nil),
		84
	)

	local gridFrame = Instance.new("Frame")
	gridFrame.Name = slot .. "Grid"
	gridFrame.BackgroundTransparency = 1
	gridFrame.AutomaticSize = Enum.AutomaticSize.Y
	gridFrame.Size = UDim2.fromScale(1, 0)
	gridFrame.LayoutOrder = orderBase + 1
	gridFrame.Parent = parent

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(72, 74)
	grid.CellPadding = UDim2.fromOffset(6, 6)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = gridFrame

	for idx, colorInfo in MooseCatalog.TackColors do
		local unlocked = EconomyLogic.IsTackUnlocked(data, "Color", colorInfo.Id)
		local isEquipped = equippedId == colorInfo.Id

		local tile = Instance.new("TextButton")
		tile.Name = slot .. "_" .. colorInfo.Id
		tile.AutoButtonColor = false
		tile.Text = ""
		tile.BackgroundColor3 = if isEquipped then Theme.CreamLight else Theme.Cream
		tile.BorderSizePixel = 0
		tile.LayoutOrder = idx
		tile.Parent = gridFrame

		Theme.AddCorner(tile, Theme.RadiusSmall)
		Theme.AddStroke(
			tile,
			if isEquipped
				then Theme.WarmGold
				elseif unlocked then Theme.ForestPine
				else Theme.HoneyWood,
			if isEquipped then 2.8 else 1.4,
			if isEquipped then 0 else 0.45
		)

		local swatch = Instance.new("Frame")
		swatch.BackgroundColor3 = Theme.RgbToColor3(colorInfo.Color)
		swatch.BorderSizePixel = 0
		swatch.AnchorPoint = Vector2.new(0.5, 0)
		swatch.Position = UDim2.new(0.5, 0, 0, 6)
		swatch.Size = UDim2.fromOffset(40, 40)
		swatch.Parent = tile
		Theme.AddCorner(swatch, Theme.RadiusPill)
		Theme.AddStroke(swatch, Theme.Ink, 1, 0.7)

		local stateLbl = Instance.new("TextLabel")
		stateLbl.BackgroundTransparency = 1
		stateLbl.Position = UDim2.fromOffset(2, 50)
		stateLbl.Size = UDim2.new(1, -4, 0, 20)
		stateLbl.Font = Theme.FontHeading
		if isEquipped then
			stateLbl.Text = Icons.Yes
			stateLbl.TextColor3 = Theme.HoneyWoodDark
		elseif unlocked then
			stateLbl.Text = ""
			stateLbl.TextColor3 = Theme.ForestPine
		else
			stateLbl.Text = Icons.Price(colorInfo.Price)
			stateLbl.TextColor3 = if data.Coins >= colorInfo.Price
				then Theme.HoneyWood
				else Theme.Danger
		end
		stateLbl.TextSize = 15
		stateLbl.Parent = tile

		tile.MouseButton1Click:Connect(function()
			if unlocked then
				pendingEquip = nil
				equipTackSlot(moose, slot, colorInfo.Id)
			elseif data.Coins >= colorInfo.Price and deps.Remotes.BuyTackItem then
				pendingEquip = {
					MooseId = moose.Id,
					ItemType = "Color",
					ItemId = colorInfo.Id,
					Slot = slot,
				}
				deps.Remotes.BuyTackItem:FireServer({
					ItemType = "Color",
					ItemId = colorInfo.Id,
				})
			end
		end)
	end
end

local function buildGearTab(parent: ScrollingFrame, data: PlayerData)
	local deps = storedDeps
	if not deps then
		return
	end

	local moose = ensureValidMoose(data)
	if not moose then
		local empty = Theme.CreateCard(parent, {
			BackgroundColor3 = Theme.CreamLight,
			Size = UDim2.new(1, 0, 0, 90),
			LayoutOrder = 1,
		})
		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.Font = Theme.FontHeading
		lbl.Text = Icons.Moose .. Icons.Oops
		lbl.TextColor3 = Theme.MutedInk
		lbl.TextSize = 40
		lbl.Parent = empty
		return
	end

	local unlockAllTack = MonetizationConfig.ProductsById["unlock_all_tack"]
	if unlockAllTack and not MonetizationLogic.AreAllTackItemsUnlocked(data) then
		local isOwner = deps.State.IsOwner()
		local banner = Theme.CreateCard(parent, {
			Name = "UnlockAllGearBanner",
			BackgroundColor3 = Color3.fromRGB(234, 246, 242),
			StrokeColor = Theme.AuroraTeal,
			StrokeThickness = 2.2,
			StrokeTransparency = 0.12,
			CornerRadius = Theme.RadiusMedium,
			Size = UDim2.new(1, 0, 0, 68),
			LayoutOrder = 0,
		})
		Theme.AddPadding(banner, 8, 8, 12, 12)

		local bTitle = Instance.new("TextLabel")
		bTitle.BackgroundTransparency = 1
		bTitle.Size = UDim2.new(1, -150, 0, 22)
		bTitle.Font = Theme.FontHeading
		bTitle.Text = unlockAllTack.Name
		bTitle.TextColor3 = Theme.Ink
		bTitle.TextSize = 15
		bTitle.TextXAlignment = Enum.TextXAlignment.Left
		bTitle.TextTruncate = Enum.TextTruncate.AtEnd
		bTitle.Parent = banner

		local bDesc = Instance.new("TextLabel")
		bDesc.BackgroundTransparency = 1
		bDesc.Position = UDim2.fromOffset(0, 22)
		bDesc.Size = UDim2.new(1, -150, 0, 26)
		bDesc.Font = Theme.FontBold
		bDesc.Text = unlockAllTack.Description
		bDesc.TextColor3 = Theme.MutedInk
		bDesc.TextSize = 11
		bDesc.TextWrapped = true
		bDesc.TextXAlignment = Enum.TextXAlignment.Left
		bDesc.Parent = banner

		local unlockBtn = Theme.CreateButton(banner, if isOwner then Icons.Gift else "R$", {
			Name = "BuyAllGearButton",
			BackgroundColor3 = if isOwner then Theme.BerryCoral else Theme.AuroraViolet,
			TextColor3 = Theme.White,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(136, 36),
			CornerRadius = Theme.RadiusPill,
			TextSize = 12,
		})
		unlockBtn.MouseButton1Click:Connect(function()
			if deps.Remotes.RequestProductPurchase then
				deps.Remotes.RequestProductPurchase:FireServer({
					ProductKey = "unlock_all_tack",
				})
			end
		end)
	end

	-- Moose selector pills
	local selectorScroll = Instance.new("ScrollingFrame")
	selectorScroll.Name = "MooseSelectorRow"
	selectorScroll.BackgroundTransparency = 1
	selectorScroll.BorderSizePixel = 0
	selectorScroll.Size = UDim2.new(1, 0, 0, 88)
	selectorScroll.CanvasSize = UDim2.fromScale(0, 0)
	selectorScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	selectorScroll.ScrollingDirection = Enum.ScrollingDirection.X
	selectorScroll.ScrollBarThickness = 0
	selectorScroll.LayoutOrder = 2
	selectorScroll.Parent = parent

	local sLayout = Instance.new("UIListLayout")
	sLayout.FillDirection = Enum.FillDirection.Horizontal
	sLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	sLayout.Padding = UDim.new(0, 6)
	sLayout.Parent = selectorScroll

	for idx, m in data.Moose do
		local isSel = m.Id == moose.Id
		local pill = Theme.CreateButton(selectorScroll, "", {
			Name = "SelectMoose_" .. m.Id,
			BackgroundColor3 = if isSel then Theme.WarmGold else Theme.CreamDark,
			Size = UDim2.fromOffset(80, 80),
			CornerRadius = Theme.RadiusMedium,
			LayoutOrder = idx,
		})
		local picture = Instance.new("Frame")
		picture.BackgroundTransparency = 1
		picture.Position = UDim2.fromOffset(6, 6)
		picture.Size = UDim2.fromOffset(68, 68)
		picture.Parent = pill
		MoosePortrait.Create(picture, m, 68)
		pill.MouseButton1Click:Connect(function()
			selectedMooseId = m.Id
			pendingEquip = nil
			rebuild()
		end)
	end

	-- 3 color swatch sections
	buildColorSection(parent, data, moose, "Saddle", "SaddleColorId", moose.Tack.SaddleColorId, 10)
	buildColorSection(
		parent,
		data,
		moose,
		"Blanket",
		"BlanketColorId",
		moose.Tack.BlanketColorId,
		20
	)
	buildColorSection(parent, data, moose, "Halter", "BridleColorId", moose.Tack.BridleColorId, 30)

	-- Accessories section
	makeSectionTitle(parent, Icons.Gear, 40)
	local accGridFrame = Instance.new("Frame")
	accGridFrame.Name = "AccessoriesGrid"
	accGridFrame.BackgroundTransparency = 1
	accGridFrame.AutomaticSize = Enum.AutomaticSize.Y
	accGridFrame.Size = UDim2.fromScale(1, 0)
	accGridFrame.LayoutOrder = 41
	accGridFrame.Parent = parent

	local aLayout = Instance.new("UIListLayout")
	aLayout.FillDirection = Enum.FillDirection.Vertical
	aLayout.Padding = UDim.new(0, 6)
	aLayout.SortOrder = Enum.SortOrder.LayoutOrder
	aLayout.Parent = accGridFrame

	for idx, accessory in MooseCatalog.Accessories do
		local unlocked = EconomyLogic.IsTackUnlocked(data, "Accessory", accessory.Id)
		local isEquipped = moose.Tack.AccessoryId == accessory.Id

		local row = Theme.CreateCard(accGridFrame, {
			Name = "Acc_" .. accessory.Id,
			BackgroundColor3 = if isEquipped then Theme.CreamLight else Theme.Cream,
			StrokeColor = if isEquipped
				then Theme.WarmGold
				elseif unlocked then Theme.ForestPine
				else Theme.HoneyWood,
			StrokeThickness = if isEquipped then 2.6 else 1.5,
			StrokeTransparency = if isEquipped then 0 else 0.45,
			CornerRadius = Theme.RadiusMedium,
			Size = UDim2.new(1, 0, 0, 72),
			LayoutOrder = idx,
		})
		Theme.AddPadding(row, 8, 8, 12, 12)

		local picture = Instance.new("TextLabel")
		picture.Name = "Picture"
		picture.BackgroundColor3 = Theme.RgbToColor3(accessory.Color):Lerp(Theme.White, 0.55)
		picture.BorderSizePixel = 0
		picture.AnchorPoint = Vector2.new(0, 0.5)
		picture.Position = UDim2.fromScale(0, 0.5)
		picture.Size = UDim2.fromOffset(56, 56)
		picture.Font = Theme.FontHeading
		picture.Text = Icons.Accessories[accessory.Id] or Icons.Gear
		picture.TextSize = 38
		picture.Parent = row
		Theme.AddCorner(picture, Theme.RadiusMedium)
		Theme.AddStroke(picture, Theme.HoneyWood, 1.4, 0.45)

		local btnText = if isEquipped
			then Icons.Yes
			elseif unlocked then Icons.YourTurn .. Icons.Moose
			else Icons.Price(accessory.Price)
		local btnColor = if isEquipped
			then Theme.WarmGold
			elseif unlocked then Theme.ForestPine
			else Theme.AuroraViolet
		local btnTextColor = if isEquipped then Theme.Ink else Theme.White
		local canAct = (not isEquipped) and (unlocked or data.Coins >= accessory.Price)

		local actBtn = Theme.CreateButton(row, btnText, {
			Name = "Action_" .. accessory.Id,
			BackgroundColor3 = btnColor,
			TextColor3 = btnTextColor,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(116, 50),
			CornerRadius = Theme.RadiusPill,
			TextSize = 22,
		})
		Theme.SetButtonStyle(actBtn, btnColor, btnTextColor, canAct)
		actBtn.MouseButton1Click:Connect(function()
			if isEquipped then
				return
			end
			if unlocked then
				pendingEquip = nil
				equipTackSlot(moose, "AccessoryId", accessory.Id)
			elseif data.Coins >= accessory.Price and deps.Remotes.BuyTackItem then
				pendingEquip = {
					MooseId = moose.Id,
					ItemType = "Accessory",
					ItemId = accessory.Id,
					Slot = "AccessoryId",
				}
				deps.Remotes.BuyTackItem:FireServer({
					ItemType = "Accessory",
					ItemId = accessory.Id,
				})
			end
		end)
	end
end

rebuild = function()
	local deps = storedDeps
	if not deps or not isOpen then
		return
	end
	local data: PlayerData? = deps.State.GetData()
	local scroll = contentScroll
	if not data or not scroll then
		return
	end

	if coinsLabel then
		coinsLabel.Text = Icons.Coin .. " " .. Theme.FormatCoins(data.Coins)
	end

	if treatsTabBtn then
		Theme.SetButtonStyle(
			treatsTabBtn,
			if activeTab == "Treats" then Theme.WarmGold else Theme.CreamDark,
			Theme.Ink,
			true
		)
	end
	if gearTabBtn then
		Theme.SetButtonStyle(
			gearTabBtn,
			if activeTab == "Gear" then Theme.ForestPine else Theme.CreamDark,
			if activeTab == "Gear" then Theme.White else Theme.Ink,
			true
		)
	end

	Theme.ClearChildren(scroll)
	if activeTab == "Treats" then
		buildTreatsTab(scroll, data)
	else
		buildGearTab(scroll, data)
	end
end

function GearShopUI.Open(context: any?)
	if not shell then
		return
	end
	if type(context) == "table" and type(context.MooseId) == "string" then
		selectedMooseId = context.MooseId
		activeTab = "Gear"
	elseif
		type(context) == "table"
		and (context.Tab == "Treats" or context.Tab == "Gear" or context.Tab == "Tack")
	then
		activeTab = if context.Tab == "Treats" then "Treats" else "Gear"
	end
	pendingEquip = nil
	isOpen = true
	shell.Overlay.Visible = true
	shell.PlayOpenAnim()
	rebuild()
end

function GearShopUI.Close()
	isOpen = false
	pendingEquip = nil
	if shell then
		shell.Overlay.Visible = false
	end
end

function GearShopUI.IsOpen(): boolean
	return isOpen
end

function GearShopUI.Init(deps: UIDeps)
	if initialized then
		return GearShopUI
	end
	initialized = true
	storedDeps = deps

	local gui = Theme.CreateScreenGui("CalebGearShopModal", 27)
	local createdShell = Theme.MakeModalShell(gui, Icons.Shop, Theme.ForestPine, function()
		deps.OpenPanel(nil)
	end, {
		Name = "GearShopOverlay",
		Size = UDim2.fromScale(0.91, 0.86),
		MaxSize = Vector2.new(840, 600),
		MinSize = Vector2.new(300, 360),
	})
	shell = createdShell

	-- Top bar: Treats / Gear tabs + Balance pill
	local topRow = Instance.new("Frame")
	topRow.Name = "TabRow"
	topRow.BackgroundTransparency = 1
	topRow.Size = UDim2.new(1, 0, 0, 50)
	topRow.Parent = createdShell.Body

	local trBtn = Theme.CreateButton(topRow, Icons.Feed, {
		Name = "TreatsTabButton",
		BackgroundColor3 = Theme.WarmGold,
		TextColor3 = Theme.Ink,
		Size = UDim2.fromOffset(118, 46),
		CornerRadius = Theme.RadiusPill,
		TextSize = 28,
	})
	trBtn.MouseButton1Click:Connect(function()
		activeTab = "Treats"
		pendingEquip = nil
		rebuild()
	end)
	treatsTabBtn = trBtn

	local gkBtn = Theme.CreateButton(topRow, Icons.Gear, {
		Name = "GearTabButton",
		BackgroundColor3 = Theme.CreamDark,
		TextColor3 = Theme.Ink,
		Position = UDim2.fromOffset(126, 0),
		Size = UDim2.fromOffset(118, 46),
		CornerRadius = Theme.RadiusPill,
		TextSize = 28,
	})
	gkBtn.MouseButton1Click:Connect(function()
		activeTab = "Gear"
		rebuild()
	end)
	gearTabBtn = gkBtn

	local balCard = Theme.CreateCard(topRow, {
		Name = "BalancePill",
		BackgroundColor3 = Theme.CreamDark,
		StrokeColor = Theme.WarmGold,
		StrokeThickness = 1.8,
		StrokeTransparency = 0.2,
		CornerRadius = Theme.RadiusPill,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, -2),
		Size = UDim2.fromOffset(0, 32),
	})
	balCard.AutomaticSize = Enum.AutomaticSize.X
	Theme.AddPadding(balCard, 2, 2, 12, 12)

	local cLbl = Instance.new("TextLabel")
	cLbl.BackgroundTransparency = 1
	cLbl.AutomaticSize = Enum.AutomaticSize.X
	cLbl.Size = UDim2.fromScale(0, 1)
	cLbl.Font = Theme.FontHeading
	cLbl.Text = Icons.Coin .. " 0"
	cLbl.TextColor3 = Theme.Ink
	cLbl.TextSize = 20
	cLbl.Parent = balCard
	coinsLabel = cLbl

	-- Scrollable tab content
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ShopContentScroll"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Position = UDim2.fromOffset(0, 58)
	scroll.Size = UDim2.new(1, 0, 1, -58)
	scroll.CanvasSize = UDim2.fromScale(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Theme.HoneyWood
	scroll.Parent = createdShell.Body
	Theme.AddPadding(scroll, 2, 10, 2, 8)

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll
	contentScroll = scroll

	deps.State.OnStateChanged(function()
		local data: PlayerData? = deps.State.GetData()
		if data and pendingEquip then
			local pe = pendingEquip
			if EconomyLogic.IsTackUnlocked(data, pe.ItemType, pe.ItemId) then
				pendingEquip = nil
				local targetMoose = deps.State.GetMooseById(pe.MooseId)
				if targetMoose then
					equipTackSlot(targetMoose, pe.Slot, pe.ItemId)
				end
			end
		end
		if isOpen then
			rebuild()
		end
	end)

	return GearShopUI
end

return GearShopUI
