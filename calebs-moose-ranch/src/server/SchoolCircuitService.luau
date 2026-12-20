--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CareLogic = require(ReplicatedStorage.Shared.CareLogic)
local Config = require(ReplicatedStorage.Shared.Config)
local Icons = require(ReplicatedStorage.Shared.Icons)
local RateLimiter = require(ReplicatedStorage.Shared.RateLimiter)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SchoolCircuitLogic = require(ReplicatedStorage.Shared.SchoolCircuitLogic)
local Types = require(ReplicatedStorage.Shared.Types)

local MooseBuilder = require(script.Parent.MooseBuilder)

type CircuitSession = Types.CircuitSession
type RemoteMap = Remotes.RemoteMap

local MARKER_VERIFY_RANGE = 14
local ARENA_AUTO_TELEPORT_DIST = 65

local SchoolCircuitService = {}

local remotesRef: RemoteMap? = nil
local dataServiceRef: any = nil
local mooseServiceRef: any = nil
local ridingServiceRef: any = nil

local sessions: { [number]: CircuitSession } = {}
local nextRoundId = 0
local limiter = RateLimiter.New()
local initialized = false

local function getPartPosition(part: BasePart): Vector3
	-- Use CFrame.Position for compatibility with headless Lune Roblox mocks
	return part.CFrame.Position
end

local function xzDistance(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function findMarkerPad(letter: string): BasePart?
	local markersFolder = Workspace:FindFirstChild("SchoolMarkers")
	if not markersFolder then
		return nil
	end
	local markerModel = markersFolder:FindFirstChild("Marker_" .. letter)
	if not markerModel then
		return nil
	end
	local pad = markerModel:FindFirstChild("RingPad")
	if pad and pad:IsA("BasePart") then
		return pad
	end
	return nil
end

local function syncToPlayer(player: Player, session: CircuitSession?, extra: { [string]: any }?)
	local remotes = remotesRef
	if not remotes or not remotes.SchoolCircuitState then
		return
	end

	local payload: { [string]: any }
	if session then
		payload = SchoolCircuitLogic.BuildClientSnapshot(session) :: any
	else
		payload = {
			Phase = "Idle",
			TotalSteps = 0,
			CompletedSteps = 0,
			CompletedLetters = {},
			Mistakes = 0,
			MaxMistakes = 3,
			UsedHint = false,
		}
	end

	if extra then
		for k, v in extra do
			payload[k] = v
		end
	end

	remotes.SchoolCircuitState:FireClient(player, payload)
end

local function handleStart(player: Player, payload: any)
	local userId = player.UserId
	if not limiter:Check(userId, "SchoolStart", 3, 5) then
		return
	end

	local mountedId = if ridingServiceRef then ridingServiceRef.GetMountedMooseId(player) else nil
	local model = if mountedId and mooseServiceRef
		then mooseServiceRef.GetMooseModel(mountedId)
		else nil
	if not mountedId or not model or not model.PrimaryPart then
		dataServiceRef.Notify(
			player,
			"Mount one of your moose first to ride the Trail School circuit!",
			"warning",
			Icons.Ride
		)
		return
	end

	local diffId = if type(payload.DifficultyId) == "string"
			and SchoolCircuitLogic.DifficultiesById[payload.DifficultyId]
		then payload.DifficultyId
		else "calf_trail"
	local diff = SchoolCircuitLogic.DifficultiesById[diffId]

	local arenaPos = Config.WORLD_POSITIONS.Arena
	local arenaCenter = Vector3.new(arenaPos[1], arenaPos[2], arenaPos[3])
	if xzDistance(getPartPosition(model.PrimaryPart), arenaCenter) > ARENA_AUTO_TELEPORT_DIST then
		if ridingServiceRef and ridingServiceRef.TeleportMountedMooseTo then
			local startPos = Vector3.new(arenaPos[1], arenaPos[2] + 0.5, arenaPos[3] + 29)
			local lookTarget = Vector3.new(arenaPos[1], arenaPos[2] + 0.5, arenaPos[3] - 29)
			ridingServiceRef.TeleportMountedMooseTo(player, CFrame.lookAt(startPos, lookTarget))
		end
	end

	nextRoundId += 1
	local sequence = SchoolCircuitLogic.GenerateSequence(diff.Length)
	local session = SchoolCircuitLogic.CreateSession(nextRoundId, diffId, sequence, os.time())
	if not session then
		return
	end

	sessions[userId] = session
	syncToPlayer(player, session, { Event = "started" })
	dataServiceRef.Notify(
		player,
		string.format("Watch the golden orb! Remember all %d trail markers.", #sequence),
		"info",
		Icons.Watch
	)
end

local function handleBeginRepeat(player: Player, payload: any)
	local session = sessions[player.UserId]
	if not session then
		return
	end
	if type(payload.RoundId) == "number" and payload.RoundId ~= session.RoundId then
		return
	end
	if SchoolCircuitLogic.BeginRepeat(session) then
		syncToPlayer(player, session, { Event = "repeat_begin" })
		dataServiceRef.Notify(
			player,
			"Your turn! Ride the circuit from memory!",
			"info",
			Icons.YourTurn
		)
	end
end

local function handleReplayDemo(player: Player, payload: any)
	local userId = player.UserId
	if not limiter:Check(userId, "SchoolReplay", 2, 4) then
		return
	end
	local session = sessions[userId]
	if not session then
		return
	end
	if type(payload.RoundId) == "number" and payload.RoundId ~= session.RoundId then
		return
	end

	local ok, err = SchoolCircuitLogic.RequestReplayDemo(session)
	if not ok then
		dataServiceRef.Notify(
			player,
			err or "Cannot replay the demo right now.",
			"info",
			Icons.Watch
		)
		return
	end

	syncToPlayer(player, session, { Event = "replaying" })
	dataServiceRef.Notify(
		player,
		"Watch closely! This is your one ranger peek.",
		"info",
		Icons.Watch
	)
end

local function handleTouchMarker(player: Player, payload: any)
	local userId = player.UserId
	if not limiter:Check(userId, "SchoolTouch", 10, 5) then
		return
	end

	local session = sessions[userId]
	if not session or session.Phase ~= "Repeating" then
		return
	end
	if type(payload.RoundId) == "number" and payload.RoundId ~= session.RoundId then
		return
	end
	local letter = payload.Letter
	if type(letter) ~= "string" or not SchoolCircuitLogic.MarkersByLetter[letter] then
		return
	end

	local mountedId = if ridingServiceRef then ridingServiceRef.GetMountedMooseId(player) else nil
	local model = if mountedId and mooseServiceRef
		then mooseServiceRef.GetMooseModel(mountedId)
		else nil
	if not mountedId or not model or not model.PrimaryPart then
		return
	end

	local pad = findMarkerPad(letter)
	if not pad then
		return
	end

	if
		xzDistance(getPartPosition(model.PrimaryPart), getPartPosition(pad)) > MARKER_VERIFY_RANGE
	then
		return
	end

	local eval = SchoolCircuitLogic.EvaluateMarkerStep(session, letter)
	if eval.Result == "ignored" then
		return
	end

	if eval.Result == "correct" then
		syncToPlayer(player, session, {
			Event = "correct",
			TouchedLetter = letter,
		})
	elseif eval.Result == "wrong" then
		syncToPlayer(player, session, {
			Event = "wrong",
			TouchedLetter = letter,
		})
		dataServiceRef.Notify(
			player,
			string.format(
				"Not %s! (%d / %d mistakes)",
				letter,
				session.Mistakes,
				session.MaxMistakes
			),
			"warning",
			Icons.No
		)
	elseif eval.Result == "failed" then
		sessions[userId] = nil
		syncToPlayer(player, session, {
			Event = "failed",
			TouchedLetter = letter,
		})
		dataServiceRef.Notify(
			player,
			"Good try! Watch a fresh circuit and give it another go!",
			"warning",
			Icons.Again
		)
	elseif eval.Result == "completed" then
		sessions[userId] = nil

		local data = dataServiceRef.GetData(player)
		local moose = mooseServiceRef.GetMooseData(player, mountedId)
		local leveledUp = false
		local newBondLevel = 1

		if data then
			data.Coins += eval.CoinsReward
			data.SchoolCircuitsCompleted = (data.SchoolCircuitsCompleted or 0) + 1
			if moose then
				local prevLevel = CareLogic.CalculateBondLevel(moose.Stats.BondXP)
				moose.Stats.BondXP += eval.BondReward
				newBondLevel = CareLogic.CalculateBondLevel(moose.Stats.BondXP)
				moose.Stats.BondLevel = newBondLevel
				leveledUp = newBondLevel > prevLevel
				MooseBuilder.SyncAttributes(model, moose)
				MooseBuilder.UpdateOverhead(model, moose)
			end
			dataServiceRef.MarkDirty(player)
		end

		if remotesRef and remotesRef.CareFX then
			remotesRef.CareFX:FireAllClients({
				MooseId = mountedId,
				Action = "CircuitComplete",
				CoinsEarned = eval.CoinsReward,
				BondGained = eval.BondReward,
				LeveledUp = leveledUp,
				NewBondLevel = newBondLevel,
				PlayerUserId = userId,
			})
		end

		syncToPlayer(player, session, {
			Event = "completed",
			TouchedLetter = letter,
			CoinsReward = eval.CoinsReward,
			PerfectBonus = eval.PerfectBonus,
			BondReward = eval.BondReward,
		})

		if eval.PerfectBonus > 0 then
			dataServiceRef.Notify(
				player,
				string.format(
					"Perfect Memory! +%d Pinecones (includes +%d bonus) & +%d Bond XP!",
					eval.CoinsReward,
					eval.PerfectBonus,
					eval.BondReward
				),
				"reward",
				Icons.Party
			)
		else
			dataServiceRef.Notify(
				player,
				string.format(
					"Circuit complete! +%d Pinecones & +%d Bond XP!",
					eval.CoinsReward,
					eval.BondReward
				),
				"success",
				Icons.Party
			)
		end

		if leveledUp and moose then
			dataServiceRef.Notify(
				player,
				string.format("Bond Level %d reached with %s!", newBondLevel, moose.Name),
				"success",
				Icons.Bond
			)
		end

		dataServiceRef.SyncClient(player)
	end
end

local function handleCancel(player: Player)
	local userId = player.UserId
	if sessions[userId] then
		sessions[userId] = nil
		syncToPlayer(player, nil, { Event = "cancelled" })
	end
end

local function handleAction(player: Player, payload: any)
	if type(payload) ~= "table" or type(payload.Action) ~= "string" then
		return
	end

	local action = payload.Action
	if action == "Start" then
		handleStart(player, payload)
	elseif action == "BeginRepeat" then
		handleBeginRepeat(player, payload)
	elseif action == "ReplayDemo" then
		handleReplayDemo(player, payload)
	elseif action == "TouchMarker" then
		handleTouchMarker(player, payload)
	elseif action == "Cancel" then
		handleCancel(player)
	end
end

function SchoolCircuitService.GetSession(player: Player): CircuitSession?
	return sessions[player.UserId]
end

function SchoolCircuitService.Init(
	remotes: RemoteMap,
	dataService: any,
	mooseService: any,
	ridingService: any
)
	remotesRef = remotes
	dataServiceRef = dataService
	mooseServiceRef = mooseService
	ridingServiceRef = ridingService

	if remotes.SchoolCircuitAction then
		remotes.SchoolCircuitAction.OnServerEvent:Connect(handleAction)
	end

	if initialized then
		return
	end
	initialized = true

	if ridingService and ridingService.OnDismount then
		ridingService.OnDismount(function(player: Player)
			local userId = player.UserId
			if sessions[userId] then
				sessions[userId] = nil
				syncToPlayer(player, nil, { Event = "cancelled" })
				if dataServiceRef then
					dataServiceRef.Notify(
						player,
						"Trail School circuit paused because you dismounted.",
						"info",
						Icons.GetOff
					)
				end
			end
		end)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		local userId = player.UserId
		sessions[userId] = nil
		limiter:ClearPlayer(userId)
	end)
end

return SchoolCircuitService
