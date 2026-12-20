--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Icons = require(Shared:WaitForChild("Icons"))
local SchoolCircuitLogic = require(Shared:WaitForChild("SchoolCircuitLogic"))
local Types = require(Shared:WaitForChild("Types"))

local Theme = require(script.Parent.Theme)

type PlayerData = Types.PlayerData
type UIDeps = Theme.UIDeps

local SchoolCircuitUI = {}

local initialized = false
local isOpen = false
local shell: Theme.ModalShell? = nil
local storedDeps: UIDeps? = nil

local modalContent: ScrollingFrame? = nil
local bannerGui: ScreenGui? = nil
local bannerFrame: Frame? = nil
local bannerTitle: TextLabel? = nil
local bannerHearts: TextLabel? = nil
local bannerPillsRow: Frame? = nil
local bannerBtnRow: Frame? = nil

local rebuildModal: () -> ()
local refreshBanner: () -> ()

local function heartsString(mistakes: number, maxMistakes: number): string
	local left = math.max(0, maxMistakes - mistakes)
	local parts: { string } = {}
	for i = 1, maxMistakes do
		table.insert(parts, if i <= left then "♥" else "♡")
	end
	return table.concat(parts, " ")
end

local function stylePill(pill: Frame)
	pill.Size = UDim2.fromOffset(0, 34)
	local label = pill:FindFirstChild("Label")
	if label and label:IsA("TextLabel") then
		label.TextSize = 20
	end
end

refreshBanner = function()
	local deps = storedDeps
	local frame = bannerFrame
	local titleLbl = bannerTitle
	local heartsLbl = bannerHearts
	local pillsRow = bannerPillsRow
	local btnRow = bannerBtnRow
	if
		not deps
		or not deps.SchoolCircuit
		or not frame
		or not titleLbl
		or not heartsLbl
		or not pillsRow
		or not btnRow
	then
		return
	end

	local st = deps.SchoolCircuit.GetState()
	local phase = st.Phase
	if phase == "Idle" or not phase then
		frame.Visible = false
		return
	end

	frame.Visible = true
	Theme.ClearChildren(pillsRow)
	Theme.ClearChildren(btnRow)

	if phase == "Teaching" then
		titleLbl.Text = string.format(
			"%s %d/%d",
			Icons.Watch,
			math.max(1, st.DemoStepIndex),
			math.max(1, st.TotalSteps)
		)
		titleLbl.TextColor3 = Theme.Ink
		heartsLbl.Text = ""
		heartsLbl.TextColor3 = Theme.HoneyWood

		local seq = st.Sequence or {}
		for i, letter in seq do
			local isActive = i == st.DemoStepIndex
			local isShown = i < st.DemoStepIndex
			local bg = if isActive
				then Theme.WarmGold
				elseif isShown then Theme.CreekBlue
				else Theme.CreamDark
			local fg = if isActive or not isShown then Theme.Ink else Theme.White
			local pill = Theme.CreateBadge(
				pillsRow,
				if isActive or isShown then (Icons.Markers[letter] or letter) else "?",
				bg,
				fg,
				i
			)
			stylePill(pill)
		end

		local stopBtn = Theme.CreateButton(btnRow, Icons.No, {
			BackgroundColor3 = Theme.CreamDark,
			TextColor3 = Theme.Ink,
			Size = UDim2.fromOffset(68, 46),
			CornerRadius = Theme.RadiusPill,
			TextSize = 26,
		})
		stopBtn.MouseButton1Click:Connect(function()
			deps.SchoolCircuit.CancelCircuit()
		end)
	elseif phase == "Repeating" then
		titleLbl.Text = string.format(
			"%s%s %d/%d",
			Icons.YourTurn,
			Icons.Ride,
			st.CompletedSteps,
			math.max(1, st.TotalSteps)
		)
		titleLbl.TextColor3 = Theme.Ink
		heartsLbl.Text = heartsString(st.Mistakes, st.MaxMistakes)
		heartsLbl.TextColor3 = Theme.BerryCoral

		for i = 1, st.TotalSteps do
			local doneLetter = st.CompletedLetters[i]
			local isDone = type(doneLetter) == "string"
			local pill = Theme.CreateBadge(
				pillsRow,
				if isDone then (Icons.Markers[doneLetter] or doneLetter) else "?",
				if isDone then Theme.ForestPine else Theme.CreamDark,
				if isDone then Theme.White else Theme.MutedInk,
				i
			)
			stylePill(pill)
		end

		local peekBtn = Theme.CreateButton(btnRow, Icons.Watch, {
			BackgroundColor3 = if st.UsedHint then Theme.DisabledBg else Theme.WarmGold,
			TextColor3 = if st.UsedHint then Theme.DisabledText else Theme.Ink,
			Size = UDim2.fromOffset(68, 46),
			CornerRadius = Theme.RadiusPill,
			TextSize = 26,
		})
		peekBtn.Active = not st.UsedHint
		peekBtn.MouseButton1Click:Connect(function()
			if not st.UsedHint then
				deps.SchoolCircuit.ReplayDemo()
			end
		end)

		local stopBtn = Theme.CreateButton(btnRow, Icons.No, {
			BackgroundColor3 = Theme.CreamDark,
			TextColor3 = Theme.Ink,
			Size = UDim2.fromOffset(68, 46),
			CornerRadius = Theme.RadiusPill,
			TextSize = 26,
		})
		stopBtn.MouseButton1Click:Connect(function()
			deps.SchoolCircuit.CancelCircuit()
		end)
	elseif phase == "Completed" then
		titleLbl.Text = string.format("%s +%d%s", Icons.Party, st.LastCoinsReward, Icons.Coin)
		titleLbl.TextColor3 = Theme.ForestPine
		heartsLbl.Text = string.format("+%d%s", st.LastBondReward, Icons.Bond)
		heartsLbl.TextColor3 = Theme.AuroraViolet

		for i = 1, #st.CompletedLetters do
			local pill = Theme.CreateBadge(
				pillsRow,
				Icons.Markers[st.CompletedLetters[i]] or st.CompletedLetters[i],
				Theme.ForestPine,
				Theme.White,
				i
			)
			stylePill(pill)
		end

		local againBtn = Theme.CreateButton(btnRow, Icons.Again, {
			BackgroundColor3 = Theme.CreekBlue,
			TextColor3 = Theme.White,
			Size = UDim2.fromOffset(68, 46),
			CornerRadius = Theme.RadiusPill,
			TextSize = 26,
		})
		againBtn.MouseButton1Click:Connect(function()
			deps.SchoolCircuit.StartCircuit(st.DifficultyId)
		end)

		local doneBtn = Theme.CreateButton(btnRow, Icons.Yes, {
			BackgroundColor3 = Theme.CreamDark,
			TextColor3 = Theme.Ink,
			Size = UDim2.fromOffset(68, 46),
			CornerRadius = Theme.RadiusPill,
			TextSize = 26,
		})
		doneBtn.MouseButton1Click:Connect(function()
			deps.SchoolCircuit.CancelCircuit()
		end)
	elseif phase == "Failed" then
		titleLbl.Text = Icons.Again .. Icons.Moose
		titleLbl.TextColor3 = Theme.Danger
		heartsLbl.Text = heartsString(st.MaxMistakes, st.MaxMistakes)
		heartsLbl.TextColor3 = Theme.Danger

		local againBtn = Theme.CreateButton(btnRow, Icons.Again, {
			BackgroundColor3 = Theme.BerryCoral,
			TextColor3 = Theme.White,
			Size = UDim2.fromOffset(68, 46),
			CornerRadius = Theme.RadiusPill,
			TextSize = 26,
		})
		againBtn.MouseButton1Click:Connect(function()
			deps.SchoolCircuit.StartCircuit(st.DifficultyId)
		end)

		local doneBtn = Theme.CreateButton(btnRow, Icons.Yes, {
			BackgroundColor3 = Theme.CreamDark,
			TextColor3 = Theme.Ink,
			Size = UDim2.fromOffset(68, 46),
			CornerRadius = Theme.RadiusPill,
			TextSize = 26,
		})
		doneBtn.MouseButton1Click:Connect(function()
			deps.SchoolCircuit.CancelCircuit()
		end)
	end
end

rebuildModal = function()
	local deps = storedDeps
	local scroll = modalContent
	if not deps or not scroll or not isOpen then
		return
	end

	Theme.ClearChildren(scroll)

	local data: PlayerData? = deps.State.GetData()
	local completedCount = if data and type(data.SchoolCircuitsCompleted) == "number"
		then data.SchoolCircuitsCompleted
		else 0
	local isMounted = deps.State.GetMountedMooseId() ~= nil
	local order = 0

	-- Intro summary card
	order += 1
	local intro = Theme.CreateCard(scroll, {
		Name = "CircuitIntroCard",
		BackgroundColor3 = Color3.fromRGB(234, 246, 252),
		StrokeColor = Theme.CreekBlue,
		StrokeThickness = 2,
		StrokeTransparency = 0.2,
		CornerRadius = Theme.RadiusMedium,
		Size = UDim2.new(1, 0, 0, 74),
		LayoutOrder = order,
	})
	Theme.AddPadding(intro, 10, 10, 12, 12)

	local introText = Instance.new("TextLabel")
	introText.BackgroundTransparency = 1
	introText.Size = UDim2.new(1, -158, 1, 0)
	introText.Font = Theme.FontBold
	introText.Text =
		table.concat({ Icons.Watch, Icons.Next, Icons.Ride, Icons.Next, Icons.Party }, "  ")
	introText.TextColor3 = Theme.Ink
	introText.TextSize = 32
	introText.TextWrapped = true
	introText.TextXAlignment = Enum.TextXAlignment.Left
	introText.Parent = intro

	local badgeWrap = Instance.new("Frame")
	badgeWrap.BackgroundTransparency = 1
	badgeWrap.AnchorPoint = Vector2.new(1, 0.5)
	badgeWrap.Position = UDim2.fromScale(1, 0.5)
	badgeWrap.Size = UDim2.fromOffset(146, 30)
	badgeWrap.Parent = intro

	local masteredBadge = Theme.CreateBadge(
		badgeWrap,
		Icons.Party .. " " .. tostring(completedCount),
		Theme.WarmGold,
		Theme.Ink,
		1
	)
	masteredBadge.AnchorPoint = Vector2.new(1, 0.5)
	masteredBadge.Position = UDim2.fromScale(1, 0.5)

	if not isMounted then
		order += 1
		local warnCard = Theme.CreateCard(scroll, {
			Name = "MountFirstCard",
			BackgroundColor3 = Color3.fromRGB(255, 242, 214),
			StrokeColor = Theme.WarmGold,
			StrokeThickness = 2,
			StrokeTransparency = 0.15,
			CornerRadius = Theme.RadiusMedium,
			Size = UDim2.new(1, 0, 0, 66),
			LayoutOrder = order,
		})
		Theme.AddPadding(warnCard, 8, 8, 12, 12)

		local warnLbl = Instance.new("TextLabel")
		warnLbl.BackgroundTransparency = 1
		warnLbl.Size = UDim2.new(1, -162, 1, 0)
		warnLbl.Font = Theme.FontBold
		warnLbl.Text = Icons.YourTurn .. " " .. Icons.Moose
		warnLbl.TextColor3 = Theme.Ink
		warnLbl.TextSize = 28
		warnLbl.TextXAlignment = Enum.TextXAlignment.Left
		warnLbl.TextTruncate = Enum.TextTruncate.AtEnd
		warnLbl.Parent = warnCard

		local activeMoose = deps.State.GetActiveMoose()
		local mountBtn = Theme.CreateButton(warnCard, Icons.Ride, {
			Name = "MountForSchoolButton",
			BackgroundColor3 = Theme.ForestPine,
			TextColor3 = Theme.White,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(132, 48),
			CornerRadius = Theme.RadiusPill,
			TextSize = 30,
		})
		Theme.SetButtonStyle(mountBtn, Theme.ForestPine, Theme.White, activeMoose ~= nil)
		mountBtn.MouseButton1Click:Connect(function()
			local target = deps.State.GetActiveMoose()
			if target and deps.Remotes.MountMoose then
				deps.Remotes.MountMoose:FireServer({ MooseId = target.Id })
			end
		end)
	end

	local diffColors = {
		calf_trail = Theme.ForestPine,
		ranger_test = Theme.CreekBlue,
		king_circuit = Theme.AuroraViolet,
	}

	for level, diff in SchoolCircuitLogic.Difficulties do
		order += 1
		local accent = diffColors[diff.Id] or Theme.CreekBlue
		local card = Theme.CreateCard(scroll, {
			Name = "DifficultyCard_" .. diff.Id,
			BackgroundColor3 = Theme.CreamLight,
			StrokeColor = accent,
			StrokeThickness = 2,
			StrokeTransparency = 0.25,
			CornerRadius = Theme.RadiusMedium,
			Size = UDim2.new(1, 0, 0, 86),
			LayoutOrder = order,
		})
		Theme.AddPadding(card, 10, 10, 12, 12)

		local title = Instance.new("TextLabel")
		title.BackgroundTransparency = 1
		title.Size = UDim2.new(1, -148, 0, 34)
		title.Font = Theme.FontHeading
		title.Text = string.rep(Icons.School, level)
		title.TextColor3 = Theme.Ink
		title.TextSize = 28
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextTruncate = Enum.TextTruncate.AtEnd
		title.Parent = card

		local rewards = Instance.new("TextLabel")
		rewards.BackgroundTransparency = 1
		rewards.Position = UDim2.fromOffset(0, 38)
		rewards.Size = UDim2.new(1, -148, 0, 26)
		rewards.Font = Theme.FontBold
		rewards.Text =
			string.format("+%d%s  +%d%s", diff.BaseCoins, Icons.Coin, diff.BondReward, Icons.Bond)
		rewards.TextColor3 = Theme.HoneyWood
		rewards.TextSize = 18
		rewards.TextXAlignment = Enum.TextXAlignment.Left
		rewards.TextTruncate = Enum.TextTruncate.AtEnd
		rewards.Parent = card

		local startBtn = Theme.CreateButton(card, Icons.Start, {
			Name = "StartCircuit_" .. diff.Id,
			BackgroundColor3 = accent,
			TextColor3 = Theme.White,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(120, 54),
			CornerRadius = Theme.RadiusPill,
			TextSize = 32,
		})
		Theme.SetButtonStyle(startBtn, accent, Theme.White, isMounted)
		startBtn.MouseButton1Click:Connect(function()
			if not isMounted or not deps.SchoolCircuit then
				return
			end
			deps.OpenPanel(nil)
			deps.SchoolCircuit.StartCircuit(diff.Id)
		end)
	end
end

function SchoolCircuitUI.Open(_context: any?)
	if not shell then
		return
	end
	isOpen = true
	shell.Overlay.Visible = true
	shell.PlayOpenAnim()
	rebuildModal()
end

function SchoolCircuitUI.Close()
	isOpen = false
	if shell then
		shell.Overlay.Visible = false
	end
end

function SchoolCircuitUI.IsOpen(): boolean
	return isOpen
end

function SchoolCircuitUI.Init(deps: UIDeps)
	if initialized then
		return SchoolCircuitUI
	end
	initialized = true
	storedDeps = deps

	-- 1. Trail test selection modal
	local gui = Theme.CreateScreenGui("CalebSchoolCircuitModal", 29)
	local createdShell = Theme.MakeModalShell(
		gui,
		Icons.Ride .. Icons.School,
		Theme.CreekBlue,
		function()
			deps.OpenPanel(nil)
		end,
		{
			Name = "SchoolCircuitOverlay",
			Size = UDim2.fromScale(0.9, 0.8),
			MaxSize = Vector2.new(720, 480),
			MinSize = Vector2.new(300, 320),
		}
	)
	shell = createdShell

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "CircuitDifficultyScroll"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.CanvasSize = UDim2.fromScale(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Theme.CreekBlue
	scroll.Parent = createdShell.Body
	Theme.AddPadding(scroll, 2, 10, 2, 8)

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.Padding = UDim.new(0, 10)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = scroll
	modalContent = scroll

	-- 2. Floating live circuit banner during Teaching / Repeating / Completed / Failed
	local bGui = Theme.CreateScreenGui("CalebSchoolBanner", 15)
	bannerGui = bGui

	local bCard = Theme.CreateCard(bGui, {
		Name = "LiveCircuitBanner",
		BackgroundColor3 = Theme.Cream,
		StrokeColor = Theme.CreekBlue,
		StrokeThickness = 2.4,
		StrokeTransparency = 0.08,
		CornerRadius = Theme.RadiusLarge,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 74),
		Size = UDim2.new(0.92, 0, 0, 112),
	})
	bCard.Visible = false
	Theme.AddPadding(bCard, 8, 8, 14, 14)

	local bConstraint = Instance.new("UISizeConstraint")
	bConstraint.MaxSize = Vector2.new(620, 116)
	bConstraint.MinSize = Vector2.new(280, 110)
	bConstraint.Parent = bCard
	bannerFrame = bCard

	local topRow = Instance.new("Frame")
	topRow.BackgroundTransparency = 1
	topRow.Size = UDim2.new(1, 0, 0, 34)
	topRow.Parent = bCard

	local tLbl = Instance.new("TextLabel")
	tLbl.BackgroundTransparency = 1
	tLbl.Size = UDim2.new(1, -110, 1, 0)
	tLbl.Font = Theme.FontHeading
	tLbl.Text = ""
	tLbl.TextColor3 = Theme.Ink
	tLbl.TextSize = 26
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.TextTruncate = Enum.TextTruncate.AtEnd
	tLbl.Parent = topRow
	bannerTitle = tLbl

	local hLbl = Instance.new("TextLabel")
	hLbl.BackgroundTransparency = 1
	hLbl.AnchorPoint = Vector2.new(1, 0)
	hLbl.Position = UDim2.fromScale(1, 0)
	hLbl.Size = UDim2.fromOffset(106, 34)
	hLbl.Font = Theme.FontHeading
	hLbl.Text = ""
	hLbl.TextColor3 = Theme.BerryCoral
	hLbl.TextSize = 24
	hLbl.TextXAlignment = Enum.TextXAlignment.Right
	hLbl.Parent = topRow
	bannerHearts = hLbl

	local bottomRow = Instance.new("Frame")
	bottomRow.BackgroundTransparency = 1
	bottomRow.Position = UDim2.fromOffset(0, 42)
	bottomRow.Size = UDim2.new(1, 0, 0, 50)
	bottomRow.Parent = bCard

	local pills = Instance.new("Frame")
	pills.Name = "StepPillsRow"
	pills.BackgroundTransparency = 1
	pills.Size = UDim2.new(1, -166, 1, 0)
	pills.Parent = bottomRow

	local pillsLayout = Instance.new("UIListLayout")
	pillsLayout.FillDirection = Enum.FillDirection.Horizontal
	pillsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	pillsLayout.Padding = UDim.new(0, 5)
	pillsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pillsLayout.Parent = pills
	bannerPillsRow = pills

	local btns = Instance.new("Frame")
	btns.Name = "BannerButtons"
	btns.BackgroundTransparency = 1
	btns.AnchorPoint = Vector2.new(1, 0.5)
	btns.Position = UDim2.fromScale(1, 0.5)
	btns.Size = UDim2.fromOffset(160, 48)
	btns.Parent = bottomRow

	local btnsLayout = Instance.new("UIListLayout")
	btnsLayout.FillDirection = Enum.FillDirection.Horizontal
	btnsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	btnsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	btnsLayout.Padding = UDim.new(0, 6)
	btnsLayout.Parent = btns
	bannerBtnRow = btns

	deps.State.OnStateChanged(function()
		if isOpen then
			rebuildModal()
		end
	end)
	if deps.SchoolCircuit then
		deps.SchoolCircuit.OnStateChanged(function()
			refreshBanner()
		end)
	end

	_ = bannerGui
	return SchoolCircuitUI
end

return SchoolCircuitUI
