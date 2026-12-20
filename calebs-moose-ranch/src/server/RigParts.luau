--!strict

-- Instance helpers shared by the sculpted and primitive animal builders.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SculptKit = require(Shared:WaitForChild("SculptKit"))

local RigParts = {}

function RigParts.LerpColor(a: Color3, b: Color3, t: number): Color3
	return a:Lerp(b, math.clamp(t, 0, 1))
end

function RigParts.Part(
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	parent: Instance
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Shape = shape or Enum.PartType.Block
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CastShadow = true
	part.Anchored = false
	part.CanCollide = false
	part.Massless = true
	part.Parent = parent
	return part
end

function RigParts.Wedge(
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material?,
	parent: Instance
): WedgePart
	local part = Instance.new("WedgePart")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CastShadow = true
	part.Anchored = false
	part.CanCollide = false
	part.Massless = true
	part.Parent = parent
	return part
end

function RigParts.Anchor(name: string, size: Vector3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Transparency = 1
	part.CastShadow = false
	part.Anchored = false
	part.CanCollide = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

function RigParts.Cylinder(
	name: string,
	lengthY: number,
	diameter: number,
	color: Color3,
	material: Enum.Material?,
	parent: Instance
): Part
	-- Roblox PartType.Cylinder runs along local X; callers rotate CFrame.Angles(0, 0, pi/2)
	return RigParts.Part(
		name,
		Vector3.new(lengthY, diameter, diameter),
		color,
		material,
		Enum.PartType.Cylinder,
		parent
	)
end

-- Offsets are relative to each part's design origin, which for sculpted parts is the joint or
-- body centre they were modelled around rather than the centre of the mesh.
function RigParts.Weld(part0: BasePart, part1: BasePart, offset: CFrame): Weld
	local c0 = SculptKit.OriginOf(part0) * offset
	local c1 = SculptKit.OriginOf(part1)
	part1.CFrame = part0.CFrame * c0 * c1:Inverse()
	local weld = Instance.new("Weld")
	weld.Name = part1.Name .. "_Weld"
	weld.Part0 = part0
	weld.Part1 = part1
	weld.C0 = c0
	weld.C1 = c1
	weld.Parent = part1
	return weld
end

function RigParts.Motor(
	name: string,
	part0: BasePart,
	part1: BasePart,
	offset0: CFrame,
	offset1: CFrame
): Motor6D
	local c0 = SculptKit.OriginOf(part0) * offset0
	local c1 = SculptKit.OriginOf(part1) * offset1
	part1.CFrame = part0.CFrame * c0 * c1:Inverse()
	local motor = Instance.new("Motor6D")
	motor.Name = name
	motor.Part0 = part0
	motor.Part1 = part1
	motor.C0 = c0
	motor.C1 = c1
	motor.Parent = part0
	return motor
end

-- CFrame of a part's design origin in world space
function RigParts.OriginCFrame(part: BasePart): CFrame
	return part.CFrame * SculptKit.OriginOf(part)
end

return RigParts
