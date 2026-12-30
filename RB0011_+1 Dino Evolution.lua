-- RB0011 +1 Dino Evolution 新模板转换版（适配层修复）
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
			LoadingSubtitle = "+1 Dino Evolution",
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

-- 配置保存已删除：屏蔽文件读写 API，核心配置读写全部失效
local writefile, readfile, makefolder, delfile, delfolder, listfiles, isfolder, isfile = nil, nil, nil, nil, nil, nil, nil, nil


local sm
local r3
local ss
local r9
local Workspace
local sy
local sf
local sX
local rX
local State
local sl
local r2
local sK
local r8
local sx
local se
local rW
local sD
local sk
local s1
local r1
local sq
local r7
local sP
local sw
local sd
local sV
local sC
local sj
local s0
local r0
local sI
local r6
local sO
local sU
local sB
local si
local r_
local so
local r5
local sN
local su
local sb
local sA
local sh
local sZ
local rZ
local sG
local sn
local r4
local LocalPlayer
local st
local sa
local sS
local sz
local sg
local sY
local rY
local function fn41(O)
    return type(O) == "function"
end
local function fn69()
    local uU = tonumber(sX.TAPS_PER_SECOND) or 4
    local uU_1 = tonumber(sX.BURST_ALLOWANCE) or 3
    local uU_2 = os.clock()
    State.TapTokens = math.min(uU + uU_1, State.TapTokens + (uU_2 - State.LastTap) * uU)
    State.LastTap = uU_2
    if State.TapTokens < 1 then
        return false
    end
    State.TapTokens = State.TapTokens - 1
    r6.Tap:FireServer()
    return true
end
local function worker6()
    while not sD.Unloaded do
        if State.Enabled.BestPets then
            pcall(function()
                r6.RequestPetAction:InvokeServer("EquipBest", nil)
            end)
        end
        if State.Enabled.BestItems then
            pcall(function()
                r6.RequestItemAction:InvokeServer("EquipBest", nil)
            end)
        end
        if State.Enabled.BestPets or State.Enabled.BestItems then
            task.wait(2)
        else
            task.wait(0.5)
        end
    end
end
local function fn76()
    local xa = r5()
    local max = math.max
    local floor = math.floor
    local xd = (tonumber(xa.Wins))
    local xn = if xd then 1 else 0
    local xl = 3819 * xn + 627 * (1 - xn)
    local xm = 449 * xn + 1386 * (1 - xn)
    if not ((xl * 2098 + xm * 875 + xl * xm) % 16777213 == 10119868) then
        xd = 0
    end
    local xe = max(0, floor(xd))
    local xb_1 = type(xa.OwnedAuras) == "table" and xa.OwnedAuras
    local xd_1 = xb_1 or {}
    local EquippedAura = xa.EquippedAura
    local Id2 = nil
    local xa_1 = -1
    local Id
    local xg = -1
    for k, v in sP.GetOrdered() do
        local xh = type(v) == "table" and v.Hidden ~= true and type(v.Id) == "string"
        if xh then
            local xh_1 = tonumber(v.Cost) or 0
            local xh_2 = tonumber(v.Multiplier) or 1
            if xd_1[v.Id] == true then
                if xh_2 > xa_1 then
                    xa_1 = xh_2
                    Id2 = v.Id
                end
            else
                if xh_1 > 0 and xe >= xh_1 and xh_2 > xg then
                    xg = xh_2
                    Id = v.Id
                end
            end
        end
    end
    if Id then
        return Id
    end
    if Id2 and Id2 ~= EquippedAura then
        return Id2
    end
end
local function fn91(c0)
    local vw = c0:FindFirstChild("HumanoidRootPart") or c0.PrimaryPart or sf(c0)
    return vw
end
local function fn127()
    return State.Enabled.Farm == true and not sD.Unloaded
end
local function fn153()
    local wT = r5()
    local max = math.max
    local floor = math.floor
    local wW = tonumber(wT.Wins) or 0
    local wX = max(0, floor(wW))
    local wU_1 = type(wT.OwnedDinos) == "table" and wT.OwnedDinos
    local wW_1 = wU_1 or {}
    local Dino = wT.Dino
    local Name2 = nil
    local wT_1 = -1
    local Name
    for k, v in r7() do
        if wW_1[v.Name] == true then
            if v.Gain > wT_1 then
                wT_1 = v.Gain
                Name2 = v.Name
            end
        else
            local wZ = not Name
            if wZ ~= false then
                wZ = v.Cost <= wX
            end
            if wZ then
                Name = v.Name
            end
        end
    end
    if Name then
        return Name
    end
    if Name2 and Name2 ~= Dino then
        return Name2
    end
end
local function fn186(c4)
    local vy = os.clock()
    local vz = false
    sq(c4)
    while true do
        local vA = not sD.Unloaded and sG() and os.clock() - vy < 45
        if not vA then
            local vA_1 = vz and sI(c4) and #r0(c4) == 0
            return vA_1
        end
        sq(c4)
        local vA_2 = r0(c4)
        if #vA_2 > 0 then
            vz = true
            for k, v in vA_2 do
                local vA_3 = sD.Unloaded or not sG()
                if vA_3 then
                    return false
                end
                local vA_4 = sY(v)
                if vA_4 then
                    r2(vA_4)
                end
                sN()
            end
            task.wait(0.12)
            continue
        end
        local vA_5 = vz and sI(c4)
        if vA_5 then
            break
        end
        sw(c4)
        local vA_6 = not vz
        local vB = os.clock() - vy > 10 and vA_6
        if vB then
            return false
        end
        sN()
        task.wait(0.2)
    end
    return true
end
local function fn189(ht)
    if sC[ht] then
        State.EggLabel = ht
    end
end
local function fn207(cP)
    local vs = r9(cP)
    local vt = vs and vs.Model
    if not vt then
        return
    end
    local vt_1 = sS.Owns(LocalPlayer, sS.WINS_KEY) and "WinPadRobux"
    local vu = vt_1 or "WinPad"
    local vu_1 = vt:FindFirstChild(vu) or vt:FindFirstChild("WinPad") or vt:FindFirstChild("WinPadRobux")
    return vu_1, sf(vu_1)
end
local function fn208(dq)
    local vM = not sI(dq) or #r0(dq) > 0
    if vM then
        return false
    end
    local vM_1 = r5()
    local max2 = math.max
    local floor2 = math.floor
    local vO_4
    local vP = tonumber(vM_1.Wins) or 0
    local vP_2
    local vM_2 = max2(0, floor2(vP))
    local vN_1 = os.clock() + 6
    while true do
        local vO_1 = not sD.Unloaded and sG() and os.clock() < vN_1
        if not vO_1 then
            local max = math.max
            local floor = math.floor
            local vP_1 = tonumber(r5().Wins) or 0
            return max(0, floor(vP_1)) > vM_2
        end
        local vO_3 = not sI(dq) or #r0(dq) > 0
        if vO_3 then
            return false
        end
        vO_4, vP_2 = sl(dq)
        if vP_2 then
            r2(vP_2)
        end
        local max = math.max
        local floor = math.floor
        local vQ = tonumber(r5().Wins) or 0
        local vR = max(0, floor(vQ))
        if vR > vM_2 then
            break
        end
        task.wait(0.2)
    end
    return true
end
local function fn249()
    local Character = LocalPlayer.Character
    local uh = Character and Character:FindFirstChildOfClass("Humanoid")
    local ui = Character
    if ui then
        ui = Character:FindFirstChild("HumanoidRootPart")
    end
    local uh_1 = Character
    local uk = ui
    if uh_1 then
        uh_1 = uh
    end
    if uh_1 then
        uh_1 = uk
    end
    if uh_1 then
        uh_1 = uh.Health > 0
    end
    if uh_1 then
        return Character, uh, uk
    end
end
local function fn255(aP, aQ)
    if aP.Order ~= aQ.Order then
        return aP.Order < aQ.Order
    end
    return aP.Name < aQ.Name
end
local function fn298(b4)
    return s0.CheckpointByStage(b4)
end
local function fn349(cx)
    local vg = {}
    local Enemies = Workspace:FindFirstChild("Enemies")
    if not Enemies then
        return vg
    end
    for i, child in Enemies:GetChildren() do
        local vh_1 = child:IsA("Model") and child:GetAttribute("Owner") == LocalPlayer.UserId and child:GetAttribute("Zone") == cx and child:GetAttribute("State") ~= "Dead"
        if vh_1 then
            table.insert(vg, child)
        end
    end
    return vg
end
local function fn378(bZ)
    local u0 = os.clock()
    if State.LastFightTarget == bZ and u0 - State.LastFightAt < 0.5 then
        return
    end
    State.LastFightTarget = bZ
    State.LastFightAt = u0
    r6.AutoFightTarget:FireServer(bZ)
end
local function fn380()
    local wk = {}
    for k, v in rY.Dinos do
        local wl = type(k) == "string" and type(v) == "table" and v.Cost ~= nil and v.Product == nil
        if wl then
            local insert = table.insert
            local wm = tonumber(v.Order) or 999
            insert(wk, { Name = k, Order = wm, Gain = sn(k, r5()), Cost = sd(k) })
        end
    end
    table.sort(wk, function(eQ, eR)
        if eQ.Gain ~= eR.Gain then
            return eQ.Gain > eR.Gain
        end
        return eQ.Order > eR.Order
    end)
    return wk
end
local function fn390(cr)
    local ve = sO(cr)
    if ve then
        sV(ve)
        sz(ve)
    end
end
local function fn399(eF)
    local wh = tonumber(sX.GetDinoCost(eF)) or 0
    return wh
end
local function fn406()
    return { Stages = sx, Train = rZ, Eggs = sy, HatchAmounts = r8 }
end
local function fn409(d8)
    if not d8 then
        return
    end
    local v4 = r_(d8.Name)
    if not v4 then
        return
    end
    local PracticeDummy = v4:FindFirstChild("PracticeDummy")
    if PracticeDummy then
        local v6 = (sf(PracticeDummy))
        local wa = if v6 then 1 else 0
        local v8 = 55 * wa + 164 * (1 - wa)
        local v9 = 2457 * wa + 684 * (1 - wa)
        if not ((v8 * 2925 + v9 * 2017 + v8 * v9) % 16777213 == 5251779) then
            v6 = sf(v4)
        end
        return v6
    end
    return sf(v4)
end
local function fn421(eT)
    local wv_1
    local wu_1
    wu_1, wv_1 = pcall(s0.Containers, "Stands")
    local ww = not wu_1 or type(wv_1) ~= "table"
    if ww then
        return
    end
    for k, v in wv_1 do
        if typeof(v) == "Instance" then
            for i, child in v:GetChildren() do
                if child:GetAttribute("Dino") == eT then
                    local Pad = child:FindFirstChild("Pad")
                    local wv_2 = Pad and Pad:IsA("BasePart")
                    if wv_2 then
                        return Pad, Pad:FindFirstChildWhichIsA("ProximityPrompt")
                    end
                end
            end
        end
    end
end
local function fn432(hj)
    local yi = su[hj] or tonumber(string.match(tostring(hj), "%d+"))
    local yj = yi
    if yi then
        yi = yj >= 1
    end
    if yi then
        yi = yj <= sB
    end
    if yi then
        State.Stage = yj
    end
end
local function worker()
    while not sD.Unloaded do
        local vX = State.Enabled.Click or sG()
        if vX then
            sN()
            task.wait(0.08)
        else
            task.wait(0.2)
        end
    end
end
local function fn477()
    local ue = r4.get()
    if type(ue) == "table" then
        return ue
    end
    return {}
end
local function fn479()
    for k, v in { st, ss, so, sm, sk, sh, se, sa } do
        pcall(task.cancel, v)
    end
end
local function fn482(bE)
    if not bE then
        return nil
    elseif bE:IsA("BasePart") then
        return bE
    else
        local uN = bE:FindFirstChild("TouchPart") or bE:FindFirstChild("Touch") or bE:FindFirstChild("HitPart") or bE:FindFirstChild("Pad")
        local uO = uN
        if uN then
            uN = uO:IsA("BasePart")
        end
        if uN then
            return uO
        end
        return bE:FindFirstChildWhichIsA("BasePart", true)
    end
end
local function fn487(dX)
    local TrainingArea = Workspace:FindFirstChild("TrainingArea")
    local v1 = TrainingArea and TrainingArea:FindFirstChild(dX)
    if v1 then
        return v1
    end
    local World2 = Workspace:FindFirstChild("World2")
    local v1_1 = World2
    if v1_1 then
        local v2 = World2:FindFirstChild("TrainingAreas") or World2:FindFirstChild("TrainingArea")
        v1_1 = v2
    end
    local v0_3 = v1_1
    if v1_1 then
        v1_1 = v0_3:FindFirstChild(dX)
    end
    return v1_1
end
local function fn505(eB, eC)
    local wf = tonumber(sX.GetDinoGain(eB, eC)) or 0
    return wf
end
local function fn521(hw)
    local yq = tonumber(hw)
    if yq and yq >= 1 then
        State.HatchAmount = math.floor(yq)
    end
end
local function fn562()
    while not sD.Unloaded do
        local wb = State.Enabled.Train and not sG()
        if wb then
            local wb_1 = r1[State.TrainLabel]
            if si(wb_1) then
                local wc_1 = sA(wb_1)
                if wc_1 then
                    r2(wc_1)
                    sN()
                end
            end
            local wait = task.wait
            local wc_2 = sX.TRAINING_INTERVAL or 0.3
            wait(wc_2)
        else
            task.wait(0.3)
        end
    end
end
local function fn572(cl)
    local vc = r3(cl)
    if not vc then
        return false
    end
    sV(vc)
    return sz(vc)
end
local function worker3()
    while not sD.Unloaded do
        if State.Enabled.Rebirth then
            if sX.CanRebirth(r5(), sU.LevelScale(LocalPlayer)) then
                pcall(function()
                    r6.RequestRebirth:InvokeServer()
                end)
                task.wait(1.4)
            else
                task.wait(0.5)
            end
        else
            task.wait(0.4)
        end
    end
end
local function fn639(gc)
    local xN_1
    local xJ_1
    local xL_1, xL_2
    local xK_1, xK_3
    xJ_1, xK_1, xL_1 = rX()
    local xK_2 = xL_1 and xL_1.Position or Vector3.zero
    xK_3, xL_2 = pcall(s0.Containers, "Eggs")
    local xM = not xK_3 or type(xL_2) ~= "table"
    if xM then
        return
    end
    local xK_4 = nil
    local xM_1 = math.huge
    for k, v in xL_2 do
        if typeof(v) == "Instance" then
            local xL_3 = v:FindFirstChild(gc)
            local xO = xL_3 and xL_3:IsA("BasePart")
            local BasePart
            if xO then
                xN_1 = xL_3
            else
                if xL_3 then
                    BasePart = xL_3:FindFirstChildWhichIsA("BasePart", true)
                else
                    BasePart = nil
                end
                xN_1 = BasePart
            end
            local xL_4 = xN_1
            if xL_4 then
                local Magnitude = (xL_4.Position - xK_2).Magnitude
                if Magnitude < xM_1 then
                    xM_1 = Magnitude
                    xK_4 = xL_4
                end
            end
        end
    end
    return xK_4
end
local function fn655(cg)
    local va = rW.GetPreviousGate(cg)
    if va then
        return Vector3.new(va.X, va.Y + 4, va.Z)
    end
    return r3(cg)
end
local function fn681(aC, aD)
    if aC.Order ~= aD.Order then
        return aC.Order < aD.Order
    end
    return aC.Name < aD.Name
end
local function worker2()
    while not sD.Unloaded do
        if not sG() then
            if State.LastFightTarget ~= nil then
                sq(nil)
            end
            task.wait(0.3)
            continue
        end
        local vT = State.Stage
        if vT < 1 then
            vT = 1
        end
        if vT > sB then
            vT = sB
        end
        sw(vT)
        local vU = sD.Unloaded or not sG()
        if vU then
            continue
        end
        local vU_1 = sK(vT)
        local vV = sD.Unloaded or not sG()
        if vV then
            continue
        end
        if vU_1 then
            sZ(vT)
        end
        local vU_2 = sD.Unloaded or not sG()
        if vU_2 then
            continue
        end
        sg(vT)
        task.wait(0.45)
    end
end
local function fn712(a9)
    local uu = {}
    if type(a9) == "table" then
        for k, v in a9 do
            local uv = tonumber(v)
            if uv then
                uu[uv] = true
            end
        end
    end
    return uu
end
local function fn771(hq)
    if r1[hq] then
        State.TrainLabel = hq
    end
end
local function fn807(cG)
    if State.Opened[cG] == true or State.Cleared[cG] == true then
        return true
    end
    local vp_1 = r9(cG)
    local vq = vp_1 and vp_1.Block
    local vp_2 = vq
    if vq then
        vq = vp_2:IsA("BasePart")
    end
    if vq then
        vq = vp_2.CanCollide == false
    end
    if vq then
        return true
    end
    return false
end
local function fn853(hf, hg)
    State.Enabled[hf] = hg == true
    if hf == "Farm" and hg ~= true then
        sq(nil)
    end
end
local function fn895(b7)
    local u3 = rW.GetPreviousGate(b7)
    local u4 = rW.GetGatePosition(b7)
    if u3 and u4 then
        local u5_1 = u3:Lerp(u4, 0.5)
        return Vector3.new(u5_1.X, u5_1.Y + 4, u5_1.Z)
    end
    local u3_1 = r9(b7)
    if u3_1 and u3_1.Position then
        return Vector3.new(u3_1.Position.X, u3_1.Position.Y - 10, u3_1.Position.Z)
    end
end
local function fn907()
    while not sD.Unloaded do
        local w6 = State.Enabled.BuyDino and not sG()
        if w6 then
            local w6_1 = s1()
            if w6_1 then
                sb(w6_1)
                task.wait(0.8)
            else
                task.wait(0.8)
            end
        else
            task.wait(0.4)
        end
    end
end
local function fn909(dQ)
    if not dQ then
        return false
    end
    local vZ = false
    if type(dQ.Pass) == "string" then
        vZ = sS.Owns(LocalPlayer, dQ.Pass) == true
    end
    return sX.CanUseTraining(r5(), dQ.Name, vZ) == true
end
local function fn1014(L)
    local ua = typeof(cloneref) == "function" and typeof(L) == "Instance"
    if ua then
        return cloneref(L)
    end
    return L
end
local function fn1031(bJ)
    local uS_1
    local uR_1
    local uQ_1
    uR_1, uQ_1, uS_1 = rX()
    local uQ_2 = uS_1 and bJ and bJ:IsA("BasePart")
    if not uQ_2 then
        return false
    end
    sz(bJ.Position + Vector3.new(0, 3, 0))
    if sj then
        pcall(sj, bJ, uS_1, 1)
        pcall(sj, bJ, uS_1, 0)
    end
    return true
end
local function fn1039(bx)
    local uL_1
    local uK_1
    local uJ_1
    uJ_1, uL_1, uK_1 = rX()
    local uJ_2 = uK_1 and typeof(bx) == "Vector3"
    if not uJ_2 then
        return false
    end
    uK_1.CFrame = CFrame.new(bx)
    uK_1.AssemblyLinearVelocity = Vector3.zero
    if uL_1 then
        uL_1:ChangeState(Enum.HumanoidStateType.Running)
    end
    return true
end
local function fn1071(f5)
    local xy = type(f5.OwnedPets) == "table" and f5.OwnedPets
    local xA = xy or {}
    local xy_1 = 0
    for k, v in xA do
        local max = math.max
        local floor = math.floor
        local xB = tonumber(v) or 0
        xy_1 += max(0, floor(xB))
    end
    return xy_1
end
rW = nil
rX = nil
rY = nil
rZ = nil
r_ = nil
r0 = nil
r1 = nil
r2 = nil
r3 = nil
r4 = nil
r5 = nil
r6 = nil
r7 = nil
r8 = nil
r9 = nil
sa = nil
sb = nil
sd = nil
se = nil
sf = nil
sg = nil
sh = nil
si = nil
sj = nil
sk = nil
sl = nil
sm = nil
sn = nil
so = nil
sq = nil
ss = nil
st = nil
su = nil
sw = nil
sx = nil
sy = nil
sz = nil
sA = nil
sB = nil
sC = nil
sD = nil
State = nil
sG = nil
local Players, sc, sp, sr, sv, sF, sH
sI = nil
sK = nil
LocalPlayer = nil
sN = nil
sO = nil
sP = nil
Workspace = nil
sS = nil
sU = nil
sV = nil
sX = nil
sY = nil
sZ = nil
s0 = nil
s1 = nil
local sJ, sL, sQ, HttpService, RunService, s_
local s5_1, s5_5
Players, RunService, HttpService, Workspace, LocalPlayer, sD, s5_1, s_, sr = nil, nil, nil, nil, nil, nil, nil, nil, nil
Players = game:GetService("Players")
local s7 = game:GetService("ReplicatedStorage")
RunService = game:GetService("RunService")
HttpService = game:GetService("HttpService")
Workspace = game:GetService("Workspace")
LocalPlayer = Players.LocalPlayer
local function s3(k)
    local t3
    local t1
    local t2
    t1 = nil
    t2 = nil
    t3 = nil
    local t4 = k ~= ""
    local t5 = type(k) == "string" and t4
    assert(t5, "A namespace is required")
    assert(type(getgenv) == "function", "getgenv is unavailable")
    t1 = getgenv()
    assert(type(t1) == "table", "getgenv did not return a table")
    local t4_1 = t1[k]
    if t4_1 ~= nil then
        local t5_1 = type(t4_1) == "table" and type(t4_1.Unload) == "function"
        assert(t5_1, "Namespace is occupied")
        t4_1.Unload()
        assert(t1[k] == nil, "Previous instance did not release its namespace")
    end
    t2 = {}
    t3 = { State = {}, Unloaded = false }
    t3.Track = function(q)
        assert(type(q) == "function", "Cleanup must be callable")
        if t3.Unloaded then
            q()
        else
            table.insert(t2, q)
        end
        return q
    end
    t3.Unload = function()
        local tS_1
        local tR_1
        if t3.Unloaded then
            return
        end
        t3.Unloaded = true
        local tP = {}
        local tZ = #t2
        local tY = -1
        while false and tZ <= 1 or true and tZ >= 1 do
            local t_ = tZ
            local tQ_1 = table.remove(t2, t_)
            tR_1, tS_1 = pcall(tQ_1)
            if not tR_1 then
                table.insert(tP, tostring(tS_1))
            end
            tZ += tY
        end
        table.clear(t3.State)
        if #tP > 0 then
            error("Cleanup incomplete: " .. table.concat(tP, "; "), 0)
        end
        if t1[k] == t3 then
            t1[k] = nil
        end
    end
    t1[k] = t3
    return t3
end
s_ = function(D, E)
    local t8 = type(D) == "table" and type(D.Track) == "function"
    assert(t8, "FeatureAPI required")
    local t8_1 = type(E) == "table" and type(E.OnUnload) == "function"
    assert(t8_1, "UI library required")
    assert(type(E.Unload) == "function", "UI unload required")
    D.Track(function()
        if not E.Unloaded then
            E:Unload()
        end
    end)
    E:OnUnload(function()
        D.Unload()
    end)
end
sD = s3("JiankeDinoEvolution")
local s6 = fn1014
sr = fn41
if ((not LocalPlayer or s7) and (not s7 and LocalPlayer) or (LocalPlayer and s7)) and ((s7 or not LocalPlayer and 7) and 7) or not (((not LocalPlayer or s7) and (not s7 and LocalPlayer) or (LocalPlayer and s7)) and ((s7 or not LocalPlayer and 7) and 7)) then
    s5_1 = (sr(firetouchinterest))
else
    sr = (s5_1(firetouchinterest))
end
if s5_1 then
    s5_1 = firetouchinterest
end
local s2 = s5_1
local tk = if s2 then 1 else 0
local ti = 3252 * tk + 2046 * (1 - tk)
local tj = 3172 * tk + 3201 * (1 - tk)
if not ((ti * 1702 + tj * 364 + ti * tj) % 16777213 == 227643) then
    s2 = nil
end
sj = nil
sj = s2
local worker4 = sr(fireproximityprompt) and fireproximityprompt
local s2_1 = worker4 or nil
sc, r6, r4, rY, rW, s0, sX, sU, sS, sP, sH, sF, State = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
sc = s2_1
local s5_2 = s6(s7)
worker4 = s6(s5_2:WaitForChild("Events"))
r6 = require(s6(worker4:WaitForChild("Remotes")))
r4 = require(s6(s5_2:WaitForChild("Client"):WaitForChild("PlayerData")))
local s3_1 = s6(s5_2:WaitForChild("DataModules"))
rY = require(s6(s3_1:WaitForChild("DinoConfig")))
local worker5 = require(s6(s3_1:WaitForChild("StageConfig")))
rW = require(s6(s3_1:WaitForChild("LevelConfig")))
s0 = require(s6(s3_1:WaitForChild("WorldConfig")))
sX = require(s6(s3_1:WaitForChild("DamageProgression")))
sU = require(s6(s3_1:WaitForChild("ConfigFlags")))
sS = require(s6(s3_1:WaitForChild("GamePassConfig")))
sP = require(s6(s3_1:WaitForChild("Auras")))
sH = require(s6(s3_1:WaitForChild("PetConfig")))
sF = require(s6(s5_2:WaitForChild("Client"):WaitForChild("Modules"):WaitForChild("EggShowcase")))
State = sD.State
State.Enabled = {
    Click = false,
    Farm = false,
    Rebirth = false,
    Train = false,
    BuyDino = false,
    BuyAura = false,
    Hatch = false,
    BestPets = false,
    BestItems = false
}
State.Stage = 1
State.TrainLabel = nil
State.EggLabel = nil
State.HatchAmount = 1
State.LastStream = 0
local s2_2 = sX.TAPS_PER_SECOND or 4
local s3_2 = 0
repeat
    worker4 = {
        "itpor",
        "sbkegrweqw",
        "aoxpqc",
        "opvognxvncx",
        "cewcju",
        "lyuaetsi",
        "kuz",
        "chlsacono",
        "wgvnxmz",
        "jftfvv",
        "hqxtgkene",
        "bsyqt",
        "kgimzudm",
        "jwirbv",
        "qbnxfwjhjuh",
        "zbcpykieink"
    }
    if worker4[(s3_2 * 76 + 68) % 16 + 1] <= worker4[(s3_2 * 76 + 68) % 16 + 1] then
        State.TapTokens = s2_2
        State.LastTap = os.clock()
        State.LastFightTarget = nil
        State.LastFightAt = 0
        State.Opened = {}
        State.Cleared = {}
    else
        State.TapTokens = State
        s2_2.LastTap = os.clock()
        s2_2.LastFightTarget = nil
        s2_2.LastFightAt = 0
        s2_2.Opened = {}
        s2_2.Cleared = {}
    end
    s3_2 = (s3_2 + 1) % 8
until (s3_2 * 5 + 6) % 8 == 3
local s2_3 = tonumber(s0.LastStage()) or 1
sB, sx, su = nil, nil, nil
local s3_3 = 4
repeat
    worker4 = (vector.create((s3_3 * 2 + 9) % 11 + 1, (s3_3 * 9 + 11) % 13 + 1, (s3_3 * 2 + 11) % 17 + 1))
    local s5_3 = (vector.create((s3_3 * 1 + 5) % 11 + 1, (s3_3 * 7 + 7) % 13 + 1, (s3_3 * 1 + 12) % 17 + 1))
    local Di = vector.dot(worker4, s5_3)
    if Di * Di >= vector.dot(worker4, worker4) * vector.dot(s5_3, s5_3) + 1 then
        sx = su
        sB = {}
        s2_3 = {}
    else
        sB = s2_3
        sx = {}
        su = {}
    end
    s3_3 = (s3_3 + 3) % 8
until (s3_3 * 1 + 2) % 8 == 1
worker4 = {}
for k, v in worker5.Stages do
    local s2_4 = type(v) == "table" and type(v.Stage) == "number"
    if s2_4 then
        worker4[v.Stage] = v.Theme
    end
end
local tt = 1
local tr = sB
while tt <= tr do
    local tu = tt
    local s2_5 = worker4[tu]
    local s3_4 = s2_5 and tostring(tu) .. " " .. tostring(s2_5)
    local s2_6 = s3_4 or "Stage " .. tostring(tu)
    table.insert(sx, s2_6)
    su[s2_6] = tu
    tt += 1
end
r1, rZ = nil, nil
local s2_7 = 3
repeat
    local s3_6 = {
        "gljnopx",
        "duxrujdclbb",
        "milsbccii",
        "joia",
        "ohptvalr",
        "hejofpyx",
        "lrka",
        "kxstguhwiat",
        "hyegemaveyj"
    }
    local EN = s2_7
    worker4 = s3_6[EN % 9 + 1]
    if worker4:len() >= worker4:reverse():rep(EN % 3 + 2):len() then
        rZ = {}
        s5_5 = {}
        r1 = {}
    else
        s5_5 = {}
        r1 = {}
        rZ = {}
    end
    s2_7 = (s2_7 + 0) % 4
until (s2_7 * 3 + 0) % 4 == 1
local s3_7 = {}
for k, v in sX.TRAINING_AREAS do
    local s2_8 = type(k) == "string" and type(v) == "table"
    worker4 = k ~= "Admin"
    s6 = s2_8 and worker4
    if s6 then
        local insert = table.insert
        worker4 = tonumber(v.Order) or 999
        s6 = tonumber(v.Multiplier) or 1
        s7 = tonumber(v.Rebirths) or 0
        insert(s3_7, { Name = k, Order = worker4, Multiplier = s6, Rebirths = s7, Product = v.Product, Pass = v.Pass })
    end
end
table.sort(s3_7, fn681)
for k, v in s3_7 do
    local s2_10 = v.Name .. " x" .. tostring(v.Multiplier)
    v.Label = s2_10
    table.insert(s5_5, v)
    r1[s2_10] = v
    table.insert(rZ, s2_10)
end
local s3_8 = 0
repeat
    local s2_11 = {
        "sjqyfjvymqte",
        "drsmzoyvq",
        "lacdolz",
        "pktqorhaee",
        "pwdfi",
        "yrermyfpb",
        "ofngpdpeefu",
        "axie",
        "zlamuw"
    }
    if s2_11[(s3_8 * 25 + 31) % 9 + 1] < s2_11[(s3_8 * 25 + 31) % 9 + 1] then
        rZ.TrainLabel = State[1]
    else
        State.TrainLabel = rZ[1]
    end
    s3_8 = (s3_8 + 3) % 4
until (s3_8 * 1 + 3) % 4 == 2
worker4, sC, sy = nil, nil, nil
local s2_12 = 5
repeat
    if (s2_12 * 1 + 0) % 2 + 1 <= 1 then
        local s3_10 = {
            "jqxzw",
            "wjxmzafnxp",
            "dxsyxymnizuw",
            "vfmmevxy",
            "smw",
            "qhhb",
            "gjxvcahof",
            "lnfk",
            "umnuizf",
            "llub",
            "tvleylxn",
            "fwvagmlw",
            "lftzzwtwnpdv",
            "wnjyvtg",
            "dhowpirly",
            "mzctfaj"
        }
        if s3_10[(s2_12 * 51 + 53) % 16 + 1] <= s3_10[(s2_12 * 51 + 53) % 16 + 1] then
            sy = {}
        else
            sC = {}
        end
        s2_12 = (s2_12 + 5) % 16
    else
        local Ed = bit32.rrotate(bit32.bxor(bit32.lrotate(s2_12, 3), string.byte(tostring(worker4))), 22)
        if bit32.bxor(bit32.lrotate(bit32.bxor(Ed, 1606584797), 10), 170358143) ~= bit32.lrotate(Ed, 10) then
            sC = {}
            worker4 = {}
        else
            worker4 = {}
            sC = {}
        end
        s2_12 = (s2_12 + 9) % 16
    end
until (s2_12 * 13 + 14) % 16 == 5
local s3_11 = {}
for k, v in sH.Eggs do
    local s2_13 = type(k) == "string" and type(v) == "table" and v.Product == nil and tonumber(v.Cost) ~= nil
    s6 = s2_13 and k ~= "Admin"
    if s6 then
        local insert = table.insert
        local s5_7 = tonumber(v.Order) or 999
        s6 = type(v.DisplayName) == "string" and v.DisplayName
        s7 = s6 or k
        s6 = tonumber(v.Cost) or 0
        insert(s3_11, { Name = k, Order = s5_7, Display = s7, Cost = s6 })
    end
end
table.sort(s3_11, fn255)
for k, v in s3_11 do
    table.insert(worker4, v)
    sC[v.Display] = v
    table.insert(sy, v.Display)
end
local s2_15 = 1
repeat
    local Dj = bit32.rrotate(bit32.bxor(bit32.lrotate(s2_15, 18), string.byte(tostring(s2_15))), 30)
    if bit32.bxor(bit32.lrotate(bit32.bxor(Dj, 3345661975), 12), 2885778550) ~= bit32.lrotate(Dj, 12) then
        sy.EggLabel = State[1]
    else
        State.EggLabel = sy[1]
    end
    s2_15 = (s2_15 + 3) % 8
until (s2_15 * 5 + 2) % 8 == 6
r8, st, ss, so, sm, sk, sh, se, sa, r5, rX, sG, sv, sV, sz, sf, r2, sN, sq, r9, r3, sO, sw, sg, r0, sI, sl, sY, sK, sZ, si, r_, sA, s6, sn, sd, r7, sJ, sb, s1, sQ, sL, sp, worker5 = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
r8 = { "1", "3", "8", "16" }
r5 = fn477
rX = fn249
sG = fn127
sv = fn712
sD.Track(function()
    local connection
    connection = r6.GateState.OnClientEvent:Connect(function(bf, bg)
        if sD.Unloaded then
            return
        end
        State.Opened = sv(bf)
        State.Cleared = sv(bg)
    end)
    return function()
        connection:Disconnect()
    end
end)
sV = function(bq)
    if typeof(bq) ~= "Vector3" then
        return
    end
    local uE = os.clock()
    if uE - State.LastStream < 0.45 then
        return
    end
    State.LastStream = uE
    pcall(function()
        LocalPlayer:RequestStreamAroundAsync(bq)
    end)
end
sz = fn1039
sf = fn482
r2 = fn1031
sN = fn69
sq = fn378
r9 = fn298
r3 = fn895
sO = fn655
sw = fn572
sg = fn390
r0 = fn349
sI = fn807
sl = fn207
sY = fn91
if ((sQ and sQ or sg and not sN) and ((r_ or not r_) and (sQ or r_)) or (not r0 and sN and (r_ and r0) or (not sN or not sN or (sQ or not sg)))) and not ((sQ and sQ or sg and not sN) and ((r_ or not r_) and (sQ or r_)) or (not r0 and sN and (r_ and r0) or (not sN or not sN or (sQ or not sg)))) then
    sq = fn186
else
    sK = fn186
end
sZ = fn208
si = fn909
r_ = fn487
sA = fn409
if (not sO and sJ or (not sJ or sZ)) and (sO or sJ or (sZ or not sJ)) or not ((not sO and sJ or (not sJ or sZ)) and (sO or sJ or (sZ or not sJ))) then
    s6 = fn562
end
sn = fn505
sd = fn399
r7 = fn380
sJ = fn421
sb = function(e4)
    local wN
    local wO_1
    wO_1, wN = sJ(e4)
    if not wO_1 then
        return false
    end
    r2(wO_1)
    if wN and sc then
        pcall(sc, wN)
    elseif wN then
        pcall(function()
            wN:InputHoldBegin()
            wN:InputHoldEnd()
        end)
    end
    return true
end
s1 = fn153
s7 = fn907
sQ = fn76
worker4 = function()
    local xx = false
    repeat
        if not sD.Unloaded then
            if State.Enabled.BuyAura then
                local xu = sQ()
                if xu then
                    pcall(function()
                        r6.RequestAuraEquip:InvokeServer(xu)
                    end)
                    task.wait(0.8)
                else
                    task.wait(0.8)
                end
            else
                task.wait(0.4)
            end
        else
            xx = true
        end
    until xx
end
sL = fn1071
sp = fn639
if ((r7 or false or si and not si) and (sI and false and (not si and false)) or (sI or not r7 or (sI or worker3)) and ((not sK or false) and (sK and 7)) or ((si and sI or (worker3 or r7)) and (not sI and not sI or not r7 and not sI) or (not sI or sK) and (worker3 and not r7) and ((sK or worker3) and (worker3 or not r7)))) and not ((r7 or false or si and not si) and (sI and false and (not si and false)) or (sI or not r7 or (sI or worker3)) and ((not sK or false) and (sK and 7)) or ((si and sI or (worker3 or r7)) and (not sI and not sI or not r7 and not sI) or (not sI or sK) and (worker3 and not r7) and ((sK or worker3) and (worker3 or not r7)))) then
    sO = function()
        local x4 = false
        repeat
            if not sD.Unloaded then
                local xY = State.Enabled.Hatch and not sG()
                if xY then
                    local xX = sC[State.EggLabel]
                    local max = math.max
                    local floor2 = math.floor
                    local x_ = tonumber(State.HatchAmount) or 1
                    local xW = max(1, floor2(x_))
                    local xY_7 = r5()
                    local xZ_4 = xX
                    if xZ_4 then
                        local x__3 = sL(xY_7)
                        local x0_3 = tonumber(sH.MaxInventory) or 100
                        xZ_4 = x__3 < x0_3
                    end
                    if xZ_4 then
                        local xZ_5 = xX.Cost * xW
                        local x__4 = math.max
                        local floor = math.floor
                        local x1 = tonumber(xY_7.Wins) or 0
                        local xY_8 = x__4(0, floor(x1))
                        if xY_8 >= xZ_5 then
                            local xY_9 = sp(xX.Name)
                            if xY_9 then
                                sV(xY_9.Position)
                                r2(xY_9)
                                local xY_10 = type(sF.IsBusy) == "function" and sF.IsBusy()
                                if not xY_10 then
                                    pcall(function()
                                        r6.RequestHatch:InvokeServer(xX.Name, xW)
                                    end)
                                end
                            end
                            task.wait(0.45)
                        else
                            task.wait(0.6)
                        end
                    else
                        task.wait(0.6)
                    end
                else
                    task.wait(0.4)
                end
            else
                x4 = true
            end
        until x4
    end
else
    worker5 = function()
        local x4 = false
        repeat
            if not sD.Unloaded then
                local xY = State.Enabled.Hatch and not sG()
                if xY then
                    local xX = sC[State.EggLabel]
                    local max = math.max
                    local floor2 = math.floor
                    local x_ = tonumber(State.HatchAmount) or 1
                    local xW = max(1, floor2(x_))
                    local xY_2 = r5()
                    local xZ_1 = xX
                    if xZ_1 then
                        local x__1 = sL(xY_2)
                        local x0_1 = tonumber(sH.MaxInventory) or 100
                        xZ_1 = x__1 < x0_1
                    end
                    if xZ_1 then
                        local xZ_2 = xX.Cost * xW
                        local x__2 = math.max
                        local floor = math.floor
                        local x1 = tonumber(xY_2.Wins) or 0
                        local xY_3 = x__2(0, floor(x1))
                        if xY_3 >= xZ_2 then
                            local xY_4 = sp(xX.Name)
                            if xY_4 then
                                sV(xY_4.Position)
                                r2(xY_4)
                                local xY_5 = type(sF.IsBusy) == "function" and sF.IsBusy()
                                if not xY_5 then
                                    pcall(function()
                                        r6.RequestHatch:InvokeServer(xX.Name, xW)
                                    end)
                                end
                            end
                            task.wait(0.45)
                        else
                            task.wait(0.6)
                        end
                    else
                        task.wait(0.6)
                    end
                else
                    task.wait(0.4)
                end
            else
                x4 = true
            end
        until x4
    end
end
st = task.spawn(worker)
ss = task.spawn(worker2)
so = task.spawn(s6)
sm = task.spawn(worker3)
sk = task.spawn(s7)
sh = task.spawn(worker4)
se = task.spawn(worker5)
sa = task.spawn(worker6)
sD.Track(fn479)
sD.SetEnabled = fn853
sD.SetStage = fn432
sD.SetTrain = fn771
sD.SetEgg = fn189
sD.SetHatchAmount = fn521
sD.Options = fn406
local function tc()
    local Ch
    local Cg
    Cg = nil
    Ch = nil
    local Cb, ThemeManager, Cd, UserInputService, Options, SaveManager, TeleportService, Ck, Library, Toggles, Co
    Cb = ""
    TeleportService = game:GetService("TeleportService")
    Ck = "https://rscripts.net/@Jianke"
    UserInputService = game:GetService("UserInputService")
    Co = "+1 Dino Evolution"
    Library = __BY_Library
    ThemeManager = __BY_ThemeManager
    SaveManager = __BY_SaveManager
    Toggles = Library.Toggles
    Options = Library.Options
    s_(sD, Library)
    Ch = function(hU, hV)
        local yt = sr(setclipboard) and setclipboard
        local yu = yt
        local yz = if yu then 1 else 0
        local yx = 2701 * yz + 105 * (1 - yz)
        local yy = 1505 * yz + 3850 * (1 - yz)
        if not ((yx * 2909 + yy * 2838 + yx * yy) % 16777213 == 16193404) then
            local yt_1 = sr(toclipboard) and toclipboard
            yu = yt_1 or nil
        end
        local yt_2 = yu
        if not yt_2 then
            Library:Notify("剪贴板不可用")
            return
        end
        local yu_1 = pcall(yt_2, hU)
        if yu_1 then
            Library:Notify(hV)
        else
            Library:Notify("复制失败")
        end
    end
    local Window = Library:CreateWindow({
        Title = "剑客",
        Font = Enum.Font.BuilderSans,
        Footer = { { Text = Cg, Copyable = true }, "|", Co },
        Icon = 78539693571783,
        NotifySide = "Right",
        ShowCustomCursor = false,
        CornerRadius = 0,
        SidebarCompacted = true,
        TabSwipeFrom = "bottom",
        Animations = { TabSwitch = true }
    })
    Window:SetGlow(true, { Color = Color3.fromRGB(242, 154, 196), Radius = 24, Transparency = 0.3 })
    Cd = {
        Main = Window:AddTab("主页", "gamepad-2"),
        Shop = Window:AddTab("商店", "shopping-cart"),
        Settings = Window:AddTab("设置", "settings")
    }
    local Cp_2 = sD.Options()
    local FarmGroup = Cd.Main:AddLeftGroupbox("刷", "trophy")
    FarmGroup:AddToggle("AutoFarm", {
        Text = "自动刷",
        Default = false,
        Callback = function(ig)
            sD.SetEnabled("Farm", ig)
        end
    })
    FarmGroup:AddDropdown("FarmStage", {
        Text = "关卡",
        Values = Cp_2.Stages,
        Default = 1,
        Callback = function(ii)
            sD.SetStage(ii)
        end
    })
    FarmGroup:AddToggle("AutoClick", {
        Text = "自动点击",
        Default = false,
        Callback = function(ik)
            sD.SetEnabled("Click", ik)
        end
    })
    FarmGroup:AddToggle("AutoRebirth", {
        Text = "自动重生",
        Default = false,
        Callback = function(im)
            sD.SetEnabled("Rebirth", im)
        end
    })
    local TrainGroup = Cd.Main:AddRightGroupbox("训练", "target")
    TrainGroup:AddToggle("AutoTrain", {
        Text = "自动训练",
        Default = false,
        Callback = function(iq)
            sD.SetEnabled("Train", iq)
        end
    })
    TrainGroup:AddDropdown("TrainPad", {
        Text = "训练区域",
        Values = Cp_2.Train,
        Default = 1,
        Callback = function(is)
            sD.SetTrain(is)
        end
    })
    local BuyGroup = Cd.Shop:AddLeftGroupbox("购买", "shopping-bag")
    BuyGroup:AddToggle("AutoBuyDino", {
        Text = "自动购买最佳恐龙",
        Default = false,
        Callback = function(iv)
            sD.SetEnabled("BuyDino", iv)
        end
    })
    BuyGroup:AddToggle("AutoBuyAura", {
        Text = "自动购买光环",
        Default = false,
        Callback = function(ix)
            sD.SetEnabled("BuyAura", ix)
        end
    })
    local EquipGroup = Cd.Shop:AddRightGroupbox("装备", "backpack")
    EquipGroup:AddToggle("AutoBestPets", {
        Text = "自动装备最佳宠物",
        Default = false,
        Callback = function(iA)
            sD.SetEnabled("BestPets", iA)
        end
    })
    EquipGroup:AddToggle("AutoBestItems", {
        Text = "自动装备最佳物品",
        Default = false,
        Callback = function(iC)
            sD.SetEnabled("BestItems", iC)
        end
    })
    local HatchGroup = Cd.Shop:AddLeftGroupbox("孵化", "egg")
    HatchGroup:AddToggle("AutoHatch", {
        Text = "自动孵化",
        Default = false,
        Callback = function(iF)
            sD.SetEnabled("Hatch", iF)
        end
    })
    HatchGroup:AddDropdown("HatchEgg", {
        Text = "蛋",
        Values = Cp_2.Eggs,
        Default = 1,
        Callback = function(iH)
            sD.SetEgg(iH)
        end
    })
    HatchGroup:AddDropdown("HatchAmount", {
        Text = "数量",
        Values = Cp_2.HatchAmounts,
        Default = 1,
        Callback = function(iJ)
            sD.SetHatchAmount(iJ)
        end
    })
    local function Cp_3()
        local yS
        local yQ
        local yV
        local y_
        yQ = nil
        yS = nil
        yV = nil
        y_ = nil
        local Label2, Label3, yT, yU, Label, yX, yY, yZ, y0
        y_ = function(iN)
            return (tostring(iN):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"):gsub("'", "&apos;"))
        end
        yV = function(iP, iQ)
            return string.format('<font color="%s">%s</font>', iQ, y_(iP))
        end
        y0 = function(iT, iU, iV)
            return string.format("<b>%s</b> %s %s", iT, yV("-", "#5a6070"), yV(iU, iV))
        end
        local y1 = {}
        local y2 = "#8b93a3"
        yZ = "#7fd47f"
        yT = "#e8a34d"
        local y3 = "#6ec1ff"
        if not sj then
            table.insert(y1, "firetouchinterest")
        end
        if not sc then
            table.insert(y1, "fireproximityprompt")
        end
        local y4 = #y1 == 0 and "ready"
        local y5 = y4 or "limited: " .. table.concat(y1, ", ")
        yY = "Unknown"
        pcall(function()
            local yB_1
            local yA_1
            if sr(identifyexecutor) then
                yB_1, yA_1 = identifyexecutor()
                local yC = yB_1 ~= ""
                local yD = type(yB_1) == "string" and yC
                if yD then
                    local yC_1 = type(yA_1) == "string" and yA_1 ~= "" and yB_1 .. " " .. yA_1
                    yY = yC_1 or yB_1
                end
            end
        end)
        yQ = os.clock()
        yX = function()
            local yF = math.floor(os.clock() - yQ)
            if yF < 60 then
                return yF .. "s"
            elseif yF < 3600 then
                return string.format("%dm %ds", yF // 60, yF % 60)
            else
                return string.format("%dh %dm", yF // 3600, yF % 3600 // 60)
            end
        end
        UserGroup:AddPlayerInfo("InfoUserCard", { Player = LocalPlayer, Title = "用户", HeaderIcon = "user", Collapsible = false })
        Label = __BY_DummyGroup:AddLabel("Ping") Label2 = __BY_DummyGroup:AddLabel("玩家") Label3 = __BY_DummyGroup:AddLabel("会话") -- 信息分区已删，哑标签防 worker 每秒 SetText nil 报错
        yU = tostring(game.JobId)
        local y3_1 = #yU > 18 and string.sub(yU, 1, 18) .. "..."
        local y4_2 = y3_1 or yU
        yS = task.spawn(function()
            local yI_1
            local yH_1
            while true do
                task.wait(1)
                if Library.Unloaded then
                    break
                end
                Label3:SetText(y0("会话", yX(), yT))
                Label2:SetText(y0("玩家", #Players:GetPlayers() .. "/" .. tostring(Players.MaxPlayers), yZ))
                yH_1, yI_1 = pcall(function()
                    return math.floor(game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue())
                end)
                local yH_2 = yH_1 and yI_1 .. " ms" or "n/a"
                Label:SetText(y0("Ping", yH_2, yT))
            end
        end)
        sD.Track(function()
            if coroutine.status(yS) ~= "dead" then
                task.cancel(yS)
            end
        end)
    end
    Cp_3()
    local function Cp_4()
        local ka
        local j8
        local j9
        local kb
        __BY_DummyGroup:AddSlider("WalkSpeed", { Text = "移速数值", Default = 32, Min = 16, Max = 250, Rounding = 0 })
        __BY_DummyGroup:AddSlider("FlySpeed", { Text = "飞行速度", Default = 60, Min = 10, Max = 400, Rounding = 0 })
        j9 = {}
        local j7 = {}
        ka = {}
        j8 = {}
        kb = {}
        local function kc()
            for k, v in j8 do
                if k.Parent then
                    k.CanCollide = v
                end
            end
            table.clear(j8)
        end
        local function kg()
            for k, v in j9 do
                if k.Parent then
                    k.WalkSpeed = v
                end
            end
            table.clear(j9)
        end
        local function kk()
            for k, v in ka do
                if k.Parent then
                    k.PlatformStand = v
                end
            end
            table.clear(ka)
        end
        local function ko(kp)
            if not kp:IsA("ProximityPrompt") then
                return
            end
            if kb[kp] == nil then
                kb[kp] = {
                    HoldDuration = kp.HoldDuration,
                    MaxActivationDistance = kp.MaxActivationDistance,
                    RequiresLineOfSight = kp.RequiresLineOfSight
                }
            end
            kp.HoldDuration = 0
            kp.MaxActivationDistance = 50
            kp.RequiresLineOfSight = false
        end
        local function kr()
            for k, v in kb do
                if k.Parent then
                    k.HoldDuration = v.HoldDuration
                    k.MaxActivationDistance = v.MaxActivationDistance
                    k.RequiresLineOfSight = v.RequiresLineOfSight
                end
            end
            table.clear(kb)
        end
        Toggles.Fly:OnChanged(function()
            if not Toggles.Fly.Value then
                kk()
            end
        end)
        Toggles.WalkSpeedEnabled:OnChanged(function()
            if not Toggles.WalkSpeedEnabled.Value then
                kg()
            end
        end)
        Toggles.NoClip:OnChanged(function()
            if not Toggles.NoClip.Value then
                kc()
            end
        end)
        Toggles.InstantProximityPrompt:OnChanged(function()
            if Toggles.InstantProximityPrompt.Value then
                for k, v in Workspace:QueryDescendants("ProximityPrompt") do
                    pcall(ko, v)
                end
            else
                kr()
            end
        end)
        table.insert(j7, Workspace.DescendantAdded:Connect(function(kL)
            if Toggles.InstantProximityPrompt.Value then
                ko(kL)
            end
        end))
        table.insert(j7, RunService.Stepped:Connect(function()
            if Library.Unloaded then
                return
            end
            local Character = LocalPlayer.Character
            if Toggles.NoClip.Value and Character then
                for k, v in Character:QueryDescendants("BasePart") do
                    if j8[v] == nil then
                        j8[v] = v.CanCollide
                    end
                    v.CanCollide = false
                end
            end
        end))
        table.insert(j7, UserInputService.JumpRequest:Connect(function()
            if Library.Unloaded then
                return
            end
            local Character = LocalPlayer.Character
            local zY = Character and Character:FindFirstChildOfClass("Humanoid")
            if Toggles.InfJump.Value and zY then
                zY:ChangeState(Enum.HumanoidStateType.Jumping)
            end
        end))
        table.insert(j7, RunService.RenderStepped:Connect(function(k5)
            if Library.Unloaded then
                return
            end
            local Character = LocalPlayer.Character
            local z0 = Character and Character:FindFirstChildOfClass("Humanoid")
            local z1 = Character
            if z1 then
                z1 = Character:FindFirstChild("HumanoidRootPart")
            end
            local z__1 = z1
            local CurrentCamera = Workspace.CurrentCamera
            if Toggles.WalkSpeedEnabled.Value and z0 then
                if j9[z0] == nil then
                    j9[z0] = z0.WalkSpeed
                end
                z0.WalkSpeed = Options.WalkSpeed.Value
            end
            if Toggles.Fly.Value and z__1 and z0 and CurrentCamera then
                if ka[z0] == nil then
                    ka[z0] = z0.PlatformStand
                end
                z0.PlatformStand = true
                local z1_4 = Vector3.zero
                if not UserInputService:GetFocusedTextBox() then
                    if UserInputService:IsKeyDown(Enum.KeyCode.W) then
                        z1_4 += CurrentCamera.CFrame.LookVector
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.S) then
                        z1_4 -= CurrentCamera.CFrame.LookVector
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.A) then
                        z1_4 -= CurrentCamera.CFrame.RightVector
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.D) then
                        z1_4 += CurrentCamera.CFrame.RightVector
                    end
                    local z7 = if UserInputService:IsKeyDown(Enum.KeyCode.Space) then 1 else 0
                    if z7 == 1 then
                        z1_4 += Vector3.new(0, 1, 0)
                    end
                    local z7_1 = if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then 1 else 0
                    if z7_1 == 1 then
                        z1_4 -= Vector3.new(0, 1, 0)
                    end
                end
                z__1.AssemblyLinearVelocity = Vector3.zero
                if z1_4.Magnitude > 0 then
                    z__1.CFrame = z__1.CFrame + z1_4.Unit * Options.FlySpeed.Value * k5
                end
            end
        end))
        sD.Track(function()
            for k, v in j7 do
                v:Disconnect()
            end
            kc()
            kg()
            kk()
            kr()
        end)
    end
    Cp_4()
    local function Cp_5()
        local lr
        local l8
        local Lighting = game:GetService("Lighting")
        lr = {}
        local GuiService = game:GetService("GuiService")
        local lq = {}
        local CoreGui = game:GetService("CoreGui")
        local VirtualUser = game:GetService("VirtualUser")
        local ls
        local lv = 0
        local lt = false
        local lu = 0
        local lw = os.clock()
        local MenuGroup = Cd.Settings:AddLeftGroupbox("菜单", "logs")
        MenuGroup:AddToggle("AntiAfk", { Text = "防挂机", Default = true })
        local Label = MenuGroup:AddLabel("AFK 触发次数: 0")
        local function lA()
            local CurrentCamera
            CurrentCamera = Workspace.CurrentCamera
            if not CurrentCamera then
                return
            end
            local Ag = pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.zero, CurrentCamera.CFrame)
            end)
            if not Ag then
                return
            end
            lv += 1
            lw = os.clock()
            Label:SetText("AFK 触发次数: " .. lv)
        end
        local function onAntiGameplayPause(lM)
            pcall(function()
                GuiService:SetGameplayPausedNotificationEnabled(not lM)
            end)
            pcall(function()
                local RobloxNetworkPauseNotificati = CoreGui:FindFirstChild("RobloxNetworkPauseNotification")
                if RobloxNetworkPauseNotificati then
                    RobloxNetworkPauseNotificati.Enabled = not lM
                end
            end)
            if lM then
                pcall(function()
                    if sr(sethiddenproperty) then
                        sethiddenproperty(LocalPlayer, "GameplayPaused", false)
                    else
                        LocalPlayer.GameplayPaused = false
                    end
                end)
            end
        end
        local function l_()
            for k, v in lr do
                local Aq = k
                local As = v
                if Aq.Parent then
                    pcall(function()
                        Aq.Enabled = As
                    end)
                end
            end
            table.clear(lr)
            if ls then
                pcall(function()
                    settings().Rendering.QualityLevel = ls.Quality
                end)
                Lighting.GlobalShadows = ls.Shadows
                Lighting.FogEnd = ls.Fog
                ls = nil
            end
        end
        l8 = { ParticleEmitter = true, Trail = true, Smoke = true, Fire = true, Sparkles = true, Beam = true }
        local function l9(ma)
            if l8[ma.ClassName] then
                if lr[ma] == nil then
                    lr[ma] = ma.Enabled
                end
                ma.Enabled = false
            end
        end
        MenuGroup:AddToggle("AntiGameplayPause", { Text = "防游戏暂停", Default = true, Callback = onAntiGameplayPause })
        MenuGroup:AddToggle("AutoReconnect", { Text = "被踢后自动重连", Default = false })
        MenuGroup:AddToggle("Disable3D", {
            Text = "禁用 3D 渲染",
            Default = false,
            Callback = function(md)
                pcall(function()
                    RunService:Set3dRenderingEnabled(not md)
                end)
            end
        })
        MenuGroup:AddToggle("FpsBoost", {
            Text = "FPS 加速",
            Default = false,
            Callback = function(mi)
                if mi then
                    if not ls then
                        ls = {
                            Quality = settings().Rendering.QualityLevel,
                            Shadows = Lighting.GlobalShadows,
                            Fog = Lighting.FogEnd
                        }
                    end
                    pcall(function()
                        settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
                    end)
                    Lighting.GlobalShadows = false
                    Lighting.FogEnd = 9000000000
                    for k, v in Workspace:QueryDescendants("ParticleEmitter,Trail,Smoke,Fire,Sparkles,Beam") do
                        pcall(l9, v)
                    end
                else
                    l_()
                end
            end
        })
        MenuGroup:AddToggle("HideUiOnStart", { Text = "启动时隐藏 UI", Default = false })
        MenuGroup:AddLabel("菜单按键"):AddKeyPicker("MenuKeybind", { Default = "RightShift", NoUI = true, Text = "菜单按键" })
        Library.ToggleKeybind = Options.MenuKeybind
        local ScriptGroup = Cd.Settings:AddLeftGroupbox("脚本", "terminal")
        ScriptGroup:AddButton({
            Text = "卸载脚本",
            Func = function()
                Library:Unload()
            end
        })
        table.insert(lq, LocalPlayer.Idled:Connect(function()
            if Toggles.AntiAfk.Value and not Library.Unloaded then
                lA()
            end
        end))
        table.insert(lq, Workspace.DescendantAdded:Connect(function(mz)
            if Toggles.FpsBoost.Value then
                l9(mz)
            end
        end))
        local function mC(mD)
            if lt or Library.Unloaded or not Toggles.AutoReconnect.Value then
                return
            end
            lt = true
            local AG = lu
            local AH_1 = pcall(function()
                if mD then
                    TeleportService:Teleport(game.PlaceId, LocalPlayer)
                else
                    TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
                end
            end)
            if not AH_1 then
                lt = false
                if not mD and AG == lu then
                    task.delay(1.5, function()
                        if AG == lu then
                            mC(true)
                        end
                    end)
                end
            end
        end
        table.insert(lq, TeleportService.TeleportInitFailed:Connect(function(mV)
            local AO
            if mV == LocalPlayer and lt then
                lt = false
                AO = lu
                task.delay(3, function()
                    if AO == lu then
                        mC(true)
                    end
                end)
            end
        end))
        task.spawn(function()
            local RobloxPromptGui = CoreGui:WaitForChild("RobloxPromptGui", 30)
            local AT = RobloxPromptGui and RobloxPromptGui:WaitForChild("promptOverlay", 30)
            if Library.Unloaded or not AT then
                return
            end
            table.insert(lq, AT.ChildAdded:Connect(function(m9)
                if m9.Name == "ErrorPrompt" then
                    mC(false)
                end
            end))
        end)
        local ni = task.spawn(function()
            while not Library.Unloaded do
                if Toggles.AntiGameplayPause.Value then
                    onAntiGameplayPause(true)
                end
                local AZ = Toggles.AntiAfk.Value and os.clock() - lw >= 60
                if AZ then
                    lA()
                end
                task.wait(1)
            end
        end)
        sD.Track(function()
            lu += 1
            for k, v in lq do
                v:Disconnect()
            end
            pcall(task.cancel, ni)
            onAntiGameplayPause(false)
            l_()
            pcall(function()
                RunService:Set3dRenderingEnabled(true)
            end)
        end)
    end
    Cp_5()
    local function Cp_6()
        local B5, B6, B7, B8
        ThemeManager:SetLibrary(Library)
        ThemeManager:SetFolder("Jianke")
        ThemeManager:SaveDefault("Evil Hello Kitty")
        ThemeManager:ApplyToTab(Cd.Settings)
        SaveManager:SetLibrary(Library)
        SaveManager:IgnoreThemeSettings()
        SaveManager:SetIgnoreIndexes({ "MenuKeybind", "SaveManager_ImportSource" })
        SaveManager:SetFolder("Jianke/DinoEvolution")
        local B9 = SaveManager:BuildConfigSection(Cd.Settings)
        B7 = function(nA, nB)
            local A8_1 = (nA == "Toggle" and Toggles or Options)[nB]
            local A7_2 = type(A8_1) == "table" and A8_1.Type == nA
            return A7_2 and A8_1 or nil
        end
        B5 = function(nK, nL)
            local Type = nL.Type
            if Type == "Toggle" then
                return { idx = nK, type = "Toggle", value = nL.Value == true }
            elseif Type == "Slider" then
                return { idx = nK, type = "Slider", value = tostring(nL.Value) }
            elseif Type == "Dropdown" then
                return { idx = nK, type = "Dropdown", multi = nL.Multi == true, value = nL.Value }
            elseif Type == "Input" then
                local Bf = nL.Value or ""
                return { idx = nK, type = "Input", text = tostring(Bf) }
            elseif Type == "ColorPicker" then
                return { idx = nK, type = "ColorPicker", value = nL.Value:ToHex(), transparency = nL.Transparency }
            elseif Type == "KeyPicker" then
                return {
                    idx = nK,
                    type = "KeyPicker",
                    mode = nL.Mode,
                    key = nL.Value,
                    modifiers = nL.Modifiers,
                    toggled = nL.Toggled
                }
            else
                return nil
            end
        end
        B8 = function()
            local Bo = {}
            for i, v in ipairs({ Toggles, Options }) do
                for k, v in pairs(v) do
                    local Bp = type(v) == "table" and type(v.Type) == "string" and not SaveManager.Ignore[k]
                    if Bp then
                        local Bp_1 = B5(k, v)
                        if Bp_1 then
                            Bo[#Bo + 1] = Bp_1
                        end
                    end
                end
            end
            table.sort(Bo, function(nV, nW)
                if nV.type ~= nW.type then
                    return nV.type < nW.type
                end
                return nV.idx < nW.idx
            end)
            return { objects = Bo }
        end
        B6 = function(nY)
            local BI
            BI = nil
            local BJ = type(nY) ~= "table" or type(nY.idx) ~= "string"
            local BN = if BJ then 1 else 0
            local BL = 1587 * BN + 1480 * (1 - BN)
            local BM = 608 * BN + 2030 * (1 - BN)
            if not ((BL * 3249 + BM * 177 + BL * BM) % 16777213 == 6228675) then
                BJ = type(nY.type) ~= "string"
            end
            if not BJ then
                BJ = SaveManager.Ignore[nY.idx]
            end
            if BJ then
                return false
            end
            BI = B7(nY.type, nY.idx)
            if not BI then
                return false
            end
            local BJ_1 = pcall(function()
                if nY.type == "Input" then
                    if type(nY.text) ~= "string" then
                        return
                    end
                    BI:SetValue(nY.text)
                elseif nY.type == "ColorPicker" then
                    BI:SetValueRGB(Color3.fromHex(nY.value), nY.transparency)
                elseif nY.type == "KeyPicker" then
                    BI:SetValue({ nY.key, nY.mode, nY.modifiers })
                    if nY.mode == "Toggle" and nY.toggled ~= nil then
                        BI.Toggled = nY.toggled
                        BI:Update()
                    end
                else
                    BI:SetValue(nY.value)
                end
            end)
            return BJ_1
        end
        B9:AddDivider()
        SaveManager:LoadAutoloadConfig()
        if Toggles.HideUiOnStart.Value then
            Library:Toggle(false)
        end
    end
    Cp_6()
end
tc()
