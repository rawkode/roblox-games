--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local StateController = require(script.StateController)
local HorseAnimator = require(script.HorseAnimator)
local RidingController = require(script.RidingController)
local CareFXController = require(script.CareFXController)
local SchoolCircuitController = require(script.SchoolCircuitController)

type PanelHandle = {
	Open: ((context: any?) -> ())?,
	Close: (() -> ())?,
	IsOpen: (() -> boolean)?,
}

local remotes = Remotes.WaitClient()

StateController.Init(remotes)
HorseAnimator.Init()
RidingController.Init(remotes, StateController)
CareFXController.Init(remotes)
SchoolCircuitController.Init(remotes, StateController)

local panels: { [string]: PanelHandle } = {}
local activePanelName: string? = nil

local function closeAllPanels()
	for _, handle in panels do
		if handle.Close then
			handle.Close()
		end
	end
	activePanelName = nil
end

local function openPanel(panelName: string?, context: any?)
	if panelName == nil or panelName == "" then
		closeAllPanels()
		return
	end

	local target = panels[panelName]
	if not target then
		warn("[Client] Unknown UI panel:", panelName)
		return
	end

	local alreadyOpen = false
	if target.IsOpen then
		alreadyOpen = target.IsOpen()
	elseif activePanelName == panelName then
		alreadyOpen = true
	end

	if alreadyOpen and context == nil then
		closeAllPanels()
		return
	end

	for name, handle in panels do
		if name ~= panelName and handle.Close then
			handle.Close()
		end
	end

	activePanelName = panelName
	if target.Open then
		target.Open(context)
	end
end

local deps = {
	State = StateController,
	Riding = RidingController,
	SchoolCircuit = SchoolCircuitController,
	Remotes = remotes,
	OpenPanel = openPanel,
}

local uiFolder = script:WaitForChild("ui")

local function initUIModule(moduleName: string, registerAsPanel: string?)
	local moduleScript = uiFolder:FindFirstChild(moduleName)
	if not moduleScript or not moduleScript:IsA("ModuleScript") then
		warn("[Client] Missing UI module:", moduleName)
		return
	end

	local ok, result = xpcall(function()
		local mod = require(moduleScript) :: any
		if typeof(mod) == "table" and typeof(mod.Init) == "function" then
			mod.Init(deps)
		end
		return mod
	end, debug.traceback)

	if not ok then
		warn("[Client] Failed to initialize UI module " .. moduleName .. ":\n" .. tostring(result))
		return
	end

	if registerAsPanel and typeof(result) == "table" then
		panels[registerAsPanel] = result :: PanelHandle
	end
end

initUIModule("HudUI")
initUIModule("StarterModal")
initUIModule("CareBarUI")
initUIModule("RidingHudUI")
initUIModule("StableUI", "Stable")
initUIModule("AdoptionUI", "Adoption")
initUIModule("TackShopUI", "TackShop")
initUIModule("RobuxShopUI", "RobuxShop")
initUIModule("SchoolCircuitUI", "SchoolCircuit")

StateController.OnOpenUI(function(panelName: string)
	local target = panels[panelName]
	if not target then
		return
	end
	if target.IsOpen and target.IsOpen() then
		return
	end
	openPanel(panelName)
end)

StateController.NotifyReady()
