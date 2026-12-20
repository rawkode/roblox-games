--!strict

-- Draws a small front-facing moose from plain UI shapes, so breeds, coats, markings and
-- antlers can be picked by looking at them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Icons = require(Shared:WaitForChild("Icons"))
local MooseCatalog = require(Shared:WaitForChild("MooseCatalog"))

local Theme = require(script.Parent.Theme)

export type Look = {
	BreedId: string,
	CoatId: string,
	MarkingId: string,
	AntlerId: string,
}

local MoosePortrait = {}

local INK = Color3.fromRGB(40, 28, 22)

-- Positions and sizes are fractions of the portrait, measured from the shape's centre
local function shape(
	parent: Instance,
	name: string,
	x: number,
	y: number,
	width: number,
	height: number,
	color: Color3,
	zIndex: number,
	rotation: number?
): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(x, y)
	frame.Size = UDim2.fromScale(width, height)
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.ZIndex = zIndex
	frame.Rotation = rotation or 0
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame
	return frame
end

local function drawAntlers(parent: Instance, style: string, color: Color3, highlight: Color3)
	for _, side in { -1, 1 } do
		local function part(name: string, x: number, y: number, w: number, h: number, angle: number)
			shape(parent, name, 0.5 + side * x, y, w, h, color, 4, side * angle)
		end
		if style == "buds" then
			part("AntlerBud", 0.1, 0.25, 0.07, 0.12, 12)
		elseif style == "forked" then
			part("AntlerBeam", 0.17, 0.23, 0.06, 0.26, 50)
			part("AntlerTine", 0.17, 0.15, 0.05, 0.16, 5)
			part("AntlerTine", 0.27, 0.12, 0.05, 0.17, 15)
		else
			part("AntlerBeam", 0.15, 0.26, 0.07, 0.2, 60)
			part("AntlerPalm", 0.3, 0.18, 0.28, 0.16, -18)
			for i = 0, 3 do
				part("AntlerTine", 0.2 + i * 0.075, 0.12 - i * 0.012, 0.045, 0.15, 4 + i * 9)
			end
			shape(
				parent,
				"AntlerShine",
				0.5 + side * 0.3,
				0.19,
				0.17,
				0.06,
				highlight,
				5,
				side * -18
			)
		end
	end
end

local function drawMarking(parent: Instance, markingId: string, color: Color3)
	if markingId == "face_blaze" then
		shape(parent, "Marking", 0.5, 0.5, 0.08, 0.3, color, 7)
	elseif markingId == "pale_stockings" then
		for _, x in { 0.36, 0.64 } do
			shape(parent, "Marking", x, 0.87, 0.12, 0.15, color, 3)
		end
	elseif markingId == "woodland_patches" then
		shape(parent, "Marking", 0.41, 0.42, 0.14, 0.15, color, 7)
		shape(parent, "Marking", 0.27, 0.68, 0.15, 0.17, color, 3)
		shape(parent, "Marking", 0.73, 0.76, 0.14, 0.15, color, 3)
	elseif markingId ~= "solid" then
		-- Spots, dapples and shimmer
		for _, spot in
			{
				{ 0.43, 0.4 },
				{ 0.56, 0.37 },
				{ 0.5, 0.48 },
				{ 0.27, 0.66 },
				{ 0.73, 0.64 },
				{ 0.26, 0.78 },
				{ 0.74, 0.77 },
			}
		do
			shape(parent, "Marking", spot[1], spot[2], 0.055, 0.055, color, 7)
		end
	end
end

local function drawSticker(parent: Instance, name: string, icon: string, x: number, y: number)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(x, y)
	label.Size = UDim2.fromScale(0.28, 0.28)
	label.BackgroundTransparency = 1
	label.Font = Theme.FontHeading
	label.Text = icon
	label.TextScaled = true
	label.ZIndex = 9
	label.Parent = parent
end

function MoosePortrait.Create(parent: Instance, look: Look, sizePx: number): Frame
	local breed = MooseCatalog.BreedsById[look.BreedId] or MooseCatalog.Breeds[1]
	local coat = MooseCatalog.CoatsById[look.CoatId] or MooseCatalog.Coats[1]
	local marking = MooseCatalog.MarkingsById[look.MarkingId] or MooseCatalog.Markings[1]
	local antler = MooseCatalog.AntlerFinishesById[look.AntlerId] or MooseCatalog.AntlerFinishes[1]
	local isMagical = breed.Category == "Magical"

	local coatColor = Theme.RgbToColor3(coat.Color)
	local shade = Theme.RgbToColor3(coat.SecondaryColor)
	local muzzle = coatColor:Lerp(Theme.Cream, 0.35)

	local card = Instance.new("Frame")
	card.Name = "MoosePortrait"
	card.BackgroundColor3 = if isMagical
		then Color3.fromRGB(206, 196, 246)
		else Color3.fromRGB(190, 224, 204)
	card.BorderSizePixel = 0
	card.Size = UDim2.fromOffset(sizePx, sizePx)
	card.ClipsDescendants = true
	card.Parent = parent
	Theme.AddCorner(card, math.max(8, math.floor(sizePx * 0.2)))
	Theme.AddStroke(card, if isMagical then Theme.AuroraViolet else Theme.HoneyWood, 2, 0.25)

	if breed.HasWings then
		for _, side in { -1, 1 } do
			for i = 0, 2 do
				shape(
					card,
					"Wing",
					0.5 + side * (0.31 + i * 0.015),
					0.54 + i * 0.075,
					0.32 - i * 0.05,
					0.11,
					Theme.White,
					1,
					side * (-32 + i * 14)
				)
			end
		end
	end

	-- Legs, hooves and body
	for _, x in { 0.36, 0.64 } do
		shape(card, "Leg", x, 0.83, 0.12, 0.28, shade, 2)
		shape(card, "Hoof", x, 0.95, 0.13, 0.07, INK, 4)
	end
	shape(card, "Body", 0.5, 0.7, 0.56, 0.3, coatColor, 2)

	drawAntlers(
		card,
		breed.AntlerStyle,
		Theme.RgbToColor3(antler.Color),
		Theme.RgbToColor3(antler.HighlightColor)
	)

	-- Head
	for _, side in { -1, 1 } do
		shape(card, "Ear", 0.5 + side * 0.18, 0.38, 0.18, 0.08, shade, 5, side * 14)
	end
	shape(card, "Head", 0.5, 0.52, 0.28, 0.42, coatColor, 6)
	drawMarking(card, marking.Id, Theme.RgbToColor3(marking.AccentColor))
	shape(card, "Muzzle", 0.5, 0.69, 0.32, 0.2, muzzle, 8)
	for _, side in { -1, 1 } do
		shape(card, "Nostril", 0.5 + side * 0.08, 0.68, 0.045, 0.05, INK, 9)
		shape(card, "Eye", 0.5 + side * 0.09, 0.46, 0.055, 0.07, INK, 9)
		shape(card, "EyeShine", 0.5 + side * 0.09 + 0.01, 0.445, 0.02, 0.025, Theme.White, 10)
	end

	if breed.HasRoyalCrown then
		drawSticker(card, "Crown", Icons.Crown, 0.5, 0.25)
	end
	if breed.SparkleAura then
		drawSticker(card, "Sparkle", Icons.Magic, 0.86, 0.46)
	end
	return card
end

export type TackPart = "Saddle" | "Blanket" | "Halter"

-- Side view of a moose wearing one piece of tack, showing where that piece goes
function MoosePortrait.CreateTackGuide(
	parent: Instance,
	part: TackPart,
	tackColor: Color3,
	sizePx: number
): Frame
	local fur = Color3.fromRGB(196, 176, 156)
	local furShade = Color3.fromRGB(168, 146, 126)

	local card = Instance.new("Frame")
	card.Name = part .. "Guide"
	card.BackgroundColor3 = Theme.CreamDark
	card.BorderSizePixel = 0
	card.Size = UDim2.fromOffset(sizePx, sizePx)
	card.ClipsDescendants = true
	card.Parent = parent
	Theme.AddCorner(card, math.max(8, math.floor(sizePx * 0.2)))
	Theme.AddStroke(card, Theme.HoneyWood, 1.5, 0.45)

	for _, x in { 0.22, 0.33, 0.55, 0.64 } do
		shape(card, "Leg", x, 0.79, 0.07, 0.32, furShade, 1)
	end
	shape(card, "Body", 0.42, 0.55, 0.6, 0.3, fur, 2)
	shape(card, "Neck", 0.7, 0.46, 0.16, 0.34, fur, 2, 35)
	shape(card, "Head", 0.83, 0.37, 0.28, 0.15, fur, 3, 22)
	shape(card, "Antler", 0.7, 0.19, 0.24, 0.1, furShade, 2, -24)
	shape(card, "Eye", 0.79, 0.33, 0.04, 0.04, INK, 5)

	if part == "Blanket" then
		shape(card, "Tack", 0.4, 0.52, 0.34, 0.28, tackColor, 4)
	elseif part == "Saddle" then
		shape(card, "Tack", 0.4, 0.42, 0.28, 0.1, tackColor, 4)
		shape(card, "Tack", 0.28, 0.36, 0.08, 0.14, tackColor, 4, -18)
		shape(card, "Tack", 0.52, 0.36, 0.06, 0.12, tackColor, 4, 14)
		shape(card, "Tack", 0.42, 0.54, 0.05, 0.22, tackColor, 4)
	else
		shape(card, "Tack", 0.87, 0.39, 0.045, 0.19, tackColor, 4, 22)
		shape(card, "Tack", 0.74, 0.34, 0.045, 0.2, tackColor, 4, 22)
		shape(card, "Tack", 0.81, 0.42, 0.14, 0.035, tackColor, 4, 22)
	end
	return card
end

return MoosePortrait
