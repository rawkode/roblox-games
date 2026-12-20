--!strict

local Config = require(script.Parent.Config)
local MooseCatalog = require(script.Parent.MooseCatalog)
local Types = require(script.Parent.Types)

type MooseStats = Types.MooseStats
type CareActionType = Types.CareActionType
type MoodType = Types.MoodType
type CareResult = Types.CareResult

local CareLogic = {}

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

local function cloneStats(stats: MooseStats): MooseStats
	return {
		Hunger = stats.Hunger,
		Cleanliness = stats.Cleanliness,
		Thirst = stats.Thirst,
		Happiness = stats.Happiness,
		BondXP = stats.BondXP,
		BondLevel = stats.BondLevel,
		HoofBuffUntil = stats.HoofBuffUntil,
	}
end

function CareLogic.CalculateBondLevel(bondXP: number): number
	local xp = if bondXP == bondXP and bondXP > 0 then bondXP else 0
	local level = 1
	local thresholds = Config.BOND_XP_THRESHOLDS
	local maxLevel = math.min(Config.BOND_MAX_LEVEL, #thresholds)

	for i = 1, maxLevel do
		if xp >= thresholds[i] then
			level = i
		else
			break
		end
	end

	return level
end

function CareLogic.CreateDefaultStats(): MooseStats
	return {
		Hunger = 90,
		Cleanliness = 90,
		Thirst = 90,
		Happiness = 85,
		BondXP = 0,
		BondLevel = CareLogic.CalculateBondLevel(0),
		HoofBuffUntil = 0,
	}
end

function CareLogic.ApplyDecay(stats: MooseStats, elapsedSeconds: number): MooseStats
	local nextStats = cloneStats(stats)
	if elapsedSeconds ~= elapsedSeconds or elapsedSeconds <= 0 then
		nextStats.Hunger = clamp(nextStats.Hunger, 0, 100)
		nextStats.Cleanliness = clamp(nextStats.Cleanliness, 0, 100)
		nextStats.Thirst = clamp(nextStats.Thirst, 0, 100)
		nextStats.Happiness = clamp(nextStats.Happiness, 0, 100)
		nextStats.BondLevel = CareLogic.CalculateBondLevel(nextStats.BondXP)
		return nextStats
	end

	local minutes = elapsedSeconds / 60
	local rates = Config.STAT_DECAY_PER_MINUTE

	nextStats.Hunger = clamp(nextStats.Hunger - rates.Hunger * minutes, 0, 100)
	nextStats.Cleanliness = clamp(nextStats.Cleanliness - rates.Cleanliness * minutes, 0, 100)
	nextStats.Thirst = clamp(nextStats.Thirst - rates.Thirst * minutes, 0, 100)
	nextStats.Happiness = clamp(nextStats.Happiness - rates.Happiness * minutes, 0, 100)
	nextStats.BondLevel = CareLogic.CalculateBondLevel(nextStats.BondXP)

	return nextStats
end

function CareLogic.ComputeCareAction(
	stats: MooseStats,
	action: CareActionType,
	treatId: string?,
	nowTime: number?
): CareResult
	local now = if nowTime ~= nil then nowTime else os.time()
	local nextStats = cloneStats(stats)
	local prevLevel = CareLogic.CalculateBondLevel(nextStats.BondXP)

	local coinReward = 0
	local bondGain = 0
	local usedTreatId: string? = nil
	local consumeTreat = false
	local hoofBuffApplied = false

	if action == "Feed" then
		local chosenTreatId = if treatId and treatId ~= "" then treatId else Config.DEFAULT_TREAT_ID
		local treat = MooseCatalog.TreatsById[chosenTreatId]
		if not treat then
			return {
				Success = false,
				Stats = nextStats,
				Action = action,
				CoinReward = 0,
				BondGain = 0,
				LeveledUp = false,
				NewBondLevel = prevLevel,
				UsedTreatId = nil,
				ConsumeTreat = false,
				HoofBuffApplied = false,
				Error = "Unknown treat: " .. tostring(chosenTreatId),
			}
		end

		nextStats.Hunger = clamp(nextStats.Hunger + treat.HungerGain, 0, 100)
		nextStats.Happiness = clamp(nextStats.Happiness + treat.HappinessGain, 0, 100)
		bondGain = treat.BondGain
		coinReward = treat.CoinReward
		usedTreatId = treat.Id
		consumeTreat = not treat.Infinite
	elseif action == "Brush" then
		local reward = Config.CARE_REWARDS.Brush
		nextStats.Cleanliness = clamp(nextStats.Cleanliness + reward.CleanlinessGain, 0, 100)
		nextStats.Happiness = clamp(nextStats.Happiness + reward.HappinessGain, 0, 100)
		bondGain = reward.BondGain
		coinReward = reward.CoinReward
	elseif action == "Water" then
		local reward = Config.CARE_REWARDS.Water
		nextStats.Thirst = clamp(nextStats.Thirst + reward.ThirstGain, 0, 100)
		nextStats.Happiness = clamp(nextStats.Happiness + reward.HappinessGain, 0, 100)
		bondGain = reward.BondGain
		coinReward = reward.CoinReward
	elseif action == "Hooves" then
		local reward = Config.CARE_REWARDS.Hooves
		nextStats.Cleanliness = clamp(nextStats.Cleanliness + reward.CleanlinessGain, 0, 100)
		nextStats.Happiness = clamp(nextStats.Happiness + reward.HappinessGain, 0, 100)
		nextStats.HoofBuffUntil = math.max(nextStats.HoofBuffUntil, now + Config.HOOF_BUFF_DURATION)
		bondGain = reward.BondGain
		coinReward = reward.CoinReward
		hoofBuffApplied = true
	elseif action == "Pet" then
		local reward = Config.CARE_REWARDS.Pet
		nextStats.Happiness = clamp(nextStats.Happiness + reward.HappinessGain, 0, 100)
		bondGain = reward.BondGain
		coinReward = reward.CoinReward
	else
		return {
			Success = false,
			Stats = nextStats,
			Action = action,
			CoinReward = 0,
			BondGain = 0,
			LeveledUp = false,
			NewBondLevel = prevLevel,
			UsedTreatId = nil,
			ConsumeTreat = false,
			HoofBuffApplied = false,
			Error = "Unknown care action: " .. tostring(action),
		}
	end

	nextStats.BondXP = math.max(0, nextStats.BondXP + bondGain)
	local newLevel = CareLogic.CalculateBondLevel(nextStats.BondXP)
	nextStats.BondLevel = newLevel

	return {
		Success = true,
		Stats = nextStats,
		Action = action,
		CoinReward = coinReward,
		BondGain = bondGain,
		LeveledUp = newLevel > prevLevel,
		NewBondLevel = newLevel,
		UsedTreatId = usedTreatId,
		ConsumeTreat = consumeTreat,
		HoofBuffApplied = hoofBuffApplied,
		Error = nil,
	}
end

function CareLogic.GetMood(stats: MooseStats): MoodType
	local avg = (
		clamp(stats.Hunger, 0, 100)
		+ clamp(stats.Cleanliness, 0, 100)
		+ clamp(stats.Thirst, 0, 100)
		+ clamp(stats.Happiness, 0, 100)
	) / 4

	if avg >= 80 then
		return "Thriving"
	elseif avg >= 55 then
		return "Happy"
	elseif avg >= 30 then
		return "Content"
	else
		return "Needs Care"
	end
end

function CareLogic.GetEffectiveTopSpeed(
	baseSpeed: number,
	stats: MooseStats,
	nowTime: number?
): number
	local now = if nowTime ~= nil then nowTime else os.time()
	local avg = (
		clamp(stats.Hunger, 0, 100)
		+ clamp(stats.Cleanliness, 0, 100)
		+ clamp(stats.Thirst, 0, 100)
		+ clamp(stats.Happiness, 0, 100)
	) / 4

	-- Gentle non-punitive curve: minimum 70% of base speed even when all care stats hit 0.
	local careMultiplier = 0.70 + 0.30 * (avg / 100)
	local hoofMultiplier = if stats.HoofBuffUntil > now then Config.HOOF_BUFF_SPEED_MULT else 1.0

	return math.max(0, baseSpeed) * careMultiplier * hoofMultiplier
end

return CareLogic
