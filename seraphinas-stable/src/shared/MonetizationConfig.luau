--!strict

local Types = require(script.Parent.Types)

type DeveloperProductInfo = Types.DeveloperProductInfo

-- Paste Developer Product IDs created in Roblox Creator Hub ->
-- Monetization -> Developer Products into each ProductId field below.
-- Leaving ProductId = 0 keeps the product visible with its suggested price
-- while preventing live Robux prompts until configured.
local Products: { DeveloperProductInfo } = {
	{
		Id = "unlock_next_stall",
		Name = "Instant Next Stall",
		Description = "Unlock your next horse stall right away without waiting for Horseshoes.",
		Category = "Stalls",
		ProductId = 0,
		SuggestedRobux = 49,
		RewardKind = "UnlockNextStall",
		CoinsAmount = 500, -- Fallback if already at 6/6 stalls on a delayed receipt
		AccentColor = { 242, 193, 78 },
	},
	{
		Id = "unlock_all_stalls",
		Name = "Unlock All 6 Stalls",
		Description = "Open every stall in your stable immediately (full 6-horse barn).",
		Category = "Stalls",
		ProductId = 0,
		SuggestedRobux = 199,
		RewardKind = "UnlockAllStalls",
		CoinsAmount = 2000, -- Fallback if already at 6/6 stalls on a delayed receipt
		AccentColor = { 232, 140, 165 },
	},
	{
		Id = "coins_small",
		Name = "Horseshoe Pouch (+500)",
		Description = "A cozy pouch of 500 Horseshoes for horses, treats, and tack.",
		Category = "Coins",
		ProductId = 0,
		SuggestedRobux = 49,
		RewardKind = "Coins",
		CoinsAmount = 500,
		AccentColor = { 242, 193, 78 },
	},
	{
		Id = "coins_medium",
		Name = "Meadow Coin Chest (+1,500)",
		Description = "1,500 Horseshoes—great for magical coats and new breeds.",
		Category = "Coins",
		ProductId = 0,
		SuggestedRobux = 129,
		RewardKind = "Coins",
		CoinsAmount = 1500,
		AccentColor = { 126, 200, 227 },
	},
	{
		Id = "coins_large",
		Name = "Royal Treasury (+4,000)",
		Description = "4,000 Horseshoes to adopt dream horses like the Starlight Alicorn.",
		Category = "Coins",
		ProductId = 0,
		SuggestedRobux = 299,
		RewardKind = "Coins",
		CoinsAmount = 4000,
		AccentColor = { 184, 161, 227 },
	},
	{
		Id = "treat_bundle",
		Name = "Deluxe Treat Basket",
		Description = "10 Crisp Apples, 10 Sweet Carrots, and 5 Golden Sugar Cubes.",
		Category = "Items",
		ProductId = 0,
		SuggestedRobux = 79,
		RewardKind = "TreatBundle",
		Treats = {
			apple = 10,
			carrot = 10,
			golden_sugar = 5,
		},
		AccentColor = { 111, 179, 130 },
	},
	{
		Id = "unlock_all_tack",
		Name = "Master Tack Collection",
		Description = "Unlock every tack color and accessory (bows, flower crown, ribbon & more).",
		Category = "Items",
		ProductId = 0,
		SuggestedRobux = 149,
		RewardKind = "UnlockAllTack",
		CoinsAmount = 1200, -- Fallback if every tack item is already owned
		AccentColor = { 184, 161, 227 },
	},
}

local ProductsById: { [string]: DeveloperProductInfo } = {}
for _, product in Products do
	ProductsById[product.Id] = product
end

local MonetizationConfig = {
	-- Add Seraphina's Roblox UserId here if publishing under a parent's account
	-- so she always receives owner perks and her exclusive chestnut Shetland pony.
	OwnerUserIds = { 9698129900 } :: { number },

	-- Grants owner perks during local unpublished Studio playtests (CreatorId == 0).
	-- Never grants bypass on live servers.
	StudioOwnerBypass = true,

	Products = Products,
	ProductsById = ProductsById,
}

function MonetizationConfig.GetProductByAssetId(assetId: number): DeveloperProductInfo?
	if type(assetId) ~= "number" or assetId <= 0 then
		return nil
	end
	for _, product in MonetizationConfig.Products do
		if product.ProductId > 0 and product.ProductId == assetId then
			return product
		end
	end
	return nil
end

function MonetizationConfig.IsOwnerIdentity(
	userId: number,
	creatorType: any,
	creatorId: number,
	isStudio: boolean,
	groupRank: number?
): boolean
	if type(userId) ~= "number" then
		return false
	end

	if userId > 0 and table.find(MonetizationConfig.OwnerUserIds, userId) ~= nil then
		return true
	end

	local enumOk, enumCreatorType = pcall(function()
		return (Enum :: any).CreatorType
	end)
	local userCreatorType = if enumOk and enumCreatorType then enumCreatorType.User else nil
	local groupCreatorType = if enumOk and enumCreatorType then enumCreatorType.Group else nil

	local isUserCreator = creatorType == "User"
		or (userCreatorType ~= nil and creatorType == userCreatorType)
	local isGroupCreator = creatorType == "Group"
		or (groupCreatorType ~= nil and creatorType == groupCreatorType)

	if isUserCreator and type(creatorId) == "number" and creatorId > 0 and userId == creatorId then
		return true
	end

	if
		isGroupCreator
		and type(creatorId) == "number"
		and creatorId > 0
		and type(groupRank) == "number"
		and groupRank >= 255
	then
		return true
	end

	if
		isStudio
		and MonetizationConfig.StudioOwnerBypass
		and type(creatorId) == "number"
		and creatorId == 0
	then
		return true
	end

	return false
end

function MonetizationConfig.IsOwner(player: Player?): boolean
	if not player then
		return false
	end

	local userIdOk, userId = pcall(function()
		return player.UserId
	end)
	if not userIdOk or type(userId) ~= "number" then
		return false
	end

	local creatorType: any = nil
	local creatorId = 0
	local isStudio = false

	pcall(function()
		creatorType = game.CreatorType
	end)
	pcall(function()
		creatorId = game.CreatorId
	end)
	pcall(function()
		local RunService = game:GetService("RunService")
		isStudio = RunService:IsStudio()
	end)

	local groupRank: number? = nil
	local enumOk, enumCreatorType = pcall(function()
		return (Enum :: any).CreatorType
	end)
	local groupCreatorType = if enumOk and enumCreatorType then enumCreatorType.Group else nil
	local isGroupCreator = creatorType == "Group"
		or (groupCreatorType ~= nil and creatorType == groupCreatorType)
	if isGroupCreator and type(creatorId) == "number" and creatorId > 0 then
		local rankOk, rank = pcall(function()
			return player:GetRankInGroup(creatorId)
		end)
		if rankOk and type(rank) == "number" then
			groupRank = rank
		end
	end

	return MonetizationConfig.IsOwnerIdentity(userId, creatorType, creatorId, isStudio, groupRank)
end

return MonetizationConfig
