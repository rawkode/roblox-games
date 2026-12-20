--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Icons = require(Shared:WaitForChild("Icons"))
local MooseCatalog = require(Shared:WaitForChild("MooseCatalog"))
local Types = require(Shared:WaitForChild("Types"))

local Theme = require(script.Parent.Theme)

type UIDeps = Theme.UIDeps
type PlayerData = Types.PlayerData

local CareBarUI = {}

local DETECT_RADIUS = 18
local POLL_INTERVAL = 0.15
local BRUSH_DURATION = 1.2
local NEEDS_CARE_BELOW = 60

local initialized = false

type NearbyMoose = {
	Model: Model,
	MooseId: string,
	OwnerUserId: number,
	MooseName: string,
	IsOwned: boolean,
}

function CareBarUI.Init(deps: UIDeps)
	if initialized then
		return
	end
	initialized = true

	local localPlayer = Players.LocalPlayer
	local gui = Theme.CreateScreenGui("CalebCareBarUI", 12)

	local container = Instance.new("Frame")
	container.Name = "CareBarRoot"
	container.BackgroundTransparency = 1
	container.AnchorPoint = Vector2.new(0.5, 1)
	container.Position = UDim2.new(0.5, 0, 1, -14)
	container.Size = UDim2.new(0.94, 0, 0, 215)
	container.Visible = false
	container.Parent = gui

	local rootConstraint = Instance.new("UISizeConstraint")
	rootConstraint.MinSize = Vector2.new(290, 90)
	rootConstraint.MaxSize = Vector2.new(680, 225)
	rootConstraint.Parent = container

	-- Persistent Leading status bar (stays visible even if player walks ahead of moose)
	local leadingBar = Theme.CreateCard(container, {
		Name = "LeadingStatusBar",
		BackgroundColor3 = Theme.Cream,
		StrokeColor = Theme.WarmGold,
		StrokeThickness = 2.2,
		StrokeTransparency = 0.12,
		CornerRadius = Theme.RadiusPill,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(0, 60),
		ZIndex = 4,
	})
	leadingBar.AutomaticSize = Enum.AutomaticSize.X
	leadingBar.Visible = false
	Theme.AddPadding(leadingBar, 6, 6, 12, 10)

	local leadingLayout = Instance.new("UIListLayout")
	leadingLayout.FillDirection = Enum.FillDirection.Horizontal
	leadingLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	leadingLayout.Padding = UDim.new(0, 8)
	leadingLayout.SortOrder = Enum.SortOrder.LayoutOrder
	leadingLayout.Parent = leadingBar

	local leadingLabel = Instance.new("TextLabel")
	leadingLabel.Name = "LeadingLabel"
	leadingLabel.BackgroundTransparency = 1
	leadingLabel.AutomaticSize = Enum.AutomaticSize.X
	leadingLabel.Size = UDim2.fromOffset(0, 28)
	leadingLabel.Font = Theme.FontHeading
	leadingLabel.Text = Icons.Lead .. Icons.Moose
	leadingLabel.TextColor3 = Theme.Ink
	leadingLabel.TextSize = 26
	leadingLabel.LayoutOrder = 1
	leadingLabel.Parent = leadingBar

	local leadingReleaseBtn = Theme.CreateButton(leadingBar, Icons.Release, {
		Name = "LeadingReleaseButton",
		BackgroundColor3 = Theme.BerryCoral,
		TextColor3 = Theme.White,
		Size = UDim2.fromOffset(64, 46),
		CornerRadius = Theme.RadiusPill,
		TextSize = 28,
		LayoutOrder = 2,
	})

	local leadingToStallBtn = Theme.CreateButton(leadingBar, Icons.Stall, {
		Name = "LeadingToStallButton",
		BackgroundColor3 = Theme.Tint(Theme.HoneyWood),
		TextColor3 = Theme.White,
		Size = UDim2.fromOffset(64, 46),
		CornerRadius = Theme.RadiusPill,
		TextSize = 28,
		LayoutOrder = 3,
	})

	-- Inline Treat Picker popover (floats cleanly above care dock)
	local treatPopover = Theme.CreateCard(container, {
		Name = "TreatPopover",
		BackgroundColor3 = Theme.Cream,
		StrokeColor = Theme.WarmGold,
		StrokeThickness = 2.2,
		StrokeTransparency = 0.12,
		CornerRadius = Theme.RadiusMedium,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -116),
		Size = UDim2.fromOffset(0, 74),
		ZIndex = 5,
	})
	treatPopover.AutomaticSize = Enum.AutomaticSize.X
	treatPopover.Visible = false
	Theme.AddPadding(treatPopover, 7, 7, 10, 10)

	local treatLayout = Instance.new("UIListLayout")
	treatLayout.FillDirection = Enum.FillDirection.Horizontal
	treatLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	treatLayout.Padding = UDim.new(0, 6)
	treatLayout.SortOrder = Enum.SortOrder.LayoutOrder
	treatLayout.Parent = treatPopover

	-- Brush progress pill (floats above dock during 1.2s brush animation)
	local brushOverlay = Theme.CreateCard(container, {
		Name = "BrushProgressCard",
		BackgroundColor3 = Theme.CreamLight,
		StrokeColor = Theme.CreekBlue,
		StrokeThickness = 2,
		StrokeTransparency = 0.15,
		CornerRadius = Theme.RadiusPill,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -116),
		Size = UDim2.fromOffset(230, 42),
		ZIndex = 6,
	})
	brushOverlay.Visible = false
	Theme.AddPadding(brushOverlay, 6, 6, 10, 10)

	local brushBar = Theme.CreateProgressBar(brushOverlay, Theme.CreekBlue, 28, Icons.Brush)

	-- Main Owned Moose Dock
	local ownedDock = Theme.CreateCard(container, {
		Name = "OwnedCareDock",
		BackgroundColor3 = Theme.Cream,
		StrokeColor = Theme.HoneyWood,
		StrokeThickness = 2.4,
		StrokeTransparency = 0.18,
		CornerRadius = Theme.RadiusLarge,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(1, 0, 0, 108),
	})
	Theme.AddPadding(ownedDock, 7, 8, 10, 10)

	local ownedTopRow = Instance.new("Frame")
	ownedTopRow.BackgroundTransparency = 1
	ownedTopRow.Size = UDim2.new(1, 0, 0, 22)
	ownedTopRow.Parent = ownedDock

	local ownedTitle = Instance.new("TextLabel")
	ownedTitle.Name = "MooseTitle"
	ownedTitle.BackgroundTransparency = 1
	ownedTitle.Size = UDim2.fromScale(0.58, 1)
	ownedTitle.Font = Theme.FontHeading
	ownedTitle.Text = ""
	ownedTitle.TextColor3 = Theme.Ink
	ownedTitle.TextSize = 15
	ownedTitle.TextXAlignment = Enum.TextXAlignment.Left
	ownedTitle.TextTruncate = Enum.TextTruncate.AtEnd
	ownedTitle.Parent = ownedTopRow

	local ownedHint = Instance.new("TextLabel")
	ownedHint.BackgroundTransparency = 1
	ownedHint.AnchorPoint = Vector2.new(1, 0)
	ownedHint.Position = UDim2.fromScale(1, 0)
	ownedHint.Size = UDim2.fromScale(0.42, 1)
	ownedHint.Font = Theme.FontBold
	ownedHint.Text = "E " .. Icons.Ride .. "   L " .. Icons.Lead
	ownedHint.TextColor3 = Theme.MutedInk
	ownedHint.TextSize = 15
	ownedHint.TextXAlignment = Enum.TextXAlignment.Right
	ownedHint.Parent = ownedTopRow

	local buttonsScroll = Instance.new("ScrollingFrame")
	buttonsScroll.Name = "CareButtonsRow"
	buttonsScroll.BackgroundTransparency = 1
	buttonsScroll.BorderSizePixel = 0
	buttonsScroll.Position = UDim2.fromOffset(0, 26)
	buttonsScroll.Size = UDim2.new(1, 0, 0, 64)
	buttonsScroll.CanvasSize = UDim2.fromScale(0, 0)
	buttonsScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	buttonsScroll.ScrollingDirection = Enum.ScrollingDirection.X
	buttonsScroll.ScrollBarThickness = 0
	buttonsScroll.Parent = ownedDock

	local btnLayout = Instance.new("UIListLayout")
	btnLayout.FillDirection = Enum.FillDirection.Horizontal
	btnLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	btnLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	btnLayout.Padding = UDim.new(0, 6)
	btnLayout.SortOrder = Enum.SortOrder.LayoutOrder
	btnLayout.Parent = buttonsScroll

	-- Visitor Moose Dock (pet other players' moose)
	local otherDock = Theme.CreateCard(container, {
		Name = "OtherCareDock",
		BackgroundColor3 = Theme.Cream,
		StrokeColor = Theme.BerryCoral,
		StrokeThickness = 2.2,
		StrokeTransparency = 0.2,
		CornerRadius = Theme.RadiusPill,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(0, 68),
	})
	otherDock.AutomaticSize = Enum.AutomaticSize.X
	otherDock.Visible = false
	Theme.AddPadding(otherDock, 7, 7, 12, 12)

	local petOtherBtn = Theme.CreateButton(otherDock, Icons.Pet, {
		Name = "PetOtherButton",
		BackgroundColor3 = Theme.BerryCoral,
		TextColor3 = Theme.White,
		Size = UDim2.fromOffset(0, 52),
		CornerRadius = Theme.RadiusPill,
		TextSize = 26,
	})
	petOtherBtn.AutomaticSize = Enum.AutomaticSize.X
	Theme.AddPadding(petOtherBtn, 0, 0, 16, 16)

	local currentMoose: NearbyMoose? = nil
	local treatPickerOpen = false
	local isBrushing = false
	local brushToken = 0
	local localCooldowns: { [string]: number } = {}

	local function getCooldownKey(mooseId: string, action: string): string
		return mooseId .. ":" .. action
	end

	local function isOnCooldown(mooseId: string, action: string): boolean
		local expires = localCooldowns[getCooldownKey(mooseId, action)]
		return expires ~= nil and os.clock() < expires
	end

	local function setCooldown(mooseId: string, action: string)
		local cd = (Config.CARE_COOLDOWNS :: any)[action] or 3
		localCooldowns[getCooldownKey(mooseId, action)] = os.clock() + cd
	end

	local function cancelBrush()
		if not isBrushing then
			return
		end
		isBrushing = false
		brushToken += 1
		brushOverlay.Visible = false
	end

	local function closeTreatPicker()
		treatPickerOpen = false
		treatPopover.Visible = false
	end

	local function rebuildTreatPicker()
		Theme.ClearChildren(treatPopover)
		local data: PlayerData? = deps.State.GetData()
		local treatsMap = if data then data.Treats else {}

		for idx, treat in MooseCatalog.Treats do
			local count = if treat.Infinite then -1 else (treatsMap[treat.Id] or 0)
			local available = treat.Infinite or count > 0
			local countText = if treat.Infinite then "∞" else tostring(count)

			local tBtn = Theme.CreateButton(
				treatPopover,
				string.format("%s %s", Icons.Treats[treat.Id] or Icons.Feed, countText),
				{
					Name = "Treat_" .. treat.Id,
					BackgroundColor3 = if available
						then Theme.RgbToColor3(treat.Color)
						else Theme.DisabledBg,
					TextColor3 = if available then Theme.Ink else Theme.DisabledText,
					Size = UDim2.fromOffset(0, 56),
					CornerRadius = Theme.RadiusPill,
					TextSize = 26,
					LayoutOrder = idx,
					StrokeColor = Theme.HoneyWood,
					StrokeThickness = 1.5,
					StrokeTransparency = 0.4,
				}
			)
			tBtn.AutomaticSize = Enum.AutomaticSize.X
			tBtn.Active = available
			Theme.AddPadding(tBtn, 0, 0, 11, 11)

			tBtn.MouseButton1Click:Connect(function()
				if not available or not currentMoose then
					return
				end
				if isOnCooldown(currentMoose.MooseId, "Feed") then
					return
				end
				setCooldown(currentMoose.MooseId, "Feed")
				closeTreatPicker()
				if deps.Remotes.PerformCare then
					deps.Remotes.PerformCare:FireServer({
						MooseId = currentMoose.MooseId,
						Action = "Feed",
						TreatId = treat.Id,
					})
				end
			end)
		end

		local shopBtn = Theme.CreateButton(treatPopover, Icons.Shop, {
			Name = "OpenTreatShopButton",
			BackgroundColor3 = Theme.Tint(Theme.ForestPine),
			TextColor3 = Theme.White,
			Size = UDim2.fromOffset(0, 56),
			CornerRadius = Theme.RadiusPill,
			TextSize = 28,
			LayoutOrder = 99,
		})
		shopBtn.AutomaticSize = Enum.AutomaticSize.X
		Theme.AddPadding(shopBtn, 0, 0, 10, 10)
		shopBtn.MouseButton1Click:Connect(function()
			closeTreatPicker()
			deps.OpenPanel("GearShop", { Tab = "Treats" })
		end)
	end

	local function makeDockBtn(
		name: string,
		icon: string,
		color: Color3,
		order: number,
		onClick: () -> ()
	): TextButton
		local btn = Theme.CreateButton(buttonsScroll, icon, {
			Name = name .. "CareButton",
			BackgroundColor3 = Theme.Tint(color),
			Size = UDim2.fromOffset(62, 54),
			CornerRadius = Theme.RadiusMedium,
			TextSize = 32,
			LayoutOrder = order,
		})
		btn.MouseButton1Click:Connect(onClick)
		return btn
	end

	-- Action buttons on owned dock
	local feedBtn = makeDockBtn("Feed", Icons.Feed, Theme.WarmGold, 1, function()
		if not currentMoose or not currentMoose.IsOwned then
			return
		end
		cancelBrush()
		treatPickerOpen = not treatPickerOpen
		if treatPickerOpen then
			rebuildTreatPicker()
			treatPopover.Visible = true
		else
			treatPopover.Visible = false
		end
	end)

	local brushBtn = makeDockBtn("Brush", Icons.Brush, Theme.CreekBlue, 2, function()
		if not currentMoose or not currentMoose.IsOwned or isBrushing then
			return
		end
		local targetMoose = currentMoose
		if isOnCooldown(targetMoose.MooseId, "Brush") then
			return
		end
		closeTreatPicker()
		isBrushing = true
		brushToken += 1
		local myToken = brushToken

		brushOverlay.Visible = true
		brushBar.Fill.Size = UDim2.fromScale(0, 1)
		if brushBar.Label then
			brushBar.Label.Text = Icons.Brush .. " " .. Icons.Magic
		end
		local tween = TweenService:Create(
			brushBar.Fill,
			TweenInfo.new(BRUSH_DURATION, Enum.EasingStyle.Linear),
			{ Size = UDim2.fromScale(1, 1) }
		)
		tween:Play()

		task.delay(BRUSH_DURATION, function()
			if myToken ~= brushToken then
				tween:Cancel()
				return
			end
			isBrushing = false
			brushOverlay.Visible = false
			if not currentMoose or currentMoose.MooseId ~= targetMoose.MooseId then
				return
			end
			setCooldown(targetMoose.MooseId, "Brush")
			if deps.Remotes.PerformCare then
				deps.Remotes.PerformCare:FireServer({
					MooseId = targetMoose.MooseId,
					Action = "Brush",
				})
			end
		end)
	end)

	local waterBtn = makeDockBtn("Water", Icons.Water, Color3.fromRGB(82, 168, 214), 3, function()
		if not currentMoose or not currentMoose.IsOwned then
			return
		end
		if isOnCooldown(currentMoose.MooseId, "Water") then
			return
		end
		closeTreatPicker()
		cancelBrush()
		setCooldown(currentMoose.MooseId, "Water")
		if deps.Remotes.PerformCare then
			deps.Remotes.PerformCare:FireServer({
				MooseId = currentMoose.MooseId,
				Action = "Water",
			})
		end
	end)

	local hoovesBtn = makeDockBtn("Hooves", Icons.Hooves, Theme.HoneyWood, 4, function()
		if not currentMoose or not currentMoose.IsOwned then
			return
		end
		if isOnCooldown(currentMoose.MooseId, "Hooves") then
			return
		end
		closeTreatPicker()
		cancelBrush()
		setCooldown(currentMoose.MooseId, "Hooves")
		if deps.Remotes.PerformCare then
			deps.Remotes.PerformCare:FireServer({
				MooseId = currentMoose.MooseId,
				Action = "Hooves",
			})
		end
	end)

	local petBtn = makeDockBtn("Pet", Icons.Pet, Theme.BerryCoral, 5, function()
		if not currentMoose or not currentMoose.IsOwned then
			return
		end
		if isOnCooldown(currentMoose.MooseId, "Pet") then
			return
		end
		closeTreatPicker()
		cancelBrush()
		setCooldown(currentMoose.MooseId, "Pet")
		if deps.Remotes.PerformCare then
			deps.Remotes.PerformCare:FireServer({
				MooseId = currentMoose.MooseId,
				Action = "Pet",
			})
		end
	end)

	makeDockBtn("Ride", Icons.Ride, Theme.ForestPine, 6, function()
		if not currentMoose or not currentMoose.IsOwned then
			return
		end
		closeTreatPicker()
		cancelBrush()
		if deps.Remotes.MountMoose then
			deps.Remotes.MountMoose:FireServer({ MooseId = currentMoose.MooseId })
		end
	end)

	local LEAD_COLOR = Color3.fromRGB(208, 152, 76)

	local leadBtn = makeDockBtn("Lead", Icons.Lead, LEAD_COLOR, 7, function()
		if not currentMoose or not currentMoose.IsOwned then
			return
		end
		closeTreatPicker()
		cancelBrush()
		if deps.Remotes.ToggleLeadMoose then
			deps.Remotes.ToggleLeadMoose:FireServer({ MooseId = currentMoose.MooseId })
		end
	end)

	makeDockBtn("ToStall", Icons.Stall, Theme.HoneyWood, 8, function()
		if not currentMoose or not currentMoose.IsOwned then
			return
		end
		closeTreatPicker()
		cancelBrush()
		if deps.Remotes.ReturnMooseToStall then
			deps.Remotes.ReturnMooseToStall:FireServer({ MooseId = currentMoose.MooseId })
		end
	end)

	makeDockBtn("Gear", Icons.Gear, Theme.AuroraViolet, 9, function()
		if not currentMoose or not currentMoose.IsOwned then
			return
		end
		closeTreatPicker()
		cancelBrush()
		deps.OpenPanel("GearShop", { MooseId = currentMoose.MooseId })
	end)

	leadingReleaseBtn.MouseButton1Click:Connect(function()
		if deps.Remotes.ToggleLeadMoose then
			deps.Remotes.ToggleLeadMoose:FireServer({})
		end
	end)

	leadingToStallBtn.MouseButton1Click:Connect(function()
		local ledId = deps.State.GetLedMooseId()
		if ledId and deps.Remotes.ReturnMooseToStall then
			deps.Remotes.ReturnMooseToStall:FireServer({ MooseId = ledId })
		end
	end)

	petOtherBtn.MouseButton1Click:Connect(function()
		if not currentMoose or currentMoose.IsOwned then
			return
		end
		if isOnCooldown(currentMoose.MooseId, "Pet") then
			return
		end
		setCooldown(currentMoose.MooseId, "Pet")
		if deps.Remotes.PerformCare then
			deps.Remotes.PerformCare:FireServer({
				MooseId = currentMoose.MooseId,
				Action = "Pet",
			})
		end
	end)

	-- Quick-mount (E) and Lead toggle (L) keybinds
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or UserInputService:GetFocusedTextBox() ~= nil then
			return
		end
		if deps.State.GetMountedMooseId() ~= nil then
			return
		end
		if input.KeyCode == Enum.KeyCode.E then
			if currentMoose and currentMoose.IsOwned then
				closeTreatPicker()
				cancelBrush()
				if deps.Remotes.MountMoose then
					deps.Remotes.MountMoose:FireServer({ MooseId = currentMoose.MooseId })
				end
			end
		elseif input.KeyCode == Enum.KeyCode.L then
			local ledId = deps.State.GetLedMooseId()
			if ledId and (not currentMoose or currentMoose.MooseId == ledId) then
				if deps.Remotes.ToggleLeadMoose then
					deps.Remotes.ToggleLeadMoose:FireServer({})
				end
			elseif currentMoose and currentMoose.IsOwned then
				closeTreatPicker()
				cancelBrush()
				if deps.Remotes.ToggleLeadMoose then
					deps.Remotes.ToggleLeadMoose:FireServer({ MooseId = currentMoose.MooseId })
				end
			end
		end
	end)

	local function findNearestMoose(): NearbyMoose?
		local data: PlayerData? = deps.State.GetData()
		if not data or not data.HasClaimedStarter then
			return nil
		end
		if deps.State.GetMountedMooseId() ~= nil then
			return nil
		end

		local character = localPlayer.Character
		local charRoot = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if not charRoot or not charRoot:IsA("BasePart") then
			return nil
		end

		local mooseFolder = workspace:FindFirstChild("Moose")
		if not mooseFolder then
			return nil
		end

		local bestMoose: NearbyMoose? = nil
		local bestDist = DETECT_RADIUS
		local charPos = charRoot.Position

		for _, child in mooseFolder:GetChildren() do
			if not child:IsA("Model") then
				continue
			end
			local mooseId = child:GetAttribute("MooseId")
			if type(mooseId) ~= "string" or mooseId == "" then
				continue
			end
			local riderId = child:GetAttribute("RiderUserId")
			if type(riderId) == "number" and riderId ~= 0 then
				continue
			end
			local rootPart = child.PrimaryPart or child:FindFirstChild("HumanoidRootPart")
			if not rootPart or not rootPart:IsA("BasePart") then
				continue
			end
			local dist = (rootPart.Position - charPos).Magnitude
			if dist <= bestDist then
				bestDist = dist
				local ownerId = child:GetAttribute("OwnerUserId")
				local resolvedOwner = if type(ownerId) == "number" then ownerId else 0
				local rawName = child:GetAttribute("MooseName")
				local mooseName = if type(rawName) == "string" and rawName ~= ""
					then rawName
					else "Moose"
				bestMoose = {
					Model = child,
					MooseId = mooseId,
					OwnerUserId = resolvedOwner,
					MooseName = mooseName,
					IsOwned = resolvedOwner == localPlayer.UserId,
				}
			end
		end

		return bestMoose
	end

	-- The button that fixes a low stat wiggles inside a thick ring, so it is clear what to press
	local careButtons: { { Action: string, Stat: string?, Button: TextButton, Stroke: UIStroke? } } =
		{}
	for _, entry in
		{
			{ Action = "Feed", Stat = "Hunger", Button = feedBtn },
			{ Action = "Brush", Stat = "Cleanliness", Button = brushBtn },
			{ Action = "Water", Stat = "Thirst", Button = waterBtn },
			{ Action = "Hooves", Stat = nil, Button = hoovesBtn },
			{ Action = "Pet", Stat = "Happiness", Button = petBtn },
		} :: { { Action: string, Stat: string?, Button: TextButton } }
	do
		table.insert(careButtons, {
			Action = entry.Action,
			Stat = entry.Stat,
			Button = entry.Button,
			Stroke = entry.Button:FindFirstChildOfClass("UIStroke"),
		})
	end

	local function refreshCareButtons(mooseId: string)
		local moose = deps.State.GetMooseById(mooseId)
		local tilt = if math.floor(os.clock() * 2.5) % 2 == 0 then 5 else -5
		for _, care in careButtons do
			local resting = isOnCooldown(mooseId, care.Action)
				or (care.Action == "Brush" and isBrushing)
			local value = if moose and care.Stat then moose.Stats[care.Stat] else nil
			local needed = not resting and type(value) == "number" and value < NEEDS_CARE_BELOW
			care.Button.BackgroundTransparency = if resting then 0.6 else 0
			care.Button.TextTransparency = if resting then 0.6 else 0
			care.Button.Rotation = if needed then tilt else 0
			if care.Stroke then
				care.Stroke.Color = if needed then Theme.BerryCoral else Theme.HoneyWoodDark
				care.Stroke.Thickness = if needed then 3 else 1.5
				care.Stroke.Transparency = if needed then 0 else 0.55
			end
		end
	end

	local function refreshLeadingVisuals(nearest: NearbyMoose?)
		local ledId = deps.State.GetLedMooseId()
		local mountedId = deps.State.GetMountedMooseId()
		local isLeading = ledId ~= nil and mountedId == nil

		if nearest and nearest.IsOwned then
			if ledId == nearest.MooseId then
				leadBtn.Text = Icons.Release
				Theme.SetButtonStyle(leadBtn, Theme.Tint(Theme.BerryCoral), Theme.Ink, true)
			else
				leadBtn.Text = Icons.Lead
				Theme.SetButtonStyle(leadBtn, Theme.Tint(LEAD_COLOR), Theme.Ink, true)
			end
		end

		if isLeading then
			local ledMoose = deps.State.GetMooseById(ledId)
			local ledName = if ledMoose then ledMoose.Name else "Moose"
			leadingLabel.Text = Icons.Lead .. Icons.Moose .. " " .. ledName
			if not nearest then
				container.Visible = true
				ownedDock.Visible = false
				otherDock.Visible = false
				leadingBar.Position = UDim2.fromScale(0.5, 1)
				leadingBar.Visible = true
			else
				leadingBar.Position = UDim2.new(0.5, 0, 1, -116)
				leadingBar.Visible = not treatPopover.Visible and not brushOverlay.Visible
			end
		else
			leadingBar.Visible = false
			if not nearest then
				container.Visible = false
			end
		end
	end

	ownedHint.Visible = not (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)

	deps.State.OnStateChanged(function()
		if treatPickerOpen then
			rebuildTreatPicker()
		end
		refreshLeadingVisuals(currentMoose)
	end)

	-- Poll nearby moose every 0.15s
	task.spawn(function()
		while gui.Parent do
			local nearest = findNearestMoose()
			local prevId = if currentMoose then currentMoose.MooseId else nil
			local nextId = if nearest then nearest.MooseId else nil

			if prevId ~= nextId then
				closeTreatPicker()
				cancelBrush()
			end

			currentMoose = nearest
			if nearest and nearest.IsOwned then
				container.Visible = true
				ownedDock.Visible = true
				otherDock.Visible = false
				ownedTitle.Text = nearest.MooseName
				refreshCareButtons(nearest.MooseId)
			elseif nearest then
				container.Visible = true
				ownedDock.Visible = false
				otherDock.Visible = true
				petOtherBtn.Text = Icons.Pet .. " " .. nearest.MooseName
				petOtherBtn.BackgroundTransparency = if isOnCooldown(nearest.MooseId, "Pet")
					then 0.45
					else 0
			end
			refreshLeadingVisuals(nearest)

			task.wait(POLL_INTERVAL)
		end
	end)
end

return CareBarUI
