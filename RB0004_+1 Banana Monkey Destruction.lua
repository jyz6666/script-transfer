-- RB0004 +1 Banana Monkey Destruction 新模板转换版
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
	-- 哑对象兜底：未知方法返回哑对象，单个控件失败不阻断构建
	local function __BY_newDummy()
		local state = { value = false, callback = nil }
		local obj = {}
		local mt = {}
		mt.__index = function(_, k)
			if k == "Value" then return state.value end
			if k == "SetValue" then return function(_, v) state.value = v if state.callback then pcall(state.callback, v) end return obj end end
			if k == "OnChanged" then return function(a, b) state.callback = (type(b) == "function" and b) or (type(a) == "function" and a) or nil return obj end end
			return function(...) return obj end
		end
		mt.__newindex = function(t, k, v)
			if k == "Value" then state.value = v if state.callback then pcall(state.callback, v) end
			elseif k == "OnChanged" then state.callback = v
			else rawset(t, k, v) end
		end
		mt.__call = function() return obj end
		return setmetatable(obj, mt)
	end
	local __BY_Dummy = __BY_newDummy()
	local function __BY_fallback(t)
		return setmetatable(t, { __index = function() return function(...) return __BY_Dummy end end })
	end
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
		local old = idx and rawget(registry, idx) or nil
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
		if idx then rawset(registry, idx, elem) end
		return __BY_fallback(elem)
	end
	-- 已删玩家/信息分区的悬空引用兜底（默认关，不出 UI）
	for _, id in ipairs({ "Fly", "InfJump", "NoClip", "WalkSpeedEnabled", "InstantProximityPrompt" }) do newElement("Toggle", id, { Default = false }, nil)._stub = true end
	newElement("Toggle", "AntiGameplayPause", { Default = true }, nil)._stub = true
	newElement("Slider", "WalkSpeed", { Default = 32 }, nil)._stub = true
	newElement("Slider", "FlySpeed", { Default = 60 }, nil)._stub = true
	-- 缺失开关/选项自动哑对象：已删分区的 Toggles.X:OnChanged / .Value 不报错
	setmetatable(Toggles, { __index = function(_, k) local e = newElement("Toggle", k, { Default = false }, nil) e._stub = true return e end })
	setmetatable(Options, { __index = function(_, k) local e = newElement("Slider", k, { Default = 0 }, nil) e._stub = true return e end })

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
			local existing = idx and rawget(registry, idx) or nil
			if existing and not existing._stub and existing.Type == kind then return existing end
			local ok, elem = pcall(function()
				local e = newElement(kind, idx, opts, group)
				if group._filtered then e._stub = true end
				createReal(group, kind, idx, opts, e)
				return e
			end)
			if ok and elem then return elem end
			local stub = newElement(kind, idx, opts, group) stub._stub = true return stub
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
		return __BY_fallback(group)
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
		return __BY_fallback(tab)
	end

	local Library = { Toggles = Toggles, Options = Options, Unloaded = false, ToggleKeybind = nil, ScreenGui = { Destroy = function() end }, MainFrame = {} }
	function Library:CreateWindow(opts)
		if realWindow then return self._window end
		realWindow = __RealLib:CreateWindow({
			Name = "剑客",
			LoadingSubtitle = "+1 Banana Monkey Destruction",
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
		function window:SetGlow() return window end
		window = __BY_fallback(window)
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
	__BY_Library = __BY_fallback(Library)

	local ThemeManager = {}
	function ThemeManager:SetLibrary() end
	function ThemeManager:SetFolder() end
	function ThemeManager:SaveDefault() end
	function ThemeManager:LoadDefault() end
	function ThemeManager:ApplyToTab(tab)
		if settingsTab then pcall(function() settingsTab:CreateThemeManager({ Name = "主题", Side = "Right" }) end) end
	end
	__BY_ThemeManager = __BY_fallback(ThemeManager)

	local SaveManager = { Ignore = {} }
	function SaveManager:SetLibrary() end
	function SaveManager:SetFolder() end
	function SaveManager:IgnoreThemeSettings() end
	function SaveManager:SetIgnoreIndexes(list)
		if type(list) == "table" then for _, v in ipairs(list) do self.Ignore[v] = true end end
	end
	function SaveManager:BuildConfigSection(tab) return newGroupbox(newTab("Settings", ""), "Left", "账号", "settings") end
	function SaveManager:LoadAutoloadConfig() end
	__BY_SaveManager = __BY_fallback(SaveManager)

	-- 已删玩家分区的悬空组引用兜底（不出 UI）
	local dummyTab = newTab("Main", "")
	MovementGroup = newGroupbox(dummyTab, "Left", "移动", "layers")
	FlyGroup = newGroupbox(dummyTab, "Left", "飞行", "layers")
	UserGroup = newGroupbox(dummyTab, "Left", "账号", "layers")
	__BY_DummyTab = dummyTab
	__BY_DummyGroup = UserGroup
end
-- ===== 适配层结束，以下为原核心（中文版）=====
-- 清理删掉的 Discord 复制函数悬空引用兜底
local fn121 = function() end

-- 配置保存已删除：屏蔽文件读写 API，核心配置读写全部失效
local writefile, readfile, makefolder, delfile, delfolder, listfiles, isfolder, isfile = nil, nil, nil, nil, nil, nil, nil, nil


local gY
local gF
local g0
local gm
local g3
local UpgradesConfig
local g6
local gI
local ProgressionConfig
local LocalPlayer
local Toggles
local Upgrade_Buy
local onDescendantAdded
local gU
local gB
local gX
local gE
local g_
local gH
local g2
local gK
local go
local g5
local gN
local gr
local gQ
local Label
local gT
local connection
local gA
local Progression_Rebirth
local gD
local gG
local Lighting
local gn
local gJ
local gq
local gM
local DestructionConfig
local gt
local gP
local gw
local VirtualUser
local gz
local Destruction_Punch
local function fn24(bw)
    table.clear(g6)
    table.clear(g3)
    for i, child in bw:GetChildren() do
        gB(child)
    end
    gY = 0
end
local function autoRebirthLoop()
    while true do
        task.wait(2)
        if gF.Unloaded then
            break
        end
        if Toggles.AutoRebirth.Value then
            local Data = gM.Data
            if not ProgressionConfig.IsMaxRebirths(Data.Rebirths) then
                local j8 = ProgressionConfig.GetRebirthLevelRequired(Data.Rebirths)
                local j9 = ProgressionConfig.GetLevelInfo(Data.Bananas, ProgressionConfig.GetMaxLevel(Data.Rebirths))
                if j9 >= j8 then
                    Progression_Rebirth:FireServer()
                end
            end
        end
    end
end
local function fn43(bf)
    local il = bf ~= nil and bf:IsA("BasePart") and bf.CanQuery
    return il
end
local function autoPunchAuraLoop()
    while true do
        local jA = math.max(DestructionConfig.PunchCooldown, gr.PunchAuraDelay.Value)
        local wait = task.wait
        local jA_1 = Toggles.AutoPunchAura.Value and jA or 0.25
        wait(jA_1)
        if gF.Unloaded then
            break
        end
        if Toggles.AutoPunchAura.Value then
            local Character = LocalPlayer.Character
            local jB_1 = Character and Character:FindFirstChild("HumanoidRootPart")
            local jC_1 = Character
            if jC_1 then
                jC_1 = Character:FindFirstChildOfClass("Humanoid")
            end
            local jA_3 = jB_1
            local jB_2 = jC_1
            if jA_3 then
                jA_3 = jB_2
            end
            if jA_3 then
                jA_3 = jB_2.Health > 0
            end
            if jA_3 then
                jA_3 = ProgressionConfig.IsInMap(jB_1)
            end
            if jA_3 then
                Destruction_Punch:FireServer(DestructionConfig.PunchType.Ground, jB_1.Position)
            end
        end
    end
end
local function fn130(bM)
    local iJ = #g6
    while iJ > 0 do
        gY = gY % #g6 + 1
        local iK = g6[gY]
        local iL = iK and iK:IsDescendantOf(bM) and gK(iK)
        if iL then
            return iK
        end
        g0(iK)
        iJ -= 1
    end
    return nil
end
local function fn139(bo)
    local iq = g3[bo]
    if not iq then
        return
    end
    local ir = #g6
    local is = g6[ir]
    g6[iq] = is
    g6[ir] = nil
    g3[bo] = nil
    if is and is ~= bo then
        g3[is] = iq
    end
    if gY > #g6 then
        gY = 0
    end
end
local function fn141()
    local hT_1
    local hS_1
    if identifyexecutor then
        hT_1, hS_1 = identifyexecutor()
        local hU = hT_1 ~= ""
        local hV = type(hT_1) == "string" and hU
        if hV then
            local hU_1 = type(hS_1) == "string" and hS_1 ~= "" and hT_1 .. " " .. hS_1
            gU = hU_1 or hT_1
        end
    end
end
local function fn148(J, K, L)
    return string.format("<b>%s</b> %s %s", J, gJ("-", "#5a6070"), gJ(K, L))
end
local function fn159(bE)
    if gT then
        gT:Disconnect()
        gT = nil
    end
    if gQ then
        gQ:Disconnect()
        gQ = nil
    end
    gn = bE
    gw(bE)
    gT = bE.ChildAdded:Connect(gB)
    gQ = bE.ChildRemoved:Connect(g0)
end
local function antiAfkLoop()
    while true do
        task.wait(2)
        if gF.Unloaded then
            break
        end
        if Toggles.AntiAfk.Value then
            local jt = tick() - gm
            local ju = tick() - g5
            if jt >= 300 and ju >= 60 then
                pcall(gI)
            else
                if jt < 300 and ju >= 300 then
                    pcall(gI)
                end
            end
        end
    end
end
local function onUnload()
    gF:Unload()
end
local function fn215()
    gt:Disconnect()
    connection:Disconnect()
    print("+1 Banana Monkey Destruction unloaded")
end
local function fn221(G, H)
    return string.format('<font color="%s">%s</font>', H, G)
end
local function onInputBegan()
    gm = tick()
end
local function worker()
    local h2_1
    while true do
        task.wait(1)
        if gF.Unloaded then
            break
        end
        local h1 = math.floor(os.clock() - gP)
        if h1 < 60 then
            h2_1 = h1 .. "s"
        elseif h1 < 3600 then
            h2_1 = string.format("%dm %ds", h1 // 60, h1 % 60)
        else
            h2_1 = string.format("%dh %dm", h1 // 3600, h1 % 3600 // 60)
        end
        Label:SetText(gA("会话时长", h2_1, gX))
    end
end
local function fn345()
    local Character = LocalPlayer.Character
    local ij = Character and Character:FindFirstChild("HumanoidRootPart")
    return ij
end
local function autoBuyUpgradesLoop()
    while true do
        task.wait(1)
        if gF.Unloaded then
            break
        end
        if Toggles.AutoBuyUpgrades.Value then
            local Data = gM.Data
            local jU = g2[gr.UpgradePriority.Value]
            local jV = false
            if jU then
                local jW = Data.Upgrades[jU]
                local jX = Data.Rebirths >= UpgradesConfig[jU].RebirthsRequired and jW < UpgradesConfig.GetLevelCap(jU)
                if jX then
                    local jX_1 = UpgradesConfig.GetCost(jU, jW)
                    jV = jX_1 ~= math.huge
                    if jV and Data.Cash >= jX_1 then
                        Upgrade_Buy:FireServer(jU)
                    end
                end
            end
            if not jV then
                for k, v in UpgradesConfig.Order do
                    local jU_1 = Data.Upgrades[v]
                    local jV_1 = Data.Rebirths >= UpgradesConfig[v].RebirthsRequired and jU_1 < UpgradesConfig.GetLevelCap(v)
                    if jV_1 then
                        local jV_2 = UpgradesConfig.GetCost(v, jU_1)
                        if jV_2 ~= math.huge and Data.Cash >= jV_2 then
                            Upgrade_Buy:FireServer(v)
                        end
                    end
                end
            end
        end
    end
end
local function fn500()
    g_()
    if gT then
        gT:Disconnect()
    end
    if gQ then
        gQ:Disconnect()
    end
end
local function onInputChanged(aW)
    local UserInputType = aW.UserInputType
    if UserInputType == Enum.UserInputType.MouseMovement or UserInputType == Enum.UserInputType.Gamepad1 then
        gm = tick()
    end
end
local function fn565()
    go(Toggles.FpsBoost.Value)
end
local function fn566(cy)
    g_()
    if not cy then
        return
    end
    local Rendering = settings().Rendering
    gz(Rendering, "QualityLevel", Enum.QualityLevel.Level01)
    gz(Lighting, "GlobalShadows", false)
    gz(Lighting, "EnvironmentDiffuseScale", 0)
    gz(Lighting, "EnvironmentSpecularScale", 0)
    local Terrain = workspace.Terrain
    gz(Terrain, "Decoration", false)
    gz(Terrain, "WaterWaveSize", 0)
    gz(Terrain, "WaterWaveSpeed", 0)
    gz(Terrain, "WaterReflectance", 0)
    for i, descendant in workspace:GetDescendants() do
        onDescendantAdded(descendant)
    end
    for i, descendant in Lighting:GetDescendants() do
        onDescendantAdded(descendant)
    end
    gG = game.DescendantAdded:Connect(onDescendantAdded)
end
local function fn569(bi)
    local io = g3[bi] or not gK(bi)
    if io then
        return
    end
    table.insert(g6, bi)
    g3[bi] = #g6
end
local function fn572(bV, bW, bX)
    local iN = bX.Size * 0.5
    local CFrame2 = bX.CFrame
    local iP = math.abs(CFrame2.RightVector.Y) * iN.X + math.abs(CFrame2.UpVector.Y) * iN.Y + math.abs(CFrame2.LookVector.Y) * iN.Z
    local iN_1 = bW.HipHeight + bV.Size.Y * 0.5 + 0.5
    local iO_1 = Vector3.new(bX.Position.X, bX.Position.Y + iP + iN_1, bX.Position.Z)
    local iN_2 = Vector3.new(bV.CFrame.LookVector.X, 0, bV.CFrame.LookVector.Z)
    if iN_2.Magnitude < 0.001 then
        return CFrame.new(iO_1)
    end
    return CFrame.lookAt(iO_1, iO_1 + iN_2.Unit)
end
local function fn575()
    if not workspace.CurrentCamera then
        return
    end
    VirtualUser:Button2Down(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
    task.wait(0.1)
    VirtualUser:Button2Up(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
    g5 = tick()
end
local function fn595(cj)
    if cj:IsA("BasePart") then
        gz(cj, "CastShadow", false)
        gz(cj, "Reflectance", 0)
    else
        local iY = (cj:IsA("Decal"))
        local i1 = if iY then 1 else 0
        local i_ = 1009 * i1 + 2167 * (1 - i1)
        local i0 = 2339 * i1 + 2111 * (1 - i1)
        if not ((i_ * 1270 + i0 * 1513 + i_ * i0) % 16777213 == 7180388) then
            iY = cj:IsA("Texture")
        end
        if iY then
            gz(cj, "Transparency", 1)
        else
            local iY_1 = (cj:IsA("ParticleEmitter"))
            local i1_1 = if iY_1 then 1 else 0
            local i__1 = 386 * i1_1 + 1338 * (1 - i1_1)
            local i0_1 = 423 * i1_1 + 606 * (1 - i1_1)
            if not ((i__1 * 3436 + i0_1 * 2900 + i__1 * i0_1) % 16777213 == 2716274) then
                iY_1 = cj:IsA("Trail")
            end
            if not iY_1 then
                iY_1 = cj:IsA("Beam")
            end
            if not iY_1 then
                iY_1 = cj:IsA("Smoke")
            end
            if not iY_1 then
                iY_1 = cj:IsA("Fire")
            end
            if not iY_1 then
                iY_1 = cj:IsA("Sparkles")
            end
            if not iY_1 then
                iY_1 = cj:IsA("PostEffect")
            end
            if iY_1 then
                gz(cj, "Enabled", false)
            elseif cj:IsA("Atmosphere") then
                gz(cj, "Density", 0)
            end
        end
    end
end
local function autoGoMapLoop()
    while true do
        task.wait(1)
        if gF.Unloaded then
            break
        end
        if Toggles.AutoGoMap.Value then
            local jx = gD()
            local jy = jx and not ProgressionConfig.IsInMap(jx)
            if jy then
                jx.CFrame = CFrame.new(0, 10, 0)
            end
        end
    end
end
local function onCopyJoinScript_JobID()
    local h_ = string.format('game:GetService("TeleportService"):TeleportToPlaceInstance(%d, "%s", game:GetService("Players").LocalPlayer)', game.PlaceId, gq)
    if setclipboard then
        setclipboard(h_)
    elseif toclipboard then
        toclipboard(h_)
    end
    gF:Notify("加入脚本已复制到剪贴板")
end
gm = nil
gn = nil
go = nil
UpgradesConfig = nil
gq = nil
gr = nil
ProgressionConfig = nil
gt = nil
Label = nil
Toggles = nil
gw = nil
onDescendantAdded = nil
gz = nil
gA = nil
gB = nil
gD = nil
gE = nil
gF = nil
gG = nil
gH = nil
gI = nil
gJ = nil
gK = nil
gM = nil
gN = nil
LocalPlayer = nil
gP = nil
gQ = nil
Upgrade_Buy = nil
VirtualUser = nil
gT = nil
gU = nil
Destruction_Punch = nil
connection = nil
gX = nil
gY = nil
Progression_Rebirth = nil
g_ = nil
g0 = nil
Lighting = nil
g2 = nil
g3 = nil
g5 = nil
g6 = nil
DestructionConfig = nil
local gx, gC, gL, g4
local ScriptsGroup
local FeaturesGroup
local SocialsGroup
local JiankeGroup
local FaqGroup
local AutoGoMapGroup
local AutoPunchAuraGroup
local hm_1
local hb_1, hb_6
local Modules, MenuGroup
Lighting, VirtualUser, LocalPlayer, gH, gE, Modules, ProgressionConfig, UpgradesConfig, DestructionConfig, Progression_Rebirth, Destruction_Punch, Upgrade_Buy, gM, hb_1, gF, Toggles, gr, g2 = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
local Players = game:GetService("Players")
local he = game:GetService("ReplicatedStorage")
Lighting = game:GetService("Lighting")
local hj = game:GetService("UserInputService")
VirtualUser = game:GetService("VirtualUser")
LocalPlayer = Players.LocalPlayer
local hi = "+1 Banana Monkey Destruction"
gE = "https://rscripts.net/@Jianke"
local Events = he:WaitForChild("Shared"):WaitForChild("Events")
local ha_1
if (gr or hb_1 or hb_1 and gr) and (not UpgradesConfig or not UpgradesConfig or not hb_1 and gr) and (UpgradesConfig and hb_1 and (hb_1 or UpgradesConfig) or (Toggles or not gr or (not hb_1 or not gr))) or not ((gr or hb_1 or hb_1 and gr) and (not UpgradesConfig or not UpgradesConfig or not hb_1 and gr) and (UpgradesConfig and hb_1 and (hb_1 or UpgradesConfig) or (Toggles or not gr or (not hb_1 or not gr)))) then
    Modules = he.Shared.Modules
else
    he = Modules.Shared.Modules
end
ProgressionConfig = require(Modules.Config.ProgressionConfig)
UpgradesConfig = require(Modules.Config.UpgradesConfig)
DestructionConfig = require(Modules.Config.DestructionConfig)
local DataController = require(he.Client.Modules.Main.DataController)
Progression_Rebirth = Events:WaitForChild("Progression_Rebirth")
Destruction_Punch = Events:WaitForChild("Destruction_Punch")
Upgrade_Buy = Events:WaitForChild("Upgrade_Buy")
gM = DataController.GetReplica()
gF = __BY_Library
local hh = __BY_ThemeManager
local SaveManager = __BY_SaveManager
Toggles = gF.Toggles
gr = gF.Options
local hf = "Game Order"
local hk = { "Game Order" }
g2 = {}
for k, v in UpgradesConfig.Order do
    local g8_1 = v:gsub("(%l)(%u)", "%1 %2")
    table.insert(hk, g8_1)
    g2[g8_1] = v
end
gX, gJ, gA, gN = nil, nil, nil, nil
gJ = fn221
gA = fn148
local hc = "#7fd47f"
local AutoBuyUpgradesGroup
local hl = "#6ec1ff"
gX = "#e8a34d"
local he_1 = "#8b93a3"
gN = fn121
local Window = gF:CreateWindow({
    Title = "剑客",
    Footer = { { Text = gH, Copyable = true }, "|", hi },
    Icon = 12645376577,
    NotifySide = "Right",
    ShowCustomCursor = false,
    CornerRadius = 10
})
local hd_1 = {
    Main = Window:AddTab("主页", "target"),
    Settings = Window:AddTab("设置", "settings")
}
gU, hm_1, Label, gq, ha_1 = nil, nil, nil, nil, nil
local g8_2 = 11
repeat
    local hb_3 = (g8_2 * 2 + 0) % 3 + 1
    if hb_3 <= 2 then
        if hb_3 <= 1 then
            if g8_2 * 75296743 + 8 + 2 >= g8_2 * 75296743 + 8 + 2 + 6 then
                gq = #ha_1 > 18
            else
                ha_1 = #gq > 18
            end
            g8_2 = (g8_2 + 11) % 24
        else
            if (g8_2 * 3 + 3) * 17 % 4 == ((g8_2 * 3 + 3) * 17 + 4) % 4 then
                gU = "Unknown"
                pcall(fn141)
                hm_1 = __BY_DummyGroup
                Label = __BY_DummyGroup:AddLabel("会话时长")
            else
                pcall(fn141)
                hd_1 = __BY_DummyTab:AddLeftGroupbox("账号", "circle-user")
                hd_1:AddLabel(LocalPlayer("用户", gA.Name, gJ), true)
                hd_1:AddLabel(LocalPlayer("状态", "免密钥", gJ), true)
                hd_1:AddLabel(LocalPlayer("执行器", "未知", gJ), true)
                gX = __BY_DummyTab:AddLeftGroupbox("游戏信息", "gamepad-2")
                gX:AddLabel(hl(gU .. " [" .. tostring(game.PlaceId) .. "]", Label), true)
                gX:AddLabel(LocalPlayer("地点 ID", tostring(game.PlaceId), Label), true)
                hm_1 = gX:AddLabel(LocalPlayer("会话时长", "0s", hc), true)
            end
            g8_2 = (g8_2 + 8) % 24
        end
    else
        local hb_4 = { "zxkbjyv", "huprtztyfvz", "qdfpgnqwbal", "inijzfofb", "tdt", "seajx", "mumhx" }
        local kB = g8_2
        local hn_1 = hb_4[kB % 7 + 1]
        if hn_1:len() <= hn_1:gsub("(.)", "%1%1", kB % 3 % 2 + 1):len() then
            gq = tostring(game.JobId)
        else
            hm_1 = tostring(game.JobId)
        end
        g8_2 = (g8_2 + 23) % 24
    end
until (g8_2 * 7 + 19) % 24 == 6
if ha_1 then
    local g8_3 = 2
    repeat
        local g9_4 = (vector.create((g8_3 * 1 + 3) % 11 + 1, (g8_3 * 2 + 13) % 13 + 1, (g8_3 * 10 + 12) % 17 + 1))
        local hb_5 = (vector.create((g8_3 * 3 + 3) % 11 + 1, (g8_3 * 1 + 13) % 13 + 1, (g8_3 * 6 + 1) % 17 + 1))
        local hc_1 = (vector.create((g8_3 * 2 + 3) % 11 + 1, (g8_3 * 3 + 7) % 13 + 1, (g8_3 * 2 + 12) % 17 + 1))
        local hn_2 = (vector.create((g8_3 * 3 + 2) % 5 + 1, (g8_3 * 4 + 3) % 7 + 1, (g8_3 * 4 + 3) % 9 + 1))
        if vector.dot(vector.cross(g9_4, (vector.cross(hb_5, hc_1))), hn_2) == vector.dot(hb_5 * vector.dot(g9_4, hc_1) - hc_1 * vector.dot(g9_4, hb_5), hn_2) then
            ha_1 = string.sub(gq, 1, 18) .. "..."
        else
            gq = string.sub(ha_1, 1, 18) .. "..."
        end
        g8_3 = (g8_3 + 5) % 8
    until (g8_3 * 7 + 3) % 8 == 4
end
local g8_4 = ha_1 or gq
gP, ScriptsGroup, FeaturesGroup, SocialsGroup, JiankeGroup, FaqGroup, AutoGoMapGroup, AutoPunchAuraGroup, AutoBuyUpgradesGroup, hb_6, MenuGroup, gm, g5, gt, connection, gn, g6, g3, gY, gT, gQ, gG, gC, gI, gD, gK, gB, g0, gw, gL, g4, gx, gz, onDescendantAdded, g_, go = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
local ha_2 = 134
repeat
    local hw = (ha_2 * 3 + 11) % 20 + 1
    if hw <= 10 then
        if hw <= 5 then
            if hw <= 3 then
                if hw <= 2 then
                    if hw <= 1 then
                        local hx_1 = (vector.create((ha_2 * 5 + 4) % 11 + 1, (ha_2 * 6 + 13) % 13 + 1, (ha_2 * 4 + 13) % 17 + 1))
                        local hy_1 = (vector.create((ha_2 * 1 + 4) % 11 + 1, (ha_2 * 8 + 7) % 13 + 1, (ha_2 * 14 + 1) % 17 + 1))
                        local hz_1 = (vector.create((ha_2 * 4 + 4) % 11 + 1, (ha_2 * 9 + 3) % 13 + 1, (ha_2 * 2 + 1) % 17 + 1))
                        if vector.dot(vector.cross(hx_1, hy_1), hz_1) == vector.dot(vector.cross(hy_1, hz_1), hx_1) + 4 then
                            AutoPunchAuraGroup:AddToggle("AutoGoMap", { Text = "自动前往地图", Default = false })
                            hd_1 = AutoGoMapGroup.Main:AddLeftGroupbox("自动出拳光环", "hand")
                        else
                            AutoGoMapGroup:AddToggle("AutoGoMap", { Text = "自动前往地图", Default = false })
                            AutoPunchAuraGroup = hd_1.Main:AddLeftGroupbox("自动出拳光环", "hand")
                        end
                        ha_2 = (ha_2 + 47) % 160
                    else
                        local hx_2 = (vector.create((ha_2 * 6 + 6) % 11 + 1, (ha_2 * 8 + 4) % 13 + 1, (ha_2 * 13 + 10) % 17 + 1))
                        local hy_2 = (vector.create((ha_2 * 6 + 8) % 11 + 1, (ha_2 * 7 + 13) % 13 + 1, (ha_2 * 6 + 15) % 17 + 1))
                        local ky = vector.cross(hx_2, hy_2)
                        local kz = vector.dot(hx_2, hy_2)
                        if vector.dot(ky, ky) + kz * kz == vector.dot(hx_2, hx_2) * vector.dot(hy_2, hy_2) then
                            AutoPunchAuraGroup:AddToggle("AutoPunchAura", { Text = "自动出拳光环", Default = false })
                            AutoPunchAuraGroup:AddSlider("PunchAuraDelay", { Text = "出拳延迟", Default = 0.01, Min = 0.01, Max = 1, Rounding = 2 })
                            AutoPunchAuraGroup:AddToggle("AutoGoPunchable", { Text = "自动前往可击打区域", Default = false })
                            AutoPunchAuraGroup:AddSlider("PunchableTeleportDelay", { Text = "传送延迟", Default = 0.06, Min = 0.03, Max = 0.5, Rounding = 2 })
                            AutoBuyUpgradesGroup = hd_1.Main:AddRightGroupbox("自动购买升级", "arrow-up-circle")
                        else
                            AutoBuyUpgradesGroup:AddToggle("AutoPunchAura", { Text = "自动出拳光环", Default = false })
                            AutoBuyUpgradesGroup:AddSlider("PunchAuraDelay", { Text = "出拳延迟", Min = 0.01, Max = 1, Rounding = 2, Default = 0.01 })
                            AutoBuyUpgradesGroup:AddToggle("AutoGoPunchable", { Text = "自动前往可击打区域", Default = false })
                            AutoBuyUpgradesGroup:AddSlider("PunchableTeleportDelay", { Max = 0.5, Rounding = 2, Min = 0.03, Default = 0.06, Text = "传送延迟" })
                            hd_1 = AutoPunchAuraGroup.Main:AddRightGroupbox("自动购买升级", "arrow-up-circle")
                        end
                        ha_2 = (ha_2 + 127) % 160
                    end
                else
                    local hx_3 = {
                        "ghsyggj",
                        "jijfyzerp",
                        "kyjrm",
                        "addpnynhwnf",
                        "xybqx",
                        "zrsga",
                        "qwt",
                        "pdmnjg",
                        "ncbfdbagijj",
                        "tlxgjyeuv",
                        "emsdiqrz",
                        "hvvfgl"
                    }
                    local kI = ha_2
                    local hy_3 = hx_3[kI % 12 + 1]
                    if hy_3:len() >= hy_3:gsub("(.)", "%1%1", kI % 3 % 2 + 1):len() then
                        hb_6:AddToggle("AutoBuyUpgrades", { Text = "自动购买升级", Default = false })
                        hb_6:AddDropdown("UpgradePriority", { Default = hk, Text = "升级优先级", Values = AutoBuyUpgradesGroup })
                        hd_1 = __BY_DummyTab:AddRightGroupbox("自动重生", "rotate-ccw")
                    else
                        AutoBuyUpgradesGroup:AddToggle("AutoBuyUpgrades", { Text = "自动购买升级", Default = false })
                        AutoBuyUpgradesGroup:AddDropdown("UpgradePriority", { Text = "升级优先级", Values = hk, Default = hf })
                        hb_6 = hd_1.Main:AddRightGroupbox("自动重生", "rotate-ccw")
                    end
                    ha_2 = (ha_2 + 107) % 160
                end
            elseif hw <= 4 then
                local hx_4 = (vector.create((ha_2 * 3 + 2) % 11 + 1, (ha_2 * 2 + 7) % 13 + 1, (ha_2 * 4 + 10) % 17 + 1))
                local hy_4 = (vector.create((ha_2 * 6 + 6) % 11 + 1, (ha_2 * 2 + 13) % 13 + 1, (ha_2 * 8 + 15) % 17 + 1))
                local hz_2 = (vector.create((ha_2 * 7 + 2) % 11 + 1, (ha_2 * 2 + 11) % 13 + 1, (ha_2 * 13 + 2) % 17 + 1))
                local hA_1 = (vector.create((ha_2 * 2 + 8) % 11 + 1, (ha_2 * 7 + 4) % 13 + 1, (ha_2 * 13 + 2) % 17 + 1))
                if vector.dot(vector.cross(hx_4, hy_4), (vector.cross(hz_2, hA_1))) == vector.dot(hx_4, hz_2) * vector.dot(hy_4, hA_1) - vector.dot(hx_4, hA_1) * vector.dot(hy_4, hz_2) + 1 then
                    hd_1:AddToggle("AutoRebirth", { Text = "自动重生", Default = false })
                    hb_6 = MenuGroup.Settings:AddLeftGroupbox("菜单")
                else
                    hb_6:AddToggle("AutoRebirth", { Text = "自动重生", Default = false })
                    MenuGroup = hd_1.Settings:AddLeftGroupbox("菜单")
                end
                ha_2 = (ha_2 + 87) % 160
            else
                local kx = bit32.rrotate(bit32.bxor(bit32.lrotate(ha_2, 27), string.byte(tostring(gT))), 16)
                if bit32.bxor(bit32.bxor(bit32.bxor(bit32.bxor(bit32.band(kx, 1273591959), 1306036670), (bit32.bxor(bit32.band(kx, 3021375336), 4288302498))), 1306036670), 4288302498) == kx then
                    MenuGroup:AddLabel("菜单按键"):AddKeyPicker("MenuKeybind", { Default = "RightShift", NoUI = true, Text = "菜单按键" })
                    gF.ToggleKeybind = gr.MenuKeybind
                    gm = tick()
                    g5 = tick()
                    pcall(function()
                        for i, v in ipairs(getconnections(LocalPlayer.Idled)) do
                            local ib = v
                            pcall(function()
                                ib:Disable()
                            end)
                        end
                    end)
                    gI = fn575
                    gt = hj.InputBegan:Connect(onInputBegan)
                    connection = hj.InputChanged:Connect(onInputChanged)
                else
                    gm:AddLabel("菜单按键"):AddKeyPicker("MenuKeybind", { NoUI = true, Default = "RightShift", Text = "菜单按键" })
                    connection.ToggleKeybind = g5.MenuKeybind
                    hj = tick()
                    gt = tick()
                    pcall(function()
                        for i, v in ipairs(getconnections(LocalPlayer.Idled)) do
                            local ib = v
                            pcall(function()
                                ib:Disable()
                            end)
                        end
                    end)
                    gr = fn575
                    gI = MenuGroup.InputBegan:Connect(onInputBegan)
                    gF = MenuGroup.InputChanged:Connect(onInputChanged)
                end
                ha_2 = (ha_2 + 27) % 160
            end
        elseif hw <= 8 then
            if hw <= 7 then
                if hw <= 6 then
                    local hx_5 = { "qzwr", "ftpxnn", "wawbzrcfzg", "hxj", "kygpluphhjx", "ibwx", "kxdbvaf" }
                    local kF = ha_2
                    local hy_5 = hx_5[kF % 7 + 1]
                    if hy_5:len() >= hy_5:gsub("(.)", "%1%1", kF % 3 % 2 + 1):len() then
                        SaveManager:AddToggle("AntiAfk", { Text = "防挂机", Default = true })
                        hh = gF.Settings:AddRightGroupbox("性能", "gauge")
                        hh:AddToggle("FpsBoost", { Text = "FPS 加速", Default = false })
                        SaveManager:AddButton("卸载", onUnload)
                        MenuGroup:SetLibrary(gD)
                        MenuGroup:SetFolder("Jianke")
                        MenuGroup:SaveDefault("Monochrome")
                        hd_1:SetLibrary(gD)
                        hd_1:IgnoreThemeSettings()
                        hd_1:SetIgnoreIndexes({ "MenuKeybind" })
                        hd_1:SetFolder("Jianke/BananaMonkeyDestruction")
                        hd_1:BuildConfigSection(gF.Settings)
                        MenuGroup:ApplyToTab(gF.Settings)
                        MenuGroup:LoadDefault()
                        hd_1:LoadAutoloadConfig()
                        gD:OnUnload(fn215)
                    else
                        MenuGroup:AddToggle("AntiAfk", { Text = "防挂机", Default = true })
                        local PerformanceGroup = hd_1.Settings:AddRightGroupbox("性能", "gauge")
                        PerformanceGroup:AddToggle("FpsBoost", { Text = "FPS 加速", Default = false })
                        MenuGroup:AddButton("卸载", onUnload)
                        hh:SetLibrary(gF)
                        hh:SetFolder("Jianke")
                        hh:SaveDefault("Monochrome")
                        SaveManager:SetLibrary(gF)
                        SaveManager:IgnoreThemeSettings()
                        SaveManager:SetIgnoreIndexes({ "MenuKeybind" })
                        SaveManager:SetFolder("Jianke/BananaMonkeyDestruction")
                        SaveManager:BuildConfigSection(hd_1.Settings)
                        hh:ApplyToTab(hd_1.Settings)
                        hh:LoadDefault()
                        SaveManager:LoadAutoloadConfig()
                        gF:OnUnload(fn215)
                        gD = fn345
                    end
                    ha_2 = (ha_2 + 7) % 160
                else
                    local hx_6 = {
                        "bzg",
                        "agwyyl",
                        "bflugehhdv",
                        "sglmijbo",
                        "wqrwsnoop",
                        "uea",
                        "fhgubwrr",
                        "tdhtlxoijm",
                        "way",
                        "ptimrjg",
                        "xhihohif",
                        "ynfptvx",
                        "ruzgkrdblbtu",
                        "zcikuhy",
                        "uihwi"
                    }
                    if hx_6[(ha_2 * 1 + 44) % 15 + 1] <= hx_6[(ha_2 * 1 + 44) % 15 + 1] then
                        gn = nil
                        g6 = {}
                        g3 = {}
                        gY = 0
                        gT = nil
                    else
                        gY = nil
                        gn = {}
                        gT = {}
                        g3 = 0
                        g6 = nil
                    end
                    ha_2 = (ha_2 + 7) % 160
                end
            else
                if ha_2 * 105568791 + 4 + 2 <= ha_2 * 105568791 + 4 + 2 + 1 then
                    gQ = nil
                    gK = fn43
                    gB = fn569
                    g0 = fn139
                    gw = fn24
                else
                    g0 = nil
                    gw = fn43
                    gK = fn569
                    gQ = fn139
                    gB = fn24
                end
                ha_2 = (ha_2 + 67) % 160
            end
        elseif hw <= 9 then
            local hx_7 = {
                "rxszspz",
                "jcxtvwomtx",
                "ivcvzqevjn",
                "xynbazvr",
                "etocuib",
                "uukcaomfw",
                "mnrjus",
                "argf",
                "bzpda",
                "dxghrhyc",
                "mruexmja"
            }
            local kP = ha_2
            local hy_6 = hx_7[kP % 11 + 1]
            if hy_6:len() <= hy_6:gsub("(.)", "%1%1", kP % 3 % 2 + 1):len() then
                gL = fn159
                g4 = fn130
                gx = fn572
            else
                gx = fn159
                gL = fn130
                g4 = fn572
            end
            ha_2 = (ha_2 + 27) % 160
        else
            local hx_8 = (vector.create((ha_2 * 1 + 4) % 11 + 1, (ha_2 * 5 + 3) % 13 + 1, (ha_2 * 13 + 2) % 17 + 1))
            local hy_7 = (vector.create((ha_2 * 4 + 2) % 11 + 1, (ha_2 * 7 + 13) % 13 + 1, (ha_2 * 10 + 4) % 17 + 1))
            local hz_3 = (vector.create((ha_2 * 2 + 3) % 11 + 1, (ha_2 * 1 + 10) % 13 + 1, (ha_2 * 3 + 11) % 17 + 1))
            local hA_2 = (vector.create((ha_2 * 1 + 2) % 11 + 1, (ha_2 * 6 + 8) % 13 + 1, (ha_2 * 11 + 4) % 17 + 1))
            if vector.dot(vector.cross(hx_8, hy_7), (vector.cross(hz_3, hA_2))) == vector.dot(hx_8, hz_3) * vector.dot(hy_7, hA_2) - vector.dot(hx_8, hA_2) * vector.dot(hy_7, hz_3) then
                gG = nil
                gC = setmetatable({}, { __mode = "k" })
                gz = function(b6, b7, b8)
                    local iT_2
                    local iS_2
                    local iR = gC[b6]
                    if not iR then
                        iR = {}
                        gC[b6] = iR
                    end
                    if iR[b7] == nil then
                        iS_2, iT_2 = pcall(function()
                            return b6[b7]
                        end)
                        if not iS_2 then
                            return
                        end
                        iR[b7] = iT_2
                    end
                    pcall(function()
                        b6[b7] = b8
                    end)
                end
                onDescendantAdded = fn595
            else
                gz = nil
                gG = setmetatable({}, { __mode = "k" })
                onDescendantAdded = function(b6, b7, b8)
                    local iT_1
                    local iS_1
                    local iR = gC[b6]
                    if not iR then
                        iR = {}
                        gC[b6] = iR
                    end
                    if iR[b7] == nil then
                        iS_1, iT_1 = pcall(function()
                            return b6[b7]
                        end)
                        if not iS_1 then
                            return
                        end
                        iR[b7] = iT_1
                    end
                    pcall(function()
                        b6[b7] = b8
                    end)
                end
                gC = fn595
            end
            ha_2 = (ha_2 + 7) % 160
        end
    elseif hw <= 15 then
        if hw <= 13 then
            if hw <= 12 then
                if hw <= 11 then
                    if (ha_2 * 3 + 3) * 5 % 4 == ((ha_2 * 3 + 3) * 5 + 11) % 4 then
                        gw = function()
                            if gG then
                                gG:Disconnect()
                                gG = nil
                            end
                            for k, v in gC do
                                local i6 = k
                                for k, v in v do
                                    local jc = k
                                    local je = v
                                    pcall(function()
                                        i6[jc] = je
                                    end)
                                end
                            end
                            table.clear(gC)
                        end
                    else
                        g_ = function()
                            if gG then
                                gG:Disconnect()
                                gG = nil
                            end
                            for k, v in gC do
                                local i6 = k
                                for k, v in v do
                                    local jc = k
                                    local je = v
                                    pcall(function()
                                        i6[jc] = je
                                    end)
                                end
                            end
                            table.clear(gC)
                        end
                    end
                    ha_2 = (ha_2 + 47) % 160
                else
                    local kR = bit32.rrotate(bit32.bxor(bit32.lrotate(ha_2, 3), string.byte(tostring(gC))), 17)
                    if bit32.bxor(bit32.bxor(bit32.bxor(bit32.bxor(bit32.band(kR, 405072783), 113481678), (bit32.bxor(bit32.band(kR, 3889894512), 1598101293))), 113481678), 1598101293) ~= kR then
                        gw = fn566
                    else
                        go = fn566
                    end
                    ha_2 = (ha_2 + 7) % 160
                end
            else
                local hx_9 = {
                    "mptazcrtdrg",
                    "vkscbi",
                    "ipugiitqpvsk",
                    "sipkijfqeoks",
                    "wqwnoyy",
                    "nqnzaap",
                    "rxvupzm",
                    "myjeun",
                    "nsc",
                    "ncdppa",
                    "trbfivfq",
                    "ysmgqvrhlzur",
                    "vwavwy",
                    "szeuzungy"
                }
                if hx_9[(ha_2 * 58 + 11) % 14 + 1] <= hx_9[(ha_2 * 58 + 11) % 14 + 1] then
                    Toggles.FpsBoost:OnChanged(fn565)
                else
                    Toggles.FpsBoost:OnChanged(fn565)
                end
                ha_2 = (ha_2 + 7) % 160
            end
        elseif hw <= 14 then
            if (ha_2 * 2 + 7) * 10 % 3 == ((ha_2 * 2 + 7) * 10 + 5) % 3 then
                gP = hm_1
                he_1:AddLabel(g8_4("服务器", gP, gA), true)
                he_1:AddButton({ Text = "复制加入脚本（Job ID）", Func = onCopyJoinScript_JobID })
                os.clock()
            else
                hm_1:AddLabel(gA("服务器", g8_4, he_1), true)
                hm_1:AddButton({ Text = "复制加入脚本（Job ID）", Func = onCopyJoinScript_JobID })
                gP = os.clock()
            end
            ha_2 = (ha_2 + 47) % 160
        else
            if ha_2 * 23261707 + 2 + 7 <= ha_2 * 23261707 + 2 + 7 + 1 then
                task.spawn(worker)
            else
                task.spawn(worker)
            end
            ha_2 = (ha_2 + 87) % 160
        end
    elseif hw <= 18 then
        if hw <= 17 then
            if hw <= 16 then
                local hx_10 = { "evycqqksxq", "ffrlubddmjc", "aaihio", "zlbe", "voifl", "jxvjv", "lsbunkkw", "uyqp" }
                local kK = ha_2
                local hy_8 = hx_10[kK % 8 + 1]
                if hy_8:len() <= hy_8:reverse():rep(kK % 3 + 2):len() then
                else
                    he_1:AddLabel(FeaturesGroup("本中心包含", ScriptsGroup), true)
                    he_1:AddLabel(FeaturesGroup(hl, hi), true)
                end
                ha_2 = (ha_2 + 27) % 160
            else
                local hx_11 = (vector.create((ha_2 * 1 + 7) % 11 + 1, (ha_2 * 3 + 7) % 13 + 1, (ha_2 * 5 + 2) % 17 + 1))
                local hy_9 = (vector.create((ha_2 * 3 + 1) % 11 + 1, (ha_2 * 4 + 8) % 13 + 1, (ha_2 * 15 + 5) % 17 + 1))
                local hz_4 = (vector.create((ha_2 * 1 + 8) % 11 + 1, (ha_2 * 2 + 10) % 13 + 1, (ha_2 * 15 + 12) % 17 + 1))
                if vector.dot(vector.cross(hx_11, hy_9), hz_4) == vector.dot(vector.cross(hy_9, hz_4), hx_11) then
                else
                    gX:AddLabel(FeaturesGroup("自动前往地图", SocialsGroup), true)
                    gX:AddLabel(FeaturesGroup("自动前往可击打区域", SocialsGroup), true)
                    gX:AddLabel(FeaturesGroup("自动出拳光环", hl), true)
                    gX:AddLabel(FeaturesGroup("自动购买升级", SocialsGroup), true)
                    gX:AddLabel(FeaturesGroup("自动重生", hl), true)
                end
                ha_2 = (ha_2 + 67) % 160
            end
        else
            if ha_2 * 76137029 + 6 + 2 <= ha_2 * 76137029 + 6 + 2 + 5 then
            else
            end
            ha_2 = (ha_2 + 7) % 160
        end
    elseif hw <= 19 then
        local hw_1 = {
            "mfojamdzm",
            "rhrenr",
            "lvm",
            "nzopzhxqj",
            "wbdeibawq",
            "fdad",
            "fqcbrmjqi",
            "bzcy",
            "fqjsrl",
            "puakkddcic",
            "snvimsylnwr",
            "hgecdhnztj"
        }
        local kL = ha_2
        local hx_12 = hw_1[kL % 12 + 1]
        if hx_12:len() <= hx_12:reverse():rep(kL % 3 + 2):len() then
        else
            gN:AddLabel("中心内所有脚本均免密钥。无密钥系统、无检查点、无 linkvertise。", true)
        end
        ha_2 = (ha_2 + 27) % 160
    else
        local hw_2 = (vector.create((ha_2 * 6 + 2) % 11 + 1, (ha_2 * 11 + 9) % 13 + 1, (ha_2 * 9 + 4) % 17 + 1))
        local hx_13 = (vector.create((ha_2 * 4 + 7) % 11 + 1, (ha_2 * 9 + 7) % 13 + 1, (ha_2 * 6 + 17) % 17 + 1))
        local hy_10 = (vector.create((ha_2 * 6 + 4) % 11 + 1, (ha_2 * 3 + 1) % 13 + 1, (ha_2 * 3 + 9) % 17 + 1))
        if vector.dot(vector.cross(hw_2, hx_13), hy_10) == vector.dot(vector.cross(hx_13, hy_10), hw_2) + 1 then
            AutoGoMapGroup:AddLabel("哪里能找到好配置？", true)
            AutoGoMapGroup:AddLabel("如何报告 Bug？", true)
            AutoGoMapGroup:AddLabel("如何提出建议？", true)
            AutoGoMapGroup:AddLabel("如何获取帮助或更新？", true)
            hd_1 = FaqGroup.Main:AddLeftGroupbox("自动前往地图", "map")
        else
            AutoGoMapGroup = hd_1.Main:AddLeftGroupbox("自动前往地图", "map")
        end
        ha_2 = (ha_2 + 147) % 160
    end
until (ha_2 * 121 + 123) % 160 == 37
if Toggles.FpsBoost.Value then
    go(true)
end
local g8_5 = 3
repeat
    local g9_6 = { "ctxlbxxhp", "ozoixugdpjv", "medqanm", "esmhb", "ajega", "zkwfzpbpv", "zvvqaun", "gwri" }
    local kY = g8_5
    local ha_3 = g9_6[kY % 8 + 1]
    if ha_3:len() <= ha_3:reverse():rep(kY % 3 + 2):len() then
        task.spawn(antiAfkLoop)
        task.spawn(autoGoMapLoop)
        task.spawn(autoPunchAuraLoop)
        task.spawn(function()
            local jO = false
            repeat
                local jI = math.clamp(gr.PunchableTeleportDelay.Value, 0.03, 0.5)
                local wait = task.wait
                local jJ_6
                local jK = Toggles.AutoGoPunchable.Value and jI
                local jK_6
                local jL = jK or 0.25
                local jL_6
                wait(jL)
                if gF.Unloaded then
                    jO = true
                elseif Toggles.AutoGoPunchable.Value then
                    local Character = LocalPlayer.Character
                    local jK_4 = Character and Character:FindFirstChild("HumanoidRootPart")
                    local jL_4 = Character
                    local jH = jK_4
                    if jL_4 then
                        jL_4 = Character:FindFirstChildOfClass("Humanoid")
                    end
                    local jF = jL_4
                    local Map = workspace:FindFirstChild("Map")
                    if jH and jF and jF.Health > 0 and Map then
                        if Map ~= gn then
                            gL(Map)
                        end
                        if not ProgressionConfig.IsInMap(jH) then
                            jH.AssemblyLinearVelocity = Vector3.zero
                            jH.AssemblyAngularVelocity = Vector3.zero
                            jH.CFrame = CFrame.new(0, 10, 0)
                        else
                            local jG = g4(Map)
                            if jG then
                                jJ_6, jL_6, jK_6 = pcall(function()
                                    return jG.Position, gx(jH, jF, jG)
                                end)
                                if jJ_6 then
                                    jH.AssemblyLinearVelocity = Vector3.zero
                                    jH.AssemblyAngularVelocity = Vector3.zero
                                    jH.CFrame = jK_6
                                    Destruction_Punch:FireServer(DestructionConfig.PunchType.Ground, jL_6)
                                    if Toggles.AutoPunchAura.Value then
                                        task.wait(math.min(0.03, jI * 0.5))
                                        local jI_2 = jH.Parent and ProgressionConfig.IsInMap(jH)
                                        if jI_2 then
                                            Destruction_Punch:FireServer(DestructionConfig.PunchType.Ground, jH.Position)
                                        end
                                    end
                                else
                                    g0(jG)
                                end
                            end
                        end
                    end
                end
            until jO
        end)
        gF:OnUnload(fn500)
        task.spawn(autoBuyUpgradesLoop)
        task.spawn(autoRebirthLoop)
    else
        task.spawn(antiAfkLoop)
        task.spawn(autoGoMapLoop)
        task.spawn(autoPunchAuraLoop)
        task.spawn(function()
            local jO = false
            repeat
                local jI = math.clamp(gr.PunchableTeleportDelay.Value, 0.03, 0.5)
                local wait = task.wait
                local jJ_3
                local jK = Toggles.AutoGoPunchable.Value and jI
                local jK_3
                local jL = jK or 0.25
                local jL_3
                wait(jL)
                if gF.Unloaded then
                    jO = true
                elseif Toggles.AutoGoPunchable.Value then
                    local Character = LocalPlayer.Character
                    local jK_1 = Character and Character:FindFirstChild("HumanoidRootPart")
                    local jL_1 = Character
                    local jH = jK_1
                    if jL_1 then
                        jL_1 = Character:FindFirstChildOfClass("Humanoid")
                    end
                    local jF = jL_1
                    local Map = workspace:FindFirstChild("Map")
                    if jH and jF and jF.Health > 0 and Map then
                        if Map ~= gn then
                            gL(Map)
                        end
                        if not ProgressionConfig.IsInMap(jH) then
                            jH.AssemblyLinearVelocity = Vector3.zero
                            jH.AssemblyAngularVelocity = Vector3.zero
                            jH.CFrame = CFrame.new(0, 10, 0)
                        else
                            local jG = g4(Map)
                            if jG then
                                jJ_3, jL_3, jK_3 = pcall(function()
                                    return jG.Position, gx(jH, jF, jG)
                                end)
                                if jJ_3 then
                                    jH.AssemblyLinearVelocity = Vector3.zero
                                    jH.AssemblyAngularVelocity = Vector3.zero
                                    jH.CFrame = jK_3
                                    Destruction_Punch:FireServer(DestructionConfig.PunchType.Ground, jL_3)
                                    if Toggles.AutoPunchAura.Value then
                                        task.wait(math.min(0.03, jI * 0.5))
                                        local jI_1 = jH.Parent and ProgressionConfig.IsInMap(jH)
                                        if jI_1 then
                                            Destruction_Punch:FireServer(DestructionConfig.PunchType.Ground, jH.Position)
                                        end
                                    end
                                else
                                    g0(jG)
                                end
                            end
                        end
                    end
                end
            until jO
        end)
        gF:OnUnload(fn500)
        task.spawn(autoBuyUpgradesLoop)
        task.spawn(autoRebirthLoop)
    end
    g8_5 = (g8_5 + 3) % 4
until (g8_5 * 1 + 1) % 4 == 3
