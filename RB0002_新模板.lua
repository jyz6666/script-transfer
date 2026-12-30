-- RB0002 +1 Aura Per Click 新模板转换版
-- 只保留主要功能 + 设置；信息/玩家/DC/捐赠/配置保存已删
if not game:IsLoaded() then
	game.Loaded:Wait()
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local VirtualUser = game:GetService("VirtualUser")
local LocalPlayer = Players.LocalPlayer

local flags = {
	AutoWins = false, WinStage = "Best", WinDelay = 0.45,
	AutoClick = false, ClickDelay = 0.1,
	AutoTrain = false, TrainDelay = 0.1,
	AutoBuyUpgrades = false, UpgradeDelay = 0.75,
	AutoRebirth = false, RebirthDelay = 1,
	AutoWheelSpin = false, WheelDelay = 1,
	AutoOpenEggs = false, EggSelect = nil, EggDelay = 0.5,
	AntiAfk = true,
	Unloaded = false,
}

-- 游戏远程与配置（与原脚本一致）
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SpinWheel = ReplicatedStorage:WaitForChild("SpinWheel")
local TrainClick = Remotes:WaitForChild("AuraRunnerTrainClick")
local HatchEgg = Remotes:WaitForChild("AuraRunnerHatchEgg")
local RebirthRemote = Remotes:WaitForChild("AuraRunnerRebirth")
local GetReward = SpinWheel:WaitForChild("GetReward")
local GetFreeSpinStatus = SpinWheel:WaitForChild("GetFreeSpinStatus")
local ClaimFreeSpin = SpinWheel:WaitForChild("ClaimFreeSpin")
local StageDefinitions = require(Shared.Config.StageDefinitions)
local EggsConfig = require(Shared.Config.Eggs)
local RebirthsConfig = require(Shared.Config.Rebirths)
local TreadmillsConfig = require(Shared.Config.Treadmills)
local ClickUpgrades = require(Shared.Config.ClickUpgrades)
local ControllerLocator = require(Shared.Core.ControllerLocator)

local function getPlayerData()
	local ok, controller = pcall(function()
		return ControllerLocator:Get("PlayerController")
	end)
	if ok and controller and controller.getPlayerData then
		local ok2, data = pcall(function()
			return controller:getPlayerData()
		end)
		if ok2 and type(data) == "table" then
			return data
		end
	end
	return nil
end

local function getRoot()
	local character = LocalPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

-- 关卡列表（Best + 各关卡名）
local stageNames = { "Best" }
local stageByName = { Best = 0 }
local maxStage = 0
for k in pairs(StageDefinitions) do
	local n = tonumber(k)
	if n and n > maxStage then
		maxStage = n
	end
end
for i = 1, maxStage do
	local def = StageDefinitions[i]
	local name = (def and def.displayName) or ("Stage " .. i)
	stageNames[#stageNames + 1] = name
	stageByName[name] = i
end

local function bestStage()
	local best, bestReward = 1, -1
	for i = 1, maxStage do
		local def = StageDefinitions[i]
		local reward = def and tonumber(def.winReward) or 0
		if reward > bestReward then
			bestReward = reward
			best = i
		end
	end
	return best
end

local function findWinTouch(stage)
	local map = Workspace:FindFirstChild("Map")
	local stageModel = map and map:FindFirstChild(string.format("Stage_%02d", stage))
	local win = stageModel and stageModel:FindFirstChild("Win")
	if not win then
		return nil
	end
	for _, descendant in ipairs(win:GetDescendants()) do
		if descendant:IsA("BasePart") and descendant:FindFirstChildOfClass("TouchTransmitter") then
			return descendant
		end
	end
	return nil
end

local function touchPart(part)
	local root = getRoot()
	if not root or not part or not firetouchinterest then
		return false
	end
	pcall(function()
		firetouchinterest(root, part, 0)
	end)
	task.wait(0.08)
	pcall(function()
		firetouchinterest(root, part, 1)
	end)
	return true
end

local function doAutoWins()
	local stage = stageByName[flags.WinStage] or 0
	if stage <= 0 then
		stage = bestStage()
	end
	local part = findWinTouch(stage)
	if part then
		touchPart(part)
	end
end

local function doAutoClick()
	pcall(function()
		TrainClick:FireServer({})
	end)
end

-- 最佳跑步机（按重生点数解锁、倍率最高）
local treadmills = {}
for k, v in pairs(TreadmillsConfig.Definitions or {}) do
	if type(v) == "table" and v.requiredGamePassFeatureId == nil then
		treadmills[#treadmills + 1] = {
			ModelName = tostring(v.modelName or k),
			Multiplier = tonumber(v.multiplier) or 1,
			RequiredRebirthPoints = tonumber(v.requiredRebirthPoints) or 0,
		}
	end
end
table.sort(treadmills, function(a, b)
	if a.Multiplier == b.Multiplier then
		return a.RequiredRebirthPoints < b.RequiredRebirthPoints
	end
	return a.Multiplier < b.Multiplier
end)

local function bestTreadmill()
	local data = getPlayerData()
	local points = data and tonumber(data.rebirthPoints) or 0
	local best = nil
	for _, v in ipairs(treadmills) do
		if points >= v.RequiredRebirthPoints then
			if not best or v.Multiplier > best.Multiplier then
				best = v
			end
		end
	end
	return best
end

local function findTreadmill(modelName)
	local map = Workspace:FindFirstChild("Map")
	local lobby = map and map:FindFirstChild("Lobby")
	local utility = lobby and lobby:FindFirstChild("Utility")
	local holder = utility and utility:FindFirstChild("Treadmills")
	if not holder then
		return nil
	end
	for _, descendant in ipairs(holder:GetDescendants()) do
		if descendant:IsA("Model") and descendant.Name == modelName then
			return descendant
		end
	end
	return holder:FindFirstChild(modelName)
end

local lastTrainTeleport = 0
local function doAutoTrain()
	if os.clock() - lastTrainTeleport >= 2 then
		local treadmill = bestTreadmill()
		local model = treadmill and findTreadmill(treadmill.ModelName)
		local root = getRoot()
		if model and root then
			local part = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
			if part and (root.Position - part.Position).Magnitude > 6 then
				root.CFrame = part.CFrame + Vector3.new(0, 3, 0)
			end
			lastTrainTeleport = os.clock()
		end
	end
	doAutoClick()
end

local function bestAffordableUpgrade()
	local data = getPlayerData()
	if not data then
		return nil
	end
	local wins = tonumber(data.wins) or 0
	local tier = tonumber(data.clickUpgradeTier) or 0
	local best = nil
	for _, v in pairs(ClickUpgrades.Definitions or {}) do
		if type(v) == "table" then
			local vTier = tonumber(v.tier) or 0
			local cost = tonumber(v.winCost) or 0
			if vTier > tier and cost <= wins then
				if not best or vTier > (tonumber(best.tier) or 0) then
					best = v
				end
			end
		end
	end
	return best
end

local function findUpgradeTouch(padName)
	local map = Workspace:FindFirstChild("Map")
	local lobby = map and map:FindFirstChild("Lobby")
	local utility = lobby and lobby:FindFirstChild("Utility")
	local upgrades = utility and utility:FindFirstChild("Upgrades")
	local pad = upgrades and upgrades:FindFirstChild(tostring(padName))
	if not pad then
		return nil
	end
	local touch = pad:FindFirstChild("touch")
	if touch and touch:IsA("BasePart") and touch:FindFirstChildOfClass("TouchTransmitter") then
		return touch
	end
	for _, descendant in ipairs(pad:GetDescendants()) do
		if descendant:IsA("BasePart") and descendant:FindFirstChildOfClass("TouchTransmitter") then
			return descendant
		end
	end
	return nil
end

local function doAutoBuyUpgrades()
	local upgrade = bestAffordableUpgrade()
	if not upgrade then
		return
	end
	local part = findUpgradeTouch(upgrade.padName)
	local root = getRoot()
	if not part or not root then
		return
	end
	root.CFrame = part.CFrame + Vector3.new(0, 3, 0)
	task.wait(0.35)
	touchPart(part)
	task.wait(0.25)
end

local function doAutoRebirth()
	local data = getPlayerData()
	local wins = data and tonumber(data.wins) or 0
	local needed = tonumber(RebirthsConfig.winsPerPoint) or 1000
	if RebirthsConfig.getWinsUntilReady then
		local ok, left = pcall(RebirthsConfig.getWinsUntilReady, wins)
		if ok and left ~= nil and left > 0 then
			return
		end
	end
	if wins < needed then
		return
	end
	pcall(function()
		RebirthRemote:InvokeServer({})
	end)
end

local function doAutoWheelSpin()
	local data = getPlayerData()
	local spins = data and tonumber(data.spins) or 0
	local ok, status = pcall(function()
		return GetFreeSpinStatus:InvokeServer()
	end)
	if ok and type(status) == "table" and (tonumber(status.remainingSeconds) or 1) <= 0 then
		pcall(function()
			ClaimFreeSpin:InvokeServer()
		end)
		task.wait(0.2)
		local data2 = getPlayerData()
		spins = data2 and tonumber(data2.spins) or spins
	end
	if spins <= 0 then
		return
	end
	pcall(function()
		GetReward:InvokeServer()
	end)
end

-- 蛋列表
local eggs = {}
for k, v in pairs(EggsConfig.Definitions or {}) do
	if type(v) == "table" and (tonumber(v.winCost) or 0) > 0 and v.autoOpenEnabled ~= false then
		eggs[#eggs + 1] = {
			ModelName = tostring(v.modelName or k),
			DisplayName = tostring(v.displayName or v.modelName or k),
			WinCost = tonumber(v.winCost) or 0,
		}
	end
end
table.sort(eggs, function(a, b)
	return a.WinCost < b.WinCost
end)
local eggNames = {}
for _, v in ipairs(eggs) do
	eggNames[#eggNames + 1] = v.DisplayName
end
if #eggNames == 0 then
	eggNames = { "Egg 1" }
end
flags.EggSelect = eggNames[1]

local function doAutoOpenEggs()
	local egg = nil
	for _, v in ipairs(eggs) do
		if v.DisplayName == flags.EggSelect then
			egg = v
			break
		end
	end
	egg = egg or eggs[1]
	if not egg then
		return
	end
	local data = getPlayerData()
	local wins = data and tonumber(data.wins) or 0
	if wins < egg.WinCost then
		return
	end
	pcall(function()
		HatchEgg:InvokeServer({ eggModelName = egg.ModelName })
	end)
end

local function loop(flagName, delayName, defaultDelay, fn)
	task.spawn(function()
		while not flags.Unloaded do
			if flags[flagName] then
				pcall(fn)
				task.wait(flags[delayName] or defaultDelay)
			else
				task.wait(0.3)
			end
		end
	end)
end

loop("AutoWins", "WinDelay", 0.45, doAutoWins)
loop("AutoClick", "ClickDelay", 0.1, doAutoClick)
loop("AutoTrain", "TrainDelay", 0.1, doAutoTrain)
loop("AutoBuyUpgrades", "UpgradeDelay", 0.75, doAutoBuyUpgrades)
loop("AutoRebirth", "RebirthDelay", 1, doAutoRebirth)
loop("AutoWheelSpin", "WheelDelay", 1, doAutoWheelSpin)
loop("AutoOpenEggs", "EggDelay", 0.5, doAutoOpenEggs)

-- 防挂机
local lastInput = tick()
local lastAntiAfk = tick()
game:GetService("UserInputService").InputBegan:Connect(function()
	lastInput = tick()
end)
task.spawn(function()
	while not flags.Unloaded do
		task.wait(2)
		if flags.AntiAfk and tick() - lastInput >= 300 and tick() - lastAntiAfk >= 60 then
			local camera = Workspace.CurrentCamera
			if camera then
				VirtualUser:Button2Down(Vector2.new(0, 0), camera.CFrame)
				task.wait(0.1)
				VirtualUser:Button2Up(Vector2.new(0, 0), camera.CFrame)
				lastAntiAfk = tick()
			end
		end
	end
end)

-- 新模板 UI
local Library
local ok, result = pcall(function()
	local url = "https://raw.githubusercontent.com/sixfourshi/Games/refs/heads/main/fip?cb=" .. tostring(os.time())
	local chunk, compileErr = loadstring(game:HttpGet(url))
	if type(chunk) ~= "function" then
		error("library failed to compile: " .. tostring(compileErr), 0)
	end
	local lib = chunk()
	if type(lib) ~= "table" then
		error("library file did not return a table", 0)
	end
	return lib
end)
if not ok then
	error("failed to load UI library: " .. tostring(result), 0)
end
Library = result

Library:SetDefaultTheme("Rose")

local Window = Library:CreateWindow({
	Name = "剑客",
	LoadingSubtitle = "+1 Aura Per Click",
	ToggleUIKeybind = "RightControl",
	ConfigurationSaving = {
		Enabled = false,
		FolderName = "Jianke",
		FileName = "default",
	},
	ToggleButton = { Platform = "Mobile" },
	Home = {
		Title = "剑客",
		Tier = "+1 Aura Per Click",
		Stats = { "Players", "Session", "FPS", "Ping" },
	},
})

local MainTab = Window:CreateTab({ Name = "主要功能", Icon = "house" })
local SettingsTab = Window:CreateTab({ Name = "设置", Icon = "settings" })

local Farm = MainTab:AddLeftGroupbox({ Name = "刷取", Icon = "trophy" })
Farm:CreateToggle({
	Name = "自动刷胜场",
	CurrentValue = false,
	Flag = "AutoWins",
	Callback = function(value)
		flags.AutoWins = value
	end,
})
Farm:CreateDropdown({
	Name = "胜场关卡",
	Options = stageNames,
	CurrentOption = "Best",
	AllowNone = false,
	Flag = "WinStage",
	Callback = function(option)
		flags.WinStage = type(option) == "table" and option[1] or option
	end,
})
Farm:CreateSlider({
	Name = "刷胜场延迟",
	Range = { 0.15, 5 },
	Increment = 0.01,
	CurrentValue = 0.45,
	Flag = "WinDelay",
	Callback = function(value)
		flags.WinDelay = value
	end,
})
Farm:CreateToggle({
	Name = "自动点击",
	CurrentValue = false,
	Flag = "AutoClick",
	Callback = function(value)
		flags.AutoClick = value
	end,
})
Farm:CreateSlider({
	Name = "点击延迟",
	Range = { 0.05, 1 },
	Increment = 0.01,
	CurrentValue = 0.1,
	Flag = "ClickDelay",
	Callback = function(value)
		flags.ClickDelay = value
	end,
})
Farm:CreateToggle({
	Name = "自动训练",
	CurrentValue = false,
	Flag = "AutoTrain",
	Callback = function(value)
		flags.AutoTrain = value
	end,
})
Farm:CreateSlider({
	Name = "训练延迟",
	Range = { 0.05, 1 },
	Increment = 0.01,
	CurrentValue = 0.1,
	Flag = "TrainDelay",
	Callback = function(value)
		flags.TrainDelay = value
	end,
})

local Shop = MainTab:AddRightGroupbox({ Name = "商店", Icon = "shopping-bag" })
Shop:CreateToggle({
	Name = "自动购买最佳升级",
	CurrentValue = false,
	Flag = "AutoBuyUpgrades",
	Callback = function(value)
		flags.AutoBuyUpgrades = value
	end,
})
Shop:CreateSlider({
	Name = "购买延迟",
	Range = { 0.25, 10 },
	Increment = 0.01,
	CurrentValue = 0.75,
	Flag = "UpgradeDelay",
	Callback = function(value)
		flags.UpgradeDelay = value
	end,
})

local Progress = MainTab:AddRightGroupbox({ Name = "进度", Icon = "rotate-ccw" })
Progress:CreateToggle({
	Name = "自动重生",
	CurrentValue = false,
	Flag = "AutoRebirth",
	Callback = function(value)
		flags.AutoRebirth = value
	end,
})
Progress:CreateSlider({
	Name = "重生延迟",
	Range = { 0.5, 30 },
	Increment = 0.1,
	CurrentValue = 1,
	Flag = "RebirthDelay",
	Callback = function(value)
		flags.RebirthDelay = value
	end,
})
Progress:CreateToggle({
	Name = "自动转盘",
	CurrentValue = false,
	Flag = "AutoWheelSpin",
	Callback = function(value)
		flags.AutoWheelSpin = value
	end,
})
Progress:CreateSlider({
	Name = "转盘延迟",
	Range = { 0.5, 15 },
	Increment = 0.1,
	CurrentValue = 1,
	Flag = "WheelDelay",
	Callback = function(value)
		flags.WheelDelay = value
	end,
})
Progress:CreateToggle({
	Name = "自动开蛋",
	CurrentValue = false,
	Flag = "AutoOpenEggs",
	Callback = function(value)
		flags.AutoOpenEggs = value
	end,
})
Progress:CreateDropdown({
	Name = "选择蛋",
	Options = eggNames,
	CurrentOption = eggNames[1],
	AllowNone = false,
	Flag = "EggSelect",
	Callback = function(option)
		flags.EggSelect = type(option) == "table" and option[1] or option
	end,
})
Progress:CreateSlider({
	Name = "开蛋延迟",
	Range = { 0.2, 10 },
	Increment = 0.01,
	CurrentValue = 0.5,
	Flag = "EggDelay",
	Callback = function(value)
		flags.EggDelay = value
	end,
})

local Menu = SettingsTab:AddLeftGroupbox({ Name = "菜单", Icon = "monitor" })
Menu:CreateKeybind({
	Name = "隐藏界面按键",
	CurrentKeybind = "RightControl",
	Flag = "ToggleUIKey",
	Callback = function() end,
	OnChanged = function(key)
		Window:SetKeybind(key)
	end,
})
Menu:CreateToggle({
	Name = "防挂机",
	CurrentValue = true,
	Flag = "AntiAfk",
	Callback = function(value)
		flags.AntiAfk = value
	end,
})
Menu:CreateButton({
	Name = "卸载脚本",
	Icon = "power",
	Callback = function()
		Library:Confirm({
			Title = "确定卸载？",
			ConfirmText = "卸载",
			Callback = function()
				flags.Unloaded = true
				Window:Destroy()
			end,
		})
	end,
})

SettingsTab:CreateThemeManager({ Name = "主题", Side = "Right" })

Library:Notify({
	Title = "剑客",
	Content = "加载成功",
	Type = "Success",
	Duration = 3,
})
