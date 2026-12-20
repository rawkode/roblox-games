--!strict

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local function resolveSharedDir(): string
	local candidates = {
		"src/shared",
		"seraphinas-stable/src/shared",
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

	local moduleNames =
		{ "Types", "Config", "HorseCatalog", "CareLogic", "EconomyLogic", "Remotes" }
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
local HorseCatalog = loadShared("HorseCatalog")
local CareLogic = loadShared("CareLogic")
local EconomyLogic = loadShared("EconomyLogic")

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
	assertEqual(Config.DATASTORE_NAME, "SeraphinasStable_v1")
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
	assertEqual(Config.WORLD_POSITIONS.AdoptionBarn[1], -55)
	assertEqual(Config.WORLD_POSITIONS.TackShop[1], 55)
	assertEqual(Config.WORLD_POSITIONS.Arena[3], -115)
	assertEqual(Config.MAX_HORSE_NAME_LENGTH, 24)
	assertEqual(Config.AUTOSAVE_INTERVAL, 180)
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
-- HorseCatalog Tests
-- =====================================================================

test("HorseCatalog: 10 breeds (7 Realistic, 3 Magical) with valid defaults", function()
	assertEqual(#HorseCatalog.Breeds, 10)
	local realisticCount = 0
	local magicalCount = 0

	for _, breed in HorseCatalog.Breeds do
		assertEqual(HorseCatalog.BreedsById[breed.Id], breed, "BreedsById lookup for " .. breed.Id)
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
			HorseCatalog.CoatsById[breed.DefaultCoatId] ~= nil,
			"default coat valid: " .. breed.Id
		)
		assertTrue(
			HorseCatalog.MarkingsById[breed.DefaultMarkingId] ~= nil,
			"default marking valid: " .. breed.Id
		)
		assertTrue(
			HorseCatalog.ManesById[breed.DefaultManeId] ~= nil,
			"default mane valid: " .. breed.Id
		)
		assertTrue(breed.CustomModelName ~= "", "CustomModelName non-empty: " .. breed.Id)

		if breed.Category == "Realistic" then
			realisticCount += 1
		elseif breed.Category == "Magical" then
			magicalCount += 1
		end
	end

	assertEqual(realisticCount, 7)
	assertEqual(magicalCount, 3)

	local unicorn = HorseCatalog.BreedsById["unicorn"]
	assertTrue(
		unicorn.HasHorn and not unicorn.HasWings and not unicorn.CanGlide and unicorn.SparkleAura
	)

	local pegasus = HorseCatalog.BreedsById["pegasus"]
	assertTrue(not pegasus.HasHorn and pegasus.HasWings and pegasus.CanGlide)

	local alicorn = HorseCatalog.BreedsById["starlight_alicorn"]
	assertTrue(alicorn.HasHorn and alicorn.HasWings and alicorn.CanGlide and alicorn.SparkleAura)
end)

test("HorseCatalog: 3 valid starter presets", function()
	assertEqual(#HorseCatalog.StarterPresets, 3)
	for _, preset in HorseCatalog.StarterPresets do
		assertTrue(
			HorseCatalog.BreedsById[preset.BreedId] ~= nil,
			"preset breed valid: " .. preset.Id
		)
		assertTrue(HorseCatalog.CoatsById[preset.CoatId] ~= nil, "preset coat valid: " .. preset.Id)
		assertTrue(
			HorseCatalog.MarkingsById[preset.MarkingId] ~= nil,
			"preset marking valid: " .. preset.Id
		)
		assertTrue(HorseCatalog.ManesById[preset.ManeId] ~= nil, "preset mane valid: " .. preset.Id)
	end
end)

test("HorseCatalog: coats, markings, manes have valid RGB and expected counts", function()
	assertEqual(#HorseCatalog.Coats, 15)
	local natCoats, magCoats = 0, 0
	for _, coat in HorseCatalog.Coats do
		assertEqual(HorseCatalog.CoatsById[coat.Id], coat)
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

	assertEqual(#HorseCatalog.Markings, 7)
	for _, marking in HorseCatalog.Markings do
		assertEqual(HorseCatalog.MarkingsById[marking.Id], marking)
		assertRGB(marking.AccentColor, "marking " .. marking.Id)
	end

	assertEqual(#HorseCatalog.Manes, 8)
	for _, mane in HorseCatalog.Manes do
		assertEqual(HorseCatalog.ManesById[mane.Id], mane)
		assertRGB(mane.Color, "mane " .. mane.Id .. " Color")
		assertRGB(mane.HighlightColor, "mane " .. mane.Id .. " HighlightColor")
	end
end)

test("HorseCatalog: treats, tack colors, and accessories", function()
	assertEqual(#HorseCatalog.Treats, 4)
	local hay = HorseCatalog.TreatsById["hay"]
	assertTrue(hay ~= nil and hay.Price == 0 and hay.Infinite)
	for _, treat in HorseCatalog.Treats do
		assertEqual(HorseCatalog.TreatsById[treat.Id], treat)
		assertRGB(treat.Color, "treat " .. treat.Id)
		if treat.Id ~= "hay" then
			assertTrue(not treat.Infinite and treat.Price > 0, "paid treat: " .. treat.Id)
		end
	end

	assertEqual(#HorseCatalog.TackColors, 10)
	local freeColorCount = 0
	for _, tc in HorseCatalog.TackColors do
		assertEqual(HorseCatalog.TackColorsById[tc.Id], tc)
		assertRGB(tc.Color, "tackColor " .. tc.Id)
		if tc.Price == 0 then
			freeColorCount += 1
		else
			assertTrue(tc.Price >= 40 and tc.Price <= 120, "tack color price 40..120: " .. tc.Id)
		end
	end
	assertEqual(freeColorCount, 2)
	assertEqual(HorseCatalog.TackColorsById["saddle_brown"].Price, 0)
	assertEqual(HorseCatalog.TackColorsById["ebony"].Price, 0)

	assertEqual(#HorseCatalog.Accessories, 5)
	assertEqual(HorseCatalog.AccessoriesById["none"].Price, 0)
	for _, acc in HorseCatalog.Accessories do
		assertEqual(HorseCatalog.AccessoriesById[acc.Id], acc)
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

	-- Default feed uses hay (infinite)
	local feedHay = CareLogic.ComputeCareAction(low, "Feed", nil, 1000)
	assertTrue(feedHay.Success)
	assertEqual(feedHay.UsedTreatId, "hay")
	assertEqual(feedHay.ConsumeTreat, false)
	assertEqual(feedHay.Stats.Hunger, 50)
	assertEqual(feedHay.Stats.Happiness, 45)
	assertTrue(feedHay.LeveledUp)
	assertEqual(feedHay.NewBondLevel, 2)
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

test("EconomyLogic: CreateDefaultPlayerData and CreateHorseRecord", function()
	local pd = EconomyLogic.CreateDefaultPlayerData(500)
	assertEqual(pd.SchemaVersion, 1)
	assertEqual(pd.Coins, 150)
	assertEqual(pd.UnlockedStalls, 2)
	assertEqual(pd.HasClaimedStarter, false)
	assertEqual(pd.ActiveHorseId, nil)
	assertEqual(#pd.Horses, 0)
	assertEqual(pd.UnlockedTack.Colors["saddle_brown"], true)
	assertEqual(pd.UnlockedTack.Colors["ebony"], true)
	assertEqual(pd.UnlockedTack.Accessories["none"], true)
	assertEqual(pd.LastSavedAt, 500)

	local horse = EconomyLogic.CreateHorseRecord(
		"h1",
		"   Starlight Breeze Of The Meadow Valley   ",
		"arabian",
		"bay",
		"face_blaze",
		"black",
		1,
		505
	)
	assertEqual(horse.Id, "h1")
	assertTrue(#horse.Name <= Config.MAX_HORSE_NAME_LENGTH)
	assertEqual(horse.BreedId, "arabian")
	assertEqual(horse.Location, "stall")
	assertEqual(horse.StallIndex, 1)
	assertEqual(horse.Stats.BondLevel, 1)
	assertEqual(horse.CreatedAt, 505)
end)

test("EconomyLogic: ValidateHorseCustomization and CalculateAdoptionCost", function()
	local ok, err = EconomyLogic.ValidateHorseCustomization(
		"unicorn",
		"rose_quartz",
		"starry_shimmer",
		"pastel_rainbow"
	)
	assertTrue(ok and err == nil)
	assertEqual(
		EconomyLogic.CalculateAdoptionCost(
			"unicorn",
			"rose_quartz",
			"starry_shimmer",
			"pastel_rainbow"
		),
		1000 + 120 + 180 + 150
	)

	local badBreed = EconomyLogic.ValidateHorseCustomization("dragon", "bay", "solid", "black")
	assertEqual(badBreed, false)
	assertEqual(EconomyLogic.CalculateAdoptionCost("dragon", "bay", "solid", "black"), nil)

	local badCoat = EconomyLogic.ValidateHorseCustomization("mustang", "neon", "solid", "black")
	assertEqual(badCoat, false)

	local badMarking = EconomyLogic.ValidateHorseCustomization("mustang", "bay", "stripes", "black")
	assertEqual(badMarking, false)

	local badMane = EconomyLogic.ValidateHorseCustomization("mustang", "bay", "solid", "glitter")
	assertEqual(badMane, false)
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
		pd.Horses,
		EconomyLogic.CreateHorseRecord(
			"h1",
			"Clover",
			"shetland_pony",
			"dapple_grey",
			"dapples",
			"silver",
			1,
			100
		)
	)
	hasFree, slot = EconomyLogic.HasFreeStall(pd)
	assertTrue(hasFree)
	assertEqual(slot, 2)

	table.insert(
		pd.Horses,
		EconomyLogic.CreateHorseRecord(
			"h2",
			"Maple",
			"quarter_horse",
			"chestnut",
			"face_blaze",
			"chestnut",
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
	assertEqual(EconomyLogic.IsTackUnlocked(pd, "color", "blush_pink"), false)
	assertEqual(EconomyLogic.IsTackUnlocked(pd, "accessory", "flower_crown"), false)
	assertEqual(EconomyLogic.IsTackUnlocked(pd, "color", "nonexistent"), false)
	assertEqual(EconomyLogic.IsTackUnlocked(pd, "invalid", "ebony"), false)

	pd.UnlockedTack.Colors["blush_pink"] = true
	pd.UnlockedTack.Accessories["flower_crown"] = true
	assertTrue(EconomyLogic.IsTackUnlocked(pd, "color", "blush_pink"))
	assertTrue(EconomyLogic.IsTackUnlocked(pd, "saddle", "blush_pink"))
	assertTrue(EconomyLogic.IsTackUnlocked(pd, "accessory", "flower_crown"))
end)

test("EconomyLogic: SanitizePlayerData handles nil, corruption, and valid data", function()
	local fromNil = EconomyLogic.SanitizePlayerData(nil, 200)
	assertEqual(fromNil.Coins, Config.STARTING_COINS)
	assertEqual(fromNil.UnlockedStalls, Config.STARTING_STALLS)
	assertEqual(fromNil.LastSavedAt, 200)

	local corrupted = EconomyLogic.SanitizePlayerData({
		Coins = -500,
		UnlockedStalls = 99,
		ActiveHorseId = "missing_id",
		Treats = { apple = -3, carrot = 4.9, unknown_treat = 50, hay = 99 },
		UnlockedTack = {
			Colors = { lavender = true, fake_color = true },
			Accessories = { mane_bows = true },
		},
		Horses = {
			{
				Id = "h_ok",
				Name = "  Bella\n ",
				BreedId = "bogus_breed",
				CoatId = "bogus_coat",
				MarkingId = "bogus_marking",
				ManeId = "bogus_mane",
				Location = "moon",
				StallIndex = 99,
				Tack = {
					SaddleColorId = "lavender",
					BlanketColorId = "celestial_gold", -- locked -> fallback
					BridleColorId = "unknown",
					AccessoryId = "mane_bows",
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
	assertEqual(corrupted.Treats.carrot, 4)
	assertEqual(corrupted.Treats.unknown_treat, nil)
	assertEqual(corrupted.Treats.hay, nil)
	assertEqual(corrupted.UnlockedTack.Colors["saddle_brown"], true)
	assertEqual(corrupted.UnlockedTack.Colors["lavender"], true)
	assertEqual(corrupted.UnlockedTack.Colors["fake_color"], nil)
	assertEqual(#corrupted.Horses, 1)
	assertEqual(corrupted.HasClaimedStarter, true)
	assertEqual(corrupted.ActiveHorseId, "h_ok")

	local h = corrupted.Horses[1]
	assertEqual(h.Name, "Bella")
	assertEqual(h.BreedId, HorseCatalog.Breeds[1].Id)
	assertEqual(h.Location, "stall")
	assertEqual(h.StallIndex, 1)
	assertEqual(h.Tack.SaddleColorId, "lavender")
	assertEqual(h.Tack.BlanketColorId, Config.DEFAULT_TACK.BlanketColorId)
	assertEqual(h.Tack.AccessoryId, "mane_bows")
	assertEqual(h.Stats.Hunger, 100)
	assertEqual(h.Stats.Cleanliness, 0)
	assertEqual(h.Stats.Happiness, 55)
	assertEqual(h.Stats.BondLevel, 4)
end)

-- =====================================================================
-- Remotes contract test
-- =====================================================================

test("Remotes: exports InitServer, WaitClient, and all 21 RemoteEvents", function()
	assertEqual(type(Remotes.InitServer), "function")
	assertEqual(type(Remotes.WaitClient), "function")
	assertEqual(#Remotes.REMOTE_NAMES, 21)

	local expected = {
		StateSync = true,
		CareFX = true,
		Notification = true,
		OpenUI = true,
		TrailCoinCollected = true,
		ClientReady = true,
		ClaimStarter = true,
		PerformCare = true,
		AdoptHorse = true,
		UnlockStall = true,
		BuyTreat = true,
		BuyTackItem = true,
		UpdateHorseTack = true,
		RenameHorse = true,
		SetHorseLocation = true,
		MountHorse = true,
		DismountHorse = true,
		WhistleHorse = true,
		TeleportHome = true,
		SetHorseAnimState = true,
		HurdleCleared = true,
	}
	for _, name in Remotes.REMOTE_NAMES do
		assertTrue(expected[name], "unexpected remote: " .. name)
		expected[name] = nil
	end
	assertEqual(next(expected), nil, "all expected remotes present")
end)

-- Summary
print("")
print(string.format("Tests complete: %d passed, %d failed", totalPassed, totalFailed))
if totalFailed > 0 then
	for _, f in failures do
		print("  - " .. f)
	end
	process.exit(1)
end
