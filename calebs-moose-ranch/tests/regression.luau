--!strict

-- Headless regression suite covering persistence races, session locking,
-- concurrent economy mutations, riding speed modifiers, plot capacity,
-- yucky stall muck-out, Trail School Memory Circuit, moose leading, and 3D moose anatomy.
-- Run from calebs-moose-ranch/ (or repo root) via: lune run tests/regression.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local function resolveSrcDir(): string
	for _, candidate in { "src", "calebs-moose-ranch/src" } do
		if fs.isDir(candidate) then
			return candidate
		end
	end
	error("Could not locate src directory from cwd: " .. process.cwd)
end

local SRC_DIR = resolveSrcDir()

local checks = 0
local failures = 0

local function expect(label: string, actual: any, expected: any)
	checks += 1
	local pass = if type(actual) == "number" and type(expected) == "number"
		then math.abs(actual - expected) < 1e-4
		else actual == expected
	if not pass then
		failures += 1
	end
	print(
		string.format(
			"[%s] %s (expected %s, observed %s)",
			if pass then "PASS" else "FAIL",
			label,
			tostring(expected),
			tostring(actual)
		)
	)
end

-- 1. Verify all Luau source files under src/ compile cleanly
local compiledCount = 0
local function compileDir(dir: string)
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			compileDir(path)
		elseif string.match(name, "%.luau$") then
			assert(luau.compile(fs.readFile(path)))
			compiledCount += 1
		end
	end
end
compileDir(SRC_DIR)
print(string.format("Compiled %d Luau files", compiledCount))

local function makeFolderNodes(folder: string): { [string]: any }
	local result: { [string]: any } = {
		WaitForChild = function(self: any, name: string)
			return self[name]
		end,
	}
	local fullDir = SRC_DIR .. "/" .. folder
	for _, file in fs.readDir(fullDir) do
		if string.match(file, "%.luau$") then
			local modName = string.sub(file, 1, -6)
			result[modName] = {
				Parent = result,
				path = fullDir .. "/" .. file,
			}
		end
	end
	return result
end

local sharedNodes = makeFolderNodes("shared")
local serverNodes = makeFolderNodes("server")
local clientNodes = makeFolderNodes("client")

local function jsonCopy(value: any): any
	if value == nil then
		return nil
	end
	return serde.decode("json", serde.encode("json", value))
end

local dataStore: { [string]: any } = {}
function dataStore.UpdateAsync(self: any, key: string, fn: (any) -> any): any
	local snapshot = jsonCopy(fn(jsonCopy(self[key])))
	if snapshot then
		self[key] = snapshot
		if self.onWrite then
			self.onWrite()
		end
	end
	return jsonCopy(snapshot)
end

local services: { [string]: any } = {
	ReplicatedStorage = {
		Shared = sharedNodes,
		WaitForChild = sharedNodes.WaitForChild,
	},
	DataStoreService = {
		GetDataStore = function()
			return dataStore
		end,
		GetRequestBudgetForRequestType = function()
			return 200
		end,
	},
	RunService = {
		IsStudio = function()
			return false
		end,
	},
}

local mockGame = {
	JobId = "A",
	GetService = function(_self: any, name: string)
		return services[name]
	end,
	BindToClose = function() end,
}

local moduleCache: { [any]: any } = {}
local function loadModule(node: any): any
	if moduleCache[node] then
		return moduleCache[node]
	end
	local env: { [string]: any } = table.clone(roblox) :: any
	env.script = node
	env.game = mockGame
	env.Random = {
		new = function()
			return {
				NextNumber = function(_self: any, a: number, b: number)
					return (a + b) / 2
				end,
				NextInteger = function(_self: any, a: number, _b: number)
					return a
				end,
			}
		end,
	}
	env.require = loadModule
	env.task = {
		wait = coroutine.yield,
		spawn = function(fn: any, ...: any)
			fn(...)
		end,
	}
	env.RaycastParams = {
		new = function()
			return {}
		end,
	}
	local chunk = luau.load(fs.readFile(node.path), {
		debugName = node.path,
		environment = env,
		injectGlobals = true,
	})
	local loaded = chunk()
	moduleCache[node] = loaded
	return loaded
end

local function makeSignal()
	return {
		Connect = function(self: any, fn: any)
			self.fn = fn
			return {
				Disconnect = function() end,
			}
		end,
	}
end

local sessionLogic = loadModule(sharedNodes.SessionDataLogic)
local economyLogic = loadModule(sharedNodes.EconomyLogic)
local careLogic = loadModule(sharedNodes.CareLogic)
local catalog = loadModule(sharedNodes.MooseCatalog)
local dataService = loadModule(serverNodes.DataService)

-- 2. Session lock envelope & stale-session overwrite regressions
local _, newProfile = sessionLogic.TryAcquireLock(nil, "A", 100)
expect(
	"Second server is blocked before the first save",
	(sessionLogic.TryAcquireLock(jsonCopy(newProfile), "B", 101)),
	"locked"
)
expect(
	"First server can release an unsaved profile",
	(sessionLogic.TransformReleaseOnly(jsonCopy(newProfile), "A")),
	true
)

local _, lockedExisting = sessionLogic.TryAcquireLock({ Coins = 30 }, "A", 100)
expect(
	"Existing profile blocks a second server before expiry",
	(sessionLogic.TryAcquireLock(lockedExisting, "B", 101)),
	"locked"
)

local expiredStatus, stolenEnvelope = sessionLogic.TryAcquireLock(lockedExisting, "B", 401)
expect("Expired session permits a new owner", expiredStatus, "acquired")

local _, updatedByB = sessionLogic.TransformSave(stolenEnvelope, { Coins = 50 }, "B", 402, true)
local staleSaved, staleFinal =
	sessionLogic.TransformSave(updatedByB, { Coins = 31 }, "A", 403, true)
expect(
	"Newer progress survives an old session finishing late",
	if staleSaved then staleFinal.Data.Coins else updatedByB.Data.Coins,
	50
)

-- 3. Dirty revision tracking regressions (coins earned before & during save)
local controlPlayer = { UserId = 100 }
local controlData = dataService.LoadPlayer(controlPlayer)
controlData.Coins = 215
dataService.MarkDirty(controlPlayer)
assert(dataService.SavePlayer(controlPlayer))
dataService.RemovePlayer(controlPlayer)
expect("Coin earned before a save persists after leaving", dataStore.Player_100.Data.Coins, 215)

local midSavePlayer = { UserId = 1 }
local midSaveData = dataService.LoadPlayer(midSavePlayer)
midSaveData.Coins = 200
dataService.MarkDirty(midSavePlayer)
dataStore.onWrite = function()
	dataStore.onWrite = nil
	midSaveData.Coins += 15
	dataService.MarkDirty(midSavePlayer)
end
assert(dataService.SavePlayer(midSavePlayer))
dataService.RemovePlayer(midSavePlayer)
expect(
	"Coin earned during a save persists after leaving",
	dataStore.Player_1.Data.Coins,
	midSaveData.Coins
)

-- 4. Rapid reconnect during previous player's leave save
local reconnectPlayer = { UserId = 2 }
assert(dataService.LoadPlayer(reconnectPlayer))
local rejoinCo = coroutine.create(dataService.LoadPlayer)
dataStore.onWrite = function()
	dataStore.onWrite = nil
	assert(coroutine.resume(rejoinCo, { UserId = 2 }))
end
dataService.RemovePlayer(reconnectPlayer)
if coroutine.status(rejoinCo) == "suspended" then
	assert(coroutine.resume(rejoinCo))
end
expect(
	"Rejoin during previous save retains a session",
	dataService.GetData({ UserId = 2 }) ~= nil,
	true
)

-- 5. Concurrent ClaimStarter & AdoptMoose regressions (async TextService yield)
local nextGuid = 0
services.HttpService = {
	GenerateGUID = function()
		nextGuid += 1
		return tostring(nextGuid)
	end,
}
services.Players = { PlayerRemoving = makeSignal() }
services.RunService.Heartbeat = makeSignal()
services.Workspace = {
	FindFirstChild = function()
		return nil
	end,
}
services.ProximityPromptService = { PromptTriggered = makeSignal() }
services.TextService = {
	FilterStringAsync = function(_self: any, name: string)
		coroutine.yield()
		return {
			GetNonChatStringForBroadcastAsync = function()
				return name
			end,
		}
	end,
}

local mooseService = loadModule(serverNodes.MooseService)
local economyService = loadModule(serverNodes.EconomyService)

local remotes: { [string]: any } = {}
for _, name in loadModule(sharedNodes.Remotes).REMOTE_NAMES do
	remotes[name] = {
		OnServerEvent = makeSignal(),
		FireAllClients = function() end,
		FireClient = function() end,
	}
end

local plotStub = {
	GetPlayerPlot = function()
		return { Model = {} }
	end,
	UpdateStallNameplate = function() end,
	UpdateUnlockedStalls = function() end,
}
local realSpawnSingleMoose = mooseService.SpawnSingleMoose
mooseService.SpawnSingleMoose = function()
	return {}
end

local starterPlayer = { UserId = 3 }
local starterData = dataService.LoadPlayer(starterPlayer)
mooseService.Init(remotes, dataService, plotStub, {})
economyService.Init(remotes, dataService, mooseService, plotStub, {})

local function concurrentSubmissions(remoteName: string, player: any, payload: any)
	local fn = remotes[remoteName].OnServerEvent.fn
	local first = coroutine.create(fn)
	local second = coroutine.create(fn)
	assert(coroutine.resume(first, player, payload))
	assert(coroutine.resume(second, player, payload))
	if coroutine.status(first) == "suspended" then
		assert(coroutine.resume(first))
	end
	if coroutine.status(second) == "suspended" then
		assert(coroutine.resume(second))
	end
end

concurrentSubmissions("ClaimStarter", starterPlayer, { PresetId = "acorn", Name = "Acorn" })
expect("Only one starter is granted", #starterData.Moose, 1)

local adoptPlayer = { UserId = 4 }
local adoptData = dataService.LoadPlayer(adoptPlayer)
local preset = catalog.StarterPresets[1]
local cost = economyLogic.CalculateAdoptionCost(
	preset.BreedId,
	preset.CoatId,
	preset.MarkingId,
	preset.AntlerId
)
adoptData.Coins = cost
adoptData.HasClaimedStarter = true
adoptData.Moose = { starterData.Moose[1] }
concurrentSubmissions("AdoptMoose", adoptPlayer, preset)
expect("Two overlapping adoptions with funds for one moose charge once", adoptData.Coins, 0)
expect("No moose exceeds available stalls", #adoptData.Moose, 2)
expect(
	"All moose survive reloading",
	#economyLogic.SanitizePlayerData(adoptData).Moose,
	#adoptData.Moose
)

-- 6. Plot capacity: 6 players get plots, 7th returns nil & init.server kicks/releases lock
services.Lighting = roblox.Instance.new("Lighting")
local worldWorkspace = roblox.Instance.new("Workspace")
services.Workspace = worldWorkspace
local worldBuilder = loadModule(serverNodes.WorldBuilder)
worldBuilder.BuildWorld()

local plotService = loadModule(serverNodes.PlotService)
plotService.Init()
for i = 1, 7 do
	local p = { UserId = 10 + i, Name = "Ranger" .. i, DisplayName = "Ranger" .. i }
	local handle = plotService.AssignPlot(p, 2)
	if i == 6 then
		expect("Six concurrent players can get a plot", handle ~= nil, true)
	end
	if i == 7 then
		expect("Seventh player does not silently share a plot", handle == nil, true)
	end
end

-- Verify server bootstrap explicitly checks PlotService.AssignPlot and releases lock on overflow
local initSource = fs.readFile(SRC_DIR .. "/server/init.server.luau")
expect(
	"Server init handles exhausted plots explicitly",
	string.find(initSource, "if not plot then", 1, true) ~= nil
		and string.find(initSource, "ReleaseWithoutSaving", 1, true) ~= nil,
	true
)

-- 7. Riding speed modifiers apply exactly once (no double multiplier)
local mooseBuilder = loadModule(serverNodes.MooseBuilder)
local moose = economyLogic.CreateMooseRecord(
	"1",
	"Acorn",
	"woodland_calf",
	"chestnut_bark",
	"frost_dapples",
	"velvet_brown",
	1
)

local function noop() end
local function fakeInstance(className: string, children: { [string]: any }?): any
	local obj: { [string]: any } = children or {}
	function obj.IsA(_self: any, targetClass: string)
		return className == targetClass
	end
	function obj.FindFirstChild(self: any, name: string)
		return self[name]
	end
	function obj.GetAttribute(self: any, name: string)
		return self[name]
	end
	function obj.SetAttribute(self: any, name: string, value: any)
		self[name] = value
	end
	obj.Parent = true
	return obj
end

local velocity = fakeInstance("LinearVelocity", { Enabled = true })
local root = fakeInstance("BasePart", {
	RidingVelocity = velocity,
	Size = roblox.Vector3.new(2, 4, 4),
	CFrame = roblox.CFrame.new(),
	Position = roblox.Vector3.zero,
	AssemblyLinearVelocity = roblox.Vector3.zero,
})
local mooseModel = fakeInstance("Model", {
	HumanoidRootPart = root,
	PrimaryPart = root,
})
services.Workspace = fakeInstance("Workspace", {
	Moose = fakeInstance("Folder", { Moose_1 = mooseModel }),
	Raycast = function()
		return {}
	end,
})
services.ContextActionService = { BindActionAtPriority = noop }
services.RunService.RenderStepped = makeSignal()
local humanoid = {
	MoveDirection = roblox.Vector3.new(1, 0, 0),
	GetStateEnabled = function()
		return false
	end,
	SetStateEnabled = noop,
}
services.Players.LocalPlayer = {
	Character = {
		FindFirstChildOfClass = function()
			return humanoid
		end,
	},
	CharacterAdded = makeSignal(),
}
remotes.SetMooseAnimState.FireServer = noop

local ridingController = loadModule(clientNodes.RidingController)
mooseBuilder.SyncAttributes(mooseModel, moose)
ridingController.Init(remotes, {
	OnStateChanged = noop,
	GetMooseById = function()
		return moose
	end,
	GetMountedMooseId = function()
		return moose.Id
	end,
})
ridingController.SetGait("Gallop")

for index, value in { 0, 100, 100 } do
	moose.Stats.Thirst = value
	moose.Stats.Happiness = value
	moose.Stats.Cleanliness = value
	moose.Stats.Hunger = value
	moose.Stats.HoofBuffUntil = if index == 3 then os.time() + 120 else 0
	mooseBuilder.SyncAttributes(mooseModel, moose)
	services.RunService.RenderStepped.fn(1 / 60)
	local baseSpeed = catalog.BreedsById[moose.BreedId].Stats.TopSpeed
	expect(
		"Gallop speed with care stats at "
			.. tostring(value)
			.. (if index == 3 then " and a hoof buff" else ""),
		velocity.PlaneVelocity.Magnitude,
		careLogic.GetEffectiveTopSpeed(baseSpeed, moose.Stats)
	)
end

-- 8. Monetization: owner bypass, Developer Product prompting, receipt idempotency,
-- save-failure rollback, and Caleb's King Moose owner exclusivity.
local promptCalls: { { UserId: number, ProductId: number } } = {}
local mockMarketplace: { [string]: any } = {
	PromptProductPurchase = function(_self: any, player: any, productId: number)
		table.insert(promptCalls, { UserId = player.UserId, ProductId = productId })
	end,
	ProcessReceipt = nil,
}
services.MarketplaceService = mockMarketplace

local playersById: { [number]: any } = {}
services.Players.GetPlayerByUserId = function(_self: any, userId: number)
	return playersById[userId]
end
mockGame.CreatorType = roblox.Enum.CreatorType.User
mockGame.CreatorId = 999

local monetizationConfig = loadModule(sharedNodes.MonetizationConfig)
local monetizationService = loadModule(serverNodes.MonetizationService)
monetizationService.Init(remotes, dataService, plotStub)

-- Configure live ProductIds for testing
monetizationConfig.ProductsById.unlock_next_stall.ProductId = 100001
monetizationConfig.ProductsById.coins_small.ProductId = 100002

local ownerPlayer = { UserId = 999 }
local regularPlayer = { UserId = 5 }
playersById[999] = ownerPlayer
playersById[5] = regularPlayer

local ownerData = dataService.LoadPlayer(ownerPlayer)
local regularData = dataService.LoadPlayer(regularPlayer)

-- 8a. Owner bypass unlocks stalls free with 0 Robux prompts
local requestPurchaseFn = remotes.RequestProductPurchase.OnServerEvent.fn
requestPurchaseFn(ownerPlayer, { ProductKey = "unlock_next_stall" })
expect("Owner bypass unlocks next stall immediately", ownerData.UnlockedStalls, 3)
expect("Owner bypass does not prompt Robux purchase", #promptCalls, 0)

-- 8b. Non-owner gets PromptProductPurchase and no free unlock
requestPurchaseFn(regularPlayer, { ProductKey = "unlock_next_stall" })
expect("Non-owner does not get free stall unlock", regularData.UnlockedStalls, 2)
expect("Non-owner triggers MarketplaceService prompt", #promptCalls, 1)
expect(
	"Non-owner prompted with configured ProductId",
	if promptCalls[1] then promptCalls[1].ProductId else 0,
	100001
)

-- 8c. ProcessReceipt idempotency (same PurchaseId grants once)
local coinsBefore = regularData.Coins
local receipt = {
	PlayerId = 5,
	ProductId = 100002,
	PurchaseId = "rcpt_unique_1",
}
local d1 = monetizationService.HandleReceipt(receipt)
local d2 = monetizationService.HandleReceipt(receipt)
expect(
	"First receipt returns PurchaseGranted",
	d1,
	roblox.Enum.ProductPurchaseDecision.PurchaseGranted
)
expect(
	"Duplicate receipt returns PurchaseGranted",
	d2,
	roblox.Enum.ProductPurchaseDecision.PurchaseGranted
)
expect("Duplicate receipt grants pinecones exactly once", regularData.Coins, coinsBefore + 500)

-- 8d. ProcessReceipt save-failure rollback (returns NotProcessedYet and reverts coins/receipts)
local origUpdateAsync = dataStore.UpdateAsync
dataStore.UpdateAsync = function()
	error("Simulated DataStore outage")
end
local coinsBeforeFail = regularData.Coins
local stallsBeforeFail = regularData.UnlockedStalls
local failReceipt = {
	PlayerId = 5,
	ProductId = 100001,
	PurchaseId = "rcpt_fail_1",
}
local failCo = coroutine.create(monetizationService.HandleReceipt)
local okFail, dFail = coroutine.resume(failCo, failReceipt)
assert(okFail, tostring(dFail))
while coroutine.status(failCo) == "suspended" do
	okFail, dFail = coroutine.resume(failCo)
	assert(okFail, tostring(dFail))
end
dataStore.UpdateAsync = origUpdateAsync
expect(
	"Receipt save failure returns NotProcessedYet",
	dFail,
	roblox.Enum.ProductPurchaseDecision.NotProcessedYet
)
expect("Receipt save failure rolls back stalls", regularData.UnlockedStalls, stallsBeforeFail)
expect("Receipt save failure rolls back pinecones", regularData.Coins, coinsBeforeFail)
expect(
	"Receipt save failure does not record PurchaseId",
	table.find(regularData.ProcessedReceipts or {}, "rcpt_fail_1") == nil,
	true
)

-- 8e. Caleb's King Moose exclusivity (non-owner rejected, owner adopts free with 0 coins)
local adoptFn = remotes.AdoptMoose.OnServerEvent.fn
local kingPayload = {
	BreedId = "calebs_king_moose",
	CoatId = "cedar_bay",
	MarkingId = "aurora_shimmer",
	AntlerId = "rose_gold",
	Name = "King Caleb",
}
local regMooseBefore = #regularData.Moose
local regCo = coroutine.create(adoptFn)
assert(coroutine.resume(regCo, regularPlayer, kingPayload))
if coroutine.status(regCo) == "suspended" then
	assert(coroutine.resume(regCo))
end
expect("Non-owner cannot adopt Caleb's King Moose", #regularData.Moose, regMooseBefore)

ownerData.Coins = 0
local ownerCo = coroutine.create(adoptFn)
assert(coroutine.resume(ownerCo, ownerPlayer, kingPayload))
if coroutine.status(ownerCo) == "suspended" then
	assert(coroutine.resume(ownerCo))
end
expect("Owner adopts Caleb's King Moose with 0 pinecones", #ownerData.Moose, 1)
expect(
	"Owner's adopted Caleb's King Moose has cedar_bay coat and rose_gold antlers",
	if ownerData.Moose[1]
		then (
			ownerData.Moose[1].BreedId == "calebs_king_moose"
			and ownerData.Moose[1].CoatId == "cedar_bay"
			and ownerData.Moose[1].AntlerId == "rose_gold"
		)
		else false,
	true
)
expect("Owner adoption of Caleb's King Moose costs 0 Pinecones", ownerData.Coins, 0)

-- 9. Yucky Stall Muck-Out Chore: WorldBuilder props, PlotService visibility toggle,
-- and CareService non-owner rejection / owner cleanup + idempotent reward.
local builtPlotsFolder = worldWorkspace:FindFirstChild("RanchPlots")
local plot1 = if builtPlotsFolder then builtPlotsFolder:FindFirstChild("Plot_1") else nil
local plot1Stall1 = if plot1 and plot1:FindFirstChild("Stalls")
	then plot1.Stalls:FindFirstChild("Stall_1")
	else nil
local muckPile1 = if plot1Stall1 then plot1Stall1:FindFirstChild("MuckPile") else nil
local muckCore1 = if muckPile1 then muckPile1:FindFirstChild("MuckCore") else nil
local muckPrompt1 = if muckCore1 then muckCore1:FindFirstChild("MuckPrompt") else nil

expect(
	"WorldBuilder adds MuckWheelbarrow to plots",
	plot1 ~= nil and plot1:FindFirstChild("MuckWheelbarrow") ~= nil,
	true
)
expect(
	"WorldBuilder creates MuckPile with stink, flies, sign, and hold prompt",
	muckCore1 ~= nil
		and muckCore1:FindFirstChild("StinkEmitter") ~= nil
		and muckCore1:FindFirstChild("FliesEmitter") ~= nil
		and muckCore1:FindFirstChild("StinkSign") ~= nil
		and muckPrompt1 ~= nil
		and muckPrompt1.HoldDuration > 0
		and muckPrompt1:GetAttribute("Action") == "MuckStall",
	true
)

local muckOwner = { UserId = 42, Name = "Caleb", DisplayName = "Caleb" }
local muckVisitor = { UserId = 43, Name = "Visitor", DisplayName = "Visitor" }
plot1:SetAttribute("OwnerUserId", 42)
plotService.SetStallMucky(plot1, 1, true)
expect(
	"PlotService.SetStallMucky(true) enables pile, stink, flies, and prompt",
	muckCore1.Transparency == 0
		and muckCore1.StinkEmitter.Enabled == true
		and muckCore1.FliesEmitter.Enabled == true
		and muckCore1.StinkSign.Enabled == true
		and muckPrompt1.Enabled == true,
	true
)
plotService.SetStallMucky(plot1, 1, false)
expect(
	"PlotService.SetStallMucky(false) hides pile, stink, flies, and prompt",
	muckCore1.Transparency == 1
		and muckCore1.StinkEmitter.Enabled == false
		and muckCore1.FliesEmitter.Enabled == false
		and muckCore1.StinkSign.Enabled == false
		and muckPrompt1.Enabled == false,
	true
)

local capturedPromptSignal = makeSignal()
services.ProximityPromptService = { PromptTriggered = capturedPromptSignal }
local carePlotStub = {
	GetPlayerPlot = function(_player: any)
		return { PlotIndex = 1, Model = plot1 }
	end,
	SetStallMucky = plotService.SetStallMucky,
	GetStallMuckPosition = plotService.GetStallMuckPosition,
}
local careMooseStub = {
	GetMooseModel = function()
		return nil
	end,
	GetMooseData = function()
		return nil
	end,
	GetPlayerMoose = function()
		return {}
	end,
	SetTempAnimState = function() end,
}
local muckOwnerData = dataService.LoadPlayer(muckOwner)
local muckVisitorData = dataService.LoadPlayer(muckVisitor)
local muckMoose = economyLogic.CreateMooseRecord(
	"muck_m1",
	"Acorn",
	"woodland_calf",
	"chestnut_bark",
	"solid",
	"velvet_brown",
	1
)
muckMoose.Stats.Cleanliness = 50
muckMoose.Stats.Happiness = 60
muckMoose.Stats.BondXP = 0
muckMoose.Stats.BondLevel = 1
table.insert(muckOwnerData.Moose, muckMoose)

local careService = loadModule(serverNodes.CareService)
-- Run Init in a coroutine so the background decay loop's first task.wait(30) yields cleanly
local initCareCo = coroutine.create(careService.Init)
assert(coroutine.resume(initCareCo, remotes, dataService, careMooseStub, carePlotStub))

-- Mark stall 1 dirty and test non-owner rejection, owner scoop, and duplicate idempotency
careService.SetStallDirty(muckOwner, 1, true)
expect("CareService.SetStallDirty(true) reveals stall muck pile", muckPrompt1.Enabled, true)

local visitorCoinsBefore = muckVisitorData.Coins
capturedPromptSignal.fn(muckPrompt1, muckVisitor)
expect("Non-owner triggering MuckPrompt cannot clean stall", muckPrompt1.Enabled, true)
expect(
	"Non-owner triggering MuckPrompt gains 0 pinecones",
	muckVisitorData.Coins,
	visitorCoinsBefore
)

local ownerCoinsBeforeMuck = muckOwnerData.Coins
capturedPromptSignal.fn(muckPrompt1, muckOwner)
expect("Owner triggering MuckPrompt cleans stall", muckPrompt1.Enabled, false)
expect(
	"Owner triggering MuckPrompt awards +25 Pinecones",
	muckOwnerData.Coins,
	ownerCoinsBeforeMuck + 25
)
expect("Mucking stall boosts moose Cleanliness", muckMoose.Stats.Cleanliness, 68)
expect("Mucking stall boosts moose BondXP", muckMoose.Stats.BondXP, 8)

-- Duplicate trigger on clean stall must not double-award coins
capturedPromptSignal.fn(muckPrompt1, muckOwner)
expect(
	"Duplicate MuckPrompt trigger does not double-award pinecones",
	muckOwnerData.Coins,
	ownerCoinsBeforeMuck + 25
)

-- 10. Trail School Memory Circuit: trail markers, sign board, anti-cheat distance check,
-- sequence completion reward, and dismount cancellation.
services.Workspace = worldWorkspace
local markersFolder = worldWorkspace:FindFirstChild("SchoolMarkers")
local allMarkersPresent = markersFolder ~= nil
local expectedLetters = { "A", "K", "E", "H", "C", "M", "B", "F" }
for _, letter in expectedLetters do
	local m = if markersFolder then markersFolder:FindFirstChild("Marker_" .. letter) else nil
	if
		not m
		or not m:FindFirstChild("RingPad")
		or not m:FindFirstChild("BeaconColumn")
		or not m:FindFirstChild("LetterPost")
		or not m.BeaconColumn:FindFirstChild("StepBillboard")
	then
		allMarkersPresent = false
	end
end
expect("WorldBuilder creates all 8 Trail SchoolMarkers", allMarkersPresent, true)

local arenaModel = if worldWorkspace:FindFirstChild("CalebWorld")
	then worldWorkspace.CalebWorld:FindFirstChild("WoodlandArena")
	else nil
local schoolBoard = if arenaModel then arenaModel:FindFirstChild("TrailSchoolBoard") else nil
local schoolBoardPanel = if schoolBoard then schoolBoard:FindFirstChild("BoardPanel") else nil
local schoolPrompt = if schoolBoardPanel
	then schoolBoardPanel:FindFirstChildWhichIsA("ProximityPrompt")
	else nil
expect(
	"WorldBuilder adds TrailSchoolBoard opening SchoolCircuit panel",
	schoolPrompt ~= nil
		and schoolPrompt:GetAttribute("OpenPanel") == "SchoolCircuit"
		and schoolPrompt:GetAttribute("Panel") == "SchoolCircuit",
	true
)

local schoolService = loadModule(serverNodes.SchoolCircuitService)
local schoolPlayer = { UserId = 77 }
local schoolData = dataService.LoadPlayer(schoolPlayer)
local schoolMooseRec = economyLogic.CreateMooseRecord(
	"school_m1",
	"Timber",
	"timber_runner",
	"cedar_bay",
	"face_blaze",
	"dark_timber",
	1
)
table.insert(schoolData.Moose, schoolMooseRec)

local mountedForTest: string? = nil
local dismountCb: ((player: any) -> ())? = nil
local schoolMooseModel = fakeInstance("Model", {
	PrimaryPart = fakeInstance("BasePart", {
		CFrame = roblox.CFrame.new(0, 0, -115),
	}),
})
local schoolRidingStub = {
	GetMountedMooseId = function()
		return mountedForTest
	end,
	TeleportMountedMooseTo = function()
		return true
	end,
	OnDismount = function(cb: any)
		dismountCb = cb
	end,
}
local schoolMooseStub = {
	GetMooseModel = function(id: string)
		if id == "school_m1" then
			return schoolMooseModel
		end
		return nil
	end,
	GetMooseData = function(_p: any, id: string)
		if id == "school_m1" then
			return schoolMooseRec
		end
		return nil
	end,
}
schoolService.Init(remotes, dataService, schoolMooseStub, schoolRidingStub)
local schoolActionFn = remotes.SchoolCircuitAction.OnServerEvent.fn

-- Unmounted cannot start
schoolActionFn(schoolPlayer, { Action = "Start", DifficultyId = "calf_trail" })
expect(
	"Unmounted player cannot start Trail School circuit",
	schoolService.GetSession(schoolPlayer) == nil,
	true
)

-- Mounted starts in Teaching; marker touches ignored during Teaching
mountedForTest = "school_m1"
schoolActionFn(schoolPlayer, { Action = "Start", DifficultyId = "calf_trail" })
local activeSession = schoolService.GetSession(schoolPlayer)
expect(
	"Mounted player starts circuit in Teaching phase",
	activeSession ~= nil and activeSession.Phase == "Teaching",
	true
)

local seq = table.clone(activeSession.Sequence)
schoolActionFn(schoolPlayer, {
	Action = "TouchMarker",
	RoundId = activeSession.RoundId,
	Letter = seq[1],
})
expect("Marker touch during Teaching is ignored", activeSession.CurrentIndex, 1)

-- Transition to Repeating
schoolActionFn(schoolPlayer, { Action = "BeginRepeat", RoundId = activeSession.RoundId })
expect("BeginRepeat transitions to Repeating phase", activeSession.Phase, "Repeating")

-- Anti-cheat distance rejection when moose is far from marker
local firstPad = markersFolder["Marker_" .. seq[1]].RingPad
schoolMooseModel.PrimaryPart.CFrame = firstPad.CFrame + roblox.Vector3.new(35, 0, 0)
schoolActionFn(schoolPlayer, {
	Action = "TouchMarker",
	RoundId = activeSession.RoundId,
	Letter = seq[1],
})
expect("Distant marker touch is rejected by anti-cheat", activeSession.CurrentIndex, 1)

-- Ride onto each marker pad in sequence -> Perfect Memory bonus!
local coinsBeforeCircuit = schoolData.Coins
local bondBeforeCircuit = schoolMooseRec.Stats.BondXP
for _, letter in seq do
	local pad = markersFolder["Marker_" .. letter].RingPad
	schoolMooseModel.PrimaryPart.CFrame = pad.CFrame
	schoolActionFn(schoolPlayer, {
		Action = "TouchMarker",
		RoundId = activeSession.RoundId,
		Letter = letter,
	})
end
expect(
	"Completing circuit clears active session",
	schoolService.GetSession(schoolPlayer) == nil,
	true
)
expect(
	"Completing Calf Club Trail cleanly awards 50 + 25 = 75 Pinecones",
	schoolData.Coins,
	coinsBeforeCircuit + 75
)
expect(
	"Completing circuit increments SchoolCircuitsCompleted",
	schoolData.SchoolCircuitsCompleted,
	1
)
expect("Completing circuit awards +18 Bond XP", schoolMooseRec.Stats.BondXP, bondBeforeCircuit + 18)

-- Start another circuit and verify dismount cancels it
schoolActionFn(schoolPlayer, { Action = "Start", DifficultyId = "calf_trail" })
expect("Second circuit starts cleanly", schoolService.GetSession(schoolPlayer) ~= nil, true)
if dismountCb then
	dismountCb(schoolPlayer)
end
expect(
	"Dismount cancels active Trail School circuit",
	schoolService.GetSession(schoolPlayer) == nil,
	true
)

-- 11. Moose Leading (lead rope Beam, ownership, range, Heartbeat follow, release) & Return to Stall
services.Workspace = worldWorkspace
services.ReplicatedStorage.FindFirstChild = function()
	return nil
end
services.Players.GetPlayers = function()
	return {}
end
roblox.implementMethod("Model", "PivotTo", function(self: any, cf: any)
	if self.PrimaryPart then
		self.PrimaryPart.CFrame = cf
	end
end)
moduleCache[serverNodes.MooseBuilder] = nil
moduleCache[serverNodes.MooseService] = nil
mooseService = loadModule(serverNodes.MooseService)
local _unusedRealSpawn = realSpawnSingleMoose

local leadPlayerData = dataService.LoadPlayer({ UserId = 88 })
local strangerData = dataService.LoadPlayer({ UserId = 89 })
local _ = strangerData
local leadMooseRec = economyLogic.CreateMooseRecord(
	"lead_m1",
	"Spruce",
	"woodland_calf",
	"chestnut_bark",
	"solid",
	"velvet_brown",
	1
)
leadMooseRec.Location = "paddock"
table.insert(leadPlayerData.Moose, leadMooseRec)
leadPlayerData.ActiveMooseId = "lead_m1"

local leadHumanoid = roblox.Instance.new("Humanoid")
leadHumanoid.Health = 100
local leadCharRoot = roblox.Instance.new("Part")
leadCharRoot.Name = "HumanoidRootPart"
leadCharRoot.CFrame = roblox.CFrame.new(0, 3, 5)
local leadRightHand = roblox.Instance.new("Part")
leadRightHand.Name = "RightHand"
leadRightHand.CFrame = roblox.CFrame.new(1, 3, 5)
local leadCharacter = roblox.Instance.new("Model")
leadCharacter.Name = "LeadCharacter"
leadHumanoid.Parent = leadCharacter
leadCharRoot.Parent = leadCharacter
leadRightHand.Parent = leadCharacter

local leadPlayer = {
	UserId = 88,
	Character = leadCharacter,
	CharacterRemoving = makeSignal(),
}
local strangerCharRoot = roblox.Instance.new("Part")
strangerCharRoot.Name = "HumanoidRootPart"
strangerCharRoot.CFrame = roblox.CFrame.new(0, 3, 5)
local strangerCharacter = roblox.Instance.new("Model")
local strangerHum = roblox.Instance.new("Humanoid")
strangerHum.Health = 100
strangerHum.Parent = strangerCharacter
strangerCharRoot.Parent = strangerCharacter
local strangerPlayer = {
	UserId = 89,
	Character = strangerCharacter,
	CharacterRemoving = makeSignal(),
}

local stallSpawnCF = roblox.CFrame.new(25, 0, -10)
local leadPlotStub = {
	GetPlayerPlot = function()
		return { Model = {} }
	end,
	GetStallSpawnCFrame = function()
		return stallSpawnCF
	end,
	GetPaddockWaypoints = function()
		return { roblox.Vector3.new(0, 0, 0) }
	end,
	UpdateStallNameplate = function() end,
	UpdateUnlockedStalls = function() end,
}

local testMountedMooseId: string? = nil
local dismountCount = 0
local spawnedLeadModelRef: any = nil
local leadRidingStub = {
	GetMountedMooseId = function()
		return testMountedMooseId
	end,
	ForceDismount = function()
		dismountCount += 1
		testMountedMooseId = nil
		if spawnedLeadModelRef then
			spawnedLeadModelRef:SetAttribute("RiderUserId", 0)
		end
	end,
}

mooseService.Init(remotes, dataService, leadPlotStub, leadRidingStub)
local spawnedLeadModel = mooseService.SpawnSingleMoose(leadPlayer, leadMooseRec)
spawnedLeadModelRef = spawnedLeadModel
assert(
	spawnedLeadModel ~= nil and spawnedLeadModel.PrimaryPart ~= nil,
	"Expected spawnedLeadModel with PrimaryPart"
)

local muzzlePart = spawnedLeadModel:FindFirstChild("Muzzle", true)
expect(
	"Procedural moose includes halter LeadAttachment on Muzzle",
	muzzlePart ~= nil and muzzlePart:FindFirstChild("LeadAttachment") ~= nil,
	true
)
expect(
	"Spawned moose initializes LeaderUserId to 0",
	spawnedLeadModel:GetAttribute("LeaderUserId"),
	0
)

local toggleLeadFn = remotes.ToggleLeadMoose.OnServerEvent.fn
local returnToStallFn = remotes.ReturnMooseToStall.OnServerEvent.fn

-- Non-owner cannot lead
toggleLeadFn(strangerPlayer, { MooseId = "lead_m1" })
expect(
	"Non-owner cannot lead another player's moose",
	mooseService.GetLedMooseId(strangerPlayer),
	nil
)
expect(
	"Non-owner lead attempt leaves LeaderUserId at 0",
	spawnedLeadModel:GetAttribute("LeaderUserId"),
	0
)

-- Owner too far away cannot start leading
leadCharRoot.CFrame = roblox.CFrame.new(50, 3, 50)
toggleLeadFn(leadPlayer, { MooseId = "lead_m1" })
expect("Owner beyond lead range cannot attach rope", mooseService.GetLedMooseId(leadPlayer), nil)

-- Owner within range attaches lead rope
leadCharRoot.CFrame = roblox.CFrame.new(0, 3, 5)
toggleLeadFn(leadPlayer, { MooseId = "lead_m1" })
expect("Owner within range starts leading moose", mooseService.GetLedMooseId(leadPlayer), "lead_m1")
expect(
	"Leading sets LeaderUserId attribute on moose",
	spawnedLeadModel:GetAttribute("LeaderUserId"),
	88
)
expect(
	"Leading creates visible LeadRopeBeam on moose",
	spawnedLeadModel:FindFirstChild("LeadRopeBeam") ~= nil,
	true
)
expect(
	"Leading creates LeadHandAttachment on player RightHand",
	leadRightHand:FindFirstChild("LeadHandAttachment") ~= nil,
	true
)

-- Stepping Heartbeat pulls led moose smoothly toward walking player
local initialMoosePos = spawnedLeadModel.PrimaryPart.CFrame.Position
leadCharRoot.CFrame = roblox.CFrame.new(initialMoosePos.X, 3, initialMoosePos.Z + 18)
local startDist = (leadCharRoot.CFrame.Position - initialMoosePos).Magnitude
services.RunService.Heartbeat.fn(0.2)
expect(
	"Led moose enters Walk or Trot AnimState when following",
	spawnedLeadModel:GetAttribute("AnimState") == "Trot"
		or spawnedLeadModel:GetAttribute("AnimState") == "Walk",
	true
)
for _ = 1, 5 do
	services.RunService.Heartbeat.fn(0.2)
end
local afterMoosePos = spawnedLeadModel.PrimaryPart.CFrame.Position
local afterDist = (leadCharRoot.CFrame.Position - afterMoosePos).Magnitude
expect("Heartbeat moves led moose closer to walking player", afterDist < startDist - 4, true)
expect(
	"Led moose returns to Idle once caught up",
	spawnedLeadModel:GetAttribute("AnimState"),
	"Idle"
)

-- Toggling off releases lead rope and cleans up Beam & attachment
toggleLeadFn(leadPlayer, { MooseId = "lead_m1" })
expect("ToggleLeadMoose off clears LedMooseId", mooseService.GetLedMooseId(leadPlayer), nil)
expect("Release resets LeaderUserId to 0", spawnedLeadModel:GetAttribute("LeaderUserId"), 0)
expect(
	"Release destroys LeadRopeBeam",
	spawnedLeadModel:FindFirstChild("LeadRopeBeam") == nil,
	true
)
expect(
	"Release destroys LeadHandAttachment",
	leadRightHand:FindFirstChild("LeadHandAttachment") == nil,
	true
)

-- ReturnMooseToStall while leading releases rope and sends moose to stall
leadCharRoot.CFrame = roblox.CFrame.new(afterMoosePos.X, 3, afterMoosePos.Z + 4)
toggleLeadFn(leadPlayer, { MooseId = "lead_m1" })
expect(
	"Second lead attaches before ReturnMooseToStall",
	mooseService.GetLedMooseId(leadPlayer),
	"lead_m1"
)
returnToStallFn(leadPlayer, { MooseId = "lead_m1" })
expect("ReturnMooseToStall releases lead rope", mooseService.GetLedMooseId(leadPlayer), nil)
expect("ReturnMooseToStall sets moose.Location to stall", leadMooseRec.Location, "stall")
expect(
	"ReturnMooseToStall moves moose to stall XZ",
	math.abs(spawnedLeadModel.PrimaryPart.CFrame.Position.X - stallSpawnCF.Position.X) < 0.5
		and math.abs(spawnedLeadModel.PrimaryPart.CFrame.Position.Z - stallSpawnCF.Position.Z)
			< 0.5,
	true
)

-- ReturnMooseToStall while mounted cleanly dismounts and returns moose to stall
leadMooseRec.Location = "paddock"
spawnedLeadModel:PivotTo(roblox.CFrame.new(-30, 2, -30))
testMountedMooseId = "lead_m1"
spawnedLeadModel:SetAttribute("RiderUserId", 88)
returnToStallFn(leadPlayer, { MooseId = "lead_m1" })
expect("ReturnMooseToStall while mounted triggers ForceDismount", dismountCount, 1)
expect("ReturnMooseToStall while mounted sets Location to stall", leadMooseRec.Location, "stall")
expect(
	"ReturnMooseToStall while mounted moves moose to stall XZ",
	math.abs(spawnedLeadModel.PrimaryPart.CFrame.Position.X - stallSpawnCF.Position.X) < 0.5
		and math.abs(spawnedLeadModel.PrimaryPart.CFrame.Position.Z - stallSpawnCF.Position.Z)
			< 0.5,
	true
)

-- 12. 3D Moose Geometry & Rig Integrity (zero spheres, all joints, hump, dewlap, antlers, crown, wings)
local mbForGeo = loadModule(serverNodes.MooseBuilder)
local geoTestSpecs = {
	{
		Id = "geo_calf",
		Breed = "woodland_calf",
		Coat = "chestnut_bark",
		Marking = "frost_dapples",
		Antler = "velvet_brown",
	},
	{
		Id = "geo_timber",
		Breed = "timber_runner",
		Coat = "cedar_bay",
		Marking = "face_blaze",
		Antler = "dark_timber",
	},
	{
		Id = "geo_alaskan",
		Breed = "alaskan_giant",
		Coat = "tundra_dun",
		Marking = "pale_stockings",
		Antler = "mossy_bark",
	},
	{
		Id = "geo_crystal",
		Breed = "crystal_moose",
		Coat = "snow_white",
		Marking = "birch_spots",
		Antler = "aurora_prism",
	},
	{
		Id = "geo_sky",
		Breed = "sky_moose",
		Coat = "glacier_blue",
		Marking = "woodland_patches",
		Antler = "bone_ivory",
	},
	{
		Id = "geo_king",
		Breed = "calebs_king_moose",
		Coat = "cedar_bay",
		Marking = "aurora_shimmer",
		Antler = "rose_gold",
	},
}
local requiredBaseJoints = {
	"RootJoint",
	"NeckJoint",
	"HeadJoint",
	"LeftEarJoint",
	"RightEarJoint",
	"TailJoint",
	"FL_Hip",
	"FL_Knee",
	"FR_Hip",
	"FR_Knee",
	"BL_Hip",
	"BL_Knee",
	"BR_Hip",
	"BR_Knee",
}
local requiredCoreParts = {
	"Torso",
	"ShoulderHump",
	"Chest",
	"Rump",
	"Neck",
	"MooseBell",
	"Head",
	"Muzzle",
	"Antlers",
	"RiderSeat",
	"Tack",
	"Accessories",
	"MudSpots",
	"NameTag",
}

local totalSphereMeshes = 0
local totalSpecialMeshes = 0
local missingJointCount = 0
local missingCoreCount = 0
local skyHasWingJoints = false
local kingHasRoyalCrown = false
local applyOk = true

for _, spec in geoTestSpecs do
	local rec = economyLogic.CreateMooseRecord(
		spec.Id,
		"TestMoose",
		spec.Breed,
		spec.Coat,
		spec.Marking,
		spec.Antler,
		1
	)
	local model = mbForGeo.BuildMoose(rec, 88, roblox.CFrame.new(0, 0, 0))
	for _, desc in model:GetDescendants() do
		if desc:IsA("SpecialMesh") then
			totalSpecialMeshes += 1
			if desc.MeshType == roblox.Enum.MeshType.Sphere then
				totalSphereMeshes += 1
			end
		end
	end
	for _, jointName in requiredBaseJoints do
		local j = model:FindFirstChild(jointName, true)
		if not j or not j:IsA("Motor6D") then
			missingJointCount += 1
		end
	end
	if spec.Breed == "sky_moose" then
		local lw = model:FindFirstChild("LeftWingJoint", true)
		local rw = model:FindFirstChild("RightWingJoint", true)
		skyHasWingJoints = lw ~= nil and lw:IsA("Motor6D") and rw ~= nil and rw:IsA("Motor6D")
	end
	if spec.Breed == "calebs_king_moose" then
		kingHasRoyalCrown = model:FindFirstChild("CalebCrownBand", true) ~= nil
			and model:FindFirstChild("CalebCrownGem", true) ~= nil
	end
	for _, partName in requiredCoreParts do
		if not model:FindFirstChild(partName, true) then
			missingCoreCount += 1
		end
	end
	local muzzleCheck = model:FindFirstChild("Muzzle", true)
	if not muzzleCheck or not muzzleCheck:FindFirstChild("LeadAttachment") then
		missingCoreCount += 1
	end
	local okTack = pcall(mbForGeo.ApplyTack, model, rec.Tack)
	local okCare = pcall(mbForGeo.ApplyCareVisuals, model, rec.Stats)
	if not okTack or not okCare then
		applyOk = false
	end
end

expect("Procedural moose contain zero sphere SpecialMeshes", totalSphereMeshes, 0)
expect("Procedural moose contain zero SpecialMeshes overall", totalSpecialMeshes, 0)
expect("All 14 base Motor6D joints exist on all 6 test breeds", missingJointCount, 0)
expect("Sky Winged Moose includes LeftWingJoint and RightWingJoint", skyHasWingJoints, true)
expect("Caleb's King Moose includes CalebCrownBand and CalebCrownGem", kingHasRoyalCrown, true)
expect("All core moose anatomy, antlers, tack, and halter parts exist", missingCoreCount, 0)
expect("ApplyTack and ApplyCareVisuals succeed on procedural moose", applyOk, true)

-- 13. Sculpted moose meshes: geometry, bake pipeline, rig, and simple-shape fallback
local function testSculptedMeshes()
	local library = loadModule(sharedNodes.MooseMeshLibrary)
	local invalid, triangles = 0, {}
	for _, meshName in library.MeshNames do
		local data = library.BuildMeshData(meshName)
		triangles[meshName] = #data.Triangles
		local ok, message = library.ValidateMeshData(data)
		if not ok then
			invalid += 1
			print(meshName, message)
		end
	end
	expect("Sculpted meshes are closed, outward-facing and inside the unit box", invalid, 0)

	local stats = { created = 0, destroyed = 0, live = 0, maxLive = 0, baked = 0, badShades = 0 }
	local contentApi = {
		fromObject = function(object: any)
			return { Kind = "object", Ref = object }
		end,
	}
	local function newEditableMesh(): any
		stats.created += 1
		stats.live += 1
		stats.maxLive = math.max(stats.maxLive, stats.live)
		local ids = 0
		local function nextId(): number
			ids += 1
			return ids
		end
		return {
			AddVertex = nextId,
			AddNormal = nextId,
			AddTriangle = nextId,
			AddColor = function(_self: any, color: any): number
				if math.max(color.R, color.G, color.B) > 1 then
					stats.badShades += 1
				end
				return nextId()
			end,
			SetFaceNormals = function() end,
			SetFaceColors = function() end,
			Destroy = function()
				stats.destroyed += 1
				stats.live -= 1
			end,
		}
	end
	-- Mirrors the engine: content creation returns a status followed by the content, and mesh
	-- parts can only be made from baked content
	local function newAssetService(status: any): any
		return {
			CreateEditableMesh = newEditableMesh,
			CreateDataModelContentAsync = function(_self: any, source: any): (any, any)
				return status, { Kind = "baked", Source = source }
			end,
			CreateMeshPartAsync = function(_self: any, content: any): any
				assert(
					type(content) == "table" and content.Kind == "baked",
					"CreateMeshPartAsync expects Content"
				)
				stats.baked += 1
				local part = roblox.Instance.new("MeshPart")
				part:SetAttribute("MeshName", library.MeshNames[stats.baked])
				return part
			end,
		}
	end

	library.ResetForTests()
	library.SetRuntimeOverridesForTests(
		newAssetService(roblox.Enum.CreateContentResult.Success),
		contentApi
	)
	expect("Sculpted meshes bake", library.Preload(), true)
	expect("Every sculpted mesh becomes one template", stats.baked, #library.MeshNames)
	expect("Every EditableMesh is destroyed after baking", stats.destroyed, stats.created)
	expect("Only one EditableMesh is alive at a time", stats.maxLive, 1)
	expect("Vertex shades are valid colours", stats.badShades, 0)

	local missing, detached, specialMeshes, hoofErrors, applyErrors = 0, 0, 0, 0, 0
	local heaviest = 0
	for _, spec in geoTestSpecs do
		local record = economyLogic.CreateMooseRecord(
			spec.Id .. "_mesh",
			"Sculpted",
			spec.Breed,
			spec.Coat,
			spec.Marking,
			spec.Antler,
			1
		)
		local model = mbForGeo.BuildMoose(record, 88, roblox.CFrame.new(0, 0, 0))
		for _, jointName in requiredBaseJoints do
			local joint = model:FindFirstChild(jointName, true)
			if not joint or not joint:IsA("Motor6D") then
				missing += 1
			end
		end
		for _, partName in
			{
				"ShoulderHump",
				"Neck",
				"MooseBell",
				"Head",
				"Muzzle",
				"Antlers",
				"TailRoot",
				"Saddle",
				"Blanket",
				"RiderSeat",
				"Tack",
				"Accessories",
				"MudSpots",
				"NameTag",
			}
		do
			if not model:FindFirstChild(partName, true) then
				missing += 1
			end
		end
		if not model.Torso:IsA("MeshPart") or not model.Muzzle:FindFirstChild("LeadAttachment") then
			missing += 1
		end

		local attached: { [any]: boolean } = {}
		local total = 0
		for _, item in model:GetDescendants() do
			if item:IsA("SpecialMesh") then
				specialMeshes += 1
			elseif item:IsA("Weld") or item:IsA("Motor6D") then
				attached[item.Part1] = true
				-- Parts must be placed where their joint holds them
				local from = item.Part0.CFrame * item.C0
				local to = item.Part1.CFrame * item.C1
				if (from.Position - to.Position).Magnitude > 0.01 then
					detached += 1
				end
			elseif item:IsA("MeshPart") then
				total += triangles[item:GetAttribute("MeshName")]
			end
		end
		for _, item in model:GetDescendants() do
			if item:IsA("BasePart") and item ~= model.PrimaryPart and not attached[item] then
				detached += 1
			end
		end
		heaviest = math.max(heaviest, total)

		for _, prefix in { "FL", "FR", "BL", "BR" } do
			local hoof = model:FindFirstChild(prefix .. "_Hoof", true)
			if not hoof or math.abs(hoof.CFrame.Y - hoof.Size.Y * 0.5) > 0.01 then
				hoofErrors += 1
			end
		end
		if
			not pcall(mbForGeo.ApplyTack, model, record.Tack)
			or not pcall(mbForGeo.ApplyCareVisuals, model, record.Stats)
		then
			applyErrors += 1
		end
	end
	expect("Sculpted moose keep every joint and named part", missing, 0)
	expect("Every sculpted part is attached exactly at its joint", detached, 0)
	expect("Sculpted moose contain zero SpecialMeshes", specialMeshes, 0)
	expect("All four sculpted hooves rest on the ground", hoofErrors, 0)
	expect("Tack and care visuals apply to sculpted moose", applyErrors, 0)
	print(string.format("Heaviest sculpted model: %d triangles", heaviest))
	expect("Sculpted moose stay within 30k triangles", heaviest <= 30000, true)

	for label, assetService in
		{
			["Mesh APIs are disabled"] = {
				CreateEditableMesh = function()
					error("Mesh APIs are disabled")
				end,
			},
			["baking is refused"] = newAssetService("Refused"),
		} :: { [string]: any }
	do
		library.ResetForTests()
		library.SetRuntimeOverridesForTests(assetService, contentApi)
		expect("Sculpting turns off when " .. label, library.Preload(), false)
		local spec = geoTestSpecs[1]
		local record = economyLogic.CreateMooseRecord(
			"fallback",
			"Fallback",
			spec.Breed,
			spec.Coat,
			spec.Marking,
			spec.Antler,
			1
		)
		local model = mbForGeo.BuildMoose(record, 88, roblox.CFrame.new(0, 0, 0))
		expect(
			"Simple shapes are used when " .. label,
			model.Torso:IsA("Part") and model:FindFirstChild("FL_Hoof", true) ~= nil,
			true
		)
	end
	expect("Failed bakes release their EditableMesh", stats.live, 0)
	library.ResetForTests()
end
testSculptedMeshes()

-- 14. Overlapping ground surfaces at nearly the same height flicker (z-fighting)
local function testGroundLayers()
	local Vector2 = roblox.Vector2
	local MIN_GAP = 0.035
	type Surface =
		{ Top: number, Name: string, Points: { Vector2 }, Centre: Vector2, Radius: number }

	local function surfaceOf(part: any): Surface?
		if not part:IsA("Part") or part.Transparency >= 0.95 then
			return nil
		end
		local cf, size = part.CFrame, part.Size
		local axes = {
			{ cf.RightVector, size.X },
			{ cf.UpVector, size.Y },
			{ cf.LookVector, size.Z },
		}
		local up = 0
		for i, axis in axes do
			if math.abs(axis[1].Y) > 0.9999 then
				up = i
			end
		end
		local isCylinder = part.Shape == roblox.Enum.PartType.Cylinder
		if up == 0 or part.Shape == roblox.Enum.PartType.Ball or (isCylinder and up ~= 1) then
			return nil
		end
		local a, b = axes[up % 3 + 1], axes[(up + 1) % 3 + 1]
		local points = {}
		local corners = if isCylinder then 24 else 4
		for i = 1, corners do
			local angle = (i - 0.5) / corners * math.pi * 2
			local scale = if isCylinder then 0.5 else math.sqrt(0.5)
			local p = cf.Position
				+ a[1] * (math.cos(angle) * a[2] * scale)
				+ b[1] * (math.sin(angle) * b[2] * scale)
			points[i] = Vector2.new(p.X, p.Z)
		end
		return {
			Top = cf.Position.Y + axes[up][2] * 0.5,
			Name = part.Name,
			Points = points,
			Centre = Vector2.new(cf.Position.X, cf.Position.Z),
			Radius = math.sqrt(a[2] ^ 2 + b[2] ^ 2) * 0.5,
		}
	end

	-- Separating axis test; touching edges do not count as overlap
	local function overlaps(first: Surface, second: Surface): boolean
		if (first.Centre - second.Centre).Magnitude >= first.Radius + second.Radius then
			return false
		end
		for _, shape in { first, second } do
			for i, p in shape.Points do
				local edge = shape.Points[i % #shape.Points + 1] - p
				local normal = Vector2.new(-edge.Y, edge.X).Unit
				local lowA, highA, lowB, highB = math.huge, -math.huge, math.huge, -math.huge
				for _, q in first.Points do
					lowA, highA = math.min(lowA, q:Dot(normal)), math.max(highA, q:Dot(normal))
				end
				for _, q in second.Points do
					lowB, highB = math.min(lowB, q:Dot(normal)), math.max(highB, q:Dot(normal))
				end
				if highA - lowB < 0.1 or highB - lowA < 0.1 then
					return false
				end
			end
		end
		return true
	end

	local surfaces: { Surface } = {}
	for _, folder in worldWorkspace:GetChildren() do
		if folder.Name == "Moose" then
			continue -- Animals move; only the fixed scenery is checked
		end
		for _, part in folder:GetDescendants() do
			local surface = surfaceOf(part)
			if surface and surface.Top < 0.6 then
				table.insert(surfaces, surface)
			end
		end
	end
	table.sort(surfaces, function(a, b)
		return a.Top < b.Top
	end)
	local paths, conflicts = 0, {}
	for i, lower in surfaces do
		if lower.Name == "PathSpoke" then
			paths += 1
		end
		for j = i + 1, #surfaces do
			local upper = surfaces[j]
			if upper.Top - lower.Top >= MIN_GAP then
				break
			end
			if overlaps(lower, upper) then
				table.insert(conflicts, lower.Name .. " / " .. upper.Name)
			end
		end
	end
	expect("Ground layer check sees the plaza paths", paths >= 9, true)
	if #conflicts > 0 then
		print("Flickering surfaces: " .. table.concat(conflicts, ", ", 1, math.min(#conflicts, 12)))
	end
	expect("No overlapping ground surfaces share a height", #conflicts, 0)
end
testGroundLayers()

print(
	string.format("Regression checks complete: %d passed, %d failed", checks - failures, failures)
)
if failures > 0 then
	process.exit(1)
end
