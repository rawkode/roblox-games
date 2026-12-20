--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local Workspace = game:GetService("Workspace")

local EconomyLogic = require(ReplicatedStorage.Shared.EconomyLogic)
local HorseCatalog = require(ReplicatedStorage.Shared.HorseCatalog)
local RateLimiter = require(ReplicatedStorage.Shared.RateLimiter)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

local HorseBuilder = require(script.Parent.HorseBuilder)

type HorseData = Types.HorseData
type HorseLocation = Types.HorseLocation
type RemoteMap = Remotes.RemoteMap

type WanderState = {
	Mode: "Graze" | "Walk",
	Timer: number,
	TargetPos: Vector3?,
	OwnerUserId: number,
}

type TempAnimEntry = {
	ExpiresAt: number,
	RestoreState: string,
}

local WANDER_SPEED = 4.6
local WANDER_ARRIVE_DIST = 1.25
local PREVIEW_SHOWCASE = {
	{
		BreedId = "arabian",
		CoatId = "bay",
		MarkingId = "face_blaze",
		ManeId = "black",
	},
	{
		BreedId = "unicorn",
		CoatId = "snow_white",
		MarkingId = "starry_shimmer",
		ManeId = "pastel_rainbow",
	},
	{
		BreedId = "pegasus",
		CoatId = "sky_blue",
		MarkingId = "white_socks",
		ManeId = "silver",
	},
}

local HorseService = {}

local remotesRef: RemoteMap? = nil
local dataServiceRef: any = nil
local plotServiceRef: any = nil
local ridingServiceRef: any = nil

local horseModels: { [string]: Model } = {}
local playerHorseIds: { [number]: { string } } = {}
local wanderStates: { [string]: WanderState } = {}
local tempAnims: { [string]: TempAnimEntry } = {}
local claimingStarter: { [number]: boolean } = {}
local limiter = RateLimiter.New()

local rng = Random.new()
local loopStarted = false

local function getHorsesFolder(): Folder?
	local folder = Workspace:FindFirstChild("Horses")
	if folder and folder:IsA("Folder") then
		return folder
	end
	return nil
end

local function raycastGroundY(position: Vector3, fallbackY: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	local horsesFolder = getHorsesFolder()
	if horsesFolder then
		table.insert(ignore, horsesFolder)
	end
	local fxFolder = Workspace:FindFirstChild("FX")
	if fxFolder then
		table.insert(ignore, fxFolder)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore

	local origin = Vector3.new(position.X, position.Y + 12, position.Z)
	local hit = Workspace:Raycast(origin, Vector3.new(0, -40, 0), params)
	if hit then
		return hit.Position.Y
	end
	return fallbackY
end

local function pickPaddockPoint(waypoints: { Vector3 }): Vector3?
	local count = #waypoints
	if count == 0 then
		return nil
	end
	if count == 1 then
		return waypoints[1]
	end

	-- Random convex blend of waypoints keeps the horse strictly inside the fenced paddock.
	local totalWeight = 0
	local sum = Vector3.zero
	for i = 1, count do
		local w = rng:NextNumber(0.05, 1.0)
		sum += waypoints[i] * w
		totalWeight += w
	end

	if totalWeight <= 0 then
		return waypoints[1]
	end

	local chosen = sum / totalWeight
	local groundY = raycastGroundY(chosen, chosen.Y)
	return Vector3.new(chosen.X, groundY, chosen.Z)
end

local function formatStallPlateText(horse: HorseData): string
	if horse.Location == "paddock" then
		return horse.Name .. " (Paddock)"
	end
	return horse.Name
end

local function populateAdoptionPreviews()
	local barn = Workspace:FindFirstChild("AdoptionBarn", true)
	if not barn then
		return
	end

	-- Clear any previous preview horses if Init is ever re-run
	for _, child in barn:GetChildren() do
		if child:IsA("Model") and string.sub(child.Name, 1, 13) == "PreviewHorse_" then
			child:Destroy()
		end
	end

	for index, spec in PREVIEW_SHOWCASE do
		local spawnPart = barn:FindFirstChild("PreviewSpawn_" .. tostring(index), true)
		if spawnPart and spawnPart:IsA("BasePart") then
			local spawnCF = spawnPart.CFrame
			local groundY = raycastGroundY(spawnCF.Position, spawnCF.Position.Y)
			local adjustedCF = CFrame.fromMatrix(
				Vector3.new(spawnCF.Position.X, groundY, spawnCF.Position.Z),
				spawnCF.XVector,
				spawnCF.YVector,
				spawnCF.ZVector
			)

			local ok, previewModel = pcall(function()
				return HorseBuilder.BuildPreviewHorse(
					spec.BreedId,
					spec.CoatId,
					spec.MarkingId,
					spec.ManeId,
					adjustedCF,
					barn
				)
			end)
			if ok and previewModel then
				previewModel.Name = "PreviewHorse_" .. tostring(index)
			elseif not ok then
				warn(
					"[HorseService] Failed to build preview horse #"
						.. tostring(index)
						.. ": "
						.. tostring(previewModel)
				)
			end
		end
	end
end

local function resetWanderState(horseId: string, ownerUserId: number, initialMode: "Graze" | "Walk")
	wanderStates[horseId] = {
		Mode = initialMode,
		Timer = rng:NextNumber(4, 8),
		TargetPos = nil,
		OwnerUserId = ownerUserId,
	}
end

local function startLoops()
	if loopStarted then
		return
	end
	loopStarted = true

	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt: number)
		local clampedDt = math.min(dt, 0.25)
		accumulator += clampedDt
		if accumulator < 0.05 then
			return
		end
		local stepDt = accumulator
		accumulator = 0

		local now = os.clock()

		-- Expire temporary care animations
		for horseId, entry in tempAnims do
			if now >= entry.ExpiresAt then
				tempAnims[horseId] = nil
				local model = horseModels[horseId]
				if model and model.Parent then
					local riderUserId = model:GetAttribute("RiderUserId")
					if not riderUserId or riderUserId == 0 then
						model:SetAttribute("AnimState", entry.RestoreState)
					end
				end
			end
		end

		-- Gentle paddock wandering loop
		for horseId, state in wanderStates do
			local model = horseModels[horseId]
			if not model or not model.Parent then
				wanderStates[horseId] = nil
				continue
			end

			local location = model:GetAttribute("Location")
			local riderUserId = model:GetAttribute("RiderUserId")
			local root = model.PrimaryPart
			if
				location ~= "paddock"
				or (riderUserId and riderUserId ~= 0)
				or not root
				or not root.Anchored
			then
				continue
			end

			-- Pause wandering while a brief care animation plays or horse was whistled over
			if tempAnims[horseId] or model:GetAttribute("Whistled") == true then
				continue
			end

			local owner = Players:GetPlayerByUserId(state.OwnerUserId)
			if not owner then
				continue
			end

			local plot = plotServiceRef and plotServiceRef.GetPlayerPlot(owner)
			if not plot or not plot.Model then
				continue
			end

			state.Timer -= stepDt

			if state.Mode == "Graze" then
				if model:GetAttribute("AnimState") ~= "Graze" then
					model:SetAttribute("AnimState", "Graze")
				end
				if state.Timer <= 0 then
					local waypoints = plotServiceRef.GetPaddockWaypoints(plot.Model)
					local target = pickPaddockPoint(waypoints)
					if target then
						state.TargetPos = target
						state.Mode = "Walk"
						state.Timer = 10
						model:SetAttribute("AnimState", "Walk")
					else
						state.Timer = rng:NextNumber(4, 8)
					end
				end
			elseif state.Mode == "Walk" then
				local target = state.TargetPos
				if not target or state.Timer <= 0 then
					state.Mode = "Graze"
					state.TargetPos = nil
					state.Timer = rng:NextNumber(4, 8)
					model:SetAttribute("AnimState", "Graze")
					continue
				end

				local currentPos = root.Position
				local flatOffset = Vector3.new(target.X - currentPos.X, 0, target.Z - currentPos.Z)
				local dist = flatOffset.Magnitude
				if dist <= WANDER_ARRIVE_DIST then
					state.Mode = "Graze"
					state.TargetPos = nil
					state.Timer = rng:NextNumber(4, 8)
					model:SetAttribute("AnimState", "Graze")
					continue
				end

				local dir = flatOffset / dist
				local stepDist = math.min(WANDER_SPEED * stepDt, dist)
				local nextXZ = currentPos + dir * stepDist
				local groundY = raycastGroundY(nextXZ, target.Y)
				local halfH = root.Size.Y * 0.5
				local nextPos = Vector3.new(nextXZ.X, groundY + halfH, nextXZ.Z)

				-- Smoothly rotate toward walk direction (CFrame.lookAt faces -Z forward)
				local currentLook = root.CFrame.LookVector
				local flatLook = Vector3.new(currentLook.X, 0, currentLook.Z)
				local blendedDir = dir
				if flatLook.Magnitude > 0.01 then
					blendedDir = flatLook.Unit:Lerp(dir, math.min(1, stepDt * 4))
					if blendedDir.Magnitude > 0.01 then
						blendedDir = blendedDir.Unit
					else
						blendedDir = dir
					end
				end

				model:PivotTo(CFrame.lookAt(nextPos, nextPos + blendedDir))
				if model:GetAttribute("AnimState") ~= "Walk" then
					model:SetAttribute("AnimState", "Walk")
				end
			end
		end
	end)
end

function HorseService.FilterHorseName(player: Player, rawName: any, fallback: string): string
	local sanitized = EconomyLogic.SanitizeHorseName(rawName, fallback)
	local okFilter, filterResult = pcall(function()
		return TextService:FilterStringAsync(
			sanitized,
			player.UserId,
			Enum.TextFilterContext.PublicChat
		)
	end)
	if okFilter and filterResult then
		local okText, filteredText = pcall(function()
			return filterResult:GetNonChatStringForBroadcastAsync()
		end)
		if okText and type(filteredText) == "string" and filteredText ~= "" then
			return EconomyLogic.SanitizeHorseName(filteredText, fallback)
		end
	end

	-- Only allow raw sanitized fallback in Studio; live servers must never display unfiltered text.
	if RunService:IsStudio() then
		return sanitized
	end

	warn(
		string.format(
			"[HorseService] Text filtering failed for UserId %d; falling back to safe default name.",
			player.UserId
		)
	)
	return EconomyLogic.SanitizeHorseName(fallback, "Horse")
end

function HorseService.GetHorseModel(horseId: string): Model?
	local model = horseModels[horseId]
	if model and model.Parent then
		return model
	end
	horseModels[horseId] = nil
	return nil
end

function HorseService.GetHorseData(player: Player, horseId: string): HorseData?
	if not dataServiceRef then
		return nil
	end
	local data = dataServiceRef.GetData(player)
	if not data then
		return nil
	end
	for _, horse in data.Horses do
		if horse.Id == horseId then
			return horse
		end
	end
	return nil
end

function HorseService.GetPlayerHorses(player: Player): { Model }
	local result: { Model } = {}
	local ids = playerHorseIds[player.UserId]
	if not ids then
		return result
	end
	for _, horseId in ids do
		local model = horseModels[horseId]
		if model and model.Parent then
			table.insert(result, model)
		end
	end
	return result
end

function HorseService.SetTempAnimState(horseId: string, animState: string, durationSeconds: number)
	local model = HorseService.GetHorseModel(horseId)
	if not model then
		return
	end
	local riderUserId = model:GetAttribute("RiderUserId")
	if riderUserId and riderUserId ~= 0 then
		return
	end

	local restoreState = if model:GetAttribute("Location") == "paddock" then "Graze" else "Idle"
	model:SetAttribute("AnimState", animState)
	tempAnims[horseId] = {
		ExpiresAt = os.clock() + math.max(0.5, durationSeconds),
		RestoreState = restoreState,
	}
end

function HorseService.SpawnSingleHorse(player: Player, horseData: HorseData): Model?
	local existing = horseModels[horseData.Id]
	if existing and existing.Parent then
		existing:Destroy()
	end

	local plot = plotServiceRef and plotServiceRef.GetPlayerPlot(player)
	if not plot or not plot.Model then
		return nil
	end

	local spawnCFrame: CFrame
	if horseData.Location == "paddock" then
		local waypoints = plotServiceRef.GetPaddockWaypoints(plot.Model)
		local point = pickPaddockPoint(waypoints)
		if point then
			local angle = rng:NextNumber(0, math.pi * 2)
			spawnCFrame = CFrame.new(point) * CFrame.Angles(0, angle, 0)
		else
			spawnCFrame = plotServiceRef.GetStallSpawnCFrame(plot.Model, horseData.StallIndex)
		end
	else
		spawnCFrame = plotServiceRef.GetStallSpawnCFrame(plot.Model, horseData.StallIndex)
	end

	local model = HorseBuilder.BuildHorse(horseData, player.UserId, spawnCFrame)
	if not model then
		return nil
	end

	HorseBuilder.SyncAttributes(model, horseData)
	HorseBuilder.ApplyTack(model, horseData.Tack)
	HorseBuilder.ApplyCareVisuals(model, horseData.Stats)
	HorseBuilder.UpdateOverhead(model, horseData)

	local initialAnim = if horseData.Location == "paddock" then "Graze" else "Idle"
	model:SetAttribute("AnimState", initialAnim)
	model:SetAttribute("Whistled", false)

	horseModels[horseData.Id] = model

	local ids = playerHorseIds[player.UserId]
	if not ids then
		ids = {}
		playerHorseIds[player.UserId] = ids
	end
	if not table.find(ids, horseData.Id) then
		table.insert(ids, horseData.Id)
	end

	if horseData.Location == "paddock" then
		resetWanderState(horseData.Id, player.UserId, "Graze")
	else
		wanderStates[horseData.Id] = nil
	end

	plotServiceRef.UpdateStallNameplate(
		plot.Model,
		horseData.StallIndex,
		formatStallPlateText(horseData)
	)

	return model
end

function HorseService.PauseWander(horseId: string)
	wanderStates[horseId] = nil
	local model = HorseService.GetHorseModel(horseId)
	if model then
		model:SetAttribute("Whistled", true)
	end
end

function HorseService.SpawnPlayerHorses(player: Player)
	if not dataServiceRef then
		return
	end
	local data = dataServiceRef.GetData(player)
	if not data then
		return
	end

	HorseService.DespawnPlayerHorses(player)
	playerHorseIds[player.UserId] = {}

	for _, horseData in data.Horses do
		HorseService.SpawnSingleHorse(player, horseData)
	end
end

function HorseService.DespawnPlayerHorses(player: Player)
	local ids = playerHorseIds[player.UserId]
	if ids then
		for _, horseId in ids do
			wanderStates[horseId] = nil
			tempAnims[horseId] = nil
			local model = horseModels[horseId]
			if model then
				model:Destroy()
				horseModels[horseId] = nil
			end
		end
	end
	playerHorseIds[player.UserId] = nil
end

local function handleClaimStarter(player: Player, arg1: any, arg2: any)
	local userId = player.UserId
	if claimingStarter[userId] then
		return
	end
	if not limiter:Check(userId, "ClaimStarter", 2, 5) then
		return
	end
	local data = dataServiceRef.GetData(player)
	if not data then
		return
	end
	if data.HasClaimedStarter then
		dataServiceRef.Notify(player, "You've already claimed your starter horse!", "warning")
		return
	end

	local presetId: any = nil
	local rawName: any = nil
	if type(arg1) == "table" then
		presetId = arg1.PresetId
		rawName = arg1.Name
	else
		presetId = arg1
		rawName = arg2
	end

	if type(presetId) ~= "string" then
		dataServiceRef.Notify(player, "Please choose a starter horse first.", "error")
		return
	end

	local preset = HorseCatalog.StarterPresetsById[presetId]
	if not preset then
		dataServiceRef.Notify(player, "That starter horse option wasn't found.", "error")
		return
	end

	local hasFree, initialStallIndex = EconomyLogic.HasFreeStall(data)
	if not hasFree or not initialStallIndex then
		dataServiceRef.Notify(player, "No empty stall is available right now.", "error")
		return
	end

	claimingStarter[userId] = true
	local ok, err = pcall(function()
		local horseName = HorseService.FilterHorseName(player, rawName, preset.Name)

		-- Revalidate session and starter eligibility after async TextService yield
		local currentData = dataServiceRef.GetData(player)
		if currentData ~= data then
			return
		end
		if currentData.HasClaimedStarter then
			dataServiceRef.Notify(player, "You've already claimed your starter horse!", "warning")
			return
		end
		local stillFree, stallIndex = EconomyLogic.HasFreeStall(currentData)
		if not stillFree or not stallIndex then
			dataServiceRef.Notify(player, "No empty stall is available right now.", "error")
			return
		end

		local horseId = HttpService:GenerateGUID(false)
		local horseRecord = EconomyLogic.CreateHorseRecord(
			horseId,
			horseName,
			preset.BreedId,
			preset.CoatId,
			preset.MarkingId,
			preset.ManeId,
			stallIndex,
			os.time()
		)

		table.insert(currentData.Horses, horseRecord)
		currentData.HasClaimedStarter = true
		currentData.ActiveHorseId = horseRecord.Id
		dataServiceRef.MarkDirty(player)

		HorseService.SpawnSingleHorse(player, horseRecord)
		dataServiceRef.SyncClient(player)
		dataServiceRef.Notify(
			player,
			string.format("Welcome to Seraphina's Stable! Meet %s!", horseRecord.Name),
			"success"
		)
	end)
	claimingStarter[userId] = nil
	if not ok then
		warn(
			"[HorseService] ClaimStarter failed for UserId "
				.. tostring(userId)
				.. ": "
				.. tostring(err)
		)
	end
end

local function handleRenameHorse(player: Player, payload: any)
	if not limiter:Check(player.UserId, "RenameHorse", 3, 15) then
		dataServiceRef.Notify(player, "Please wait a moment before renaming again.", "info")
		return
	end
	if type(payload) ~= "table" then
		return
	end
	local horseId = payload.HorseId
	if type(horseId) ~= "string" then
		return
	end

	local horse = HorseService.GetHorseData(player, horseId)
	if not horse then
		dataServiceRef.Notify(player, "Horse not found in your stable.", "error")
		return
	end

	local newName = HorseService.FilterHorseName(player, payload.Name, horse.Name)

	-- Re-fetch after async TextService yield in case player disconnected or session changed
	local currentHorse = HorseService.GetHorseData(player, horseId)
	if not currentHorse then
		return
	end
	currentHorse.Name = newName
	dataServiceRef.MarkDirty(player)

	local model = HorseService.GetHorseModel(horseId)
	if model then
		HorseBuilder.SyncAttributes(model, currentHorse)
		HorseBuilder.UpdateOverhead(model, currentHorse)
	end

	local plot = plotServiceRef.GetPlayerPlot(player)
	if plot and plot.Model then
		plotServiceRef.UpdateStallNameplate(
			plot.Model,
			currentHorse.StallIndex,
			formatStallPlateText(currentHorse)
		)
	end

	dataServiceRef.SyncClient(player)
	dataServiceRef.Notify(player, string.format("Renamed your horse to %s!", newName), "success")
end

local function handleSetHorseLocation(player: Player, payload: any)
	if not limiter:Check(player.UserId, "SetHorseLocation", 6, 5) then
		return
	end
	if type(payload) ~= "table" then
		return
	end
	local horseId = payload.HorseId
	local targetLocation = payload.Location
	if type(horseId) ~= "string" or (targetLocation ~= "stall" and targetLocation ~= "paddock") then
		return
	end

	local horse = HorseService.GetHorseData(player, horseId)
	if not horse then
		dataServiceRef.Notify(player, "Horse not found in your stable.", "error")
		return
	end

	local model = HorseService.GetHorseModel(horseId)
	if model then
		local riderUserId = model:GetAttribute("RiderUserId")
		if
			(riderUserId and riderUserId ~= 0)
			or (ridingServiceRef and ridingServiceRef.GetMountedHorseId(player) == horseId)
		then
			dataServiceRef.Notify(
				player,
				"Dismount " .. horse.Name .. " before moving them.",
				"warning"
			)
			return
		end
	end

	horse.Location = targetLocation :: HorseLocation
	dataServiceRef.MarkDirty(player)
	tempAnims[horseId] = nil

	local plot = plotServiceRef.GetPlayerPlot(player)
	if plot and plot.Model then
		if model then
			local root = model.PrimaryPart
			local halfH = 0
			if root then
				root.Anchored = true
				halfH = root.Size.Y * 0.5
			end
			model:SetAttribute("Whistled", false)
			if targetLocation == "paddock" then
				local waypoints = plotServiceRef.GetPaddockWaypoints(plot.Model)
				local point = pickPaddockPoint(waypoints)
				if point then
					local angle = rng:NextNumber(0, math.pi * 2)
					model:PivotTo(
						CFrame.new(point.X, point.Y + halfH, point.Z) * CFrame.Angles(0, angle, 0)
					)
				end
				model:SetAttribute("AnimState", "Graze")
				resetWanderState(horseId, player.UserId, "Graze")
			else
				local stallCF = plotServiceRef.GetStallSpawnCFrame(plot.Model, horse.StallIndex)
				model:PivotTo(stallCF * CFrame.new(0, halfH, 0))
				model:SetAttribute("AnimState", "Idle")
				wanderStates[horseId] = nil
			end
			HorseBuilder.SyncAttributes(model, horse)
		end

		plotServiceRef.UpdateStallNameplate(
			plot.Model,
			horse.StallIndex,
			formatStallPlateText(horse)
		)
	end

	dataServiceRef.SyncClient(player)
	local whereText = if targetLocation == "paddock"
		then "the paddock"
		else "Stall " .. tostring(horse.StallIndex)
	dataServiceRef.Notify(
		player,
		string.format("%s is now relaxing in %s.", horse.Name, whereText),
		"info"
	)
end

function HorseService.Init(
	remotes: RemoteMap,
	dataService: any,
	plotService: any,
	ridingService: any
)
	remotesRef = remotes
	dataServiceRef = dataService
	plotServiceRef = plotService
	ridingServiceRef = ridingService

	remotes.ClaimStarter.OnServerEvent:Connect(handleClaimStarter)
	remotes.RenameHorse.OnServerEvent:Connect(handleRenameHorse)
	remotes.SetHorseLocation.OnServerEvent:Connect(handleSetHorseLocation)

	populateAdoptionPreviews()
	startLoops()

	Players.PlayerRemoving:Connect(function(player: Player)
		claimingStarter[player.UserId] = nil
		limiter:ClearPlayer(player.UserId)
	end)

	local _ = remotesRef
end

return HorseService
