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

type LeadState = {
	Player: Player,
	UserId: number,
	HorseId: string,
	Beam: Beam?,
	HandAttachment: Attachment?,
	DiedConn: RBXScriptConnection?,
	CharRemovingConn: RBXScriptConnection?,
}

local WANDER_SPEED = 4.6
local WANDER_ARRIVE_DIST = 1.25
local LEAD_START_RANGE = 24
local LEAD_FOLLOW_DIST = 6.2
local LEAD_STOP_DIST = 5.6
local LEAD_WALK_SPEED = 11.5
local LEAD_TROT_SPEED = 19.5
local LEAD_BREAK_DIST = 65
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
local ledByPlayer: { [number]: LeadState } = {}
local leaderByHorse: { [string]: number } = {}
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
	local ok, hit = pcall(function()
		return Workspace:Raycast(origin, Vector3.new(0, -40, 0), params)
	end)
	if ok and hit then
		return hit.Position.Y
	end
	return fallbackY
end

local function getCharacterLeadParts(player: Player): (Model?, Humanoid?, BasePart?, BasePart?)
	local character = player.Character
	if not character then
		return nil, nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	local hand = character:FindFirstChild("RightHand")
		or character:FindFirstChild("Right Arm")
		or root
	if humanoid and root and root:IsA("BasePart") and hand and hand:IsA("BasePart") then
		return character, humanoid, root, hand
	end
	return character, humanoid, nil, nil
end

local function getOrCreateHorseLeadAttachment(model: Model): Attachment?
	local muzzle = model:FindFirstChild("Muzzle", true)
	if muzzle and muzzle:IsA("BasePart") then
		local existing = muzzle:FindFirstChild("LeadAttachment")
		if existing and existing:IsA("Attachment") then
			return existing
		end
	end

	local existingAny = model:FindFirstChild("LeadAttachment", true)
	if existingAny and existingAny:IsA("Attachment") then
		return existingAny
	end

	local anchorPart: BasePart? = nil
	if muzzle and muzzle:IsA("BasePart") then
		anchorPart = muzzle
	else
		local head = model:FindFirstChild("Head", true)
		if head and head:IsA("BasePart") then
			anchorPart = head
		else
			anchorPart = model.PrimaryPart
		end
	end
	if not anchorPart then
		return nil
	end

	local att = Instance.new("Attachment")
	att.Name = "LeadAttachment"
	att.Position = Vector3.new(0, -0.25, -0.35)
	att.Axis = Vector3.new(0, -1, 0)
	att.Parent = anchorPart
	return att
end

local function attachLeadRope(handPart: BasePart, model: Model): (Beam?, Attachment?)
	local staleHandAtt = handPart:FindFirstChild("LeadHandAttachment")
	if staleHandAtt then
		staleHandAtt:Destroy()
	end
	local staleBeam = model:FindFirstChild("LeadRopeBeam")
	if staleBeam then
		staleBeam:Destroy()
	end

	local horseAtt = getOrCreateHorseLeadAttachment(model)
	if not horseAtt then
		return nil, nil
	end

	local handAtt = Instance.new("Attachment")
	handAtt.Name = "LeadHandAttachment"
	handAtt.Position = if handPart.Name == "RightHand"
		then Vector3.new(0, -0.35, 0)
		elseif handPart.Name == "Right Arm" then Vector3.new(0, -0.95, 0)
		else Vector3.new(0.9, -0.2, -0.4)
	handAtt.Axis = Vector3.new(0, -1, 0)
	handAtt.Parent = handPart

	local beam = Instance.new("Beam")
	beam.Name = "LeadRopeBeam"
	beam.Attachment0 = handAtt
	beam.Attachment1 = horseAtt
	beam.Color = ColorSequence.new(Color3.fromRGB(224, 184, 118), Color3.fromRGB(186, 134, 76))
	beam.Width0 = 0.14
	beam.Width1 = 0.14
	beam.Segments = 14
	beam.CurveSize0 = 1.1
	beam.CurveSize1 = 1.1
	beam.FaceCamera = true
	beam.LightEmission = 0.08
	beam.Transparency = NumberSequence.new(0)
	beam.Parent = model

	return beam, handAtt
end

local function destroyLeadEntry(entry: LeadState)
	if entry.DiedConn then
		entry.DiedConn:Disconnect()
		entry.DiedConn = nil
	end
	if entry.CharRemovingConn then
		entry.CharRemovingConn:Disconnect()
		entry.CharRemovingConn = nil
	end
	if entry.Beam then
		entry.Beam:Destroy()
		entry.Beam = nil
	end
	if entry.HandAttachment then
		entry.HandAttachment:Destroy()
		entry.HandAttachment = nil
	end
	if ledByPlayer[entry.UserId] == entry then
		ledByPlayer[entry.UserId] = nil
	end
	if leaderByHorse[entry.HorseId] == entry.UserId then
		leaderByHorse[entry.HorseId] = nil
	end

	local model = horseModels[entry.HorseId]
	if model and model.Parent then
		model:SetAttribute("LeaderUserId", 0)
		local riderUserId = model:GetAttribute("RiderUserId")
		if (not riderUserId or riderUserId == 0) and not wanderStates[entry.HorseId] then
			model:SetAttribute("AnimState", "Idle")
		end
	end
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

		-- Server-driven lead rope follow loop
		local leadSnapshot: { LeadState } = {}
		for _, lead in ledByPlayer do
			table.insert(leadSnapshot, lead)
		end
		for _, lead in leadSnapshot do
			if ledByPlayer[lead.UserId] ~= lead then
				continue
			end

			local model = horseModels[lead.HorseId]
			local root = if model and model.Parent then model.PrimaryPart else nil
			local riderUserId = if model and model.Parent
				then model:GetAttribute("RiderUserId")
				else nil
			local _, humanoid, charRoot = getCharacterLeadParts(lead.Player)

			if
				not model
				or not model.Parent
				or not root
				or not root.Anchored
				or (riderUserId and riderUserId ~= 0)
				or not humanoid
				or humanoid.Health <= 0
				or not charRoot
			then
				HorseService.StopLeading(lead.Player, true)
				continue
			end

			local currentPos = root.CFrame.Position
			local charPos = charRoot.CFrame.Position
			local flatOffset = Vector3.new(charPos.X - currentPos.X, 0, charPos.Z - currentPos.Z)
			local dist = flatOffset.Magnitude

			if dist > LEAD_BREAK_DIST then
				HorseService.StopLeading(lead.Player, true)
				if dataServiceRef then
					dataServiceRef.Notify(
						lead.Player,
						"Your lead rope slipped off—walk closer or whistle your horse!",
						"warning"
					)
				end
				continue
			end

			if dist > LEAD_FOLLOW_DIST then
				local speed = if dist > 13 then LEAD_TROT_SPEED else LEAD_WALK_SPEED
				local anim = if dist > 13 then "Trot" else "Walk"
				local dir = flatOffset / dist
				local moveDist = math.min(speed * stepDt, math.max(0, dist - LEAD_STOP_DIST))
				local nextXZ = currentPos + dir * moveDist
				local groundY = raycastGroundY(nextXZ, charPos.Y - 3)
				local halfH = root.Size.Y * 0.5
				local nextPos = Vector3.new(nextXZ.X, groundY + halfH, nextXZ.Z)

				local currentLook = root.CFrame.LookVector
				local flatLook = Vector3.new(currentLook.X, 0, currentLook.Z)
				local blendedDir = dir
				if flatLook.Magnitude > 0.01 then
					blendedDir = flatLook.Unit:Lerp(dir, math.min(1, stepDt * 7))
					if blendedDir.Magnitude > 0.01 then
						blendedDir = blendedDir.Unit
					else
						blendedDir = dir
					end
				end

				model:PivotTo(CFrame.lookAt(nextPos, nextPos + blendedDir))
				if model:GetAttribute("AnimState") ~= anim then
					model:SetAttribute("AnimState", anim)
				end
			elseif model:GetAttribute("AnimState") ~= "Idle" then
				model:SetAttribute("AnimState", "Idle")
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
				or leaderByHorse[horseId] ~= nil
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

				local currentPos = root.CFrame.Position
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
	model:SetAttribute("LeaderUserId", 0)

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

function HorseService.GetLedHorseId(player: Player): string?
	local entry = ledByPlayer[player.UserId]
	return if entry then entry.HorseId else nil
end

function HorseService.StopLeading(player: Player, silent: boolean?): boolean
	local entry = ledByPlayer[player.UserId]
	if not entry then
		return false
	end

	local horseName = "your horse"
	local horse = HorseService.GetHorseData(player, entry.HorseId)
	if horse then
		horseName = horse.Name
	end

	destroyLeadEntry(entry)

	if dataServiceRef then
		dataServiceRef.SyncClient(player)
		if not silent then
			dataServiceRef.Notify(
				player,
				"You released " .. horseName .. " from the lead rope.",
				"info"
			)
		end
	end
	return true
end

function HorseService.StopLeadingHorse(horseId: string, silent: boolean?): boolean
	local leaderUserId = leaderByHorse[horseId]
	if not leaderUserId then
		return false
	end
	local entry = ledByPlayer[leaderUserId]
	if not entry then
		leaderByHorse[horseId] = nil
		return false
	end
	return HorseService.StopLeading(entry.Player, silent)
end

function HorseService.MoveLedHorseNear(player: Player, targetCF: CFrame)
	local entry = ledByPlayer[player.UserId]
	if not entry then
		return
	end
	local model = HorseService.GetHorseModel(entry.HorseId)
	if not model or not model.PrimaryPart then
		return
	end

	local flatLook = Vector3.new(targetCF.LookVector.X, 0, targetCF.LookVector.Z)
	if flatLook.Magnitude < 0.01 then
		flatLook = Vector3.new(0, 0, -1)
	else
		flatLook = flatLook.Unit
	end

	local besidePos = targetCF.Position - flatLook * 5.5
	local groundY = raycastGroundY(besidePos, targetCF.Position.Y)
	local halfH = model.PrimaryPart.Size.Y * 0.5
	local pivotPos = Vector3.new(besidePos.X, groundY + halfH, besidePos.Z)
	local facePos = Vector3.new(targetCF.Position.X, pivotPos.Y, targetCF.Position.Z)

	model.PrimaryPart.Anchored = true
	model.PrimaryPart.AssemblyLinearVelocity = Vector3.zero
	model.PrimaryPart.AssemblyAngularVelocity = Vector3.zero
	if (facePos - pivotPos).Magnitude > 0.1 then
		model:PivotTo(CFrame.lookAt(pivotPos, facePos))
	else
		model:PivotTo(CFrame.lookAt(pivotPos, pivotPos + flatLook))
	end
	model:SetAttribute("AnimState", "Idle")
end

function HorseService.ReturnHorseToStall(player: Player, horseId: string): boolean
	local horse = HorseService.GetHorseData(player, horseId)
	if not horse then
		if dataServiceRef then
			dataServiceRef.Notify(player, "Horse not found in your stable.", "error")
		end
		return false
	end

	if ridingServiceRef and ridingServiceRef.GetMountedHorseId(player) == horseId then
		ridingServiceRef.ForceDismount(player)
	end

	local model = HorseService.GetHorseModel(horseId)
	if model then
		local riderUserId = model:GetAttribute("RiderUserId")
		if riderUserId and riderUserId ~= 0 and riderUserId ~= player.UserId then
			if dataServiceRef then
				dataServiceRef.Notify(
					player,
					horse.Name .. " is currently being ridden.",
					"warning"
				)
			end
			return false
		end
	end

	HorseService.StopLeadingHorse(horseId, true)

	horse.Location = "stall"
	if dataServiceRef then
		dataServiceRef.MarkDirty(player)
	end
	tempAnims[horseId] = nil
	wanderStates[horseId] = nil

	local plot = plotServiceRef and plotServiceRef.GetPlayerPlot(player)
	if plot and plot.Model then
		if model then
			local root = model.PrimaryPart
			local halfH = 0
			if root then
				root.Anchored = true
				halfH = root.Size.Y * 0.5
			end
			local stallCF = plotServiceRef.GetStallSpawnCFrame(plot.Model, horse.StallIndex)
			model:PivotTo(stallCF * CFrame.new(0, halfH, 0))
			model:SetAttribute("Whistled", false)
			model:SetAttribute("LeaderUserId", 0)
			model:SetAttribute("AnimState", "Idle")
			HorseBuilder.SyncAttributes(model, horse)
		end

		plotServiceRef.UpdateStallNameplate(
			plot.Model,
			horse.StallIndex,
			formatStallPlateText(horse)
		)
	end

	if dataServiceRef then
		dataServiceRef.SyncClient(player)
		dataServiceRef.Notify(
			player,
			string.format("%s is safely back in Stall %d!", horse.Name, horse.StallIndex),
			"success"
		)
	end
	return true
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
	HorseService.StopLeading(player, true)
	local ids = playerHorseIds[player.UserId]
	if ids then
		for _, horseId in ids do
			HorseService.StopLeadingHorse(horseId, true)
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

	HorseService.StopLeadingHorse(horseId, true)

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

local function handleToggleLeadHorse(player: Player, payload: any)
	local userId = player.UserId
	if not limiter:Check(userId, "ToggleLeadHorse", 6, 4) then
		return
	end

	local requestedId: string? = nil
	if type(payload) == "table" and type(payload.HorseId) == "string" and payload.HorseId ~= "" then
		requestedId = payload.HorseId
	end

	local existingLead = ledByPlayer[userId]
	if not requestedId or (existingLead and existingLead.HorseId == requestedId) then
		HorseService.StopLeading(player, false)
		return
	end

	if ridingServiceRef and ridingServiceRef.GetMountedHorseId(player) ~= nil then
		dataServiceRef.Notify(player, "Dismount first to lead a horse!", "warning")
		return
	end

	local horse = HorseService.GetHorseData(player, requestedId)
	if not horse then
		dataServiceRef.Notify(player, "You can only lead your own horses!", "warning")
		return
	end

	local model = HorseService.GetHorseModel(requestedId)
	local horseRoot = if model then model.PrimaryPart else nil
	if not model or not horseRoot then
		dataServiceRef.Notify(player, "That horse isn't spawned right now.", "error")
		return
	end

	local riderUserId = model:GetAttribute("RiderUserId")
	if riderUserId and riderUserId ~= 0 then
		dataServiceRef.Notify(player, horse.Name .. " already has a rider.", "warning")
		return
	end

	local _, humanoid, charRoot, handPart = getCharacterLeadParts(player)
	if not humanoid or humanoid.Health <= 0 or not charRoot or not handPart then
		return
	end

	if (charRoot.CFrame.Position - horseRoot.CFrame.Position).Magnitude > LEAD_START_RANGE then
		dataServiceRef.Notify(
			player,
			"Walk a little closer to lead " .. horse.Name .. "!",
			"warning"
		)
		return
	end

	-- Release any previously led horse or other leader cleanly
	if existingLead then
		HorseService.StopLeading(player, true)
	end
	if leaderByHorse[requestedId] and leaderByHorse[requestedId] ~= userId then
		HorseService.StopLeadingHorse(requestedId, true)
	end

	wanderStates[requestedId] = nil
	tempAnims[requestedId] = nil
	horseRoot.Anchored = true
	model:SetAttribute("Whistled", true)
	model:SetAttribute("LeaderUserId", userId)
	model:SetAttribute("AnimState", "Idle")

	local beam, handAtt = attachLeadRope(handPart, model)

	local entry: LeadState = {
		Player = player,
		UserId = userId,
		HorseId = requestedId,
		Beam = beam,
		HandAttachment = handAtt,
		DiedConn = nil,
		CharRemovingConn = nil,
	}
	local okDied, diedSignal = pcall(function()
		return humanoid.Died
	end)
	if okDied and diedSignal then
		entry.DiedConn = diedSignal:Connect(function()
			HorseService.StopLeading(player, true)
		end)
	end
	local charRemovingSignal = player.CharacterRemoving
	if charRemovingSignal then
		entry.CharRemovingConn = charRemovingSignal:Connect(function()
			HorseService.StopLeading(player, true)
		end)
	end

	ledByPlayer[userId] = entry
	leaderByHorse[requestedId] = userId

	local data = dataServiceRef.GetData(player)
	if data and data.ActiveHorseId ~= requestedId then
		data.ActiveHorseId = requestedId
		dataServiceRef.MarkDirty(player)
	end

	dataServiceRef.SyncClient(player)
	dataServiceRef.Notify(
		player,
		string.format("Now leading %s! Walk around and they'll follow.", horse.Name),
		"success"
	)
end

local function handleReturnHorseToStall(player: Player, payload: any)
	if not limiter:Check(player.UserId, "ReturnHorseToStall", 6, 5) then
		return
	end
	if type(payload) ~= "table" or type(payload.HorseId) ~= "string" then
		return
	end
	HorseService.ReturnHorseToStall(player, payload.HorseId)
end

local removingConnected = false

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
	remotes.ToggleLeadHorse.OnServerEvent:Connect(handleToggleLeadHorse)
	remotes.ReturnHorseToStall.OnServerEvent:Connect(handleReturnHorseToStall)

	populateAdoptionPreviews()
	startLoops()

	if not removingConnected then
		removingConnected = true
		Players.PlayerRemoving:Connect(function(player: Player)
			HorseService.StopLeading(player, true)
			claimingStarter[player.UserId] = nil
			limiter:ClearPlayer(player.UserId)
		end)
	end

	local _ = remotesRef
end

return HorseService
