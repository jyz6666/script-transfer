-- RB0016 +1 Fat Per Click 新模板转换版（适配层修复）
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
	-- 缺失开关/选项自动哑对象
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
			LoadingSubtitle = "+1 Fat Per Click",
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


local ip
local iL
local is
local iO
local iv
local iR
local Label
local iU
local Library
local ih
local onClickNow
local i_
local ik
local iH
local i2
local io
local onBuyBoostsNow
local Options
local iN
local iu
local h5
local ix
local iA
local connection
local RequestPets
local ig
local iZ
local iD
local ij
local onBuyUpgradesNow
local iJ
local connection2
local im
local iq
local onGoToBestTable
local EquipBestTitle
local onHatchNow
local ja
local h7
local Toggles
local onEquipBestNow
local ia
local iV
local iz
local ie
local VirtualUser
local onBuyBestFoodNow
local iF
local i0
local il
local iI
local function worker8()
    while not Library.Unloaded do
        if iF("AutoUpgrades") then
            onBuyUpgradesNow()
        end
        task.wait(is("UpgradeDelay", 2))
    end
end
local function worker13()
    while not Library.Unloaded do
        if iF("AutoEquipTitle") then
            iL()
        end
        task.wait(is("TitleDelay", 5))
    end
end
local function worker12()
    while not Library.Unloaded do
        if iF("AutoRollTitles") then
            i_()
        end
        task.wait(is("RollDelay", 1))
    end
end
local function worker11()
    while not Library.Unloaded do
        if iF("AutoEquipPets") then
            pcall(function()
                RequestPets:FireServer()
            end)
            onEquipBestNow()
        end
        task.wait(is("PetDelay", 3))
    end
end
local function fn79()
    pcall(function()
        ig:FireServer(true)
    end)
end
local function fn135(Z)
    local leaderstats = iU:FindFirstChild("leaderstats")
    local kc = leaderstats and leaderstats:FindFirstChild(Z)
    local kb_1 = kc
    if kc then
        kc = kb_1.Value
    end
    return kc or 0
end
local function fn150()
    local mw_1
    local mv_1
    if identifyexecutor then
        mw_1, mv_1 = identifyexecutor()
        local mx = mw_1 ~= ""
        local my = type(mw_1) == "string" and mx
        if my then
            local mx_1 = type(mv_1) == "string" and mv_1 ~= "" and mw_1 .. " " .. mv_1
            ix = mx_1 or mw_1
        end
    end
end
local function fn194()
    h7(Toggles.RemoveHatchAnim.Value)
end
local function onCopyJoinScript_JobID()
    local eg = string.format('game:GetService("TeleportService"):TeleportToPlaceInstance(%d, "%s", game:GetService("Players").LocalPlayer)', game.PlaceId, h5)
    ip(eg, "Copied join script to clipboard")
end
local function worker5()
    while not Library.Unloaded do
        if iF("AutoRebirth") then
            iI()
        end
        task.wait(is("RebirthDelay", 3))
    end
end
local function worker9()
    while not Library.Unloaded do
        if iF("AutoBoosts") then
            onBuyBoostsNow()
        end
        task.wait(is("BoostDelay", 2))
    end
end
local function worker2()
    while not Library.Unloaded do
        task.wait(2)
        if iF("AntiAfk") then
            local mW = tick() - iH
            local mX = tick() - iD
            if mW >= 300 and mX >= 60 then
                pcall(iq)
            else
                if mW < 300 and mX >= 300 then
                    pcall(iq)
                end
            end
        end
    end
end
local function fn230()
    i2 = {}
    if not im or not im.Tables then
        return
    end
    for i, descendant in ipairs(workspace:GetDescendants()) do
        local k2_1 = descendant:IsA("TextLabel") and descendant.Name == "Name" and im.Tables[descendant.Text]
        if k2_1 then
            local Model = descendant:FindFirstAncestorWhichIsA("Model")
            if Model then
                i2[descendant.Text] = Model
            end
        end
    end
end
local function fn263()
    local lW = iu and iu.RollCost and ih("Wins") < iu.RollCost
    if lW then
        return
    end
    pcall(function()
        iO:FireServer()
    end)
end
local function worker7()
    while not Library.Unloaded do
        if iF("AutoFood") then
            onBuyBestFoodNow()
        end
        task.wait(is("FoodDelay", 5))
    end
end
local function fn313()
    local FatValue = iU:FindFirstChild("FatValue")
    return FatValue and FatValue.Value or 0
end
local function fn326()
    pcall(function()
        ig:FireServer(false)
    end)
end
local function worker()
    local mE_1
    while true do
        task.wait(1)
        if Library.Unloaded then
            break
        end
        local mD = math.floor(os.clock() - iV)
        if mD < 60 then
            mE_1 = mD .. "s"
        elseif mD < 3600 then
            mE_1 = string.format("%dm %ds", mD // 60, mD % 60)
        else
            mE_1 = string.format("%dh %dm", mD // 3600, mD % 3600 // 60)
        end
        Label:SetText(i0("会话时长", mE_1, iJ))
    end
end
local function fn346()
    connection:Disconnect()
    connection2:Disconnect()
    h7(false)
end
local function fn347()
    pcall(function()
        EquipBestTitle:FireServer()
    end)
end
local function fn352(cd)
    local lA_1
    local lz = ij and ij.getTraitMultiplier
    local lz_1
    if lz then
        lz_1, lA_1 = pcall(ij.getTraitMultiplier, cd)
        local lB = lz_1 and tonumber(lA_1)
        if lB then
            return lA_1
        end
        return 1
    end
    return 1
end
local function fn354(dd)
    local lZ = Toggles[dd]
    return lZ ~= nil and lZ.Value == true
end
local function worker10()
    while not Library.Unloaded do
        if iF("AutoHatch") then
            onHatchNow()
        end
        task.wait(is("HatchDelay", 1))
    end
end
local function onInputChanged(e_)
    local UserInputType = e_.UserInputType
    local mR = UserInputType == Enum.UserInputType.MouseMovement
    local mV = if mR then 1 else 0
    local mT = 2268 * mV + 3030 * (1 - mV)
    local mU = 3694 * mV + 1348 * (1 - mV)
    if not ((mT * 128 + mU * 2796 + mT * mU) % 16777213 == 2219507) then
        mR = UserInputType == Enum.UserInputType.Gamepad1
    end
    if mR then
        iH = tick()
    end
end
local function fn391(n)
    local j9_1
    local j8_1
    if not n then
        return nil
    end
    j8_1, j9_1 = pcall(require, n)
    if j8_1 then
        return j9_1
    end
    return nil
end
local function fn406(c4, c5, c6)
    return string.format("<b>%s</b> %s %s", c4, ja("-", "#5a6070"), ja(c5, c6))
end
local function worker4()
    while not Library.Unloaded do
        local m0 = iF("AutoWin") and not iU:GetAttribute("AutoWins")
        if m0 then
            iv()
        end
        task.wait(is("WinDelay", 1))
    end
end
local function onOnClientEvent(b7, b8, b9)
    if type(b7) == "table" then
        io = b7
    end
    if tonumber(b9) then
        ik = tonumber(b9)
    end
end
local function fn478(di, dj)
    local l1 = Options[di]
    local l2 = l1 and tonumber(l1.Value)
    return l2 or dj
end
local function fn508()
    if not Toggles.AutoWin.Value then
        il()
    end
end
local function fn529()
    local Character = iU.Character
    if not Character then
        return nil
    end
    local Tool = Character:FindFirstChildOfClass("Tool")
    local kh_1 = Tool and Tool:GetAttribute("FatPerClick")
    if kh_1 then
        return Tool
    end
    return nil
end
local function fn532(dp)
    local l4 = Options[dp]
    return l4 and l4.Value or {}
end
local function onUnload()
    Library:Unload()
end
local function fn571(U, V)
    return U.amount < V.amount
end
local function fn580(cV, cW)
    if setclipboard then
        setclipboard(cV)
    elseif toclipboard then
        toclipboard(cV)
    end
    Library:Notify(cW)
end
local function fn583()
    local kF_1
    local kE_1
    if not iA then
        return
    end
    local kD = iU:GetAttribute("Level")
    if not kD then
        kE_1, kF_1 = pcall(iA.GetLevelInfo, iZ())
        kD = kE_1 and kF_1 or 0
    end
    local kE_3 = iA.RebirthLevelReq(ih("Rebirths"))
    if kE_3 <= (kD or 0) then
        pcall(function()
            ia:FireServer()
        end)
    end
end
local function onInputBegan()
    iH = tick()
end
local function fn650()
    if not workspace.CurrentCamera then
        return
    end
    VirtualUser:Button2Down(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
    task.wait(0.1)
    VirtualUser:Button2Up(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
    iD = tick()
end
local function fn652(c1, c2)
    return string.format('<font color="%s">%s</font>', c2, c1)
end
local function fn655()
    local lf_1
    local le_1
    if not im or not im.Tables then
        return nil
    end
    local ld_1 = ih("Rebirths")
    lf_1, le_1 = nil, nil
    for k, v in pairs(im.Tables) do
        if not v.admin then
            local lg = false
            if v.gate == "open" then
                lg = true
            elseif v.gate == "rebirth" then
                lg = (v.rebirths or 0) <= ld_1
            elseif v.gate == "gamepass" then
                lg = iz(v.passId)
            end
            local lh_2 = lg
            if lh_2 then
                lh_2 = not le_1 or (v.mult or 0) > le_1
            end
            if lh_2 then
                lf_1 = k
                le_1 = v.mult or 0
            end
        end
    end
    return lf_1
end
local function worker6()
    while not Library.Unloaded do
        if iF("AutoTables") then
            onGoToBestTable()
        end
        task.wait(is("TableDelay", 2))
    end
end
local function worker3()
    while not Library.Unloaded do
        if iF("AutoClick") then
            onClickNow()
        end
        task.wait(is("ClickDelay", 0.1))
    end
end
h5 = nil
h7 = nil
Label = nil
ia = nil
connection = nil
ie = nil
ig = nil
ih = nil
onBuyBestFoodNow = nil
ij = nil
ik = nil
il = nil
im = nil
io = nil
ip = nil
iq = nil
Options = nil
is = nil
onHatchNow = nil
iu = nil
iv = nil
Toggles = nil
ix = nil
iz = nil
iA = nil
Library = nil
iD = nil
onClickNow = nil
iF = nil
iH = nil
iI = nil
iJ = nil
onBuyBoostsNow = nil
iL = nil
EquipBestTitle = nil
iN = nil
iO = nil
onEquipBestNow = nil
iR = nil
iU = nil
local h4, h6, h8, ic, iy, iC, iG, iQ, iS, iT
iV = nil
RequestPets = nil
VirtualUser = nil
iZ = nil
i_ = nil
i0 = nil
onBuyUpgradesNow = nil
i2 = nil
connection2 = nil
onGoToBestTable = nil
ja = nil
local iX, i3, MarketplaceService, i6, i8, i9, jj, jk, jl, jm, jo, jp
local jd_1, jd_4
MarketplaceService, VirtualUser, iU, iR, iN, iA, iy, iu = nil, nil, nil, nil, nil, nil, nil, nil
local Players = game:GetService("Players")
local AccountGroup
local jg = game:GetService("ReplicatedStorage")
MarketplaceService = game:GetService("MarketplaceService")
local UserInputService = game:GetService("UserInputService")
VirtualUser = game:GetService("VirtualUser")
iU = Players.LocalPlayer
local jh = "+1 Fat Per Click"
iN = "https://rscripts.net/@Jianke"
local Shared = jg:FindFirstChild("Shared")
local je_5
iA = fn391(jg:FindFirstChild("FoodConfig"))
iy = fn391(jg:FindFirstChild("PetConfig"))
fn391(jg:FindFirstChild("UpgradeConfig"))
iu = fn391(jg:FindFirstChild("TitleConfig"))
local jb_1 = Shared and Shared:FindFirstChild("TableConfig")
im = fn391(jb_1)
local jb_2 = Shared and Shared:FindFirstChild("TraitConfig")
ij, ig, ia, h6, h4, i8, i6, i3, jj, RequestPets, iT, iS, iO, EquipBestTitle, jm, jl, jk, jd_1 = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
local jc = 2
repeat
    local je_1 = (jc * 1 + 2) % 5 + 1
    if je_1 <= 3 then
        if je_1 <= 2 then
            if je_1 <= 1 then
                if jc * 131107847 + 3 + 7 <= jc * 131107847 + 3 + 7 + 2 then
                    i8 = jg:WaitForChild("HatchResult")
                    i6 = jg:WaitForChild("EquipPet")
                    i3 = jg:WaitForChild("UnequipPet")
                    jj = jg:WaitForChild("PetsUpdated")
                    RequestPets = jg:WaitForChild("RequestPets")
                else
                    jj = RequestPets:WaitForChild("HatchResult")
                    jg = RequestPets:WaitForChild("EquipPet")
                    i6 = RequestPets:WaitForChild("UnequipPet")
                    i8 = RequestPets:WaitForChild("PetsUpdated")
                    i3 = RequestPets:WaitForChild("RequestPets")
                end
                jc = (jc + 16) % 20
            else
                if jc * 126325665 + 13 + 2 >= jc * 126325665 + 13 + 2 + 1 then
                    iS = EquipBestTitle:WaitForChild("BuyUpgrade")
                    iO = EquipBestTitle:WaitForChild("BuyBoost")
                    jg = EquipBestTitle:WaitForChild("RollTitle")
                    iT = EquipBestTitle:WaitForChild("EquipBestTitle")
                else
                    iT = jg:WaitForChild("BuyUpgrade")
                    iS = jg:WaitForChild("BuyBoost")
                    iO = jg:WaitForChild("RollTitle")
                    EquipBestTitle = jg:WaitForChild("EquipBestTitle")
                end
                jc = (jc + 16) % 20
            end
        else
            if jc * 20554445 + 6 + 1 <= jc * 20554445 + 6 + 1 + 5 then
                jm = { "Walkspeed", "TrainingRate", "ClickRate" }
                jl = { "Damage", "Wins", "Luck" }
                jk = {}
            else
                jk = { "ClickRate", "Walkspeed", "TrainingRate" }
                jm = { "Luck", "Wins", "Damage" }
                jl = {}
            end
            jc = (jc + 16) % 20
        end
    elseif je_1 <= 4 then
        if (jk or not i8 or (not EquipBestTitle or jd_1)) and (not ia and not ia or (EquipBestTitle or not EquipBestTitle)) and not ((jk or not i8 or (not EquipBestTitle or jd_1)) and (not ia and not ia or (EquipBestTitle or not EquipBestTitle))) then
            iy = jd_1
        else
            jd_1 = iy
        end
        jc = (jc + 1) % 20
    else
        local je_2 = (vector.create((jc * 6 + 9) % 11 + 1, (jc * 3 + 11) % 13 + 1, (jc * 14 + 8) % 17 + 1))
        local jn_1 = (vector.create((jc * 4 + 3) % 11 + 1, (jc * 7 + 6) % 13 + 1, (jc * 10 + 1) % 17 + 1))
        jo = (vector.create((jc * 4 + 4) % 11 + 1, (jc * 10 + 6) % 13 + 1, (jc * 11 + 10) % 17 + 1))
        jp = (vector.create((jc * 1 + 6) % 11 + 1, (jc * 2 + 3) % 13 + 1, (jc * 9 + 1) % 17 + 1))
        if vector.dot(vector.cross(je_2, jn_1), (vector.cross(jo, jp))) == vector.dot(je_2, jo) * vector.dot(jn_1, jp) - vector.dot(je_2, jp) * vector.dot(jn_1, jo) + 5 then
            ig = fn391(jg)
            h4 = ij:WaitForChild("AutoWinsToggle")
            h6 = ij:WaitForChild("DoRebirth")
            jb_2 = ij:WaitForChild("EquipFood")
            ia = ij:WaitForChild("HatchEgg")
        else
            ij = fn391(jb_2)
            ig = jg:WaitForChild("AutoWinsToggle")
            ia = jg:WaitForChild("DoRebirth")
            h6 = jg:WaitForChild("EquipFood")
            h4 = jg:WaitForChild("HatchEgg")
        end
        jc = (jc + 16) % 20
    end
until (jc * 11 + 5) % 20 == 2
if jd_1 then
    jd_1 = iy.EGGS
end
if jd_1 then
    local jb_3 = {}
    for k, v in pairs(iy.EGGS) do
        local jc_1 = type(v) == "table" and v.cost and v.cost.kind == "wins"
        if jc_1 then
            local insert = table.insert
            local jd_2 = tonumber(v.cost.amount) or 0
            insert(jb_3, { key = k, amount = jd_2 })
        end
    end
    local je_3 = 7
    repeat
        if je_3 * 90568779 + 11 + 5 <= je_3 * 90568779 + 11 + 5 + 2 then
            table.sort(jb_3, fn571)
        else
            table.sort(jb_3, fn571)
        end
        je_3 = (je_3 + 4) % 8
    until (je_3 * 1 + 3) % 8 == 6
    for i, v in ipairs(jb_3) do
        table.insert(jk, v.key)
    end
end
ic, iC, i2, io, ik, Library, Toggles, Options, iJ, ih, iZ, iQ, onClickNow, iv, il, h7, iI, onBuyBestFoodNow, iz, iX, iG, onGoToBestTable, i9, onEquipBestNow, i_, iL, ip, ie, ja, i0, iF, is, h8, onBuyUpgradesNow, onBuyBoostsNow, onHatchNow = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
ih = fn135
iZ = fn313
iQ = fn529
onClickNow = function()
    local kn = iQ()
    if kn then
        pcall(function()
            kn:Activate()
        end)
    end
end
iv = fn79
il = fn326
ic = nil
h7 = function(aA)
    if aA then
        if ic then
            return
        end
        ic = {}
        if typeof(getconnections) == "function" then
            for i, v in ipairs(getconnections(i8.OnClientEvent)) do
                local kw = v
                pcall(function()
                    kw:Disable()
                end)
                table.insert(ic, kw)
            end
        end
        pcall(function()
            iU:SetAttribute("EggHatching", false)
        end)
    elseif ic then
        for i, v in ipairs(ic) do
            local kC = v
            pcall(function()
                kC:Enable()
            end)
        end
        ic = nil
    end
end
iI = fn583
onBuyBestFoodNow = function()
    local kL
    if not iA or not iA.Foods then
        return
    end
    local kM_1 = ih("Wins")
    local kN = ih("Rebirths")
    kL = nil
    for i, v in ipairs(iA.Foods) do
        local kO = not v.gamepass
        if kO ~= false then
            kO = not v.dailyReward
        end
        if kO then
            kO = (v.requiredWins or 0) <= kM_1
        end
        if kO then
            kO = (v.requiredRebirths or 0) <= kN
        end
        if kO then
            local kO_1 = not kL
            if not kO_1 then
                kO_1 = (v.fatPerClick or 0) > (kL.fatPerClick or 0)
            end
            if kO_1 then
                kL = v
            end
        end
    end
    if not kL then
        return
    end
    local kM_2 = iQ()
    if kM_2 and kM_2.Name == kL.name then
        return
    end
    pcall(function()
        h6:FireServer(kL.name)
    end)
end
iC = {}
iz = function(be)
    if be == nil then
        return false
    end
    if iC[be] == nil then
        iC[be] = false
        task.spawn(function()
            local kZ_1
            local kY_1
            kY_1, kZ_1 = pcall(function()
                return MarketplaceService:UserOwnsGamePassAsync(iU.UserId, be)
            end)
            local kY_2 = kY_1 and kZ_1 or false
            iC[be] = kY_2
        end)
    end
    return iC[be]
end
i2 = {}
iX = fn230
iG = fn655
onGoToBestTable = function()
    local ls
    local lq
    local lt
    local lr
    lq = nil
    lr = nil
    ls = nil
    lt = nil
    local lu = iG()
    local lu_2
    if not lu then
        return
    end
    if iU:GetAttribute("Training") == lu then
        return
    end
    ls = i2[lu]
    if not ls or not ls.Parent then
        iX()
        ls = i2[lu]
    end
    if not ls then
        return
    end
    local Character = iU.Character
    local lv_1 = Character and Character:FindFirstChild("HumanoidRootPart")
    lq = lv_1
    if not lq then
        return
    end
    lu_2, lr, lt = pcall(function()
        return ls:GetBoundingBox()
    end)
    if not lu_2 or not lr then
        return
    end
    pcall(function()
        lq.CFrame = CFrame.new(lr.X, lr.Y + lt.Y / 2 + 3, lr.Z)
    end)
end
io = {}
ik = 0
jj.OnClientEvent:Connect(onOnClientEvent)
i9 = fn352
onEquipBestNow = function()
    if #io == 0 or ik <= 0 then
        return
    end
    local lH_1 = table.clone(io)
    table.sort(lH_1, function(cp, cq)
        local lD = cp.mult or 0
        local lE = lD * i9(cp.traits)
        local lF = cq.mult or 0
        return lE > lF * i9(cq.traits)
    end)
    local lI = {}
    local lJ = math.min(ik, #lH_1)
    local lN = 1
    while lN <= lJ do
        local lO = lN
        lI[lH_1[lO].id] = true
        lN += 1
    end
    for i, v in ipairs(lH_1) do
        local lV = v
        if lI[lV.id] and not lV.equipped then
            pcall(function()
                i6:FireServer(lV.id)
            end)
        else
            if not lI[lV.id] and lV.equipped then
                pcall(function()
                    i3:FireServer(lV.id)
                end)
            end
        end
    end
end
i_ = fn263
local fn51 = function() end -- 清理残留引用兜底
iL = fn347
Library = __BY_Library
local ThemeManager = __BY_ThemeManager
jg = __BY_SaveManager
Toggles = Library.Toggles
Options = Library.Options
ip = fn580
ie = fn51 -- fn51定义已清理删除且ie未被调用,空函数兜底
ja = fn652
i0 = fn406
local jq = "#7fd47f"
jp = "#6ec1ff"
iJ = "#e8a34d"
jo = "#8b93a3"
iF = fn354
is = fn478
h8 = fn532
onBuyUpgradesNow = function()
    for k, v in pairs(h8("Upgrades")) do
        local mc = k
        if v then
            pcall(function()
                iT:FireServer(mc)
            end)
        end
    end
end
onBuyBoostsNow = function()
    for k, v in pairs(h8("Boosts")) do
        local mj = k
        if v then
            pcall(function()
                iS:FireServer(mj)
            end)
        end
    end
end
onHatchNow = function()
    local mm, mn
    mm = Options.Egg and Options.Egg.Value
    if not mm or mm == "" or not iy or not iy.EGGS then
        return
    end
    local mo_2 = iy.EGGS[mm]
    if not mo_2 or not mo_2.cost or mo_2.cost.kind ~= "wins" then
        return
    end
    mn = is("HatchCount", 1)
    local mp_1 = ih("Wins")
    if mp_1 < (mo_2.cost.amount or 0) * mn then
        return
    end
    pcall(function()
        h4:FireServer(mm, mn)
    end)
end
local Window = Library:CreateWindow({
    Title = "剑客",
    Footer = { { Text = iR, Copyable = true }, "|", jh },
    Icon = 12645376577,
    NotifySide = "Right",
    ShowCustomCursor = false,
    CornerRadius = 10
})
local jr = {}
local MainTab = Window:AddTab("主页", "gamepad-2")
jr.Settings = Window:AddTab("设置", "settings")
MainTab:SetSubTabAlignment("Center")
jr.Clicker = MainTab:AddSubTab("点击器", "mouse-pointer-click")
jr.Economy = MainTab:AddSubTab("经济", "coins")
jr.Pets = MainTab:AddSubTab("宠物", "paw-print")
jr.Titles = MainTab:AddSubTab("称号", "crown")
ix, AccountGroup, je_5, Label, h5, jd_4 = nil, nil, nil, __BY_DummyGroup:AddLabel(""), nil, nil -- Label哑标签: worker每秒SetText不nil
local jc_3 = 22
repeat
    local jf_2 = (jc_3 * 1 + 0) % 3 + 1
    if jf_2 <= 2 then
        if jf_2 <= 1 then
            local jf_3 = {
                "iyndlj",
                "cwnfaw",
                "ihqlyuxqbcx",
                "rjglilwg",
                "hxdxym",
                "uehx",
                "yscf",
                "ekwytvhen",
                "fbwcuvltobd"
            }
            local nx = jc_3
            jj = jf_3[nx % 9 + 1]
            if jj:len() <= jj:reverse():rep(nx % 3 + 2):len() then
                jd_4 = #h5 > 18
            else
                h5 = #jd_4 > 18
            end
            jc_3 = (jc_3 + 10) % 24
        else
            if (jc_3 * 2 + 7) * 4 % 3 == ((jc_3 * 2 + 7) * 4 + 0) % 3 then
                ix = "Unknown"
                pcall(fn150)
            else
                iJ = "Unknown"
                pcall(fn150)
                jh = __BY_DummyTab:AddLeftGroupbox("账号", "circle-user")
                jh:AddLabel(i0("用户", ja.Name, jq), true)
                jh:AddLabel(i0("状态", "免密钥", jq), true)
                jh:AddLabel(i0("执行器", iJ, jq), true)
                iU = __BY_DummyTab:AddLeftGroupbox("游戏信息", "gamepad-2")
                iU:AddLabel(i0(ix .. " [" .. tostring(game.PlaceId) .. "]", "", jq), true)
                iU:AddLabel(i0("地点 ID", tostring(game.PlaceId), jq), true)
                je_5 = iU:AddLabel(i0("会话时长", "0s", jq), true)
            end
            jc_3 = (jc_3 + 4) % 24
        end
    else
        local n_ = bit32.rrotate(bit32.bxor(bit32.lrotate(jc_3, 17), string.byte(tostring(Label))), 10)
        if bit32.bxor(bit32.lrotate(bit32.bxor(n_, 921630676), 2), 3686522704) ~= bit32.lrotate(n_, 2) then
            jd_4 = tostring(game.JobId)
        else
            h5 = tostring(game.JobId)
        end
        jc_3 = (jc_3 + 4) % 24
    end
until (jc_3 * 19 + 8) % 24 == 0
if jd_4 then
    local jb_5 = 2
    repeat
        local jc_4 = {
            "xvbdhio",
            "dfbwkl",
            "qqucjw",
            "hwmhwwldexs",
            "ohiqqlh",
            "rmigc",
            "mhpgrddau",
            "rci",
            "ksduo",
            "xtnndkfnapcm",
            "cncildrwi",
            "kltzb",
            "uuunrxayxls"
        }
        if jc_4[(jb_5 * 90 + 20) % 13 + 1] <= jc_4[(jb_5 * 90 + 20) % 13 + 1] then
            jd_4 = string.sub(h5, 1, 18) .. "..."
        else
            h5 = string.sub(jd_4, 1, 18) .. "..."
        end
        jb_5 = (jb_5 + 0) % 4
    until (jb_5 * 3 + 2) % 4 == 0
end
local jb_6 = jd_4 or h5
iV, iH, iD, connection, connection2, iq = nil, nil, nil, nil, nil, nil
iV = os.clock()
task.spawn(worker)
local AutoClickGroup = jr.Clicker:AddLeftGroupbox("自动点击", "mouse-pointer-click")
AutoClickGroup:AddToggle("AutoClick", { Text = "自动点击 (+1 胖)", Default = false })
AutoClickGroup:AddSlider("ClickDelay", { Text = "点击延迟", Default = 0.1, Min = 0.05, Max = 5, Rounding = 2, Suffix = "s" })
AutoClickGroup:AddButton({ Text = "点击现在", Func = onClickNow })
local AutoWinGroup = jr.Clicker:AddLeftGroupbox("自动获胜", "trophy")
AutoWinGroup:AddToggle("AutoWin", { Text = "自动获胜", Default = false })
AutoWinGroup:AddSlider("WinDelay", { Text = "刷新延迟", Default = 1, Min = 0.2, Max = 30, Rounding = 1, Suffix = "s" })
jj = jr.Clicker:AddRightGroupbox("自动重生", "rotate-ccw")
jj:AddToggle("AutoRebirth", { Text = "自动重生", Default = false })
jj:AddSlider("RebirthDelay", { Text = "重生延迟", Default = 3, Min = 1, Max = 120, Rounding = 1, Suffix = "s" })
jj:AddButton({ Text = "重生现在", Func = iI })
local AutoTablesGroup = jr.Clicker:AddRightGroupbox("自动桌子", "table")
AutoTablesGroup:AddToggle("AutoTables", { Text = "自动最佳桌子 (通过重生)", Default = false })
AutoTablesGroup:AddSlider("TableDelay", { Text = "桌子延迟", Default = 2, Min = 0.5, Max = 30, Rounding = 1, Suffix = "s" })
AutoTablesGroup:AddButton({ Text = "前往最佳桌子", Func = onGoToBestTable })
local AutoBuyFoodGroup = jr.Economy:AddLeftGroupbox("自动购买食物", "beef")
AutoBuyFoodGroup:AddToggle("AutoFood", { Text = "自动购买最佳食物", Default = false })
AutoBuyFoodGroup:AddSlider("FoodDelay", { Text = "食物延迟", Default = 5, Min = 1, Max = 120, Rounding = 0, Suffix = "s" })
AutoBuyFoodGroup:AddButton({ Text = "购买最佳食物现在", Func = onBuyBestFoodNow })
local AutoBuyUpgradesGroup = jr.Economy:AddLeftGroupbox("自动购买升级", "arrow-up-circle")
AutoBuyUpgradesGroup:AddToggle("AutoUpgrades", { Text = "自动购买升级", Default = false })
AutoBuyUpgradesGroup:AddDropdown("Upgrades", { Text = "升级到购买", Values = jm, Multi = true, AllowNull = true, Default = {} })
AutoBuyUpgradesGroup:AddSlider("UpgradeDelay", { Text = "升级延迟", Default = 2, Min = 0.5, Max = 60, Rounding = 1, Suffix = "s" })
AutoBuyUpgradesGroup:AddButton({ Text = "购买升级现在", Func = onBuyUpgradesNow })
local AutoBuyBoostsGroup = jr.Economy:AddRightGroupbox("自动购买加速", "zap")
AutoBuyBoostsGroup:AddToggle("AutoBoosts", { Text = "自动购买加速", Default = false })
AutoBuyBoostsGroup:AddDropdown("Boosts", { Text = "加速到购买", Values = jl, Multi = true, AllowNull = true, Default = {} })
AutoBuyBoostsGroup:AddSlider("BoostDelay", { Text = "加速延迟", Default = 2, Min = 0.5, Max = 60, Rounding = 1, Suffix = "s" })
AutoBuyBoostsGroup:AddButton({ Text = "购买加速现在", Func = onBuyBoostsNow })
local AutoHatchEggsGroup = jr.Pets:AddLeftGroupbox("自动孵蛋", "egg")
AutoHatchEggsGroup:AddToggle("AutoHatch", { Text = "自动孵蛋", Default = false })
AutoHatchEggsGroup:AddToggle("RemoveHatchAnim", { Text = "移除孵化动画", Default = false })
AutoHatchEggsGroup:AddDropdown("Egg", { Text = "蛋", Values = jk, Multi = false, AllowNull = true, Default = jk[1] })
AutoHatchEggsGroup:AddSlider("HatchCount", { Text = "蛋每孵化", Default = 1, Min = 1, Max = 3, Rounding = 0 })
AutoHatchEggsGroup:AddSlider("HatchDelay", { Text = "孵化延迟", Default = 1, Min = 0.2, Max = 30, Rounding = 1, Suffix = "s" })
AutoHatchEggsGroup:AddButton({ Text = "孵化现在", Func = onHatchNow })
local AutoEquipPetsGroup = jr.Pets:AddRightGroupbox("自动装备宠物", "paw-print")
AutoEquipPetsGroup:AddToggle("AutoEquipPets", { Text = "自动装备最佳宠物", Default = false })
AutoEquipPetsGroup:AddSlider("PetDelay", { Text = "装备延迟", Default = 3, Min = 0.5, Max = 60, Rounding = 1, Suffix = "s" })
AutoEquipPetsGroup:AddButton({ Text = "装备最佳现在", Func = onEquipBestNow })
local AutoRollTitlesGroup = jr.Titles:AddLeftGroupbox("自动抽取称号", "dices")
AutoRollTitlesGroup:AddToggle("AutoRollTitles", { Text = "自动抽取称号", Default = false })
AutoRollTitlesGroup:AddSlider("RollDelay", { Text = "抽取延迟", Default = 1, Min = 0.3, Max = 30, Rounding = 1, Suffix = "s" })
AutoRollTitlesGroup:AddButton({ Text = "抽取现在", Func = i_ })
local AutoEquipTitlesGroup = jr.Titles:AddRightGroupbox("自动装备称号", "crown")
AutoEquipTitlesGroup:AddToggle("AutoEquipTitle", { Text = "自动装备最佳标题", Default = false })
AutoEquipTitlesGroup:AddSlider("TitleDelay", { Text = "装备延迟", Default = 5, Min = 1, Max = 120, Rounding = 0, Suffix = "s" })
AutoEquipTitlesGroup:AddButton({ Text = "装备最佳标题现在", Func = iL })
local MenuGroup = jr.Settings:AddLeftGroupbox("菜单", "menu")
Library.ToggleKeybind = Options.MenuKeybind
MenuGroup:AddLabel("菜单按键"):AddKeyPicker("MenuKeybind", { Default = "RightShift", NoUI = true, Text = "菜单按键" })
MenuGroup:AddToggle("AntiAfk", { Text = "防挂机", Default = true })
MenuGroup:AddButton({ Text = "卸载", Func = onUnload })
ThemeManager:SetLibrary(Library)
ThemeManager:SetFolder("Jianke")
ThemeManager:SaveDefault("Monochrome")
ThemeManager:ApplyToTab(jr.Settings)
ThemeManager:LoadDefault()
jg:SetLibrary(Library)
jg:IgnoreThemeSettings()
jg:SetIgnoreIndexes({ "MenuKeybind" })
jg:SetFolder("Jianke/plus-one-fat-per-click")
jg:BuildConfigSection(jr.Settings)
jg:LoadAutoloadConfig()
Toggles.AutoWin:OnChanged(fn508)
Toggles.RemoveHatchAnim:OnChanged(fn194)
h7(Toggles.RemoveHatchAnim.Value)
iH = tick()
iD = tick()
pcall(function()
    for i, v in ipairs(getconnections(iU.Idled)) do
        local mN = v
        pcall(function()
            mN:Disable()
        end)
    end
end)
iq = fn650
connection = UserInputService.InputBegan:Connect(onInputBegan)
connection2 = UserInputService.InputChanged:Connect(onInputChanged)
Library:OnUnload(fn346)
task.spawn(worker2)
task.spawn(worker3)
task.spawn(worker4)
task.spawn(worker5)
task.spawn(worker6)
task.spawn(worker7)
task.spawn(worker8)
task.spawn(worker9)
task.spawn(worker10)
task.spawn(worker11)
task.spawn(worker12)
task.spawn(worker13)
iX()
Library:Notify("+1 胖每点击已加载")
