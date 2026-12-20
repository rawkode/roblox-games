--!strict

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Icons = require(ReplicatedStorage.Shared.Icons)
local MonetizationConfig = require(ReplicatedStorage.Shared.MonetizationConfig)
local MonetizationLogic = require(ReplicatedStorage.Shared.MonetizationLogic)
local RateLimiter = require(ReplicatedStorage.Shared.RateLimiter)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

type PlayerData = Types.PlayerData
type RemoteMap = Remotes.RemoteMap

type RewardSnapshot = {
	Coins: number,
	UnlockedStalls: number,
	Treats: { [string]: number },
	UnlockedColors: { [string]: boolean },
	UnlockedAccessories: { [string]: boolean },
	ProcessedReceipts: { string },
}

local MonetizationService = {}

local dataServiceRef: any = nil
local plotServiceRef: any = nil

local processingReceipt: { [number]: boolean } = {}
local limiter = RateLimiter.New()
local playerRemovingConnected = false

local function cloneRewardSnapshot(data: PlayerData): RewardSnapshot
	local treats = if type(data.Treats) == "table" then table.clone(data.Treats) else {}
	local unlockedColors = if data.UnlockedTack
			and type(data.UnlockedTack.Colors) == "table"
		then table.clone(data.UnlockedTack.Colors)
		else {}
	local unlockedAccessories = if data.UnlockedTack
			and type(data.UnlockedTack.Accessories) == "table"
		then table.clone(data.UnlockedTack.Accessories)
		else {}
	local receipts = if type(data.ProcessedReceipts) == "table"
		then table.clone(data.ProcessedReceipts)
		else {}

	return {
		Coins = data.Coins,
		UnlockedStalls = data.UnlockedStalls,
		Treats = treats,
		UnlockedColors = unlockedColors,
		UnlockedAccessories = unlockedAccessories,
		ProcessedReceipts = receipts,
	}
end

local function restoreRewardSnapshot(data: PlayerData, snapshot: RewardSnapshot)
	data.Coins = snapshot.Coins
	data.UnlockedStalls = snapshot.UnlockedStalls
	data.Treats = snapshot.Treats
	data.UnlockedTack = {
		Colors = snapshot.UnlockedColors,
		Accessories = snapshot.UnlockedAccessories,
	}
	data.ProcessedReceipts = snapshot.ProcessedReceipts
end

local function handleRequestProductPurchase(player: Player, payload: any)
	local userId = player.UserId
	if not limiter:Check(userId, "RequestProductPurchase", 3, 4) then
		return
	end
	if type(payload) ~= "table" or type(payload.ProductKey) ~= "string" then
		return
	end

	local product = MonetizationConfig.ProductsById[payload.ProductKey]
	if not product then
		return
	end

	if not dataServiceRef then
		return
	end
	local data = dataServiceRef.GetData(player)
	if not data then
		return
	end

	local canPrompt, err = MonetizationLogic.CanPromptProduct(data, product.Id)
	if not canPrompt then
		dataServiceRef.Notify(player, err or "You already own this upgrade!", "info", Icons.Yes)
		return
	end

	-- Owner bypass: game owner (and configured OwnerUserIds) always gets upgrades/bundles free.
	if MonetizationConfig.IsOwner(player) then
		local applied, summary, stallsChanged = MonetizationLogic.ApplyProductReward(data, product)
		if applied then
			if stallsChanged and plotServiceRef then
				plotServiceRef.UpdateUnlockedStalls(player, data.UnlockedStalls)
			end
			dataServiceRef.MarkDirty(player)
			dataServiceRef.SyncClient(player)
			dataServiceRef.Notify(player, "[Owner Perk] " .. summary, "reward", Icons.Gift)
		end
		return
	end

	if product.ProductId <= 0 then
		dataServiceRef.Notify(
			player,
			"Robux purchases aren't enabled yet—the game owner needs to link Developer Product IDs in Creator Hub.",
			"info",
			Icons.Locked
		)
		return
	end

	local ok, promptErr = pcall(function()
		MarketplaceService:PromptProductPurchase(player, product.ProductId)
	end)
	if not ok then
		warn(
			"[MonetizationService] PromptProductPurchase failed for UserId "
				.. tostring(userId)
				.. ": "
				.. tostring(promptErr)
		)
		dataServiceRef.Notify(player, "Couldn't open the Roblox shop prompt right now.", "error")
	end
end

function MonetizationService.HandleReceipt(receiptInfo: any): Enum.ProductPurchaseDecision
	local notProcessed = Enum.ProductPurchaseDecision.NotProcessedYet
	local granted = Enum.ProductPurchaseDecision.PurchaseGranted

	if type(receiptInfo) ~= "table" then
		return notProcessed
	end
	local playerId = receiptInfo.PlayerId
	local productId = receiptInfo.ProductId
	local purchaseId = receiptInfo.PurchaseId
	if
		type(playerId) ~= "number"
		or type(productId) ~= "number"
		or type(purchaseId) ~= "string"
		or purchaseId == ""
	then
		return notProcessed
	end

	local player = Players:GetPlayerByUserId(playerId)
	if not player then
		return notProcessed
	end

	if not dataServiceRef or not dataServiceRef.IsWritable(player) then
		return notProcessed
	end
	local data = dataServiceRef.GetData(player)
	if not data then
		return notProcessed
	end

	local product = MonetizationConfig.GetProductByAssetId(productId)
	if not product then
		warn(
			string.format(
				"[MonetizationService] Unrecognized Developer ProductId %s for PurchaseId %s.",
				tostring(productId),
				purchaseId
			)
		)
		return notProcessed
	end

	if MonetizationLogic.HasProcessedReceipt(data, purchaseId) then
		return granted
	end

	if processingReceipt[playerId] then
		return notProcessed
	end
	processingReceipt[playerId] = true

	local decision: Enum.ProductPurchaseDecision = notProcessed
	local ok, err = pcall(function()
		local snapshot = cloneRewardSnapshot(data)
		local applied, summary, stallsChanged = MonetizationLogic.ApplyProductReward(data, product)
		if not applied then
			restoreRewardSnapshot(data, snapshot)
			decision = notProcessed
			return
		end

		MonetizationLogic.RecordReceipt(data, purchaseId)
		dataServiceRef.MarkDirty(player)

		local saved = dataServiceRef.SavePlayer(player, {
			Force = true,
			ReleaseLock = false,
		})
		local studioOfflineFallback = RunService:IsStudio()
			and not dataServiceRef.IsDataStoreAvailable()

		if not saved and not studioOfflineFallback then
			restoreRewardSnapshot(data, snapshot)
			warn(
				string.format(
					"[MonetizationService] Save failed for PurchaseId %s (UserId %d); rolling back and returning NotProcessedYet.",
					purchaseId,
					playerId
				)
			)
			decision = notProcessed
			return
		end

		if stallsChanged and plotServiceRef then
			plotServiceRef.UpdateUnlockedStalls(player, data.UnlockedStalls)
		end
		dataServiceRef.SyncClient(player)
		dataServiceRef.Notify(player, "Thank you! " .. summary, "reward", Icons.Gift)
		decision = granted
	end)

	processingReceipt[playerId] = nil

	if not ok then
		warn(
			string.format(
				"[MonetizationService] Error processing receipt %s: %s",
				purchaseId,
				tostring(err)
			)
		)
		return notProcessed
	end

	return decision
end

function MonetizationService.Init(remotes: RemoteMap, dataService: any, plotService: any)
	dataServiceRef = dataService
	plotServiceRef = plotService

	if remotes.RequestProductPurchase then
		remotes.RequestProductPurchase.OnServerEvent:Connect(handleRequestProductPurchase)
	end

	MarketplaceService.ProcessReceipt = MonetizationService.HandleReceipt

	if not playerRemovingConnected then
		playerRemovingConnected = true
		Players.PlayerRemoving:Connect(function(player: Player)
			local userId = player.UserId
			limiter:ClearPlayer(userId)
			processingReceipt[userId] = nil
		end)
	end
end

return MonetizationService
