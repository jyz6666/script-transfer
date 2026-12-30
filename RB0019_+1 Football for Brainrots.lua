-- RB0019 +1 Football for Brainrots 新模板转换版
-- 窗口剑客，只留主要功能+设置；信息/玩家/DC/捐赠/社区/配置保存/Home已删

-- ===== 新模板适配层（sixfourshi Library）=====
-- 原脚本 Obsidian API 映射到新模板；只留主要功能+设置
-- 信息/玩家/DC/捐赠/社区/配置保存/Home 已删；回调逻辑保留原核心
if not game:IsLoaded() then game.Loaded:Wait() end
local __RealLib
do
	local ok, result = pcall(function()
		local url = "https://raw.githubusercontent.com/sixfourshi/Games/refs/heads/main/fip?cb=" .. tostring(os.time())
		local chunk, compileErr = loadstring(game:HttpGet(url))
		if type(chunk) ~= "function" then error("library failed to compile: " .. tostring(compileErr), 0) end
		local lib = chunk()
		if type(lib) ~= "table" then error("library file did not return a table", 0) end
		return lib
	end)
	if not ok then error("failed to load UI library: " .. tostring(result), 0) end
	__RealLib = result
end
pcall(function() __RealLib:SetDefaultTheme("Rose") end)

local __BY_Library, __BY_ThemeManager, __BY_SaveManager
do
	local Toggles, Options = {}, {}
	local unloadCallbacks = {}
	local realWindow, mainTab, settingsTab = nil, nil, nil
	local groupCache = {}
	local FILTER_GROUP = { ["账号"]=true, ["游戏信息"]=true, ["信息"]=true, ["玩家"]=true, ["社交"]=true, ["移动"]=true, ["飞行"]=true, ["服务器"]=true }
	local function isFilteredButton(text)
		text = tostring(text or "")
		for _, kw in ipairs({ "复制加入", "Job ID", "Discord", "discord", "捐赠", "社区", "群组", "Rejoin", "rejoin", "服务器列表", "复制链接" }) do
			if string.find(text, kw, 1, true) then return true end
		end
		return false
	end
	local function fire(elem)
		if elem._opts and type(elem._opts.Callback) == "function" then pcall(elem._opts.Callback, elem.Value) end
		for _, fn in ipairs(elem._handlers or {}) do pcall(fn, elem.Value) end
	end
	local newElement, newGroupbox, newTab
	newElement = function(kind, idx, opts, group)
		opts = type(opts) == "table" and opts or {}
		local registry = (kind == "Toggle") and Toggles or Options
		local old = idx and registry[idx] or nil
		local elem = { Type = kind, Value = opts.Default, _opts = opts, _handlers = (old and old._handlers) or {}, _group = group, Text = opts.Text }
		if kind == "Toggle" and elem.Value == nil then elem.Value = false end
		if kind == "Dropdown" and opts.Multi then
			local set = {}
			if type(opts.Default) == "table" then
				for k, v in pairs(opts.Default) do if type(k) == "number" then set[v] = true elseif v then set[k] = true end end
			elseif opts.Default ~= nil then set[opts.Default] = true end
			elem.Value = set
		end
		function elem:OnChanged(fn) if type(fn) == "function" then table.insert(self._handlers, fn) end return self end
		function elem:SetValue(v)
			if self.Type == "Dropdown" and self._opts.Multi and type(v) == "table" then
				local set = {}
				for k, val in pairs(v) do if type(k) == "number" then set[val] = true elseif val then set[k] = true end end
				v = set
			end
			self.Value = v
			if self._real then
				pcall(function() if self._real.SetValue then self._real:SetValue(v) elseif self._real.Set then self._real:Set(v) end end)
			end
			fire(self)
			return self
		end
		function elem:SetValues(values)
			self._opts.Values = values
			if self._real then pcall(function() if self._real.SetValues then self._real:SetValues(values) elseif self._real.Refresh then self._real:Refresh(values) end end) end
			return self
		end
		function elem:SetText(text) self.Text = text return self end
		function elem:GetValue() return self.Value end
		function elem:Update() return self end
		function elem:SetValueRGB() return self end
		function elem:AddKeyPicker(kidx, kopts)
			if self._group then return self._group:AddKeyPicker(kidx, kopts) end
			return newElement("KeyPicker", kidx, kopts, nil)
		end
		function elem:AddColorPicker(cidx, copts) return newElement("ColorPicker", cidx, copts, self._group) end
		if idx then registry[idx] = elem end
		return elem
	end
	-- 已删玩家/信息分区的悬空引用兜底（默认关，不出 UI）
	for _, id in ipairs({ "Fly", "InfJump", "NoClip", "WalkSpeedEnabled", "InstantProximityPrompt" }) do newElement("Toggle", id, { Default = false }, nil)._stub = true end
	newElement("Toggle", "AntiGameplayPause", { Default = true }, nil)._stub = true
	newElement("Slider", "WalkSpeed", { Default = 32 }, nil)._stub = true
	newElement("Slider", "FlySpeed", { Default = 60 }, nil)._stub = true

	local function createReal(group, kind, idx, opts, elem)
		if not group or not group._real or group._filtered then return end
		local name = tostring(opts.Text or opts.Title or idx or kind)
		local ok, real = pcall(function()
			if kind == "Toggle" then
				return group._real:CreateToggle({ Name = name, CurrentValue = elem.Value == true, Flag = tostring(idx), Callback = function(v) elem.Value = v fire(elem) end })
			elseif kind == "Slider" then
				local rounding = tonumber(opts.Rounding) or 0
				local inc = rounding > 0 and (10 ^ (-rounding)) or 1
				return group._real:CreateSlider({ Name = name, Range = { tonumber(opts.Min) or 0, tonumber(opts.Max) or 100 }, Increment = inc, CurrentValue = tonumber(opts.Default) or tonumber(opts.Min) or 0, Flag = tostring(idx), Callback = function(v) elem.Value = v fire(elem) end })
			elseif kind == "Dropdown" then
				local values = {}
				if type(opts.Values) == "table" then for _, v in ipairs(opts.Values) do values[#values + 1] = v end end
				if #values == 0 then values = { tostring(opts.Default or "无") } end
				local current = opts.Default
				if opts.Multi then
					current = {}
					if type(opts.Default) == "table" then for k, v in pairs(opts.Default) do if type(k) == "number" then current[#current + 1] = v elseif v then current[#current + 1] = k end end end
				elseif current == nil then current = values[1] end
				return group._real:CreateDropdown({ Name = name, Options = values, CurrentOption = current, MultipleOptions = opts.Multi == true, AllowNone = opts.AllowNone == true, Flag = tostring(idx), Callback = function(v)
					if opts.Multi then
						local set = {}
						if type(v) == "table" then for k, val in pairs(v) do if type(k) == "number" then set[val] = true elseif val then set[k] = true end end
						elseif v ~= nil then set[v] = true end
						elem.Value = set
					else
						elem.Value = type(v) == "table" and v[1] or v
					end
					fire(elem)
				end })
			elseif kind == "KeyPicker" then
				return group._real:CreateKeybind({ Name = name, CurrentKeybind = tostring(opts.Default or "RightShift"), Flag = tostring(idx), Callback = function() fire(elem) end, OnChanged = function(key)
					elem.Value = key
					if idx == "MenuKeybind" and realWindow then pcall(function() realWindow:SetKeybind(key) end) end
					fire(elem)
				end })
			elseif kind == "Input" then
				if group._real.CreateInput then
					return group._real:CreateInput({ Name = name, CurrentValue = tostring(opts.Default or ""), Placeholder = tostring(opts.Placeholder or ""), Flag = tostring(idx), Callback = function(v) elem.Value = v fire(elem) end })
				end
				return nil
			end
			return nil
		end)
		if ok then elem._real = real end
	end

	newGroupbox = function(tab, side, name, icon)
		name = tostring(name or "功能")
		local filtered = FILTER_GROUP[name] == true
		local displayName = name
		if tab and tab._prefix and tab._prefix ~= "" then displayName = tab._prefix .. " · " .. name end
		local cacheKey = tostring(tab and tab._kind) .. "|" .. side .. "|" .. displayName
		if not filtered and groupCache[cacheKey] then return groupCache[cacheKey] end
		local group = { _filtered = filtered, _tab = tab }
		if not filtered and tab and tab._real then
			local ok, real = pcall(function()
				if side == "Right" then return tab._real:AddRightGroupbox({ Name = displayName, Icon = icon or "layers" }) end
				return tab._real:AddLeftGroupbox({ Name = displayName, Icon = icon or "layers" })
			end)
			if ok then group._real = real end
		end
		local function add(kind, idx, opts)
			if type(idx) == "table" then opts = idx idx = opts and (opts.Flag or opts.Text) end
			opts = type(opts) == "table" and opts or {}
			local registry = (kind == "Toggle") and Toggles or Options
			local existing = idx and registry[idx] or nil
			if existing and not existing._stub and existing.Type == kind then return existing end
			local elem = newElement(kind, idx, opts, group)
			if group._filtered then elem._stub = true end
			createReal(group, kind, idx, opts, elem)
			return elem
		end
		function group:AddToggle(idx, opts) return add("Toggle", idx, opts) end
		function group:AddSlider(idx, opts) return add("Slider", idx, opts) end
		function group:AddDropdown(idx, opts) return add("Dropdown", idx, opts) end
		function group:AddInput(idx, opts) return add("Input", idx, opts) end
		function group:AddKeyPicker(idx, opts) return add("KeyPicker", idx, opts) end
		function group:AddColorPicker(idx, opts) return add("ColorPicker", idx, opts) end
		function group:AddLabel(text, _)
			local elem = newElement("Label", nil, { Text = type(text) == "table" and text.Text or text }, group)
			return elem
		end
		function group:AddButton(a, b)
			local text, func
			if type(a) == "table" then text = a.Text or a.Name func = a.Func or a.Callback
			else text = a func = b end
			local elem = newElement("Button", nil, { Text = text }, group)
			if not group._filtered and not isFilteredButton(text) and group._real then
				pcall(function() group._real:CreateButton({ Name = tostring(text or "按钮"), Callback = function() if type(func) == "function" then pcall(func) end end }) end)
			end
			return elem
		end
		function group:AddDivider() return group end
		function group:AddPlayerInfo() return group end
		if not filtered then groupCache[cacheKey] = group end
		return group
	end

	newTab = function(kind, prefix)
		local tab = { _kind = kind, _prefix = prefix or "" }
		tab._real = (kind == "Settings") and settingsTab or mainTab
		function tab:AddLeftGroupbox(name, icon) return newGroupbox(self, "Left", name, icon) end
		function tab:AddRightGroupbox(name, icon) return newGroupbox(self, "Right", name, icon) end
		function tab:AddSubTab(name, icon)
			local subPrefix = tostring(name or "")
			if self._prefix ~= "" then subPrefix = self._prefix .. " · " .. subPrefix end
			return newTab(self._kind, subPrefix)
		end
		function tab:AddTabbox() return self end
		function tab:SetSubTabAlignment() return self end
		function tab:AddDivider() return self end
		function tab:AddLabel(text) return newElement("Label", nil, { Text = text }, nil) end
		function tab:AddButton(a, b)
			local g = newGroupbox(self, "Left", "功能", "layers")
			return g:AddButton(a, b)
		end
		function tab:AddToggle(idx, opts) return newGroupbox(self, "Left", "功能", "layers"):AddToggle(idx, opts) end
		return tab
	end

	local Library = { Toggles = Toggles, Options = Options, Unloaded = false, ToggleKeybind = nil, ScreenGui = { Destroy = function() end }, MainFrame = {} }
	function Library:CreateWindow(opts)
		if realWindow then return self._window end
		realWindow = __RealLib:CreateWindow({
			Name = "剑客",
			LoadingSubtitle = "+1 Football for Brainrots",
			ToggleUIKeybind = "RightControl",
			ConfigurationSaving = { Enabled = false, FolderName = "Jianke", FileName = "default" },
			ToggleButton = { Platform = "Mobile" },
		})
		mainTab = realWindow:CreateTab({ Name = "主要功能", Icon = "house" })
		settingsTab = realWindow:CreateTab({ Name = "设置", Icon = "settings" })
		local window = {}
		function window:AddTab(name, icon)
			if tostring(name) == "设置" then return newTab("Settings", "") end
			if tostring(name) == "主页" or tostring(name) == "主要功能" then return newTab("Main", "") end
			return newTab("Main", tostring(name or ""))
		end
		function window:CreateWindow(o) return Library:CreateWindow(o) end
		function window:Destroy() Library:Unload() end
		self._window = window
		return window
	end
	function Library:Notify(a, b)
		local content = type(a) == "table" and (a.Content or a.Title or "") or tostring(a or "")
		pcall(function() __RealLib:Notify({ Title = "剑客", Content = tostring(content), Type = "Info", Duration = 3 }) end)
	end
	function Library:OnUnload(fn) if type(fn) == "function" then table.insert(unloadCallbacks, fn) end end
	function Library:Unload()
		if self.Unloaded then return end
		self.Unloaded = true
		for _, fn in ipairs(unloadCallbacks) do pcall(fn) end
		if realWindow then pcall(function() realWindow:Destroy() end) end
	end
	function Library:Toggle() end
	function Library:SetGlow() end
	__BY_Library = Library

	local ThemeManager = {}
	function ThemeManager:SetLibrary() end
	function ThemeManager:SetFolder() end
	function ThemeManager:SaveDefault() end
	function ThemeManager:LoadDefault() end
	function ThemeManager:ApplyToTab(tab)
		if settingsTab then pcall(function() settingsTab:CreateThemeManager({ Name = "主题", Side = "Right" }) end) end
	end
	__BY_ThemeManager = ThemeManager

	local SaveManager = { Ignore = {} }
	function SaveManager:SetLibrary() end
	function SaveManager:SetFolder() end
	function SaveManager:IgnoreThemeSettings() end
	function SaveManager:SetIgnoreIndexes(list)
		if type(list) == "table" then for _, v in ipairs(list) do self.Ignore[v] = true end end
	end
	function SaveManager:BuildConfigSection(tab) return newGroupbox(newTab("Settings", ""), "Left", "账号", "settings") end
	function SaveManager:LoadAutoloadConfig() end
	__BY_SaveManager = SaveManager

	-- 已删玩家分区的悬空组引用兜底（不出 UI）
	local dummyTab = newTab("Main", "")
	MovementGroup = newGroupbox(dummyTab, "Left", "移动", "layers")
	FlyGroup = newGroupbox(dummyTab, "Left", "飞行", "layers")
	UserGroup = newGroupbox(dummyTab, "Left", "账号", "layers")
end
-- ===== 适配层结束，以下为原核心（中文版）=====

-- 配置保存已删除：屏蔽文件读写 API，核心配置读写全部失效
local writefile, readfile, makefolder, delfile, delfolder, listfiles, isfolder, isfile = nil, nil, nil, nil, nil, nil, nil, nil


local l3
local k3
local lL
local ls
local RebirthConfigs
local k9
local Library
local GameHandler
local lf
local lX
local RaritiesInfo
local ReplicatedNodeHandler
local Options
local l2
local LuckyBlocksInfo
local lK
local l8
local connection2
local lQ
local lx
local me
local le
local lW
local lD
local Workspace
local l1
local k1
local lJ
local lq
local l7
local BrainrotsInfo
local lw
local md
local ld
local UserInputService
local SaveManager
local lj
local UpgradeConfigs
local k0
local connection
local LocalReward
local l6
local k6
local VirtualUser
local mc
local lc
local lU
local mi
local l_
local k_
local HttpService
local lo
local k5
local lN
local lu
local mb
local lb
local BigNum
local lA
local mh
local lh
local Utils
local lG
local ln
local l4
local k4
local PlayerDataHandler
local Toggles
local WeightsInfo
local lS
local lz
local mg
local lg
local kY
local lF
local function fn20()
    if not Toggles.WalkSpeedEnabled.Value then
        local qA = md()
        if qA then
            qA.WalkSpeed = 16
        end
    end
end
local function fn54()
    if mi then
        pcall(function()
            mi:Disconnect()
        end)
    end
    connection:Disconnect()
    connection2:Disconnect()
    mh(false)
    local sJ = md()
    if sJ then
        sJ.PlatformStand = false
        sJ.WalkSpeed = 16
    end
end
local function worker7()
    while not Library.Unloaded do
        local r2 = lN("AutoKick") and not le:GetAttribute("isInKickSession")
        if r2 then
            pcall(k1)
            task.wait(0.35)
        else
            task.wait(0.25)
        end
    end
end
local function fn61(g1, g2)
    local Type = g2.Type
    if Type == "Toggle" then
        return { idx = g1, type = "Toggle", value = g2.Value == true }
    elseif Type == "Slider" then
        return { idx = g1, type = "Slider", value = tostring(g2.Value) }
    elseif Type == "Dropdown" then
        return { idx = g1, type = "Dropdown", multi = g2.Multi == true, value = g2.Value }
    elseif Type == "Input" then
        local q4 = g2.Value or ""
        return { idx = g1, type = "Input", text = tostring(q4) }
    elseif Type == "ColorPicker" then
        return { idx = g1, type = "ColorPicker", value = g2.Value:ToHex(), transparency = g2.Transparency }
    elseif Type == "KeyPicker" then
        return {
            idx = g1,
            type = "KeyPicker",
            mode = g2.Mode,
            key = g2.Value,
            modifiers = g2.Modifiers,
            toggled = g2.Toggled
        }
    else
        return nil
    end
end
local function fn76()
    local CurrentCamera = Workspace.CurrentCamera
    if not CurrentCamera then
        return
    end
    VirtualUser:Button2Down(Vector2.new(0, 0), CurrentCamera.CFrame)
    task.wait(0.1)
    VirtualUser:Button2Up(Vector2.new(0, 0), CurrentCamera.CFrame)
    lx = tick()
end
local function onCopyLitecoinAddress()
    lf(lX, "Copied Litecoin address")
end
local function onCopySolanaAddress()
    lf(lu, "Copied Solana address")
end
local function worker6()
    while not Library.Unloaded do
        local r7 = lN("AutoCollect") and le:GetAttribute("isInKickSession")
        if r7 then
            pcall(k9)
            task.wait(0.35)
        else
            task.wait(0.25)
        end
    end
end
local function onJumpRequest()
    if Library.Unloaded then
        return
    end
    if Toggles.InfJump and Toggles.InfJump.Value then
        local qK_1 = md()
        if qK_1 then
            qK_1:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end
end
local function fn231()
    local qe_1
    local qd_1
    if identifyexecutor then
        qe_1, qd_1 = identifyexecutor()
        local qf = qe_1 ~= ""
        local qg = type(qe_1) == "string" and qf
        if qg then
            local qf_1 = type(qd_1) == "string" and qd_1 ~= "" and qe_1 .. " " .. qd_1
            l6 = qf_1 or qe_1
        end
    end
end
local function onCopyEthereumAddress()
    lf(lK, "Copied Ethereum address")
end
local function onUnload()
    Library:Unload()
end
local function onExportConfigToClipboard()
	return nil
end
local function antiGameplayPauseLoop()
    while not Library.Unloaded do
        task.wait(1)
        if Toggles.AntiGameplayPause.Value then
            mh(true)
        end
    end
end
local function fn434()
    if not Toggles.Fly.Value then
        local qy = md()
        if qy then
            qy.PlatformStand = false
        end
    end
end
local function onInputChanged(hX)
    local UserInputType = hX.UserInputType
    if UserInputType == Enum.UserInputType.MouseMovement or UserInputType == Enum.UserInputType.Gamepad1 then
        lF = tick()
    end
end
local function worker()
    local qm_1
    while true do
        task.wait(1)
        if Library.Unloaded then
            break
        end
        local ql = math.floor(os.clock() - lW)
        if ql < 60 then
            qm_1 = ql .. "s"
        elseif ql < 3600 then
            qm_1 = string.format("%dm %ds", ql // 60, ql % 60)
        else
            qm_1 = string.format("%dh %dm", ql // 3600, ql % 3600 // 60)
        end
        lj:SetText(lz("会话时长", qm_1, mc))
    end
end
local function fn526()
    mh(Toggles.AntiGameplayPause.Value)
end
local function onInputBegan()
    lF = tick()
end
local function onImportConfigFromClipboardTex()
	return nil
end
local function fn573()
    local ra = {}
    for i, v in ipairs({ Toggles, Options }) do
        for k, v in pairs(v) do
            local rb = type(v) == "table" and type(v.Type) == "string" and not SaveManager.Ignore[k]
            if rb then
                local rb_1 = lg(k, v)
                if rb_1 then
                    ra[#ra + 1] = rb_1
                end
            end
        end
    end
    table.sort(ra, function(hf, hg)
        if hf.type ~= hg.type then
            return hf.type < hg.type
        end
        return hf.idx < hg.idx
    end)
    return { objects = ra }
end
local function onCopyUSDTAddress()
    lf(lD, "Copied USDT address")
end
local function worker5()
    while not Library.Unloaded do
        if lN("AutoCollectCash") then
            pcall(l2)
            task.wait(0.75)
        else
            task.wait(0.4)
        end
    end
end
local function fn616(gU, gV)
    local qY_1 = (gU == "Toggle" and Toggles or Options)[gV]
    local qX_2 = type(qY_1) == "table" and qY_1.Type == gU
    return qX_2 and qY_1 or nil
end
local function onCopyBitcoinAddress()
    lf(lS, "Copied Bitcoin address")
end
local function worker2()
    while not Library.Unloaded do
        task.wait(2)
        if lN("AntiAfk") then
            local sC = tick() - lF
            local sD = tick() - lx
            if sC >= 300 and sD >= 60 then
                pcall(k3)
            else
                if sC < 300 and sD >= 300 then
                    pcall(k3)
                end
            end
        end
    end
end
local function onRenderStepped(gB)
    if Library.Unloaded then
        return
    end
    if Toggles.WalkSpeedEnabled and Toggles.WalkSpeedEnabled.Value then
        local qP_1 = md()
        if qP_1 then
            qP_1.WalkSpeed = Options.WalkSpeed.Value
        end
    end
    if Toggles.Fly and Toggles.Fly.Value then
        local qP_3 = ld()
        local qQ = md()
        ls = Workspace.CurrentCamera or ls
        if qP_3 and qQ and ls then
            qQ.PlatformStand = true
            local qQ_1 = Vector3.zero
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then
                qQ_1 = qQ_1 + ls.CFrame.LookVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then
                qQ_1 = qQ_1 - ls.CFrame.LookVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then
                qQ_1 = qQ_1 - ls.CFrame.RightVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then
                qQ_1 = qQ_1 + ls.CFrame.RightVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
                qQ_1 = qQ_1 + Vector3.new(0, 1, 0)
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
                qQ_1 = qQ_1 - Vector3.new(0, 1, 0)
            end
            qP_3.Velocity = Vector3.zero
            if qQ_1.Magnitude > 0 then
                qP_3.CFrame = qP_3.CFrame + qQ_1.Unit * Options.FlySpeed.Value * gB
            end
        end
    end
end
local function worker3()
    while not Library.Unloaded do
        if lN("AutoRebirth") then
            pcall(lc)
            task.wait(1)
        else
            task.wait(0.5)
        end
    end
end
local function worker4()
    while not Library.Unloaded do
        local sk = lN("AutoEquipWeights") or lN("Auto2x")
        if sk then
            pcall(l7)
            task.wait(1)
        else
            task.wait(0.5)
        end
    end
end
local function onStepped()
    if Library.Unloaded then
        return
    end
    if Toggles.NoClip and Toggles.NoClip.Value then
        local Character = le.Character
        if Character then
            for i, descendant in ipairs(Character:GetDescendants()) do
                local qC_2 = descendant:IsA("BasePart") and descendant.CanCollide
                if qC_2 then
                    descendant.CanCollide = false
                end
            end
        end
    end
end
local function onCopyJoinScript_JobID()
    local fu = string.format('game:GetService("TeleportService"):TeleportToPlaceInstance(%d, "%s", game:GetService("Players").LocalPlayer)', game.PlaceId, lb)
    lf(fu, "Copied join script to clipboard")
end
RaritiesInfo = nil
kY = nil
k_ = nil
k0 = nil
k1 = nil
LuckyBlocksInfo = nil
k3 = nil
k4 = nil
k5 = nil
k6 = nil
BrainrotsInfo = nil
connection2 = nil
k9 = nil
WeightsInfo = nil
lb = nil
lc = nil
ld = nil
le = nil
lf = nil
lg = nil
lh = nil
lj = nil
Workspace = nil
Options = nil
ln = nil
lo = nil
LocalReward = nil
lq = nil
ls = nil
Toggles = nil
lu = nil
lw = nil
lx = nil
GameHandler = nil
lz = nil
lA = nil
SaveManager = nil
lD = nil
ReplicatedNodeHandler = nil
lF = nil
lG = nil
HttpService = nil
connection = nil
lJ = nil
local kZ, TrainingFrenzy, CoreGui, lv, GuiService
lK = nil
lL = nil
PlayerDataHandler = nil
lN = nil
VirtualUser = nil
lQ = nil
Library = nil
lS = nil
BigNum = nil
lU = nil
UserInputService = nil
lW = nil
lX = nil
Utils = nil
l_ = nil
UpgradeConfigs = nil
l1 = nil
l2 = nil
l3 = nil
l4 = nil
l6 = nil
l7 = nil
l8 = nil
RebirthConfigs = nil
mb = nil
mc = nil
md = nil
me = nil
mg = nil
mh = nil
mi = nil
local lP, ma
lP = nil
ma = nil
local GameInfoGroup
local mF_1
local mA_1
local AccountGroup, my_3
local ReplicatedStorage = game:GetService("ReplicatedStorage")
Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
VirtualUser = game:GetService("VirtualUser")
GuiService = game:GetService("GuiService")
UserInputService = game:GetService("UserInputService")
HttpService = game:GetService("HttpService")
CoreGui = game:GetService("CoreGui")
le = Players.LocalPlayer
k_ = "https://rscripts.net/@Jianke"
local sR_8_1 = "+1 Football for Brainrots"
local Source = ReplicatedStorage:WaitForChild("Source")
local sR_12_1 = Source:WaitForChild("PlaywooEngine")
Utils = require(sR_12_1:WaitForChild("Utils"))
BigNum = Utils.BigNum
PlayerDataHandler = require(sR_12_1.BaseHandlers.PlayerDataHandler)
ReplicatedNodeHandler = require(sR_12_1.BaseHandlers.ReplicatedNodeHandler)
GameHandler = require(Source.GameHandlers.GameHandler)
LocalReward = require(Source.GameModules.Kick.LocalReward)
TrainingFrenzy = require(Source.GameModules.TrainingFrenzy)
WeightsInfo = require(Source.Info.WeightsInfo)
BrainrotsInfo = require(Source.Info.BrainrotsInfo)
LuckyBlocksInfo = require(Source.Info.LuckyBlocksInfo)
RaritiesInfo = require(Source.Info.RaritiesInfo)
RebirthConfigs = require(Source.Configs.RebirthConfigs)
UpgradeConfigs = require(Source.Configs.UpgradeConfigs)
Library = __BY_Library
local sR_1_1 = __BY_ThemeManager
SaveManager = __BY_SaveManager
Toggles = Library.Toggles
Options = Library.Options
lf = function(M, N)
    if setclipboard then
        setclipboard(M)
    elseif toclipboard then
        toclipboard(M)
    end
    Library:Notify(N)
end
lU = function(T, U)
    return string.format('<font color="%s">%s</font>', U, T)
end
lz = function(W, X, Y)
    return string.format("<b>%s</b> %s %s", W, '<font color="#5a6070">-</font>', lU(X, Y))
end
local sR_12_2 = "#8b93a3"
local sR_11 = "#7fd47f"
lS = "bc1qwc9exvcn3ykjqnsa0t9gakuccr494ljjuuqj99"
local sR_7 = "#6ec1ff"
lu = "Hq5jPHKDKjyHhccc6UULcbYTK6aKBBbTDmHNRXGKBKGp"
mc = "#e8a34d"
lK = "0xaE95A405D007a6F858E5d35714111B075fEFb40a"
lX = "LSZPqKSsD1x6QXea2H8JS17nXMLnmtew3w"
lD = "0xaE95A405D007a6F858E5d35714111B075fEFb40a"
lN = function(at)
    local m6 = Toggles[at]
    return m6 and m6.Value == true
end
ld = function()
    local Character = le.Character
    local na = Character and Character:FindFirstChild("HumanoidRootPart")
    return na
end
md = function()
    local Character = le.Character
    local nd = Character and Character:FindFirstChildOfClass("Humanoid")
    return nd
end
lL = function()
    local nf = {}
    local ng = PlayerDataHandler.GetKeyValue("stats") or nf
    return ng
end
lw = function()
    local ni = PlayerDataHandler.GetKeyValue("currencies")
    return ni and ni.cash
end
k6 = function()
    local nl = {}
    local nm = PlayerDataHandler.GetKeyValue("ownedWeights") or nl
    return nm
end
kY = function()
    return PlayerDataHandler.GetKeyValue("weightEquipped")
end
l1 = function()
    return ReplicatedNodeHandler.GetPathValue("footballKicks", { tostring(le.UserId) })
end
lJ = function()
    local attr = le:GetAttribute("baseNumber")
    if type(attr) ~= "number" then
        return nil
    end
    local np = Workspace:FindFirstChild("Map") and Workspace.Map:FindFirstChild("PlayerBases")
    local nq = np
    if np then
        np = nq:FindFirstChild(tostring(attr))
    end
    return np
end
k0 = function()
    local ns = lJ()
    if not ns then
        return nil
    end
    local PlayArea = ns:FindFirstChild("PlayArea")
    local ns_1 = PlayArea and PlayArea:FindFirstChild("AreaTriggers")
    local nt_1 = ns_1
    if ns_1 then
        ns_1 = nt_1:FindFirstChild("ThrowZone")
    end
    return ns_1
end
lA = function(a6)
    local nv = ld()
    if not (nv and a6) then
        return false
    end
    local nw_1 = a6:IsA("BasePart") and a6.Position
    local nx = nw_1 or a6:GetPivot().Position
    nv.CFrame = CFrame.new(nx + Vector3.new(0, 3, 0))
    return true
end
mb = function()
    if le:GetAttribute("isInThrowZone") then
        return true
    end
    local nC = k0()
    if not nC then
        return false
    end
    lA(nC)
    local nC_1 = os.clock() + 2
    while true do
        if not (os.clock() < nC_1) then
            return le:GetAttribute("isInThrowZone") == true
        end
        if Library.Unloaded then
            break
        end
        if le:GetAttribute("isInThrowZone") then
            return true
        end
        task.wait(0.1)
    end
    return false
end
lo = function(bk)
    if type(bk) ~= "table" then
        return 0
    end
    local nE
    if bk.type == "luckyBlock" then
        local nF_1 = LuckyBlocksInfo.byKey[bk.key]
        nE = nF_1 and nF_1.rarity
        local nF_2 = not nE
        if nF_2 ~= false then
            nF_2 = type(bk.key) == "string"
        end
        if nF_2 then
            nE = string.lower(bk.key:gsub("^OP_", ""))
        end
    elseif bk.type == "brainrot" then
        local nF_3 = BrainrotsInfo.byKey[bk.key]
        nE = nF_3 and nF_3.rarity
    end
    if nE and RaritiesInfo.byKey[nE] then
        return RaritiesInfo.byKey[nE].rarityIndex or 0
    end
    return 0
end
lq = function(bw, bx)
    local nO_1
    if not bx then
        return true
    elseif not bw then
        return false
    else
        local nL = lo(bw)
        local nM = lo(bx)
        if nL ~= nM then
            return nL > nM
        end
        local nL_1 = tonumber(bw.tier) or 0
        local nL_2 = tonumber(bx.tier) or 0
        local nN_3
        if nL_1 ~= nL_2 then
            return nL_1 > nL_2
        end
        local nL_3 = tonumber(bw.level) or 0
        local nL_4 = (tonumber(bx.level))
        local nS = if nL_4 then 1 else 0
        local nQ = 2956 * nS + 2086 * (1 - nS)
        local nQ_2
        local nR = 3455 * nS + 2657 * (1 - nS)
        local nR_2
        if not ((nQ * 1316 + nR * 1570 + nQ * nR) % 16777213 == 2750213) then
            nL_4 = 0
        end
        local nN_1 = nL_4
        if nL_3 ~= nN_1 then
            return nL_3 > nN_1
        end
        local revenuePerSecond2 = bw.revenuePerSecond
        local revenuePerSecond = bx.revenuePerSecond
        local nN_2 = type(revenuePerSecond2) == "table" and type(revenuePerSecond) == "table"
        if nN_2 then
            nN_3, nO_1 = pcall(BigNum.Compare, revenuePerSecond2, revenuePerSecond)
            local nL_6 = nN_3 and type(nO_1) == "number"
            if nL_6 then
                return nO_1 > 0
            end
            local nM_4 = bw.type == "luckyBlock" and 1 or 0
            local nN_4 = bx.type == "luckyBlock" and 1
            if not ((nQ_2 * 1890 + nR_2 * 1238 + nQ_2 * nR_2) % 16777213 == 9667077) then
                nN_4 = 0
            end
            return nM_4 > nN_4
        end
        local nM_7 = bw.type == "luckyBlock" and 1 or 0
        local nN_5 = bx.type == "luckyBlock" and 1
        local nS_2 = if nN_5 then 1 else 0
        nQ_2 = 3803 * nS_2 + 984 * (1 - nS_2)
        nR_2 = 3820 * nS_2 + 1740 * (1 - nS_2)
        if not ((nQ_2 * 1890 + nR_2 * 1238 + nQ_2 * nR_2) % 16777213 == 9667077) then
            nN_5 = 0
        end
        return nM_7 > nN_5
    end
end
l_ = false
l8 = {}
Utils.Signals.Connect("LocalKickLanded", function()
    l_ = true
end)
lP = function(bR)
    local nT = l1()
    local nU = type(nT) ~= "table" or type(nT.rewards) ~= "table"
    if nU then
        return nil
    end
    local nU_1 = {}
    for k in pairs(nT.rewards) do
        if not l8[k] then
            nU_1[#nU_1 + 1] = k
        end
    end
    if #nU_1 == 0 then
        return nil
    elseif bR == "Random" then
        return nU_1[math.random(1, #nU_1)]
    else
        local nV = nU_1[1]
        local nW = nT.rewards[nV]
        local nX = #nU_1
        local n8 = 2
        while n8 <= nX do
            local nX_1 = nU_1[n8]
            local nY = nT.rewards[nX_1]
            if lq(nY, nW) then
                nV = nX_1
                nW = nY
            end
            n8 += 1
        end
        return nV
    end
end
lG = function(b4)
    local ob = os.clock()
    local od = ob + (b4 or 20)
    while true do
        if not (os.clock() < od) then
            return false
        end
        if Library.Unloaded then
            break
        end
        if not le:GetAttribute("isInKickSession") then
            return false
        end
        local ob_1 = l1()
        local oc_1 = type(ob_1) == "table" and ob_1.status == "claiming" and type(ob_1.rewards) == "table" and next(ob_1.rewards) ~= nil
        if oc_1 and l_ then
            return true
        end
        task.wait(0.1)
    end
    return false
end
l3 = function()
    local of
    if not le:GetAttribute("isInKickSession") then
        return false
    end
    local og = l1()
    if type(og) ~= "table" then
        return false
    end
    local oh = type(og.claimsLeft) == "number" and og.claimsLeft <= 0
    if oh then
        return false
    end
    local oi = Options.CollectPriority and Options.CollectPriority.Value or "Best"
    local oh_2 = tostring(oi)
    of = lP(oh_2)
    if not of then
        return false
    end
    local oh_3 = tonumber(og.claimsLeft)
    local oi_1 = LocalReward.GetCarriedCount()
    pcall(function()
        LocalReward.Claim(of)
    end)
    task.wait(0.45)
    local og_1 = l1()
    local oj = og_1 and tonumber(og_1.claimsLeft)
    local oj_1 = LocalReward.GetCarriedCount()
    if oh_3 and oj and oj < oh_3 or oj_1 > oi_1 then
        l8[of] = true
        return true
    end
    return false
end
k4 = function()
    local oy = if not lG(20) then 1 else 0
    if oy == 1 then
        return false
    end
    task.wait(0.5)
    local oq = false
    local oB = 1
    while oB <= 5 do
        local ot = Library.Unloaded or not le:GetAttribute("isInKickSession")
        if ot then
            break
        end
        local ot_1 = l1()
        if type(ot_1) ~= "table" then
            break
        end
        local ou = type(ot_1.claimsLeft) == "number" and ot_1.claimsLeft <= 0
        if ou then
            break
        elseif l3() then
            oq = true
            task.wait(0.3)
            oB += 1
        else
            task.wait(0.25)
            if not l3() then
                break
            end
            oq = true
            oB += 1
        end
    end
    if LocalReward.GetCarriedCount() > 0 then
        pcall(function()
            LocalReward.DropCarried()
        end)
        task.wait(0.35)
    end
    return oq
end
k1 = function()
    if le:GetAttribute("isInKickSession") then
        return false
    elseif not mb() then
        return false
    else
        table.clear(l8)
        l_ = false
        pcall(function()
            Utils.Signals.Fire("CancelKickMinigame")
        end)
        task.wait(0.1)
        Utils.Signals.Fire("StartKickMinigame")
        task.wait(0.15)
        local oE = false
        local oE_2
        local oF = os.clock() + 2.5
        while true do
            if not (os.clock() < oF) then
                if not oE then
                    pcall(function()
                        GameHandler.SubmitKickAlpha(1)
                    end)
                    task.wait(0.2)
                    oE = le:GetAttribute("isInKickSession") == true
                end
                if not oE then
                    pcall(function()
                        Utils.Signals.Fire("CancelKickMinigame")
                    end)
                    return false
                end
                local oE_1 = os.clock() + 20
                while true do
                    if not (os.clock() < oE_2) then
                        return l_
                    end
                    if Library.Unloaded then
                        break
                    end
                    if not le:GetAttribute("isInKickSession") then
                        return false
                    end
                    if l_ then
                        return true
                    end
                    task.wait(0.1)
                end
                return false
            end
            if Library.Unloaded then
                break
            end
            Utils.Signals.Fire("ConfirmKickAlpha", 1)
            if le:GetAttribute("isInKickSession") then
                oE_2 = os.clock() + 20
                while true do
                    if not (os.clock() < oE_2) then
                        return l_
                    end
                    if Library.Unloaded then
                        break
                    end
                    if not le:GetAttribute("isInKickSession") then
                        return false
                    end
                    if l_ then
                        return true
                    end
                    task.wait(0.1)
                end
                return false
            end
            task.wait(0.1)
        end
        return false
    end
end
me = function()
    if not le:GetAttribute("isInKickSession") then
        return
    end
    if LocalReward.GetCarriedCount() > 0 then
        pcall(function()
            LocalReward.DropCarried()
        end)
        task.wait(0.25)
    end
    pcall(GameHandler.ReturnFromKick)
    local oH = os.clock() + 5
    while os.clock() < oH do
        if Library.Unloaded then
            return
        end
        if not le:GetAttribute("isInKickSession") then
            table.clear(l8)
            l_ = false
            return
        end
        task.wait(0.1)
    end
    table.clear(l8)
    l_ = false
end
k9 = function()
    if not le:GetAttribute("isInKickSession") then
        return false
    elseif not lG(20) then
        return false
    else
        k4()
        if le:GetAttribute("isInKickSession") then
            me()
        end
        return true
    end
end
l2 = function()
    local oM = lJ()
    if not oM then
        return false
    end
    local PlayArea = oM:FindFirstChild("PlayArea")
    local oN_3
    local oM_1 = PlayArea and PlayArea:FindFirstChild("Base")
    local oN_1 = oM_1
    if oM_1 then
        oM_1 = oN_1:FindFirstChild("BrainrotSlots")
    end
    local oN_2 = oM_1
    if not oN_2 then
        return false
    end
    local oM_2 = false
    for i, child in ipairs(oN_2:GetChildren()) do
        local oL, oK
        local oY = child
        if oY:GetAttribute("hasBrainrot") == true then
            oN_3, oL = pcall(function()
                return GameHandler.ClaimEarnings(oY.Name)
            end)
            if oN_3 then
                oM_2 = true
                local oN_4 = type(oL) == "table" and oL.await
                if oN_4 then
                    pcall(function()
                        oL:await()
                    end)
                else
                    local oN_5 = type(oL) == "table" and oL.andThen
                    if oN_5 then
                        oK = false
                        pcall(function()
                            oL:andThen(function()
                                oK = true
                            end)
                        end)
                        local oN_6 = os.clock() + 1
                        while true do
                            local oO = not oK and os.clock() < oN_6
                            if oO then
                                task.wait(0.05)
                                continue
                            end
                            break
                        end
                    end
                end
            end
        end
    end
    return oM_2
end
local function l5()
    local oZ = lw()
    if not oZ then
        return false
    end
    local o_ = k6()
    for i, v in ipairs(WeightsInfo.keys) do
        if not o_[v] then
            local o0 = WeightsInfo.byKey[v]
            local o1 = o0 and o0.price and BigNum.GtZero(o0.price) and BigNum.Gte(oZ, o0.price)
            if o1 then
                GameHandler.PurchaseWeight(v)
                return true
            end
        end
    end
    return false
end
l7 = function()
    local o9 = k6()
    local pa
    local pb = -1
    for i, v in ipairs(WeightsInfo.keys) do
        if o9[v] then
            local pc_1 = WeightsInfo.byKey[v]
            local pc_2 = pc_1 and pc_1.tier or 0
            if pc_2 > pb then
                pb = pc_2
                pa = v
            end
        end
    end
    local pc_3 = pa and kY() ~= pa
    if pc_3 then
        GameHandler.EquipWeight(pa)
        return true
    end
    return false
end
local function lY()
    local pl = lL()
    local pm = (tonumber(pl.speed))
    local ps = if pm then 1 else 0
    local pq = 1694 * ps + 1141 * (1 - ps)
    local pr = 532 * ps + 2467 * (1 - ps)
    if not ((pq * 2039 + pr * 2225 + pq * pr) % 16777213 == 5538974) then
        pm = 0
    end
    local pl_1 = pm
    if UpgradeConfigs.IsMaxSpeedReached(pl_1) then
        return false
    end
    local pm_1 = lw()
    if not pm_1 then
        return false
    end
    local pn = 1
    for i, v in ipairs({ 10, 5, 1 }) do
        local po_1 = UpgradeConfigs.GetUpgradeCost("speed", pl_1, v)
        if BigNum.Gte(pm_1, po_1) then
            pn = v
            break
        end
    end
    local po_2 = UpgradeConfigs.GetUpgradeCost("speed", pl_1, pn)
    local pB = if not BigNum.Gte(pm_1, po_2) then 1 else 0
    if pB == 1 then
        return false
    end
    GameHandler.UpgradeSpeed(pn)
    return true
end
lQ = function()
    local pF_4, pF_6
    local pC = lL()
    local pD = tonumber(pC.rebirths) or 0
    local pE_16, pE_22
    local pD_1 = RebirthConfigs.GetRequirements(pD + 1)
    if not pD_1 then
        return false
    end
    local pE_1 = tonumber(pC.power) or 0
    local pE_2 = type(pD_1.power) == "number" and pE_1 < pD_1.power
    if pE_2 then
        return false
    elseif pD_1.genPerSecond then
        local pC_2 = PlayerDataHandler.GetKeyValue("statistics")
        local pE_3 = pC_2 and pC_2.genPerSecond
        local pE_4 = not pE_3 or BigNum.Lt(pE_3, pD_1.genPerSecond)
        if pE_4 then
            return false
        elseif pD_1.rarityKeyToDiscover then
            local pC_4 = {}
            local pE_5 = PlayerDataHandler.GetKeyValue("raritiesDiscovered") or pC_4
            if pE_16 < pF_4 then
                return false
            elseif pD_1.tierKeyToDiscover then
                local pE_8 = (PlayerDataHandler.GetKeyValue("tiersDiscovered"))
                if pE_22 < pF_6 then
                    return false
                end
                return true
            else
                return true
            end
        elseif pD_1.tierKeyToDiscover then
            local pE_11 = (PlayerDataHandler.GetKeyValue("tiersDiscovered"))
            if pE_22 < pF_6 then
                return false
            end
            return true
        else
            return true
        end
    elseif pD_1.rarityKeyToDiscover then
        local pC_10 = {}
        local pE_14 = PlayerDataHandler.GetKeyValue("raritiesDiscovered") or pC_10
        local pE_15 = tonumber(pD_1.rarityKeyToDiscoverAmount) or 1
        pF_4 = pE_15
        pE_16 = pE_14[pD_1.rarityKeyToDiscover] or 0
        if pE_16 < pF_4 then
            return false
        elseif pD_1.tierKeyToDiscover then
            local pE_17 = (PlayerDataHandler.GetKeyValue("tiersDiscovered"))
            if pE_22 < pF_6 then
                return false
            end
            return true
        else
            return true
        end
    elseif pD_1.tierKeyToDiscover then
        local pC_14 = {}
        local pE_20 = (PlayerDataHandler.GetKeyValue("tiersDiscovered"))
        local pP_4 = if pE_20 then 1 else 0
        local pN_4 = 624 * pP_4 + 2201 * (1 - pP_4)
        local pO_4 = 3527 * pP_4 + 4087 * (1 - pP_4)
        if not ((pN_4 * 2291 + pO_4 * 2753 + pN_4 * pO_4) % 16777213 == 13340263) then
            pE_20 = pC_14
        end
        local pC_15 = pE_20
        local pE_21 = tonumber(pD_1.tierKeyToDiscoverAmount) or 1
        pF_6 = pE_21
        pE_22 = pC_15[pD_1.tierKeyToDiscover] or 0
        if pE_22 < pF_6 then
            return false
        end
        return true
    else
        return true
    end
end
lc = function()
    if not lQ() then
        return false
    end
    GameHandler.Rebirth()
    return true
end
kZ = function(ew)
    if type(ew) ~= "string" then
        return nil
    end
    local pR = ew:gsub("%$", ""):gsub(",", ""):gsub("%s+", "")
    local pS = pR == "???"
    local pS_1
    local pT = pR == "" or pS
    local pT_1
    if pT then
        return nil
    end
    pS_1, pT_1 = pR:match("^([%d%.]+)([%a]*)$")
    local pR_1 = tonumber(pS_1)
    if not pR_1 then
        return nil
    end
    local pS_2 = ({ K = 1000, M = 1000000, B = 1000000000, T = 1000000000000, Qa = 1000000000000000, Qi = 1e+18 })[pT_1] or 1
    return BigNum.fromNumber(pR_1 * pS_2)
end
local function lm()
    local pW = lJ()
    if not pW then
        return false
    end
    local PlayArea = pW:FindFirstChild("PlayArea")
    local pW_1 = PlayArea and PlayArea:FindFirstChild("UpgradeTower")
    if not pW_1 then
        return false
    end
    local pW_2 = lw()
    if not pW_2 then
        return false
    end
    local pY = {}
    for i, child in ipairs(pW_1:GetChildren()) do
        local pX_2 = tonumber((child.Name:match("Upgrade(%d+)")))
        if pX_2 then
            local TowerUpgradePrompt = child:FindFirstChild("TowerUpgradePrompt", true)
            local p_ = TowerUpgradePrompt and TowerUpgradePrompt:IsA("ProximityPrompt") and TowerUpgradePrompt.Enabled
            if p_ then
                local p__1 = kZ(TowerUpgradePrompt.ObjectText)
                local p0 = p__1 and BigNum.Gte(pW_2, p__1)
                if p0 then
                    local p__2 = #pY + 1
                    local p0_1 = child:FindFirstChildWhichIsA("BasePart", true) or child
                    pY[p__2] = { amount = pX_2, prompt = TowerUpgradePrompt, part = p0_1 }
                end
            end
        end
    end
    if #pY == 0 then
        return false
    end
    table.sort(pY, function(eT, eU)
        return eT.amount > eU.amount
    end)
    local pV = pY[1]
    lA(pV.part)
    task.wait(0.15)
    if fireproximityprompt then
        fireproximityprompt(pV.prompt)
    else
        pcall(function()
            pV.prompt:InputHoldBegin()
        end)
        task.wait(math.max(pV.prompt.HoldDuration, 0.05) + 0.05)
        pcall(function()
            pV.prompt:InputHoldEnd()
        end)
    end
    return true
end
lv = function(e_)
    local qb = if not lN("Auto2x") then 1 else 0
    if qb == 1 then
        return
    end
    pcall(function()
        TrainingFrenzy.OnCircleClicked(e_, 1)
    end)
end
mi = nil
mi = Utils.Signals.Connect("TrainingFrenzyCircleSpawned", function(e5)
    if Library.Unloaded then
        return
    end
    task.defer(function()
        lv(e5)
    end)
end)
local Window = Library:CreateWindow({
    Title = "剑客",
    Font = Enum.Font.BuilderSans,
    Footer = { { Text = k5, Copyable = true }, "|", "+1 Football for Brainrots" },
    Icon = 78539693571783,
    NotifySide = "Right",
    ShowCustomCursor = false,
    CornerRadius = 0
})
local mx = {
    Main = Window:AddTab("主页", "target"),
    Settings = Window:AddTab("设置", "settings")
}
l6, AccountGroup, GameInfoGroup, lj, lb, mA_1 = nil, nil, nil, nil, nil, nil
local mz = 11
repeat
    local mw_2 = (mz * 2 + 1) % 3 + 1
    if mw_2 <= 2 then
        if mw_2 <= 1 then
            local tz = bit32.rrotate(bit32.bxor(bit32.lrotate(mz, 4), string.byte(tostring(lb))), 2)
            if bit32.bxor(bit32.bxor(bit32.bxor(bit32.bxor(bit32.band(tz, 2829618645), 3099598207), (bit32.bxor(bit32.band(tz, 1465348650), 1606765306))), 3099598207), 1606765306) ~= tz then
                l6 = tostring(game.JobId)
            else
                lb = tostring(game.JobId)
            end
            mz = (mz + 2) % 24
        else
            if (l6 and l6 and (not AccountGroup or not lj) or (mz or not l6 or not lb and AccountGroup)) and not (l6 and l6 and (not AccountGroup or not lj) or (mz or not l6 or not lb and AccountGroup)) then
                lb = #mA_1 > 18
            else
                mA_1 = #lb > 18
            end
            mz = (mz + 20) % 24
        end
    else
        if (mz * 2 + 7) * 4 % 3 == ((mz * 2 + 7) * 4 + 3) % 3 then
            l6 = "Unknown"
            pcall(fn231)
        else
            le = "Unknown"
            pcall(fn231)
            l6 = (nil):AddLeftGroupbox("账号", "circle-user")
            l6:AddLabel(AccountGroup("用户", nil, sR_7), true)
            l6:AddLabel(AccountGroup("状态", "免密钥", sR_7), true)
            l6:AddLabel(AccountGroup("执行器", le, sR_7), true)
            lj = (nil):AddLeftGroupbox("游戏信息", "gamepad-2")
            lj:AddLabel(GameInfoGroup(sR_11 .. " [" .. tostring(game.PlaceId) .. "]", lU), true)
            lj:AddLabel(AccountGroup("地点 ID", tostring(game.PlaceId), lU), true)
            lz = lj:AddLabel(AccountGroup("会话时长", "0s", mx), true)
        end
        mz = (mz + 14) % 24
    end
until (mz * 23 + 3) % 24 == 4
if mA_1 then
    local mw_3 = 7
    repeat
        local my_2 = (vector.create((mw_3 * 7 + 5) % 11 + 1, (mw_3 * 11 + 1) % 13 + 1, (mw_3 * 11 + 15) % 17 + 1))
        local mz_1 = (vector.create((mw_3 * 5 + 9) % 11 + 1, (mw_3 * 9 + 12) % 13 + 1, (mw_3 * 14 + 14) % 17 + 1))
        local mC_1 = (vector.create((mw_3 * 4 + 8) % 11 + 1, (mw_3 * 11 + 7) % 13 + 1, (mw_3 * 12 + 11) % 17 + 1))
        local mD_1 = (vector.create((mw_3 * 5 + 4) % 11 + 1, (mw_3 * 11 + 13) % 13 + 1, (mw_3 * 3 + 17) % 17 + 1))
        if vector.dot(vector.cross(my_2, mz_1), (vector.cross(mC_1, mD_1))) == vector.dot(my_2, mC_1) * vector.dot(mz_1, mD_1) - vector.dot(my_2, mD_1) * vector.dot(mz_1, mC_1) then
            mA_1 = string.sub(lb, 1, 18) .. "..."
        else
            lb = string.sub(mA_1, 1, 18) .. "..."
        end
        mw_3 = (mw_3 + 6) % 8
    until (mw_3 * 5 + 5) % 8 == 6
end
local mw_4 = mA_1 or lb
lW, DonationsGroup, ls, mF_1, my_3, lF, lx, connection, connection2, mh, ma, lg, mg, l4, k3 = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
lW = os.clock()
task.spawn(worker)
if (mF_1 or not mF_1) and (my_3 or mg) or my_3 and not lW and (my_3 and mF_1) or not ((mF_1 or not mF_1) and (my_3 or mg) or my_3 and not lW and (my_3 and mF_1)) then
else
end
local KickGroup = mx.Main:AddLeftGroupbox("踢出", "target")
KickGroup:AddToggle("AutoKick", { Text = "自动踢出", Default = false })
KickGroup:AddToggle("AutoCollect", { Text = "自动收集", Default = false })
KickGroup:AddDropdown("CollectPriority", { Text = "收集优先级", Values = { "Best", "Random" }, Default = "Best" })
local FarmGroup = mx.Main:AddLeftGroupbox("刷", "coins")
FarmGroup:AddToggle("AutoCollectCash", { Text = "自动收集现金", Default = false })
FarmGroup:AddToggle("AutoUpgradeTower", { Text = "自动升级塔层", Default = false })
FarmGroup:AddToggle("AutoRebirth", { Text = "自动重生", Default = false })
local ShopGroup = mx.Main:AddRightGroupbox("商店", "shopping-cart")
ShopGroup:AddToggle("AutoBuyWeights", { Text = "自动购买重量", Default = false })
ShopGroup:AddToggle("AutoEquipWeights", { Text = "自动装备重量", Default = false })
ShopGroup:AddToggle("Auto2x", { Text = "自动 2x", Default = false })
ShopGroup:AddToggle("AutoBuySpeed", { Text = "自动购买速度", Default = false })
MovementGroup:AddSlider("WalkSpeed", { Text = "移速数值", Default = 32, Min = 16, Max = 250, Rounding = 0 })
FlyGroup:AddSlider("FlySpeed", { Text = "飞行速度", Default = 60, Min = 10, Max = 400, Rounding = 0 })
mh = function(f5)
    pcall(function()
        GuiService:SetGameplayPausedNotificationEnabled(not f5)
    end)
    pcall(function()
        local RobloxNetworkPauseNotificati = CoreGui:FindFirstChild("RobloxNetworkPauseNotification")
        if RobloxNetworkPauseNotificati then
            RobloxNetworkPauseNotificati.Enabled = not f5
        end
    end)
    if not f5 then
        return
    end
    pcall(function()
        if sethiddenproperty then
            sethiddenproperty(le, "GameplayPaused", false)
        else
            le.GameplayPaused = false
        end
    end)
end
Toggles.AntiGameplayPause:OnChanged(fn526)
Toggles.Fly:OnChanged(fn434)
Toggles.WalkSpeedEnabled:OnChanged(fn20)
RunService.Stepped:Connect(onStepped)
UserInputService.JumpRequest:Connect(onJumpRequest)
ls = Workspace.CurrentCamera
RunService.RenderStepped:Connect(onRenderStepped)
local MenuGroup = mx.Settings:AddLeftGroupbox("菜单")
MenuGroup:AddLabel("菜单按键"):AddKeyPicker("MenuKeybind", { Default = "RightShift", NoUI = true, Text = "菜单按键" })
Library.ToggleKeybind = Options.MenuKeybind
MenuGroup:AddToggle("AntiAfk", { Text = "防挂机", Default = true })
MenuGroup:AddButton("卸载", onUnload)
sR_1_1:SetLibrary(Library)
sR_1_1:SetFolder("Jianke")
sR_1_1:SaveDefault("Evil Hello Kitty")
SaveManager:SetLibrary(Library)
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({ "MenuKeybind", "SaveManager_ImportSource" })
SaveManager:SetFolder("Jianke/FootballForBrainrots")
local my_4 = SaveManager:BuildConfigSection(mx.Settings)
ma = fn616
lg = fn61
mg = fn573
l4 = function(hi)
    local ru
    ru = nil
    local rv = type(hi) ~= "table" or type(hi.idx) ~= "string"
    local rz = if rv then 1 else 0
    local rx = 1574 * rz + 465 * (1 - rz)
    local ry = 297 * rz + 3326 * (1 - rz)
    if not ((rx * 2547 + ry * 778 + rx * ry) % 16777213 == 4707522) then
        rv = type(hi.type) ~= "string"
    end
    if not rv then
        rv = SaveManager.Ignore[hi.idx]
    end
    if rv then
        return false
    end
    ru = ma(hi.type, hi.idx)
    if not ru then
        return false
    end
    local rv_1 = pcall(function()
        if hi.type == "Input" then
            if type(hi.text) ~= "string" then
                return
            end
            ru:SetValue(hi.text)
        elseif hi.type == "ColorPicker" then
            ru:SetValueRGB(Color3.fromHex(hi.value), hi.transparency)
        elseif hi.type == "KeyPicker" then
            ru:SetValue({ hi.key, hi.mode, hi.modifiers })
            if hi.mode == "Toggle" and hi.toggled ~= nil then
                ru.Toggled = hi.toggled
                ru:Update()
            end
        else
            ru:SetValue(hi.value)
        end
    end)
    return rv_1
end
my_4:AddDivider()
sR_1_1:ApplyToTab(mx.Settings)
sR_1_1:LoadDefault()
SaveManager:LoadAutoloadConfig()
lF = tick()
lx = tick()
pcall(function()
    for i, v in ipairs(getconnections(le.Idled)) do
        local rX = v
        pcall(function()
            rX:Disable()
        end)
    end
end)
k3 = fn76
connection = UserInputService.InputBegan:Connect(onInputBegan)
connection2 = UserInputService.InputChanged:Connect(onInputChanged)
do
    mh(Toggles.AntiGameplayPause.Value)
    task.spawn(worker7)
    task.spawn(worker6)
    task.spawn(worker5)
    task.spawn(function()
        local sg = false
        repeat
            local sa
            if not Library.Unloaded then
                local sj = if lN("AutoBuyWeights") then 1 else 0
                if sj == 1 then
                    sa = false
                    pcall(function()
                        sa = l5()
                    end)
                    local sd = sa and 0.75 or 0.5
                    task.wait(sd)
                else
                    task.wait(0.4)
                end
            else
                sg = true
            end
        until sg
    end)
    task.spawn(worker4)
    task.spawn(function()
        local ss = false
        repeat
            local sm
            if not Library.Unloaded then
                if lN("AutoBuySpeed") then
                    sm = false
                    pcall(function()
                        sm = lY()
                    end)
                    local sp = sm and 0.6 or 0.5
                    task.wait(sp)
                else
                    task.wait(0.4)
                end
            else
                ss = true
            end
        until ss
    end)
    task.spawn(worker3)
    task.spawn(function()
        local sA = false
        repeat
            local su
            if not Library.Unloaded then
                if lN("AutoUpgradeTower") then
                    su = false
                    pcall(function()
                        su = lm()
                    end)
                    local sx = su and 0.8 or 0.6
                    task.wait(sx)
                else
                    task.wait(0.5)
                end
            else
                sA = true
            end
        until sA
    end)
    task.spawn(antiGameplayPauseLoop)
    task.spawn(worker2)
    Library:OnUnload(fn54)
end
