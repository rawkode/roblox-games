--!strict

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CareLogic = require(ReplicatedStorage.Shared.CareLogic)
local Config = require(ReplicatedStorage.Shared.Config)
local HorseCatalog = require(ReplicatedStorage.Shared.HorseCatalog)
local RateLimiter = require(ReplicatedStorage.Shared.RateLimiter)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

local HorseBuilder = require(script.Parent.HorseBuilder)

type CareActionType = Types.CareActionType
type RemoteMap = Remotes.RemoteMap

local VALID_ACTIONS: { [string]: boolean } = {
	Feed = true,
	Brush = true,
	Water = true,
	Hooves = true,
	Pet = true,
}

local ACTION_ANIMS: { [string]: string } = {
	Feed = "Eat",
	Water = "Eat",
	Brush = "Brush",
	Hooves = "Brush",
	Pet = "Pet",
}

local CARE_INTERACT_RANGE = 26
local PROMPT_HORSE_RANGE = 45
local DECAY_INTERVAL_SECONDS = 30
local NON_OWNER_PET_HAPPINESS = 5

local CareService = {}

local remotesRef: RemoteMap? = nil
local dataServiceRef: any = nil
local horseServiceRef: any = nil
local plotServiceRef: any = nil

local cooldowns: { [string]: number } = {}
local dirtyStalls: { [number]: { [number]: boolean } } = {}
local muckBuildup: { [number]: { [number]: number } } = {}
local seededFirstMuck: { [number]: boolean } = {}
local muckMsgIndex = 0
local limiter = RateLimiter.New()
local loopsStarted = false

local MUCK_MESSAGES = {
	"Ewww! You scooped Stall #%d! (+%d Horseshoes)",
	"Phew! Hold your nose—Stall #%d is sparkling fresh again! (+%d Horseshoes)",
	"Squish, scoop, done! Stall #%d smells like fresh hay! (+%d Horseshoes)",
	"Yuck! That was one stinky pile—great job! (+%d Horseshoes)",
}

local function ensurePlayerStallMap<T>(
	tbl: { [number]: { [number]: T } },
	userId: number
): { [number]: T }
	local existing = tbl[userId]
	if existing then
		return existing
	end
	local created: { [number]: T } = {}
	tbl[userId] = created
	return created
end

function CareService.GetDirtyStalls(player: Player): { [number]: boolean }
	local map = dirtyStalls[player.UserId]
	if not map then
		return {}
	end
	return table.clone(map)
end

function CareService.SetStallDirty(player: Player, stallIndex: number, isDirty: boolean)
	if stallIndex < 1 or stallIndex > Config.MAX_STALLS then
		return
	end
	local map = ensurePlayerStallMap(dirtyStalls, player.UserId)
	if isDirty then
		map[stallIndex] = true
	else
		map[stallIndex] = nil
	end
	if plotServiceRef and plotServiceRef.GetPlayerPlot then
		local plot = plotServiceRef.GetPlayerPlot(player)
		if plot and plot.Model and plotServiceRef.SetStallMucky then
			plotServiceRef.SetStallMucky(plot.Model, stallIndex, isDirty)
		end
	end
end

local function addMuckBuildup(
	player: Player,
	stallIndex: number,
	seconds: number,
	horseName: string?
): boolean
	if stallIndex < 1 or stallIndex > Config.MAX_STALLS then
		return false
	end
	local userId = player.UserId
	local dMap = dirtyStalls[userId]
	if dMap and dMap[stallIndex] then
		return false
	end
	local bMap = ensurePlayerStallMap(muckBuildup, userId)
	local nextAmount = (bMap[stallIndex] or 0) + seconds
	if nextAmount >= Config.MUCK_BUILDUP_SECONDS then
		bMap[stallIndex] = 0
		CareService.SetStallDirty(player, stallIndex, true)
		local ownerPrefix = if horseName and horseName ~= "" then horseName .. "'s " else ""
		dataServiceRef.Notify(
			player,
			"Pew! "
				.. ownerPrefix
				.. string.format(
					"Stall #%d is getting stinky—time to muck it out! (Ew!)",
					stallIndex
				),
			"warning"
		)
		return true
	end
	bMap[stallIndex] = nextAmount
	return false
end

local function getCooldownKey(userId: number, horseId: string, action: string): string
	return string.format("%d_%s_%s", userId, horseId, action)
end

local function isOnCooldown(userId: number, horseId: string, action: string): (boolean, number)
	local key = getCooldownKey(userId, horseId, action)
	local expiry = cooldowns[key]
	if expiry then
		local remaining = expiry - os.clock()
		if remaining > 0 then
			return true, remaining
		end
	end
	return false, 0
end

local function setCooldown(userId: number, horseId: string, action: string, duration: number)
	cooldowns[getCooldownKey(userId, horseId, action)] = os.clock() + duration
end

local function getCharacterRoot(player: Player): BasePart?
	local char = player.Character
	if not char then
		return nil
	end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	return nil
end

local function clampStat(val: number): number
	if val < 0 then
		return 0
	end
	if val > 100 then
		return 100
	end
	return val
end

local function performCareInternal(
	player: Player,
	horseId: string,
	action: CareActionType,
	requestedTreatId: string?,
	skipDistanceCheck: boolean
)
	local remotes = remotesRef
	if not remotes then
		return
	end

	local model = horseServiceRef.GetHorseModel(horseId)
	if not model then
		dataServiceRef.Notify(player, "That horse isn't nearby right now.", "error")
		return
	end

	local horseRoot = model.PrimaryPart
	if not horseRoot then
		return
	end

	if not skipDistanceCheck then
		local charRoot = getCharacterRoot(player)
		if
			not charRoot
			or (charRoot.Position - horseRoot.Position).Magnitude > CARE_INTERACT_RANGE
		then
			dataServiceRef.Notify(player, "Walk a little closer to care for this horse!", "warning")
			return
		end
	end

	local ownerUserId = model:GetAttribute("OwnerUserId")
	local horseName = tostring(model:GetAttribute("HorseName") or "this horse")
	local isOwner = (ownerUserId == player.UserId)

	if not isOwner then
		if action ~= "Pet" then
			dataServiceRef.Notify(
				player,
				"Only " .. horseName .. "'s owner can do that, but you can still pet them!",
				"warning"
			)
			return
		end

		local onCd = isOnCooldown(player.UserId, horseId, "Pet")
		if onCd then
			dataServiceRef.Notify(
				player,
				"Give " .. horseName .. " a moment before petting again!",
				"info"
			)
			return
		end

		setCooldown(player.UserId, horseId, "Pet", Config.CARE_COOLDOWNS.Pet or 3)

		local ownerPlayer = if type(ownerUserId) == "number"
			then Players:GetPlayerByUserId(ownerUserId)
			else nil
		local bondLevel = tonumber(model:GetAttribute("BondLevel")) or 1
		if ownerPlayer then
			local ownerHorse = horseServiceRef.GetHorseData(ownerPlayer, horseId)
			if ownerHorse then
				ownerHorse.Stats.Happiness =
					clampStat(ownerHorse.Stats.Happiness + NON_OWNER_PET_HAPPINESS)
				dataServiceRef.MarkDirty(ownerPlayer)
				HorseBuilder.SyncAttributes(model, ownerHorse)
				HorseBuilder.ApplyCareVisuals(model, ownerHorse.Stats)
				HorseBuilder.UpdateOverhead(model, ownerHorse)
				dataServiceRef.SyncClient(ownerPlayer)
			end
		end

		horseServiceRef.SetTempAnimState(horseId, "Pet", 2.0)

		remotes.CareFX:FireAllClients({
			HorseId = horseId,
			Action = "Pet",
			CoinsEarned = 0,
			BondGained = 0,
			LeveledUp = false,
			NewBondLevel = bondLevel,
			PlayerUserId = player.UserId,
		})
		dataServiceRef.Notify(
			player,
			string.format("You gave %s a gentle pat!", horseName),
			"success"
		)
		return
	end

	-- Owner care path
	local data = dataServiceRef.GetData(player)
	local horseData = horseServiceRef.GetHorseData(player, horseId)
	if not data or not horseData then
		return
	end

	local onCd, remaining = isOnCooldown(player.UserId, horseId, action)
	if onCd then
		dataServiceRef.Notify(
			player,
			string.format(
				"Wait %.0fs before caring for %s like that again.",
				math.ceil(remaining),
				horseData.Name
			),
			"info"
		)
		return
	end

	-- Resolve treat for Feed (falls back gracefully to free hay if out of treats)
	local resolvedTreatId: string? = nil
	local fellBackToHay = false
	if action == "Feed" then
		local candidate = if type(requestedTreatId) == "string" and requestedTreatId ~= ""
			then requestedTreatId
			else Config.DEFAULT_TREAT_ID
		local treatInfo = HorseCatalog.TreatsById[candidate]
		if not treatInfo then
			candidate = Config.DEFAULT_TREAT_ID
			treatInfo = HorseCatalog.TreatsById[candidate]
		end

		if treatInfo and not treatInfo.Infinite then
			local ownedCount = data.Treats[candidate] or 0
			if ownedCount <= 0 then
				resolvedTreatId = Config.DEFAULT_TREAT_ID
				fellBackToHay = true
			else
				resolvedTreatId = candidate
			end
		else
			resolvedTreatId = Config.DEFAULT_TREAT_ID
		end
	end

	local result = CareLogic.ComputeCareAction(horseData.Stats, action, resolvedTreatId, os.time())
	if not result.Success then
		dataServiceRef.Notify(player, result.Error or "Could not complete care action.", "error")
		return
	end

	-- Consume treat if applicable
	if result.ConsumeTreat and result.UsedTreatId then
		local current = data.Treats[result.UsedTreatId] or 0
		data.Treats[result.UsedTreatId] = math.max(0, current - 1)
	end

	horseData.Stats = result.Stats
	data.Coins += result.CoinReward
	dataServiceRef.MarkDirty(player)

	local cdDuration = Config.CARE_COOLDOWNS[action] or 3
	setCooldown(player.UserId, horseId, action, cdDuration)

	HorseBuilder.SyncAttributes(model, horseData)
	HorseBuilder.ApplyCareVisuals(model, horseData.Stats)
	HorseBuilder.UpdateOverhead(model, horseData)

	local animState = ACTION_ANIMS[action]
	if animState then
		horseServiceRef.SetTempAnimState(horseId, animState, 2.5)
	end

	remotes.CareFX:FireAllClients({
		HorseId = horseId,
		Action = action,
		TreatId = result.UsedTreatId,
		CoinsEarned = result.CoinReward,
		BondGained = result.BondGain,
		LeveledUp = result.LeveledUp,
		NewBondLevel = result.NewBondLevel,
		PlayerUserId = player.UserId,
	})

	local msg: string
	if action == "Feed" then
		local usedInfo = if result.UsedTreatId
			then HorseCatalog.TreatsById[result.UsedTreatId]
			else nil
		local treatName = if usedInfo then usedInfo.Name else "Fresh Hay"
		if fellBackToHay then
			msg = string.format(
				"Out of treats! Gave %s %s (+%d coins).",
				horseData.Name,
				treatName,
				result.CoinReward
			)
		else
			msg = string.format(
				"%s loved the %s! (+%d coins)",
				horseData.Name,
				treatName,
				result.CoinReward
			)
		end
	elseif action == "Brush" then
		msg = string.format("%s is sparkling clean! (+%d coins)", horseData.Name, result.CoinReward)
	elseif action == "Water" then
		msg =
			string.format("%s enjoyed a cool drink! (+%d coins)", horseData.Name, result.CoinReward)
	elseif action == "Hooves" then
		msg = string.format(
			"Fresh hooves for %s! Speed boost active (+%d coins).",
			horseData.Name,
			result.CoinReward
		)
	else
		msg = string.format("%s feels so loved! (+%d coins)", horseData.Name, result.CoinReward)
	end

	dataServiceRef.Notify(player, msg, "success")
	if result.LeveledUp then
		dataServiceRef.Notify(
			player,
			string.format("Bond Level %d reached with %s!", result.NewBondLevel, horseData.Name),
			"success"
		)
	end

	if action == "Feed" then
		addMuckBuildup(player, horseData.StallIndex, Config.MUCK_FEED_BOOST_SECONDS, horseData.Name)
	end

	dataServiceRef.SyncClient(player)
end

local function handlePerformCare(player: Player, payload: any)
	if not limiter:Check(player.UserId, "PerformCare", 10, 5) then
		return
	end
	if type(payload) ~= "table" then
		return
	end
	local horseId = payload.HorseId
	local action = payload.Action
	if type(horseId) ~= "string" or type(action) ~= "string" or not VALID_ACTIONS[action] then
		return
	end

	local treatId: string? = if type(payload.TreatId) == "string" then payload.TreatId else nil
	performCareInternal(player, horseId, action :: CareActionType, treatId, false)
end

local function findNearestOwnedHorse(player: Player, origin: Vector3, maxDist: number): string?
	local horses = horseServiceRef.GetPlayerHorses(player)
	local bestId: string? = nil
	local bestDist = maxDist

	for _, model in horses do
		local root = model.PrimaryPart
		local horseId = model:GetAttribute("HorseId")
		if root and type(horseId) == "string" then
			local dist = (root.Position - origin).Magnitude
			if dist <= bestDist then
				bestDist = dist
				bestId = horseId
			end
		end
	end

	return bestId
end

local function findPlotAncestor(instance: Instance?): Model?
	local current = instance
	while current do
		if current:IsA("Model") and current:GetAttribute("OwnerUserId") ~= nil then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function handleMuckPrompt(prompt: ProximityPrompt, player: Player)
	local userId = player.UserId
	if not limiter:Check(userId, "MuckStall", 4, 4) then
		return
	end

	local rawIndex = prompt:GetAttribute("StallIndex")
	if type(rawIndex) ~= "number" or rawIndex < 1 or rawIndex > Config.MAX_STALLS then
		return
	end
	local stallIndex = math.floor(rawIndex)

	local plotModel = findPlotAncestor(prompt.Parent)
	if not plotModel then
		return
	end
	local ownerUserId = plotModel:GetAttribute("OwnerUserId")
	if ownerUserId ~= userId then
		dataServiceRef.Notify(
			player,
			"Whew! Good thing you don't have to scoop someone else's stall!",
			"info"
		)
		return
	end

	local dMap = dirtyStalls[userId]
	if not dMap or not dMap[stallIndex] then
		return
	end

	local data = dataServiceRef.GetData(player)
	if not data then
		return
	end

	dMap[stallIndex] = nil
	local bMap = ensurePlayerStallMap(muckBuildup, userId)
	bMap[stallIndex] = 0
	if plotServiceRef and plotServiceRef.SetStallMucky then
		plotServiceRef.SetStallMucky(plotModel, stallIndex, false)
	end

	local coinReward = Config.MUCK_REWARD_COINS
	data.Coins += coinReward

	local targetHorse: any = nil
	local bondGain = 0
	local leveledUp = false
	local newBondLevel = 1

	for _, horse in data.Horses do
		if horse.StallIndex == stallIndex then
			targetHorse = horse
			local prevLevel = CareLogic.CalculateBondLevel(horse.Stats.BondXP)
			horse.Stats.Cleanliness =
				clampStat(horse.Stats.Cleanliness + Config.MUCK_REWARD_CLEANLINESS)
			horse.Stats.Happiness = clampStat(horse.Stats.Happiness + Config.MUCK_REWARD_HAPPINESS)
			horse.Stats.BondXP += Config.MUCK_REWARD_BOND
			newBondLevel = CareLogic.CalculateBondLevel(horse.Stats.BondXP)
			horse.Stats.BondLevel = newBondLevel
			bondGain = Config.MUCK_REWARD_BOND
			leveledUp = newBondLevel > prevLevel

			local model = horseServiceRef.GetHorseModel(horse.Id)
			if model then
				HorseBuilder.SyncAttributes(model, horse)
				HorseBuilder.ApplyCareVisuals(model, horse.Stats)
				HorseBuilder.UpdateOverhead(model, horse)
			end
			break
		end
	end

	local muckPos: Vector3? = nil
	if plotServiceRef and plotServiceRef.GetStallMuckPosition then
		muckPos = plotServiceRef.GetStallMuckPosition(plotModel, stallIndex)
	end
	if not muckPos and prompt.Parent and prompt.Parent:IsA("BasePart") then
		muckPos = prompt.Parent.CFrame.Position
	end

	dataServiceRef.MarkDirty(player)

	local remotes = remotesRef
	if remotes then
		remotes.CareFX:FireAllClients({
			HorseId = if targetHorse then targetHorse.Id else "",
			Action = "Muck",
			CoinsEarned = coinReward,
			BondGained = bondGain,
			LeveledUp = leveledUp,
			NewBondLevel = newBondLevel,
			PlayerUserId = userId,
			Position = if muckPos then { muckPos.X, muckPos.Y, muckPos.Z } else nil,
		})
	end

	muckMsgIndex = (muckMsgIndex % #MUCK_MESSAGES) + 1
	dataServiceRef.Notify(
		player,
		string.format(MUCK_MESSAGES[muckMsgIndex], stallIndex, coinReward),
		"success"
	)
	if leveledUp and targetHorse then
		dataServiceRef.Notify(
			player,
			string.format("Bond Level %d reached with %s!", newBondLevel, targetHorse.Name),
			"success"
		)
	end

	dataServiceRef.SyncClient(player)
end

local function handlePromptTriggered(prompt: ProximityPrompt, player: Player)
	local promptAction = prompt:GetAttribute("Action")
	if promptAction == "MuckStall" then
		handleMuckPrompt(prompt, player)
		return
	end
	if promptAction ~= "HayBin" and promptAction ~= "WaterTrough" then
		return
	end

	local parentPart = prompt.Parent
	local origin: Vector3? = nil
	if parentPart and parentPart:IsA("BasePart") then
		origin = parentPart.Position
	elseif parentPart and parentPart:IsA("Attachment") then
		origin = parentPart.WorldPosition
	elseif parentPart and parentPart:IsA("Model") and parentPart.PrimaryPart then
		origin = parentPart.PrimaryPart.Position
	end

	if not origin then
		return
	end

	local nearestHorseId = findNearestOwnedHorse(player, origin, PROMPT_HORSE_RANGE)
	if not nearestHorseId then
		dataServiceRef.Notify(player, "Bring one of your horses closer to use this!", "warning")
		return
	end

	if promptAction == "HayBin" then
		performCareInternal(player, nearestHorseId, "Feed", Config.DEFAULT_TREAT_ID, true)
	else
		performCareInternal(player, nearestHorseId, "Water", nil, true)
	end
end

local function startDecayLoop()
	if loopsStarted then
		return
	end
	loopsStarted = true

	task.spawn(function()
		while true do
			task.wait(DECAY_INTERVAL_SECONDS)
			for _, player in Players:GetPlayers() do
				local userId = player.UserId
				local data = dataServiceRef.GetData(player)
				if not data or #data.Horses == 0 then
					continue
				end

				local dMap = dirtyStalls[userId]
				local minutes = DECAY_INTERVAL_SECONDS / 60
				local extraMult = math.max(0, Config.MUCK_DIRTY_DECAY_MULT - 1)

				for _, horse in data.Horses do
					local isStallDirty = dMap ~= nil and dMap[horse.StallIndex] == true
					horse.Stats = CareLogic.ApplyDecay(horse.Stats, DECAY_INTERVAL_SECONDS)
					if isStallDirty and horse.Location == "stall" and extraMult > 0 then
						horse.Stats.Cleanliness = clampStat(
							horse.Stats.Cleanliness
								- Config.STAT_DECAY_PER_MINUTE.Cleanliness * minutes * extraMult
						)
						horse.Stats.Happiness = clampStat(
							horse.Stats.Happiness
								- Config.STAT_DECAY_PER_MINUTE.Happiness * minutes * extraMult
						)
					elseif not isStallDirty then
						if not seededFirstMuck[userId] then
							seededFirstMuck[userId] = true
							local bMap = ensurePlayerStallMap(muckBuildup, userId)
							bMap[horse.StallIndex] = Config.MUCK_INITIAL_BUILDUP_SECONDS
						end
						addMuckBuildup(player, horse.StallIndex, DECAY_INTERVAL_SECONDS, horse.Name)
					end

					local model = horseServiceRef.GetHorseModel(horse.Id)
					if model then
						HorseBuilder.SyncAttributes(model, horse)
						HorseBuilder.ApplyCareVisuals(model, horse.Stats)
						HorseBuilder.UpdateOverhead(model, horse)
					end
				end

				dataServiceRef.MarkDirty(player)
				dataServiceRef.SyncClient(player)
			end
		end
	end)
end

function CareService.Init(remotes: RemoteMap, dataService: any, horseService: any, plotService: any)
	remotesRef = remotes
	dataServiceRef = dataService
	horseServiceRef = horseService
	plotServiceRef = plotService

	remotes.PerformCare.OnServerEvent:Connect(handlePerformCare)
	ProximityPromptService.PromptTriggered:Connect(handlePromptTriggered)
	Players.PlayerRemoving:Connect(function(player: Player)
		local userId = player.UserId
		limiter:ClearPlayer(userId)
		dirtyStalls[userId] = nil
		muckBuildup[userId] = nil
		seededFirstMuck[userId] = nil
		local prefix = tostring(userId) .. "_"
		for key in cooldowns do
			if string.sub(key, 1, #prefix) == prefix then
				cooldowns[key] = nil
			end
		end
	end)

	startDecayLoop()
end

return CareService
