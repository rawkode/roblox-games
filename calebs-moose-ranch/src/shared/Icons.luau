--!strict

-- Pictures used across the HUD, signs, prompts and messages, so the game can be played
-- without reading. A care stat and the action that restores it always share one picture:
-- when the heart bar is low, the heart button fixes it.
--
-- Stick to emoji from Unicode 12 or earlier. Newer ones (the moose, bucket or hair pick, for
-- example) can show up as empty boxes on older devices.

local Icons = {
	-- Care
	Feed = "🍎",
	Brush = "🧽",
	Water = "💧",
	Pet = "❤️",
	Hooves = "👣",
	Muck = "💩",
	Clean = "🧹",
	Bond = "⭐",

	-- Moose and riding
	Moose = "🦌",
	Adopt = "🦌➕",
	Ride = "🏇",
	GetOff = "⬇️",
	Jump = "⬆️",
	Glide = "🕊️",
	Lead = "🚶",
	Release = "👋",
	Whistle = "📣",
	Speed = "💨",
	Stamina = "⚡",

	-- Places
	Home = "🏡",
	Stall = "🛏️",
	Paddock = "🌳",
	Shop = "🛒",
	School = "🎯",

	-- Shop and status
	Coin = "🌰",
	Gear = "🎀",
	Gift = "🎁",
	Crown = "👑",
	Magic = "✨",
	Locked = "🔒",
	Unlock = "🔓",
	Name = "✏️",
	Yes = "✅",
	No = "❌",
	Again = "🔁",
	Start = "▶️",
	Next = "➡️",
	Watch = "👀",
	YourTurn = "👉",
	Party = "🎉",
	Wait = "⏳",
	ComeCloser = "👣",
	Oops = "🤔",

	Gait = {
		Walk = "🐢",
		Trot = "🐇",
		Gallop = "🚀",
	} :: { [string]: string },

	Mood = {
		Thriving = "🤩",
		Happy = "😊",
		Content = "😐",
		["Needs Care"] = "😢",
	} :: { [string]: string },

	Treats = {
		willow_twigs = "🌿",
		apple = "🍎",
		berries = "🍇",
		maple_cube = "🍁",
	} :: { [string]: string },

	Accessories = {
		none = "🚫",
		antler_ribbons = "🎀",
		pine_wreath = "🌲",
		aurora_lanterns = "🏮",
		trail_packs = "🎒",
	} :: { [string]: string },

	Products = {
		unlock_next_stall = "🛏️",
		unlock_all_stalls = "🏡",
		coins_small = "🌰",
		coins_medium = "🌰🌰",
		coins_large = "🌰🌰🌰",
		treat_bundle = "🍎",
		unlock_all_tack = "🎀",
	} :: { [string]: string },

	-- Trail School stations, keyed by arena letter
	Markers = {
		A = "🍎",
		K = "🌙",
		E = "🌲",
		H = "🐟",
		C = "🍇",
		M = "🦊",
		B = "🐸",
		F = "🌸",
	} :: { [string]: string },

	-- Message picture when the sender has nothing more specific
	Kinds = {
		success = "🎉",
		reward = "🎁",
		warning = "🤔",
		error = "🤔",
		info = "💬",
	} :: { [string]: string },
}

function Icons.Price(amount: number): string
	return Icons.Coin .. " " .. tostring(amount)
end

function Icons.StallPlate(stallIndex: number, isLocked: boolean): string
	return (if isLocked then Icons.Locked else Icons.Stall) .. " " .. tostring(stallIndex)
end

return Icons
