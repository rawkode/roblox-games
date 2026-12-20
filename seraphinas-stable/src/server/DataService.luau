--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local EconomyLogic = require(ReplicatedStorage.Shared.EconomyLogic)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

type PlayerData = Types.PlayerData
type RemoteMap = Remotes.RemoteMap

export type ContextGetter = (player: Player) -> any

local MAX_RETRIES = 3
local BASE_RETRY_DELAY = 0.5
local SHUTDOWN_TIMEOUT = 20

local DataService = {}

local remotesRef: RemoteMap? = nil
local getPlotIndexFn: ((player: Player) -> number?)? = nil
local getMountedHorseIdFn: ((player: Player) -> string?)? = nil

local dataStore: DataStore? = nil
local dataStoreAvailable = true
local warnedFallback = false

local sessionData: { [number]: PlayerData } = {}
local savingLocks: { [number]: boolean } = {}
local initialized = false

local function warnFallbackOnce(reason: string)
	if not warnedFallback then
		warnedFallback = true
		warn(
			string.format(
				"[Seraphina's Stable] DataStore unavailable (%s). Using in-memory session storage so you can keep playing safely.",
				reason
			)
		)
	end
end

local function isApiDisabledError(errText: string): boolean
	local lower = string.lower(errText)
	return string.find(lower, "api services") ~= nil
		or string.find(lower, "studio access to apis") ~= nil
		or string.find(lower, "403") ~= nil
		or string.find(lower, "cannot access datastore") ~= nil
end

local function getDataKey(userId: number): string
	return "Player_" .. tostring(userId)
end

local function acquireDataStore(): DataStore?
	if not dataStoreAvailable then
		return nil
	end
	if dataStore then
		return dataStore
	end

	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DATASTORE_NAME)
	end)
	if ok and result then
		dataStore = result
		return result
	end

	dataStoreAvailable = false
	warnFallbackOnce(tostring(result))
	return nil
end

local function loadRawWithRetry(userId: number): (boolean, any)
	local store = acquireDataStore()
	if not store then
		return false, nil
	end

	local key = getDataKey(userId)
	for attempt = 1, MAX_RETRIES do
		local ok, result = pcall(function()
			return store:GetAsync(key)
		end)
		if ok then
			return true, result
		end

		local errStr = tostring(result)
		if isApiDisabledError(errStr) then
			dataStoreAvailable = false
			warnFallbackOnce(errStr)
			return false, nil
		end

		if attempt < MAX_RETRIES then
			task.wait(BASE_RETRY_DELAY * (2 ^ (attempt - 1)))
		else
			warnFallbackOnce("load failed after retries: " .. errStr)
		end
	end

	return false, nil
end

local function saveRawWithRetry(userId: number, payload: PlayerData): boolean
	local store = acquireDataStore()
	if not store then
		return false
	end

	local key = getDataKey(userId)
	for attempt = 1, MAX_RETRIES do
		local ok, err = pcall(function()
			store:SetAsync(key, payload)
		end)
		if ok then
			return true
		end

		local errStr = tostring(err)
		if isApiDisabledError(errStr) then
			dataStoreAvailable = false
			warnFallbackOnce(errStr)
			return false
		end

		if attempt < MAX_RETRIES then
			task.wait(BASE_RETRY_DELAY * (2 ^ (attempt - 1)))
		else
			warn(
				string.format(
					"[Seraphina's Stable] Could not save data for UserId %d: %s",
					userId,
					errStr
				)
			)
		end
	end

	return false
end

function DataService.SetContextGetters(
	plotIndexGetter: ((player: Player) -> number?)?,
	mountedHorseIdGetter: ((player: Player) -> string?)?
)
	getPlotIndexFn = plotIndexGetter
	getMountedHorseIdFn = mountedHorseIdGetter
end

function DataService.Init(
	remotes: RemoteMap,
	plotIndexGetter: ((player: Player) -> number?)?,
	mountedHorseIdGetter: ((player: Player) -> string?)?
)
	remotesRef = remotes
	if plotIndexGetter then
		getPlotIndexFn = plotIndexGetter
	end
	if mountedHorseIdGetter then
		getMountedHorseIdFn = mountedHorseIdGetter
	end

	if initialized then
		return
	end
	initialized = true

	-- Warm up DataStore check cleanly on boot
	acquireDataStore()

	-- Periodic autosave loop
	task.spawn(function()
		while true do
			task.wait(Config.AUTOSAVE_INTERVAL)
			for _, player in Players:GetPlayers() do
				if sessionData[player.UserId] then
					task.spawn(DataService.SavePlayer, player)
				end
			end
		end
	end)

	-- Flush all online players on server shutdown
	game:BindToClose(function()
		local onlinePlayers = Players:GetPlayers()
		local remaining = 0
		for _, player in onlinePlayers do
			if sessionData[player.UserId] then
				remaining += 1
				task.spawn(function()
					DataService.SavePlayer(player)
					remaining -= 1
				end)
			end
		end

		local deadline = os.clock() + SHUTDOWN_TIMEOUT
		while remaining > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

function DataService.LoadPlayer(player: Player): PlayerData
	local userId = player.UserId
	local existing = sessionData[userId]
	if existing then
		return existing
	end

	local _, rawData = loadRawWithRetry(userId)
	local sanitized = EconomyLogic.SanitizePlayerData(rawData, os.time())
	sessionData[userId] = sanitized
	return sanitized
end

function DataService.GetData(player: Player): PlayerData?
	return sessionData[player.UserId]
end

function DataService.SavePlayer(player: Player): boolean
	local userId = player.UserId
	local data = sessionData[userId]
	if not data then
		return false
	end

	if savingLocks[userId] then
		return false
	end
	savingLocks[userId] = true

	data.LastSavedAt = os.time()
	local saved = false
	if dataStoreAvailable then
		saved = saveRawWithRetry(userId, data)
	end

	savingLocks[userId] = nil
	return saved
end

function DataService.RemovePlayer(player: Player)
	local userId = player.UserId
	if sessionData[userId] then
		local waitDeadline = os.clock() + 3
		while savingLocks[userId] and os.clock() < waitDeadline do
			task.wait(0.05)
		end
		DataService.SavePlayer(player)
	end
	sessionData[userId] = nil
	savingLocks[userId] = nil
end

function DataService.SyncClient(player: Player, extra: { [string]: any }?)
	local remotes = remotesRef
	if not remotes then
		return
	end
	local data = sessionData[player.UserId]
	if not data then
		return
	end

	local plotIndex: number? = if getPlotIndexFn then getPlotIndexFn(player) else nil
	local mountedHorseId: string? = if getMountedHorseIdFn then getMountedHorseIdFn(player) else nil

	local payload: { [string]: any } = {
		Data = data,
		PlotIndex = plotIndex,
		MountedHorseId = mountedHorseId,
	}

	if extra then
		for key, value in extra do
			payload[key] = value
		end
	end

	remotes.StateSync:FireClient(player, payload)
end

function DataService.Notify(player: Player, message: string, kind: string?)
	local remotes = remotesRef
	if not remotes then
		return
	end
	remotes.Notification:FireClient(player, {
		Message = message,
		Kind = if kind and kind ~= "" then kind else "info",
	})
end

return DataService
