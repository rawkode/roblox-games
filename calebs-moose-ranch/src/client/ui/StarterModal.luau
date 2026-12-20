--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local MooseCatalog = require(Shared:WaitForChild("MooseCatalog"))
local Types = require(Shared:WaitForChild("Types"))

local Theme = require(script.Parent.Theme)

type UIDeps = Theme.UIDeps
type PlayerData = Types.PlayerData

local StarterModal = {}

local initialized = false

function StarterModal.Init(deps: UIDeps)
	if initialized then
		return
	end
	initialized = true

	local gui = Theme.CreateScreenGui("CalebStarterModal", 40)
	local shell =
		Theme.MakeModalShell(gui, "Welcome to Caleb's Moose Ranch!", Theme.ForestPine, nil, {
			Name = "StarterOverlay",
			CloseOnBackdrop = false,
			Size = UDim2.fromScale(0.9, 0.82),
			MaxSize = Vector2.new(820, 510),
			MinSize = Vector2.new(300, 360),
		})

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.FillDirection = Enum.FillDirection.Vertical
	bodyLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	bodyLayout.Padding = UDim.new(0, 10)
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Parent = shell.Body

	local subtitle = Instance.new("TextLabel")
	subtitle.Name = "Subtitle"
	subtitle.BackgroundTransparency = 1
	subtitle.Size = UDim2.new(1, 0, 0, 22)
	subtitle.LayoutOrder = 1
	subtitle.Font = Theme.FontBody
	subtitle.Text =
		"Choose your very first moose companion to begin your northern pinewoods adventure!"
	subtitle.TextColor3 = Theme.MutedInk
	subtitle.TextSize = 14
	subtitle.TextWrapped = true
	subtitle.Parent = shell.Body

	-- Cards row (scrollable on tiny screens)
	local cardsScroll = Instance.new("ScrollingFrame")
	cardsScroll.Name = "PresetsRow"
	cardsScroll.BackgroundTransparency = 1
	cardsScroll.BorderSizePixel = 0
	cardsScroll.Size = UDim2.new(1, 0, 1, -110)
	cardsScroll.CanvasSize = UDim2.fromScale(0, 0)
	cardsScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	cardsScroll.ScrollBarThickness = 5
	cardsScroll.ScrollBarImageColor3 = Theme.HoneyWood
	cardsScroll.LayoutOrder = 2
	cardsScroll.Parent = shell.Body
	Theme.AddPadding(cardsScroll, 4, 4, 4, 4)

	local grid = Instance.new("UIGridLayout")
	grid.FillDirectionMaxCells = 3
	grid.CellSize = UDim2.new(0.32, 0, 0, 265)
	grid.CellPadding = UDim2.new(0.02, 0, 0, 10)
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = cardsScroll

	-- Footer row: Name input + Confirm button
	local footer = Theme.CreateCard(shell.Body, {
		Name = "Footer",
		BackgroundColor3 = Theme.CreamDark,
		StrokeColor = Theme.HoneyWood,
		StrokeThickness = 1.5,
		StrokeTransparency = 0.45,
		CornerRadius = Theme.RadiusMedium,
		Size = UDim2.new(1, 0, 0, 62),
		LayoutOrder = 3,
	})
	Theme.AddPadding(footer, 8, 8, 12, 12)

	local footerLayout = Instance.new("UIListLayout")
	footerLayout.FillDirection = Enum.FillDirection.Horizontal
	footerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	footerLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	footerLayout.Padding = UDim.new(0, 10)
	footerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	footerLayout.Parent = footer

	local nameLbl = Instance.new("TextLabel")
	nameLbl.BackgroundTransparency = 1
	nameLbl.Size = UDim2.fromOffset(78, 36)
	nameLbl.LayoutOrder = 1
	nameLbl.Font = Theme.FontHeading
	nameLbl.Text = "Name:"
	nameLbl.TextColor3 = Theme.Ink
	nameLbl.TextSize = 15
	nameLbl.TextXAlignment = Enum.TextXAlignment.Right
	nameLbl.Parent = footer

	local nameBox = Instance.new("TextBox")
	nameBox.Name = "MooseNameInput"
	nameBox.BackgroundColor3 = Theme.CreamLight
	nameBox.BorderSizePixel = 0
	nameBox.Size = UDim2.new(0.42, 0, 0, 38)
	nameBox.LayoutOrder = 2
	nameBox.Font = Theme.FontBold
	nameBox.PlaceholderText = "Name your moose..."
	nameBox.PlaceholderColor3 = Theme.MutedInk
	nameBox.Text = ""
	nameBox.TextColor3 = Theme.Ink
	nameBox.TextSize = 15
	nameBox.ClearTextOnFocus = false
	nameBox.Parent = footer
	Theme.AddCorner(nameBox, Theme.RadiusSmall)
	Theme.AddStroke(nameBox, Theme.HoneyWood, 1.5, 0.35)
	Theme.AddPadding(nameBox, 4, 4, 10, 10)

	local nameConstraint = Instance.new("UISizeConstraint")
	nameConstraint.MinSize = Vector2.new(120, 38)
	nameConstraint.MaxSize = Vector2.new(260, 38)
	nameConstraint.Parent = nameBox

	nameBox:GetPropertyChangedSignal("Text"):Connect(function()
		if #nameBox.Text > Config.MAX_MOOSE_NAME_LENGTH then
			nameBox.Text = string.sub(nameBox.Text, 1, Config.MAX_MOOSE_NAME_LENGTH)
		end
	end)

	local confirmBtn = Theme.CreateButton(footer, "Welcome to Your Ranch!", {
		Name = "ConfirmStarterButton",
		BackgroundColor3 = Theme.ForestPine,
		Size = UDim2.fromOffset(220, 40),
		CornerRadius = Theme.RadiusPill,
		TextSize = 15,
		LayoutOrder = 3,
	})

	local selectedPresetId = MooseCatalog.StarterPresets[1].Id
	local submitting = false
	local cardRefs: { [string]: { Stroke: UIStroke, Badge: Frame, Card: TextButton } } = {}

	local function updateSelectionVisuals()
		for presetId, ref in cardRefs do
			local isSelected = presetId == selectedPresetId
			ref.Stroke.Color = if isSelected then Theme.WarmGold else Theme.HoneyWood
			ref.Stroke.Thickness = if isSelected then 3.5 else 1.8
			ref.Stroke.Transparency = if isSelected then 0 else 0.45
			ref.Card.BackgroundColor3 = if isSelected then Theme.CreamLight else Theme.Cream
			ref.Badge.Visible = isSelected
		end
	end

	local function selectPreset(presetId: string)
		selectedPresetId = presetId
		local preset = MooseCatalog.StarterPresetsById[presetId]
		if preset then
			nameBox.Text = preset.Name
		end
		updateSelectionVisuals()
	end

	-- Build preset cards
	for idx, preset in MooseCatalog.StarterPresets do
		local breed = MooseCatalog.BreedsById[preset.BreedId]
		local coat = MooseCatalog.CoatsById[preset.CoatId]
		local antler = MooseCatalog.AntlerFinishesById[preset.AntlerId]
		local marking = MooseCatalog.MarkingsById[preset.MarkingId]

		local cardBtn = Instance.new("TextButton")
		cardBtn.Name = "Preset_" .. preset.Id
		cardBtn.AutoButtonColor = false
		cardBtn.Text = ""
		cardBtn.BackgroundColor3 = Theme.Cream
		cardBtn.BorderSizePixel = 0
		cardBtn.LayoutOrder = idx
		cardBtn.Parent = cardsScroll

		Theme.AddCorner(cardBtn, Theme.RadiusLarge)
		local stroke = Theme.AddStroke(cardBtn, Theme.HoneyWood, 2, 0.4)
		Theme.AddPadding(cardBtn, 12, 12, 12, 12)

		local cLayout = Instance.new("UIListLayout")
		cLayout.FillDirection = Enum.FillDirection.Vertical
		cLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		cLayout.Padding = UDim.new(0, 6)
		cLayout.SortOrder = Enum.SortOrder.LayoutOrder
		cLayout.Parent = cardBtn

		local selectedBadge = Theme.CreateBadge(cardBtn, "Selected!", Theme.WarmGold, Theme.Ink, 0)
		selectedBadge.Visible = false

		local swatchWrap = Instance.new("Frame")
		swatchWrap.BackgroundTransparency = 1
		swatchWrap.Size = UDim2.fromOffset(64, 64)
		swatchWrap.LayoutOrder = 1
		swatchWrap.Parent = cardBtn

		Theme.CreateSwatchPreview(
			swatchWrap,
			if coat then coat.Color else { 112, 74, 48 },
			if antler then antler.Color else { 154, 124, 92 },
			if marking and marking.Id ~= "solid" then marking.AccentColor else nil,
			64,
			false
		)

		local presetName = Instance.new("TextLabel")
		presetName.BackgroundTransparency = 1
		presetName.Size = UDim2.new(1, 0, 0, 22)
		presetName.LayoutOrder = 2
		presetName.Font = Theme.FontHeading
		presetName.Text = preset.Name
		presetName.TextColor3 = Theme.Ink
		presetName.TextSize = 18
		presetName.Parent = cardBtn

		local breedLbl = Instance.new("TextLabel")
		breedLbl.BackgroundTransparency = 1
		breedLbl.Size = UDim2.new(1, 0, 0, 16)
		breedLbl.LayoutOrder = 3
		breedLbl.Font = Theme.FontBold
		breedLbl.Text = if breed then breed.Name else preset.BreedId
		breedLbl.TextColor3 = Theme.HoneyWood
		breedLbl.TextSize = 12
		breedLbl.Parent = cardBtn

		local descLbl = Instance.new("TextLabel")
		descLbl.BackgroundTransparency = 1
		descLbl.Size = UDim2.new(1, 0, 0, 34)
		descLbl.LayoutOrder = 4
		descLbl.Font = Theme.FontBody
		descLbl.Text = preset.Description
		descLbl.TextColor3 = Theme.MutedInk
		descLbl.TextSize = 11
		descLbl.TextWrapped = true
		descLbl.Parent = cardBtn

		if breed then
			local statsWrap = Instance.new("Frame")
			statsWrap.BackgroundTransparency = 1
			statsWrap.Size = UDim2.new(1, 0, 0, 58)
			statsWrap.LayoutOrder = 5
			statsWrap.Parent = cardBtn

			local sLayout = Instance.new("UIListLayout")
			sLayout.Padding = UDim.new(0, 4)
			sLayout.SortOrder = Enum.SortOrder.LayoutOrder
			sLayout.Parent = statsWrap

			local function addStatRow(
				labelText: string,
				value: number,
				maxVal: number,
				color: Color3,
				order: number
			)
				local row = Instance.new("Frame")
				row.BackgroundTransparency = 1
				row.Size = UDim2.new(1, 0, 0, 15)
				row.LayoutOrder = order
				row.Parent = statsWrap

				local lbl = Instance.new("TextLabel")
				lbl.BackgroundTransparency = 1
				lbl.Size = UDim2.fromOffset(50, 15)
				lbl.Font = Theme.FontBold
				lbl.Text = labelText
				lbl.TextColor3 = Theme.MutedInk
				lbl.TextSize = 10
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.Parent = row

				local bWrap = Instance.new("Frame")
				bWrap.BackgroundTransparency = 1
				bWrap.AnchorPoint = Vector2.new(1, 0.5)
				bWrap.Position = UDim2.fromScale(1, 0.5)
				bWrap.Size = UDim2.new(1, -52, 0, 10)
				bWrap.Parent = row

				local bar = Theme.CreateProgressBar(bWrap, color, 10, nil)
				bar.SetProgress(math.clamp(value / maxVal, 0, 1), nil, color)
			end

			addStatRow("Speed", breed.Stats.TopSpeed, 50, Theme.CreekBlue, 1)
			addStatRow("Jump", breed.Stats.JumpPower, 65, Theme.BerryCoral, 2)
			addStatRow("Stamina", breed.Stats.Stamina, 145, Theme.ForestPine, 3)
		end

		cardBtn.MouseButton1Click:Connect(function()
			selectPreset(preset.Id)
		end)

		cardRefs[preset.Id] = {
			Stroke = stroke,
			Badge = selectedBadge,
			Card = cardBtn,
		}
	end

	-- Responsive grid: stack cleanly on very narrow screens
	local camera = workspace.CurrentCamera
	if camera then
		local function updateLayout()
			local w = camera.ViewportSize.X
			if w < 620 then
				grid.FillDirectionMaxCells = 1
				grid.CellSize = UDim2.new(0.96, 0, 0, 265)
			else
				grid.FillDirectionMaxCells = 3
				grid.CellSize = UDim2.new(0.32, 0, 0, 265)
			end
		end
		updateLayout()
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateLayout)
	end

	confirmBtn.MouseButton1Click:Connect(function()
		if submitting then
			return
		end
		local preset = MooseCatalog.StarterPresetsById[selectedPresetId]
		if not preset then
			return
		end
		local chosenName = string.gsub(nameBox.Text, "^%s*(.-)%s*$", "%1")
		if chosenName == "" then
			chosenName = preset.Name
		end

		submitting = true
		Theme.SetButtonStyle(confirmBtn, Theme.ForestPine, Theme.White, false)
		confirmBtn.Text = "Welcoming..."

		if deps.Remotes.ClaimStarter then
			deps.Remotes.ClaimStarter:FireServer({
				PresetId = preset.Id,
				Name = chosenName,
			})
		end

		task.delay(2, function()
			if submitting then
				submitting = false
				Theme.SetButtonStyle(confirmBtn, Theme.ForestPine, Theme.White, true)
				confirmBtn.Text = "Welcome to Your Ranch!"
			end
		end)
	end)

	selectPreset(MooseCatalog.StarterPresets[1].Id)

	local function refresh()
		local data: PlayerData? = deps.State.GetData()
		if not data then
			shell.Overlay.Visible = false
			return
		end

		local shouldShow = not data.HasClaimedStarter
		local wasVisible = shell.Overlay.Visible
		shell.Overlay.Visible = shouldShow
		if shouldShow and not wasVisible then
			shell.PlayOpenAnim()
			submitting = false
			Theme.SetButtonStyle(confirmBtn, Theme.ForestPine, Theme.White, true)
			confirmBtn.Text = "Welcome to Your Ranch!"
		elseif not shouldShow then
			submitting = false
		end
	end

	deps.State.OnStateChanged(refresh)
	refresh()
end

return StarterModal
