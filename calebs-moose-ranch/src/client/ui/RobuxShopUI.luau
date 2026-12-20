--!strict

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MonetizationConfig = require(Shared:WaitForChild("MonetizationConfig"))
local MonetizationLogic = require(Shared:WaitForChild("MonetizationLogic"))
local Types = require(Shared:WaitForChild("Types"))

local Theme = require(script.Parent.Theme)

type DeveloperProductInfo = Types.DeveloperProductInfo
type PlayerData = Types.PlayerData
type UIDeps = Theme.UIDeps

local RobuxShopUI = {}

local initialized = false
local isOpen = false
local shell: Theme.ModalShell? = nil
local storedDeps: UIDeps? = nil

local contentScroll: ScrollingFrame? = nil
local livePricesByAssetId: { [number]: number } = {}
local priceFetchStarted = false

local SECTIONS = {
	{ Category = "Stalls", Title = "Instant Ranch Upgrades" },
	{ Category = "Coins", Title = "Pinecone Coin Packs" },
	{ Category = "Items", Title = "Treats & Gear Bundles" },
}

local function formatPriceLabel(product: DeveloperProductInfo, isOwner: boolean): string
	if isOwner then
		return "Free (Owner)"
	end
	local live = livePricesByAssetId[product.ProductId]
	if live and live > 0 then
		return "R$ " .. tostring(live)
	end
	if product.ProductId > 0 then
		return "R$ " .. tostring(product.SuggestedRobux)
	end
	return "~R$ " .. tostring(product.SuggestedRobux)
end

local function makeSectionHeader(parent: Instance, title: string, order: number)
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Size = UDim2.new(1, 0, 0, 24)
	lbl.LayoutOrder = order
	lbl.Font = Theme.FontHeading
	lbl.Text = title
	lbl.TextColor3 = Theme.Ink
	lbl.TextSize = 15
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = parent
end

local function decorateProductSwatch(swatch: Frame, category: string)
	if category == "Coins" then
		-- Stylized geometric pinecone silhouette
		local tiers = {
			{ y = 9, w = 12, h = 7 },
			{ y = 16, w = 18, h = 8 },
			{ y = 24, w = 14, h = 7 },
		}
		for idx, tier in tiers do
			local scale = Instance.new("Frame")
			scale.Name = "PineScale_" .. tostring(idx)
			scale.BackgroundColor3 = Theme.HoneyWoodDark
			scale.BorderSizePixel = 0
			scale.AnchorPoint = Vector2.new(0.5, 0)
			scale.Position = UDim2.new(0.5, 0, 0, tier.y)
			scale.Size = UDim2.fromOffset(tier.w, tier.h)
			scale.Parent = swatch
			Theme.AddCorner(scale, 4)
		end
	else
		local glyph = Instance.new("TextLabel")
		glyph.BackgroundTransparency = 1
		glyph.Size = UDim2.fromScale(1, 1)
		glyph.Font = Theme.FontHeading
		glyph.Text = if category == "Stalls" then "+" else "★"
		glyph.TextColor3 = Theme.Ink
		glyph.TextSize = 20
		glyph.Parent = swatch
	end
end

local rebuild: () -> ()

local function startLivePriceFetch()
	if priceFetchStarted then
		return
	end
	priceFetchStarted = true

	for _, product in MonetizationConfig.Products do
		local assetId = product.ProductId
		if assetId > 0 and not livePricesByAssetId[assetId] then
			task.spawn(function()
				local ok, info = pcall(function()
					return MarketplaceService:GetProductInfo(assetId, Enum.InfoType.Product)
				end)
				if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
					livePricesByAssetId[assetId] = info.PriceInRobux
					if isOpen then
						rebuild()
					end
				end
			end)
		end
	end
end

rebuild = function()
	local deps = storedDeps
	local scroll = contentScroll
	if not deps or not scroll or not isOpen then
		return
	end

	Theme.ClearChildren(scroll)

	local data: PlayerData? = deps.State.GetData()
	local isOwner = deps.State.IsOwner()
	local order = 0

	if isOwner then
		order += 1
		local banner = Theme.CreateCard(scroll, {
			Name = "OwnerPerkBanner",
			BackgroundColor3 = Color3.fromRGB(255, 240, 210),
			StrokeColor = Theme.BerryCoral,
			StrokeThickness = 2.4,
			StrokeTransparency = 0.05,
			CornerRadius = Theme.RadiusMedium,
			Size = UDim2.new(1, 0, 0, 68),
			LayoutOrder = order,
		})
		Theme.AddPadding(banner, 8, 8, 12, 12)

		local title = Instance.new("TextLabel")
		title.BackgroundTransparency = 1
		title.Size = UDim2.new(1, -200, 0, 24)
		title.Font = Theme.FontHeading
		title.Text = "Owner Mode Active — Everything is FREE for Caleb!"
		title.TextColor3 = Theme.Ink
		title.TextSize = 14
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextTruncate = Enum.TextTruncate.AtEnd
		title.Parent = banner

		local sub = Instance.new("TextLabel")
		sub.BackgroundTransparency = 1
		sub.Position = UDim2.fromOffset(0, 24)
		sub.Size = UDim2.new(1, -200, 0, 20)
		sub.Font = Theme.FontBold
		sub.Text = "Claim stalls, pinecones, treats & gear instantly—plus Caleb's King Moose!"
		sub.TextColor3 = Theme.MutedInk
		sub.TextSize = 11
		sub.TextXAlignment = Enum.TextXAlignment.Left
		sub.TextTruncate = Enum.TextTruncate.AtEnd
		sub.Parent = banner

		local kingBtn = Theme.CreateButton(banner, "Adopt Caleb's King Moose", {
			Name = "AdoptCalebKingMooseButton",
			BackgroundColor3 = Theme.BerryCoral,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(192, 38),
			CornerRadius = Theme.RadiusPill,
			TextSize = 12,
		})
		kingBtn.MouseButton1Click:Connect(function()
			deps.OpenPanel("Adoption", { BreedId = "calebs_king_moose" })
		end)
	end

	for _, section in SECTIONS do
		order += 1
		makeSectionHeader(scroll, section.Title, order)

		for _, product in MonetizationConfig.Products do
			if product.Category ~= section.Category then
				continue
			end
			order += 1

			local accent = Theme.RgbToColor3(product.AccentColor)
			local canPrompt = if data
				then MonetizationLogic.CanPromptProduct(data, product.Id)
				else true

			local card = Theme.CreateCard(scroll, {
				Name = "ProductCard_" .. product.Id,
				BackgroundColor3 = Theme.CreamLight,
				StrokeColor = accent,
				StrokeThickness = 1.8,
				StrokeTransparency = 0.28,
				CornerRadius = Theme.RadiusMedium,
				Size = UDim2.new(1, 0, 0, 72),
				LayoutOrder = order,
			})
			Theme.AddPadding(card, 8, 8, 12, 12)

			local swatch = Instance.new("Frame")
			swatch.BackgroundColor3 = accent
			swatch.BorderSizePixel = 0
			swatch.AnchorPoint = Vector2.new(0, 0.5)
			swatch.Position = UDim2.fromScale(0, 0.5)
			swatch.Size = UDim2.fromOffset(42, 42)
			swatch.Parent = card
			Theme.AddCorner(swatch, Theme.RadiusMedium)
			Theme.AddStroke(swatch, Theme.HoneyWood, 1.4, 0.4)

			decorateProductSwatch(swatch, product.Category)

			local textCol = Instance.new("Frame")
			textCol.BackgroundTransparency = 1
			textCol.Position = UDim2.fromOffset(54, 0)
			textCol.Size = UDim2.new(1, -196, 1, 0)
			textCol.Parent = card

			local pTitle = Instance.new("TextLabel")
			pTitle.BackgroundTransparency = 1
			pTitle.Size = UDim2.new(1, 0, 0, 22)
			pTitle.Font = Theme.FontHeading
			pTitle.Text = product.Name
			pTitle.TextColor3 = Theme.Ink
			pTitle.TextSize = 15
			pTitle.TextXAlignment = Enum.TextXAlignment.Left
			pTitle.TextTruncate = Enum.TextTruncate.AtEnd
			pTitle.Parent = textCol

			local pDesc = Instance.new("TextLabel")
			pDesc.BackgroundTransparency = 1
			pDesc.Position = UDim2.fromOffset(0, 22)
			pDesc.Size = UDim2.new(1, 0, 0, 32)
			pDesc.Font = Theme.FontBody
			pDesc.Text = product.Description
			pDesc.TextColor3 = Theme.MutedInk
			pDesc.TextSize = 11
			pDesc.TextWrapped = true
			pDesc.TextXAlignment = Enum.TextXAlignment.Left
			pDesc.TextYAlignment = Enum.TextYAlignment.Top
			pDesc.Parent = textCol

			local buyBtn = Theme.CreateButton(
				card,
				if not canPrompt then "Owned" else formatPriceLabel(product, isOwner),
				{
					Name = "BuyProduct_" .. product.Id,
					BackgroundColor3 = if isOwner then Theme.BerryCoral else Theme.WarmGold,
					TextColor3 = if isOwner then Theme.White else Theme.Ink,
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.fromScale(1, 0.5),
					Size = UDim2.fromOffset(130, 38),
					CornerRadius = Theme.RadiusPill,
					TextSize = 13,
				}
			)
			if not canPrompt then
				Theme.SetButtonStyle(buyBtn, Theme.ForestPine, Theme.White, false)
			elseif isOwner then
				Theme.SetButtonStyle(buyBtn, Theme.BerryCoral, Theme.White, true)
			else
				Theme.SetButtonStyle(buyBtn, Theme.WarmGold, Theme.Ink, true)
			end

			buyBtn.MouseButton1Click:Connect(function()
				if not canPrompt or not deps.Remotes.RequestProductPurchase then
					return
				end
				deps.Remotes.RequestProductPurchase:FireServer({
					ProductKey = product.Id,
				})
			end)
		end
	end
end

function RobuxShopUI.Open(_context: any?)
	if not shell then
		return
	end
	isOpen = true
	shell.Overlay.Visible = true
	shell.PlayOpenAnim()
	startLivePriceFetch()
	rebuild()
end

function RobuxShopUI.Close()
	isOpen = false
	if shell then
		shell.Overlay.Visible = false
	end
end

function RobuxShopUI.IsOpen(): boolean
	return isOpen
end

function RobuxShopUI.Init(deps: UIDeps)
	if initialized then
		return RobuxShopUI
	end
	initialized = true
	storedDeps = deps

	local gui = Theme.CreateScreenGui("CalebRobuxShopModal", 28)
	local createdShell = Theme.MakeModalShell(gui, "Ranch Shop", Theme.WarmGold, function()
		deps.OpenPanel(nil)
	end, {
		Name = "RobuxShopOverlay",
		TitleColor = Theme.Ink,
		Size = UDim2.fromScale(0.9, 0.85),
		MaxSize = Vector2.new(780, 580),
		MinSize = Vector2.new(300, 360),
	})
	shell = createdShell

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "RobuxShopScroll"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.CanvasSize = UDim2.fromScale(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Theme.HoneyWood
	scroll.Parent = createdShell.Body
	Theme.AddPadding(scroll, 2, 10, 2, 8)

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll
	contentScroll = scroll

	deps.State.OnStateChanged(function()
		if isOpen then
			rebuild()
		end
	end)

	return RobuxShopUI
end

return RobuxShopUI
