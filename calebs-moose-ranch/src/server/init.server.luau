--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Icons = require(ReplicatedStorage.Shared.Icons)
local MooseMeshLibrary = require(ReplicatedStorage.Shared.MooseMeshLibrary)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local CareService = require(script.CareService)
local DataService = require(script.DataService)
local EconomyService = require(script.EconomyService)
local MonetizationService = require(script.MonetizationService)
local MooseService = require(script.MooseService)
local PlotService = require(script.PlotService)
local RidingService = require(script.RidingService)
local SchoolCircuitService = require(script.SchoolCircuitService)
local WorldBuilder = require(script.WorldBuilder)

-- 1. Create Remotes, World, and Plots
local remotes = Remotes.InitServer()
WorldBuilder.BuildWorld()
PlotService.Init()
MooseMeshLibrary.Preload()

-- 2. Initialize Services (callbacks break circular dependencies cleanly)
DataService.Init(remotes, function(player: Player): number?
	local plot = PlotService.GetPlayerPlot(player)
	return if plot then plot.PlotIndex else nil
end, function(player: Player): string?
	return RidingService.GetMountedMooseId(player)
end)

MooseService.Init(remotes, DataService, PlotService, RidingService)
RidingService.Init(remotes, DataService, MooseService, PlotService)
CareService.Init(remotes, DataService, MooseService, PlotService)
DataService.SetContextGetters(nil, nil, CareService.GetDirtyStalls, MooseService.GetLedMooseId)
EconomyService.Init(remotes, DataService, MooseService, PlotService, RidingService)
MonetizationService.Init(remotes, DataService, PlotService)
SchoolCircuitService.Init(remotes, DataService, MooseService, RidingService)

-- 3. Player lifecycle wiring & ClientReady handshake
local clientReady: { [number]: boolean } = {}
local playerLoaded: { [number]: boolean } = {}
local welcomeNotified: { [number]: boolean } = {}
local lastClientReadyAt: { [number]: number } = {}

local function sendWelcomeIfNeeded(player: Player)
	local userId = player.UserId
	if welcomeNotified[userId] then
		return
	end
	local data = DataService.GetData(player)
	if data and not data.HasClaimedStarter then
		welcomeNotified[userId] = true
		DataService.Notify(
			player,
			"Welcome to Caleb's Moose Ranch! Choose your starter moose to begin.",
			"info",
			Icons.Moose
		)
	end
end

remotes.ClientReady.OnServerEvent:Connect(function(player: Player)
	local userId = player.UserId
	local now = os.clock()
	local last = lastClientReadyAt[userId]
	if last and (now - last) < 1 then
		return
	end
	lastClientReadyAt[userId] = now
	clientReady[userId] = true

	if playerLoaded[userId] then
		DataService.SyncClient(player)
		sendWelcomeIfNeeded(player)
	end
end)

local function onPlayerAdded(player: Player)
	local userId = player.UserId
	local data, ok = DataService.LoadPlayer(player)
	if not ok or not data then
		if player.Parent == Players and not RunService:IsStudio() then
			player:Kick(
				"We couldn't load your ranch safely right now. Please rejoin in a moment so your moose stay protected!"
			)
		end
		return
	end

	if player.Parent ~= Players then
		DataService.ReleaseWithoutSaving(player)
		return
	end

	local plot = PlotService.AssignPlot(player, data.UnlockedStalls)
	if not plot then
		DataService.ReleaseWithoutSaving(player)
		if player.Parent == Players then
			if RunService:IsStudio() then
				DataService.Notify(
					player,
					"All 6 ranch plots are occupied! Set Place Max Players to 6 in Game Settings.",
					"warning",
					Icons.Locked
				)
			else
				player:Kick(
					"These pinewoods are full (6/6 ranches in use)! Please rejoin to enter fresh woods with your own ranch."
				)
			end
		end
		return
	end

	MooseService.SpawnPlayerMoose(player)
	playerLoaded[userId] = true
	DataService.SyncClient(player)

	if clientReady[userId] then
		sendWelcomeIfNeeded(player)
	end
end

local function onPlayerRemoving(player: Player)
	local userId = player.UserId
	clientReady[userId] = nil
	playerLoaded[userId] = nil
	welcomeNotified[userId] = nil
	lastClientReadyAt[userId] = nil

	MooseService.StopLeading(player, true)
	RidingService.ForceDismount(player)
	MooseService.DespawnPlayerMoose(player)
	DataService.RemovePlayer(player)
	PlotService.ReleasePlot(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

for _, existingPlayer in Players:GetPlayers() do
	task.spawn(onPlayerAdded, existingPlayer)
end
