--!strict

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local EconomyLogic = require(ReplicatedStorage.Shared.EconomyLogic)
local MonetizationConfig = require(ReplicatedStorage.Shared.MonetizationConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SessionDataLogic = require(ReplicatedStorage.Shared.SessionDataLogic)
local Types = require(ReplicatedStorage.Shared.Types)

type PlayerData = Types.PlayerData
type RemoteMap = Remotes.RemoteMap

export type ContextGetter = (player: Player) -> any
export type SaveOptions = {
	Force: boolean?,
	ReleaseLock: boolean?,
}

type SessionMeta = {
	SessionId: number,
	LoadSucceeded: boolean,
	ReadOnly: boolean,
	Revision: number,
	SavedRevision: number,
	HasLock: boolean,
	Saving: boolean,
	Closing: boolean,
}

local MAX_RETRIES = 4
local BASE_RETRY_DELAY = 0.5
local SHUTDOWN_TIMEOUT = 25
local STUDIO_SHUTDOWN_TIMEOUT = 2
local MIN_AUTOSAVE_BUDGET = 5
local CLOSING_WAIT_TIMEOUT = 4

local SERVER_SESSION_ID = if game.JobId ~= ""
	then game.JobId
	else "Studio_" .. HttpService:GenerateGUID(false)

local DataService = {}

local remotesRef: RemoteMap? = nil
local getPlotIndexFn: ((player: Player) -> number?)? = nil
local getMountedHorseIdFn: ((player: Player) -> string?)? = nil
local getDirtyStallsFn: ((player: Player) -> { [number]: boolean }?)? = nil
local getLedHorseIdFn: ((player: Player) -> string?)? = nil

local dataStore: DataStore? = nil
local dataStoreAvailable = true
local warnedFallback = false

local nextSessionId = 0
local sessionData: { [number]: PlayerData } = {}
local sessionMeta: { [number]: SessionMeta } = {}
local initialized = false

local function isDirty(meta: SessionMeta): boolean
	return meta.Revision > meta.SavedRevision
end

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

	local errStr = tostring(result)
	if isApiDisabledError(errStr) or RunService:IsStudio() then
		dataStoreAvailable = false
		warnFallbackOnce(errStr)
	else
		warn("[Seraphina's Stable] Transient GetDataStore error: " .. errStr)
	end
	return nil
end

local function getUpdateBudget(): number
	local ok, budget = pcall(function()
		return DataStoreService:GetRequestBudgetForRequestType(
			Enum.DataStoreRequestType.UpdateAsync
		)
	end)
	if ok and type(budget) == "number" then
		return budget
	end
	return math.huge
end

-- Returns: ("acquired" | "locked" | "api_disabled" | "error", rawData?)
local function loadAndLockWithRetry(userId: number): (string, any)
	local store = acquireDataStore()
	if not store then
		return (if not dataStoreAvailable then "api_disabled" else "error"), nil
	end

	local key = getDataKey(userId)
	local lastStatus = "error"

	for attempt = 1, MAX_RETRIES do
		local status: "acquired" | "locked" = "locked"
		local loadedData: any = nil

		local ok, err = pcall(function()
			store:UpdateAsync(key, function(raw: any)
				local tryStatus, envelope, existingData =
					SessionDataLogic.TryAcquireLock(raw, SERVER_SESSION_ID, os.time())
				status = tryStatus
				if tryStatus == "acquired" and envelope then
					loadedData = existingData
					return envelope
				end
				return nil
			end)
		end)

		if ok then
			if status == "acquired" then
				return "acquired", loadedData
			end
			lastStatus = "locked"
		else
			local errStr = tostring(err)
			if isApiDisabledError(errStr) then
				dataStoreAvailable = false
				warnFallbackOnce(errStr)
				return "api_disabled", nil
			end
			lastStatus = "error"
			warn(
				string.format(
					"[Seraphina's Stable] Load attempt %d/%d failed for UserId %d: %s",
					attempt,
					MAX_RETRIES,
					userId,
					errStr
				)
			)
		end

		if attempt < MAX_RETRIES then
			task.wait(BASE_RETRY_DELAY * (2 ^ (attempt - 1)))
		end
	end

	return lastStatus, nil
end

-- Returns: (saved, savedRevision, rejectedByLock)
local function saveWithRetry(
	userId: number,
	payload: PlayerData,
	meta: SessionMeta,
	releaseLock: boolean
): (boolean, number, boolean)
	local store = acquireDataStore()
	if not store then
		return false, 0, false
	end

	local key = getDataKey(userId)
	for attempt = 1, MAX_RETRIES do
		local wrote = false
		local rejectedByLock = false
		local capturedRevision = 0

		local ok, err = pcall(function()
			store:UpdateAsync(key, function(raw: any)
				-- Capture revision right before encoding so any mutation made after this point
				-- (even before UpdateAsync returns) keeps the session dirty.
				capturedRevision = meta.Revision
				local allowed, envelope = SessionDataLogic.TransformSave(
					raw,
					payload,
					SERVER_SESSION_ID,
					os.time(),
					releaseLock
				)
				if not allowed or not envelope then
					rejectedByLock = true
					return nil
				end
				wrote = true
				return envelope
			end)
		end)

		if ok then
			if rejectedByLock then
				meta.HasLock = false
				meta.ReadOnly = true
				warn(
					string.format(
						"[Seraphina's Stable] Save aborted for UserId %d: session lock no longer owned by this server.",
						userId
					)
				)
				return false, 0, true
			end
			return wrote, capturedRevision, false
		end

		local errStr = tostring(err)
		if isApiDisabledError(errStr) then
			dataStoreAvailable = false
			warnFallbackOnce(errStr)
			return false, 0, false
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

	return false, 0, false
end

local function releaseLockOnlyWithRetry(userId: number): boolean
	local store = acquireDataStore()
	if not store then
		return false
	end

	local key = getDataKey(userId)
	for attempt = 1, 2 do
		local ok, err = pcall(function()
			store:UpdateAsync(key, function(raw: any)
				local allowed, envelope =
					SessionDataLogic.TransformReleaseOnly(raw, SERVER_SESSION_ID)
				if allowed and envelope then
					return envelope
				end
				return nil
			end)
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

		if attempt < 2 then
			task.wait(0.35)
		end
	end

	return false
end

local function saveSession(
	userId: number,
	data: PlayerData,
	meta: SessionMeta,
	options: SaveOptions?
): boolean
	if meta.ReadOnly then
		return false
	end

	local force = options ~= nil and options.Force == true
	local releaseLock = options ~= nil and options.ReleaseLock == true

	if not dataStoreAvailable then
		if releaseLock then
			meta.HasLock = false
		end
		return false
	end

	-- Skip clean saves unless explicitly forced or releasing lock
	if not force and not releaseLock and not isDirty(meta) then
		return true
	end

	-- If leaving with clean data and an active lock, release the lock without rewriting data
	if releaseLock and not force and not isDirty(meta) then
		if not meta.HasLock then
			return true
		end
		if meta.Saving then
			return false
		end
		meta.Saving = true
		local released = releaseLockOnlyWithRetry(userId)
		if released then
			meta.HasLock = false
		end
		meta.Saving = false
		return released
	end

	-- Respect UpdateAsync request budget during periodic autosaves
	if not releaseLock and not force then
		local budget = getUpdateBudget()
		if budget < MIN_AUTOSAVE_BUDGET then
			warn(
				string.format(
					"[Seraphina's Stable] Skipping autosave for UserId %d (UpdateAsync budget=%d).",
					userId,
					budget
				)
			)
			return false
		end
	end

	if force and meta.Saving then
		local waitDeadline = os.clock() + 3
		while meta.Saving and os.clock() < waitDeadline do
			task.wait(0.05)
		end
	end

	if meta.Saving then
		return false
	end
	meta.Saving = true

	data.LastSavedAt = os.time()
	local saved, savedRevision = saveWithRetry(userId, data, meta, releaseLock)
	if saved then
		if savedRevision > meta.SavedRevision then
			meta.SavedRevision = savedRevision
		end
		if releaseLock then
			meta.HasLock = false
		end
	end

	meta.Saving = false
	return saved
end

local function newSessionMeta(
	loadSucceeded: boolean,
	readOnly: boolean,
	initialDirty: boolean,
	hasLock: boolean
): SessionMeta
	nextSessionId += 1
	return {
		SessionId = nextSessionId,
		LoadSucceeded = loadSucceeded,
		ReadOnly = readOnly,
		Revision = if initialDirty then 1 else 0,
		SavedRevision = 0,
		HasLock = hasLock,
		Saving = false,
		Closing = false,
	}
end

function DataService.SetContextGetters(
	plotIndexGetter: ((player: Player) -> number?)?,
	mountedHorseIdGetter: ((player: Player) -> string?)?,
	dirtyStallsGetter: ((player: Player) -> { [number]: boolean }?)?,
	ledHorseIdGetter: ((player: Player) -> string?)?
)
	if plotIndexGetter ~= nil then
		getPlotIndexFn = plotIndexGetter
	end
	if mountedHorseIdGetter ~= nil then
		getMountedHorseIdFn = mountedHorseIdGetter
	end
	if dirtyStallsGetter ~= nil then
		getDirtyStallsFn = dirtyStallsGetter
	end
	if ledHorseIdGetter ~= nil then
		getLedHorseIdFn = ledHorseIdGetter
	end
end

function DataService.Init(
	remotes: RemoteMap,
	plotIndexGetter: ((player: Player) -> number?)?,
	mountedHorseIdGetter: ((player: Player) -> string?)?,
	dirtyStallsGetter: ((player: Player) -> { [number]: boolean }?)?
)
	remotesRef = remotes
	if plotIndexGetter then
		getPlotIndexFn = plotIndexGetter
	end
	if mountedHorseIdGetter then
		getMountedHorseIdFn = mountedHorseIdGetter
	end
	if dirtyStallsGetter then
		getDirtyStallsFn = dirtyStallsGetter
	end

	if initialized then
		return
	end
	initialized = true

	-- Warm up DataStore check cleanly on boot
	acquireDataStore()

	-- Periodic autosave loop (dirty players only, budget-aware)
	task.spawn(function()
		while true do
			task.wait(Config.AUTOSAVE_INTERVAL)
			for _, player in Players:GetPlayers() do
				local meta = sessionMeta[player.UserId]
				if
					sessionData[player.UserId]
					and meta
					and isDirty(meta)
					and not meta.ReadOnly
					and not meta.Closing
				then
					task.spawn(DataService.SavePlayer, player, {
						Force = false,
						ReleaseLock = false,
					})
				end
			end
		end
	end)

	-- Flush all online players on server shutdown and release session locks
	game:BindToClose(function()
		local onlinePlayers = Players:GetPlayers()
		local remaining = 0
		for _, player in onlinePlayers do
			local meta = sessionMeta[player.UserId]
			if sessionData[player.UserId] and meta and not meta.ReadOnly and not meta.Closing then
				remaining += 1
				task.spawn(function()
					DataService.SavePlayer(player, {
						Force = false,
						ReleaseLock = true,
					})
					remaining -= 1
				end)
			end
		end

		local timeout = if RunService:IsStudio() then STUDIO_SHUTDOWN_TIMEOUT else SHUTDOWN_TIMEOUT
		local deadline = os.clock() + timeout
		while remaining > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

function DataService.LoadPlayer(player: Player): (PlayerData?, boolean)
	local userId = player.UserId

	-- If a previous session for this player is still finishing its leave save, wait for it
	-- so we never race against or get erased by its cleanup.
	local waitDeadline = os.clock() + CLOSING_WAIT_TIMEOUT
	while sessionMeta[userId] and sessionMeta[userId].Closing and os.clock() < waitDeadline do
		task.wait(0.05)
	end

	local existing = sessionData[userId]
	local existingMeta = sessionMeta[userId]
	if existing and existingMeta and not existingMeta.Closing then
		return existing, not existingMeta.ReadOnly
	end

	local status, rawData = loadAndLockWithRetry(userId)

	if status == "acquired" then
		local sanitized = EconomyLogic.SanitizePlayerData(rawData, os.time())
		sessionData[userId] = sanitized
		sessionMeta[userId] = newSessionMeta(true, false, rawData == nil, true)
		return sanitized, true
	end

	if status == "api_disabled" then
		local sanitized = EconomyLogic.SanitizePlayerData(nil, os.time())
		sessionData[userId] = sanitized
		sessionMeta[userId] = newSessionMeta(true, false, false, false)
		return sanitized, true
	end

	-- Transient error or active lock held by another server: NEVER allow overwriting real data!
	sessionMeta[userId] = newSessionMeta(false, true, false, false)

	if RunService:IsStudio() then
		warnFallbackOnce("Studio read-only fallback after status=" .. status)
		local sanitized = EconomyLogic.SanitizePlayerData(nil, os.time())
		sessionData[userId] = sanitized
		return sanitized, true
	end

	warn(
		string.format(
			"[Seraphina's Stable] Refusing to start writable session for UserId %d (status=%s) to prevent data loss.",
			userId,
			status
		)
	)
	return nil, false
end

function DataService.GetData(player: Player): PlayerData?
	local meta = sessionMeta[player.UserId]
	if meta and meta.Closing then
		return nil
	end
	return sessionData[player.UserId]
end

function DataService.MarkDirty(player: Player)
	local meta = sessionMeta[player.UserId]
	if meta and not meta.ReadOnly then
		meta.Revision += 1
	end
end

function DataService.SavePlayer(player: Player, options: SaveOptions?): boolean
	local userId = player.UserId
	local data = sessionData[userId]
	local meta = sessionMeta[userId]
	if not data or not meta then
		return false
	end
	return saveSession(userId, data, meta, options)
end

function DataService.ReleaseWithoutSaving(player: Player)
	local userId = player.UserId
	local meta = sessionMeta[userId]
	if not meta then
		return
	end

	meta.Closing = true
	local waitDeadline = os.clock() + 3
	while meta.Saving and os.clock() < waitDeadline do
		task.wait(0.05)
	end

	if meta.HasLock and dataStoreAvailable then
		if releaseLockOnlyWithRetry(userId) then
			meta.HasLock = false
		end
	end

	if sessionMeta[userId] == meta then
		sessionData[userId] = nil
		sessionMeta[userId] = nil
	end
end

function DataService.RemovePlayer(player: Player)
	local userId = player.UserId
	local data = sessionData[userId]
	local meta = sessionMeta[userId]
	if not meta or meta.Closing then
		return
	end

	meta.Closing = true

	if data and not meta.ReadOnly then
		local waitDeadline = os.clock() + 3
		while meta.Saving and os.clock() < waitDeadline do
			task.wait(0.05)
		end
		saveSession(userId, data, meta, {
			Force = false,
			ReleaseLock = true,
		})
	end

	-- Only clear session maps if no newer reconnect session replaced this one
	if sessionMeta[userId] == meta then
		sessionData[userId] = nil
		sessionMeta[userId] = nil
	end
end

function DataService.IsWritable(player: Player): boolean
	local userId = player.UserId
	local meta = sessionMeta[userId]
	return sessionData[userId] ~= nil and meta ~= nil and not meta.ReadOnly and not meta.Closing
end

function DataService.IsDataStoreAvailable(): boolean
	return dataStoreAvailable
end

function DataService.SyncClient(player: Player, extra: { [string]: any }?)
	local remotes = remotesRef
	if not remotes then
		return
	end
	local meta = sessionMeta[player.UserId]
	local data = sessionData[player.UserId]
	if not data or (meta and meta.Closing) then
		return
	end

	local plotIndex: number? = if getPlotIndexFn then getPlotIndexFn(player) else nil
	local mountedHorseId: string? = if getMountedHorseIdFn then getMountedHorseIdFn(player) else nil
	local dirtyStalls = if getDirtyStallsFn then getDirtyStallsFn(player) else {}
	local ledHorseId: string? = if getLedHorseIdFn then getLedHorseIdFn(player) else nil

	local payload: { [string]: any } = {
		Data = data,
		PlotIndex = plotIndex,
		MountedHorseId = mountedHorseId,
		LedHorseId = ledHorseId,
		IsOwner = MonetizationConfig.IsOwner(player),
		DirtyStalls = dirtyStalls,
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
