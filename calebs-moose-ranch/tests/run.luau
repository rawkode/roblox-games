--!strict

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local function resolveSharedDir(): string
	local candidates = {
		"src/shared",
		"calebs-moose-ranch/src/shared",
	}
	for _, candidate in candidates do
		if fs.isDir(candidate) then
			return candidate
		end
	end
	error("Could not locate src/shared directory from cwd: " .. process.cwd)
end

local SHARED_DIR = resolveSharedDir()

local moduleCache: { [any]: any } = {}
local sharedParent = {} :: any

local function createModuleLoader()
	local nodes: { [string]: any } = {}

	local function loadModule(name: string): any
		local node = nodes[name]
		if not node then
			error("Unknown shared module: " .. tostring(name))
		end
		if moduleCache[node] ~= nil then
			return moduleCache[node]
		end

		local filePath = SHARED_DIR .. "/" .. name .. ".luau"
		local source = fs.readFile(filePath)

		local env = {
			script = node,
			require = function(target: any): any
				if type(target) == "table" and target.__mockModuleName then
					return loadModule(target.__mockModuleName)
				end
				return require(target)
			end,
		}

		local chunk = luau.load(source, {
			debugName = filePath,
			environment = env,
			injectGlobals = true,
		})
		local result = chunk()
		moduleCache[node] = result
		return result
	end

	local moduleNames = {
		"Types",
		"Config",
		"MooseCatalog",
		"CareLogic",
		"EconomyLogic",
		"SessionDataLogic",
		"RateLimiter",
		"Remotes",
		"MonetizationConfig",
		"MonetizationLogic",
		"SchoolCircuitLogic",
	}
	for _, name in moduleNames do
		local node = {
			Name = name,
			Parent = sharedParent,
			__mockModuleName = name,
		}
		nodes[name] = node
		sharedParent[name] = node
	end

	return loadModule
end

local loadShared = createModuleLoader()

-- Minimal test framework
local totalPassed = 0
local totalFailed = 0
local failures: { string } = {}

local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		totalPassed += 1
		print("[PASS] " .. name)
	else
		totalFailed += 1
		local msg = name .. " -> " .. tostring(err)
		table.insert(failures, msg)
		print("[FAIL] " .. msg)
	end
end

local function assertEqual(actual: any, expected: any, label: string?)
	if actual ~= expected then
		error(
			string.format(
				"%s: expected %s (%s), got %s (%s)",
				label or "assertEqual",
				tostring(expected),
				type(expected),
				tostring(actual),
				type(actual)
			),
			2
		)
	end
end

local function assertNear(actual: number, expected: number, eps: number?, label: string?)
	local tolerance = eps or 1e-6
	if math.abs(actual - expected) > tolerance then
		error(
			string.format(
				"%s: expected ~%s (±%s), got %s",
				label or "assertNear",
				tostring(expected),
				tostring(tolerance),
				tostring(actual)
			),
			2
		)
	end
end

local function assertTrue(cond: any, label: string?)
	if not cond then
		error((label or "assertTrue") .. ": expected truthy value, got " .. tostring(cond), 2)
	end
end

local function assertRGB(rgb: any, label: string)
	assertEqual(type(rgb), "table", label .. " type")
	assertEqual(#rgb, 3, label .. " length")
	for i = 1, 3 do
		local v = rgb[i]
		assertEqual(type(v), "number", label .. "[" .. i .. "] type")
		assertTrue(v >= 0 and v <= 255, label .. "[" .. i .. "] in 0..255")
		assertEqual(math.floor(v), v, label .. "[" .. i .. "] is integer")
	end
end

-- Load pure Luau modules unmodified
local _Types = loadShared("Types")
local Config = loadShared("Config")
local MooseCatalog = loadShared("MooseCatalog")
local CareLogic = loadShared("CareLogic")
local EconomyLogic = loadShared("EconomyLogic")
local SessionDataLogic = loadShared("SessionDataLogic")
local RateLimiter = loadShared("RateLimiter")
local MonetizationConfig = loadShared("MonetizationConfig")
local MonetizationLogic = loadShared("MonetizationLogic")
local SchoolCircuitLogic = loadShared("SchoolCircuitLogic")

-- Confirm Remotes.luau compiles cleanly without executing Roblox globals at top level
local remotesSource = fs.readFile(SHARED_DIR .. "/Remotes.luau")
local remotesChunk = luau.load(remotesSource, {
	debugName = SHARED_DIR .. "/Remotes.luau",
	injectGlobals = true,
})
local Remotes = remotesChunk()

-- =====================================================================
-- Config Tests
-- =====================================================================

test("Config: core constants and world positions", function()
	assertEqual(Config.SCHEMA_VERSION, 1)
	assertEqual(Config.DATASTORE_NAME, "CalebsMooseRanch_v1")
	assertEqual(Config.STARTING_COINS, 150)
	assertEqual(Config.STARTING_STALLS, 2)
	assertEqual(Config.MAX_STALLS, 6)
	assertEqual(Config.STALL_UNLOCK_COSTS[3], 250)
	assertEqual(Config.STALL_UNLOCK_COSTS[4], 500)
	assertEqual(Config.STALL_UNLOCK_COSTS[5], 850)
	assertEqual(Config.STALL_UNLOCK_COSTS[6], 1300)
	assertEqual(Config.PLOT_COUNT, 6)
	assertEqual(Config.PLOT_RADIUS, 135)
	assertEqual(#Config.PLOT_ANGLES_DEG, 6)
	assertEqual(Config.WORLD_POSITIONS.Plaza[1], 0)
	assertEqual(Config.WORLD_POSITIONS.AdoptionLodge[1], -55)
	assertEqual(Config.WORLD_POSITIONS.GearShop[1], 55)
	assertEqual(Config.WORLD_POSITIONS.Arena[3], -115)
	assertEqual(Config.MAX_MOOSE_NAME_LENGTH, 24)
	assertEqual(Config.DEFAULT_TREAT_ID, "willow_twigs")
	assertEqual(Config.AUTOSAVE_INTERVAL, 180)
	assertTrue(Config.MUCK_BUILDUP_SECONDS > 0)
	assertTrue(Config.MUCK_HOLD_DURATION > 0)
	assertEqual(Config.MUCK_REWARD_COINS, 25)
	assertTrue(Config.MUCK_DIRTY_DECAY_MULT > 1)
end)

test("Config: bond thresholds and gait multipliers", function()
	assertEqual(#Config.BOND_XP_THRESHOLDS, Config.BOND_MAX_LEVEL)
	assertEqual(Config.BOND_XP_THRESHOLDS[1], 0)
	for i = 2, #Config.BOND_XP_THRESHOLDS do
		assertTrue(
			Config.BOND_XP_THRESHOLDS[i] > Config.BOND_XP_THRESHOLDS[i - 1],
			"threshold strictly increasing at " .. i
		)
	end
	assertNear(Config.GAIT_MULTIPLIERS.Walk, 0.35)
	assertNear(Config.GAIT_MULTIPLIERS.Trot, 0.65)
	assertNear(Config.GAIT_MULTIPLIERS.Gallop, 1.0)
	assertNear(Config.HOOF_BUFF_SPEED_MULT, 1.12)
	assertEqual(Config.HOOF_BUFF_DURATION, 180)
end)

-- =====================================================================
-- MooseCatalog Tests
-- =====================================================================

test("MooseCatalog: 11 breeds (7 Realistic, 4 Magical) with valid defaults", function()
	assertEqual(#MooseCatalog.Breeds, 11)
	local realisticCount = 0
	local magicalCount = 0

	for _, breed in MooseCatalog.Breeds do
		assertEqual(MooseCatalog.BreedsById[breed.Id], breed, "BreedsById lookup for " .. breed.Id)
		assertTrue(breed.Price >= 0, "breed price >= 0: " .. breed.Id)
		assertTrue(breed.Stats.TopSpeed > 0, "TopSpeed > 0: " .. breed.Id)
		assertTrue(breed.Stats.Stamina > 0, "Stamina > 0: " .. breed.Id)
		assertTrue(breed.Stats.JumpPower > 0, "JumpPower > 0: " .. breed.Id)
		assertTrue(breed.Stats.TurnRate > 0, "TurnRate > 0: " .. breed.Id)
		assertTrue(
			breed.Scale.BodyLength > 0 and breed.Scale.BodyHeight > 0,
			"scale positive: " .. breed.Id
		)
		assertTrue(
			MooseCatalog.CoatsById[breed.DefaultCoatId] ~= nil,
			"default coat valid: " .. breed.Id
		)
		assertTrue(
			MooseCatalog.MarkingsById[breed.DefaultMarkingId] ~= nil,
			"default marking valid: " .. breed.Id
		)
		assertTrue(
			MooseCatalog.AntlerFinishesById[breed.DefaultAntlerId] ~= nil,
			"default antler finish valid: " .. breed.Id
		)
		assertTrue(breed.CustomModelName ~= "", "CustomModelName non-empty: " .. breed.Id)

		if breed.Category == "Realistic" then
			realisticCount += 1
		elseif breed.Category == "Magical" then
			magicalCount += 1
		end
	end

	assertEqual(realisticCount, 7)
	assertEqual(magicalCount, 4)

	local crystal = MooseCatalog.BreedsById["crystal_moose"]
	assertTrue(
		crystal.HasGlowingAntlers
			and not crystal.HasWings
			and not crystal.CanGlide
			and crystal.SparkleAura
	)

	local sky = MooseCatalog.BreedsById["sky_moose"]
	assertTrue(not sky.HasGlowingAntlers and sky.HasWings and sky.CanGlide)

	local aurora = MooseCatalog.BreedsById["aurora_moose"]
	assertTrue(
		aurora.HasGlowingAntlers and aurora.HasWings and aurora.CanGlide and aurora.SparkleAura
	)

	local kingMoose = MooseCatalog.BreedsById["calebs_king_moose"]
	assertTrue(kingMoose ~= nil, "calebs_king_moose exists")
	assertEqual(kingMoose.OwnerOnly, true)
	assertEqual(kingMoose.Price, 0)
	assertEqual(kingMoose.AntlerStyle, "royal_crown")
	assertEqual(kingMoose.DefaultCoatId, "cedar_bay")
	assertEqual(kingMoose.DefaultAntlerId, "rose_gold")
	assertTrue(
		kingMoose.HasGlowingAntlers
			and kingMoose.HasRoyalCrown
			and not kingMoose.HasWings
			and not kingMoose.CanGlide
			and kingMoose.SparkleAura
	)
end)

test("MooseCatalog: 3 valid starter presets", function()
	assertEqual(#MooseCatalog.StarterPresets, 3)
	for _, preset in MooseCatalog.StarterPresets do
		assertTrue(
			MooseCatalog.BreedsById[preset.BreedId] ~= nil,
			"preset breed valid: " .. preset.Id
		)
		assertTrue(MooseCatalog.CoatsById[preset.CoatId] ~= nil, "preset coat valid: " .. preset.Id)
		assertTrue(
			MooseCatalog.MarkingsById[preset.MarkingId] ~= nil,
			"preset marking valid: " .. preset.Id
		)
		assertTrue(
			MooseCatalog.AntlerFinishesById[preset.AntlerId] ~= nil,
			"preset antler finish valid: " .. preset.Id
		)
	end
end)

test("MooseCatalog: coats, markings, antler finishes have valid RGB and expected counts", function()
	assertEqual(#MooseCatalog.Coats, 15)
	local natCoats, magCoats = 0, 0
	for _, coat in MooseCatalog.Coats do
		assertEqual(MooseCatalog.CoatsById[coat.Id], coat)
		assertRGB(coat.Color, "coat " .. coat.Id .. " Color")
		assertRGB(coat.SecondaryColor, "coat " .. coat.Id .. " SecondaryColor")
		if coat.Category == "Natural" then
			natCoats += 1
		elseif coat.Category == "Magical" then
			magCoats += 1
		end
	end
	assertEqual(natCoats, 9)
	assertEqual(magCoats, 6)

	assertEqual(#MooseCatalog.Markings, 7)
	for _, marking in MooseCatalog.Markings do
		assertEqual(MooseCatalog.MarkingsById[marking.Id], marking)
		assertRGB(marking.AccentColor, "marking " .. marking.Id)
	end

	assertEqual(#MooseCatalog.AntlerFinishes, 8)
	for _, antler in MooseCatalog.AntlerFinishes do
		assertEqual(MooseCatalog.AntlerFinishesById[antler.Id], antler)
		assertRGB(antler.Color, "antler " .. antler.Id .. " Color")
		assertRGB(antler.HighlightColor, "antler " .. antler.Id .. " HighlightColor")
	end
end)

test("MooseCatalog: treats, gear colors, and accessories", function()
	assertEqual(#MooseCatalog.Treats, 4)
	local twigs = MooseCatalog.TreatsById["willow_twigs"]
	assertTrue(twigs ~= nil and twigs.Price == 0 and twigs.Infinite)
	for _, treat in MooseCatalog.Treats do
		assertEqual(MooseCatalog.TreatsById[treat.Id], treat)
		assertRGB(treat.Color, "treat " .. treat.Id)
		if treat.Id ~= "willow_twigs" then
			assertTrue(not treat.Infinite and treat.Price > 0, "paid treat: " .. treat.Id)
		end
	end

	assertEqual(#MooseCatalog.TackColors, 10)
	local freeColorCount = 0
	for _, tc in MooseCatalog.TackColors do
		assertEqual(MooseCatalog.TackColorsById[tc.Id], tc)
		assertRGB(tc.Color, "tackColor " .. tc.Id)
		if tc.Price == 0 then
			freeColorCount += 1
		else
			assertTrue(tc.Price >= 40 and tc.Price <= 120, "tack color price 40..120: " .. tc.Id)
		end
	end
	assertEqual(freeColorCount, 2)
	assertEqual(MooseCatalog.TackColorsById["saddle_brown"].Price, 0)
	assertEqual(MooseCatalog.TackColorsById["ebony"].Price, 0)

	assertEqual(#MooseCatalog.Accessories, 5)
	assertEqual(MooseCatalog.AccessoriesById["none"].Price, 0)
	for _, acc in MooseCatalog.Accessories do
		assertEqual(MooseCatalog.AccessoriesById[acc.Id], acc)
		assertRGB(acc.Color, "accessory " .. acc.Id)
	end
end)

-- =====================================================================
-- CareLogic Tests
-- =====================================================================

test("CareLogic: CalculateBondLevel across boundaries", function()
	assertEqual(CareLogic.CalculateBondLevel(-50), 1)
	assertEqual(CareLogic.CalculateBondLevel(0), 1)
	assertEqual(CareLogic.CalculateBondLevel(39), 1)
	assertEqual(CareLogic.CalculateBondLevel(40), 2)
	assertEqual(CareLogic.CalculateBondLevel(90), 3)
	assertEqual(CareLogic.CalculateBondLevel(1099), 9)
	assertEqual(CareLogic.CalculateBondLevel(1100), 10)
	assertEqual(CareLogic.CalculateBondLevel(99999), 10)
end)

test("CareLogic: ApplyDecay is pure, accurate, and clamps at 0", function()
	local stats = {
		Hunger = 80,
		Cleanliness = 70,
		Thirst = 60,
		Happiness = 50,
		BondXP = 45,
		BondLevel = 2,
		HoofBuffUntil = 0,
	}

	local after10 = CareLogic.ApplyDecay(stats, 600) -- 10 minutes
	-- Original must remain unchanged
	assertEqual(stats.Hunger, 80)
	assertNear(after10.Hunger, 80 - 14.0)
	assertNear(after10.Cleanliness, 70 - 11.0)
	assertNear(after10.Thirst, 60 - 16.0)
	assertNear(after10.Happiness, 50 - 8.0)
	assertEqual(after10.BondLevel, 2)

	-- Zero or negative elapsed leaves stats untouched
	local afterNeg = CareLogic.ApplyDecay(stats, -120)
	assertEqual(afterNeg.Hunger, 80)

	-- Long decay clamps at 0
	local afterLong = CareLogic.ApplyDecay(stats, 60 * 500)
	assertEqual(afterLong.Hunger, 0)
	assertEqual(afterLong.Cleanliness, 0)
	assertEqual(afterLong.Thirst, 0)
	assertEqual(afterLong.Happiness, 0)
end)

test("CareLogic: ComputeCareAction for all actions and edge cases", function()
	local low = {
		Hunger = 20,
		Cleanliness = 30,
		Thirst = 25,
		Happiness = 40,
		BondXP = 38,
		BondLevel = 1,
		HoofBuffUntil = 0,
	}

	-- Default feed uses willow_twigs (infinite)
	local feedTwigs = CareLogic.ComputeCareAction(low, "Feed", nil, 1000)
	assertTrue(feedTwigs.Success)
	assertEqual(feedTwigs.UsedTreatId, "willow_twigs")
	assertEqual(feedTwigs.ConsumeTreat, false)
	assertEqual(feedTwigs.Stats.Hunger, 50)
	assertEqual(feedTwigs.Stats.Happiness, 45)
	assertTrue(feedTwigs.LeveledUp)
	assertEqual(feedTwigs.NewBondLevel, 2)
	-- Input table unchanged
	assertEqual(low.Hunger, 20)

	-- Feed apple (consumed)
	local feedApple = CareLogic.ComputeCareAction(low, "Feed", "apple", 1000)
	assertTrue(feedApple.Success)
	assertEqual(feedApple.UsedTreatId, "apple")
	assertEqual(feedApple.ConsumeTreat, true)
	assertEqual(feedApple.Stats.Hunger, 60)

	-- Feed invalid treat
	local badTreat = CareLogic.ComputeCareAction(low, "Feed", "mystery_snack", 1000)
	assertEqual(badTreat.Success, false)
	assertTrue(badTreat.Error ~= nil)

	-- Brush clamps at 100
	local brush = CareLogic.ComputeCareAction({
		Hunger = 90,
		Cleanliness = 85,
		Thirst = 90,
		Happiness = 96,
		BondXP = 0,
		BondLevel = 1,
		HoofBuffUntil = 0,
	}, "Brush", nil, 1000)
	assertTrue(brush.Success)
	assertEqual(brush.Stats.Cleanliness, 100)
	assertEqual(brush.Stats.Happiness, 100)

	-- Water
	local water = CareLogic.ComputeCareAction(low, "Water", nil, 1000)
	assertTrue(water.Success)
	assertEqual(water.Stats.Thirst, 70)

	-- Hooves applies buff
	local hooves = CareLogic.ComputeCareAction(low, "Hooves", nil, 1000)
	assertTrue(hooves.Success)
	assertTrue(hooves.HoofBuffApplied)
	assertEqual(hooves.Stats.HoofBuffUntil, 1000 + Config.HOOF_BUFF_DURATION)

	-- Pet
	local pet = CareLogic.ComputeCareAction(low, "Pet", nil, 1000)
	assertTrue(pet.Success)
	assertEqual(pet.Stats.Happiness, 58)

	-- Invalid action
	local badAction = CareLogic.ComputeCareAction(low, "Dance" :: any, nil, 1000)
	assertEqual(badAction.Success, false)
end)

test("CareLogic: GetMood and GetEffectiveTopSpeed", function()
	local thriving = {
		Hunger = 100,
		Cleanliness = 100,
		Thirst = 100,
		Happiness = 100,
		BondXP = 0,
		BondLevel = 1,
		HoofBuffUntil = 0,
	}
	assertEqual(CareLogic.GetMood(thriving), "Thriving")
	assertNear(CareLogic.GetEffectiveTopSpeed(40, thriving, 1000), 40)

	local buffed = {
		Hunger = 100,
		Cleanliness = 100,
		Thirst = 100,
		Happiness = 100,
		BondXP = 0,
		BondLevel = 1,
		HoofBuffUntil = 1200,
	}
	assertNear(CareLogic.GetEffectiveTopSpeed(40, buffed, 1000), 40 * 1.12)
	assertNear(CareLogic.GetEffectiveTopSpeed(40, buffed, 1200), 40)

	local empty = {
		Hunger = 0,
		Cleanliness = 0,
		Thirst = 0,
		Happiness = 0,
		BondXP = 0,
		BondLevel = 1,
		HoofBuffUntil = 0,
	}
	assertEqual(CareLogic.GetMood(empty), "Needs Care")
	assertNear(CareLogic.GetEffectiveTopSpeed(40, empty, 1000), 40 * 0.70)

	local happy = {
		Hunger = 60,
		Cleanliness = 60,
		Thirst = 60,
		Happiness = 60,
		BondXP = 0,
		BondLevel = 1,
		HoofBuffUntil = 0,
	}
	assertEqual(CareLogic.GetMood(happy), "Happy")

	local content = {
		Hunger = 40,
		Cleanliness = 40,
		Thirst = 40,
		Happiness = 40,
		BondXP = 0,
		BondLevel = 1,
		HoofBuffUntil = 0,
	}
	assertEqual(CareLogic.GetMood(content), "Content")
end)

-- =====================================================================
-- EconomyLogic Tests
-- =====================================================================

test("EconomyLogic: CreateDefaultPlayerData and CreateMooseRecord", function()
	local pd = EconomyLogic.CreateDefaultPlayerData(500)
	assertEqual(pd.SchemaVersion, 1)
	assertEqual(pd.Coins, 150)
	assertEqual(pd.UnlockedStalls, 2)
	assertEqual(pd.HasClaimedStarter, false)
	assertEqual(pd.ActiveMooseId, nil)
	assertEqual(#pd.Moose, 0)
	assertEqual(pd.UnlockedTack.Colors["saddle_brown"], true)
	assertEqual(pd.UnlockedTack.Colors["ebony"], true)
	assertEqual(pd.UnlockedTack.Accessories["none"], true)
	assertEqual(pd.LastSavedAt, 500)

	local moose = EconomyLogic.CreateMooseRecord(
		"m1",
		"   Northern Pine Ranger Of Moose Creek   ",
		"timber_runner",
		"cedar_bay",
		"face_blaze",
		"dark_timber",
		1,
		505
	)
	assertEqual(moose.Id, "m1")
	assertTrue(#moose.Name <= Config.MAX_MOOSE_NAME_LENGTH)
	assertEqual(moose.BreedId, "timber_runner")
	assertEqual(moose.Location, "stall")
	assertEqual(moose.StallIndex, 1)
	assertEqual(moose.Stats.BondLevel, 1)
	assertEqual(moose.CreatedAt, 505)
end)

test("EconomyLogic: ValidateMooseCustomization and CalculateAdoptionCost", function()
	local ok, err = EconomyLogic.ValidateMooseCustomization(
		"crystal_moose",
		"aurora_mint",
		"aurora_shimmer",
		"aurora_prism"
	)
	assertTrue(ok and err == nil)
	assertEqual(
		EconomyLogic.CalculateAdoptionCost(
			"crystal_moose",
			"aurora_mint",
			"aurora_shimmer",
			"aurora_prism"
		),
		1000 + 120 + 180 + 150
	)

	local badBreed =
		EconomyLogic.ValidateMooseCustomization("dragon", "pine_brown", "solid", "velvet_brown")
	assertEqual(badBreed, false)
	assertEqual(
		EconomyLogic.CalculateAdoptionCost("dragon", "pine_brown", "solid", "velvet_brown"),
		nil
	)

	local badCoat =
		EconomyLogic.ValidateMooseCustomization("river_moose", "neon", "solid", "velvet_brown")
	assertEqual(badCoat, false)

	local badMarking = EconomyLogic.ValidateMooseCustomization(
		"river_moose",
		"pine_brown",
		"stripes",
		"velvet_brown"
	)
	assertEqual(badMarking, false)

	local badAntler =
		EconomyLogic.ValidateMooseCustomization("river_moose", "pine_brown", "solid", "glitter")
	assertEqual(badAntler, false)
end)

test("EconomyLogic: CanUnlockNextStall and HasFreeStall", function()
	local pd = EconomyLogic.CreateDefaultPlayerData(100)
	local hasFree, slot = EconomyLogic.HasFreeStall(pd)
	assertTrue(hasFree)
	assertEqual(slot, 1)

	-- Too expensive (150 < 250)
	local canUnlock, nextIdx, cost = EconomyLogic.CanUnlockNextStall(pd)
	assertEqual(canUnlock, false)
	assertEqual(nextIdx, 3)
	assertEqual(cost, 250)

	pd.Coins = 300
	canUnlock, nextIdx, cost = EconomyLogic.CanUnlockNextStall(pd)
	assertTrue(canUnlock)
	assertEqual(nextIdx, 3)
	assertEqual(cost, 250)

	-- Fill stall 1 and check gap handling
	table.insert(
		pd.Moose,
		EconomyLogic.CreateMooseRecord(
			"m1",
			"Acorn",
			"woodland_calf",
			"chestnut_bark",
			"frost_dapples",
			"velvet_brown",
			1,
			100
		)
	)
	hasFree, slot = EconomyLogic.HasFreeStall(pd)
	assertTrue(hasFree)
	assertEqual(slot, 2)

	table.insert(
		pd.Moose,
		EconomyLogic.CreateMooseRecord(
			"m2",
			"Birch",
			"eastern_moose",
			"pine_brown",
			"face_blaze",
			"driftwood_tan",
			2,
			101
		)
	)
	hasFree, slot = EconomyLogic.HasFreeStall(pd)
	assertEqual(hasFree, false)
	assertEqual(slot, nil)

	-- At max stalls
	pd.UnlockedStalls = Config.MAX_STALLS
	pd.Coins = 99999
	canUnlock, nextIdx = EconomyLogic.CanUnlockNextStall(pd)
	assertEqual(canUnlock, false)
	assertEqual(nextIdx, nil)
end)

test("EconomyLogic: IsTackUnlocked", function()
	local pd = EconomyLogic.CreateDefaultPlayerData(100)
	assertTrue(EconomyLogic.IsTackUnlocked(pd, "color", "saddle_brown"))
	assertTrue(EconomyLogic.IsTackUnlocked(pd, "color", "ebony"))
	assertTrue(EconomyLogic.IsTackUnlocked(pd, "accessory", "none"))
	assertEqual(EconomyLogic.IsTackUnlocked(pd, "color", "pine_green"), false)
	assertEqual(EconomyLogic.IsTackUnlocked(pd, "accessory", "pine_wreath"), false)
	assertEqual(EconomyLogic.IsTackUnlocked(pd, "color", "nonexistent"), false)
	assertEqual(EconomyLogic.IsTackUnlocked(pd, "invalid", "ebony"), false)

	pd.UnlockedTack.Colors["pine_green"] = true
	pd.UnlockedTack.Accessories["pine_wreath"] = true
	assertTrue(EconomyLogic.IsTackUnlocked(pd, "color", "pine_green"))
	assertTrue(EconomyLogic.IsTackUnlocked(pd, "saddle", "pine_green"))
	assertTrue(EconomyLogic.IsTackUnlocked(pd, "halter", "pine_green"))
	assertTrue(EconomyLogic.IsTackUnlocked(pd, "accessory", "pine_wreath"))
end)

test("EconomyLogic: SanitizePlayerData handles nil, corruption, and valid data", function()
	local fromNil = EconomyLogic.SanitizePlayerData(nil, 200)
	assertEqual(fromNil.Coins, Config.STARTING_COINS)
	assertEqual(fromNil.UnlockedStalls, Config.STARTING_STALLS)
	assertEqual(fromNil.LastSavedAt, 200)

	local corrupted = EconomyLogic.SanitizePlayerData({
		Coins = -500,
		UnlockedStalls = 99,
		ActiveMooseId = "missing_id",
		Treats = { apple = -3, berries = 4.9, unknown_treat = 50, willow_twigs = 99 },
		UnlockedTack = {
			Colors = { aurora_teal = true, fake_color = true },
			Accessories = { antler_ribbons = true },
		},
		Moose = {
			{
				Id = "m_ok",
				Name = "  Spruce\n ",
				BreedId = "bogus_breed",
				CoatId = "bogus_coat",
				MarkingId = "bogus_marking",
				AntlerId = "bogus_antler",
				Location = "moon",
				StallIndex = 99,
				Tack = {
					SaddleColorId = "aurora_teal",
					BlanketColorId = "celestial_gold", -- locked -> fallback
					BridleColorId = "unknown",
					AccessoryId = "antler_ribbons",
				},
				Stats = {
					Hunger = 999,
					Cleanliness = -10,
					Thirst = 0 / 0, -- NaN
					Happiness = 55,
					BondXP = 165,
					BondLevel = 99, -- recalculated to 4
				},
			},
			"not_a_table",
		},
	}, 999)

	assertEqual(corrupted.Coins, 0)
	assertEqual(corrupted.UnlockedStalls, Config.MAX_STALLS)
	assertEqual(corrupted.Treats.apple, 0)
	assertEqual(corrupted.Treats.berries, 4)
	assertEqual(corrupted.Treats.unknown_treat, nil)
	assertEqual(corrupted.Treats.willow_twigs, nil)
	assertEqual(corrupted.UnlockedTack.Colors["saddle_brown"], true)
	assertEqual(corrupted.UnlockedTack.Colors["aurora_teal"], true)
	assertEqual(corrupted.UnlockedTack.Colors["fake_color"], nil)
	assertEqual(#corrupted.Moose, 1)
	assertEqual(corrupted.HasClaimedStarter, true)
	assertEqual(corrupted.ActiveMooseId, "m_ok")

	local m = corrupted.Moose[1]
	assertEqual(m.Name, "Spruce")
	assertEqual(m.BreedId, MooseCatalog.Breeds[1].Id)
	assertEqual(m.Location, "stall")
	assertEqual(m.StallIndex, 1)
	assertEqual(m.Tack.SaddleColorId, "aurora_teal")
	assertEqual(m.Tack.BlanketColorId, Config.DEFAULT_TACK.BlanketColorId)
	assertEqual(m.Tack.AccessoryId, "antler_ribbons")
	assertEqual(m.Stats.Hunger, 100)
	assertEqual(m.Stats.Cleanliness, 0)
	assertEqual(m.Stats.Happiness, 55)
	assertEqual(m.Stats.BondLevel, 4)
end)

-- =====================================================================
-- Remotes contract test
-- =====================================================================

test("Remotes: exports InitServer, WaitClient, and all 26 RemoteEvents", function()
	assertEqual(type(Remotes.InitServer), "function")
	assertEqual(type(Remotes.WaitClient), "function")
	assertEqual(#Remotes.REMOTE_NAMES, 26)

	local expected = {
		StateSync = true,
		CareFX = true,
		Notification = true,
		OpenUI = true,
		TrailCoinCollected = true,
		SchoolCircuitState = true,
		ClientReady = true,
		ClaimStarter = true,
		PerformCare = true,
		AdoptMoose = true,
		UnlockStall = true,
		BuyTreat = true,
		BuyTackItem = true,
		UpdateMooseTack = true,
		RenameMoose = true,
		SetMooseLocation = true,
		MountMoose = true,
		DismountMoose = true,
		WhistleMoose = true,
		TeleportHome = true,
		SetMooseAnimState = true,
		HurdleCleared = true,
		RequestProductPurchase = true,
		SchoolCircuitAction = true,
		ToggleLeadMoose = true,
		ReturnMooseToStall = true,
	}
	for _, name in Remotes.REMOTE_NAMES do
		assertTrue(expected[name], "unexpected remote: " .. name)
		expected[name] = nil
	end
	assertEqual(next(expected), nil, "all expected remotes present")
end)

-- =====================================================================
-- SessionDataLogic Tests
-- =====================================================================

test(
	"SessionDataLogic: acquire, conflict protection, expiry, save, release, and legacy unwrap",
	function()
		local t0 = 1_700_000_000

		-- 1. Fresh nil record acquires cleanly and blocks another server even with Data == nil
		local status1, env1, data1 = SessionDataLogic.TryAcquireLock(nil, "ServerA", t0)
		assertEqual(status1, "acquired")
		assertEqual(data1, nil)
		assertTrue(env1 ~= nil and env1.EnvelopeVersion == SessionDataLogic.ENVELOPE_VERSION)
		assertTrue(env1 ~= nil and env1.Lock ~= nil and env1.Lock.JobId == "ServerA")

		local blockedEmpty = SessionDataLogic.TryAcquireLock(env1, "ServerB", t0 + 1)
		assertEqual(blockedEmpty, "locked")
		local canRelEmpty, releasedEmpty = SessionDataLogic.TransformReleaseOnly(env1, "ServerA")
		assertTrue(canRelEmpty)
		assertTrue(releasedEmpty ~= nil and releasedEmpty.Lock == nil)

		-- Populate save on ServerA
		local profile = EconomyLogic.CreateDefaultPlayerData(t0)
		profile.Coins = 420
		local canSaveA, savedEnvA =
			SessionDataLogic.TransformSave(env1, profile, "ServerA", t0 + 10, false)
		assertTrue(canSaveA)
		assertTrue(savedEnvA ~= nil and savedEnvA.Data.Coins == 420)
		assertTrue(savedEnvA.Lock ~= nil and savedEnvA.Lock.JobId == "ServerA")

		-- 2. Active lock held by ServerA blocks ServerB
		local statusB, envB = SessionDataLogic.TryAcquireLock(savedEnvA, "ServerB", t0 + 60)
		assertEqual(statusB, "locked")
		assertEqual(envB, nil)

		-- ServerB cannot overwrite ServerA's active lock
		local wiped = EconomyLogic.CreateDefaultPlayerData(t0 + 60)
		local canSaveB, savedEnvB =
			SessionDataLogic.TransformSave(savedEnvA, wiped, "ServerB", t0 + 60, false)
		assertEqual(canSaveB, false)
		assertEqual(savedEnvB, nil)

		-- ServerB cannot release ServerA's lock
		local relB, relEnvB = SessionDataLogic.TransformReleaseOnly(savedEnvA, "ServerB")
		assertEqual(relB, false)
		assertEqual(relEnvB, nil)

		-- 3. Same JobId refreshes and saves with releaseLock=true
		local canRelSaveA, releasedEnv =
			SessionDataLogic.TransformSave(savedEnvA, profile, "ServerA", t0 + 90, true)
		assertTrue(canRelSaveA)
		assertTrue(releasedEnv ~= nil and releasedEnv.Lock == nil)
		assertEqual(releasedEnv.Data.Coins, 420)

		-- Stale ServerA cannot save after releasing its own lock either
		local staleOwnSave, staleOwnEnv =
			SessionDataLogic.TransformSave(releasedEnv, wiped, "ServerA", t0 + 91, true)
		assertEqual(staleOwnSave, false)
		assertEqual(staleOwnEnv, nil)

		-- 4. Expired lock (>= TTL) is safely stolen preserving existing data
		local expiredEnv = {
			EnvelopeVersion = SessionDataLogic.ENVELOPE_VERSION,
			Lock = { JobId = "DeadServer", AcquiredAt = t0 },
			Data = profile,
		}
		local statusC, envC, dataC = SessionDataLogic.TryAcquireLock(
			expiredEnv,
			"ServerC",
			t0 + SessionDataLogic.SESSION_LOCK_TTL
		)
		assertEqual(statusC, "acquired")
		assertTrue(envC ~= nil and envC.Lock ~= nil and envC.Lock.JobId == "ServerC")
		assertEqual(dataC.Coins, 420)

		-- After ServerC saves newer progress and releases the lock, DeadServer finishing late is rejected
		local newerProfile = EconomyLogic.CreateDefaultPlayerData(t0 + 301)
		newerProfile.Coins = 500
		local savedC, releasedC =
			SessionDataLogic.TransformSave(envC, newerProfile, "ServerC", t0 + 302, true)
		assertTrue(savedC)
		assertTrue(releasedC ~= nil and releasedC.Lock == nil)
		local lateDeadSave, lateDeadEnv =
			SessionDataLogic.TransformSave(releasedC, { Coins = 31 }, "DeadServer", t0 + 303, true)
		assertEqual(lateDeadSave, false)
		assertEqual(lateDeadEnv, nil)
		assertEqual(releasedC.Data.Coins, 500)

		-- 5. TransformReleaseOnly clears own lock without modifying data
		local relC, relEnvC = SessionDataLogic.TransformReleaseOnly(envC, "ServerC")
		assertTrue(relC)
		assertTrue(relEnvC ~= nil and relEnvC.Lock == nil)
		assertEqual(relEnvC.Data.Coins, 420)

		-- 6. Legacy unwrapped PlayerData migrates cleanly
		local legLock, legData = SessionDataLogic.UnwrapEnvelope(profile)
		assertEqual(legLock, nil)
		assertEqual(legData.Coins, 420)
		local legStatus, legEnv, legLoaded = SessionDataLogic.TryAcquireLock(profile, "ServerD", t0)
		assertEqual(legStatus, "acquired")
		assertTrue(legEnv ~= nil and legEnv.Lock ~= nil and legEnv.Lock.JobId == "ServerD")
		assertEqual(legLoaded.Coins, 420)
	end
)

-- =====================================================================
-- RateLimiter Tests
-- =====================================================================

test("RateLimiter: sliding window allows quota, blocks burst, recovers, and clears", function()
	local rl = RateLimiter.New()
	assertTrue(rl:Check(101, "RenameMoose", 3, 15, 100))
	assertTrue(rl:Check(101, "RenameMoose", 3, 15, 102))
	assertTrue(rl:Check(101, "RenameMoose", 3, 15, 105))
	assertEqual(rl:Check(101, "RenameMoose", 3, 15, 106), false, "4th call blocked")

	-- Other player unaffected
	assertTrue(rl:Check(202, "RenameMoose", 3, 15, 106))

	-- Recovers once oldest timestamp falls out of window
	assertTrue(rl:Check(101, "RenameMoose", 3, 15, 115.1))

	-- ClearPlayer resets quota cleanly
	rl:ClearPlayer(101)
	assertTrue(rl:Check(101, "RenameMoose", 3, 15, 115.2))
	assertTrue(rl:Check(101, "RenameMoose", 3, 15, 115.3))
	assertTrue(rl:Check(101, "RenameMoose", 3, 15, 115.4))
end)

-- =====================================================================
-- Jump Physics Clearance Tests
-- =====================================================================

test(
	"Physics: every moose breed cleanly clears the 2.84-stud arena hurdle under Roblox gravity",
	function()
		local GRAVITY = 196.2
		local HURDLE_TOP_Y = 2.84
		for _, breed in MooseCatalog.Breeds do
			local jp = breed.Stats.JumpPower
			local apex = (jp * jp) / (2 * GRAVITY)
			assertTrue(
				apex >= 4.5,
				string.format("%s apex %.2f studs must be >= 4.5", breed.Id, apex)
			)
			assertTrue(
				apex > HURDLE_TOP_Y + 1.5,
				string.format(
					"%s apex %.2f clears %.2f hurdle with margin",
					breed.Id,
					apex,
					HURDLE_TOP_Y
				)
			)
		end
	end
)

-- =====================================================================
-- End-to-End Headless Gameplay Simulation
-- =====================================================================

test(
	"E2E simulation: full ranch progression, server-hop session locking, and outage safety",
	function()
		local mockStore: { [string]: any } = {}
		local t = 1_700_000_000
		local userId = 424242
		local key = "Player_" .. tostring(userId)
		local rl = RateLimiter.New()

		-- ServerA: Player joins and acquires lock
		local sA, envA, rawA = SessionDataLogic.TryAcquireLock(mockStore[key], "ServerA", t)
		assertEqual(sA, "acquired")
		mockStore[key] = envA
		local pA = EconomyLogic.SanitizePlayerData(rawA, t)
		assertEqual(pA.Coins, Config.STARTING_COINS)
		assertEqual(pA.HasClaimedStarter, false)

		-- Claim starter moose (Birch / Eastern Moose)
		local preset = MooseCatalog.StarterPresetsById.birch
		local hasFree, stallIdx = EconomyLogic.HasFreeStall(pA)
		assertTrue(hasFree and stallIdx == 1)
		local starterName = EconomyLogic.SanitizeMooseName("  Birch Runner  ", preset.Name)
		local starter = EconomyLogic.CreateMooseRecord(
			"moose-starter-1",
			starterName,
			preset.BreedId,
			preset.CoatId,
			preset.MarkingId,
			preset.AntlerId,
			stallIdx :: number,
			t
		)
		table.insert(pA.Moose, starter)
		pA.HasClaimedStarter = true
		pA.ActiveMooseId = starter.Id

		-- Run care loop (Feed Willow Twigs, Buy & Feed Apple, Brush, Water, Hooves, Pet)
		local twigsRes = CareLogic.ComputeCareAction(starter.Stats, "Feed", "willow_twigs", t)
		assertTrue(twigsRes.Success)
		starter.Stats = twigsRes.Stats
		pA.Coins += twigsRes.CoinReward

		local appleInfo = MooseCatalog.TreatsById.apple
		assertTrue(pA.Coins >= appleInfo.Price)
		pA.Coins -= appleInfo.Price
		pA.Treats.apple = (pA.Treats.apple or 0) + 1
		local appleRes = CareLogic.ComputeCareAction(starter.Stats, "Feed", "apple", t + 5)
		assertTrue(appleRes.Success and appleRes.ConsumeTreat)
		pA.Treats.apple -= 1
		starter.Stats = appleRes.Stats
		pA.Coins += appleRes.CoinReward

		for _, action in { "Brush", "Water", "Hooves", "Pet" } do
			local res = CareLogic.ComputeCareAction(starter.Stats, action :: any, nil, t + 10)
			assertTrue(res.Success)
			starter.Stats = res.Stats
			pA.Coins += res.CoinReward
		end

		-- Verify Hooves speed buff is active
		local baseSpd = MooseCatalog.BreedsById[starter.BreedId].Stats.TopSpeed
		local buffedSpd = CareLogic.GetEffectiveTopSpeed(baseSpd, starter.Stats, t + 15)
		assertNear(buffedSpd, baseSpd * Config.HOOF_BUFF_SPEED_MULT, 1e-4, "hoof buff active")

		-- Simulate active riding: hurdle jumps + golden pinecones until enough for Crystal + Sky Moose + Stall 3
		for round = 1, 90 do
			local nowStep = t + 20 + round * 10
			if rl:Check(userId, "HurdleCleared", 4, 5, nowStep) then
				pA.Coins += Config.HURDLE_REWARD_COINS
				starter.Stats.BondXP += Config.HURDLE_REWARD_BOND
				starter.Stats.BondLevel = CareLogic.CalculateBondLevel(starter.Stats.BondXP)
			end
			pA.Coins += Config.TRAIL_COIN_REWARD
		end
		assertTrue(starter.Stats.BondLevel >= 5, "bond level progressed from riding")

		-- Unlock Stall 3
		local canUnlock, nextStall, unlockCost = EconomyLogic.CanUnlockNextStall(pA)
		assertTrue(canUnlock and nextStall == 3 and unlockCost ~= nil)
		pA.Coins -= unlockCost :: number
		pA.UnlockedStalls = nextStall :: number

		-- Adopt custom Crystal Antler Moose (Stall 2) and Sky Winged Moose (Stall 3)
		local crystalCost = EconomyLogic.CalculateAdoptionCost(
			"crystal_moose",
			"aurora_mint",
			"aurora_shimmer",
			"aurora_prism"
		)
		assertTrue(crystalCost ~= nil and pA.Coins >= crystalCost)
		pA.Coins -= crystalCost :: number
		local _, crystalStall = EconomyLogic.HasFreeStall(pA)
		assertEqual(crystalStall, 2)
		local crystalMoose = EconomyLogic.CreateMooseRecord(
			"moose-crystal-2",
			"Borealis",
			"crystal_moose",
			"aurora_mint",
			"aurora_shimmer",
			"aurora_prism",
			crystalStall :: number,
			t + 1000
		)
		table.insert(pA.Moose, crystalMoose)

		local skyCost = EconomyLogic.CalculateAdoptionCost(
			"sky_moose",
			"glacier_blue",
			"pale_stockings",
			"bone_ivory"
		)
		assertTrue(skyCost ~= nil and pA.Coins >= skyCost)
		pA.Coins -= skyCost :: number
		local _, skyStall = EconomyLogic.HasFreeStall(pA)
		assertEqual(skyStall, 3)
		local skyMoose = EconomyLogic.CreateMooseRecord(
			"moose-sky-3",
			"Zephyr",
			"sky_moose",
			"glacier_blue",
			"pale_stockings",
			"bone_ivory",
			skyStall :: number,
			t + 1000
		)
		table.insert(pA.Moose, skyMoose)

		-- Buy and equip Pinecone Crown + Evergreen Pine color on Borealis
		local pineColor = MooseCatalog.TackColorsById.pine_green or MooseCatalog.TackColors[3]
		local crown = MooseCatalog.AccessoriesById.pine_wreath
		assertTrue(pA.Coins >= pineColor.Price + crown.Price)
		pA.Coins -= pineColor.Price
		pA.UnlockedTack.Colors[pineColor.Id] = true
		pA.Coins -= crown.Price
		pA.UnlockedTack.Accessories[crown.Id] = true
		assertTrue(EconomyLogic.IsTackUnlocked(pA, "color", pineColor.Id))
		assertTrue(EconomyLogic.IsTackUnlocked(pA, "accessory", crown.Id))
		crystalMoose.Tack.BlanketColorId = pineColor.Id
		crystalMoose.Tack.AccessoryId = crown.Id

		-- Rename starter moose and confirm gentle decay never drops effective speed below 70%
		starter.Name = EconomyLogic.SanitizeMooseName("Golden Birch", "Birch")
		local tiredStats = CareLogic.ApplyDecay(starter.Stats, 6000) -- 100 minutes
		local tiredSpeed = CareLogic.GetEffectiveTopSpeed(baseSpd, tiredStats, t + 9999)
		assertTrue(tiredSpeed >= baseSpd * 0.7 - 1e-4, "non-punitive speed floor >= 70%")

		-- Save & release lock on ServerA
		local savedOk, savedEnv =
			SessionDataLogic.TransformSave(mockStore[key], pA, "ServerA", t + 1050, true)
		assertTrue(savedOk)
		mockStore[key] = savedEnv
		local expectedCoins = pA.Coins

		-- ServerB: Player hops servers and reloads exact state cleanly
		local sB, envB, rawB = SessionDataLogic.TryAcquireLock(mockStore[key], "ServerB", t + 1060)
		assertEqual(sB, "acquired")
		mockStore[key] = envB
		local pB = EconomyLogic.SanitizePlayerData(rawB, t + 1060)
		assertEqual(pB.Coins, expectedCoins)
		assertEqual(pB.UnlockedStalls, 3)
		assertEqual(#pB.Moose, 3)
		assertEqual(pB.Moose[1].Name, "Golden Birch")
		assertEqual(pB.Moose[2].BreedId, "crystal_moose")
		assertEqual(pB.Moose[2].Tack.AccessoryId, "pine_wreath")
		assertEqual(pB.Moose[3].BreedId, "sky_moose")
		assertTrue(pB.UnlockedTack.Colors[pineColor.Id] == true)

		-- ServerC tries to load while ServerB holds lock -> refused & cannot wipe!
		local sC = SessionDataLogic.TryAcquireLock(mockStore[key], "ServerC", t + 1100)
		assertEqual(sC, "locked")
		local wipeAttempt = EconomyLogic.CreateDefaultPlayerData(t + 1100)
		local canWipe =
			SessionDataLogic.TransformSave(mockStore[key], wipeAttempt, "ServerC", t + 1100, false)
		assertEqual(canWipe, false)
		assertEqual(mockStore[key].Data.Coins, expectedCoins)
	end
)

-- =====================================================================
-- MonetizationConfig & MonetizationLogic Tests
-- =====================================================================

test("MonetizationConfig: 7 unique products and owner identity checks", function()
	assertEqual(#MonetizationConfig.Products, 7)
	local seen = {}
	for _, product in MonetizationConfig.Products do
		assertTrue(not seen[product.Id], "unique product id: " .. product.Id)
		seen[product.Id] = true
		assertEqual(MonetizationConfig.ProductsById[product.Id], product)
		assertTrue(product.SuggestedRobux > 0)
		assertRGB(product.AccentColor, product.Id)
	end

	-- Owner identity checks
	assertEqual(MonetizationConfig.IsOwnerIdentity(12345, "User", 12345, false, nil), true)
	assertEqual(MonetizationConfig.IsOwnerIdentity(99999, "User", 12345, false, nil), false)
	assertEqual(MonetizationConfig.IsOwnerIdentity(777, "Group", 500, false, 255), true)
	assertEqual(MonetizationConfig.IsOwnerIdentity(777, "Group", 500, false, 254), false)
	assertEqual(MonetizationConfig.IsOwnerIdentity(111, "User", 0, true, nil), true)
	assertEqual(MonetizationConfig.IsOwnerIdentity(111, "User", 0, false, nil), false)

	local savedAllow = table.clone(MonetizationConfig.OwnerUserIds)
	table.insert(MonetizationConfig.OwnerUserIds, 424242)
	assertEqual(MonetizationConfig.IsOwnerIdentity(424242, "User", 12345, false, nil), true)
	MonetizationConfig.OwnerUserIds = savedAllow
end)

test(
	"MonetizationLogic: rewards, CanPromptProduct, delayed fallbacks, and receipt dedupe",
	function()
		local pd = EconomyLogic.CreateDefaultPlayerData(1000)
		local startCoins = pd.Coins

		-- Coins pack
		local okCoins, _, stallsCoins =
			MonetizationLogic.ApplyProductReward(pd, MonetizationConfig.ProductsById.coins_small)
		assertTrue(okCoins and not stallsCoins)
		assertEqual(pd.Coins, startCoins + 500)

		-- Next stall + fallback when maxed
		local okNext, _, stallsNext = MonetizationLogic.ApplyProductReward(
			pd,
			MonetizationConfig.ProductsById.unlock_next_stall
		)
		assertTrue(okNext and stallsNext)
		assertEqual(pd.UnlockedStalls, 3)

		local okAll, _, stallsAll = MonetizationLogic.ApplyProductReward(
			pd,
			MonetizationConfig.ProductsById.unlock_all_stalls
		)
		assertTrue(okAll and stallsAll)
		assertEqual(pd.UnlockedStalls, Config.MAX_STALLS)

		local canPromptStall = MonetizationLogic.CanPromptProduct(pd, "unlock_next_stall")
		assertEqual(canPromptStall, false)
		local coinsBeforeFallback = pd.Coins
		local okFb, _, stallsFb = MonetizationLogic.ApplyProductReward(
			pd,
			MonetizationConfig.ProductsById.unlock_all_stalls
		)
		assertTrue(okFb and not stallsFb)
		assertEqual(pd.Coins, coinsBeforeFallback + 2000)

		-- Treat bundle
		local prevApples = pd.Treats.apple or 0
		local okTreats =
			MonetizationLogic.ApplyProductReward(pd, MonetizationConfig.ProductsById.treat_bundle)
		assertTrue(okTreats)
		assertEqual(pd.Treats.apple, prevApples + 10)
		assertEqual(pd.Treats.maple_cube, 5)

		-- Unlock all gear + fallback when already owned
		local okTack = MonetizationLogic.ApplyProductReward(
			pd,
			MonetizationConfig.ProductsById.unlock_all_tack
		)
		assertTrue(okTack)
		assertTrue(MonetizationLogic.AreAllTackItemsUnlocked(pd))
		assertEqual(MonetizationLogic.CanPromptProduct(pd, "unlock_all_tack"), false)

		local coinsBeforeTackFb = pd.Coins
		MonetizationLogic.ApplyProductReward(pd, MonetizationConfig.ProductsById.unlock_all_tack)
		assertEqual(pd.Coins, coinsBeforeTackFb + 1200)

		-- Receipt deduplication and 50-entry cap (both in MonetizationLogic and SanitizePlayerData)
		for i = 1, 60 do
			MonetizationLogic.RecordReceipt(pd, "r_" .. tostring(i))
		end
		MonetizationLogic.RecordReceipt(pd, "r_60")
		assertEqual(#(pd.ProcessedReceipts or {}), 50)
		assertEqual(MonetizationLogic.HasProcessedReceipt(pd, "r_1"), false)
		assertEqual(MonetizationLogic.HasProcessedReceipt(pd, "r_60"), true)

		local sanitized = EconomyLogic.SanitizePlayerData({
			ProcessedReceipts = { "a", "", "a", 123, "b" },
		}, 1000)
		assertEqual(#(sanitized.ProcessedReceipts or {}), 2)
		assertEqual((sanitized.ProcessedReceipts :: { string })[1], "a")
		assertEqual((sanitized.ProcessedReceipts :: { string })[2], "b")
	end
)

-- =====================================================================
-- SchoolCircuitLogic Tests
-- =====================================================================

test("SchoolCircuitLogic: 8 trail markers, 3 difficulties, and sequence generation", function()
	assertEqual(#SchoolCircuitLogic.Markers, 8)
	local expected =
		{ A = true, K = true, E = true, H = true, C = true, M = true, B = true, F = true }
	for _, m in SchoolCircuitLogic.Markers do
		assertTrue(expected[m.Letter], "valid letter: " .. m.Letter)
		expected[m.Letter] = nil
		assertEqual(SchoolCircuitLogic.MarkersByLetter[m.Letter], m)
		assertRGB(m.Color, m.Letter)
	end
	assertEqual(next(expected), nil, "all 8 trail letters present")

	assertEqual(#SchoolCircuitLogic.Difficulties, 3)
	for _, d in SchoolCircuitLogic.Difficulties do
		assertTrue(
			d.Length >= 4 and d.BaseCoins > 0 and d.PerfectBonusCoins > 0 and d.BondReward > 0
		)
	end

	for _, len in { 4, 6, 8 } do
		local seq = SchoolCircuitLogic.GenerateSequence(len)
		assertEqual(#seq, len)
		assertTrue(seq[1] == "A" or seq[1] == "K" or seq[1] == "F", "starts in South entry half")
		for i = 1, #seq do
			assertTrue(SchoolCircuitLogic.MarkersByLetter[seq[i]] ~= nil)
			if i > 1 then
				assertTrue(seq[i] ~= seq[i - 1], "no consecutive duplicate markers")
			end
		end
	end
end)

test(
	"SchoolCircuitLogic: session lifecycle, peek, mistakes, perfect bonus, and snapshot hiding",
	function()
		local seq = { "A", "K", "E", "C" }
		local s = SchoolCircuitLogic.CreateSession(1, "calf_trail", seq, 1000)
		assertTrue(s ~= nil)
		local session = s :: any

		-- Teaching snapshot exposes sequence; touching ignored during Teaching
		local teachSnap = SchoolCircuitLogic.BuildClientSnapshot(session)
		assertTrue(teachSnap.Sequence ~= nil and #teachSnap.Sequence == 4)
		assertEqual(SchoolCircuitLogic.EvaluateMarkerStep(session, "A").Result, "ignored")

		assertTrue(SchoolCircuitLogic.BeginRepeat(session))
		-- Repeating snapshot hides upcoming sequence
		local repeatSnap = SchoolCircuitLogic.BuildClientSnapshot(session)
		assertEqual(repeatSnap.Sequence, nil)

		-- Step 1 correct; lingering on A is ignored (not a mistake)
		assertEqual(SchoolCircuitLogic.EvaluateMarkerStep(session, "A").Result, "correct")
		assertEqual(SchoolCircuitLogic.EvaluateMarkerStep(session, "A").Result, "ignored")
		assertEqual(session.Mistakes, 0)

		-- Complete cleanly -> Perfect Memory bonus
		assertEqual(SchoolCircuitLogic.EvaluateMarkerStep(session, "K").Result, "correct")
		assertEqual(SchoolCircuitLogic.EvaluateMarkerStep(session, "E").Result, "correct")
		local done = SchoolCircuitLogic.EvaluateMarkerStep(session, "C")
		assertEqual(done.Result, "completed")
		assertEqual(done.PerfectBonus, 25)
		assertEqual(done.CoinsReward, 75)
		assertEqual(done.BondReward, 18)

		-- Peek works once and forfeits Perfect Bonus; 3 mistakes fails round
		local s2 = SchoolCircuitLogic.CreateSession(2, "calf_trail", seq, 1010) :: any
		assertTrue(SchoolCircuitLogic.BeginRepeat(s2))
		local peekOk = SchoolCircuitLogic.RequestReplayDemo(s2)
		assertEqual(peekOk, true)
		assertEqual(s2.Phase, "Teaching")
		assertTrue(SchoolCircuitLogic.BeginRepeat(s2))
		local peekAgain = SchoolCircuitLogic.RequestReplayDemo(s2)
		assertEqual(peekAgain, false)

		assertEqual(SchoolCircuitLogic.EvaluateMarkerStep(s2, "M").Result, "wrong")
		assertEqual(SchoolCircuitLogic.EvaluateMarkerStep(s2, "F").Result, "wrong")
		assertEqual(SchoolCircuitLogic.EvaluateMarkerStep(s2, "B").Result, "failed")
		assertEqual(s2.Phase, "Failed")

		-- EconomyLogic sanitizes SchoolCircuitsCompleted
		local sanitized = EconomyLogic.SanitizePlayerData({ SchoolCircuitsCompleted = 7 }, 1000)
		assertEqual(sanitized.SchoolCircuitsCompleted, 7)
		local sanitizedNeg = EconomyLogic.SanitizePlayerData({ SchoolCircuitsCompleted = -4 }, 1000)
		assertEqual(sanitizedNeg.SchoolCircuitsCompleted, 0)
	end
)

-- Summary
print("")
print(string.format("Tests complete: %d passed, %d failed", totalPassed, totalFailed))
if totalFailed > 0 then
	for _, f in failures do
		print("  - " .. f)
	end
	process.exit(1)
end
