--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local CareService = require(script.CareService)
local DataService = require(script.DataService)
local EconomyService = require(script.EconomyService)
local HorseService = require(script.HorseService)
local PlotService = require(script.PlotService)
local RidingService = require(script.RidingService)
local WorldBuilder = require(script.WorldBuilder)

-- 1. Create Remotes, World, and Plots
local remotes = Remotes.InitServer()
WorldBuilder.BuildWorld()
PlotService.Init()

-- 2. Initialize Services (callbacks break circular dependencies cleanly)
DataService.Init(remotes, function(player: Player): number?
	local plot = PlotService.GetPlayerPlot(player)
	return if plot then plot.PlotIndex else nil
end, function(player: Player): string?
	return RidingService.GetMountedHorseId(player)
end)

HorseService.Init(remotes, DataService, PlotService, RidingService)
RidingService.Init(remotes, DataService, HorseService, PlotService)
CareService.Init(remotes, DataService, HorseService, PlotService)
EconomyService.Init(remotes, DataService, HorseService, PlotService, RidingService)

-- 3. Player lifecycle wiring
local function onPlayerAdded(player: Player)
	local data = DataService.LoadPlayer(player)
	if player.Parent ~= Players then
		DataService.RemovePlayer(player)
		return
	end

	PlotService.AssignPlot(player, data.UnlockedStalls)
	HorseService.SpawnPlayerHorses(player)
	DataService.SyncClient(player)

	if not data.HasClaimedStarter then
		DataService.Notify(
			player,
			"Welcome to Seraphina's Stable! Choose your starter horse to begin.",
			"info"
		)
	end
end

local function onPlayerRemoving(player: Player)
	RidingService.ForceDismount(player)
	HorseService.DespawnPlayerHorses(player)
	DataService.RemovePlayer(player)
	PlotService.ReleasePlot(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

for _, existingPlayer in Players:GetPlayers() do
	task.spawn(onPlayerAdded, existingPlayer)
end
