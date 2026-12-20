--!strict

local Config = {
	SCHEMA_VERSION = 1,
	DATASTORE_NAME = "CalebsMooseRanch_v1",

	STARTING_COINS = 150,
	STARTING_STALLS = 2,
	MAX_STALLS = 6,
	STALL_UNLOCK_COSTS = {
		[3] = 250,
		[4] = 500,
		[5] = 850,
		[6] = 1300,
	},

	PLOT_COUNT = 6,
	PLOT_RADIUS = 135,
	PLOT_ANGLES_DEG = { 15, 45, 75, 105, 135, 165 },

	WORLD_POSITIONS = {
		Plaza = { 0, 0, 0 },
		AdoptionLodge = { -55, 0, -55 },
		GearShop = { 55, 0, -55 },
		Arena = { 0, 0, -115 },
	},

	CARE_COOLDOWNS = {
		Feed = 4,
		Brush = 5,
		Water = 4,
		Hooves = 8,
		Pet = 3,
	},

	STAT_DECAY_PER_MINUTE = {
		Hunger = 1.4,
		Cleanliness = 1.1,
		Thirst = 1.6,
		Happiness = 0.8,
	},

	CARE_REWARDS = {
		Brush = {
			CleanlinessGain = 40,
			HappinessGain = 10,
			BondGain = 5,
			CoinReward = 12,
		},
		Water = {
			ThirstGain = 45,
			HappinessGain = 6,
			BondGain = 4,
			CoinReward = 10,
		},
		Hooves = {
			CleanlinessGain = 12,
			HappinessGain = 8,
			BondGain = 6,
			CoinReward = 15,
		},
		Pet = {
			HappinessGain = 18,
			BondGain = 6,
			CoinReward = 8,
		},
	},

	HOOF_BUFF_DURATION = 180,
	HOOF_BUFF_SPEED_MULT = 1.12,

	HURDLE_COUNT = 6,
	HURDLE_REWARD_COINS = 20,
	HURDLE_REWARD_BOND = 8,
	HURDLE_COOLDOWN = 8,

	TRAIL_COIN_COUNT = 16,
	TRAIL_COIN_REWARD = 15,
	TRAIL_COIN_RESPAWN = 45,

	BOND_MAX_LEVEL = 10,
	BOND_XP_THRESHOLDS = { 0, 40, 90, 160, 250, 360, 500, 670, 870, 1100 },

	GAIT_MULTIPLIERS = {
		Walk = 0.35,
		Trot = 0.65,
		Gallop = 1.0,
	},

	DEFAULT_TREAT_ID = "willow_twigs",
	DEFAULT_TACK = {
		SaddleColorId = "saddle_brown",
		BlanketColorId = "ebony",
		BridleColorId = "saddle_brown",
		AccessoryId = "none",
	},
	STARTING_TREATS = {
		apple = 2,
		berries = 1,
		maple_cube = 0,
	},

	MAX_MOOSE_NAME_LENGTH = 24,
	AUTOSAVE_INTERVAL = 180,

	-- Yucky stall muck-out chore
	MUCK_BUILDUP_SECONDS = 75,
	MUCK_FEED_BOOST_SECONDS = 35,
	MUCK_INITIAL_BUILDUP_SECONDS = 45,
	MUCK_HOLD_DURATION = 1.6,
	MUCK_REWARD_COINS = 25,
	MUCK_REWARD_BOND = 8,
	MUCK_REWARD_CLEANLINESS = 18,
	MUCK_REWARD_HAPPINESS = 12,
	MUCK_DIRTY_DECAY_MULT = 1.5,
}

return Config
