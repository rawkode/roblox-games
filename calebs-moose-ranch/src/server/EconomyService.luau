--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CareLogic = require(ReplicatedStorage.Shared.CareLogic)
local Config = require(ReplicatedStorage.Shared.Config)
local EconomyLogic = require(ReplicatedStorage.Shared.EconomyLogic)
local Icons = require(ReplicatedStorage.Shared.Icons)
local MonetizationConfig = require(ReplicatedStorage.Shared.MonetizationConfig)
local MooseCatalog = require(ReplicatedStorage.Shared.MooseCatalog)
local RateLimiter = require(ReplicatedStorage.Shared.RateLimiter)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local MooseBuilder = require(script.Parent.MooseBuilder)

type RemoteMap = Remotes.RemoteMap

local HURDLE_VERIFY_RANGE = 18
local HURDLE_GLOBAL_SPACING = 1.5
local TRAIL_COIN_VERIFY_RANGE = 18
local VALID_PANELS: { [string]: boolean } = {
	Adoption = true,
	GearShop = true,
	Ranch = true,
	RobuxShop = true,
	SchoolCircuit = true,
}

local EconomyService = {}

local remotesRef: RemoteMap? = nil
local dataServiceRef: any = nil
local mooseServiceRef: any = nil
local plotServiceRef: any = nil
local ridingServiceRef: any = nil

local hurdleCooldowns: { [string]: number } = {}
local lastAnyHurdleAt: { [number]: number } = {}
local playerCoinCooldowns: { [number]: { [number]: number } } = {}
local wiredCoins: { [Instance]: boolean } = {}
local adoptingInFlight: { [number]: boolean } = {}
local limiter = RateLimiter.New()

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

local function handleAdoptMoose(player: Player, payload: any)
	local userId = player.UserId
	if adoptingInFlight[userId] then
		dataServiceRef.Notify(
			player,
			"Please wait for your adoption to finish!",
			"info",
			Icons.Wait
		)
		return
	end
	if not limiter:Check(userId, "AdoptMoose", 2, 4) then
		return
	end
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
	local antlerId = payload.AntlerId

	if
		type(breedId) ~= "string"
		or type(coatId) ~= "string"
		or type(markingId) ~= "string"
		or type(antlerId) ~= "string"
	then
		dataServiceRef.Notify(player, "Please choose a valid breed and appearance.", "error")
		return
	end

	local valid, err = EconomyLogic.ValidateMooseCustomization(breedId, coatId, markingId, antlerId)
	if not valid then
		dataServiceRef.Notify(player, err or "Invalid moose customization.", "error")
		return
	end

	local hasFree, initialStallIndex = EconomyLogic.HasFreeStall(data)
	if not hasFree or not initialStallIndex then
		dataServiceRef.Notify(
			player,
			"All unlocked stalls are full! Unlock another stall first.",
			"warning",
			Icons.Stall .. Icons.No
		)
		return
	end

	local breedInfo = MooseCatalog.BreedsById[breedId]
	local isOwner = MonetizationConfig.IsOwner(player)
	if breedInfo.OwnerOnly == true and not isOwner then
		dataServiceRef.Notify(
			player,
			"Caleb's King Moose is an exclusive moose just for Caleb (the game owner)!",
			"warning",
			Icons.Crown .. Icons.Locked
		)
		return
	end

	local cost = EconomyLogic.CalculateAdoptionCost(breedId, coatId, markingId, antlerId)
	if not cost then
		return
	end
	if breedInfo.OwnerOnly == true and isOwner then
		cost = 0
	end
	if data.Coins < cost then
		dataServiceRef.Notify(
			player,
			string.format("You need %d Pinecones to adopt this moose.", cost),
			"warning",
			Icons.Coin .. Icons.No
		)
		return
	end

	adoptingInFlight[userId] = true
	local ok, adoptErr = pcall(function()
		local filteredName = mooseServiceRef.FilterMooseName(player, payload.Name, breedInfo.Name)

		-- Revalidate session, free stall, and balance after async TextService yield
		local currentData = dataServiceRef.GetData(player)
		if currentData ~= data then
			return
		end

		local stillFree, stallIndex = EconomyLogic.HasFreeStall(currentData)
		if not stillFree or not stallIndex then
			dataServiceRef.Notify(
				player,
				"All unlocked stalls are full! Unlock another stall first.",
				"warning",
				Icons.Stall .. Icons.No
			)
			return
		end

		if currentData.Coins < cost then
			dataServiceRef.Notify(
				player,
				string.format("You need %d Pinecones to adopt this moose.", cost),
				"warning",
				Icons.Coin .. Icons.No
			)
			return
		end

		currentData.Coins -= cost
		currentData.HasClaimedStarter = true

		local mooseId = HttpService:GenerateGUID(false)
		local mooseRecord = EconomyLogic.CreateMooseRecord(
			mooseId,
			filteredName,
			breedId,
			coatId,
			markingId,
			antlerId,
			stallIndex,
			os.time()
		)
		table.insert(currentData.Moose, mooseRecord)
		currentData.ActiveMooseId = mooseRecord.Id
		dataServiceRef.MarkDirty(player)

		mooseServiceRef.SpawnSingleMoose(player, mooseRecord)

		local plot = plotServiceRef.GetPlayerPlot(player)
		if plot and plot.Model then
			plotServiceRef.UpdateStallNameplate(
				plot.Model,
				stallIndex,
				Icons.Moose .. " " .. mooseRecord.Name
			)
		end

		if remotesRef then
			remotesRef.CareFX:FireAllClients({
				MooseId = mooseRecord.Id,
				Action = "Adopt",
				PlayerUserId = userId,
			})
		end

		dataServiceRef.SyncClient(player)
		dataServiceRef.Notify(
			player,
			string.format(
				"Congratulations! %s joined your ranch in Stall %d!",
				mooseRecord.Name,
				stallIndex
			),
			"success",
			Icons.Moose .. Icons.Party
		)
	end)
	adoptingInFlight[userId] = nil
	if not ok then
		warn(
			"[EconomyService] AdoptMoose failed for UserId "
				.. tostring(userId)
				.. ": "
				.. tostring(adoptErr)
		)
	end
end

local function handleUnlockStall(player: Player)
	if not limiter:Check(player.UserId, "UnlockStall", 2, 4) then
		return
	end
	local data = dataServiceRef.GetData(player)
	if not data then
		return
	end

	local canUnlock, nextStall, cost, err = EconomyLogic.CanUnlockNextStall(data)
	if not canUnlock or not nextStall or not cost then
		dataServiceRef.Notify(
			player,
			err or "Cannot unlock another stall right now.",
			"warning",
			Icons.Locked
		)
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
		"success",
		Icons.Unlock
	)
end

local function handleBuyTreat(player: Player, payload: any)
	if not limiter:Check(player.UserId, "BuyTreat", 6, 5) then
		return
	end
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

	local treatInfo = MooseCatalog.TreatsById[treatId]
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
			string.format("You need %d Pinecones for that!", totalCost),
			"warning",
			Icons.Coin .. Icons.No
		)
		return
	end

	data.Coins -= totalCost
	data.Treats[treatId] = (data.Treats[treatId] or 0) + qty
	dataServiceRef.MarkDirty(player)

	dataServiceRef.SyncClient(player)
	dataServiceRef.Notify(
		player,
		string.format("Bought %dx %s!", qty, treatInfo.Name),
		"success",
		Icons.Treats[treatInfo.Id]
	)
end

local function handleBuyTackItem(player: Player, payload: any)
	if not limiter:Check(player.UserId, "BuyTackItem", 4, 5) then
		return
	end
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
		local info = MooseCatalog.TackColorsById[itemId]
		if not info then
			dataServiceRef.Notify(player, "That gear color wasn't found.", "error")
			return
		end
		if EconomyLogic.IsTackUnlocked(data, "color", itemId) then
			dataServiceRef.Notify(player, "You already own " .. info.Name .. "!", "info", Icons.Yes)
			return
		end
		if data.Coins < info.Price then
			dataServiceRef.Notify(
				player,
				string.format("You need %d Pinecones for %s.", info.Price, info.Name),
				"warning",
				Icons.Coin .. Icons.No
			)
			return
		end

		data.Coins -= info.Price
		data.UnlockedTack.Colors[itemId] = true
		dataServiceRef.MarkDirty(player)
		dataServiceRef.SyncClient(player)
		dataServiceRef.Notify(
			player,
			string.format("Unlocked %s gear color!", info.Name),
			"success",
			Icons.Gear
		)
	elseif lowerType == "accessory" then
		local info = MooseCatalog.AccessoriesById[itemId]
		if not info then
			dataServiceRef.Notify(player, "That accessory wasn't found.", "error")
			return
		end
		if EconomyLogic.IsTackUnlocked(data, "accessory", itemId) then
			dataServiceRef.Notify(player, "You already own " .. info.Name .. "!", "info", Icons.Yes)
			return
		end
		if data.Coins < info.Price then
			dataServiceRef.Notify(
				player,
				string.format("You need %d Pinecones for %s.", info.Price, info.Name),
				"warning",
				Icons.Coin .. Icons.No
			)
			return
		end

		data.Coins -= info.Price
		data.UnlockedTack.Accessories[itemId] = true
		dataServiceRef.MarkDirty(player)
		dataServiceRef.SyncClient(player)
		dataServiceRef.Notify(
			player,
			string.format("Unlocked %s!", info.Name),
			"success",
			Icons.Accessories[info.Id]
		)
	else
		dataServiceRef.Notify(player, "Unknown gear item type.", "error")
	end
end

local function handleUpdateMooseTack(player: Player, payload: any)
	if not limiter:Check(player.UserId, "UpdateMooseTack", 8, 5) then
		return
	end
	if type(payload) ~= "table" then
		return
	end

	local data = dataServiceRef.GetData(player)
	if not data then
		return
	end

	local mooseId = payload.MooseId
	local tack = payload.Tack
	if type(mooseId) ~= "string" or type(tack) ~= "table" then
		return
	end

	local moose = mooseServiceRef.GetMooseData(player, mooseId)
	if not moose then
		dataServiceRef.Notify(player, "Moose not found in your ranch.", "error")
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
		dataServiceRef.Notify(player, "Invalid gear selection.", "error")
		return
	end

	if
		not EconomyLogic.IsTackUnlocked(data, "color", saddleId)
		or not EconomyLogic.IsTackUnlocked(data, "color", blanketId)
		or not EconomyLogic.IsTackUnlocked(data, "color", bridleId)
		or not EconomyLogic.IsTackUnlocked(data, "accessory", accessoryId)
	then
		dataServiceRef.Notify(
			player,
			"Unlock that gear item in the shop first!",
			"warning",
			Icons.Locked
		)
		return
	end

	moose.Tack = {
		SaddleColorId = saddleId,
		BlanketColorId = blanketId,
		BridleColorId = bridleId,
		AccessoryId = accessoryId,
	}
	dataServiceRef.MarkDirty(player)

	local model = mooseServiceRef.GetMooseModel(mooseId)
	if model then
		MooseBuilder.ApplyTack(model, moose.Tack)
	end

	dataServiceRef.SyncClient(player)
	dataServiceRef.Notify(
		player,
		string.format("Updated %s's gear!", moose.Name),
		"success",
		Icons.Gear
	)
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

	if panelName == "Ranch" then
		local ownerUserId = findPlotOwnerFromInstance(prompt)
		if ownerUserId and ownerUserId ~= 0 and ownerUserId ~= player.UserId then
			dataServiceRef.Notify(
				player,
				"That board belongs to another ranger's ranch!",
				"info",
				Icons.Locked
			)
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
	if not limiter:Check(player.UserId, "HurdleCleared", 4, 5) then
		return
	end

	local hurdleId: number? = nil
	if type(payload) == "table" then
		if type(payload.HurdleId) == "number" then
			hurdleId = math.floor(payload.HurdleId)
		end
	elseif type(payload) == "number" then
		hurdleId = math.floor(payload)
	end

	if not hurdleId or hurdleId < 1 or hurdleId > Config.HURDLE_COUNT then
		return
	end

	local now = os.clock()
	local lastAny = lastAnyHurdleAt[player.UserId]
	if lastAny and (now - lastAny) < HURDLE_GLOBAL_SPACING then
		return
	end

	local mountedMooseId = ridingServiceRef.GetMountedMooseId(player)
	if not mountedMooseId then
		return
	end

	local model = mooseServiceRef.GetMooseModel(mountedMooseId)
	local data = dataServiceRef.GetData(player)
	local moose = mooseServiceRef.GetMooseData(player, mountedMooseId)
	if not model or not model.PrimaryPart or not data or not moose then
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

	local mooseRoot = model.PrimaryPart
	local mooseDist = (mooseRoot.Position - trigger.Position).Magnitude
	local charRoot = getCharacterRoot(player)
	local charDist = if charRoot
		then (charRoot.Position - trigger.Position).Magnitude
		else math.huge
	if math.min(mooseDist, charDist) > HURDLE_VERIFY_RANGE then
		return
	end

	-- Reject stationary moose parked next to a hurdle
	local speed = mooseRoot.AssemblyLinearVelocity.Magnitude
	local animState = model:GetAttribute("AnimState")
	local minJumpY = trigger.Position.Y - (trigger.Size.Y * 0.5) + 0.5
	if
		speed < 8
		and mooseRoot.Position.Y < minJumpY
		and animState ~= "Jump"
		and animState ~= "Glide"
	then
		return
	end

	local cdKey = string.format("%d_%d", player.UserId, hurdleId)
	local expiry = hurdleCooldowns[cdKey]
	if expiry and now < expiry then
		return
	end
	hurdleCooldowns[cdKey] = now + Config.HURDLE_COOLDOWN
	lastAnyHurdleAt[player.UserId] = now

	local prevLevel = CareLogic.CalculateBondLevel(moose.Stats.BondXP)
	moose.Stats.BondXP += Config.HURDLE_REWARD_BOND
	local newLevel = CareLogic.CalculateBondLevel(moose.Stats.BondXP)
	moose.Stats.BondLevel = newLevel
	local leveledUp = newLevel > prevLevel

	data.Coins += Config.HURDLE_REWARD_COINS
	dataServiceRef.MarkDirty(player)

	MooseBuilder.SyncAttributes(model, moose)
	MooseBuilder.UpdateOverhead(model, moose)

	if remotesRef then
		remotesRef.CareFX:FireAllClients({
			MooseId = mountedMooseId,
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
			"Clean jump! +%d Pinecones & +%d Bond XP!",
			Config.HURDLE_REWARD_COINS,
			Config.HURDLE_REWARD_BOND
		),
		"success",
		Icons.Jump .. Icons.Party
	)
	if leveledUp then
		dataServiceRef.Notify(
			player,
			string.format("Bond Level %d reached with %s!", newLevel, moose.Name),
			"success",
			Icons.Bond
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

	-- Mounted moose touch
	local mooseFolder = Workspace:FindFirstChild("Moose")
	if mooseFolder and hit:IsDescendantOf(mooseFolder) then
		local current: Instance? = parent
		while current and current ~= mooseFolder do
			local riderUserId = current:GetAttribute("RiderUserId")
			if type(riderUserId) == "number" and riderUserId > 0 then
				return Players:GetPlayerByUserId(riderUserId)
			end
			current = current.Parent
		end
	end

	return nil
end

local function getCoinPosition(coin: Instance): Vector3?
	if coin:IsA("BasePart") then
		return coin.Position
	end
	local part = coin:FindFirstChildWhichIsA("BasePart")
	if part then
		return part.Position
	end
	return nil
end

local function wireTrailCoin(coin: Instance)
	if wiredCoins[coin] then
		return
	end
	wiredCoins[coin] = true

	local rawIndex = coin:GetAttribute("CoinIndex")
	local coinIndex: number? = if type(rawIndex) == "number"
		then math.floor(rawIndex)
		else tonumber(string.match(coin.Name, "Coin_(%d+)"))
	if not coinIndex then
		return
	end

	local function onTouched(hit: BasePart)
		local player = resolveTouchingPlayer(hit)
		if not player then
			return
		end

		local userId = player.UserId
		local perPlayer = playerCoinCooldowns[userId]
		if not perPlayer then
			perPlayer = {}
			playerCoinCooldowns[userId] = perPlayer
		end

		local now = os.clock()
		local expiry = perPlayer[coinIndex]
		if expiry and now < expiry then
			return
		end

		-- Distance verification defeats remote firetouchinterest exploits
		local coinPos = getCoinPosition(coin)
		if not coinPos then
			return
		end
		local charRoot = getCharacterRoot(player)
		local charDist = if charRoot then (charRoot.Position - coinPos).Magnitude else math.huge
		local mooseDist = math.huge
		local mountedId = ridingServiceRef.GetMountedMooseId(player)
		if mountedId then
			local mooseModel = mooseServiceRef.GetMooseModel(mountedId)
			if mooseModel and mooseModel.PrimaryPart then
				mooseDist = (mooseModel.PrimaryPart.Position - coinPos).Magnitude
			end
		end
		if math.min(charDist, mooseDist) > TRAIL_COIN_VERIFY_RANGE then
			return
		end

		local data = dataServiceRef.GetData(player)
		if not data then
			return
		end

		perPlayer[coinIndex] = now + Config.TRAIL_COIN_RESPAWN

		data.Coins += Config.TRAIL_COIN_REWARD
		dataServiceRef.MarkDirty(player)
		dataServiceRef.SyncClient(player)
		if remotesRef then
			remotesRef.TrailCoinCollected:FireClient(player, {
				CoinIndex = coinIndex,
				RespawnSeconds = Config.TRAIL_COIN_RESPAWN,
			})
		end
		dataServiceRef.Notify(
			player,
			string.format("Found a golden pinecone! +%d Pinecones!", Config.TRAIL_COIN_REWARD),
			"success",
			Icons.Coin
		)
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
	mooseService: any,
	plotService: any,
	ridingService: any
)
	remotesRef = remotes
	dataServiceRef = dataService
	mooseServiceRef = mooseService
	plotServiceRef = plotService
	ridingServiceRef = ridingService

	remotes.AdoptMoose.OnServerEvent:Connect(handleAdoptMoose)
	remotes.UnlockStall.OnServerEvent:Connect(handleUnlockStall)
	remotes.BuyTreat.OnServerEvent:Connect(handleBuyTreat)
	remotes.BuyTackItem.OnServerEvent:Connect(handleBuyTackItem)
	remotes.UpdateMooseTack.OnServerEvent:Connect(handleUpdateMooseTack)
	remotes.HurdleCleared.OnServerEvent:Connect(handleHurdleCleared)

	ProximityPromptService.PromptTriggered:Connect(handleOpenPanelPrompt)
	wireTrailCoins()

	Players.PlayerRemoving:Connect(function(player: Player)
		local userId = player.UserId
		adoptingInFlight[userId] = nil
		limiter:ClearPlayer(userId)
		lastAnyHurdleAt[userId] = nil
		playerCoinCooldowns[userId] = nil
		local prefix = tostring(userId) .. "_"
		for key in hurdleCooldowns do
			if string.sub(key, 1, #prefix) == prefix then
				hurdleCooldowns[key] = nil
			end
		end
	end)
end

return EconomyService
