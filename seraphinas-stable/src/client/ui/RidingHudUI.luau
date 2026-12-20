--!strict

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.Theme)

type UIDeps = Theme.UIDeps

local RidingHudUI = {}

local initialized = false

local function getGaitColor(gait: string): Color3
	if gait == "Gallop" then
		return Theme.SoftRose
	elseif gait == "Trot" then
		return Theme.WarmGold
	else
		return Theme.SkyBlue
	end
end

function RidingHudUI.Init(deps: UIDeps)
	if initialized then
		return
	end
	initialized = true

	local gui = Theme.CreateScreenGui("SeraphinaRidingHud", 14)

	local root = Instance.new("Frame")
	root.Name = "RidingHudRoot"
	root.BackgroundTransparency = 1
	root.AnchorPoint = Vector2.new(0.5, 1)
	root.Position = UDim2.new(0.5, 0, 1, -14)
	root.Size = UDim2.new(0.92, 0, 0, 118)
	root.Visible = false
	root.Parent = gui

	local rootConstraint = Instance.new("UISizeConstraint")
	rootConstraint.MinSize = Vector2.new(320, 110)
	rootConstraint.MaxSize = Vector2.new(740, 130)
	rootConstraint.Parent = root

	local rootLayout = Instance.new("UIListLayout")
	rootLayout.FillDirection = Enum.FillDirection.Vertical
	rootLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rootLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	rootLayout.Padding = UDim.new(0, 6)
	rootLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rootLayout.Parent = root

	-- Fresh Hooves buff badge
	local buffBadge = Theme.CreateBadge(root, "Fresh Hooves! 0:00", Theme.WarmGold, Theme.Ink, 1)
	buffBadge.Visible = false
	Theme.AddStroke(buffBadge, Theme.HoneyWood, 1.5, 0.35)
	local buffLabel = buffBadge:FindFirstChild("Label") :: TextLabel

	-- Main riding dock
	local dock = Theme.CreateCard(root, {
		Name = "RidingDock",
		BackgroundColor3 = Theme.Cream,
		StrokeColor = Theme.HoneyWood,
		StrokeThickness = 2.5,
		StrokeTransparency = 0.18,
		CornerRadius = Theme.RadiusLarge,
		Size = UDim2.new(1, 0, 0, 66),
		LayoutOrder = 2,
	})
	Theme.AddPadding(dock, 8, 8, 12, 12)

	local dockLayout = Instance.new("UIListLayout")
	dockLayout.FillDirection = Enum.FillDirection.Horizontal
	dockLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	dockLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	dockLayout.Padding = UDim.new(0, 10)
	dockLayout.SortOrder = Enum.SortOrder.LayoutOrder
	dockLayout.Parent = dock

	-- Left: Gait cycle button
	local gaitBtn = Theme.CreateButton(dock, "Trot", {
		Name = "GaitButton",
		BackgroundColor3 = Theme.WarmGold,
		TextColor3 = Theme.Ink,
		Size = UDim2.fromOffset(82, 46),
		CornerRadius = Theme.RadiusMedium,
		TextSize = 14,
		LayoutOrder = 1,
	})
	gaitBtn.MouseButton1Click:Connect(function()
		deps.Riding.CycleGait()
	end)

	-- Riding School Memory Circuit button
	local schoolBtn = Theme.CreateButton(dock, "School", {
		Name = "SchoolCircuitButton",
		BackgroundColor3 = Theme.SkyBlue,
		TextColor3 = Theme.White,
		Size = UDim2.fromOffset(74, 46),
		CornerRadius = Theme.RadiusMedium,
		TextSize = 13,
		LayoutOrder = 2,
	})
	schoolBtn.MouseButton1Click:Connect(function()
		deps.OpenPanel("SchoolCircuit")
	end)

	-- Center: Horse name + Stamina bar
	local centerCol = Instance.new("Frame")
	centerCol.Name = "CenterColumn"
	centerCol.BackgroundTransparency = 1
	centerCol.Size = UDim2.new(1, -486, 1, 0)
	centerCol.LayoutOrder = 3
	centerCol.Parent = dock

	local centerConstraint = Instance.new("UISizeConstraint")
	centerConstraint.MinSize = Vector2.new(75, 44)
	centerConstraint.Parent = centerCol

	local horseTitle = Instance.new("TextLabel")
	horseTitle.BackgroundTransparency = 1
	horseTitle.Size = UDim2.new(1, 0, 0, 20)
	horseTitle.Font = Theme.FontHeading
	horseTitle.Text = "Riding"
	horseTitle.TextColor3 = Theme.Ink
	horseTitle.TextSize = 15
	horseTitle.TextXAlignment = Enum.TextXAlignment.Left
	horseTitle.TextTruncate = Enum.TextTruncate.AtEnd
	horseTitle.Parent = centerCol

	local staminaWrap = Instance.new("Frame")
	staminaWrap.BackgroundTransparency = 1
	staminaWrap.Position = UDim2.fromOffset(0, 24)
	staminaWrap.Size = UDim2.new(1, 0, 0, 18)
	staminaWrap.Parent = centerCol

	local staminaBar = Theme.CreateProgressBar(staminaWrap, Theme.MeadowSage, 18, "Stamina")

	-- Right: Touch-friendly Jump / Hold Glide button
	local jumpBtn = Theme.CreateButton(dock, "Jump", {
		Name = "JumpButton",
		BackgroundColor3 = Theme.MeadowSage,
		TextColor3 = Theme.White,
		Size = UDim2.fromOffset(118, 48),
		CornerRadius = Theme.RadiusMedium,
		TextSize = 14,
		TextWrapped = true,
		LayoutOrder = 4,
	})

	-- Return horse straight to its stall button
	local toStallBtn = Theme.CreateButton(dock, "To Stall", {
		Name = "ReturnToStallButton",
		BackgroundColor3 = Theme.HoneyWood,
		TextColor3 = Theme.White,
		Size = UDim2.fromOffset(74, 46),
		CornerRadius = Theme.RadiusMedium,
		TextSize = 13,
		LayoutOrder = 5,
	})

	-- Dismount button
	local dismountBtn = Theme.CreateButton(dock, "Dismount", {
		Name = "DismountButton",
		BackgroundColor3 = Theme.SoftRose,
		TextColor3 = Theme.White,
		Size = UDim2.fromOffset(84, 46),
		CornerRadius = Theme.RadiusMedium,
		TextSize = 13,
		LayoutOrder = 6,
	})

	-- Subtle desktop key hints
	local hintLbl = Instance.new("TextLabel")
	hintLbl.Name = "KeyHints"
	hintLbl.BackgroundTransparency = 1
	hintLbl.Size = UDim2.new(1, 0, 0, 16)
	hintLbl.LayoutOrder = 3
	hintLbl.Font = Theme.FontBold
	hintLbl.Text = "Shift: Gait  •  Space: Jump  •  F: Dismount"
	hintLbl.TextColor3 = Theme.Cream
	hintLbl.TextStrokeTransparency = 0.55
	hintLbl.TextStrokeColor3 = Theme.Ink
	hintLbl.TextSize = 12
	hintLbl.Parent = root

	local isGlideHeld = false
	local function startJumpOrGlide()
		if isGlideHeld then
			return
		end
		isGlideHeld = true
		deps.Riding.TriggerJump()
		deps.Riding.SetGlideHeld(true)
	end

	local function endGlide()
		if not isGlideHeld then
			return
		end
		isGlideHeld = false
		deps.Riding.SetGlideHeld(false)
	end

	jumpBtn.MouseButton1Down:Connect(startJumpOrGlide)
	jumpBtn.MouseButton1Up:Connect(endGlide)
	jumpBtn.MouseLeave:Connect(endGlide)

	jumpBtn.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			startJumpOrGlide()
		end
	end)
	jumpBtn.InputEnded:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			endGlide()
		end
	end)

	toStallBtn.MouseButton1Click:Connect(function()
		endGlide()
		local mountedId = deps.State.GetMountedHorseId()
		if mountedId and deps.Remotes.ReturnHorseToStall then
			deps.Remotes.ReturnHorseToStall:FireServer({ HorseId = mountedId })
		end
	end)

	dismountBtn.MouseButton1Click:Connect(function()
		endGlide()
		deps.Riding.RequestDismount()
	end)

	local function refresh()
		local mountedId = deps.State.GetMountedHorseId()
		if not mountedId then
			if root.Visible then
				endGlide()
			end
			root.Visible = false
			return
		end

		root.Visible = true
		local rState = deps.Riding.GetRidingState()
		local horse = deps.State.GetHorseById(mountedId)
		horseTitle.Text = if horse then horse.Name else "Riding"

		local gait = rState.Gait or "Trot"
		gaitBtn.Text = gait
		Theme.SetButtonStyle(
			gaitBtn,
			getGaitColor(gait),
			if gait == "Trot" then Theme.Ink else Theme.White,
			true
		)

		local maxStam = math.max(1, rState.MaxStamina or 100)
		local stam = math.clamp(rState.Stamina or 0, 0, maxStam)
		local ratio = stam / maxStam
		local stamColor = if ratio > 0.35 then Theme.MeadowSage else Theme.SoftRose
		staminaBar.SetProgress(
			ratio,
			string.format("Stamina %d%%", math.floor(ratio * 100)),
			stamColor
		)

		if rState.CanGlide then
			jumpBtn.Text = if rState.IsGliding then "Gliding!" else "Jump / Hold Glide"
			Theme.SetButtonStyle(
				jumpBtn,
				if rState.IsGliding then Theme.Lavender else Theme.SkyBlue,
				Theme.White,
				true
			)
			hintLbl.Text = "Shift: Gait  •  Space: Jump / Hold Glide  •  F: Dismount"
		else
			jumpBtn.Text = "Jump"
			Theme.SetButtonStyle(jumpBtn, Theme.MeadowSage, Theme.White, true)
			hintLbl.Text = "Shift: Gait  •  Space: Jump  •  F: Dismount"
		end

		local buffLeft = rState.HoofBuffRemaining or 0
		if buffLeft > 0 then
			buffBadge.Visible = true
			buffLabel.Text = "Fresh Hooves! " .. Theme.FormatDuration(buffLeft)
		else
			buffBadge.Visible = false
		end
	end

	-- Hide keyboard hints on touch-only mobile devices
	hintLbl.Visible = not (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)

	deps.State.OnStateChanged(refresh)
	if deps.Riding.OnRidingChanged then
		deps.Riding.OnRidingChanged(refresh)
	end

	local accum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		if not root.Visible then
			return
		end
		accum += dt
		if accum >= 0.12 then
			accum = 0
			refresh()
		end
	end)

	refresh()
end

return RidingHudUI
