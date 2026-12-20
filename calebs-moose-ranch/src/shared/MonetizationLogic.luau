--!strict

local Config = require(script.Parent.Config)
local EconomyLogic = require(script.Parent.EconomyLogic)
local MonetizationConfig = require(script.Parent.MonetizationConfig)
local MooseCatalog = require(script.Parent.MooseCatalog)
local Types = require(script.Parent.Types)

type DeveloperProductInfo = Types.DeveloperProductInfo
type PlayerData = Types.PlayerData

local MonetizationLogic = {
	MAX_RECORDED_RECEIPTS = 50,
}

function MonetizationLogic.AreAllTackItemsUnlocked(playerData: PlayerData): boolean
	for _, color in MooseCatalog.TackColors do
		if not EconomyLogic.IsTackUnlocked(playerData, "color", color.Id) then
			return false
		end
	end
	for _, acc in MooseCatalog.Accessories do
		if not EconomyLogic.IsTackUnlocked(playerData, "accessory", acc.Id) then
			return false
		end
	end
	return true
end

function MonetizationLogic.HasProcessedReceipt(playerData: PlayerData, purchaseId: string): boolean
	local list = playerData.ProcessedReceipts
	if type(list) ~= "table" or type(purchaseId) ~= "string" or purchaseId == "" then
		return false
	end
	return table.find(list, purchaseId) ~= nil
end

function MonetizationLogic.RecordReceipt(playerData: PlayerData, purchaseId: string)
	if type(purchaseId) ~= "string" or purchaseId == "" then
		return
	end
	local list = playerData.ProcessedReceipts
	if type(list) ~= "table" then
		list = {}
		playerData.ProcessedReceipts = list
	end
	if table.find(list, purchaseId) ~= nil then
		return
	end
	table.insert(list, purchaseId)
	while #list > MonetizationLogic.MAX_RECORDED_RECEIPTS do
		table.remove(list, 1)
	end
end

function MonetizationLogic.CanPromptProduct(
	playerData: PlayerData,
	productKey: string
): (boolean, string?)
	local product = MonetizationConfig.ProductsById[productKey]
	if not product then
		return false, "Unknown shop product."
	end

	if product.RewardKind == "UnlockNextStall" or product.RewardKind == "UnlockAllStalls" then
		if playerData.UnlockedStalls >= Config.MAX_STALLS then
			return false, "All 6 stalls are already unlocked!"
		end
	elseif product.RewardKind == "UnlockAllTack" then
		if MonetizationLogic.AreAllTackItemsUnlocked(playerData) then
			return false, "You already own every gear color and accessory!"
		end
	end

	return true, nil
end

-- Applies a product reward to PlayerData.
-- Returns: (applied, summaryMessage, stallsChanged)
function MonetizationLogic.ApplyProductReward(
	playerData: PlayerData,
	product: DeveloperProductInfo
): (boolean, string, boolean)
	local kind = product.RewardKind

	if kind == "Coins" then
		local amount = math.max(0, math.floor(product.CoinsAmount or 0))
		playerData.Coins += amount
		return true, string.format("Added %d Pinecones to your balance!", amount), false
	elseif kind == "UnlockNextStall" then
		if playerData.UnlockedStalls < Config.MAX_STALLS then
			playerData.UnlockedStalls += 1
			return true,
				string.format("Stall #%d unlocked immediately!", playerData.UnlockedStalls),
				true
		end
		local fallback = math.max(0, math.floor(product.CoinsAmount or 500))
		playerData.Coins += fallback
		return true,
			string.format(
				"All 6 stalls were already unlocked—granted %d bonus Pinecones instead!",
				fallback
			),
			false
	elseif kind == "UnlockAllStalls" then
		if playerData.UnlockedStalls < Config.MAX_STALLS then
			playerData.UnlockedStalls = Config.MAX_STALLS
			return true, "All 6 stalls are now unlocked!", true
		end
		local fallback = math.max(0, math.floor(product.CoinsAmount or 2000))
		playerData.Coins += fallback
		return true,
			string.format(
				"All 6 stalls were already unlocked—granted %d bonus Pinecones instead!",
				fallback
			),
			false
	elseif kind == "TreatBundle" then
		if type(playerData.Treats) ~= "table" then
			playerData.Treats = {}
		end
		local treats = product.Treats
		if treats then
			for treatId, qty in treats do
				local info = MooseCatalog.TreatsById[treatId]
				if info and not info.Infinite and type(qty) == "number" and qty > 0 then
					local current = playerData.Treats[treatId] or 0
					playerData.Treats[treatId] = current + math.floor(qty)
				end
			end
		end
		return true,
			"Deluxe Moose Treat Basket added (10 Apples, 10 Wild Berries, 5 Golden Maple Treats)!",
			false
	elseif kind == "UnlockAllTack" then
		if type(playerData.UnlockedTack) ~= "table" then
			playerData.UnlockedTack = { Colors = {}, Accessories = {} }
		end
		if type(playerData.UnlockedTack.Colors) ~= "table" then
			playerData.UnlockedTack.Colors = {}
		end
		if type(playerData.UnlockedTack.Accessories) ~= "table" then
			playerData.UnlockedTack.Accessories = {}
		end

		local newlyUnlocked = 0
		for _, color in MooseCatalog.TackColors do
			if playerData.UnlockedTack.Colors[color.Id] ~= true then
				playerData.UnlockedTack.Colors[color.Id] = true
				newlyUnlocked += 1
			end
		end
		for _, acc in MooseCatalog.Accessories do
			if playerData.UnlockedTack.Accessories[acc.Id] ~= true then
				playerData.UnlockedTack.Accessories[acc.Id] = true
				newlyUnlocked += 1
			end
		end

		if newlyUnlocked > 0 then
			return true, "All gear colors and moose accessories are now unlocked!", false
		end

		local fallback = math.max(0, math.floor(product.CoinsAmount or 1200))
		playerData.Coins += fallback
		return true,
			string.format(
				"You already owned all gear—granted %d bonus Pinecones instead!",
				fallback
			),
			false
	end

	return false, "Unknown product reward.", false
end

return MonetizationLogic
