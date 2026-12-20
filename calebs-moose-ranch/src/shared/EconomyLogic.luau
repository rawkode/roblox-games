--!strict

local CareLogic = require(script.Parent.CareLogic)
local Config = require(script.Parent.Config)
local MooseCatalog = require(script.Parent.MooseCatalog)
local Types = require(script.Parent.Types)

type MooseData = Types.MooseData
type MooseLocation = Types.MooseLocation
type MooseStats = Types.MooseStats
type PlayerData = Types.PlayerData
type TackData = Types.TackData

local EconomyLogic = {}

local function clamp(value: number, minVal: number, maxVal: number): number
	if value ~= value then
		return minVal
	end
	if value < minVal then
		return minVal
	end
	if value > maxVal then
		return maxVal
	end
	return value
end

local function sanitizeNonNegInt(raw: any, fallback: number): number
	if type(raw) ~= "number" or raw ~= raw or raw == math.huge or raw == -math.huge then
		return fallback
	end
	if raw < 0 then
		return 0
	end
	return math.floor(raw)
end

local function sanitizeNumber(raw: any, fallback: number, minVal: number, maxVal: number): number
	if type(raw) ~= "number" or raw ~= raw or raw == math.huge or raw == -math.huge then
		return fallback
	end
	return clamp(raw, minVal, maxVal)
end

local function trimString(value: string): string
	return (string.gsub(value, "^%s*(.-)%s*$", "%1"))
end

function EconomyLogic.SanitizeMooseName(rawName: any, fallback: string): string
	if type(rawName) ~= "string" then
		return fallback
	end
	local cleaned = trimString(string.gsub(rawName, "%c", ""))
	cleaned = string.gsub(cleaned, "%s+", " ")
	if cleaned == "" then
		return fallback
	end
	if #cleaned > Config.MAX_MOOSE_NAME_LENGTH then
		cleaned = trimString(string.sub(cleaned, 1, Config.MAX_MOOSE_NAME_LENGTH))
	end
	if cleaned == "" then
		return fallback
	end
	return cleaned
end

local function createDefaultTack(): TackData
	return {
		SaddleColorId = Config.DEFAULT_TACK.SaddleColorId,
		BlanketColorId = Config.DEFAULT_TACK.BlanketColorId,
		BridleColorId = Config.DEFAULT_TACK.BridleColorId,
		AccessoryId = Config.DEFAULT_TACK.AccessoryId,
	}
end

local function createDefaultUnlockedTack()
	local colors: { [string]: boolean } = {}
	for _, color in MooseCatalog.TackColors do
		if color.Price == 0 then
			colors[color.Id] = true
		end
	end

	local accessories: { [string]: boolean } = {}
	for _, acc in MooseCatalog.Accessories do
		if acc.Price == 0 then
			accessories[acc.Id] = true
		end
	end

	return {
		Colors = colors,
		Accessories = accessories,
	}
end

function EconomyLogic.CreateDefaultPlayerData(nowTime: number?): PlayerData
	local now = if nowTime ~= nil then nowTime else os.time()
	local treats: { [string]: number } = table.clone(Config.STARTING_TREATS)

	return {
		SchemaVersion = Config.SCHEMA_VERSION,
		Coins = Config.STARTING_COINS,
		UnlockedStalls = Config.STARTING_STALLS,
		HasClaimedStarter = false,
		ActiveMooseId = nil,
		Moose = {},
		Treats = treats,
		UnlockedTack = createDefaultUnlockedTack(),
		ProcessedReceipts = {},
		SchoolCircuitsCompleted = 0,
		LastSavedAt = now,
	}
end

function EconomyLogic.ValidateMooseCustomization(
	breedId: string,
	coatId: string,
	markingId: string,
	antlerId: string
): (boolean, string?)
	if type(breedId) ~= "string" or not MooseCatalog.BreedsById[breedId] then
		return false, "Invalid moose breed: " .. tostring(breedId)
	end
	if type(coatId) ~= "string" or not MooseCatalog.CoatsById[coatId] then
		return false, "Invalid coat: " .. tostring(coatId)
	end
	if type(markingId) ~= "string" or not MooseCatalog.MarkingsById[markingId] then
		return false, "Invalid marking: " .. tostring(markingId)
	end
	if type(antlerId) ~= "string" or not MooseCatalog.AntlerFinishesById[antlerId] then
		return false, "Invalid antler finish: " .. tostring(antlerId)
	end
	return true, nil
end

function EconomyLogic.CalculateAdoptionCost(
	breedId: string,
	coatId: string,
	markingId: string,
	antlerId: string
): number?
	local valid = EconomyLogic.ValidateMooseCustomization(breedId, coatId, markingId, antlerId)
	if not valid then
		return nil
	end

	local breed = MooseCatalog.BreedsById[breedId]
	local coat = MooseCatalog.CoatsById[coatId]
	local marking = MooseCatalog.MarkingsById[markingId]
	local antler = MooseCatalog.AntlerFinishesById[antlerId]

	return breed.Price + coat.Price + marking.Price + antler.Price
end

function EconomyLogic.CreateMooseRecord(
	id: string,
	name: string,
	breedId: string,
	coatId: string,
	markingId: string,
	antlerId: string,
	stallIndex: number,
	nowTime: number?
): MooseData
	local now = if nowTime ~= nil then nowTime else os.time()
	local breed = MooseCatalog.BreedsById[breedId] or MooseCatalog.Breeds[1]
	local resolvedCoatId = if MooseCatalog.CoatsById[coatId] then coatId else breed.DefaultCoatId
	local resolvedMarkingId = if MooseCatalog.MarkingsById[markingId]
		then markingId
		else breed.DefaultMarkingId
	local resolvedAntlerId = if MooseCatalog.AntlerFinishesById[antlerId]
		then antlerId
		else breed.DefaultAntlerId
	local cleanName = EconomyLogic.SanitizeMooseName(name, breed.Name)

	return {
		Id = id,
		Name = cleanName,
		BreedId = breed.Id,
		CoatId = resolvedCoatId,
		MarkingId = resolvedMarkingId,
		AntlerId = resolvedAntlerId,
		Location = "stall",
		StallIndex = math.max(1, math.floor(stallIndex)),
		Tack = createDefaultTack(),
		Stats = CareLogic.CreateDefaultStats(),
		CreatedAt = now,
	}
end

function EconomyLogic.CanUnlockNextStall(
	playerData: PlayerData
): (boolean, number?, number?, string?)
	local nextStall = playerData.UnlockedStalls + 1
	if nextStall > Config.MAX_STALLS then
		return false, nil, nil, "All stalls are already unlocked"
	end

	local cost = Config.STALL_UNLOCK_COSTS[nextStall]
	if cost == nil then
		return false, nil, nil, "Stall cost is not configured"
	end

	if playerData.Coins < cost then
		return false, nextStall, cost, "Not enough Pinecones"
	end

	return true, nextStall, cost, nil
end

function EconomyLogic.HasFreeStall(playerData: PlayerData): (boolean, number?)
	local occupied: { [number]: boolean } = {}
	for _, moose in playerData.Moose do
		if type(moose.StallIndex) == "number" and moose.StallIndex >= 1 then
			occupied[math.floor(moose.StallIndex)] = true
		end
	end

	local maxCheck = math.min(playerData.UnlockedStalls, Config.MAX_STALLS)
	for stallIndex = 1, maxCheck do
		if not occupied[stallIndex] then
			return true, stallIndex
		end
	end

	return false, nil
end

local function normalizeTackItemType(itemType: string): string?
	local lower = string.lower(itemType)
	if
		lower == "color"
		or lower == "colors"
		or lower == "saddle"
		or lower == "blanket"
		or lower == "bridle"
		or lower == "halter"
	then
		return "color"
	elseif lower == "accessory" or lower == "accessories" then
		return "accessory"
	end
	return nil
end

function EconomyLogic.IsTackUnlocked(
	playerData: PlayerData,
	itemType: string,
	itemId: string
): boolean
	if type(itemType) ~= "string" or type(itemId) ~= "string" then
		return false
	end

	local normalized = normalizeTackItemType(itemType)
	if normalized == "color" then
		local info = MooseCatalog.TackColorsById[itemId]
		if not info then
			return false
		end
		if info.Price == 0 then
			return true
		end
		return playerData.UnlockedTack ~= nil
			and playerData.UnlockedTack.Colors ~= nil
			and playerData.UnlockedTack.Colors[itemId] == true
	elseif normalized == "accessory" then
		local info = MooseCatalog.AccessoriesById[itemId]
		if not info then
			return false
		end
		if info.Price == 0 then
			return true
		end
		return playerData.UnlockedTack ~= nil
			and playerData.UnlockedTack.Accessories ~= nil
			and playerData.UnlockedTack.Accessories[itemId] == true
	end

	return false
end

local function sanitizeStats(rawStats: any): MooseStats
	local defaults = CareLogic.CreateDefaultStats()
	if type(rawStats) ~= "table" then
		return defaults
	end

	local bondXP = sanitizeNonNegInt(rawStats.BondXP, defaults.BondXP)
	return {
		Hunger = sanitizeNumber(rawStats.Hunger, defaults.Hunger, 0, 100),
		Cleanliness = sanitizeNumber(rawStats.Cleanliness, defaults.Cleanliness, 0, 100),
		Thirst = sanitizeNumber(rawStats.Thirst, defaults.Thirst, 0, 100),
		Happiness = sanitizeNumber(rawStats.Happiness, defaults.Happiness, 0, 100),
		BondXP = bondXP,
		BondLevel = CareLogic.CalculateBondLevel(bondXP),
		HoofBuffUntil = sanitizeNonNegInt(rawStats.HoofBuffUntil, 0),
	}
end

local function sanitizeTack(rawTack: any, unlockedTack: Types.UnlockedTack): TackData
	local defaults = createDefaultTack()
	if type(rawTack) ~= "table" then
		return defaults
	end

	local function pickColor(rawId: any, fallback: string): string
		if type(rawId) == "string" then
			local info = MooseCatalog.TackColorsById[rawId]
			if info and (info.Price == 0 or unlockedTack.Colors[rawId] == true) then
				return rawId
			end
		end
		return fallback
	end

	local accessoryId = defaults.AccessoryId
	if type(rawTack.AccessoryId) == "string" then
		local info = MooseCatalog.AccessoriesById[rawTack.AccessoryId]
		if info and (info.Price == 0 or unlockedTack.Accessories[rawTack.AccessoryId] == true) then
			accessoryId = rawTack.AccessoryId
		end
	end

	return {
		SaddleColorId = pickColor(rawTack.SaddleColorId, defaults.SaddleColorId),
		BlanketColorId = pickColor(rawTack.BlanketColorId, defaults.BlanketColorId),
		BridleColorId = pickColor(rawTack.BridleColorId, defaults.BridleColorId),
		AccessoryId = accessoryId,
	}
end

function EconomyLogic.SanitizePlayerData(raw: any, nowTime: number?): PlayerData
	local now = if nowTime ~= nil then nowTime else os.time()
	local result = EconomyLogic.CreateDefaultPlayerData(now)
	if type(raw) ~= "table" then
		return result
	end

	result.SchemaVersion = Config.SCHEMA_VERSION
	result.Coins = sanitizeNonNegInt(raw.Coins, result.Coins)
	result.UnlockedStalls = math.floor(
		sanitizeNumber(
			raw.UnlockedStalls,
			Config.STARTING_STALLS,
			Config.STARTING_STALLS,
			Config.MAX_STALLS
		)
	)
	result.HasClaimedStarter = raw.HasClaimedStarter == true
	result.SchoolCircuitsCompleted = sanitizeNonNegInt(raw.SchoolCircuitsCompleted, 0)
	result.LastSavedAt = sanitizeNonNegInt(raw.LastSavedAt, now)

	-- Sanitize Treats (ignore unknown treats, ensure non-negative integers)
	local treats: { [string]: number } = table.clone(Config.STARTING_TREATS)
	if type(raw.Treats) == "table" then
		for treatId, count in raw.Treats do
			if type(treatId) == "string" then
				local treatInfo = MooseCatalog.TreatsById[treatId]
				if treatInfo and not treatInfo.Infinite then
					treats[treatId] = sanitizeNonNegInt(count, 0)
				end
			end
		end
	end
	result.Treats = treats

	-- Sanitize UnlockedTack (always keep free items unlocked)
	local unlockedTack = createDefaultUnlockedTack()
	if type(raw.UnlockedTack) == "table" then
		if type(raw.UnlockedTack.Colors) == "table" then
			for colorId, unlocked in raw.UnlockedTack.Colors do
				if
					type(colorId) == "string"
					and unlocked == true
					and MooseCatalog.TackColorsById[colorId]
				then
					unlockedTack.Colors[colorId] = true
				end
			end
		end
		if type(raw.UnlockedTack.Accessories) == "table" then
			for accId, unlocked in raw.UnlockedTack.Accessories do
				if
					type(accId) == "string"
					and unlocked == true
					and MooseCatalog.AccessoriesById[accId]
				then
					unlockedTack.Accessories[accId] = true
				end
			end
		end
	end
	result.UnlockedTack = unlockedTack

	-- Sanitize Moose
	local mooseList: { MooseData } = {}
	local seenIds: { [string]: boolean } = {}
	local usedStalls: { [number]: boolean } = {}
	local mooseIdExists: { [string]: boolean } = {}

	if type(raw.Moose) == "table" then
		for idx, rawMoose in raw.Moose do
			if type(rawMoose) ~= "table" then
				continue
			end
			if #mooseList >= Config.MAX_STALLS then
				break
			end

			local breed = if type(rawMoose.BreedId) == "string"
					and MooseCatalog.BreedsById[rawMoose.BreedId]
				then MooseCatalog.BreedsById[rawMoose.BreedId]
				else MooseCatalog.Breeds[1]
			local coatId = if type(rawMoose.CoatId) == "string"
					and MooseCatalog.CoatsById[rawMoose.CoatId]
				then rawMoose.CoatId
				else breed.DefaultCoatId
			local markingId = if type(rawMoose.MarkingId) == "string"
					and MooseCatalog.MarkingsById[rawMoose.MarkingId]
				then rawMoose.MarkingId
				else breed.DefaultMarkingId
			local antlerId = if type(rawMoose.AntlerId) == "string"
					and MooseCatalog.AntlerFinishesById[rawMoose.AntlerId]
				then rawMoose.AntlerId
				else breed.DefaultAntlerId

			local id = if type(rawMoose.Id) == "string"
					and rawMoose.Id ~= ""
					and not seenIds[rawMoose.Id]
				then rawMoose.Id
				else string.format("moose_%d_%d", now, idx)
			seenIds[id] = true

			local stallIndex = sanitizeNonNegInt(rawMoose.StallIndex, 0)
			if stallIndex < 1 or stallIndex > result.UnlockedStalls or usedStalls[stallIndex] then
				stallIndex = 0
				for candidate = 1, result.UnlockedStalls do
					if not usedStalls[candidate] then
						stallIndex = candidate
						break
					end
				end
			end
			if stallIndex == 0 then
				break
			end
			usedStalls[stallIndex] = true

			local location: MooseLocation = if rawMoose.Location == "paddock"
				then "paddock"
				else "stall"
			local cleanName = EconomyLogic.SanitizeMooseName(rawMoose.Name, breed.Name)

			table.insert(mooseList, {
				Id = id,
				Name = cleanName,
				BreedId = breed.Id,
				CoatId = coatId,
				MarkingId = markingId,
				AntlerId = antlerId,
				Location = location,
				StallIndex = stallIndex,
				Tack = sanitizeTack(rawMoose.Tack, unlockedTack),
				Stats = sanitizeStats(rawMoose.Stats),
				CreatedAt = sanitizeNonNegInt(rawMoose.CreatedAt, now),
			})
			mooseIdExists[id] = true
		end
	end
	result.Moose = mooseList

	-- Ensure ActiveMooseId points to an existing moose or nil
	if type(raw.ActiveMooseId) == "string" and mooseIdExists[raw.ActiveMooseId] then
		result.ActiveMooseId = raw.ActiveMooseId
	elseif #mooseList > 0 then
		result.ActiveMooseId = mooseList[1].Id
	else
		result.ActiveMooseId = nil
	end

	-- Sanitize ProcessedReceipts (unique non-empty strings, newest 50 kept)
	local receipts: { string } = {}
	local seenReceipts: { [string]: boolean } = {}
	if type(raw.ProcessedReceipts) == "table" then
		for _, entry in raw.ProcessedReceipts do
			if type(entry) == "string" and entry ~= "" and not seenReceipts[entry] then
				seenReceipts[entry] = true
				table.insert(receipts, entry)
			end
		end
		while #receipts > 50 do
			table.remove(receipts, 1)
		end
	end
	result.ProcessedReceipts = receipts

	-- Keep HasClaimedStarter consistent if player already owns moose
	if #mooseList > 0 then
		result.HasClaimedStarter = true
	end

	return result
end

return EconomyLogic
