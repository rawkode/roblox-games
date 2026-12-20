--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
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
			"Watch & Remember! (Step %d / %d)",
			math.max(1, st.DemoStepIndex),
			math.max(1, st.TotalSteps)
		)
		titleLbl.TextColor3 = Theme.Ink
		heartsLbl.Text = if st.UsedHint then "Peek Demo" else "Trail Test"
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
			local pill =
				Theme.CreateBadge(pillsRow, if isActive or isShown then letter else "?", bg, fg, i)
			pill.Size = UDim2.fromOffset(0, 24)
		end

		local stopBtn = Theme.CreateButton(btnRow, "Stop", {
			BackgroundColor3 = Theme.CreamDark,
			TextColor3 = Theme.Ink,
			Size = UDim2.fromOffset(66, 28),
			CornerRadius = Theme.RadiusPill,
			TextSize = 12,
		})
		stopBtn.MouseButton1Click:Connect(function()
			deps.SchoolCircuit.CancelCircuit()
		end)
	elseif phase == "Repeating" then
		titleLbl.Text = string.format(
			"Your Turn — Ride from Memory! (%d / %d)",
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
				if isDone then ("✓ " .. doneLetter) else "?",
				if isDone then Theme.ForestPine else Theme.CreamDark,
				if isDone then Theme.White else Theme.MutedInk,
				i
			)
			pill.Size = UDim2.fromOffset(0, 24)
		end

		local peekBtn = Theme.CreateButton(btnRow, if st.UsedHint then "Peek Used" else "Peek", {
			BackgroundColor3 = if st.UsedHint then Theme.DisabledBg else Theme.WarmGold,
			TextColor3 = if st.UsedHint then Theme.DisabledText else Theme.Ink,
			Size = UDim2.fromOffset(82, 28),
			CornerRadius = Theme.RadiusPill,
			TextSize = 12,
		})
		peekBtn.Active = not st.UsedHint
		peekBtn.MouseButton1Click:Connect(function()
			if not st.UsedHint then
				deps.SchoolCircuit.ReplayDemo()
			end
		end)

		local stopBtn = Theme.CreateButton(btnRow, "Stop", {
			BackgroundColor3 = Theme.CreamDark,
			TextColor3 = Theme.Ink,
			Size = UDim2.fromOffset(60, 28),
			CornerRadius = Theme.RadiusPill,
			TextSize = 12,
		})
		stopBtn.MouseButton1Click:Connect(function()
			deps.SchoolCircuit.CancelCircuit()
		end)
	elseif phase == "Completed" then
		local bonusText = if st.LastPerfectBonus > 0
			then string.format(" (Perfect +%d!)", st.LastPerfectBonus)
			else ""
		titleLbl.Text =
			string.format("Circuit Mastered! +%d Pinecones%s", st.LastCoinsReward, bonusText)
		titleLbl.TextColor3 = Theme.ForestPine
		heartsLbl.Text = string.format("+%d Bond", st.LastBondReward)
		heartsLbl.TextColor3 = Theme.AuroraViolet

		for i = 1, #st.CompletedLetters do
			local pill = Theme.CreateBadge(
				pillsRow,
				"✓ " .. st.CompletedLetters[i],
				Theme.ForestPine,
				Theme.White,
				i
			)
			pill.Size = UDim2.fromOffset(0, 24)
		end

		local againBtn = Theme.CreateButton(btnRow, "Ride Again", {
			BackgroundColor3 = Theme.CreekBlue,
			TextColor3 = Theme.White,
			Size = UDim2.fromOffset(92, 28),
			CornerRadius = Theme.RadiusPill,
			TextSize = 12,
		})
		againBtn.MouseButton1Click:Connect(function()
			deps.SchoolCircuit.StartCircuit(st.DifficultyId)
		end)

		local doneBtn = Theme.CreateButton(btnRow, "Done", {
			BackgroundColor3 = Theme.CreamDark,
			TextColor3 = Theme.Ink,
			Size = UDim2.fromOffset(62, 28),
			CornerRadius = Theme.RadiusPill,
			TextSize = 12,
		})
		doneBtn.MouseButton1Click:Connect(function()
			deps.SchoolCircuit.CancelCircuit()
		end)
	elseif phase == "Failed" then
		titleLbl.Text = "Good Try! Ready for a fresh circuit?"
		titleLbl.TextColor3 = Theme.Danger
		heartsLbl.Text = heartsString(st.MaxMistakes, st.MaxMistakes)
		heartsLbl.TextColor3 = Theme.Danger

		local againBtn = Theme.CreateButton(btnRow, "Try Again", {
			BackgroundColor3 = Theme.BerryCoral,
			TextColor3 = Theme.White,
			Size = UDim2.fromOffset(88, 28),
			CornerRadius = Theme.RadiusPill,
			TextSize = 12,
		})
		againBtn.MouseButton1Click:Connect(function()
			deps.SchoolCircuit.StartCircuit(st.DifficultyId)
		end)

		local doneBtn = Theme.CreateButton(btnRow, "Done", {
			BackgroundColor3 = Theme.CreamDark,
			TextColor3 = Theme.Ink,
			Size = UDim2.fromOffset(62, 28),
			CornerRadius = Theme.RadiusPill,
			TextSize = 12,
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
		"Watch the golden light guide you around the trail letters (A–K–E–H–C–M–B–F), remember the order, then ride it from memory!"
	introText.TextColor3 = Theme.Ink
	introText.TextSize = 12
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
		string.format("Mastered: %d", completedCount),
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
			Size = UDim2.new(1, 0, 0, 54),
			LayoutOrder = order,
		})
		Theme.AddPadding(warnCard, 8, 8, 12, 12)

		local warnLbl = Instance.new("TextLabel")
		warnLbl.BackgroundTransparency = 1
		warnLbl.Size = UDim2.new(1, -162, 1, 0)
		warnLbl.Font = Theme.FontBold
		warnLbl.Text = "Mount a moose first to start a Trail School lesson!"
		warnLbl.TextColor3 = Theme.Ink
		warnLbl.TextSize = 12
		warnLbl.TextXAlignment = Enum.TextXAlignment.Left
		warnLbl.TextTruncate = Enum.TextTruncate.AtEnd
		warnLbl.Parent = warnCard

		local activeMoose = deps.State.GetActiveMoose()
		local mountBtn = Theme.CreateButton(warnCard, "Mount Active Moose", {
			Name = "MountForSchoolButton",
			BackgroundColor3 = Theme.ForestPine,
			TextColor3 = Theme.White,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(154, 34),
			CornerRadius = Theme.RadiusPill,
			TextSize = 12,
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

	for _, diff in SchoolCircuitLogic.Difficulties do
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
		title.Size = UDim2.new(1, -148, 0, 22)
		title.Font = Theme.FontHeading
		title.Text = string.format("%s  (%d markers)", diff.Name, diff.Length)
		title.TextColor3 = Theme.Ink
		title.TextSize = 15
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextTruncate = Enum.TextTruncate.AtEnd
		title.Parent = card

		local desc = Instance.new("TextLabel")
		desc.BackgroundTransparency = 1
		desc.Position = UDim2.fromOffset(0, 23)
		desc.Size = UDim2.new(1, -148, 0, 18)
		desc.Font = Theme.FontBody
		desc.Text = diff.Description
		desc.TextColor3 = Theme.MutedInk
		desc.TextSize = 11
		desc.TextXAlignment = Enum.TextXAlignment.Left
		desc.TextTruncate = Enum.TextTruncate.AtEnd
		desc.Parent = card

		local rewards = Instance.new("TextLabel")
		rewards.BackgroundTransparency = 1
		rewards.Position = UDim2.fromOffset(0, 44)
		rewards.Size = UDim2.new(1, -148, 0, 18)
		rewards.Font = Theme.FontBold
		rewards.Text = string.format(
			"+%d Pinecones  •  Perfect +%d  •  +%d Bond",
			diff.BaseCoins,
			diff.PerfectBonusCoins,
			diff.BondReward
		)
		rewards.TextColor3 = Theme.HoneyWood
		rewards.TextSize = 11
		rewards.TextXAlignment = Enum.TextXAlignment.Left
		rewards.TextTruncate = Enum.TextTruncate.AtEnd
		rewards.Parent = card

		local startBtn = Theme.CreateButton(card, "Start Trail", {
			Name = "StartCircuit_" .. diff.Id,
			BackgroundColor3 = accent,
			TextColor3 = Theme.White,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(132, 40),
			CornerRadius = Theme.RadiusPill,
			TextSize = 13,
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
		"Trail School — Memory Circuit",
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
		Position = UDim2.new(0.5, 0, 0, 62),
		Size = UDim2.new(0.92, 0, 0, 96),
	})
	bCard.Visible = false
	Theme.AddPadding(bCard, 8, 8, 14, 14)

	local bConstraint = Instance.new("UISizeConstraint")
	bConstraint.MaxSize = Vector2.new(520, 104)
	bConstraint.MinSize = Vector2.new(280, 90)
	bConstraint.Parent = bCard
	bannerFrame = bCard

	local topRow = Instance.new("Frame")
	topRow.BackgroundTransparency = 1
	topRow.Size = UDim2.new(1, 0, 0, 24)
	topRow.Parent = bCard

	local tLbl = Instance.new("TextLabel")
	tLbl.BackgroundTransparency = 1
	tLbl.Size = UDim2.new(1, -110, 1, 0)
	tLbl.Font = Theme.FontHeading
	tLbl.Text = ""
	tLbl.TextColor3 = Theme.Ink
	tLbl.TextSize = 15
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.TextTruncate = Enum.TextTruncate.AtEnd
	tLbl.Parent = topRow
	bannerTitle = tLbl

	local hLbl = Instance.new("TextLabel")
	hLbl.BackgroundTransparency = 1
	hLbl.AnchorPoint = Vector2.new(1, 0)
	hLbl.Position = UDim2.fromScale(1, 0)
	hLbl.Size = UDim2.fromOffset(106, 24)
	hLbl.Font = Theme.FontHeading
	hLbl.Text = ""
	hLbl.TextColor3 = Theme.BerryCoral
	hLbl.TextSize = 14
	hLbl.TextXAlignment = Enum.TextXAlignment.Right
	hLbl.Parent = topRow
	bannerHearts = hLbl

	local bottomRow = Instance.new("Frame")
	bottomRow.BackgroundTransparency = 1
	bottomRow.Position = UDim2.fromOffset(0, 32)
	bottomRow.Size = UDim2.new(1, 0, 0, 44)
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
	btns.Size = UDim2.fromOffset(160, 32)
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
