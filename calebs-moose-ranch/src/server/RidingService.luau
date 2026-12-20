--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Icons = require(ReplicatedStorage.Shared.Icons)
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
local mooseServiceRef: any = nil
local plotServiceRef: any = nil

local mountedByPlayer: { [number]: string } = {}
local riderByMoose: { [string]: number } = {}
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

	local mooseFolder = Workspace:FindFirstChild("Moose")
	if mooseFolder then
		table.insert(ignore, mooseFolder)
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

local function setMooseMovers(root: BasePart, enabled: boolean, orientCFrame: CFrame?)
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

function RidingService.GetMountedMooseId(player: Player): string?
	return mountedByPlayer[player.UserId]
end

function RidingService.TeleportMountedMooseTo(player: Player, targetCF: CFrame): boolean
	local mountedMooseId = mountedByPlayer[player.UserId]
	if not mountedMooseId then
		return false
	end
	local model = mooseServiceRef and mooseServiceRef.GetMooseModel(mountedMooseId)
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
	local mooseId = mountedByPlayer[userId]
	clearRiderConnections(userId)

	if not mooseId then
		return
	end

	mountedByPlayer[userId] = nil
	if riderByMoose[mooseId] == userId then
		riderByMoose[mooseId] = nil
	end

	for _, cb in dismountListeners do
		pcall(cb, player)
	end

	local _, humanoid, charRoot = getCharacterParts(player)
	local model = mooseServiceRef and mooseServiceRef.GetMooseModel(mooseId)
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
			setMooseMovers(root, false, nil)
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

local function handleMountMoose(player: Player, payload: any)
	if not limiter:Check(player.UserId, "MountMoose", 4, 4) then
		return
	end
	if type(payload) ~= "table" then
		return
	end
	local mooseId = payload.MooseId
	if type(mooseId) ~= "string" then
		return
	end

	local data = dataServiceRef.GetData(player)
	local moose = mooseServiceRef.GetMooseData(player, mooseId)
	if not data or not moose then
		dataServiceRef.Notify(player, "You can only ride your own moose!", "warning", Icons.No)
		return
	end

	local model = mooseServiceRef.GetMooseModel(mooseId)
	if not model or not model.PrimaryPart then
		dataServiceRef.Notify(player, "That moose isn't spawned right now.", "error", Icons.Whistle)
		return
	end

	local character, humanoid, charRoot = getCharacterParts(player)
	if not character or not humanoid or not charRoot or humanoid.Health <= 0 then
		return
	end

	local mooseRoot = model.PrimaryPart
	if (charRoot.Position - mooseRoot.Position).Magnitude > MOUNT_RANGE then
		dataServiceRef.Notify(
			player,
			"Walk a little closer to mount " .. moose.Name .. "!",
			"warning",
			Icons.ComeCloser
		)
		return
	end

	local existingRider = riderByMoose[mooseId]
	if existingRider and existingRider ~= player.UserId then
		dataServiceRef.Notify(player, moose.Name .. " already has a rider.", "warning", Icons.Ride)
		return
	end

	-- Dismount previous moose if riding a different one
	if mountedByPlayer[player.UserId] and mountedByPlayer[player.UserId] ~= mooseId then
		RidingService.ForceDismount(player)
	end
	if mountedByPlayer[player.UserId] == mooseId then
		return
	end

	local seat = model:FindFirstChild("RiderSeat", true)
	if not seat or not seat:IsA("Seat") then
		dataServiceRef.Notify(player, "This moose doesn't have a saddle seat ready.", "error")
		return
	end

	if mooseServiceRef and mooseServiceRef.StopLeading then
		mooseServiceRef.StopLeading(player, true)
	end

	if data.ActiveMooseId ~= mooseId then
		data.ActiveMooseId = mooseId
		dataServiceRef.MarkDirty(player)
	end
	mountedByPlayer[player.UserId] = mooseId
	riderByMoose[mooseId] = player.UserId

	model:SetAttribute("RiderUserId", player.UserId)
	model:SetAttribute("AnimState", "Idle")

	mooseRoot.Anchored = false
	zeroPhysics(mooseRoot)
	setMooseMovers(mooseRoot, true, mooseRoot.CFrame)

	seat:Sit(humanoid)

	pcall(function()
		mooseRoot:SetNetworkOwner(player)
	end)

	clearRiderConnections(player.UserId)
	local conns: RiderConnections = {}
	conns.Seated = humanoid.Seated:Connect(function(active: boolean)
		if not active and mountedByPlayer[player.UserId] == mooseId then
			task.defer(function()
				if mountedByPlayer[player.UserId] == mooseId and humanoid.SeatPart ~= seat then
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

local function handleDismountMoose(player: Player)
	if not limiter:Check(player.UserId, "DismountMoose", 4, 4) then
		return
	end
	RidingService.ForceDismount(player)
end

local function handleWhistleMoose(player: Player, payload: any)
	if not limiter:Check(player.UserId, "WhistleMoose", 1, 2) then
		dataServiceRef.Notify(player, "Give your moose a second!", "info", Icons.Wait)
		return
	end
	local data = dataServiceRef.GetData(player)
	if not data or #data.Moose == 0 then
		dataServiceRef.Notify(player, "Claim your starter moose first!", "warning", Icons.Moose)
		return
	end

	local requestedId: string? = nil
	if type(payload) == "table" and type(payload.MooseId) == "string" then
		requestedId = payload.MooseId
	end

	local targetMoose = nil
	if requestedId then
		targetMoose = mooseServiceRef.GetMooseData(player, requestedId)
	end
	if not targetMoose and data.ActiveMooseId then
		targetMoose = mooseServiceRef.GetMooseData(player, data.ActiveMooseId)
	end
	if not targetMoose then
		targetMoose = data.Moose[1]
	end
	if not targetMoose then
		return
	end

	if riderByMoose[targetMoose.Id] then
		if riderByMoose[targetMoose.Id] == player.UserId then
			dataServiceRef.Notify(
				player,
				"You're already riding " .. targetMoose.Name .. "!",
				"info",
				Icons.Ride
			)
		else
			dataServiceRef.Notify(
				player,
				targetMoose.Name .. " is currently being ridden.",
				"warning",
				Icons.Ride
			)
		end
		return
	end

	if
		mooseServiceRef
		and mooseServiceRef.GetLedMooseId
		and mooseServiceRef.GetLedMooseId(player) == targetMoose.Id
	then
		dataServiceRef.Notify(
			player,
			targetMoose.Name .. " is already walking right beside you!",
			"info",
			Icons.Moose
		)
		return
	end
	if mooseServiceRef and mooseServiceRef.StopLeadingMoose then
		mooseServiceRef.StopLeadingMoose(targetMoose.Id, true)
	end

	local _, _, charRoot = getCharacterParts(player)
	if not charRoot then
		return
	end

	local model = mooseServiceRef.GetMooseModel(targetMoose.Id)
	if not model or not model.PrimaryPart then
		model = mooseServiceRef.SpawnSingleMoose(player, targetMoose)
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
	if mooseServiceRef and mooseServiceRef.PauseWander then
		mooseServiceRef.PauseWander(targetMoose.Id)
	end

	if data.ActiveMooseId ~= targetMoose.Id then
		data.ActiveMooseId = targetMoose.Id
		dataServiceRef.MarkDirty(player)
	end

	if remotesRef then
		remotesRef.CareFX:FireAllClients({
			MooseId = targetMoose.Id,
			Action = "Whistle",
			PlayerUserId = player.UserId,
		})
	end

	dataServiceRef.Notify(
		player,
		targetMoose.Name .. " trotted right over!",
		"success",
		Icons.Moose
	)
	dataServiceRef.SyncClient(player)
end

local function handleTeleportHome(player: Player)
	if not limiter:Check(player.UserId, "TeleportHome", 1, 3) then
		return
	end
	local plot = plotServiceRef.GetPlayerPlot(player)
	if not plot or not plot.Model then
		dataServiceRef.Notify(player, "Your ranch plot isn't assigned yet.", "warning")
		return
	end

	local homeCF: CFrame = plotServiceRef.GetPlotHomeCFrame(plot.Model)
	local mountedMooseId = mountedByPlayer[player.UserId]

	if mountedMooseId then
		local model = mooseServiceRef.GetMooseModel(mountedMooseId)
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
			dataServiceRef.Notify(player, "Welcome back to your ranch!", "success", Icons.Home)
			return
		end
	end

	local _, _, charRoot = getCharacterParts(player)
	if charRoot then
		charRoot.AssemblyLinearVelocity = Vector3.zero
		charRoot.CFrame = homeCF * CFrame.new(0, 3, 0)
		if mooseServiceRef and mooseServiceRef.MoveLedMooseNear then
			mooseServiceRef.MoveLedMooseNear(player, homeCF)
		end
		dataServiceRef.Notify(player, "Welcome back to your ranch!", "success", Icons.Home)
	end
end

local function handleSetMooseAnimState(player: Player, payload: any)
	if not limiter:Check(player.UserId, "SetMooseAnimState", 12, 1) then
		return
	end
	if type(payload) ~= "table" then
		return
	end
	local mooseId = payload.MooseId
	local animState = payload.AnimState
	if type(mooseId) ~= "string" or type(animState) ~= "string" then
		return
	end
	if not ALLOWED_ANIM_STATES[animState] then
		return
	end
	if mountedByPlayer[player.UserId] ~= mooseId then
		return
	end

	local model = mooseServiceRef.GetMooseModel(mooseId)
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
			for _, mooseId in mountedByPlayer do
				local model = mooseServiceRef.GetMooseModel(mooseId)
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
	mooseService: any,
	plotService: any
)
	remotesRef = remotes
	dataServiceRef = dataService
	mooseServiceRef = mooseService
	plotServiceRef = plotService

	remotes.MountMoose.OnServerEvent:Connect(handleMountMoose)
	remotes.DismountMoose.OnServerEvent:Connect(handleDismountMoose)
	remotes.WhistleMoose.OnServerEvent:Connect(handleWhistleMoose)
	remotes.TeleportHome.OnServerEvent:Connect(handleTeleportHome)
	remotes.SetMooseAnimState.OnServerEvent:Connect(handleSetMooseAnimState)

	Players.PlayerRemoving:Connect(function(player: Player)
		limiter:ClearPlayer(player.UserId)
	end)

	startSpeedSanityLoop()
end

return RidingService
