--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

export type PlotHandle = {
	PlotIndex: number,
	Model: Model,
}

local PlotService = {}

local plotsByIndex: { [number]: Model } = {}
local ownerToPlotIndex: { [number]: number } = {}
local initialized = false

local function getPlotSignLabel(plotModel: Model): TextLabel?
	local sign = plotModel:FindFirstChild("PlotSign")
	if not sign then
		return nil
	end
	local gui = sign:FindFirstChild("SurfaceGui")
	if not gui then
		return nil
	end
	local label = gui:FindFirstChild("Label")
	if label and label:IsA("TextLabel") then
		return label
	end
	return nil
end

local function setPlotSignText(plotModel: Model, text: string)
	local label = getPlotSignLabel(plotModel)
	if label then
		label.Text = text
	end
end

local function getStallModel(plotModel: Model, stallIndex: number): Model?
	local stallsFolder = plotModel:FindFirstChild("Stalls")
	if not stallsFolder then
		return nil
	end
	local stall = stallsFolder:FindFirstChild("Stall_" .. tostring(stallIndex))
	if stall and stall:IsA("Model") then
		return stall
	end
	return nil
end

local function getStallNameplateLabel(plotModel: Model, stallIndex: number): TextLabel?
	local stall = getStallModel(plotModel, stallIndex)
	if not stall then
		return nil
	end
	local nameplate = stall:FindFirstChild("Nameplate")
	if not nameplate then
		return nil
	end
	local gui = nameplate:FindFirstChild("SurfaceGui")
	if not gui then
		return nil
	end
	local label = gui:FindFirstChild("Label")
	if label and label:IsA("TextLabel") then
		return label
	end
	return nil
end

local function setStallLockedVisual(plotModel: Model, stallIndex: number, isLocked: boolean)
	local stall = getStallModel(plotModel, stallIndex)
	if not stall then
		return
	end
	local gate = stall:FindFirstChild("LockedGate")
	if gate and gate:IsA("BasePart") then
		gate.Transparency = if isLocked then 0 else 1
		gate.CanCollide = isLocked
		local lockGui = gate:FindFirstChild("LockGui")
		if lockGui and lockGui:IsA("SurfaceGui") then
			lockGui.Enabled = isLocked
		end
	end
end

local function resetPlotModel(plotModel: Model)
	plotModel:SetAttribute("OwnerUserId", 0)
	setPlotSignText(plotModel, "Available Stable")

	for stallIndex = 1, Config.MAX_STALLS do
		local isLocked = stallIndex > Config.STARTING_STALLS
		setStallLockedVisual(plotModel, stallIndex, isLocked)
		PlotService.SetStallMucky(plotModel, stallIndex, false)
		PlotService.UpdateStallNameplate(
			plotModel,
			stallIndex,
			if isLocked
				then "Stall " .. tostring(stallIndex) .. " (Locked)"
				else "Stall " .. tostring(stallIndex) .. " (Empty)"
		)
	end
end

local function ensureInitialized()
	if not initialized then
		PlotService.Init()
	end
end

function PlotService.Init()
	table.clear(plotsByIndex)
	table.clear(ownerToPlotIndex)

	local plotsFolder = Workspace:FindFirstChild("StablePlots")
	if not plotsFolder then
		warn("[PlotService] Workspace.StablePlots folder not found")
		initialized = true
		return
	end

	for i = 1, Config.PLOT_COUNT do
		local model = plotsFolder:FindFirstChild("Plot_" .. tostring(i))
		if model and model:IsA("Model") then
			plotsByIndex[i] = model
			resetPlotModel(model)
		end
	end

	initialized = true
end

function PlotService.AssignPlot(player: Player, unlockedStalls: number?): PlotHandle?
	ensureInitialized()

	local existingIndex = ownerToPlotIndex[player.UserId]
	if existingIndex then
		local existingModel = plotsByIndex[existingIndex]
		if existingModel then
			PlotService.UpdateUnlockedStalls(player, unlockedStalls or Config.STARTING_STALLS)
			return {
				PlotIndex = existingIndex,
				Model = existingModel,
			}
		end
	end

	for i = 1, Config.PLOT_COUNT do
		local model = plotsByIndex[i]
		if model then
			local ownerId = model:GetAttribute("OwnerUserId")
			if not ownerId or ownerId == 0 then
				ownerToPlotIndex[player.UserId] = i
				model:SetAttribute("OwnerUserId", player.UserId)

				local labelName = if player.DisplayName ~= ""
					then player.DisplayName
					else player.Name
				setPlotSignText(model, labelName .. "'s Stable")

				PlotService.UpdateUnlockedStalls(player, unlockedStalls or Config.STARTING_STALLS)
				return {
					PlotIndex = i,
					Model = model,
				}
			end
		end
	end

	return nil
end

function PlotService.ReleasePlot(player: Player)
	ensureInitialized()

	local plotIndex = ownerToPlotIndex[player.UserId]
	if not plotIndex then
		return
	end

	ownerToPlotIndex[player.UserId] = nil
	local model = plotsByIndex[plotIndex]
	if model then
		resetPlotModel(model)
	end
end

function PlotService.GetPlayerPlot(player: Player): PlotHandle?
	ensureInitialized()

	local plotIndex = ownerToPlotIndex[player.UserId]
	if not plotIndex then
		return nil
	end

	local model = plotsByIndex[plotIndex]
	if not model then
		return nil
	end

	return {
		PlotIndex = plotIndex,
		Model = model,
	}
end

function PlotService.UpdateUnlockedStalls(player: Player, unlockedStalls: number)
	ensureInitialized()

	local handle = PlotService.GetPlayerPlot(player)
	if not handle then
		return
	end

	local clamped = math.clamp(math.floor(unlockedStalls), 1, Config.MAX_STALLS)
	for stallIndex = 1, Config.MAX_STALLS do
		local isLocked = stallIndex > clamped
		setStallLockedVisual(handle.Model, stallIndex, isLocked)

		local label = getStallNameplateLabel(handle.Model, stallIndex)
		if label then
			local lockedText = "Stall " .. tostring(stallIndex) .. " (Locked)"
			local emptyText = "Stall " .. tostring(stallIndex) .. " (Empty)"
			if isLocked then
				label.Text = lockedText
			elseif label.Text == "" or label.Text == lockedText then
				label.Text = emptyText
			end
		end
	end
end

function PlotService.UpdateStallNameplate(plotModel: Model, stallIndex: number, text: string)
	local label = getStallNameplateLabel(plotModel, stallIndex)
	if label then
		label.Text = text
	end
end

function PlotService.SetStallMucky(plotModel: Model, stallIndex: number, isMucky: boolean)
	local stall = getStallModel(plotModel, stallIndex)
	if not stall then
		return
	end

	local enabled = isMucky
	if enabled then
		local gate = stall:FindFirstChild("LockedGate")
		if gate and gate:IsA("BasePart") and gate.CanCollide then
			enabled = false
		end
	end

	local muckPile = stall:FindFirstChild("MuckPile")
	if muckPile then
		for _, desc in muckPile:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.Transparency = if enabled then 0 else 1
			elseif
				desc:IsA("ParticleEmitter")
				or desc:IsA("BillboardGui")
				or desc:IsA("ProximityPrompt")
			then
				(desc :: any).Enabled = enabled
			end
		end
	end

	stall:SetAttribute("IsMucky", enabled)
end

function PlotService.GetStallMuckPosition(plotModel: Model, stallIndex: number): Vector3?
	local stall = getStallModel(plotModel, stallIndex)
	if not stall then
		return nil
	end
	local muckPile = stall:FindFirstChild("MuckPile")
	if muckPile then
		local core = muckPile:FindFirstChild("MuckCore")
		if core and core:IsA("BasePart") then
			return core.CFrame.Position
		end
	end
	local spawnPoint = stall:FindFirstChild("SpawnPoint")
	if spawnPoint and spawnPoint:IsA("BasePart") then
		return spawnPoint.CFrame.Position
	end
	return nil
end

function PlotService.GetStallSpawnCFrame(plotModel: Model, stallIndex: number): CFrame
	local stall = getStallModel(plotModel, stallIndex)
	if stall then
		local spawnPoint = stall:FindFirstChild("SpawnPoint")
		if spawnPoint and spawnPoint:IsA("BasePart") then
			return spawnPoint.CFrame
		end
	end
	return plotModel:GetPivot()
end

function PlotService.GetPaddockWaypoints(plotModel: Model): { Vector3 }
	local waypoints: { Vector3 } = {}
	local paddockPoints = plotModel:FindFirstChild("PaddockPoints")
	if not paddockPoints then
		return waypoints
	end

	for i = 1, 4 do
		local marker = paddockPoints:FindFirstChild("PaddockPoint_" .. tostring(i))
		if marker and marker:IsA("BasePart") then
			table.insert(waypoints, marker.Position)
		end
	end

	return waypoints
end

function PlotService.GetPlotHomeCFrame(plotModel: Model): CFrame
	local plotSpawn = plotModel:FindFirstChild("PlotSpawn")
	if plotSpawn and plotSpawn:IsA("BasePart") then
		return plotSpawn.CFrame + Vector3.new(0, 2.5, 0)
	end
	return plotModel:GetPivot() + Vector3.new(0, 3, 0)
end

return PlotService
