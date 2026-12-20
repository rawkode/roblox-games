--!strict

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CareLogic = require(ReplicatedStorage.Shared.CareLogic)
local Config = require(ReplicatedStorage.Shared.Config)
local HorseCatalog = require(ReplicatedStorage.Shared.HorseCatalog)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SoundConfig = require(script.Parent.SoundConfig)

type RemoteMap = Remotes.RemoteMap

export type RidingState = {
	IsRiding: boolean,
	HorseId: string?,
	Gait: string,
	Stamina: number,
	MaxStamina: number,
	IsAirborne: boolean,
	IsGliding: boolean,
	CanGlide: boolean,
	HoofBuffRemaining: number,
}

type RidingListener = (RidingState) -> ()

local ACTION_JUMP = "SeraphinaHorseJump"
local ACTION_GAIT = "SeraphinaHorseGait"
local ACTION_DISMOUNT = "SeraphinaHorseDismount"

local GAIT_ORDER = { "Walk", "Trot", "Gallop" }
local BIND_PRIORITY = Enum.ContextActionPriority.High.Value + 500
local ANIM_SEND_INTERVAL = 1 / 6 -- ~6 Hz
local COYOTE_TIME = 0.14
local JUMP_COOLDOWN = 0.28
local GLIDE_FALL_CAP = -10
local GLIDE_SPEED_MULT = 1.12
local STAMINA_DRAIN_PER_SEC = 10
local STAMINA_REGEN_MOVING = 14
local STAMINA_REGEN_IDLE = 22
local HURDLE_MIN_SPEED = 14
local RIDING_CAMERA_OFFSET = Vector3.new(0, 2.2, 0)
local RIDING_MIN_MAX_ZOOM = 38

local RidingController = {}

local localPlayer = Players.LocalPlayer
local remotesRef: RemoteMap? = nil
local stateRef: any = nil
local initialized = false

local isRiding = false
local mountedHorseId: string? = nil
local mountedModel: Model? = nil
local mountedRoot: BasePart? = nil

local gait = "Trot"
local stamina = 100
local maxStamina = 100
local isAirborne = false
local isGliding = false
local canGlide = false
local hoofBuffRemaining = 0

local glideHeld = false
local coyoteTimer = 0
local jumpCooldown = 0
local currentFacingCFrame: CFrame? = nil

local lastAnimState = "Idle"
local lastAnimSendTime = 0
local lastNotifyTime = 0
local lastDiscreteSignature = ""

local hurdleCooldowns: { [string]: number } = {}
local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude
raycastParams.IgnoreWater = true

local boundActionsActive = false
local savedJumpingEnabled: boolean? = nil
local savedCameraOffset: Vector3? = nil
local savedCameraMaxZoom: number? = nil
local savedHumanoid: Humanoid? = nil

local listeners: { RidingListener } = {}

local function getLocalHumanoid(): Humanoid?
	local character = localPlayer.Character
	if not character then
		return nil
	end
	return character:FindFirstChildOfClass("Humanoid")
end

local function findHorseModel(horseId: string?): Model?
	if not horseId then
		return nil
	end
	local horsesFolder = Workspace:FindFirstChild("Horses")
	if not horsesFolder then
		return nil
	end
	local model = horsesFolder:FindFirstChild("Horse_" .. horseId)
	if model and model:IsA("Model") then
		return model
	end
	return nil
end

local function getHorseRoot(model: Model?): BasePart?
	if not model then
		return nil
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	if model.PrimaryPart then
		return model.PrimaryPart
	end
	return nil
end

local function buildState(): RidingState
	return {
		IsRiding = isRiding,
		HorseId = mountedHorseId,
		Gait = gait,
		Stamina = stamina,
		MaxStamina = maxStamina,
		IsAirborne = isAirborne,
		IsGliding = isGliding,
		CanGlide = canGlide,
		HoofBuffRemaining = hoofBuffRemaining,
	}
end

local function emitRidingChanged(force: boolean?)
	local now = os.clock()
	local sig = string.format(
		"%s|%s|%s|%s|%s|%s|%s",
		tostring(isRiding),
		tostring(mountedHorseId),
		gait,
		tostring(isAirborne),
		tostring(isGliding),
		tostring(canGlide),
		tostring(hoofBuffRemaining > 0)
	)

	if not force and sig == lastDiscreteSignature and (now - lastNotifyTime) < 0.1 then
		return
	end

	lastDiscreteSignature = sig
	lastNotifyTime = now

	local state = buildState()
	local snapshot = table.clone(listeners)
	for _, cb in snapshot do
		task.spawn(cb, state)
	end
end

local function sendAnimState(animState: string, force: boolean?)
	if not mountedHorseId or not mountedModel then
		return
	end

	local now = os.clock()
	local changed = animState ~= lastAnimState
	if changed then
		mountedModel:SetAttribute("AnimState", animState)
		lastAnimState = animState
	end

	if (force or changed or (now - lastAnimSendTime) >= ANIM_SEND_INTERVAL) and remotesRef then
		lastAnimSendTime = now
		remotesRef.SetHorseAnimState:FireServer({
			HorseId = mountedHorseId,
			AnimState = animState,
		})
	end
end

local function bindRidingInputs()
	if boundActionsActive then
		return
	end
	boundActionsActive = true

	ContextActionService:BindActionAtPriority(
		ACTION_JUMP,
		function(_actionName, inputState, _inputObject)
			if inputState == Enum.UserInputState.Begin then
				if UserInputService:GetFocusedTextBox() then
					return Enum.ContextActionResult.Pass
				end
				RidingController.TriggerJump()
				RidingController.SetGlideHeld(true)
				return Enum.ContextActionResult.Sink
			elseif
				inputState == Enum.UserInputState.End
				or inputState == Enum.UserInputState.Cancel
			then
				RidingController.SetGlideHeld(false)
				return Enum.ContextActionResult.Sink
			end
			return Enum.ContextActionResult.Sink
		end,
		false,
		BIND_PRIORITY,
		Enum.KeyCode.Space,
		Enum.KeyCode.ButtonA
	)

	ContextActionService:BindActionAtPriority(
		ACTION_GAIT,
		function(_actionName, inputState, _inputObject)
			if inputState == Enum.UserInputState.Begin then
				if UserInputService:GetFocusedTextBox() then
					return Enum.ContextActionResult.Pass
				end
				RidingController.CycleGait()
				return Enum.ContextActionResult.Sink
			end
			return Enum.ContextActionResult.Pass
		end,
		false,
		BIND_PRIORITY,
		Enum.KeyCode.LeftShift,
		Enum.KeyCode.RightShift
	)

	ContextActionService:BindActionAtPriority(
		ACTION_DISMOUNT,
		function(_actionName, inputState, _inputObject)
			if inputState == Enum.UserInputState.Begin then
				if UserInputService:GetFocusedTextBox() then
					return Enum.ContextActionResult.Pass
				end
				RidingController.RequestDismount()
				return Enum.ContextActionResult.Sink
			end
			return Enum.ContextActionResult.Pass
		end,
		false,
		BIND_PRIORITY,
		Enum.KeyCode.F
	)
end

local function unbindRidingInputs()
	if not boundActionsActive then
		return
	end
	boundActionsActive = false

	ContextActionService:UnbindAction(ACTION_JUMP)
	ContextActionService:UnbindAction(ACTION_GAIT)
	ContextActionService:UnbindAction(ACTION_DISMOUNT)
end

local function applyMountSideEffects()
	local humanoid = getLocalHumanoid()
	if humanoid then
		if savedHumanoid ~= humanoid then
			savedHumanoid = humanoid
			savedJumpingEnabled = humanoid:GetStateEnabled(Enum.HumanoidStateType.Jumping)
			savedCameraOffset = humanoid.CameraOffset
			savedCameraMaxZoom = localPlayer.CameraMaxZoomDistance
		end
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		humanoid.CameraOffset = RIDING_CAMERA_OFFSET
		local baseMaxZoom = savedCameraMaxZoom or 128
		localPlayer.CameraMaxZoomDistance = math.max(baseMaxZoom, RIDING_MIN_MAX_ZOOM)
	end

	bindRidingInputs()
end

local function restoreMountSideEffects()
	unbindRidingInputs()

	local humanoid = savedHumanoid or getLocalHumanoid()
	if humanoid and humanoid.Parent then
		local restoreJump = if savedJumpingEnabled ~= nil then savedJumpingEnabled else true
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, restoreJump)
		humanoid.CameraOffset = savedCameraOffset or Vector3.zero
	end

	if savedCameraMaxZoom ~= nil then
		localPlayer.CameraMaxZoomDistance = savedCameraMaxZoom
	end

	savedHumanoid = nil
	savedJumpingEnabled = nil
	savedCameraOffset = nil
	savedCameraMaxZoom = nil
end

local function refreshHorseAttributes()
	if not mountedModel then
		return
	end

	canGlide = mountedModel:GetAttribute("CanGlide") == true
	local attrStamina = mountedModel:GetAttribute("StaminaMax")
	if typeof(attrStamina) == "number" and attrStamina > 0 then
		maxStamina = attrStamina
	else
		local breedId = mountedModel:GetAttribute("BreedId")
		local breed = if typeof(breedId) == "string" then HorseCatalog.BreedsById[breedId] else nil
		maxStamina = if breed then breed.Stats.Stamina else 100
	end

	if stamina > maxStamina then
		stamina = maxStamina
	end
end

local function updateRaycastFilter()
	local filter: { Instance } = {}
	if mountedModel then
		table.insert(filter, mountedModel)
	end
	if localPlayer.Character then
		table.insert(filter, localPlayer.Character)
	end
	raycastParams.FilterDescendantsInstances = filter
end

local function startRiding(horseId: string)
	if isRiding and mountedHorseId == horseId then
		return
	end

	local switched = mountedHorseId ~= horseId
	isRiding = true
	mountedHorseId = horseId
	mountedModel = findHorseModel(horseId)
	mountedRoot = getHorseRoot(mountedModel)
	glideHeld = false
	isAirborne = false
	isGliding = false
	coyoteTimer = 0
	jumpCooldown = 0
	lastAnimState = "Idle"
	lastAnimSendTime = 0

	if switched then
		gait = "Trot"
		refreshHorseAttributes()
		stamina = maxStamina
	else
		refreshHorseAttributes()
	end

	if mountedRoot then
		currentFacingCFrame = mountedRoot.CFrame.Rotation
	else
		currentFacingCFrame = nil
	end

	updateRaycastFilter()
	applyMountSideEffects()
	emitRidingChanged(true)
end

local function stopRiding()
	if not isRiding and not boundActionsActive then
		return
	end

	if mountedModel and lastAnimState ~= "Idle" then
		mountedModel:SetAttribute("AnimState", "Idle")
	end

	isRiding = false
	mountedHorseId = nil
	mountedModel = nil
	mountedRoot = nil
	isAirborne = false
	isGliding = false
	canGlide = false
	glideHeld = false
	hoofBuffRemaining = 0
	coyoteTimer = 0
	jumpCooldown = 0
	currentFacingCFrame = nil
	lastAnimState = "Idle"

	restoreMountSideEffects()
	emitRidingChanged(true)
end

local function syncMountedFromState()
	if not stateRef then
		return
	end
	local stateMountedId = stateRef.GetMountedHorseId()
	if typeof(stateMountedId) == "string" and stateMountedId ~= "" then
		startRiding(stateMountedId)
	else
		stopRiding()
	end
end

local function getEffectiveStats(): (number, number, number)
	local baseMaxSpeed = 34
	local turnRate = 2.6
	local hoofUntil = 0

	if mountedModel then
		local attrSpeed = mountedModel:GetAttribute("MaxSpeed")
		if typeof(attrSpeed) == "number" and attrSpeed > 0 then
			baseMaxSpeed = attrSpeed
		end
		local attrBreed = mountedModel:GetAttribute("BreedId")
		if typeof(attrBreed) == "string" then
			local breed = HorseCatalog.BreedsById[attrBreed]
			if breed then
				if typeof(attrSpeed) ~= "number" or attrSpeed <= 0 then
					baseMaxSpeed = breed.Stats.TopSpeed
				end
				turnRate = breed.Stats.TurnRate
			end
		end
		local attrHoof = mountedModel:GetAttribute("HoofBuffUntil")
		if typeof(attrHoof) == "number" then
			hoofUntil = attrHoof
		end
	end

	local stats = {
		Hunger = 90,
		Cleanliness = 90,
		Thirst = 90,
		Happiness = 85,
		BondXP = 0,
		BondLevel = 1,
		HoofBuffUntil = hoofUntil,
	}

	if stateRef and mountedHorseId then
		local horseData = stateRef.GetHorseById(mountedHorseId)
		if horseData and horseData.Stats then
			stats = horseData.Stats
		end
	end

	local now = os.time()
	hoofBuffRemaining = math.max(0, stats.HoofBuffUntil - now)

	local effectiveMax = CareLogic.GetEffectiveTopSpeed(baseMaxSpeed, stats, now)
	return effectiveMax, turnRate, hoofBuffRemaining
end

local function checkHurdles(root: BasePart, horizontalSpeed: number)
	if not remotesRef then
		return
	end
	if not isAirborne and horizontalSpeed < HURDLE_MIN_SPEED then
		return
	end

	local hurdlesFolder = Workspace:FindFirstChild("ArenaHurdles")
	if not hurdlesFolder then
		return
	end

	local now = os.clock()
	for _, hurdle in hurdlesFolder:GetChildren() do
		local trigger = hurdle:FindFirstChild("JumpTrigger")
		if trigger and trigger:IsA("BasePart") then
			local rawId = trigger:GetAttribute("HurdleId")
			local hurdleId: number? = nil
			if typeof(rawId) == "number" then
				hurdleId = rawId
			else
				local parsed = string.match(hurdle.Name, "Hurdle_(%d+)")
				if parsed then
					hurdleId = tonumber(parsed)
				end
			end

			if hurdleId then
				local key = tostring(hurdleId)
				local lastTime = hurdleCooldowns[key] or 0
				if (now - lastTime) >= Config.HURDLE_COOLDOWN then
					local localPos = trigger.CFrame:PointToObjectSpace(root.Position)
					local half = trigger.Size * 0.5
					local inX = math.abs(localPos.X) <= (half.X + 2.0)
					local inY = math.abs(localPos.Y) <= (half.Y + 2.5)
					local inZ = math.abs(localPos.Z) <= (half.Z + 2.5)
					if inX and inY and inZ then
						hurdleCooldowns[key] = now
						remotesRef.HurdleCleared:FireServer({ HurdleId = hurdleId })
					end
				end
			end
		end
	end
end

local function onRenderStepped(dt: number)
	if not isRiding or not mountedHorseId then
		return
	end

	local clampedDt = math.min(dt, 0.1)

	-- Keep trying to resolve the horse model if it replicated a frame after StateSync.
	if not mountedModel or not mountedModel.Parent or not mountedRoot or not mountedRoot.Parent then
		mountedModel = findHorseModel(mountedHorseId)
		mountedRoot = getHorseRoot(mountedModel)
		if mountedModel then
			refreshHorseAttributes()
			updateRaycastFilter()
		end
		if mountedRoot then
			currentFacingCFrame = mountedRoot.CFrame.Rotation
		end
		if not mountedRoot then
			return
		end
	end

	local humanoid = getLocalHumanoid()
	if not humanoid then
		return
	end

	-- Guard against unexpected respawn or seat state reset.
	if humanoid:GetStateEnabled(Enum.HumanoidStateType.Jumping) then
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	end

	local root = mountedRoot
	local vel = root.AssemblyLinearVelocity

	if jumpCooldown > 0 then
		jumpCooldown = math.max(0, jumpCooldown - clampedDt)
	end

	-- Ground check raycast below horse center, excluding horse and rider.
	local rayLength = math.max(5.5, root.Size.Y * 0.5 + 2.2)
	local rayOrigin = root.Position + Vector3.new(0, 1.0, 0)
	local rayResult = Workspace:Raycast(rayOrigin, Vector3.new(0, -rayLength, 0), raycastParams)
	local grounded = rayResult ~= nil and vel.Y <= 6

	if grounded then
		isAirborne = false
		isGliding = false
		coyoteTimer = COYOTE_TIME
	else
		isAirborne = true
		coyoteTimer = math.max(0, coyoteTimer - clampedDt)
	end

	-- Read PC WASD / arrow keys AND mobile thumbstick automatically via MoveDirection.
	local rawMove = humanoid.MoveDirection
	local flatMove = Vector3.new(rawMove.X, 0, rawMove.Z)
	local moveMag = flatMove.Magnitude
	local isMoving = moveMag > 0.08
	local moveDir = if isMoving then flatMove / moveMag else Vector3.zero

	-- Compute care-adjusted top speed and stamina.
	local baseEffectiveSpeed, turnRate = getEffectiveStats()

	if gait == "Gallop" and isMoving then
		stamina = math.max(0, stamina - STAMINA_DRAIN_PER_SEC * clampedDt)
		if stamina <= 0 then
			gait = "Trot"
			emitRidingChanged(true)
		end
	else
		local regen = if isMoving then STAMINA_REGEN_MOVING else STAMINA_REGEN_IDLE
		stamina = math.min(maxStamina, stamina + regen * clampedDt)
	end

	local gaitMult = Config.GAIT_MULTIPLIERS[gait] or 0.65
	local targetSpeed = baseEffectiveSpeed * gaitMult * math.min(1, moveMag)

	-- Glide mechanic for Pegasus / Starlight Alicorn.
	local glideActive = false
	if canGlide and isAirborne and glideHeld and vel.Y < -2 then
		glideActive = true
		local clampedY = math.max(vel.Y, GLIDE_FALL_CAP)
		root.AssemblyLinearVelocity = Vector3.new(vel.X, clampedY, vel.Z)
		if not isMoving then
			local look = root.CFrame.LookVector
			local flatLook = Vector3.new(look.X, 0, look.Z)
			if flatLook.Magnitude > 0.01 then
				moveDir = flatLook.Unit
				targetSpeed = baseEffectiveSpeed * 0.65
			end
		end
		targetSpeed *= GLIDE_SPEED_MULT
	end
	isGliding = glideActive

	-- Drive LinearVelocity & AlignOrientation smoothly.
	local ridingVelocity = root:FindFirstChild("RidingVelocity")
	if ridingVelocity and ridingVelocity:IsA("LinearVelocity") then
		if not ridingVelocity.Enabled and not root.Anchored then
			ridingVelocity.Enabled = true
		end
		ridingVelocity.PlaneVelocity = Vector2.new(moveDir.X * targetSpeed, moveDir.Z * targetSpeed)
	end

	local ridingOrientation = root:FindFirstChild("RidingOrientation")
	if ridingOrientation and ridingOrientation:IsA("AlignOrientation") then
		if not ridingOrientation.Enabled and not root.Anchored then
			ridingOrientation.Enabled = true
		end
		if moveDir.Magnitude > 0.01 then
			local targetRot = CFrame.lookAt(Vector3.zero, moveDir, Vector3.yAxis)
			local currentRot = currentFacingCFrame or root.CFrame.Rotation
			local alpha = 1 - math.exp(-(turnRate * 4.0) * clampedDt)
			local nextRot = currentRot:Lerp(targetRot, alpha)
			currentFacingCFrame = nextRot
			ridingOrientation.CFrame = nextRot
		elseif currentFacingCFrame then
			ridingOrientation.CFrame = currentFacingCFrame
		end
	end

	-- Hurdle clear detection.
	local horizontalSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	checkHurdles(root, horizontalSpeed)

	-- Update horse animation state (instant locally + ~6 Hz remote sync).
	local animState = "Idle"
	if isGliding then
		animState = "Glide"
	elseif isAirborne then
		animState = "Jump"
	elseif isMoving then
		animState = gait
	end
	sendAnimState(animState, false)

	emitRidingChanged(false)
end

function RidingController.Init(remotes: RemoteMap, stateController: any)
	if initialized then
		return
	end
	initialized = true
	remotesRef = remotes
	stateRef = stateController

	stateController.OnStateChanged(function()
		syncMountedFromState()
	end)

	localPlayer.CharacterAdded:Connect(function()
		if isRiding then
			updateRaycastFilter()
			task.defer(function()
				if isRiding then
					applyMountSideEffects()
				end
			end)
		end
	end)

	RunService.RenderStepped:Connect(onRenderStepped)
	syncMountedFromState()
end

function RidingController.CycleGait()
	if not isRiding then
		return
	end

	local currentIndex = table.find(GAIT_ORDER, gait) or 1
	local nextIndex = (currentIndex % #GAIT_ORDER) + 1
	local nextGait = GAIT_ORDER[nextIndex]

	if nextGait == "Gallop" and stamina < 6 then
		nextGait = "Walk"
	end

	gait = nextGait
	emitRidingChanged(true)
end

function RidingController.SetGait(newGait: string)
	if not table.find(GAIT_ORDER, newGait) then
		return
	end
	if newGait == "Gallop" and stamina < 6 then
		return
	end
	gait = newGait
	emitRidingChanged(true)
end

function RidingController.TriggerJump()
	if not isRiding or not mountedRoot or not mountedModel then
		return
	end
	if jumpCooldown > 0 then
		return
	end
	if isAirborne and coyoteTimer <= 0 then
		return
	end

	local jumpPower = 34
	local attrJump = mountedModel:GetAttribute("JumpPower")
	if typeof(attrJump) == "number" and attrJump > 0 then
		jumpPower = attrJump
	else
		local breedId = mountedModel:GetAttribute("BreedId")
		local breed = if typeof(breedId) == "string" then HorseCatalog.BreedsById[breedId] else nil
		if breed then
			jumpPower = breed.Stats.JumpPower
		end
	end

	local vel = mountedRoot.AssemblyLinearVelocity
	mountedRoot.AssemblyLinearVelocity = Vector3.new(vel.X, jumpPower, vel.Z)
	jumpCooldown = JUMP_COOLDOWN
	coyoteTimer = 0
	isAirborne = true
	isGliding = false

	SoundConfig.Play("Jump")
	sendAnimState("Jump", true)
	emitRidingChanged(true)
end

function RidingController.SetGlideHeld(held: boolean)
	glideHeld = held
	if not held and isGliding then
		isGliding = false
		emitRidingChanged(true)
	end
end

function RidingController.RequestDismount()
	if not isRiding or not remotesRef then
		return
	end
	glideHeld = false
	remotesRef.DismountHorse:FireServer()
end

function RidingController.GetRidingState(): RidingState
	return buildState()
end

function RidingController.OnRidingChanged(cb: RidingListener): () -> ()
	table.insert(listeners, cb)
	local disconnected = false
	return function()
		if disconnected then
			return
		end
		disconnected = true
		local idx = table.find(listeners, cb)
		if idx then
			table.remove(listeners, idx)
		end
	end
end

return RidingController
