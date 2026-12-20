--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local RateLimiter = require(ReplicatedStorage.Shared.RateLimiter)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

type RemoteMap = Remotes.RemoteMap

type RiderConnections = {
	Seated: RBXScriptConnection?,
	Died: RBXScriptConnection?,
	CharacterRemoving: RBXScriptConnection?,
}

local MOUNT_RANGE = 26
local MAX_HORIZONTAL_SPEED = 130
local ALLOWED_ANIM_STATES: { [string]: boolean } = {
	Idle = true,
	Walk = true,
	Trot = true,
	Gallop = true,
	Jump = true,
	Glide = true,
}

local RidingService = {}

local remotesRef: RemoteMap? = nil
local dataServiceRef: any = nil
local horseServiceRef: any = nil
local plotServiceRef: any = nil

local mountedByPlayer: { [number]: string } = {}
local riderByHorse: { [string]: number } = {}
local riderConns: { [number]: RiderConnections } = {}
local limiter = RateLimiter.New()
local sanityLoopStarted = false

local function getCharacterParts(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and root:IsA("BasePart") then
		return character, humanoid, root
	end
	return character, humanoid, nil
end

local function raycastGround(position: Vector3, extraIgnore: { Instance }?): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}

	local horsesFolder = Workspace:FindFirstChild("Horses")
	if horsesFolder then
		table.insert(ignore, horsesFolder)
	end
	local fxFolder = Workspace:FindFirstChild("FX")
	if fxFolder then
		table.insert(ignore, fxFolder)
	end
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	if extraIgnore then
		for _, inst in extraIgnore do
			table.insert(ignore, inst)
		end
	end
	params.FilterDescendantsInstances = ignore

	local origin = Vector3.new(position.X, position.Y + 8, position.Z)
	local hit = Workspace:Raycast(origin, Vector3.new(0, -60, 0), params)
	if hit then
		return hit.Position
	end
	return position
end

local function clearRiderConnections(userId: number)
	local conns = riderConns[userId]
	if conns then
		if conns.Seated then
			conns.Seated:Disconnect()
		end
		if conns.Died then
			conns.Died:Disconnect()
		end
		if conns.CharacterRemoving then
			conns.CharacterRemoving:Disconnect()
		end
		riderConns[userId] = nil
	end
end

local function setHorseMovers(root: BasePart, enabled: boolean, orientCFrame: CFrame?)
	local ridingVelocity = root:FindFirstChild("RidingVelocity")
	if ridingVelocity and ridingVelocity:IsA("LinearVelocity") then
		ridingVelocity.PlaneVelocity = Vector2.zero
		ridingVelocity.Enabled = enabled
	end

	local ridingOrientation = root:FindFirstChild("RidingOrientation")
	if ridingOrientation and ridingOrientation:IsA("AlignOrientation") then
		if orientCFrame then
			ridingOrientation.CFrame = orientCFrame
		end
		ridingOrientation.Enabled = enabled
	end
end

local function zeroPhysics(root: BasePart)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
end

local dismountListeners: { (player: Player) -> () } = {}

function RidingService.OnDismount(cb: (player: Player) -> ())
	table.insert(dismountListeners, cb)
end

function RidingService.GetMountedHorseId(player: Player): string?
	return mountedByPlayer[player.UserId]
end

function RidingService.TeleportMountedHorseTo(player: Player, targetCF: CFrame): boolean
	local mountedHorseId = mountedByPlayer[player.UserId]
	if not mountedHorseId then
		return false
	end
	local model = horseServiceRef and horseServiceRef.GetHorseModel(mountedHorseId)
	if not model or not model.PrimaryPart then
		return false
	end

	local halfH = model.PrimaryPart.Size.Y * 0.5
	local groundPos = raycastGround(targetCF.Position, nil)
	local flatLook = Vector3.new(targetCF.LookVector.X, 0, targetCF.LookVector.Z)
	if flatLook.Magnitude < 0.01 then
		flatLook = Vector3.new(0, 0, -1)
	else
		flatLook = flatLook.Unit
	end
	local pivotPos = Vector3.new(groundPos.X, groundPos.Y + halfH, groundPos.Z)
	local finalCF = CFrame.lookAt(pivotPos, pivotPos + flatLook)

	zeroPhysics(model.PrimaryPart)
	model:PivotTo(finalCF)
	local orient = model.PrimaryPart:FindFirstChild("RidingOrientation")
	if orient and orient:IsA("AlignOrientation") then
		orient.CFrame = finalCF
	end
	local vel = model.PrimaryPart:FindFirstChild("RidingVelocity")
	if vel and vel:IsA("LinearVelocity") then
		vel.PlaneVelocity = Vector2.zero
	end
	return true
end

function RidingService.ForceDismount(player: Player)
	local userId = player.UserId
	local horseId = mountedByPlayer[userId]
	clearRiderConnections(userId)

	if not horseId then
		return
	end

	mountedByPlayer[userId] = nil
	if riderByHorse[horseId] == userId then
		riderByHorse[horseId] = nil
	end

	for _, cb in dismountListeners do
		pcall(cb, player)
	end

	local _, humanoid, charRoot = getCharacterParts(player)
	local model = horseServiceRef and horseServiceRef.GetHorseModel(horseId)
	local safeExitCFrame: CFrame? = nil

	if model then
		local root = model.PrimaryPart
		local seat = model:FindFirstChild("RiderSeat", true)
		if seat and seat:IsA("Seat") then
			local weld = seat:FindFirstChild("SeatWeld")
			if weld then
				weld:Destroy()
			end
		end

		if humanoid and humanoid.Parent then
			humanoid.Sit = false
		end

		if root then
			setHorseMovers(root, false, nil)
			zeroPhysics(root)

			pcall(function()
				root:SetNetworkOwner(nil)
			end)

			local currentCF = root.CFrame
			local flatLook = Vector3.new(currentCF.LookVector.X, 0, currentCF.LookVector.Z)
			if flatLook.Magnitude < 0.01 then
				flatLook = Vector3.new(0, 0, -1)
			else
				flatLook = flatLook.Unit
			end

			local groundPos = raycastGround(currentCF.Position, nil)
			local halfH = root.Size.Y * 0.5
			local snappedPos = Vector3.new(groundPos.X, groundPos.Y + halfH, groundPos.Z)
			local snappedCF = CFrame.lookAt(snappedPos, snappedPos + flatLook)

			local rightVec = snappedCF.RightVector
			local exitPos = raycastGround(groundPos + rightVec * 4.5, nil) + Vector3.new(0, 3, 0)
			safeExitCFrame = CFrame.lookAt(exitPos, exitPos + flatLook)

			model:PivotTo(snappedCF)
			root.Anchored = true
		end

		model:SetAttribute("RiderUserId", 0)
		local location = model:GetAttribute("Location")
		model:SetAttribute("AnimState", if location == "paddock" then "Graze" else "Idle")
	elseif humanoid and humanoid.Parent then
		humanoid.Sit = false
	end

	if safeExitCFrame and charRoot and humanoid and humanoid.Health > 0 then
		charRoot.AssemblyLinearVelocity = Vector3.zero
		charRoot.CFrame = safeExitCFrame
	end

	if dataServiceRef then
		dataServiceRef.SyncClient(player)
	end
end

local function handleMountHorse(player: Player, payload: any)
	if not limiter:Check(player.UserId, "MountHorse", 4, 4) then
		return
	end
	if type(payload) ~= "table" then
		return
	end
	local horseId = payload.HorseId
	if type(horseId) ~= "string" then
		return
	end

	local data = dataServiceRef.GetData(player)
	local horse = horseServiceRef.GetHorseData(player, horseId)
	if not data or not horse then
		dataServiceRef.Notify(player, "You can only ride your own horses!", "warning")
		return
	end

	local model = horseServiceRef.GetHorseModel(horseId)
	if not model or not model.PrimaryPart then
		dataServiceRef.Notify(player, "That horse isn't spawned right now.", "error")
		return
	end

	local character, humanoid, charRoot = getCharacterParts(player)
	if not character or not humanoid or not charRoot or humanoid.Health <= 0 then
		return
	end

	local horseRoot = model.PrimaryPart
	if (charRoot.Position - horseRoot.Position).Magnitude > MOUNT_RANGE then
		dataServiceRef.Notify(
			player,
			"Walk a little closer to mount " .. horse.Name .. "!",
			"warning"
		)
		return
	end

	local existingRider = riderByHorse[horseId]
	if existingRider and existingRider ~= player.UserId then
		dataServiceRef.Notify(player, horse.Name .. " already has a rider.", "warning")
		return
	end

	-- Dismount previous horse if riding a different one
	if mountedByPlayer[player.UserId] and mountedByPlayer[player.UserId] ~= horseId then
		RidingService.ForceDismount(player)
	end
	if mountedByPlayer[player.UserId] == horseId then
		return
	end

	local seat = model:FindFirstChild("RiderSeat", true)
	if not seat or not seat:IsA("Seat") then
		dataServiceRef.Notify(player, "This horse doesn't have a saddle seat ready.", "error")
		return
	end

	if horseServiceRef and horseServiceRef.StopLeading then
		horseServiceRef.StopLeading(player, true)
	end

	if data.ActiveHorseId ~= horseId then
		data.ActiveHorseId = horseId
		dataServiceRef.MarkDirty(player)
	end
	mountedByPlayer[player.UserId] = horseId
	riderByHorse[horseId] = player.UserId

	model:SetAttribute("RiderUserId", player.UserId)
	model:SetAttribute("AnimState", "Idle")

	horseRoot.Anchored = false
	zeroPhysics(horseRoot)
	setHorseMovers(horseRoot, true, horseRoot.CFrame)

	seat:Sit(humanoid)

	pcall(function()
		horseRoot:SetNetworkOwner(player)
	end)

	clearRiderConnections(player.UserId)
	local conns: RiderConnections = {}
	conns.Seated = humanoid.Seated:Connect(function(active: boolean)
		if not active and mountedByPlayer[player.UserId] == horseId then
			task.defer(function()
				if mountedByPlayer[player.UserId] == horseId and humanoid.SeatPart ~= seat then
					RidingService.ForceDismount(player)
				end
			end)
		end
	end)
	conns.Died = humanoid.Died:Connect(function()
		RidingService.ForceDismount(player)
	end)
	conns.CharacterRemoving = player.CharacterRemoving:Connect(function()
		RidingService.ForceDismount(player)
	end)
	riderConns[player.UserId] = conns

	dataServiceRef.SyncClient(player)
end

local function handleDismountHorse(player: Player)
	if not limiter:Check(player.UserId, "DismountHorse", 4, 4) then
		return
	end
	RidingService.ForceDismount(player)
end

local function handleWhistleHorse(player: Player, payload: any)
	if not limiter:Check(player.UserId, "WhistleHorse", 1, 2) then
		dataServiceRef.Notify(player, "Give your horse a second!", "info")
		return
	end
	local data = dataServiceRef.GetData(player)
	if not data or #data.Horses == 0 then
		dataServiceRef.Notify(player, "Claim your starter horse first!", "warning")
		return
	end

	local requestedId: string? = nil
	if type(payload) == "table" and type(payload.HorseId) == "string" then
		requestedId = payload.HorseId
	end

	local targetHorse = nil
	if requestedId then
		targetHorse = horseServiceRef.GetHorseData(player, requestedId)
	end
	if not targetHorse and data.ActiveHorseId then
		targetHorse = horseServiceRef.GetHorseData(player, data.ActiveHorseId)
	end
	if not targetHorse then
		targetHorse = data.Horses[1]
	end
	if not targetHorse then
		return
	end

	if riderByHorse[targetHorse.Id] then
		if riderByHorse[targetHorse.Id] == player.UserId then
			dataServiceRef.Notify(
				player,
				"You're already riding " .. targetHorse.Name .. "!",
				"info"
			)
		else
			dataServiceRef.Notify(
				player,
				targetHorse.Name .. " is currently being ridden.",
				"warning"
			)
		end
		return
	end

	if
		horseServiceRef
		and horseServiceRef.GetLedHorseId
		and horseServiceRef.GetLedHorseId(player) == targetHorse.Id
	then
		dataServiceRef.Notify(
			player,
			targetHorse.Name .. " is already walking right beside you!",
			"info"
		)
		return
	end
	if horseServiceRef and horseServiceRef.StopLeadingHorse then
		horseServiceRef.StopLeadingHorse(targetHorse.Id, true)
	end

	local _, _, charRoot = getCharacterParts(player)
	if not charRoot then
		return
	end

	local model = horseServiceRef.GetHorseModel(targetHorse.Id)
	if not model or not model.PrimaryPart then
		model = horseServiceRef.SpawnSingleHorse(player, targetHorse)
	end
	if not model or not model.PrimaryPart then
		return
	end

	local flatLook = Vector3.new(charRoot.CFrame.LookVector.X, 0, charRoot.CFrame.LookVector.Z)
	if flatLook.Magnitude < 0.01 then
		flatLook = Vector3.new(0, 0, -1)
	else
		flatLook = flatLook.Unit
	end

	local targetPos = raycastGround(charRoot.Position + flatLook * 6, nil)
	local halfH = model.PrimaryPart.Size.Y * 0.5
	local pivotPos = Vector3.new(targetPos.X, targetPos.Y + halfH, targetPos.Z)
	local facePos = Vector3.new(charRoot.Position.X, pivotPos.Y, charRoot.Position.Z)
	local lookDir = facePos - pivotPos
	local spawnCF = if lookDir.Magnitude > 0.1
		then CFrame.lookAt(pivotPos, facePos)
		else CFrame.lookAt(pivotPos, pivotPos - flatLook)

	model.PrimaryPart.Anchored = true
	zeroPhysics(model.PrimaryPart)
	model:PivotTo(spawnCF)
	model:SetAttribute("AnimState", "Idle")
	if horseServiceRef and horseServiceRef.PauseWander then
		horseServiceRef.PauseWander(targetHorse.Id)
	end

	if data.ActiveHorseId ~= targetHorse.Id then
		data.ActiveHorseId = targetHorse.Id
		dataServiceRef.MarkDirty(player)
	end

	if remotesRef then
		remotesRef.CareFX:FireAllClients({
			HorseId = targetHorse.Id,
			Action = "Whistle",
			PlayerUserId = player.UserId,
		})
	end

	dataServiceRef.Notify(player, targetHorse.Name .. " trotted right over!", "success")
	dataServiceRef.SyncClient(player)
end

local function handleTeleportHome(player: Player)
	if not limiter:Check(player.UserId, "TeleportHome", 1, 3) then
		return
	end
	local plot = plotServiceRef.GetPlayerPlot(player)
	if not plot or not plot.Model then
		dataServiceRef.Notify(player, "Your stable plot isn't assigned yet.", "warning")
		return
	end

	local homeCF: CFrame = plotServiceRef.GetPlotHomeCFrame(plot.Model)
	local mountedHorseId = mountedByPlayer[player.UserId]

	if mountedHorseId then
		local model = horseServiceRef.GetHorseModel(mountedHorseId)
		if model and model.PrimaryPart then
			local halfH = model.PrimaryPart.Size.Y * 0.5
			local groundPos = raycastGround(homeCF.Position, nil)
			local flatLook = Vector3.new(homeCF.LookVector.X, 0, homeCF.LookVector.Z)
			if flatLook.Magnitude < 0.01 then
				flatLook = Vector3.new(0, 0, -1)
			else
				flatLook = flatLook.Unit
			end
			local pivotPos = Vector3.new(groundPos.X, groundPos.Y + halfH, groundPos.Z)
			local targetCF = CFrame.lookAt(pivotPos, pivotPos + flatLook)

			zeroPhysics(model.PrimaryPart)
			model:PivotTo(targetCF)
			local orient = model.PrimaryPart:FindFirstChild("RidingOrientation")
			if orient and orient:IsA("AlignOrientation") then
				orient.CFrame = targetCF
			end
			local vel = model.PrimaryPart:FindFirstChild("RidingVelocity")
			if vel and vel:IsA("LinearVelocity") then
				vel.PlaneVelocity = Vector2.zero
			end
			dataServiceRef.Notify(player, "Welcome back to your stable!", "success")
			return
		end
	end

	local _, _, charRoot = getCharacterParts(player)
	if charRoot then
		charRoot.AssemblyLinearVelocity = Vector3.zero
		charRoot.CFrame = homeCF * CFrame.new(0, 3, 0)
		if horseServiceRef and horseServiceRef.MoveLedHorseNear then
			horseServiceRef.MoveLedHorseNear(player, homeCF)
		end
		dataServiceRef.Notify(player, "Welcome back to your stable!", "success")
	end
end

local function handleSetHorseAnimState(player: Player, payload: any)
	if not limiter:Check(player.UserId, "SetHorseAnimState", 12, 1) then
		return
	end
	if type(payload) ~= "table" then
		return
	end
	local horseId = payload.HorseId
	local animState = payload.AnimState
	if type(horseId) ~= "string" or type(animState) ~= "string" then
		return
	end
	if not ALLOWED_ANIM_STATES[animState] then
		return
	end
	if mountedByPlayer[player.UserId] ~= horseId then
		return
	end

	local model = horseServiceRef.GetHorseModel(horseId)
	if model then
		model:SetAttribute("AnimState", animState)
	end
end

local function startSpeedSanityLoop()
	if sanityLoopStarted then
		return
	end
	sanityLoopStarted = true

	task.spawn(function()
		while true do
			task.wait(1)
			for _, horseId in mountedByPlayer do
				local model = horseServiceRef.GetHorseModel(horseId)
				if model and model.PrimaryPart then
					local vel = model.PrimaryPart.AssemblyLinearVelocity
					local horiz = Vector3.new(vel.X, 0, vel.Z)
					local mag = horiz.Magnitude
					if mag > MAX_HORIZONTAL_SPEED then
						local clamped = horiz * (MAX_HORIZONTAL_SPEED / mag)
						model.PrimaryPart.AssemblyLinearVelocity =
							Vector3.new(clamped.X, vel.Y, clamped.Z)
					end
				end
			end
		end
	end)
end

function RidingService.Init(
	remotes: RemoteMap,
	dataService: any,
	horseService: any,
	plotService: any
)
	remotesRef = remotes
	dataServiceRef = dataService
	horseServiceRef = horseService
	plotServiceRef = plotService

	remotes.MountHorse.OnServerEvent:Connect(handleMountHorse)
	remotes.DismountHorse.OnServerEvent:Connect(handleDismountHorse)
	remotes.WhistleHorse.OnServerEvent:Connect(handleWhistleHorse)
	remotes.TeleportHome.OnServerEvent:Connect(handleTeleportHome)
	remotes.SetHorseAnimState.OnServerEvent:Connect(handleSetHorseAnimState)

	Players.PlayerRemoving:Connect(function(player: Player)
		limiter:ClearPlayer(player.UserId)
	end)

	startSpeedSanityLoop()
end

return RidingService
