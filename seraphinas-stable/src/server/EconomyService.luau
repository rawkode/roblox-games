--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CareLogic = require(ReplicatedStorage.Shared.CareLogic)
local Config = require(ReplicatedStorage.Shared.Config)
local EconomyLogic = require(ReplicatedStorage.Shared.EconomyLogic)
local HorseCatalog = require(ReplicatedStorage.Shared.HorseCatalog)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local HorseBuilder = require(script.Parent.HorseBuilder)

type RemoteMap = Remotes.RemoteMap

local HURDLE_VERIFY_RANGE = 24
local VALID_PANELS: { [string]: boolean } = {
	Adoption = true,
	TackShop = true,
	Stable = true,
}

local EconomyService = {}

local remotesRef: RemoteMap? = nil
local dataServiceRef: any = nil
local horseServiceRef: any = nil
local plotServiceRef: any = nil
local ridingServiceRef: any = nil

local hurdleCooldowns: { [string]: number } = {}
local activeCoins: { [Instance]: boolean } = {}
local wiredCoins: { [Instance]: boolean } = {}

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

local function handleAdoptHorse(player: Player, payload: any)
	if type(payload) ~= "table" then
		return
	end

	local data = dataServiceRef.GetData(player)
	if not data then
		return
	end

	local breedId = payload.BreedId
	local coatId = payload.CoatId
	local markingId = payload.MarkingId
	local maneId = payload.ManeId

	if
		type(breedId) ~= "string"
		or type(coatId) ~= "string"
		or type(markingId) ~= "string"
		or type(maneId) ~= "string"
	then
		dataServiceRef.Notify(player, "Please choose a valid breed and appearance.", "error")
		return
	end

	local valid, err = EconomyLogic.ValidateHorseCustomization(breedId, coatId, markingId, maneId)
	if not valid then
		dataServiceRef.Notify(player, err or "Invalid horse customization.", "error")
		return
	end

	local hasFree, stallIndex = EconomyLogic.HasFreeStall(data)
	if not hasFree or not stallIndex then
		dataServiceRef.Notify(
			player,
			"All unlocked stalls are full! Unlock another stall first.",
			"warning"
		)
		return
	end

	local cost = EconomyLogic.CalculateAdoptionCost(breedId, coatId, markingId, maneId)
	if not cost then
		return
	end
	if data.Coins < cost then
		dataServiceRef.Notify(
			player,
			string.format("You need %d Horseshoes to adopt this horse.", cost),
			"warning"
		)
		return
	end

	local breedInfo = HorseCatalog.BreedsById[breedId]
	local filteredName = horseServiceRef.FilterHorseName(player, payload.Name, breedInfo.Name)

	data.Coins -= cost
	data.HasClaimedStarter = true

	local horseId = HttpService:GenerateGUID(false)
	local horseRecord = EconomyLogic.CreateHorseRecord(
		horseId,
		filteredName,
		breedId,
		coatId,
		markingId,
		maneId,
		stallIndex,
		os.time()
	)
	table.insert(data.Horses, horseRecord)
	data.ActiveHorseId = horseRecord.Id
	dataServiceRef.MarkDirty(player)

	horseServiceRef.SpawnSingleHorse(player, horseRecord)

	local plot = plotServiceRef.GetPlayerPlot(player)
	if plot and plot.Model then
		plotServiceRef.UpdateStallNameplate(plot.Model, stallIndex, horseRecord.Name)
	end

	if remotesRef then
		remotesRef.CareFX:FireAllClients({
			HorseId = horseRecord.Id,
			Action = "Adopt",
			PlayerUserId = player.UserId,
		})
	end

	dataServiceRef.SyncClient(player)
	dataServiceRef.Notify(
		player,
		string.format(
			"Congratulations! %s joined your stable in Stall %d!",
			horseRecord.Name,
			stallIndex
		),
		"success"
	)
end

local function handleUnlockStall(player: Player)
	local data = dataServiceRef.GetData(player)
	if not data then
		return
	end

	local canUnlock, nextStall, cost, err = EconomyLogic.CanUnlockNextStall(data)
	if not canUnlock or not nextStall or not cost then
		dataServiceRef.Notify(player, err or "Cannot unlock another stall right now.", "warning")
		return
	end

	data.Coins -= cost
	data.UnlockedStalls = nextStall
	dataServiceRef.MarkDirty(player)
	plotServiceRef.UpdateUnlockedStalls(player, nextStall)

	dataServiceRef.SyncClient(player)
	dataServiceRef.Notify(
		player,
		string.format("Stall %d is now unlocked and ready!", nextStall),
		"success"
	)
end

local function handleBuyTreat(player: Player, payload: any)
	if type(payload) ~= "table" then
		return
	end

	local data = dataServiceRef.GetData(player)
	if not data then
		return
	end

	local treatId = payload.TreatId
	if type(treatId) ~= "string" then
		return
	end

	local treatInfo = HorseCatalog.TreatsById[treatId]
	if not treatInfo or treatInfo.Infinite then
		dataServiceRef.Notify(player, "That treat isn't for sale.", "error")
		return
	end

	local rawQty = payload.Quantity
	local qty = 1
	if
		type(rawQty) == "number"
		and rawQty == rawQty
		and rawQty ~= math.huge
		and rawQty ~= -math.huge
	then
		qty = math.clamp(math.floor(rawQty), 1, 20)
	end

	local totalCost = treatInfo.Price * qty
	if data.Coins < totalCost then
		dataServiceRef.Notify(
			player,
			string.format("You need %d Horseshoes for that!", totalCost),
			"warning"
		)
		return
	end

	data.Coins -= totalCost
	data.Treats[treatId] = (data.Treats[treatId] or 0) + qty
	dataServiceRef.MarkDirty(player)

	dataServiceRef.SyncClient(player)
	dataServiceRef.Notify(player, string.format("Bought %dx %s!", qty, treatInfo.Name), "success")
end

local function handleBuyTackItem(player: Player, payload: any)
	if type(payload) ~= "table" then
		return
	end

	local data = dataServiceRef.GetData(player)
	if not data then
		return
	end

	local rawType = payload.ItemType
	local itemId = payload.ItemId
	if type(rawType) ~= "string" or type(itemId) ~= "string" then
		return
	end

	local lowerType = string.lower(rawType)
	if lowerType == "color" then
		local info = HorseCatalog.TackColorsById[itemId]
		if not info then
			dataServiceRef.Notify(player, "That tack color wasn't found.", "error")
			return
		end
		if EconomyLogic.IsTackUnlocked(data, "color", itemId) then
			dataServiceRef.Notify(player, "You already own " .. info.Name .. "!", "info")
			return
		end
		if data.Coins < info.Price then
			dataServiceRef.Notify(
				player,
				string.format("You need %d Horseshoes for %s.", info.Price, info.Name),
				"warning"
			)
			return
		end

		data.Coins -= info.Price
		data.UnlockedTack.Colors[itemId] = true
		dataServiceRef.MarkDirty(player)
		dataServiceRef.SyncClient(player)
		dataServiceRef.Notify(
			player,
			string.format("Unlocked %s tack color!", info.Name),
			"success"
		)
	elseif lowerType == "accessory" then
		local info = HorseCatalog.AccessoriesById[itemId]
		if not info then
			dataServiceRef.Notify(player, "That accessory wasn't found.", "error")
			return
		end
		if EconomyLogic.IsTackUnlocked(data, "accessory", itemId) then
			dataServiceRef.Notify(player, "You already own " .. info.Name .. "!", "info")
			return
		end
		if data.Coins < info.Price then
			dataServiceRef.Notify(
				player,
				string.format("You need %d Horseshoes for %s.", info.Price, info.Name),
				"warning"
			)
			return
		end

		data.Coins -= info.Price
		data.UnlockedTack.Accessories[itemId] = true
		dataServiceRef.MarkDirty(player)
		dataServiceRef.SyncClient(player)
		dataServiceRef.Notify(player, string.format("Unlocked %s!", info.Name), "success")
	else
		dataServiceRef.Notify(player, "Unknown tack item type.", "error")
	end
end

local function handleUpdateHorseTack(player: Player, payload: any)
	if type(payload) ~= "table" then
		return
	end

	local data = dataServiceRef.GetData(player)
	if not data then
		return
	end

	local horseId = payload.HorseId
	local tack = payload.Tack
	if type(horseId) ~= "string" or type(tack) ~= "table" then
		return
	end

	local horse = horseServiceRef.GetHorseData(player, horseId)
	if not horse then
		dataServiceRef.Notify(player, "Horse not found in your stable.", "error")
		return
	end

	local saddleId = tack.SaddleColorId
	local blanketId = tack.BlanketColorId
	local bridleId = tack.BridleColorId
	local accessoryId = tack.AccessoryId

	if
		type(saddleId) ~= "string"
		or type(blanketId) ~= "string"
		or type(bridleId) ~= "string"
		or type(accessoryId) ~= "string"
	then
		dataServiceRef.Notify(player, "Invalid tack selection.", "error")
		return
	end

	if
		not EconomyLogic.IsTackUnlocked(data, "color", saddleId)
		or not EconomyLogic.IsTackUnlocked(data, "color", blanketId)
		or not EconomyLogic.IsTackUnlocked(data, "color", bridleId)
		or not EconomyLogic.IsTackUnlocked(data, "accessory", accessoryId)
	then
		dataServiceRef.Notify(player, "Unlock that tack item in the shop first!", "warning")
		return
	end

	horse.Tack = {
		SaddleColorId = saddleId,
		BlanketColorId = blanketId,
		BridleColorId = bridleId,
		AccessoryId = accessoryId,
	}
	dataServiceRef.MarkDirty(player)

	local model = horseServiceRef.GetHorseModel(horseId)
	if model then
		HorseBuilder.ApplyTack(model, horse.Tack)
	end

	dataServiceRef.SyncClient(player)
	dataServiceRef.Notify(player, string.format("Updated %s's tack!", horse.Name), "success")
end

local function findPlotOwnerFromInstance(inst: Instance?): number?
	local current = inst
	while current and current ~= Workspace do
		local ownerAttr = current:GetAttribute("OwnerUserId")
		if type(ownerAttr) == "number" then
			return ownerAttr
		end
		current = current.Parent
	end
	return nil
end

local function handleOpenPanelPrompt(prompt: ProximityPrompt, player: Player)
	local panelName = prompt:GetAttribute("OpenPanel")
	if type(panelName) ~= "string" or not VALID_PANELS[panelName] then
		return
	end

	if panelName == "Stable" then
		local ownerUserId = findPlotOwnerFromInstance(prompt)
		if ownerUserId and ownerUserId ~= 0 and ownerUserId ~= player.UserId then
			dataServiceRef.Notify(player, "That board belongs to another rider's stable!", "info")
			return
		end
	end

	if remotesRef then
		remotesRef.OpenUI:FireClient(player, panelName)
	end
end

local function findHurdleModel(hurdleId: number): Instance?
	local hurdlesFolder = Workspace:FindFirstChild("ArenaHurdles")
	if not hurdlesFolder then
		return nil
	end

	local named = hurdlesFolder:FindFirstChild("Hurdle_" .. tostring(hurdleId))
	if named then
		return named
	end

	for _, child in hurdlesFolder:GetChildren() do
		local trigger = child:FindFirstChild("JumpTrigger", true)
		if trigger and trigger:GetAttribute("HurdleId") == hurdleId then
			return child
		end
	end

	return nil
end

local function handleHurdleCleared(player: Player, payload: any)
	local hurdleId: number? = nil
	if type(payload) == "table" then
		if type(payload.HurdleId) == "number" then
			hurdleId = math.floor(payload.HurdleId)
		end
	elseif type(payload) == "number" then
		hurdleId = math.floor(payload)
	end

	if not hurdleId then
		return
	end

	local mountedHorseId = ridingServiceRef.GetMountedHorseId(player)
	if not mountedHorseId then
		return
	end

	local model = horseServiceRef.GetHorseModel(mountedHorseId)
	local data = dataServiceRef.GetData(player)
	local horse = horseServiceRef.GetHorseData(player, mountedHorseId)
	if not model or not model.PrimaryPart or not data or not horse then
		return
	end

	local hurdle = findHurdleModel(hurdleId)
	if not hurdle then
		return
	end

	local trigger = hurdle:FindFirstChild("JumpTrigger", true)
	if not trigger or not trigger:IsA("BasePart") then
		return
	end

	local horseDist = (model.PrimaryPart.Position - trigger.Position).Magnitude
	local charRoot = getCharacterRoot(player)
	local charDist = if charRoot
		then (charRoot.Position - trigger.Position).Magnitude
		else math.huge
	if math.min(horseDist, charDist) > HURDLE_VERIFY_RANGE then
		return
	end

	local cdKey = string.format("%d_%d", player.UserId, hurdleId)
	local now = os.clock()
	local expiry = hurdleCooldowns[cdKey]
	if expiry and now < expiry then
		return
	end
	hurdleCooldowns[cdKey] = now + Config.HURDLE_COOLDOWN

	local prevLevel = CareLogic.CalculateBondLevel(horse.Stats.BondXP)
	horse.Stats.BondXP += Config.HURDLE_REWARD_BOND
	local newLevel = CareLogic.CalculateBondLevel(horse.Stats.BondXP)
	horse.Stats.BondLevel = newLevel
	local leveledUp = newLevel > prevLevel

	data.Coins += Config.HURDLE_REWARD_COINS
	dataServiceRef.MarkDirty(player)

	HorseBuilder.SyncAttributes(model, horse)
	HorseBuilder.UpdateOverhead(model, horse)

	if remotesRef then
		remotesRef.CareFX:FireAllClients({
			HorseId = mountedHorseId,
			Action = "Hurdle",
			CoinsEarned = Config.HURDLE_REWARD_COINS,
			BondGained = Config.HURDLE_REWARD_BOND,
			LeveledUp = leveledUp,
			NewBondLevel = newLevel,
			PlayerUserId = player.UserId,
		})
	end

	dataServiceRef.Notify(
		player,
		string.format(
			"Clean jump! +%d Horseshoes & +%d Bond XP!",
			Config.HURDLE_REWARD_COINS,
			Config.HURDLE_REWARD_BOND
		),
		"success"
	)
	if leveledUp then
		dataServiceRef.Notify(
			player,
			string.format("Bond Level %d reached with %s!", newLevel, horse.Name),
			"success"
		)
	end

	dataServiceRef.SyncClient(player)
end

local function resolveTouchingPlayer(hit: BasePart): Player?
	local parent = hit.Parent
	if not parent then
		return nil
	end

	-- Direct character touch
	local directPlayer = Players:GetPlayerFromCharacter(parent)
	if directPlayer then
		return directPlayer
	end
	if parent.Parent then
		local accessoryPlayer = Players:GetPlayerFromCharacter(parent.Parent)
		if accessoryPlayer then
			return accessoryPlayer
		end
	end

	-- Mounted horse touch
	local horsesFolder = Workspace:FindFirstChild("Horses")
	if horsesFolder and hit:IsDescendantOf(horsesFolder) then
		local current: Instance? = parent
		while current and current ~= horsesFolder do
			local riderUserId = current:GetAttribute("RiderUserId")
			if type(riderUserId) == "number" and riderUserId > 0 then
				return Players:GetPlayerByUserId(riderUserId)
			end
			current = current.Parent
		end
	end

	return nil
end

local function setCoinVisualState(
	coin: Instance,
	visible: boolean,
	savedStates: { [Instance]: any }
)
	local function apply(inst: Instance)
		if inst:IsA("BasePart") or inst:IsA("Decal") or inst:IsA("Texture") then
			local visual = inst :: any
			if savedStates[inst] == nil then
				savedStates[inst] = visual.Transparency
			end
			visual.Transparency = if visible then savedStates[inst] else 1
		elseif
			inst:IsA("Light")
			or inst:IsA("BillboardGui")
			or inst:IsA("SurfaceGui")
			or inst:IsA("ParticleEmitter")
		then
			local toggleable = inst :: any
			if savedStates[inst] == nil then
				savedStates[inst] = toggleable.Enabled
			end
			toggleable.Enabled = if visible then savedStates[inst] else false
		end
	end

	apply(coin)
	for _, desc in coin:GetDescendants() do
		apply(desc)
	end
end

local function wireTrailCoin(coin: Instance)
	if wiredCoins[coin] then
		return
	end
	wiredCoins[coin] = true
	activeCoins[coin] = true

	local savedStates: { [Instance]: any } = {}

	local function onTouched(hit: BasePart)
		if not activeCoins[coin] then
			return
		end
		local player = resolveTouchingPlayer(hit)
		if not player then
			return
		end
		local data = dataServiceRef.GetData(player)
		if not data then
			return
		end

		activeCoins[coin] = false
		setCoinVisualState(coin, false, savedStates)

		data.Coins += Config.TRAIL_COIN_REWARD
		dataServiceRef.MarkDirty(player)
		dataServiceRef.SyncClient(player)
		dataServiceRef.Notify(
			player,
			string.format("Found a trail coin! +%d Horseshoes!", Config.TRAIL_COIN_REWARD),
			"success"
		)

		task.delay(Config.TRAIL_COIN_RESPAWN, function()
			if coin.Parent then
				setCoinVisualState(coin, true, savedStates)
				activeCoins[coin] = true
			else
				activeCoins[coin] = nil
				wiredCoins[coin] = nil
			end
		end)
	end

	if coin:IsA("BasePart") then
		coin.Touched:Connect(onTouched)
	else
		for _, desc in coin:GetDescendants() do
			if desc:IsA("BasePart") then
				desc.Touched:Connect(onTouched)
			end
		end
	end
end

local function wireTrailCoins()
	local folder = Workspace:FindFirstChild("TrailCoins")
	if not folder then
		return
	end

	for _, coin in folder:GetChildren() do
		wireTrailCoin(coin)
	end
	folder.ChildAdded:Connect(wireTrailCoin)
end

function EconomyService.Init(
	remotes: RemoteMap,
	dataService: any,
	horseService: any,
	plotService: any,
	ridingService: any
)
	remotesRef = remotes
	dataServiceRef = dataService
	horseServiceRef = horseService
	plotServiceRef = plotService
	ridingServiceRef = ridingService

	remotes.AdoptHorse.OnServerEvent:Connect(handleAdoptHorse)
	remotes.UnlockStall.OnServerEvent:Connect(handleUnlockStall)
	remotes.BuyTreat.OnServerEvent:Connect(handleBuyTreat)
	remotes.BuyTackItem.OnServerEvent:Connect(handleBuyTackItem)
	remotes.UpdateHorseTack.OnServerEvent:Connect(handleUpdateHorseTack)
	remotes.HurdleCleared.OnServerEvent:Connect(handleHurdleCleared)

	ProximityPromptService.PromptTriggered:Connect(handleOpenPanelPrompt)
	wireTrailCoins()

	Players.PlayerRemoving:Connect(function(player: Player)
		local prefix = tostring(player.UserId) .. "_"
		for key in hurdleCooldowns do
			if string.sub(key, 1, #prefix) == prefix then
				hurdleCooldowns[key] = nil
			end
		end
	end)
end

return EconomyService
