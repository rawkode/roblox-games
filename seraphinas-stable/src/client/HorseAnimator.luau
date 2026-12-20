--!strict

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local HorseAnimator = {}

type JointMap = {
	RootJoint: Motor6D?,
	NeckJoint: Motor6D?,
	HeadJoint: Motor6D?,
	LeftEarJoint: Motor6D?,
	RightEarJoint: Motor6D?,
	TailJoint: Motor6D?,
	FL_Hip: Motor6D?,
	FL_Knee: Motor6D?,
	FR_Hip: Motor6D?,
	FR_Knee: Motor6D?,
	BL_Hip: Motor6D?,
	BL_Knee: Motor6D?,
	BR_Hip: Motor6D?,
	BR_Knee: Motor6D?,
	LeftWingJoint: Motor6D?,
	RightWingJoint: Motor6D?,
}

type HorseEntry = {
	Model: Model,
	RootPart: BasePart?,
	Joints: JointMap,
	HoofDust: ParticleEmitter?,
	Phase: number,
	Seed: number,
	LastResolveTime: number,
	DescendantConn: RBXScriptConnection?,
}

type PoseTargets = {
	Root: CFrame,
	Neck: CFrame,
	Head: CFrame,
	LeftEar: CFrame,
	RightEar: CFrame,
	Tail: CFrame,
	FL_Hip: CFrame,
	FL_Knee: CFrame,
	FR_Hip: CFrame,
	FR_Knee: CFrame,
	BL_Hip: CFrame,
	BL_Knee: CFrame,
	BR_Hip: CFrame,
	BR_Knee: CFrame,
	LeftWing: CFrame,
	RightWing: CFrame,
}

local JOINT_NAMES: { string } = {
	"RootJoint",
	"NeckJoint",
	"HeadJoint",
	"LeftEarJoint",
	"RightEarJoint",
	"TailJoint",
	"FL_Hip",
	"FL_Knee",
	"FR_Hip",
	"FR_Knee",
	"BL_Hip",
	"BL_Knee",
	"BR_Hip",
	"BR_Knee",
	"LeftWingJoint",
	"RightWingJoint",
}

local IDENTITY = CFrame.new()
local CULL_DISTANCE = 220

local initialized = false
local entries: { [Model]: HorseEntry } = {}
local folderConns: { RBXScriptConnection } = {}

local function resolveEntryParts(entry: HorseEntry)
	local model = entry.Model
	if not entry.RootPart then
		local hrp = model:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			entry.RootPart = hrp
		elseif model.PrimaryPart then
			entry.RootPart = model.PrimaryPart
		end
	end

	local jointsAny = entry.Joints :: { [string]: Motor6D? }
	for _, jointName in JOINT_NAMES do
		if not jointsAny[jointName] then
			local found = model:FindFirstChild(jointName, true)
			if found and found:IsA("Motor6D") then
				jointsAny[jointName] = found
			end
		end
	end

	if not entry.HoofDust then
		local emitter = model:FindFirstChild("HoofDustEmitter", true)
		if emitter and emitter:IsA("ParticleEmitter") then
			entry.HoofDust = emitter
		end
	end

	entry.LastResolveTime = os.clock()
end

local function hashModelSeed(model: Model): number
	local name = model.Name
	local sum = 0
	for i = 1, #name do
		sum = (sum + string.byte(name, i) * (i * 1.7)) % 1000
	end
	return sum * 0.037
end

local function trackHorse(instance: Instance)
	if not instance:IsA("Model") then
		return
	end
	if entries[instance] then
		return
	end

	local entry: HorseEntry = {
		Model = instance,
		RootPart = nil,
		Joints = {},
		HoofDust = nil,
		Phase = 0,
		Seed = hashModelSeed(instance),
		LastResolveTime = 0,
		DescendantConn = nil,
	}
	resolveEntryParts(entry)

	entry.DescendantConn = instance.DescendantAdded:Connect(function(desc: Instance)
		if desc:IsA("Motor6D") then
			local jointsAny = entry.Joints :: { [string]: Motor6D? }
			jointsAny[desc.Name] = desc
		elseif desc:IsA("ParticleEmitter") and desc.Name == "HoofDustEmitter" then
			entry.HoofDust = desc
		elseif desc:IsA("BasePart") and desc.Name == "HumanoidRootPart" then
			entry.RootPart = desc
		end
	end)

	entries[instance] = entry
end

local function untrackHorse(instance: Instance)
	if not instance:IsA("Model") then
		return
	end
	local entry = entries[instance]
	if not entry then
		return
	end
	if entry.DescendantConn then
		entry.DescendantConn:Disconnect()
		entry.DescendantConn = nil
	end
	entries[instance] = nil
end

local function clearFolderConns()
	for _, conn in folderConns do
		conn:Disconnect()
	end
	table.clear(folderConns)
end

local function bindHorsesFolder(folder: Instance)
	clearFolderConns()
	for _, child in folder:GetChildren() do
		trackHorse(child)
	end
	table.insert(folderConns, folder.ChildAdded:Connect(trackHorse))
	table.insert(folderConns, folder.ChildRemoved:Connect(untrackHorse))
end

local function legStride(
	phase: number,
	hipAmp: number,
	kneeAmp: number,
	hipBias: number
): (CFrame, CFrame)
	local s = math.sin(phase)
	local lift = math.max(0, math.sin(phase + 0.55))
	local hipAngle = s * hipAmp + hipBias
	local kneeAngle = -lift * kneeAmp
	return CFrame.Angles(hipAngle, 0, 0), CFrame.Angles(kneeAngle, 0, 0)
end

local function computeEffectiveState(
	rawState: string,
	isRidden: boolean,
	horizSpeed: number
): (string, number)
	if rawState == "Jump" or rawState == "Glide" then
		return rawState, 1
	end

	if isRidden then
		if horizSpeed < 1.5 then
			return "Idle", 1
		elseif horizSpeed < 14 then
			return "Walk", math.clamp(horizSpeed / 10, 0.7, 1.35)
		elseif horizSpeed < 28 then
			return "Trot", math.clamp(horizSpeed / 22, 0.78, 1.3)
		else
			return "Gallop", math.clamp(horizSpeed / 36, 0.85, 1.35)
		end
	end

	return rawState, 1
end

local function computeWingPose(state: string, t: number, phase: number): (CFrame, CFrame)
	local flap: number
	local pitch: number
	if state == "Glide" then
		flap = 0.52 + math.sin(phase * 1.15) * 0.44
		pitch = math.cos(phase * 1.15) * 0.16 - 0.08
	elseif state == "Jump" then
		flap = 0.68 + math.sin(t * 7.5) * 0.16
		pitch = -0.18
	elseif state == "Gallop" then
		flap = 0.28 + math.sin(phase) * 0.18
		pitch = -0.06
	elseif state == "Trot" then
		flap = 0.18 + math.sin(phase) * 0.09
		pitch = 0
	else
		-- Gentle living breath for Pegasus/Alicorn wings even standing still
		flap = 0.12 + math.sin(t * 1.55) * 0.085
		pitch = math.cos(t * 1.55) * 0.03
	end
	return CFrame.Angles(pitch, 0, -flap), CFrame.Angles(pitch, 0, flap)
end

local function computePose(state: string, t: number, phase: number, speedScale: number): PoseTargets
	local leftWing, rightWing = computeWingPose(state, t, phase)

	if state == "Walk" then
		local hipAmp = 0.34 * math.clamp(speedScale, 0.8, 1.2)
		local kneeAmp = 0.38 * math.clamp(speedScale, 0.8, 1.2)
		-- Classic 4-beat walk sequence
		local blH, blK = legStride(phase, hipAmp, kneeAmp, 0)
		local flH, flK = legStride(phase + math.pi * 0.5, hipAmp, kneeAmp, 0)
		local brH, brK = legStride(phase + math.pi, hipAmp, kneeAmp, 0)
		local frH, frK = legStride(phase + math.pi * 1.5, hipAmp, kneeAmp, 0)
		return {
			Root = CFrame.new(0, math.sin(phase * 2) * 0.05, 0)
				* CFrame.Angles(math.cos(phase * 2) * 0.015, 0, math.sin(phase) * 0.015),
			Neck = CFrame.Angles(math.sin(phase * 2) * 0.07 + 0.03, 0, 0),
			Head = CFrame.Angles(-math.sin(phase * 2) * 0.05, 0, 0),
			LeftEar = CFrame.Angles(0.06 + math.sin(t * 1.9) * 0.03, 0, 0),
			RightEar = CFrame.Angles(0.06 + math.cos(t * 1.7) * 0.03, 0, 0),
			Tail = CFrame.Angles(-0.14, math.sin(phase * 0.9) * 0.14, 0),
			FL_Hip = flH,
			FL_Knee = flK,
			FR_Hip = frH,
			FR_Knee = frK,
			BL_Hip = blH,
			BL_Knee = blK,
			BR_Hip = brH,
			BR_Knee = brK,
			LeftWing = leftWing,
			RightWing = rightWing,
		}
	elseif state == "Trot" then
		local hipAmp = 0.56 * math.clamp(speedScale, 0.82, 1.18)
		local kneeAmp = 0.64 * math.clamp(speedScale, 0.82, 1.18)
		-- Crisp diagonal 2-beat trot (FL+BR together, FR+BL together)
		local flH, flK = legStride(phase, hipAmp, kneeAmp, 0.04)
		local brH, brK = legStride(phase, hipAmp * 0.95, kneeAmp * 0.85, -0.04)
		local frH, frK = legStride(phase + math.pi, hipAmp, kneeAmp, 0.04)
		local blH, blK = legStride(phase + math.pi, hipAmp * 0.95, kneeAmp * 0.85, -0.04)
		local bounce = math.abs(math.sin(phase)) * 0.16
		return {
			Root = CFrame.new(0, bounce, 0) * CFrame.Angles(math.sin(phase * 2) * 0.03, 0, 0),
			Neck = CFrame.Angles(0.12 + math.sin(phase * 2) * 0.06, 0, 0),
			Head = CFrame.Angles(-0.08 - math.sin(phase * 2) * 0.04, 0, 0),
			LeftEar = CFrame.Angles(0.18, 0, 0),
			RightEar = CFrame.Angles(0.18, 0, 0),
			Tail = CFrame.Angles(-0.36 + math.sin(phase * 2) * 0.08, math.sin(phase) * 0.12, 0),
			FL_Hip = flH,
			FL_Knee = flK,
			FR_Hip = frH,
			FR_Knee = frK,
			BL_Hip = blH,
			BL_Knee = blK,
			BR_Hip = brH,
			BR_Knee = brK,
			LeftWing = leftWing,
			RightWing = rightWing,
		}
	elseif state == "Gallop" then
		local hipAmp = 0.78 * math.clamp(speedScale, 0.85, 1.15)
		local kneeAmp = 0.86 * math.clamp(speedScale, 0.85, 1.15)
		-- Energetic 3-beat bounding gallop
		local flH, flK = legStride(phase, hipAmp, kneeAmp, 0.10)
		local frH, frK = legStride(phase + 0.45, hipAmp, kneeAmp, 0.10)
		local blH, blK = legStride(phase + math.pi, hipAmp * 0.98, kneeAmp * 0.78, -0.10)
		local brH, brK = legStride(phase + math.pi + 0.45, hipAmp * 0.98, kneeAmp * 0.78, -0.10)
		local rock = math.sin(phase + 0.25) * 0.12
		local hop = math.max(0, math.sin(phase + 0.8)) * 0.28
		return {
			Root = CFrame.new(0, hop, 0) * CFrame.Angles(rock, 0, 0),
			Neck = CFrame.Angles(-0.08 + math.sin(phase + 0.6) * 0.18, 0, 0),
			Head = CFrame.Angles(0.06 - math.sin(phase + 0.6) * 0.12, 0, 0),
			LeftEar = CFrame.Angles(0.24, 0, 0),
			RightEar = CFrame.Angles(0.24, 0, 0),
			Tail = CFrame.Angles(-0.74 + math.sin(phase) * 0.16, math.sin(phase * 0.5) * 0.10, 0),
			FL_Hip = flH,
			FL_Knee = flK,
			FR_Hip = frH,
			FR_Knee = frK,
			BL_Hip = blH,
			BL_Knee = blK,
			BR_Hip = brH,
			BR_Knee = brK,
			LeftWing = leftWing,
			RightWing = rightWing,
		}
	elseif state == "Jump" then
		return {
			Root = CFrame.new(0, 0.12, 0) * CFrame.Angles(0.16, 0, 0),
			Neck = CFrame.Angles(0.26, 0, 0),
			Head = CFrame.Angles(-0.18, 0, 0),
			LeftEar = CFrame.Angles(0.28, 0, 0),
			RightEar = CFrame.Angles(0.28, 0, 0),
			Tail = CFrame.Angles(-0.68, 0, 0),
			FL_Hip = CFrame.Angles(0.84, 0, 0),
			FL_Knee = CFrame.Angles(-1.18, 0, 0),
			FR_Hip = CFrame.Angles(0.80, 0, 0),
			FR_Knee = CFrame.Angles(-1.12, 0, 0),
			BL_Hip = CFrame.Angles(-0.82, 0, 0),
			BL_Knee = CFrame.Angles(-0.24, 0, 0),
			BR_Hip = CFrame.Angles(-0.78, 0, 0),
			BR_Knee = CFrame.Angles(-0.20, 0, 0),
			LeftWing = leftWing,
			RightWing = rightWing,
		}
	elseif state == "Glide" then
		local hover = math.sin(phase * 1.15) * 0.14
		return {
			Root = CFrame.new(0, hover, 0)
				* CFrame.Angles(0.06 + math.cos(phase * 1.15) * 0.05, 0, 0),
			Neck = CFrame.Angles(0.18 + math.sin(phase * 1.15) * 0.05, 0, 0),
			Head = CFrame.Angles(-0.12, 0, 0),
			LeftEar = CFrame.Angles(0.22, 0, 0),
			RightEar = CFrame.Angles(0.22, 0, 0),
			Tail = CFrame.Angles(
				-0.82 + math.sin(phase * 1.15) * 0.10,
				math.sin(t * 2.1) * 0.08,
				0
			),
			FL_Hip = CFrame.Angles(-0.46, 0, 0),
			FL_Knee = CFrame.Angles(-0.52, 0, 0),
			FR_Hip = CFrame.Angles(-0.46, 0, 0),
			FR_Knee = CFrame.Angles(-0.52, 0, 0),
			BL_Hip = CFrame.Angles(-0.62, 0, 0),
			BL_Knee = CFrame.Angles(-0.34, 0, 0),
			BR_Hip = CFrame.Angles(-0.62, 0, 0),
			BR_Knee = CFrame.Angles(-0.34, 0, 0),
			LeftWing = leftWing,
			RightWing = rightWing,
		}
	elseif state == "Graze" or state == "Eat" then
		local chew = math.sin(t * 7.2) * 0.09
		return {
			Root = CFrame.new(0, math.sin(t * 1.6) * 0.03, 0) * CFrame.Angles(-0.04, 0, 0),
			Neck = CFrame.Angles(-0.88 + chew * 0.35, 0, 0),
			Head = CFrame.Angles(-0.18 + chew, math.sin(t * 1.8) * 0.06, 0),
			LeftEar = CFrame.Angles(0.08, 0, -0.05),
			RightEar = CFrame.Angles(0.08, 0, 0.05),
			Tail = CFrame.Angles(-0.06, math.sin(t * 1.9) * 0.16, 0),
			FL_Hip = CFrame.Angles(0.16, 0, 0),
			FL_Knee = IDENTITY,
			FR_Hip = CFrame.Angles(-0.08, 0, 0),
			FR_Knee = IDENTITY,
			BL_Hip = CFrame.Angles(-0.06, 0, 0),
			BL_Knee = IDENTITY,
			BR_Hip = IDENTITY,
			BR_Knee = IDENTITY,
			LeftWing = leftWing,
			RightWing = rightWing,
		}
	elseif state == "Brush" or state == "Pet" then
		local happyNod = math.sin(t * 4.8) * 0.12
		local tilt = math.sin(t * 2.2) * 0.12
		return {
			Root = CFrame.new(0, math.abs(math.sin(t * 2.6)) * 0.05, 0),
			Neck = CFrame.Angles(0.14 + happyNod * 0.35, 0, tilt * 0.4),
			Head = CFrame.Angles(happyNod, math.sin(t * 2.4) * 0.08, tilt),
			LeftEar = CFrame.Angles(0.28, 0, -0.04),
			RightEar = CFrame.Angles(0.28, 0, 0.04),
			Tail = CFrame.Angles(-0.22, math.sin(t * 4.2) * 0.28, 0),
			FL_Hip = IDENTITY,
			FL_Knee = IDENTITY,
			FR_Hip = IDENTITY,
			FR_Knee = IDENTITY,
			BL_Hip = IDENTITY,
			BL_Knee = IDENTITY,
			BR_Hip = IDENTITY,
			BR_Knee = IDENTITY,
			LeftWing = leftWing,
			RightWing = rightWing,
		}
	else
		-- Idle: gentle breathing bob, occasional ear flick, relaxed tail swish
		local breath = math.sin(t * 1.8)
		local earWave = math.sin(t * 0.72)
		local leftFlick = if earWave > 0.94 then math.sin(t * 24) * 0.22 else 0
		local rightWave = math.sin(t * 0.58 + 1.8)
		local rightFlick = if rightWave > 0.95 then math.sin(t * 26) * 0.20 else 0
		return {
			Root = CFrame.new(0, breath * 0.045, 0),
			Neck = CFrame.Angles(breath * 0.045, math.sin(t * 0.42) * 0.05, 0),
			Head = CFrame.Angles(
				-breath * 0.03 + math.sin(t * 0.65) * 0.03,
				math.sin(t * 0.52) * 0.07,
				0
			),
			LeftEar = CFrame.Angles(0.05 + leftFlick * 0.5, 0, -leftFlick),
			RightEar = CFrame.Angles(0.05 + rightFlick * 0.5, 0, rightFlick),
			Tail = CFrame.Angles(-0.08 + math.sin(t * 1.2) * 0.04, math.sin(t * 1.35) * 0.22, 0),
			FL_Hip = IDENTITY,
			FL_Knee = IDENTITY,
			FR_Hip = IDENTITY,
			FR_Knee = IDENTITY,
			BL_Hip = IDENTITY,
			BL_Knee = IDENTITY,
			BR_Hip = IDENTITY,
			BR_Knee = IDENTITY,
			LeftWing = leftWing,
			RightWing = rightWing,
		}
	end
end

local function applyPose(joints: JointMap, pose: PoseTargets, alpha: number)
	if joints.RootJoint then
		joints.RootJoint.Transform = joints.RootJoint.Transform:Lerp(pose.Root, alpha)
	end
	if joints.NeckJoint then
		joints.NeckJoint.Transform = joints.NeckJoint.Transform:Lerp(pose.Neck, alpha)
	end
	if joints.HeadJoint then
		joints.HeadJoint.Transform = joints.HeadJoint.Transform:Lerp(pose.Head, alpha)
	end
	if joints.LeftEarJoint then
		joints.LeftEarJoint.Transform = joints.LeftEarJoint.Transform:Lerp(pose.LeftEar, alpha)
	end
	if joints.RightEarJoint then
		joints.RightEarJoint.Transform = joints.RightEarJoint.Transform:Lerp(pose.RightEar, alpha)
	end
	if joints.TailJoint then
		joints.TailJoint.Transform = joints.TailJoint.Transform:Lerp(pose.Tail, alpha)
	end
	if joints.FL_Hip then
		joints.FL_Hip.Transform = joints.FL_Hip.Transform:Lerp(pose.FL_Hip, alpha)
	end
	if joints.FL_Knee then
		joints.FL_Knee.Transform = joints.FL_Knee.Transform:Lerp(pose.FL_Knee, alpha)
	end
	if joints.FR_Hip then
		joints.FR_Hip.Transform = joints.FR_Hip.Transform:Lerp(pose.FR_Hip, alpha)
	end
	if joints.FR_Knee then
		joints.FR_Knee.Transform = joints.FR_Knee.Transform:Lerp(pose.FR_Knee, alpha)
	end
	if joints.BL_Hip then
		joints.BL_Hip.Transform = joints.BL_Hip.Transform:Lerp(pose.BL_Hip, alpha)
	end
	if joints.BL_Knee then
		joints.BL_Knee.Transform = joints.BL_Knee.Transform:Lerp(pose.BL_Knee, alpha)
	end
	if joints.BR_Hip then
		joints.BR_Hip.Transform = joints.BR_Hip.Transform:Lerp(pose.BR_Hip, alpha)
	end
	if joints.BR_Knee then
		joints.BR_Knee.Transform = joints.BR_Knee.Transform:Lerp(pose.BR_Knee, alpha)
	end
	if joints.LeftWingJoint then
		joints.LeftWingJoint.Transform = joints.LeftWingJoint.Transform:Lerp(pose.LeftWing, alpha)
	end
	if joints.RightWingJoint then
		joints.RightWingJoint.Transform =
			joints.RightWingJoint.Transform:Lerp(pose.RightWing, alpha)
	end
end

local function onRenderStepped(rawDt: number)
	local dt = math.min(rawDt, 0.08)
	local now = os.clock()
	local camera = Workspace.CurrentCamera
	local camPos = if camera then camera.CFrame.Position else nil

	for model, entry in entries do
		if not model.Parent then
			untrackHorse(model)
			continue
		end

		if
			(not entry.RootPart or not entry.Joints.NeckJoint)
			and (now - entry.LastResolveTime > 1.0)
		then
			resolveEntryParts(entry)
		end

		local root = entry.RootPart
		if not root then
			continue
		end

		if camPos and (root.Position - camPos).Magnitude > CULL_DISTANCE then
			if entry.HoofDust and entry.HoofDust.Enabled then
				entry.HoofDust.Enabled = false
			end
			continue
		end

		local rawStateAttr = model:GetAttribute("AnimState")
		local rawState = if typeof(rawStateAttr) == "string" then rawStateAttr else "Idle"

		local riderAttr = model:GetAttribute("RiderUserId")
		local isRidden = typeof(riderAttr) == "number" and riderAttr ~= 0

		local horizSpeed = 0
		if isRidden then
			local vel = root.AssemblyLinearVelocity
			horizSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
		end

		local state, speedScale = computeEffectiveState(rawState, isRidden, horizSpeed)

		local phaseRate = if state == "Gallop"
			then 10.5 * speedScale
			elseif state == "Trot" then 7.8 * speedScale
			elseif state == "Walk" then 4.6 * speedScale
			elseif state == "Glide" then 5.2
			else 1.0
		entry.Phase = (entry.Phase + dt * phaseRate) % (math.pi * 200)

		local t = now + entry.Seed
		local pose = computePose(state, t, entry.Phase, speedScale)

		local blendRate = if state == "Gallop"
				or state == "Jump"
				or state == "Glide"
			then 14
			elseif state == "Trot" then 12
			else 8.5
		local alpha = 1 - math.exp(-blendRate * dt)

		applyPose(entry.Joints, pose, alpha)

		if entry.HoofDust then
			local emitDust = state == "Gallop" and (not isRidden or horizSpeed > 6)
			if entry.HoofDust.Enabled ~= emitDust then
				entry.HoofDust.Enabled = emitDust
			end
		end
	end
end

function HorseAnimator.Init()
	if initialized then
		return
	end
	initialized = true

	local existingFolder = Workspace:FindFirstChild("Horses")
	if existingFolder then
		bindHorsesFolder(existingFolder)
	end

	Workspace.ChildAdded:Connect(function(child: Instance)
		if child.Name == "Horses" and child:IsA("Folder") then
			bindHorsesFolder(child)
		end
	end)

	RunService.RenderStepped:Connect(onRenderStepped)
end

return HorseAnimator
