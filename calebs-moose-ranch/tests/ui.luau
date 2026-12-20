--!strict

-- Builds every client panel headlessly and checks that the game can be played without reading:
-- no panel may show words on screen, and every catalog entry needs a picture of its own.
-- Run from calebs-moose-ranch/ (or repo root) via: lune run tests/ui.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local SRC_DIR = if fs.isDir("src") then "src" else "calebs-moose-ranch/src"

local checks, failures = 0, 0
local function expect(label: string, actual: any, expected: any)
	checks += 1
	local pass = actual == expected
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

-- Event stubs: handlers are kept so a test can fire them
local handlers: { [any]: { [string]: { any } } } = {}
local function makeSignal(owner: any, name: string): any
	return {
		Connect = function(_self: any, fn: any)
			handlers[owner] = handlers[owner] or {}
			local list = handlers[owner][name] or {}
			handlers[owner][name] = list
			table.insert(list, fn)
			return { Disconnect = function() end }
		end,
	}
end
local function fire(owner: any, name: string, ...: any)
	local list = if handlers[owner] then handlers[owner][name] else nil
	for _, fn in list or {} do
		fn(...)
	end
end

for _, eventName in
	{
		"MouseButton1Click",
		"MouseButton1Down",
		"MouseButton1Up",
		"MouseEnter",
		"MouseLeave",
		"Activated",
		"InputBegan",
		"InputEnded",
		"FocusLost",
	}
do
	roblox.implementProperty("GuiObject", eventName, function(instance: any)
		return makeSignal(instance, eventName)
	end, function() end)
end
roblox.implementProperty("GuiObject", "AbsoluteSize", function()
	return roblox.Vector2.new(1280, 720)
end, function() end)
roblox.implementMethod("Instance", "GetPropertyChangedSignal", function(instance: any, name: string)
	return makeSignal(instance, "Changed:" .. name)
end)

local function makeNodes(dir: string, parent: any?): any
	local nodes: { [string]: any } = { Parent = parent }
	nodes.WaitForChild = function(self: any, name: string)
		return self[name]
	end
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			nodes[name] = makeNodes(path, nodes)
		else
			nodes[string.gsub(name, "%.luau$", "")] = { Parent = nodes, path = path }
		end
	end
	return nodes
end

local sharedNodes = makeNodes(SRC_DIR .. "/shared")
local uiNodes = makeNodes(SRC_DIR .. "/client").ui

local Instance = (roblox :: any).Instance
local playerGui = Instance.new("Folder")
local character = Instance.new("Model")
local localPlayer = {
	UserId = 7,
	Name = "Player",
	DisplayName = "Player",
	Character = character,
	WaitForChild = function()
		return playerGui
	end,
}
local world = Instance.new("Workspace")
-- Panels pick their compact or wide layout from the camera's viewport
world.CurrentCamera = Instance.new("Camera")
world.CurrentCamera.ViewportSize = roblox.Vector2.new(1280, 720)

local services: { [string]: any }
services = {
	Players = { LocalPlayer = localPlayer },
	ReplicatedStorage = {
		Shared = sharedNodes,
		WaitForChild = function()
			return sharedNodes
		end,
	},
	RunService = {},
	MarketplaceService = {
		GetProductInfo = function()
			error("Offline")
		end,
	},
	SoundService = Instance.new("Folder"),
	Debris = { AddItem = function() end },
	TweenService = {
		Create = function(_self: any, instance: any, _info: any, goals: { [string]: any })
			return {
				Play = function()
					for property, value in goals do
						instance[property] = value
					end
				end,
				Cancel = function() end,
				Completed = makeSignal({}, "Completed"),
			}
		end,
	},
	UserInputService = {
		KeyboardEnabled = true,
		TouchEnabled = true,
		GetFocusedTextBox = function()
			return nil
		end,
	},
}
services.RunService.Heartbeat = makeSignal(services.RunService, "Heartbeat")
services.RunService.RenderStepped = makeSignal(services.RunService, "RenderStepped")
services.UserInputService.InputBegan = makeSignal(services.UserInputService, "InputBegan")
services.UserInputService.InputEnded = makeSignal(services.UserInputService, "InputEnded")

-- Polling loops pause at each wait; runLoops() lets every one of them go round once more
local loops: { thread } = {}
local function runLoops()
	for _, thread in loops do
		if coroutine.status(thread) == "suspended" then
			assert(coroutine.resume(thread))
		end
	end
end

local moduleCache: { [any]: any } = {}
local loadModule
function loadModule(node: any): any
	if moduleCache[node] then
		return moduleCache[node]
	end
	local env: { [string]: any } = table.clone(roblox) :: any
	env.script = node
	env.workspace = world
	env.game = {
		GetService = function(_self: any, name: string)
			return services[name] or error("No stub for service " .. name)
		end,
	}
	env.require = loadModule
	env.TweenInfo = { new = function() end }
	-- Delayed work (fading toasts) never runs
	env.task = {
		wait = coroutine.yield,
		spawn = function(fn: any, ...: any)
			local thread = coroutine.create(fn)
			assert(coroutine.resume(thread, ...))
			table.insert(loops, thread)
			return thread
		end,
		defer = function(fn: any, ...: any)
			fn(...)
		end,
		delay = function() end,
		cancel = function() end,
	}
	local loaded = luau.load(fs.readFile(node.path), {
		debugName = node.path,
		environment = env,
		injectGlobals = true,
	})()
	moduleCache[node] = loaded
	return loaded
end

local Icons = loadModule(sharedNodes.Icons)
local catalog = loadModule(sharedNodes.MooseCatalog)
local monetization = loadModule(sharedNodes.MonetizationConfig)
local schoolLogic = loadModule(sharedNodes.SchoolCircuitLogic)

-- 1. Every catalog entry has its own picture
local function checkPictures(label: string, entries: { any }, key: string, pictures: any)
	local missing, seen, repeated = 0, {}, 0
	for _, entry in entries do
		local picture = pictures[entry[key]]
		if type(picture) ~= "string" or picture == "" then
			missing += 1
		elseif seen[picture] then
			repeated += 1
		else
			seen[picture] = true
		end
	end
	expect(label .. " all have a picture", missing, 0)
	expect(label .. " pictures are all different", repeated, 0)
end
checkPictures("Treats", catalog.Treats, "Id", Icons.Treats)
checkPictures("Accessories", catalog.Accessories, "Id", Icons.Accessories)
checkPictures("Trail School stations", schoolLogic.Markers, "Letter", Icons.Markers)
checkPictures("Shop products", monetization.Products, "Id", Icons.Products)

-- 2. Build every panel
local now = os.time()
local function moose(id: string, name: string, breedId: string, stall: number, stats: any): any
	local breed = catalog.BreedsById[breedId]
	return {
		Id = id,
		Name = name,
		BreedId = breedId,
		CoatId = breed.DefaultCoatId,
		MarkingId = breed.DefaultMarkingId,
		AntlerId = breed.DefaultAntlerId,
		Location = if stall == 1 then "stall" else "paddock",
		StallIndex = stall,
		Tack = {
			SaddleColorId = catalog.TackColors[1].Id,
			BlanketColorId = catalog.TackColors[2].Id,
			BridleColorId = catalog.TackColors[3].Id,
			AccessoryId = "none",
		},
		Stats = stats,
		CreatedAt = now,
	}
end
local function stats(hunger: number, clean: number, thirst: number, happy: number): any
	return {
		Hunger = hunger,
		Cleanliness = clean,
		Thirst = thirst,
		Happiness = happy,
		BondXP = 60,
		BondLevel = 2,
		HoofBuffUntil = 0,
	}
end

local data = {
	SchemaVersion = 1,
	Coins = 345,
	UnlockedStalls = 3,
	HasClaimedStarter = false,
	ActiveMooseId = "m1",
	Moose = {
		moose("m1", "Maple", catalog.Breeds[1].Id, 1, stats(35, 82, 20, 74)),
		moose("m2", "Birch", catalog.Breeds[#catalog.Breeds - 1].Id, 2, stats(90, 95, 92, 96)),
	},
	Treats = { apple = 3, berries = 1, maple_cube = 0 },
	UnlockedTack = { Colors = {}, Accessories = {} },
	LastSavedAt = now,
}
local mountedId: string?, ledId: string?, isOwner = nil, nil, false
local listeners: { [string]: { any } } = { State = {}, Riding = {}, School = {}, Toast = {} }
local function subscribe(list: string)
	return function(fn: any)
		table.insert(listeners[list], fn)
		return function() end
	end
end
local function notify(list: string, ...: any)
	for _, fn in listeners[list] do
		fn(...)
	end
end
local function getMoose(id: string?): any
	for _, entry in data.Moose do
		if entry.Id == id then
			return entry
		end
	end
	return nil
end

local ridingState = {
	IsRiding = true,
	MooseId = "m1",
	Gait = "Trot",
	Stamina = 70,
	MaxStamina = 100,
	IsAirborne = false,
	IsGliding = false,
	CanGlide = false,
	HoofBuffRemaining = 80,
}
local school = {
	Phase = "Idle",
	RoundId = 1,
	DifficultyId = schoolLogic.Difficulties[1].Id,
	Sequence = { "A", "K", "E", "H" },
	TotalSteps = 4,
	CompletedSteps = 2,
	CompletedLetters = { "A", "K" },
	Mistakes = 1,
	MaxMistakes = 3,
	UsedHint = false,
	DemoStepIndex = 2,
	LastCoinsReward = 40,
	LastPerfectBonus = 10,
	LastBondReward = 12,
}

local sent: { any } = {}
local panels: { [string]: any } = {}
local deps = {
	State = {
		GetData = function()
			return data
		end,
		GetActiveMoose = function()
			return getMoose(data.ActiveMooseId)
		end,
		GetMooseById = getMoose,
		GetMountedMooseId = function()
			return mountedId
		end,
		GetLedMooseId = function()
			return ledId
		end,
		IsOwner = function()
			return isOwner
		end,
		IsStallDirty = function(index: number)
			return index == 1
		end,
		SetSelectedMooseId = function() end,
		OnStateChanged = subscribe("State"),
		OnNotification = subscribe("Toast"),
	},
	Riding = {
		GetRidingState = function()
			return ridingState
		end,
		OnRidingChanged = subscribe("Riding"),
		CycleGait = function() end,
		RequestDismount = function() end,
		SetGlideHeld = function() end,
		TriggerJump = function() end,
	},
	SchoolCircuit = {
		GetState = function()
			return school
		end,
		OnStateChanged = subscribe("School"),
		StartCircuit = function() end,
		CancelCircuit = function() end,
		ReplayDemo = function() end,
	},
	Remotes = setmetatable({}, {
		__index = function(_self: any, name: string)
			return {
				FireServer = function(_remote: any, payload: any)
					table.insert(sent, { Name = name, Payload = payload })
				end,
			}
		end,
	}),
	OpenPanel = function() end,
}

for _, name in
	{
		"HudUI",
		"StarterModal",
		"CareBarUI",
		"RidingHudUI",
		"RanchUI",
		"AdoptionUI",
		"GearShopUI",
		"RobuxShopUI",
		"SchoolCircuitUI",
	}
do
	local ok, result = pcall(function()
		local module = loadModule(uiNodes[name])
		module.Init(deps)
		return module
	end)
	if not ok then
		print("  " .. tostring(result))
	end
	expect(name .. " builds", ok, true)
	panels[name] = if ok then result else { Open = function() end, Close = function() end }
end

-- 3. Nothing on screen needs reading
local allowedWords = { Shift = true, Space = true }
for _, entry in data.Moose do
	allowedWords[entry.Name] = true
end
for _, breed in catalog.Breeds do
	for word in string.gmatch(breed.Name, "%a+") do
		allowedWords[word] = true
	end
end
for _, preset in catalog.StarterPresets do
	allowedWords[preset.Name] = true
end

local function isShown(instance: any): boolean
	local current = instance
	while current and current:IsA("GuiObject") do
		if not current.Visible then
			return false
		end
		current = current.Parent
	end
	return not current or not current:IsA("ScreenGui") or current.Enabled
end

local function findWords(): { string }
	local found: { string } = {}
	for _, item in playerGui:GetDescendants() do
		if (item:IsA("TextLabel") or item:IsA("TextButton")) and isShown(item) then
			-- Words beside a toast's picture, and on items sold for real money, are for grown-ups
			if
				item.Name == "Message"
				or item:FindFirstAncestor("TreatBundleCard")
				or item:FindFirstAncestor("UnlockAllGearBanner")
			then
				continue
			end
			for word in string.gmatch(item.Text, "%a%a+") do
				if not allowedWords[word] then
					table.insert(found, item:GetFullName() .. ": " .. item.Text)
					break
				end
			end
		end
	end
	return found
end

local function checkScene(label: string)
	local words = findWords()
	for _, entry in words do
		print("  " .. entry)
	end
	expect(label .. " shows no words", #words, 0)
end

notify("State", data)
checkScene("Starter picker")
data.HasClaimedStarter = true
notify("State", data)
notify("Toast", { Message = "Splash! All topped up.", Kind = "success", Icon = Icons.Water })
checkScene("HUD and message")

-- A moose standing beside the player brings up the care bar
local root = Instance.new("Part")
root.Name = "HumanoidRootPart"
root.Position = roblox.Vector3.zero
root.Parent = character
local herd = Instance.new("Folder")
herd.Name = "Moose"
herd.Parent = world
local nearby = Instance.new("Model")
local nearbyRoot = root:Clone()
nearbyRoot.Parent = nearby
nearby:SetAttribute("MooseId", "m1")
nearby:SetAttribute("MooseName", "Maple")
nearby:SetAttribute("OwnerUserId", localPlayer.UserId)
nearby.Parent = herd

local function findNamed(name: string): any
	return playerGui:FindFirstChild(name, true) or error("Missing " .. name)
end

runLoops()
checkScene("Care bar")

-- Maple is hungry and thirsty, but clean and happy
local HIGHLIGHT = 3
for action, needed in { Feed = true, Water = true, Brush = false, Pet = false } do
	local stroke = findNamed(action .. "CareButton"):FindFirstChildOfClass("UIStroke")
	expect(action .. " button is highlighted", stroke.Thickness == HIGHLIGHT, needed)
end

fire(findNamed("FeedCareButton"), "MouseButton1Click")
checkScene("Treat picker")
fire(findNamed("WaterCareButton"), "MouseButton1Click")
local lastSent = sent[#sent]
expect(
	"Water button waters the moose",
	lastSent and lastSent.Name == "PerformCare" and lastSent.Payload.Action,
	"Water"
)

ledId = "m1"
runLoops()
checkScene("Leading a moose")
ledId = nil

nearby:SetAttribute("OwnerUserId", 99)
runLoops()
checkScene("Someone else's moose")
nearby.Parent = nil
runLoops()

mountedId = "m1"
for _, gait in { "Walk", "Trot", "Gallop" } do
	ridingState.Gait = gait
	notify("State", data)
	notify("Riding", ridingState)
	checkScene("Riding at a " .. string.lower(gait))
end
ridingState.CanGlide = true
notify("Riding", ridingState)
checkScene("Riding a gliding moose")

school.LastEvent = "None"
for _, phase in { "Demo", "Repeating", "Completed", "Failed" } do
	school.Phase = phase
	notify("School", school)
	checkScene("Trail School " .. string.lower(phase))
end
school.Phase = "Idle"
notify("School", school)
panels.SchoolCircuitUI.Open()
checkScene("Trail School menu while riding")
panels.SchoolCircuitUI.Close()
mountedId = nil
notify("State", data)
notify("Riding", ridingState)
panels.SchoolCircuitUI.Open()
checkScene("Trail School menu on foot")
panels.SchoolCircuitUI.Close()

panels.RanchUI.Open()
checkScene("Ranch panel")
panels.RanchUI.Close()

local function clickTabs(guiPanel: string, label: string, tabs: { string })
	for _, icon in tabs do
		local buttons = {}
		for _, item in playerGui:GetDescendants() do
			if item:IsA("TextButton") and item.Text == icon and isShown(item) then
				table.insert(buttons, item)
			end
		end
		for _, button in buttons do
			fire(button, "MouseButton1Click")
		end
		checkScene(label .. " " .. icon)
	end
	panels[guiPanel].Close()
end

panels.AdoptionUI.Open()
clickTabs("AdoptionUI", "Adoption", { Icons.Moose .. Icons.Magic, Icons.Moose })
data.Coins = 0
panels.AdoptionUI.Open()
notify("State", data)
checkScene("Adoption without enough coins")
panels.AdoptionUI.Close()
data.Coins = 345

panels.GearShopUI.Open()
clickTabs("GearShopUI", "Gear shop", { Icons.Gear, Icons.Feed })

-- Real-money purchases stay in words, for a grown-up to read
panels.RobuxShopUI.Open()
expect("The Robux shop describes its items in words", #findWords() > 0, true)
panels.RobuxShopUI.Close()

-- 4. World signs, prompts and messages
local wordy = {}
local function checkSource(file: string, pattern: string)
	local source = fs.readFile(SRC_DIR .. "/server/" .. file)
	for text in string.gmatch(source, pattern) do
		table.insert(wordy, file .. ": " .. text)
	end
end
checkSource("WorldBuilder.luau", 'addPrompt%(%w+, "([^"]*)"')
for _, entry in wordy do
	print("  " .. entry)
end
expect("World prompts use pictures", #wordy, 0)

print(string.format("UI checks complete: %d passed, %d failed", checks - failures, failures))
if failures > 0 then
	process.exit(1)
end
