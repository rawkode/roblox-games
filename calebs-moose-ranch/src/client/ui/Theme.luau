--!strict

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local SoundConfig = require(script.Parent.Parent.SoundConfig)

export type UIDeps = {
	State: any,
	Riding: any,
	Remotes: any,
	SchoolCircuit: any?,
	OpenPanel: (panelName: string?, context: any?) -> (),
}

export type ProgressBarHandle = {
	Container: Frame,
	Fill: Frame,
	Label: TextLabel?,
	SetProgress: (ratio: number, text: string?, newColor: Color3?) -> (),
}

export type ModalShell = {
	Overlay: TextButton,
	Panel: Frame,
	Header: Frame,
	TitleLabel: TextLabel,
	CloseButton: TextButton,
	Body: Frame,
	SetTitle: (text: string) -> (),
	PlayOpenAnim: () -> (),
}

local Theme = {}

-- Cozy Northern Pine Woods palette: warm cabin parchment, cedar wood, evergreen pine, creek blue & aurora glow
Theme.Cream = Color3.fromRGB(255, 248, 238)
Theme.CreamLight = Color3.fromRGB(255, 252, 246)
Theme.CreamDark = Color3.fromRGB(240, 228, 210)
Theme.HoneyWood = Color3.fromRGB(132, 86, 56)
Theme.HoneyWoodDark = Color3.fromRGB(94, 59, 36)
Theme.ForestPine = Color3.fromRGB(63, 138, 91)
Theme.BerryCoral = Color3.fromRGB(223, 110, 90)
Theme.WarmGold = Color3.fromRGB(242, 191, 68)
Theme.CreekBlue = Color3.fromRGB(92, 179, 217)
Theme.AuroraTeal = Color3.fromRGB(94, 203, 176)
Theme.AuroraViolet = Color3.fromRGB(142, 122, 214)
Theme.Ink = Color3.fromRGB(62, 42, 30)
Theme.MutedInk = Color3.fromRGB(116, 90, 72)
Theme.White = Color3.fromRGB(255, 255, 255)
Theme.Danger = Color3.fromRGB(214, 88, 88)
Theme.DisabledBg = Color3.fromRGB(214, 202, 188)
Theme.DisabledText = Color3.fromRGB(145, 130, 116)
Theme.Overlay = Color3.fromRGB(36, 28, 20)

-- Typography
Theme.FontHeading = Enum.Font.FredokaOne
Theme.FontBody = Enum.Font.GothamMedium
Theme.FontBold = Enum.Font.GothamBold

-- Standard corner radii
Theme.RadiusSmall = 8
Theme.RadiusMedium = 12
Theme.RadiusLarge = 18
Theme.RadiusPill = 999

function Theme.RgbToColor3(rgb: { number }?): Color3
	if type(rgb) ~= "table" or #rgb < 3 then
		return Theme.CreamDark
	end
	return Color3.fromRGB(rgb[1] or 200, rgb[2] or 200, rgb[3] or 200)
end

function Theme.AddCorner(parent: GuiObject, radiusPx: number?): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx or Theme.RadiusMedium)
	corner.Parent = parent
	return corner
end

function Theme.AddStroke(
	parent: GuiObject,
	color: Color3?,
	thickness: number?,
	transparency: number?
): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color or Theme.HoneyWood
	stroke.Thickness = thickness or 2
	stroke.Transparency = transparency or 0
	stroke.Parent = parent
	return stroke
end

function Theme.AddPadding(
	parent: GuiObject,
	top: number,
	bottom: number?,
	left: number?,
	right: number?
): UIPadding
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, top)
	pad.PaddingBottom = UDim.new(0, bottom or top)
	pad.PaddingLeft = UDim.new(0, left or top)
	pad.PaddingRight = UDim.new(0, right or left or top)
	pad.Parent = parent
	return pad
end

function Theme.CreateScreenGui(name: string, displayOrder: number?): ScreenGui
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild(name)
	if existing and existing:IsA("ScreenGui") then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = displayOrder or 10
	gui.IgnoreGuiInset = false
	gui.Parent = playerGui
	return gui
end

function Theme.CreateCard(parent: Instance, props: { [string]: any }?): Frame
	local p = props or {}
	local frame = Instance.new("Frame")
	frame.Name = p.Name or "Card"
	frame.BackgroundColor3 = p.BackgroundColor3 or Theme.Cream
	frame.BackgroundTransparency = p.BackgroundTransparency or 0
	frame.BorderSizePixel = 0
	frame.Size = p.Size or UDim2.fromScale(1, 1)
	frame.Position = p.Position or UDim2.fromScale(0, 0)
	frame.AnchorPoint = p.AnchorPoint or Vector2.new(0, 0)
	frame.LayoutOrder = p.LayoutOrder or 0
	frame.ZIndex = p.ZIndex or 1
	frame.Parent = parent

	Theme.AddCorner(frame, p.CornerRadius or Theme.RadiusMedium)
	if p.StrokeThickness ~= 0 then
		Theme.AddStroke(
			frame,
			p.StrokeColor or Theme.HoneyWood,
			p.StrokeThickness or 2,
			p.StrokeTransparency or 0.35
		)
	end
	if p.Padding then
		Theme.AddPadding(frame, p.Padding)
	end
	return frame
end

function Theme.CreateButton(parent: Instance, text: string, props: { [string]: any }?): TextButton
	local p = props or {}
	local baseColor: Color3 = p.BackgroundColor3 or Theme.ForestPine
	local btn = Instance.new("TextButton")
	btn.Name = p.Name or "Button"
	btn.AutoButtonColor = false
	btn.BackgroundColor3 = baseColor
	btn.BackgroundTransparency = p.BackgroundTransparency or 0
	btn.BorderSizePixel = 0
	btn.Size = p.Size or UDim2.fromOffset(120, 36)
	btn.Position = p.Position or UDim2.fromScale(0, 0)
	btn.AnchorPoint = p.AnchorPoint or Vector2.new(0, 0)
	btn.LayoutOrder = p.LayoutOrder or 0
	btn.ZIndex = p.ZIndex or 2
	btn.Font = p.Font or Theme.FontHeading
	btn.Text = text
	btn.TextColor3 = p.TextColor3 or Theme.White
	btn.TextSize = p.TextSize or 15
	btn.TextWrapped = if p.TextWrapped ~= nil then p.TextWrapped else false
	btn.TextScaled = if p.TextScaled ~= nil then p.TextScaled else false
	btn.Parent = parent

	Theme.AddCorner(btn, p.CornerRadius or Theme.RadiusMedium)
	if p.StrokeThickness ~= 0 then
		Theme.AddStroke(
			btn,
			p.StrokeColor or Theme.HoneyWoodDark,
			p.StrokeThickness or 1.5,
			p.StrokeTransparency or 0.55
		)
	end

	-- Gentle tactile hover feedback
	btn.MouseEnter:Connect(function()
		if not btn.Active then
			return
		end
		local target = btn:GetAttribute("BaseColor")
		local color = if typeof(target) == "Color3" then target else baseColor
		local brightened = color:Lerp(Theme.White, 0.14)
		TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundColor3 = brightened }):Play()
	end)
	btn.MouseLeave:Connect(function()
		local target = btn:GetAttribute("BaseColor")
		local color = if typeof(target) == "Color3" then target else baseColor
		TweenService:Create(btn, TweenInfo.new(0.14), { BackgroundColor3 = color }):Play()
	end)

	btn:SetAttribute("BaseColor", baseColor)
	if p.Silent ~= true then
		btn.Activated:Connect(function()
			if btn.Active then
				SoundConfig.Play("ButtonClick")
			end
		end)
	end
	return btn
end

function Theme.SetButtonStyle(
	btn: TextButton,
	bgColor: Color3,
	textColor: Color3?,
	enabled: boolean?
)
	local isEnabled = if enabled ~= nil then enabled else true
	local finalBg = if isEnabled then bgColor else Theme.DisabledBg
	local finalText = if isEnabled then (textColor or Theme.White) else Theme.DisabledText
	btn:SetAttribute("BaseColor", finalBg)
	btn.BackgroundColor3 = finalBg
	btn.TextColor3 = finalText
	btn.Active = isEnabled
	btn.Selectable = isEnabled
end

function Theme.CreateBadge(
	parent: Instance,
	text: string,
	bgColor: Color3,
	textColor: Color3?,
	layoutOrder: number?
): Frame
	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.BackgroundColor3 = bgColor
	badge.BorderSizePixel = 0
	badge.AutomaticSize = Enum.AutomaticSize.X
	badge.Size = UDim2.fromOffset(0, 22)
	badge.LayoutOrder = layoutOrder or 0
	badge.Parent = parent

	Theme.AddCorner(badge, Theme.RadiusPill)
	Theme.AddPadding(badge, 2, 2, 8, 8)

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromScale(0, 1)
	label.Font = Theme.FontBold
	label.Text = text
	label.TextColor3 = textColor or Theme.Ink
	label.TextSize = 11
	label.Parent = badge

	return badge
end

function Theme.CreateProgressBar(
	parent: Instance,
	fillColor: Color3,
	height: number?,
	labelText: string?
): ProgressBarHandle
	local h = height or 14
	local container = Instance.new("Frame")
	container.Name = "ProgressBar"
	container.BackgroundColor3 = Theme.CreamDark
	container.BorderSizePixel = 0
	container.Size = UDim2.new(1, 0, 0, h)
	container.ClipsDescendants = true
	container.Parent = parent

	Theme.AddCorner(container, Theme.RadiusPill)
	Theme.AddStroke(container, Theme.HoneyWood, 1, 0.72)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = fillColor
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(0, 1)
	fill.Parent = container
	Theme.AddCorner(fill, Theme.RadiusPill)

	local label: TextLabel? = nil
	if labelText ~= nil then
		local textLbl = Instance.new("TextLabel")
		textLbl.Name = "Label"
		textLbl.BackgroundTransparency = 1
		textLbl.Size = UDim2.fromScale(1, 1)
		textLbl.Font = Theme.FontBold
		textLbl.Text = labelText
		textLbl.TextColor3 = Theme.Ink
		textLbl.TextSize = math.max(9, math.min(12, h - 3))
		textLbl.ZIndex = 2
		textLbl.Parent = container
		label = textLbl
	end

	local function setProgress(ratio: number, text: string?, newColor: Color3?)
		local clamped = math.clamp(if ratio == ratio then ratio else 0, 0, 1)
		TweenService
			:Create(fill, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = UDim2.fromScale(clamped, 1),
			})
			:Play()
		if newColor then
			fill.BackgroundColor3 = newColor
		end
		if label and text ~= nil then
			label.Text = text
		end
	end

	return {
		Container = container,
		Fill = fill,
		Label = label,
		SetProgress = setProgress,
	}
end

function Theme.CreateCloseButton(parent: Instance, onClose: () -> ()): TextButton
	local btn = Theme.CreateButton(parent, "X", {
		Name = "CloseButton",
		BackgroundColor3 = Theme.BerryCoral,
		TextColor3 = Theme.White,
		Size = UDim2.fromOffset(32, 32),
		CornerRadius = Theme.RadiusPill,
		TextSize = 15,
		StrokeColor = Theme.HoneyWoodDark,
		StrokeThickness = 1.5,
		StrokeTransparency = 0.5,
	})
	btn.MouseButton1Click:Connect(onClose)
	return btn
end

function Theme.MakeModalShell(
	parent: ScreenGui,
	title: string,
	accentColor: Color3,
	onClose: (() -> ())?,
	options: { [string]: any }?
): ModalShell
	local opts = options or {}
	local overlay = Instance.new("TextButton")
	overlay.Name = opts.Name or "ModalOverlay"
	overlay.AutoButtonColor = false
	overlay.Text = ""
	overlay.BackgroundColor3 = Theme.Overlay
	overlay.BackgroundTransparency = 0.45
	overlay.BorderSizePixel = 0
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.Visible = false
	overlay.ZIndex = 1
	overlay.Parent = parent

	if onClose and opts.CloseOnBackdrop ~= false then
		overlay.MouseButton1Click:Connect(function()
			onClose()
		end)
	end

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.BackgroundColor3 = Theme.Cream
	panel.BorderSizePixel = 0
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = opts.Size or UDim2.fromScale(0.88, 0.84)
	panel.ZIndex = 2
	panel.Active = true
	panel.ClipsDescendants = true
	panel.Parent = overlay

	Theme.AddCorner(panel, Theme.RadiusLarge)
	Theme.AddStroke(panel, Theme.HoneyWood, 3, 0.15)

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MaxSize = opts.MaxSize or Vector2.new(860, 580)
	sizeConstraint.MinSize = opts.MinSize or Vector2.new(300, 280)
	sizeConstraint.Parent = panel

	-- Header bar
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.BackgroundColor3 = accentColor
	header.BorderSizePixel = 0
	header.Size = UDim2.new(1, 0, 0, opts.HeaderHeight or 52)
	header.ZIndex = 3
	header.Parent = panel

	local headerLine = Instance.new("Frame")
	headerLine.Name = "HeaderLine"
	headerLine.BackgroundColor3 = Theme.HoneyWoodDark
	headerLine.BackgroundTransparency = 0.45
	headerLine.BorderSizePixel = 0
	headerLine.AnchorPoint = Vector2.new(0, 1)
	headerLine.Position = UDim2.fromScale(0, 1)
	headerLine.Size = UDim2.new(1, 0, 0, 3)
	headerLine.ZIndex = 4
	headerLine.Parent = header

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.BackgroundTransparency = 1
	titleLabel.AnchorPoint = Vector2.new(0, 0.5)
	titleLabel.Position = UDim2.new(0, 18, 0.5, -1)
	titleLabel.Size = UDim2.new(1, -68, 1, -6)
	titleLabel.Font = Theme.FontHeading
	titleLabel.Text = title
	titleLabel.TextColor3 = opts.TitleColor or Theme.White
	titleLabel.TextSize = 22
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
	titleLabel.ZIndex = 4
	titleLabel.Parent = header

	local closeBtn: TextButton
	if onClose then
		closeBtn = Theme.CreateCloseButton(header, onClose)
		closeBtn.AnchorPoint = Vector2.new(1, 0.5)
		closeBtn.Position = UDim2.new(1, -12, 0.5, -1)
		closeBtn.ZIndex = 5
	else
		closeBtn = Instance.new("TextButton")
		closeBtn.Visible = false
		closeBtn.Parent = header
	end

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(0, opts.HeaderHeight or 52)
	body.Size = UDim2.new(1, 0, 1, -(opts.HeaderHeight or 52))
	body.ZIndex = 3
	body.Parent = panel
	Theme.AddPadding(body, 12, 12, 14, 14)

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = panel

	local function playOpenAnim()
		scale.Scale = 0.93
		overlay.BackgroundTransparency = 0.85
		TweenService:Create(overlay, TweenInfo.new(0.18), { BackgroundTransparency = 0.45 }):Play()
		TweenService
			:Create(scale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Scale = 1,
			})
			:Play()
	end

	local function setTitle(text: string)
		titleLabel.Text = text
	end

	return {
		Overlay = overlay,
		Panel = panel,
		Header = header,
		TitleLabel = titleLabel,
		CloseButton = closeBtn,
		Body = body,
		SetTitle = setTitle,
		PlayOpenAnim = playOpenAnim,
	}
end

function Theme.CreateSwatchPreview(
	parent: Instance,
	coatRgb: { number },
	antlerRgb: { number },
	markingRgb: { number }?,
	sizePx: number?,
	isMagical: boolean?
): Frame
	local sz = sizePx or 48
	local container = Instance.new("Frame")
	container.Name = "SwatchPreview"
	container.BackgroundColor3 = Theme.RgbToColor3(coatRgb)
	container.BorderSizePixel = 0
	container.Size = UDim2.fromOffset(sz, sz)
	container.ClipsDescendants = true
	container.Parent = parent

	Theme.AddCorner(container, math.max(8, math.floor(sz * 0.24)))
	Theme.AddStroke(
		container,
		if isMagical then Theme.AuroraTeal else Theme.HoneyWood,
		if isMagical then 2.5 else 1.8,
		0.25
	)

	-- Antler finish accent ribbon across right side
	local antlerBand = Instance.new("Frame")
	antlerBand.Name = "AntlerBand"
	antlerBand.BackgroundColor3 = Theme.RgbToColor3(antlerRgb)
	antlerBand.BorderSizePixel = 0
	antlerBand.AnchorPoint = Vector2.new(1, 0)
	antlerBand.Position = UDim2.fromScale(1, 0)
	antlerBand.Size = UDim2.fromScale(0.46, 1)
	antlerBand.Parent = container

	-- Soft marking dot/blaze if present
	if markingRgb then
		local dot = Instance.new("Frame")
		dot.Name = "MarkingDot"
		dot.BackgroundColor3 = Theme.RgbToColor3(markingRgb)
		dot.BorderSizePixel = 0
		dot.AnchorPoint = Vector2.new(0, 1)
		dot.Position = UDim2.new(0, math.floor(sz * 0.14), 1, -math.floor(sz * 0.14))
		local d = math.max(8, math.floor(sz * 0.28))
		dot.Size = UDim2.fromOffset(d, d)
		dot.Parent = container
		Theme.AddCorner(dot, Theme.RadiusPill)
		Theme.AddStroke(dot, Theme.Ink, 1, 0.78)
	end

	-- Tiny subtle gloss dot
	local shine = Instance.new("Frame")
	shine.Name = "Shine"
	shine.BackgroundColor3 = Theme.White
	shine.BackgroundTransparency = 0.55
	shine.BorderSizePixel = 0
	shine.Position = UDim2.fromOffset(math.floor(sz * 0.14), math.floor(sz * 0.12))
	local s = math.max(6, math.floor(sz * 0.2))
	shine.Size = UDim2.fromOffset(s, math.max(4, math.floor(s * 0.6)))
	shine.Parent = container
	Theme.AddCorner(shine, Theme.RadiusPill)

	return container
end

function Theme.ClearChildren(container: Instance)
	for _, child in container:GetChildren() do
		if
			not child:IsA("UIListLayout")
			and not child:IsA("UIGridLayout")
			and not child:IsA("UIPadding")
			and not child:IsA("UICorner")
			and not child:IsA("UIStroke")
			and not child:IsA("UISizeConstraint")
		then
			child:Destroy()
		end
	end
end

function Theme.GetMoodColor(mood: string): Color3
	if mood == "Thriving" then
		return Theme.ForestPine
	elseif mood == "Happy" then
		return Theme.CreekBlue
	elseif mood == "Content" then
		return Theme.WarmGold
	else
		return Theme.BerryCoral
	end
end

function Theme.GetStatColor(value: number): Color3
	if value >= 70 then
		return Theme.ForestPine
	elseif value >= 40 then
		return Theme.WarmGold
	else
		return Theme.BerryCoral
	end
end

function Theme.FormatCoins(amount: number): string
	local n = math.floor(amount or 0)
	local formatted = tostring(n)
	while true do
		local nextStr, count = string.gsub(formatted, "^(-?%d+)(%d%d%d)", "%1,%2")
		formatted = nextStr
		if count == 0 then
			break
		end
	end
	return formatted
end

function Theme.FormatDuration(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	local mins = math.floor(s / 60)
	local rem = s % 60
	if mins > 0 then
		return string.format("%d:%02d", mins, rem)
	end
	return string.format("%ds", rem)
end

return Theme
