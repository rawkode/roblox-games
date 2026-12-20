--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local HorseCatalog = require(Shared:WaitForChild("HorseCatalog"))
local Types = require(Shared:WaitForChild("Types"))

local Theme = require(script.Parent.Theme)

type UIDeps = Theme.UIDeps
type PlayerData = Types.PlayerData

local CareBarUI = {}

local DETECT_RADIUS = 18
local POLL_INTERVAL = 0.15
local BRUSH_DURATION = 1.2

local initialized = false

type NearbyHorse = {
	Model: Model,
	HorseId: string,
	OwnerUserId: number,
	HorseName: string,
	IsOwned: boolean,
}

function CareBarUI.Init(deps: UIDeps)
	if initialized then
		return
	end
	initialized = true

	local localPlayer = Players.LocalPlayer
	local gui = Theme.CreateScreenGui("SeraphinaCareBarUI", 12)

	local container = Instance.new("Frame")
	container.Name = "CareBarRoot"
	container.BackgroundTransparency = 1
	container.AnchorPoint = Vector2.new(0.5, 1)
	container.Position = UDim2.new(0.5, 0, 1, -14)
	container.Size = UDim2.new(0.94, 0, 0, 175)
	container.Visible = false
	container.Parent = gui

	local rootConstraint = Instance.new("UISizeConstraint")
	rootConstraint.MinSize = Vector2.new(290, 90)
	rootConstraint.MaxSize = Vector2.new(780, 190)
	rootConstraint.Parent = container

	-- Persistent Leading status bar (stays visible even if player walks ahead of horse)
	local leadingBar = Theme.CreateCard(container, {
		Name = "LeadingStatusBar",
		BackgroundColor3 = Theme.Cream,
		StrokeColor = Theme.WarmGold,
		StrokeThickness = 2.2,
		StrokeTransparency = 0.12,
		CornerRadius = Theme.RadiusPill,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(0, 46),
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
	leadingLabel.Text = "Leading"
	leadingLabel.TextColor3 = Theme.Ink
	leadingLabel.TextSize = 14
	leadingLabel.LayoutOrder = 1
	leadingLabel.Parent = leadingBar

	local leadingReleaseBtn = Theme.CreateButton(leadingBar, "Release", {
		Name = "LeadingReleaseButton",
		BackgroundColor3 = Theme.SoftRose,
		TextColor3 = Theme.White,
		Size = UDim2.fromOffset(74, 32),
		CornerRadius = Theme.RadiusPill,
		TextSize = 12,
		LayoutOrder = 2,
	})

	local leadingToStallBtn = Theme.CreateButton(leadingBar, "To Stall", {
		Name = "LeadingToStallButton",
		BackgroundColor3 = Theme.HoneyWoodDark,
		TextColor3 = Theme.White,
		Size = UDim2.fromOffset(74, 32),
		CornerRadius = Theme.RadiusPill,
		TextSize = 12,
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
		Position = UDim2.new(0.5, 0, 1, -92),
		Size = UDim2.fromOffset(0, 56),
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
		StrokeColor = Theme.SkyBlue,
		StrokeThickness = 2,
		StrokeTransparency = 0.15,
		CornerRadius = Theme.RadiusPill,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -92),
		Size = UDim2.fromOffset(230, 34),
		ZIndex = 6,
	})
	brushOverlay.Visible = false
	Theme.AddPadding(brushOverlay, 6, 6, 10, 10)

	local brushBar = Theme.CreateProgressBar(brushOverlay, Theme.SkyBlue, 20, "Brushing coat...")

	-- Main Owned Horse Dock
	local ownedDock = Theme.CreateCard(container, {
		Name = "OwnedCareDock",
		BackgroundColor3 = Theme.Cream,
		StrokeColor = Theme.HoneyWood,
		StrokeThickness = 2.4,
		StrokeTransparency = 0.18,
		CornerRadius = Theme.RadiusLarge,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(1, 0, 0, 84),
	})
	Theme.AddPadding(ownedDock, 7, 8, 10, 10)

	local ownedTopRow = Instance.new("Frame")
	ownedTopRow.BackgroundTransparency = 1
	ownedTopRow.Size = UDim2.new(1, 0, 0, 22)
	ownedTopRow.Parent = ownedDock

	local ownedTitle = Instance.new("TextLabel")
	ownedTitle.Name = "HorseTitle"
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
	ownedHint.Text = "E: Ride  •  L: Lead"
	ownedHint.TextColor3 = Theme.MutedInk
	ownedHint.TextSize = 11
	ownedHint.TextXAlignment = Enum.TextXAlignment.Right
	ownedHint.Parent = ownedTopRow

	local buttonsScroll = Instance.new("ScrollingFrame")
	buttonsScroll.Name = "CareButtonsRow"
	buttonsScroll.BackgroundTransparency = 1
	buttonsScroll.BorderSizePixel = 0
	buttonsScroll.Position = UDim2.fromOffset(0, 26)
	buttonsScroll.Size = UDim2.new(1, 0, 0, 42)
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

	-- Visitor Horse Dock (pet other players' horses)
	local otherDock = Theme.CreateCard(container, {
		Name = "OtherCareDock",
		BackgroundColor3 = Theme.Cream,
		StrokeColor = Theme.SoftRose,
		StrokeThickness = 2.2,
		StrokeTransparency = 0.2,
		CornerRadius = Theme.RadiusPill,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(0, 52),
	})
	otherDock.AutomaticSize = Enum.AutomaticSize.X
	otherDock.Visible = false
	Theme.AddPadding(otherDock, 7, 7, 12, 12)

	local petOtherBtn = Theme.CreateButton(otherDock, "Pet Horse", {
		Name = "PetOtherButton",
		BackgroundColor3 = Theme.SoftRose,
		TextColor3 = Theme.White,
		Size = UDim2.fromOffset(0, 36),
		CornerRadius = Theme.RadiusPill,
		TextSize = 15,
	})
	petOtherBtn.AutomaticSize = Enum.AutomaticSize.X
	Theme.AddPadding(petOtherBtn, 0, 0, 16, 16)

	local currentHorse: NearbyHorse? = nil
	local treatPickerOpen = false
	local isBrushing = false
	local brushToken = 0
	local localCooldowns: { [string]: number } = {}

	local function getCooldownKey(horseId: string, action: string): string
		return horseId .. ":" .. action
	end

	local function isOnCooldown(horseId: string, action: string): boolean
		local expires = localCooldowns[getCooldownKey(horseId, action)]
		return expires ~= nil and os.clock() < expires
	end

	local function setCooldown(horseId: string, action: string)
		local cd = (Config.CARE_COOLDOWNS :: any)[action] or 3
		localCooldowns[getCooldownKey(horseId, action)] = os.clock() + cd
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

		for idx, treat in HorseCatalog.Treats do
			local count = if treat.Infinite then -1 else (treatsMap[treat.Id] or 0)
			local available = treat.Infinite or count > 0
			local countText = if treat.Infinite then "∞" else tostring(count)

			local tBtn =
				Theme.CreateButton(treatPopover, string.format("%s (%s)", treat.Name, countText), {
					Name = "Treat_" .. treat.Id,
					BackgroundColor3 = if available
						then Theme.RgbToColor3(treat.Color)
						else Theme.DisabledBg,
					TextColor3 = if available then Theme.Ink else Theme.DisabledText,
					Size = UDim2.fromOffset(0, 38),
					CornerRadius = Theme.RadiusPill,
					TextSize = 12,
					LayoutOrder = idx,
					StrokeColor = Theme.HoneyWood,
					StrokeThickness = 1.5,
					StrokeTransparency = 0.4,
				})
			tBtn.AutomaticSize = Enum.AutomaticSize.X
			tBtn.Active = available
			Theme.AddPadding(tBtn, 0, 0, 11, 11)

			tBtn.MouseButton1Click:Connect(function()
				if not available or not currentHorse then
					return
				end
				if isOnCooldown(currentHorse.HorseId, "Feed") then
					return
				end
				setCooldown(currentHorse.HorseId, "Feed")
				closeTreatPicker()
				if deps.Remotes.PerformCare then
					deps.Remotes.PerformCare:FireServer({
						HorseId = currentHorse.HorseId,
						Action = "Feed",
						TreatId = treat.Id,
					})
				end
			end)
		end

		local shopBtn = Theme.CreateButton(treatPopover, "+ Shop", {
			Name = "OpenTreatShopButton",
			BackgroundColor3 = Theme.MeadowSage,
			TextColor3 = Theme.White,
			Size = UDim2.fromOffset(0, 38),
			CornerRadius = Theme.RadiusPill,
			TextSize = 12,
			LayoutOrder = 99,
		})
		shopBtn.AutomaticSize = Enum.AutomaticSize.X
		Theme.AddPadding(shopBtn, 0, 0, 10, 10)
		shopBtn.MouseButton1Click:Connect(function()
			closeTreatPicker()
			deps.OpenPanel("TackShop", { Tab = "Treats" })
		end)
	end

	local function makeDockBtn(
		label: string,
		color: Color3,
		textColor: Color3,
		width: number,
		order: number,
		onClick: () -> ()
	): TextButton
		local btn = Theme.CreateButton(buttonsScroll, label, {
			Name = label .. "CareButton",
			BackgroundColor3 = color,
			TextColor3 = textColor,
			Size = UDim2.fromOffset(width, 38),
			CornerRadius = Theme.RadiusMedium,
			TextSize = 13,
			LayoutOrder = order,
		})
		btn.MouseButton1Click:Connect(onClick)
		return btn
	end

	-- Action buttons on owned dock
	local feedBtn = makeDockBtn("Feed", Theme.WarmGold, Theme.Ink, 72, 1, function()
		if not currentHorse or not currentHorse.IsOwned then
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

	local brushBtn = makeDockBtn("Brush", Theme.SkyBlue, Theme.Ink, 76, 2, function()
		if not currentHorse or not currentHorse.IsOwned or isBrushing then
			return
		end
		local targetHorse = currentHorse
		if isOnCooldown(targetHorse.HorseId, "Brush") then
			return
		end
		closeTreatPicker()
		isBrushing = true
		brushToken += 1
		local myToken = brushToken

		brushOverlay.Visible = true
		brushBar.Fill.Size = UDim2.fromScale(0, 1)
		if brushBar.Label then
			brushBar.Label.Text = "Brushing " .. targetHorse.HorseName .. "..."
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
			if not currentHorse or currentHorse.HorseId ~= targetHorse.HorseId then
				return
			end
			setCooldown(targetHorse.HorseId, "Brush")
			if deps.Remotes.PerformCare then
				deps.Remotes.PerformCare:FireServer({
					HorseId = targetHorse.HorseId,
					Action = "Brush",
				})
			end
		end)
	end)

	local waterBtn = makeDockBtn(
		"Water",
		Color3.fromRGB(110, 186, 232),
		Theme.White,
		76,
		3,
		function()
			if not currentHorse or not currentHorse.IsOwned then
				return
			end
			if isOnCooldown(currentHorse.HorseId, "Water") then
				return
			end
			closeTreatPicker()
			cancelBrush()
			setCooldown(currentHorse.HorseId, "Water")
			if deps.Remotes.PerformCare then
				deps.Remotes.PerformCare:FireServer({
					HorseId = currentHorse.HorseId,
					Action = "Water",
				})
			end
		end
	)

	local hoovesBtn = makeDockBtn("Hooves", Theme.HoneyWood, Theme.White, 78, 4, function()
		if not currentHorse or not currentHorse.IsOwned then
			return
		end
		if isOnCooldown(currentHorse.HorseId, "Hooves") then
			return
		end
		closeTreatPicker()
		cancelBrush()
		setCooldown(currentHorse.HorseId, "Hooves")
		if deps.Remotes.PerformCare then
			deps.Remotes.PerformCare:FireServer({
				HorseId = currentHorse.HorseId,
				Action = "Hooves",
			})
		end
	end)

	local petBtn = makeDockBtn("Pet", Theme.SoftRose, Theme.White, 68, 5, function()
		if not currentHorse or not currentHorse.IsOwned then
			return
		end
		if isOnCooldown(currentHorse.HorseId, "Pet") then
			return
		end
		closeTreatPicker()
		cancelBrush()
		setCooldown(currentHorse.HorseId, "Pet")
		if deps.Remotes.PerformCare then
			deps.Remotes.PerformCare:FireServer({
				HorseId = currentHorse.HorseId,
				Action = "Pet",
			})
		end
	end)

	makeDockBtn("Ride", Theme.MeadowSage, Theme.White, 76, 6, function()
		if not currentHorse or not currentHorse.IsOwned then
			return
		end
		closeTreatPicker()
		cancelBrush()
		if deps.Remotes.MountHorse then
			deps.Remotes.MountHorse:FireServer({ HorseId = currentHorse.HorseId })
		end
	end)

	local LEAD_COLOR = Color3.fromRGB(214, 162, 92)

	local leadBtn = makeDockBtn("Lead", LEAD_COLOR, Theme.White, 76, 7, function()
		if not currentHorse or not currentHorse.IsOwned then
			return
		end
		closeTreatPicker()
		cancelBrush()
		if deps.Remotes.ToggleLeadHorse then
			deps.Remotes.ToggleLeadHorse:FireServer({ HorseId = currentHorse.HorseId })
		end
	end)

	makeDockBtn("To Stall", Theme.HoneyWoodDark, Theme.White, 80, 8, function()
		if not currentHorse or not currentHorse.IsOwned then
			return
		end
		closeTreatPicker()
		cancelBrush()
		if deps.Remotes.ReturnHorseToStall then
			deps.Remotes.ReturnHorseToStall:FireServer({ HorseId = currentHorse.HorseId })
		end
	end)

	makeDockBtn("Tack", Theme.Lavender, Theme.White, 74, 9, function()
		if not currentHorse or not currentHorse.IsOwned then
			return
		end
		closeTreatPicker()
		cancelBrush()
		deps.OpenPanel("TackShop", { HorseId = currentHorse.HorseId })
	end)

	leadingReleaseBtn.MouseButton1Click:Connect(function()
		if deps.Remotes.ToggleLeadHorse then
			deps.Remotes.ToggleLeadHorse:FireServer({})
		end
	end)

	leadingToStallBtn.MouseButton1Click:Connect(function()
		local ledId = deps.State.GetLedHorseId()
		if ledId and deps.Remotes.ReturnHorseToStall then
			deps.Remotes.ReturnHorseToStall:FireServer({ HorseId = ledId })
		end
	end)

	petOtherBtn.MouseButton1Click:Connect(function()
		if not currentHorse or currentHorse.IsOwned then
			return
		end
		if isOnCooldown(currentHorse.HorseId, "Pet") then
			return
		end
		setCooldown(currentHorse.HorseId, "Pet")
		if deps.Remotes.PerformCare then
			deps.Remotes.PerformCare:FireServer({
				HorseId = currentHorse.HorseId,
				Action = "Pet",
			})
		end
	end)

	-- Quick-mount (E) and Lead toggle (L) keybinds
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or UserInputService:GetFocusedTextBox() ~= nil then
			return
		end
		if deps.State.GetMountedHorseId() ~= nil then
			return
		end
		if input.KeyCode == Enum.KeyCode.E then
			if currentHorse and currentHorse.IsOwned then
				closeTreatPicker()
				cancelBrush()
				if deps.Remotes.MountHorse then
					deps.Remotes.MountHorse:FireServer({ HorseId = currentHorse.HorseId })
				end
			end
		elseif input.KeyCode == Enum.KeyCode.L then
			local ledId = deps.State.GetLedHorseId()
			if ledId and (not currentHorse or currentHorse.HorseId == ledId) then
				if deps.Remotes.ToggleLeadHorse then
					deps.Remotes.ToggleLeadHorse:FireServer({})
				end
			elseif currentHorse and currentHorse.IsOwned then
				closeTreatPicker()
				cancelBrush()
				if deps.Remotes.ToggleLeadHorse then
					deps.Remotes.ToggleLeadHorse:FireServer({ HorseId = currentHorse.HorseId })
				end
			end
		end
	end)

	local function findNearestHorse(): NearbyHorse?
		local data: PlayerData? = deps.State.GetData()
		if not data or not data.HasClaimedStarter then
			return nil
		end
		if deps.State.GetMountedHorseId() ~= nil then
			return nil
		end

		local character = localPlayer.Character
		local charRoot = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if not charRoot or not charRoot:IsA("BasePart") then
			return nil
		end

		local horsesFolder = workspace:FindFirstChild("Horses")
		if not horsesFolder then
			return nil
		end

		local bestHorse: NearbyHorse? = nil
		local bestDist = DETECT_RADIUS
		local charPos = charRoot.Position

		for _, child in horsesFolder:GetChildren() do
			if not child:IsA("Model") then
				continue
			end
			local horseId = child:GetAttribute("HorseId")
			if type(horseId) ~= "string" or horseId == "" then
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
				local rawName = child:GetAttribute("HorseName")
				local horseName = if type(rawName) == "string" and rawName ~= ""
					then rawName
					else "Horse"
				bestHorse = {
					Model = child,
					HorseId = horseId,
					OwnerUserId = resolvedOwner,
					HorseName = horseName,
					IsOwned = resolvedOwner == localPlayer.UserId,
				}
			end
		end

		return bestHorse
	end

	local function refreshCooldownVisuals(horseId: string)
		feedBtn.BackgroundTransparency = if isOnCooldown(horseId, "Feed") then 0.45 else 0
		brushBtn.BackgroundTransparency = if isOnCooldown(horseId, "Brush") or isBrushing
			then 0.45
			else 0
		waterBtn.BackgroundTransparency = if isOnCooldown(horseId, "Water") then 0.45 else 0
		hoovesBtn.BackgroundTransparency = if isOnCooldown(horseId, "Hooves") then 0.45 else 0
		petBtn.BackgroundTransparency = if isOnCooldown(horseId, "Pet") then 0.45 else 0
	end

	local function refreshLeadingVisuals(nearest: NearbyHorse?)
		local ledId = deps.State.GetLedHorseId()
		local mountedId = deps.State.GetMountedHorseId()
		local isLeading = ledId ~= nil and mountedId == nil

		if nearest and nearest.IsOwned then
			if ledId == nearest.HorseId then
				leadBtn.Text = "Release"
				Theme.SetButtonStyle(leadBtn, Theme.SoftRose, Theme.White, true)
			else
				leadBtn.Text = "Lead"
				Theme.SetButtonStyle(leadBtn, LEAD_COLOR, Theme.White, true)
			end
		end

		if isLeading then
			local ledHorse = deps.State.GetHorseById(ledId)
			local ledName = if ledHorse then ledHorse.Name else "Horse"
			leadingLabel.Text = "Leading " .. ledName
			if not nearest then
				container.Visible = true
				ownedDock.Visible = false
				otherDock.Visible = false
				leadingBar.Position = UDim2.fromScale(0.5, 1)
				leadingBar.Visible = true
			else
				leadingBar.Position = UDim2.new(0.5, 0, 1, -92)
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
		refreshLeadingVisuals(currentHorse)
	end)

	-- Poll nearby horses every 0.15s
	task.spawn(function()
		while gui.Parent do
			local nearest = findNearestHorse()
			local prevId = if currentHorse then currentHorse.HorseId else nil
			local nextId = if nearest then nearest.HorseId else nil

			if prevId ~= nextId then
				closeTreatPicker()
				cancelBrush()
			end

			currentHorse = nearest
			if nearest and nearest.IsOwned then
				container.Visible = true
				ownedDock.Visible = true
				otherDock.Visible = false
				ownedTitle.Text = nearest.HorseName
				refreshCooldownVisuals(nearest.HorseId)
			elseif nearest then
				container.Visible = true
				ownedDock.Visible = false
				otherDock.Visible = true
				petOtherBtn.Text = "Pet " .. nearest.HorseName
				petOtherBtn.BackgroundTransparency = if isOnCooldown(nearest.HorseId, "Pet")
					then 0.45
					else 0
			end
			refreshLeadingVisuals(nearest)

			task.wait(POLL_INTERVAL)
		end
	end)
end

return CareBarUI
