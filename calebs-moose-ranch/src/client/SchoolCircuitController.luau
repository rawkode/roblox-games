--!strict

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Icons = require(game:GetService("ReplicatedStorage").Shared.Icons)
local SoundConfig = require(script.Parent.SoundConfig)

local DEFAULT_PAD_COLOR = Color3.fromRGB(247, 240, 226)
local DEMO_GOLD = Color3.fromRGB(255, 224, 96)
local CORRECT_GREEN = Color3.fromRGB(111, 212, 138)
local WRONG_CORAL = Color3.fromRGB(234, 102, 102)

export type ClientCircuitState = {
	Phase: string,
	RoundId: number,
	DifficultyId: string,
	Sequence: { string }?,
	TotalSteps: number,
	CompletedSteps: number,
	CompletedLetters: { string },
	Mistakes: number,
	MaxMistakes: number,
	UsedHint: boolean,
	DemoStepIndex: number,
	DemoLetter: string?,
	LastEvent: string?,
	LastCoinsReward: number,
	LastPerfectBonus: number,
	LastBondReward: number,
}

type StateListener = (ClientCircuitState) -> ()

local SchoolCircuitController = {}

local initialized = false
local remotesRef: any = nil
local stateRef: any = nil

local listeners: { StateListener } = {}
local demoToken = 0
local markerFlashTokens: { [string]: number } = {}
local lastSentAt = 0
local insideMarker: string? = nil
local guideOrb: BasePart? = nil

local currentState: ClientCircuitState = {
	Phase = "Idle",
	RoundId = 0,
	DifficultyId = "calf_trail",
	Sequence = nil,
	TotalSteps = 0,
	CompletedSteps = 0,
	CompletedLetters = {},
	Mistakes = 0,
	MaxMistakes = 3,
	UsedHint = false,
	DemoStepIndex = 0,
	DemoLetter = nil,
	LastEvent = nil,
	LastCoinsReward = 0,
	LastPerfectBonus = 0,
	LastBondReward = 0,
}

local function notifyListeners()
	local snapshot = table.clone(listeners)
	for _, cb in snapshot do
		task.spawn(cb, currentState)
	end
end

local function destroyGuideOrb()
	if guideOrb then
		guideOrb:Destroy()
		guideOrb = nil
	end
end

local function getMarkerModel(letter: string): Model?
	local folder = Workspace:FindFirstChild("SchoolMarkers")
	if not folder then
		return nil
	end
	local model = folder:FindFirstChild("Marker_" .. letter)
	if model and model:IsA("Model") then
		return model
	end
	return nil
end

local function setMarkerVisual(
	letter: string,
	padColor: Color3,
	beaconColor: Color3,
	beaconTransparency: number,
	billboardText: string?
)
	local model = getMarkerModel(letter)
	if not model then
		return
	end
	local pad = model:FindFirstChild("RingPad")
	if pad and pad:IsA("BasePart") then
		pad.Color = padColor
	end
	local beacon = model:FindFirstChild("BeaconColumn")
	if beacon and beacon:IsA("BasePart") then
		beacon.Color = beaconColor
		beacon.Transparency = beaconTransparency
		local gui = beacon:FindFirstChild("StepBillboard")
		if gui and gui:IsA("BillboardGui") then
			if billboardText and billboardText ~= "" then
				local label = gui:FindFirstChild("Label")
				if label and label:IsA("TextLabel") then
					label.Text = billboardText
				end
				gui.Enabled = true
			else
				gui.Enabled = false
			end
		end
	end
end

local function resetMarkers()
	local folder = Workspace:FindFirstChild("SchoolMarkers")
	if not folder then
		return
	end
	for _, child in folder:GetChildren() do
		local letter = child:GetAttribute("Letter")
		if type(letter) == "string" then
			markerFlashTokens[letter] = (markerFlashTokens[letter] or 0) + 1
			setMarkerVisual(letter, DEFAULT_PAD_COLOR, DEMO_GOLD, 1, nil)
		end
	end
end

local function flashMarker(letter: string, color: Color3, labelText: string?, duration: number)
	local token = (markerFlashTokens[letter] or 0) + 1
	markerFlashTokens[letter] = token
	setMarkerVisual(letter, color, color, 0.25, labelText)

	task.delay(duration, function()
		if markerFlashTokens[letter] == token then
			setMarkerVisual(letter, DEFAULT_PAD_COLOR, color, 1, nil)
		end
	end)
end

local function createGuideOrb(startPos: Vector3): BasePart
	destroyGuideOrb()

	local orb = Instance.new("Part")
	orb.Name = "SchoolGuideOrb"
	orb.Shape = Enum.PartType.Ball
	orb.Size = Vector3.new(2.2, 2.2, 2.2)
	orb.Color = Color3.fromRGB(255, 232, 118)
	orb.Material = Enum.Material.Neon
	orb.Anchored = true
	orb.CanCollide = false
	orb.CastShadow = false
	orb.Position = startPos
	orb.Parent = Workspace

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 232, 118)
	light.Brightness = 2.0
	light.Range = 16
	light.Shadows = false
	light.Parent = orb

	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 240, 148), Color3.fromRGB(132, 226, 196))
	emitter.LightEmission = 0.9
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Lifetime = NumberRange.new(0.6, 1.0)
	emitter.Speed = NumberRange.new(0.5, 1.8)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 18
	emitter.Parent = orb

	local attTop = Instance.new("Attachment")
	attTop.Position = Vector3.new(0, 0.7, 0)
	attTop.Parent = orb

	local attBot = Instance.new("Attachment")
	attBot.Position = Vector3.new(0, -0.7, 0)
	attBot.Parent = orb

	local trail = Instance.new("Trail")
	trail.Attachment0 = attTop
	trail.Attachment1 = attBot
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 234, 128), Color3.fromRGB(122, 214, 188))
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Lifetime = 1.2
	trail.LightEmission = 0.85
	trail.Parent = orb

	guideOrb = orb
	return orb
end

local function runTeachingDemo(roundId: number, sequence: { string })
	demoToken += 1
	local myToken = demoToken
	resetMarkers()
	destroyGuideOrb()

	local firstModel = getMarkerModel(sequence[1])
	local firstPad = if firstModel then firstModel:FindFirstChild("RingPad") else nil
	if not firstPad or not firstPad:IsA("BasePart") then
		return
	end

	local orb = createGuideOrb(firstPad.Position + Vector3.new(0, 4.2, 0))

	for i, letter in sequence do
		if demoToken ~= myToken or currentState.RoundId ~= roundId then
			destroyGuideOrb()
			return
		end

		local model = getMarkerModel(letter)
		local pad = if model then model:FindFirstChild("RingPad") else nil
		if pad and pad:IsA("BasePart") then
			local targetPos = pad.Position + Vector3.new(0, 4.2, 0)
			if i > 1 then
				local tween = TweenService:Create(
					orb,
					TweenInfo.new(0.65, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
					{ Position = targetPos }
				)
				tween:Play()
				task.wait(0.68)
				if demoToken ~= myToken or currentState.RoundId ~= roundId then
					destroyGuideOrb()
					return
				end
			else
				orb.Position = targetPos
			end

			currentState.DemoStepIndex = i
			currentState.DemoLetter = letter
			notifyListeners()

			setMarkerVisual(
				letter,
				DEMO_GOLD,
				DEMO_GOLD,
				0.25,
				string.format("%d  %s", i, Icons.Markers[letter] or letter)
			)
			SoundConfig.Play("Hurdle", nil, 0.88 + (i - 1) * 0.08)

			task.wait(1.15)
			if demoToken ~= myToken or currentState.RoundId ~= roundId then
				destroyGuideOrb()
				return
			end

			setMarkerVisual(letter, DEFAULT_PAD_COLOR, DEMO_GOLD, 1, nil)
		end
	end

	destroyGuideOrb()
	resetMarkers()
	SoundConfig.Play("Whistle")

	if remotesRef and remotesRef.SchoolCircuitAction and currentState.RoundId == roundId then
		remotesRef.SchoolCircuitAction:FireServer({
			Action = "BeginRepeat",
			RoundId = roundId,
		})
	end
end

local function handleStateUpdate(payload: any)
	if type(payload) ~= "table" then
		return
	end

	local prevEvent = payload.Event
	currentState.Phase = if type(payload.Phase) == "string" then payload.Phase else "Idle"
	if type(payload.RoundId) == "number" then
		currentState.RoundId = payload.RoundId
	end
	if type(payload.DifficultyId) == "string" then
		currentState.DifficultyId = payload.DifficultyId
	end
	currentState.Sequence = if type(payload.Sequence) == "table" then payload.Sequence else nil
	currentState.TotalSteps = if type(payload.TotalSteps) == "number" then payload.TotalSteps else 0
	currentState.CompletedSteps = if type(payload.CompletedSteps) == "number"
		then payload.CompletedSteps
		else 0
	currentState.CompletedLetters = if type(payload.CompletedLetters) == "table"
		then payload.CompletedLetters
		else {}
	currentState.Mistakes = if type(payload.Mistakes) == "number" then payload.Mistakes else 0
	currentState.MaxMistakes = if type(payload.MaxMistakes) == "number"
		then payload.MaxMistakes
		else 3
	currentState.UsedHint = payload.UsedHint == true
	currentState.LastEvent = if type(prevEvent) == "string" then prevEvent else nil

	if type(payload.CoinsReward) == "number" then
		currentState.LastCoinsReward = payload.CoinsReward
	end
	if type(payload.PerfectBonus) == "number" then
		currentState.LastPerfectBonus = payload.PerfectBonus
	end
	if type(payload.BondReward) == "number" then
		currentState.LastBondReward = payload.BondReward
	end

	local touchedLetter = if type(payload.TouchedLetter) == "string"
		then payload.TouchedLetter
		else nil

	if prevEvent == "started" or prevEvent == "replaying" then
		insideMarker = nil
		currentState.DemoStepIndex = 0
		currentState.DemoLetter = nil
		currentState.LastCoinsReward = 0
		currentState.LastPerfectBonus = 0
		currentState.LastBondReward = 0
		if currentState.Sequence and #currentState.Sequence > 0 then
			task.spawn(runTeachingDemo, currentState.RoundId, currentState.Sequence)
		end
	elseif prevEvent == "repeat_begin" then
		insideMarker = nil
	elseif prevEvent == "correct" and touchedLetter then
		flashMarker(touchedLetter, CORRECT_GREEN, Icons.Yes, 0.85)
		SoundConfig.Play("Hurdle", nil, 0.92 + (currentState.CompletedSteps - 1) * 0.08)
	elseif prevEvent == "wrong" and touchedLetter then
		flashMarker(touchedLetter, WRONG_CORAL, Icons.No, 0.95)
		SoundConfig.Play("ButtonClick", nil, 0.55)
	elseif prevEvent == "completed" then
		demoToken += 1
		destroyGuideOrb()
		if touchedLetter then
			flashMarker(touchedLetter, CORRECT_GREEN, Icons.Party, 1.4)
		end
	elseif prevEvent == "failed" then
		demoToken += 1
		destroyGuideOrb()
		if touchedLetter then
			flashMarker(touchedLetter, WRONG_CORAL, Icons.Again, 1.2)
		end
	elseif prevEvent == "cancelled" then
		demoToken += 1
		destroyGuideOrb()
		resetMarkers()
		insideMarker = nil
	end

	notifyListeners()
end

local function onHeartbeat()
	if currentState.Phase ~= "Repeating" or not remotesRef or not stateRef then
		return
	end
	local mountedId = stateRef.GetMountedMooseId()
	if not mountedId then
		return
	end
	local mooseFolder = Workspace:FindFirstChild("Moose")
	local mooseModel = if mooseFolder
		then mooseFolder:FindFirstChild("Moose_" .. mountedId)
		else nil
	local mooseRoot = if mooseModel then mooseModel:FindFirstChild("HumanoidRootPart") else nil
	if not mooseRoot or not mooseRoot:IsA("BasePart") then
		return
	end

	local markersFolder = Workspace:FindFirstChild("SchoolMarkers")
	if not markersFolder then
		return
	end

	local mPos = mooseRoot.Position
	if insideMarker then
		local prevModel = markersFolder:FindFirstChild("Marker_" .. insideMarker)
		local prevPad = if prevModel then prevModel:FindFirstChild("RingPad") else nil
		if prevPad and prevPad:IsA("BasePart") then
			local dx = mPos.X - prevPad.Position.X
			local dz = mPos.Z - prevPad.Position.Z
			if math.sqrt(dx * dx + dz * dz) > 10.5 then
				insideMarker = nil
			end
		else
			insideMarker = nil
		end
		return
	end

	if os.clock() - lastSentAt < 0.45 then
		return
	end

	for _, markerModel in markersFolder:GetChildren() do
		local letter = markerModel:GetAttribute("Letter")
		local pad = markerModel:FindFirstChild("RingPad")
		if type(letter) == "string" and pad and pad:IsA("BasePart") then
			local dx = mPos.X - pad.Position.X
			local dz = mPos.Z - pad.Position.Z
			if math.sqrt(dx * dx + dz * dz) <= 7.5 then
				insideMarker = letter
				lastSentAt = os.clock()
				remotesRef.SchoolCircuitAction:FireServer({
					Action = "TouchMarker",
					RoundId = currentState.RoundId,
					Letter = letter,
				})
				return
			end
		end
	end
end

function SchoolCircuitController.Init(remotes: any, stateController: any)
	remotesRef = remotes
	stateRef = stateController
	if initialized then
		return
	end
	initialized = true

	if remotes.SchoolCircuitState then
		remotes.SchoolCircuitState.OnClientEvent:Connect(handleStateUpdate)
	end
	RunService.Heartbeat:Connect(onHeartbeat)
end

function SchoolCircuitController.GetState(): ClientCircuitState
	return currentState
end

function SchoolCircuitController.OnStateChanged(cb: StateListener): () -> ()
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

function SchoolCircuitController.StartCircuit(difficultyId: string)
	if remotesRef and remotesRef.SchoolCircuitAction then
		remotesRef.SchoolCircuitAction:FireServer({
			Action = "Start",
			DifficultyId = difficultyId,
		})
	end
end

function SchoolCircuitController.ReplayDemo()
	if remotesRef and remotesRef.SchoolCircuitAction then
		remotesRef.SchoolCircuitAction:FireServer({
			Action = "ReplayDemo",
			RoundId = currentState.RoundId,
		})
	end
end

function SchoolCircuitController.CancelCircuit()
	demoToken += 1
	destroyGuideOrb()
	resetMarkers()
	insideMarker = nil
	if remotesRef and remotesRef.SchoolCircuitAction then
		remotesRef.SchoolCircuitAction:FireServer({
			Action = "Cancel",
		})
	end
	currentState.Phase = "Idle"
	currentState.LastEvent = "cancelled"
	notifyListeners()
end

return SchoolCircuitController
