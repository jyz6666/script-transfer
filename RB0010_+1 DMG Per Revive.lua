-- RB0010 +1 DMG Per Revive 新模板转换版（适配层修复）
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
			LoadingSubtitle = "+1 DMG Per Revive",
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


local fns = {}
-- 已删推广/信息函数兜底：fns.fn171/fns.fn316 清理时定义被删、赋值/逐分区调用点残留（tz_8(ox.Farming) 等 8 处），空函数防 attempt to call nil 中断构建致空分区
fns.fn171 = function() end
fns.fn316 = function() end
local tz_3, tz_4, tz_8, tz_10, tz_13, tz_14, tz_16
local mM
local nt
local na
local nS
local mS
local nz
local ng
local nY
local connection
local nF
local nm
local m3
local container
local mL
local m9
local nR
local mR
local ny
local nf
local nX
local mX
local nE
local nl
local TeleportTag
local m2
local nK
local mK
local CollectionService
local m8
local nQ
local mQ
local __jianke_gen
local nW
local Label
local nD
local nk
local n1
local m1
local nJ
local mJ
local connection3
local m7
local VirtualUser
local mP
local nw
local nd
local nV
local mV
local nC
local nj
local n0
local m0
local HttpService
local mI
local np
local m6
local Toggles
local mO
local nv
local nc
local UserInputService
local mU
local n_
local SaveManager
local no
local Library
local nN
local mN
local Workspace
local nb
local Options
local mT
local nA
local nZ
local mZ
local nG
local nn
local m4
local connection2
function fns.onCopyLitecoinAddress()
    nC(n_, "Copied Litecoin address")
end
function fns.fn34()
    return nm:TbMainChallenge():getDataList()
end
function fns.fn62()
    local Character = nk.Character
    local qa = Character and Character:FindFirstChildOfClass("Humanoid")
    return qa
end
function fns.onStepped()
    if Library.Unloaded then
        return
    end
    if Toggles.NoClip and Toggles.NoClip.Value then
        local Character = nk.Character
        if Character then
            for i, descendant in ipairs(Character:GetDescendants()) do
                local qH_2 = descendant:IsA("BasePart") and descendant.CanCollide
                if qH_2 then
                    descendant.CanCollide = false
                end
            end
        end
    end
end
function fns.fn89()
    return not Library.Unloaded and ng.__jianke_gen == __jianke_gen
end
function fns.fn134()
    return nv.Tables:new()
end
function fns.fn160()
    return nn(n1.AtomRebirth)
end
function fns.onCopyBitcoinAddress()
    nC(nW, "Copied Bitcoin address")
end
function fns.fn192()
    if not Toggles.Rebirth.Value then
        task.wait(1)
        return
    end
    local Value = Options.RebirthInterval.Value
    if not mN() then
        task.wait(Value)
        return
    end
    pcall(function()
        local tb = mT() and os.clock() - nz >= 5
        if tb then
            local tb_1 = (nF())
            local tg = if tb_1 then 1 else 0
            local te = 1305 * tg + 3050 * (1 - tg)
            local tf = 462 * tg + 3952 * (1 - tg)
            if not ((te * 2424 + tf * 2679 + te * tf) % 16777213 == 5003928) then
                tb_1 = 0
            end
            local tc = nQ * (tb_1 + 1)
            local tb_2 = mL() or 0
            if tb_2 >= tc then
                nz = os.clock()
                np.rebirth:FireServer()
            end
        end
    end)
    nY()
    task.wait(Value)
end
function fns.fn194()
    task.wait(1)
    if Toggles.AntiGameplayPause.Value then
        m9(true)
    end
end
function fns.onExportConfigToClipboard()
    local r0_1
    local r__1
    r__1, r0_1 = pcall(HttpService.JSONEncode, HttpService, mM())
    if not r__1 then
        Library:Notify("配置编码失败")
        return
    end
    local r__2 = setclipboard or toclipboard
    local r__3 = type(r__2) ~= "function" or not pcall(r__2, r0_1)
    if r__3 then
        Library:Notify("你的执行器不支持复制到剪贴板")
        return
    end
    Library:Notify("配置已复制到剪贴板", 6)
end
function fns.onInputBegan()
    m7 = tick()
end
function fns.fn272()
    if mS then
        if os.clock() - mQ > 150 then
            mS = false
            mS = true
            mQ = os.clock()
            return true
        end
        return false
    end
    mS = true
    mQ = os.clock()
    return true
end
function fns.onCopyEthereumAddress()
    nC(nR, "Copied Ethereum address")
end
function fns.onCopyJoinScript_JobID()
    local c6 = string.format('game:GetService("TeleportService"):TeleportToPlaceInstance(%d, "%s", game:GetService("Players").LocalPlayer)', game.PlaceId, mR)
    nC(c6, "Copied join script to clipboard")
end
function fns.fn320()
    local qp_1
    local qo_1
    if identifyexecutor then
        qp_1, qo_1 = identifyexecutor()
        local qq = qp_1 ~= ""
        local qr = type(qp_1) == "string" and qq
        if qr then
            local qq_1 = type(qo_1) == "string" and qo_1 ~= "" and qp_1 .. " " .. qo_1
            nc = qq_1 or qp_1
        end
    end
end
function fns.fn346(f6)
    local sq = os.clock()
    while true do
        if not (os.clock() - sq < f6) then
            return false
        end
        if not m8() then
            return false
        end
        local Character = nk.Character
        local ss = Character and Character:FindFirstChild("HumanoidRootPart")
        if ss then
            break
        end
        task.wait(0.5)
    end
    return true
end
function fns.fn390()
    local CurrentCamera = Workspace.CurrentCamera
    if not CurrentCamera then
        return
    end
    VirtualUser:Button2Down(Vector2.new(0, 0), CurrentCamera.CFrame)
    task.wait(0.1)
    VirtualUser:Button2Up(Vector2.new(0, 0), CurrentCamera.CFrame)
    m2 = tick()
end
function fns.antiAfkLoop()
    while true do
        if not Library.Unloaded and ng.__jianke_gen == __jianke_gen then
            task.wait(2)
            if Toggles.AntiAfk.Value then
                local tq_1 = tick() - m7
                local tr = tick() - m2
                if tq_1 >= 300 and tr >= 60 then
                    pcall(mP)
                else
                    if tq_1 < 300 and tr >= 300 then
                        pcall(mP)
                    end
                end
            end
            continue
        end
        break
    end
end
function fns.fn425()
    if not Toggles.Fly.Value then
        local qD = na()
        if qD then
            qD.PlatformStand = false
        end
    end
end
function fns.onUnload()
    Library:Unload()
end
function fns.onCopySolanaAddress()
    nC(nE, "Copied Solana address")
end
function fns.fn450(bq)
    nA()
    local pP = nN[bq]
    if not pP then
        return false
    end
    local Character = nk.Character
    local pR = Character and Character:FindFirstChild("HumanoidRootPart")
    if not pR then
        return false
    end
    pR.CFrame = pP * CFrame.new(0, 4, 0)
    return true
end
local function fn458()
    m9(Toggles.AntiGameplayPause.Value)
end
local function fn506()
    local qi = Library.MainFrame
    while true do
        local qj_1 = qi and not qi:IsA("ScreenGui")
        if qj_1 then
            qi = qi.Parent
            continue
        end
        break
    end
    local qj_2 = qi and qi:IsA("ScreenGui")
    if qj_2 then
        qi:SetAttribute("JiankeUI", true)
    end
end
local function fn515()
    return nn(mJ.AtomBattleState)
end
local function fn518()
    local pX = nX() or 0
    return pX == 0
end
local function onRenderStepped(el)
    if Library.Unloaded then
        return
    end
    if Toggles.WalkSpeedEnabled and Toggles.WalkSpeedEnabled.Value then
        local qU_1 = na()
        if qU_1 then
            qU_1.WalkSpeed = Options.WalkSpeed.Value
        end
    end
    if Toggles.Fly and Toggles.Fly.Value then
        local qU_3 = m0()
        local qV = na()
        n0 = Workspace.CurrentCamera or n0
        if qU_3 and qV and n0 then
            qV.PlatformStand = true
            local qV_1 = Vector3.zero
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then
                qV_1 = qV_1 + n0.CFrame.LookVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then
                qV_1 = qV_1 - n0.CFrame.LookVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then
                qV_1 = qV_1 - n0.CFrame.RightVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then
                qV_1 = qV_1 + n0.CFrame.RightVector
            end
            local rc = if UserInputService:IsKeyDown(Enum.KeyCode.Space) then 1 else 0
            if rc == 1 then
                qV_1 = qV_1 + Vector3.new(0, 1, 0)
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
                qV_1 = qV_1 - Vector3.new(0, 1, 0)
            end
            qU_3.Velocity = Vector3.zero
            if qV_1.Magnitude > 0 then
                qU_3.CFrame = qU_3.CFrame + qV_1.Unit * Options.FlySpeed.Value * el
            end
        end
    end
end
local function fn548()
    if not Toggles.ReaperTP.Value then
        task.wait(1)
        return
    end
    local Value = Options.ReaperInterval.Value
    local sO = mV() or math.huge
    local sP = sO <= os.time() and not mI()
    if sP then
        if mN() then
            pcall(function()
                mX("reaper")
            end)
            nY()
        end
    end
    task.wait(Value)
end
local function fn557()
    return nn(mJ.AtomMainLevel)
end
local function fn564()
    local pd = nt()
    local pe = pd and pd.Titles
    local pe_1
    local pd_1 = pe
    if pe then
        pe = pd_1.UnlockedTitles
    end
    local pd_2 = {}
    local pf = pe
    local pf_1
    local pm = if pf then 1 else 0
    local pk = 1388 * pm + 3874 * (1 - pm)
    local pl = 650 * pm + 3731 * (1 - pm)
    if not ((pk * 3243 + pl * 3293 + pk * pl) % 16777213 == 7543934) then
        pf = pd_2
    end
    local pd_3 = pf
    pe_1, pf_1 = -1, nil
    for i, v in ipairs(pd_3) do
        local pd_4 = nV[v]
        if pd_4 and not pd_4.hidden then
            local pd_5 = (pd_4.rarity or 0) * 1000000 + (pd_4.sort or 0)
            if pd_5 > pe_1 then
                pe_1, pf_1 = pd_5, v
            end
        end
    end
    return pf_1
end
local function onCopyUSDTAddress()
    nC(nK, "Copied USDT address")
end
local function fn600(b7, b8)
    return string.format('<font color="%s">%s</font>', b8, b7)
end
local function fn620()
    mS = false
end
local function fn623()
    return nn(mJ.AtomReaperTime)
end
local function worker()
    local qu_1
    while true do
        task.wait(1)
        if Library.Unloaded then
            break
        end
        local qt = math.floor(os.clock() - nS)
        if qt < 60 then
            qu_1 = qt .. "s"
        elseif qt < 3600 then
            qu_1 = string.format("%dm %ds", qt // 60, qt % 60)
        else
            qu_1 = string.format("%dh %dm", qt // 3600, qt % 3600 // 60)
        end
        Label:SetText(m6("会话时长", qu_1, mK))
    end
end
local function onJumpRequest()
    if Library.Unloaded then
        return
    end
    if Toggles.InfJump and Toggles.InfJump.Value then
        local qS_1 = na()
        if qS_1 then
            qS_1:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end
end
local function fn652(e3, e4)
    local Type = e4.Type
    if Type == "Toggle" then
        return { idx = e3, type = "Toggle", value = e4.Value == true }
    elseif Type == "Slider" then
        return { idx = e3, type = "Slider", value = tostring(e4.Value) }
    elseif Type == "Dropdown" then
        return { idx = e3, type = "Dropdown", multi = e4.Multi == true, value = e4.Value }
    elseif Type == "Input" then
        local rx = e4.Value
        local rB = if rx then 1 else 0
        local rz = 3479 * rB + 892 * (1 - rB)
        local rA = 1095 * rB + 3423 * (1 - rB)
        if not ((rz * 3630 + rA * 1766 + rz * rA) % 16777213 == 1594832) then
            rx = ""
        end
        return { idx = e3, type = "Input", text = tostring(rx) }
    elseif Type == "ColorPicker" then
        return { idx = e3, type = "ColorPicker", value = e4.Value:ToHex(), transparency = e4.Transparency }
    elseif Type == "KeyPicker" then
        return {
            idx = e3,
            type = "KeyPicker",
            mode = e4.Mode,
            key = e4.Value,
            modifiers = e4.Modifiers,
            toggled = e4.Toggled
        }
    else
        return nil
    end
end
local function fn674(an)
    return container:WaitForChild(an, 15)
end
local function onOnClientEvent(bM)
    m4 = bM == true
end
local function fn721()
    if not Toggles.WalkSpeedEnabled.Value then
        local qF = na()
        if qF then
            qF.WalkSpeed = 16
        end
    end
end
local function fn722()
    return nm:TbGlobalConfig():rebirthTowerLevelRatio()
end
local function fn811()
    return nn(mJ.AtomTowerLevel)
end
local function fn822()
    if not Toggles.Stages.Value then
        task.wait(1)
        return
    end
    local Value = Options.StagesInterval.Value
    if not mN() then
        task.wait(Value)
        return
    end
    pcall(function()
        local sK = if mT() then 1 else 0
        if sK == 1 then
            local sF = m3() or 0
            local sG = sF + 1
            if nD > 0 then
                sG = math.min(sG, nD)
            end
            local sF_1 = "DeathRoad" .. sG
            mX(sF_1)
        end
    end)
    nY()
    task.wait(Value)
end
local function onInputChanged(eO)
    local UserInputType = eO.UserInputType
    if UserInputType == Enum.UserInputType.MouseMovement or UserInputType == Enum.UserInputType.Gamepad1 then
        m7 = tick()
    end
end
local function fn864()
    local pb_1
    local pa_1
    pa_1, pb_1 = pcall(function()
        return nZ.saveAtom()()
    end)
    if not pa_1 then
        return nil
    end
    return pb_1[tostring(nk.UserId)]
end
local function fn908(ca, cb, cc)
    return string.format("<b>%s</b> %s %s", ca, nb("-", "#5a6070"), nb(cb, cc))
end
local function fn965()
    local pZ = nX() or 0
    return mO[pZ] == true
end
local function fn966()
    ng.__jianke_gen = __jianke_gen + 1000
    ng.Jianke_Library = nil
    if connection then
        connection:Disconnect()
    end
    connection2:Disconnect()
    connection3:Disconnect()
    m9(false)
    local tu = na()
    if tu then
        tu.PlatformStand = false
        tu.WalkSpeed = 16
    end
end
local function fn987()
    if not Toggles.Tower.Value then
        task.wait(1)
        return
    end
    local Value = Options.TowerInterval.Value
    local s5 = nJ > 0
    if s5 then
        local s6_1 = m3() or 0
        s5 = s6_1 < nJ
    end
    if s5 then
        task.wait(Value)
        return
    end
    local s6_3 = mU[Options.TowerLevelAdd and Options.TowerLevelAdd.Value or "Add1"]
    local ta = if s6_3 then 1 else 0
    local s8 = 1225 * ta + 177 * (1 - ta)
    local s9 = 971 * ta + 3603 * (1 - ta)
    if not ((s8 * 3554 + s9 * 1344 + s8 * s9) % 16777213 == 6848149) then
        s6_3 = 0
    end
    local s5_3 = s6_3
    if mN() then
        pcall(m1, 3, s5_3)
        nY()
    end
    task.wait(Value)
end
local function fn1002()
    if not Toggles.DeathKing.Value then
        task.wait(1)
        return
    end
    local Value = Options.DeathInterval.Value
    local s__1 = mU[Options.DeathLevelAdd and Options.DeathLevelAdd.Value or "Add1"] or 0
    if mN() then
        pcall(m1, 1, s__1)
        nY()
    end
    task.wait(Value)
end
local function fn1013()
    local TowerBattle = Workspace:FindFirstChild("TowerBattle")
    local pU = TowerBattle and TowerBattle:FindFirstChild("Pos")
    local pT_1 = pU
    if pU then
        pU = pT_1:FindFirstChild("Player")
    end
    local pT_2 = pU
    if pU then
        pU = pT_2:IsA("BasePart")
    end
    if pU then
        local Character = nk.Character
        local pV = Character and Character:FindFirstChild("HumanoidRootPart")
        if pV then
            pV.CFrame = pT_2.CFrame + Vector3.new(0, 4, 0)
            return true
        end
        return mX("towerEntry")
    end
    return mX("towerEntry")
end
local function onImportConfigFromClipboardTex()
	return nil
end
local function fn1053(bZ, b_)
    if setclipboard then
        setclipboard(bZ)
    elseif toclipboard then
        toclipboard(bZ)
    end
    Library:Notify(b_)
end
local function fn1103()
    if not Toggles.CursedKing.Value then
        task.wait(1)
        return
    end
    local Value = Options.CursedInterval.Value
    local sW_1 = mU[Options.CursedLevelAdd and Options.CursedLevelAdd.Value or "Add1"] or 0
    if mN() then
        pcall(m1, 2, sW_1)
        nY()
    end
    task.wait(Value)
end
local function fn1111()
    if not Toggles.BestTitle.Value then
        task.wait(1)
        return
    end
    local Value = Options.TitleInterval.Value
    if not mN() then
        task.wait(Value)
        return
    end
    pcall(function()
        local tj = nd()
        if tj then
            local tk = nt()
            if (tk and tk.Titles and tk.Titles.EquippedTitle) ~= tj then
                np.equipTitle:FireServer(tj)
            end
        end
    end)
    nY()
    task.wait(Value)
end
local function fn1112()
    local rD = {}
    for i, v in ipairs({ Toggles, Options }) do
        for k, v in pairs(v) do
            local rE = type(v) == "table" and type(v.Type) == "string" and not SaveManager.Ignore[k]
            if rE then
                local rE_1 = mZ(k, v)
                if rE_1 then
                    rD[#rD + 1] = rE_1
                end
            end
        end
    end
    table.sort(rD, function(fh, fi)
        if fh.type ~= fi.type then
            return fh.type < fi.type
        end
        return fh.idx < fi.idx
    end)
    return { objects = rD }
end
local function fn1127()
    local Character = nk.Character
    local qg = Character and Character:FindFirstChild("HumanoidRootPart")
    return qg
end
local function fn1133(eW, eX)
    local rq_1 = (eW == "Toggle" and Toggles or Options)[eX]
    local rp_2 = type(rq_1) == "table" and rq_1.Type == eW
    local rp_3 = rp_2 and rq_1
    local rv = if rp_3 then 1 else 0
    local rt = 1403 * rv + 1762 * (1 - rv)
    local ru = 1220 * rv + 173 * (1 - rv)
    if not ((rt * 3961 + ru * 3296 + rt * ru) % 16777213 == 11290063) then
        rp_3 = nil
    end
    return rp_3
end
local function fn1151(E)
    local o__1
    local oZ_1
    oZ_1, o__1 = pcall(require, E)
    return oZ_1 and o__1
end
local function fn1152()
    for i, child in ipairs(gethui():GetChildren()) do
        local p0 = child:IsA("ScreenGui") and child:GetAttribute("JiankeUI")
        if p0 then
            child:Destroy()
        end
    end
end
local function fn1161()
    local pv = os.clock()
    if pv - nG < 2.5 then
        return
    end
    nG = pv
    table.clear(nN)
    local function pv_1(bf)
        if bf:IsA("BasePart") then
            local attr = bf:GetAttribute("point")
            if attr then
                nN[attr] = bf.CFrame
            end
        end
    end
    if TeleportTag then
        for i, v in ipairs(CollectionService:GetTagged(TeleportTag)) do
            pv_1(v)
        end
    else
        for i, descendant in ipairs(Workspace:GetDescendants()) do
            pv_1(descendant)
        end
    end
end
local function fn1165()
    return nm:TbGlobalConfig():unlockTowerMainLevelRequire()
end
mI = nil
mJ = nil
mK = nil
mL = nil
mM = nil
mN = nil
mO = nil
mP = nil
mQ = nil
mR = nil
mS = nil
mT = nil
mU = nil
mV = nil
Label = nil
mX = nil
connection = nil
mZ = nil
SaveManager = nil
m0 = nil
m1 = nil
m2 = nil
m3 = nil
m4 = nil
Library = nil
m6 = nil
m7 = nil
m8 = nil
m9 = nil
na = nil
nb = nil
nc = nil
nd = nil
__jianke_gen = nil
nf = nil
ng = nil
nj = nil
nk = nil
nl = nil
nm = nil
nn = nil
no = nil
np = nil
connection3 = nil
CollectionService = nil
nt = nil
Workspace = nil
local nh, ni, ns
nv = nil
nw = nil
ny = nil
nz = nil
nA = nil
nC = nil
nD = nil
nE = nil
nF = nil
nG = nil
HttpService = nil
nJ = nil
nK = nil
container = nil
connection2 = nil
nN = nil
Toggles = nil
VirtualUser = nil
nQ = nil
nR = nil
nS = nil
Options = nil
UserInputService = nil
nV = nil
nW = nil
nX = nil
nY = nil
nZ = nil
n_ = nil
n0 = nil
n1 = nil
TeleportTag = nil
local CoreGui, GuiService, nH
CoreGui = nil
GuiService = nil
nH = nil
UserInputService, VirtualUser, HttpService, GuiService, CoreGui, Workspace, CollectionService, nk, ng = nil, nil, nil, nil, nil, nil, nil, nil, nil
local tz_9 = game:GetService("Players")
local tz_11 = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
UserInputService = game:GetService("UserInputService")
VirtualUser = game:GetService("VirtualUser")
HttpService = game:GetService("HttpService")
GuiService = game:GetService("GuiService")
CoreGui = game:GetService("CoreGui")
Workspace = game:GetService("Workspace")
CollectionService = game:GetService("CollectionService")
local tz_5 = tz_9.LocalPlayer
nk = tz_5
local tz_7 = "+1 DMG Per Revive"
ng = getgenv()
tz_9 = ng.__jianke_gen or 0
__jianke_gen, tz_13 = nil, nil
local tz_15 = 13
repeat
    tz_3 = (tz_15 * 1 + 0) % 2 + 1
    if tz_3 <= 1 then
        tz_3 = (vector.create((tz_15 * 6 + 8) % 11 + 1, (tz_15 * 6 + 6) % 13 + 1, (tz_15 * 7 + 14) % 17 + 1))
        local vd = vector.floor(tz_3) + vector.ceil(tz_3 * -1)
        if vector.dot(vd, vd) == 0 then
            tz_13 = ng.Jianke_Library
        else
            ng = tz_13.Jianke_Library
        end
        tz_15 = (tz_15 + 5) % 16
    else
        tz_3 = (vector.create((tz_15 * 2 + 5) % 11 + 1, (tz_15 * 2 + 5) % 13 + 1, (tz_15 * 15 + 16) % 17 + 1))
        tz_8 = (vector.create((tz_15 * 7 + 8) % 11 + 1, (tz_15 * 5 + 5) % 13 + 1, (tz_15 * 10 + 13) % 17 + 1))
        tz_14 = (vector.create((tz_15 * 4 + 7) % 5 + 1, (tz_15 * 3 + 7) % 7 + 1, (tz_15 * 3 + 6) % 9 + 1))
        if math.abs((vector.angle(tz_3, tz_8, tz_14))) - math.abs((vector.angle(tz_8, tz_3, tz_14))) == 2 then
            ng.__jianke_gen = __jianke_gen + 1
            ng = tz_9.__jianke_gen
        else
            ng.__jianke_gen = tz_9 + 1
            __jianke_gen = ng.__jianke_gen
        end
        tz_15 = (tz_15 + 3) % 16
    end
until (tz_15 * 1 + 2) % 16 == 7
if tz_13 then
    tz_9 = 2
    repeat
        tz_15 = {
            "yuhtq",
            "kboetctkya",
            "touwthlu",
            "yids",
            "hwcf",
            "yxgdtxgu",
            "hrvuwvkev",
            "bln",
            "gwkwnqcu",
            "jyylbmsntdf"
        }
        local uW = tz_9
        tz_3 = tz_15[uW % 10 + 1]
        if tz_3:len() >= tz_3:reverse():rep(uW % 3 + 2):len() then
            ng = type(tz_13.Jianke_Library.Unload) == "function"
        else
            tz_13 = type(ng.Jianke_Library.Unload) == "function"
        end
        tz_9 = (tz_9 + 0) % 4
    until (tz_9 * 1 + 2) % 4 == 0
end
if tz_13 then
    pcall(function()
        ng.Jianke_Library:Unload()
    end)
end
Library, SaveManager = nil, nil
Library = __BY_Library
tz_3 = __BY_ThemeManager
SaveManager = __BY_SaveManager
ng.Jianke_Library = Library
tz_13 = fn1151
tz_9 = {}
tz_15 = tz_13(tz_11.common.store.battle) or tz_9
mJ = tz_15
tz_9 = {}
tz_15 = tz_13(tz_11.common.store.rebirth) or tz_9
n1 = tz_15
tz_9 = {}
tz_15 = tz_13(tz_11.common.store.save) or tz_9
nZ = tz_15
tz_9 = {}
tz_15 = tz_13(tz_11.gen_config.tbtitle) or tz_9
nV, nQ, nJ, nD, tz_8, nv = nil, nil, nil, nil, nil, nil
tz_13 = 13
repeat
    tz_9 = (tz_13 * 1 + 1) % 3 + 1
    if tz_9 <= 2 then
        if tz_9 <= 1 then
            tz_9 = (vector.create((tz_13 * 4 + 9) % 11 + 1, (tz_13 * 9 + 2) % 13 + 1, (tz_13 * 7 + 6) % 17 + 1))
            local uO = vector.floor(tz_9) + vector.ceil(tz_9 * -1)
            if vector.dot(uO, uO) == 0 then
                nJ = 0
                nD = 0
            else
                nD = 0
                nJ = 0
            end
            tz_13 = (tz_13 + 22) % 24
        else
            if tz_13 * 34037433 + 7 + 1 <= tz_13 * 34037433 + 7 + 1 + 1 then
                tz_8, nv = pcall(require, tz_11.common.config.schema)
            else
                nv, tz_11 = pcall(require, tz_8.common.config.schema)
            end
            tz_13 = (tz_13 + 4) % 24
        end
    else
        tz_9 = {
            "ycdjk",
            "vbspwpezxux",
            "avbwwmupjxw",
            "qjno",
            "kpepgdpcwj",
            "yykiizau",
            "urihqp",
            "gukbsxtuh",
            "eyeqiwgjz"
        }
        local uX = tz_13
        tz_14 = tz_9[uX % 9 + 1]
        if tz_14:len() <= tz_14:reverse():rep(uX % 3 + 2):len() then
            nV = tz_15
            nQ = 5
        else
            tz_15 = nQ
            nV = 5
        end
        tz_13 = (tz_13 + 13) % 24
    end
until (tz_13 * 11 + 7) % 24 == 3
if tz_8 then
    tz_13, nm, tz_15 = nil, nil, nil
    tz_9 = 8
    repeat
        tz_8 = (tz_9 * 1 + 1) % 2 + 1
        if tz_8 <= 1 then
            if tz_9 * 25526371 + 13 + 5 <= tz_9 * 25526371 + 13 + 5 + 2 then
                tz_15 = tz_13
            else
                tz_13 = tz_15
            end
            tz_9 = (tz_9 + 5) % 16
        else
            local uh = bit32.rrotate(bit32.bxor(bit32.lrotate(tz_9, 11), string.byte(tostring(nm))), 15)
            if bit32.bxor(bit32.lrotate(bit32.bxor(uh, 1196971307), 8), 1481976647) == bit32.lrotate(uh, 8) then
                tz_13, nm = pcall(fns.fn134)
            else
                nm, tz_13 = pcall(fns.fn134)
            end
            tz_9 = (tz_9 + 1) % 16
        end
    until (tz_9 * 13 + 10) % 16 == 0
    if tz_15 then
        tz_15 = nm
    end
    if tz_15 then
        tz_15 = nm.TbGlobalConfig
    end
    if tz_15 then
        tz_9, tz_4 = pcall(fn722)
        tz_14 = tz_9
        if tz_14 then
            tz_9 = 1
            repeat
                if tz_9 * 126271303 + 8 + 7 <= tz_9 * 126271303 + 8 + 7 + 1 then
                    tz_14 = type(tz_4) == "number"
                else
                    tz_4 = type(tz_14) == "number"
                end
                tz_9 = (tz_9 + 4) % 8
            until (tz_9 * 3 + 0) % 8 == 7
        end
        if tz_14 then
            nQ = tz_4
        end
        tz_9, tz_14, tz_8 = nil, nil, nil
        tz_15 = 6
        repeat
            tz_4 = (tz_15 * 1 + 1) % 2 + 1
            if tz_4 <= 1 then
                if (tz_15 * 2 + 3) * 16 % 3 == ((tz_15 * 2 + 3) * 16 + 4) % 3 then
                    tz_9 = tz_8
                else
                    tz_8 = tz_9
                end
                tz_15 = (tz_15 + 9) % 16
            else
                if (tz_15 and not tz_15 and (tz_9 and tz_8) or not tz_8 and not tz_8 and (tz_14 or tz_15) or ((not tz_14 or tz_9) and (tz_15 and not tz_15) or tz_9 and not tz_8 and (not tz_15 or tz_8))) and not (tz_15 and not tz_15 and (tz_9 and tz_8) or not tz_8 and not tz_8 and (tz_14 or tz_15) or ((not tz_14 or tz_9) and (tz_15 and not tz_15) or tz_9 and not tz_8 and (not tz_15 or tz_8))) then
                    tz_14, tz_9 = pcall(fn1165)
                else
                    tz_9, tz_14 = pcall(fn1165)
                end
                tz_15 = (tz_15 + 15) % 16
            end
        until (tz_15 * 13 + 3) % 16 == 9
        if tz_8 then
            tz_9 = 1
            repeat
                tz_15 = (vector.create((tz_9 * 7 + 7) % 11 + 1, (tz_9 * 8 + 6) % 13 + 1, (tz_9 * 1 + 8) % 17 + 1))
                tz_4 = (vector.create((tz_9 * 1 + 8) % 11 + 1, (tz_9 * 9 + 9) % 13 + 1, (tz_9 * 1 + 1) % 17 + 1))
                tz_10 = (vector.create((tz_9 * 1 + 9) % 11 + 1, (tz_9 * 2 + 4) % 13 + 1, (tz_9 * 12 + 9) % 17 + 1))
                tz_16 = (vector.create((tz_9 * 1 + 2) % 11 + 1, (tz_9 * 3 + 1) % 13 + 1, (tz_9 * 6 + 6) % 17 + 1))
                if vector.dot(vector.cross(tz_15, tz_4), (vector.cross(tz_10, tz_16))) == vector.dot(tz_15, tz_10) * vector.dot(tz_4, tz_16) - vector.dot(tz_15, tz_16) * vector.dot(tz_4, tz_10) then
                    tz_8 = type(tz_14) == "number"
                else
                    tz_14 = type(tz_8) == "number"
                end
                tz_9 = (tz_9 + 0) % 4
            until (tz_9 * 1 + 0) % 4 == 1
        end
        if tz_8 then
            nJ = tz_14
        end
    end
    tz_9 = tz_13 and nm and nm.TbMainChallenge
    if tz_9 then
        tz_15, tz_14, tz_8 = nil, nil, nil
        tz_13 = 8
        repeat
            tz_9 = (tz_13 * 1 + 0) % 2 + 1
            if tz_9 <= 1 then
                tz_9 = {
                    "ixemoe",
                    "vqarp",
                    "agxnf",
                    "bwzpmqxohc",
                    "auhcxihlgfv",
                    "knldrxd",
                    "vymxzywpi",
                    "vizbxhehzs",
                    "iduysi"
                }
                local u6 = tz_13
                tz_4 = tz_9[u6 % 9 + 1]
                if tz_4:len() <= tz_4:gsub("(.)", "%1%1", u6 % 3 % 2 + 1):len() then
                    tz_15, tz_14 = pcall(fns.fn34)
                else
                    tz_14, tz_15 = pcall(fns.fn34)
                end
                tz_13 = (tz_13 + 1) % 16
            else
                tz_9 = { "gwceq", "smumdmwim", "qvovsfswo", "xygktdfnfb", "pxduxdylmfr", "ukn", "mnkgsu", "fqtghblix" }
                if tz_9[(tz_13 * 57 + 25) % 8 + 1] <= tz_9[(tz_13 * 57 + 25) % 8 + 1] then
                    tz_8 = tz_15
                else
                    tz_15 = tz_8
                end
                tz_13 = (tz_13 + 15) % 16
            end
        until (tz_13 * 13 + 7) % 16 == 15
        if tz_8 then
            tz_9 = 3
            repeat
                tz_15 = (vector.create((tz_9 * 5 + 6) % 11 + 1, (tz_9 * 8 + 8) % 13 + 1, (tz_9 * 2 + 17) % 17 + 1))
                tz_13 = (vector.create((tz_9 * 5 + 9) % 11 + 1, (tz_9 * 10 + 12) % 13 + 1, (tz_9 * 3 + 4) % 17 + 1))
                tz_4 = (vector.create((tz_9 * 6 + 5) % 11 + 1, (tz_9 * 5 + 11) % 13 + 1, (tz_9 * 1 + 3) % 17 + 1))
                tz_10 = (vector.create((tz_9 * 2 + 6) % 5 + 1, (tz_9 * 1 + 4) % 7 + 1, (tz_9 * 5 + 1) % 9 + 1))
                if vector.dot(vector.cross(tz_15, (vector.cross(tz_13, tz_4))), tz_10) == vector.dot(tz_13 * vector.dot(tz_15, tz_4) - tz_4 * vector.dot(tz_15, tz_13), tz_10) then
                    tz_8 = type(tz_14) == "table"
                else
                    tz_14 = type(tz_8) == "table"
                end
                tz_9 = (tz_9 + 0) % 4
            until (tz_9 * 3 + 3) % 4 == 0
        end
        if tz_8 then
            nD = #tz_14
        end
    end
end
TeleportTag, tz_15, tz_8, tz_13 = nil, nil, nil, nil
tz_9 = 7
repeat
    tz_14 = (tz_9 * 1 + 1) % 3 + 1
    if tz_14 <= 2 then
        if tz_14 <= 1 then
            tz_14 = {
                "pdsfms",
                "xuohhnzva",
                "qwvujpz",
                "bpcrclvgudhr",
                "phmdw",
                "rbafbul",
                "hntp",
                "ack",
                "rhiucxmpr",
                "jutqmfo",
                "zjjrofgrg",
                "ptubfra"
            }
            if tz_14[(tz_9 * 55 + 83) % 12 + 1] <= tz_14[(tz_9 * 55 + 83) % 12 + 1] then
                tz_15, tz_8 = pcall(require, tz_11.common.util["tag-util"])
            else
                tz_11, tz_15 = pcall(require, tz_8.common.util["tag-util"])
            end
            tz_9 = (tz_9 + 7) % 24
        else
            tz_14 = {
                "vccnljkbj",
                "lfyasvsccxop",
                "xfowqzt",
                "aawaaunn",
                "vjximhqckbiy",
                "woqqg",
                "yyesathfod",
                "lkt",
                "jbpzw",
                "xkg",
                "gksvzkpeaz",
                "ogv",
                "irunyjrrdj",
                "egqdmey"
            }
            if tz_14[(tz_9 * 73 + 7) % 14 + 1] < tz_14[(tz_9 * 73 + 7) % 14 + 1] then
                tz_15 = tz_13
            else
                tz_13 = tz_15
            end
            tz_9 = (tz_9 + 19) % 24
        end
    else
        tz_14 = (vector.create((tz_9 * 6 + 8) % 11 + 1, (tz_9 * 2 + 10) % 13 + 1, (tz_9 * 15 + 8) % 17 + 1))
        tz_4 = (vector.create((tz_9 * 6 + 1) % 11 + 1, (tz_9 * 6 + 6) % 13 + 1, (tz_9 * 12 + 16) % 17 + 1))
        local uD = vector.dot(tz_14, tz_4)
        if uD * uD <= vector.dot(tz_14, tz_14) * vector.dot(tz_4, tz_4) then
            TeleportTag = nil
        else
            tz_15 = nil
        end
        tz_9 = (tz_9 + 19) % 24
    end
until (tz_9 * 11 + 11) % 24 == 7
if tz_13 then
    tz_9 = 0
    repeat
        if (tz_9 * 2 + 6) * 7 % 3 == ((tz_9 * 2 + 6) * 7 + 0) % 3 then
            tz_13 = typeof(tz_8) == "table"
        else
            tz_8 = typeof(tz_13) == "table"
        end
        tz_9 = (tz_9 + 0) % 4
    until (tz_9 * 3 + 0) % 4 == 0
end
if tz_13 then
    tz_9 = 0
    repeat
        if (tz_9 * 1 + 3) * 17 % 4 == ((tz_9 * 1 + 3) * 17 + 12) % 4 then
            tz_13 = type(tz_8.TeleportTag) == "string"
        else
            tz_8 = type(tz_13.TeleportTag) == "string"
        end
        tz_9 = (tz_9 + 3) % 4
    until (tz_9 * 3 + 0) % 4 == 1
end
if tz_13 then
    TeleportTag = tz_8.TeleportTag
end
if setthreadidentity then
    setthreadidentity(8)
end
container, ns, np, nN, nG, m4, connection, mO, no, nl, tz_10, mK, n_, nW, nR, nK, nE, ny, nw, nc, Label, mR, tz_4, nn, m3, mV, mL, nX, nF, nt, nd, nA, mX, nH, mT, mI, nC, nj, nb, m6, na, m0 = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
container = tz_11.rbxts_include.node_modules["@rbxts"].remo.src.container
tz_14 = fn674
ns = {
    staticReaperReq = tz_14("staticReaperReq"),
    startTimeLimitChallengeReq = tz_14("startTimeLimitChallengeReq"),
    timeLimitChallengeResult = tz_14("timeLimitChallengeResult")
}
np = { rebirth = tz_14("rebirth"), equipTitle = tz_14("EquipTitle") }
nn = function(as)
    local o2
    local o4_1
    local o3_1, o3_2
    if type(as) ~= "function" then
        return nil
    end
    o3_1, o2 = pcall(function()
        return as()
    end)
    if not o3_1 then
        return nil
    elseif type(o2) ~= "function" then
        return o2
    else
        o3_2, o4_1 = pcall(function()
            return o2()
        end)
        return o3_2 and o4_1 or nil
    end
end
m3 = fn557
mV = fn623
mL = fn811
nX = fn515
nF = fns.fn160
nt = fn864
nd = fn564
nN = {}
nG = 0
nA = fn1161
mX = fns.fn450
nH = fn1013
m4 = nil
connection = ns.timeLimitChallengeResult.OnClientEvent:Connect(onOnClientEvent)
mT = fn518
if (nF and not mV or not nF and nF) and (not mV and nF or not nF and not mV) and not ((nF and not mV or not nF and nF) and (not mV and nF or not nF and not mV)) then
    nC = { [2] = true, [5] = true, [7] = true, [3] = true, [8] = true, [1] = true, [6] = true }
    mO = fn965
    pcall(fn1152)
    mI = fn1053
else
    mO = { [1] = true, [2] = true, [3] = true, [5] = true, [6] = true, [7] = true, [8] = true }
    mI = fn965
    pcall(fn1152)
    nC = fn1053
end
nl = "https://rscripts.net/@Jianke"
nj = fns.fn171
nb = fn600
m6 = fn908
tz_16 = "#7fd47f"
if ((not m3 or (not mR or m3)) and ((not connection or tz_4) and (not mR)) or (connection or not m3 or (tz_4 or not connection)) and (not connection or (not mR or 216))) and not ((not m3 or (not mR or m3)) and ((not connection or tz_4) and (not mR)) or (connection or not m3 or (tz_4 or not connection)) and (not connection or (not mR or 216))) then
    nj = "#6ec1ff"
else
    tz_10 = "#6ec1ff"
end
mK = "#e8a34d"
local oy = "#8b93a3"
n_ = "LSZPqKSsD1x6QXea2H8JS17nXMLnmtew3w"
nW = "bc1qwc9exvcn3ykjqnsa0t9gakuccr494ljjuuqj99"
nR = "0xaE95A405D007a6F858E5d35714111B075fEFb40a"
nK = "0xaE95A405D007a6F858E5d35714111B075fEFb40a"
nE = "Hq5jPHKDKjyHhccc6UULcbYTK6aKBBbTDmHNRXGKBKGp"
local op = "#345d9d"
local on = "#f7931a"
local om = "#627eea"
local ol = "#26a17b"
local oj = "#14f195"
local tz_2 = "#0070ba"
local tz_12 = "#008cff"
na = fns.fn62
m0 = fn1127
tz_9 = Library:CreateWindow({
    Title = "剑客",
    Font = Enum.Font.BuilderSans,
    Footer = { { Text = no, Copyable = true }, "|", tz_7 },
    Icon = 78539693571783,
    NotifySide = "Right",
    ShowCustomCursor = false,
    CornerRadius = 0
})
pcall(fn506)
local ox = {
    Farming = tz_9:AddTab("刷取", "swords"),
    Bosses = tz_9:AddTab("Boss", "skull"),
    Rebirth = tz_9:AddTab("重生", "refresh-cw"),
    Settings = tz_9:AddTab("设置", "settings")
}
local ow = ox.Bosses:AddSubTab("收割者", "skull")
local ov = ox.Bosses:AddSubTab("诅咒国王", "timer")
local ou = ox.Bosses:AddSubTab("死亡国王", "flame")
local ot = ox.Bosses:AddSubTab("死亡塔", "landmark")
local oq = ox.Rebirth:AddSubTab("重生循环", "repeat")
local oo = ox.Rebirth:AddSubTab("称号", "star")
tz_8 = fns.fn316
tz_8(ox.Farming)
tz_8(ox.Settings)
tz_8(ow)
tz_8(ov)
tz_8(ou)
tz_8(ot)
tz_8(oq)
tz_8(oo)
nc = "Unknown"
pcall(fns.fn320)
mR = tostring(game.JobId)
tz_4 = #mR > 18
if tz_4 then
    tz_9 = 1
    repeat
        tz_15 = {
            "mfnzqmtomm",
            "dnthwcbtfn",
            "wnomjqc",
            "oyotxdpvpt",
            "wktvjm",
            "pncxwz",
            "pujotr",
            "qkbhxm",
            "hchvmogxlfq",
            "gysiasbueql",
            "aljwbvorrqc",
            "shdk"
        }
        local ul = tz_9
        tz_5 = tz_15[ul % 12 + 1]
        if tz_5:len() <= tz_5:reverse():rep(ul % 3 + 2):len() then
            tz_4 = string.sub(mR, 1, 18) .. "..."
        else
            mR = string.sub(tz_4, 1, 18) .. "..."
        end
        tz_9 = (tz_9 + 3) % 4
    until (tz_9 * 3 + 2) % 4 == 2
end
tz_9 = tz_4 or mR
nS, Options, Toggles, n0, m7, m2, connection2, connection3, mS, mQ, mU, nz, m9, mP, nh, mZ, mM, nf, m8, mN, nY, ni, m1 = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
tz_15 = tz_9
nS = os.clock()
Label = __BY_DummyGroup:AddLabel("会话时长") -- 信息分区已删，哑标签防 worker 每秒 Label:SetText nil 报错
task.spawn(worker)
local StageProgressionGroup = ox.Farming:AddLeftGroupbox("关卡进度", "route")
StageProgressionGroup:AddToggle("Stages", { Text = "自动进度关卡", Default = false })
StageProgressionGroup:AddSlider("StagesInterval", { Text = "间隔", Default = 2, Min = 0.1, Max = 10, Rounding = 1, Suffix = "s" })
local ReaperGroup = ow:AddLeftGroupbox("收割者", "skull")
ReaperGroup:AddToggle("ReaperTP", { Text = "自动 TP 到收割者关闭冷却", Default = false })
ReaperGroup:AddSlider("ReaperInterval", { Text = "检查间隔", Default = 2, Min = 0.1, Max = 10, Rounding = 1, Suffix = "s" })
local CursedKing_GreenDragonGroup = ov:AddLeftGroupbox("诅咒国王 (绿色龙)", "timer")
CursedKing_GreenDragonGroup:AddToggle("CursedKing", { Text = "自动尝试诅咒国王直到失败", Default = false })
CursedKing_GreenDragonGroup:AddSlider("CursedInterval", { Text = "重试间隔", Default = 30, Min = 1, Max = 120, Rounding = 0, Suffix = "s" })
CursedKing_GreenDragonGroup:AddDropdown("CursedLevelAdd", { Text = "等级添加", Values = { "Add1", "Add5", "Add10", "Add50" }, Default = "Add1" })
local DeathKing_RedDragonGroup = ou:AddLeftGroupbox("死亡国王 (红色龙)", "flame")
DeathKing_RedDragonGroup:AddToggle("DeathKing", { Text = "自动尝试死亡国王直到失败", Default = false })
DeathKing_RedDragonGroup:AddSlider("DeathInterval", { Text = "重试间隔", Default = 30, Min = 1, Max = 120, Rounding = 0, Suffix = "s" })
DeathKing_RedDragonGroup:AddDropdown("DeathLevelAdd", { Text = "等级添加", Values = { "Add1", "Add5", "Add10", "Add50" }, Default = "Add1" })
local DeathTowerGroup = ot:AddLeftGroupbox("死亡塔", "landmark")
DeathTowerGroup:AddToggle("Tower", { Text = "自动进度死亡塔", Default = false })
DeathTowerGroup:AddSlider("TowerInterval", { Text = "重试间隔", Default = 30, Min = 1, Max = 120, Rounding = 0, Suffix = "s" })
DeathTowerGroup:AddDropdown("TowerLevelAdd", { Text = "等级添加", Values = { "Add1", "Add5", "Add10", "Add50" }, Default = "Add1" })
local AutoRebirthGroup = oq:AddLeftGroupbox("自动重生", "repeat")
AutoRebirthGroup:AddToggle("Rebirth", { Text = "自动重生", Default = false })
AutoRebirthGroup:AddSlider("RebirthInterval", { Text = "检查间隔", Default = 2, Min = 0.1, Max = 10, Rounding = 1, Suffix = "s" })
tz_4 = oo:AddLeftGroupbox("自动标题", "star")
tz_4:AddToggle("BestTitle", { Text = "自动装备最佳标题", Default = false })
tz_4:AddSlider("TitleInterval", { Text = "检查间隔", Default = 3, Min = 0.1, Max = 10, Rounding = 1, Suffix = "s" })
__BY_DummyGroup:AddSlider("WalkSpeed", { Text = "移速数值", Default = 32, Min = 16, Max = 250, Rounding = 0 })
__BY_DummyGroup:AddSlider("FlySpeed", { Text = "飞行速度", Default = 60, Min = 10, Max = 400, Rounding = 0 })
m9 = function(dO)
    pcall(function()
        GuiService:SetGameplayPausedNotificationEnabled(not dO)
    end)
    pcall(function()
        local RobloxNetworkPauseNotificati = CoreGui:FindFirstChild("RobloxNetworkPauseNotification")
        if RobloxNetworkPauseNotificati then
            RobloxNetworkPauseNotificati.Enabled = not dO
        end
    end)
    if not dO then
        return
    end
    pcall(function()
        if sethiddenproperty then
            sethiddenproperty(nk, "GameplayPaused", false)
        else
            nk.GameplayPaused = false
        end
    end)
end
Options = Library.Options
Toggles = Library.Toggles
Toggles.AntiGameplayPause:OnChanged(fn458)
Toggles.Fly:OnChanged(fns.fn425)
Toggles.WalkSpeedEnabled:OnChanged(fn721)
RunService.Stepped:Connect(fns.onStepped)
UserInputService.JumpRequest:Connect(onJumpRequest)
n0 = Workspace.CurrentCamera
RunService.RenderStepped:Connect(onRenderStepped)
tz_11 = ox.Settings:AddLeftGroupbox("菜单")
tz_11:AddLabel("菜单按键"):AddKeyPicker("MenuKeybind", { Default = "RightShift", NoUI = true, Text = "菜单按键" })
Library.ToggleKeybind = Options.MenuKeybind
m7 = tick()
m2 = tick()
pcall(function()
    for i, v in ipairs(getconnections(nk.Idled)) do
        local rj = v
        pcall(function()
            rj:Disable()
        end)
    end
end)
mP = fns.fn390
connection2 = UserInputService.InputBegan:Connect(fns.onInputBegan)
connection3 = UserInputService.InputChanged:Connect(onInputChanged)
tz_11:AddToggle("AntiAfk", { Text = "防挂机", Default = true })
tz_11:AddButton({ Text = "卸载", Func = fns.onUnload })
tz_3:SetLibrary(Library)
tz_3:SetFolder("Jianke")
tz_3:SaveDefault("Evil Hello Kitty")
tz_3:ApplyToTab(ox.Settings)
tz_3:LoadDefault()
SaveManager:SetLibrary(Library)
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({ "MenuKeybind", "SaveManager_ImportSource" })
SaveManager:SetFolder("Jianke/InfiniteReal")
local oD = SaveManager:BuildConfigSection(ox.Settings)
nh = fn1133
mZ = fn652
mM = fn1112
nf = function(fk)
    local rX
    rX = nil
    local rY = type(fk) ~= "table" or type(fk.idx) ~= "string" or type(fk.type) ~= "string" or SaveManager.Ignore[fk.idx]
    if rY then
        return false
    end
    rX = nh(fk.type, fk.idx)
    if not rX then
        return false
    end
    local rY_1 = pcall(function()
        if fk.type == "Input" then
            if type(fk.text) ~= "string" then
                return
            end
            rX:SetValue(fk.text)
        elseif fk.type == "ColorPicker" then
            rX:SetValueRGB(Color3.fromHex(fk.value), fk.transparency)
        elseif fk.type == "KeyPicker" then
            rX:SetValue({ fk.key, fk.mode, fk.modifiers })
            if fk.mode == "Toggle" and fk.toggled ~= nil then
                rX.Toggled = fk.toggled
                rX:Update()
            end
        else
            rX:SetValue(fk.value)
        end
    end)
    return rY_1
end
oD:AddDivider()
SaveManager:LoadAutoloadConfig()
m8 = fns.fn89
mS = false
mQ = 0
mN = fns.fn272
nY = fn620
local function oL(fZ)
    task.spawn(function()
        local sn_1
        local sm_1
        setthreadidentity(8)
        while m8() do
            sm_1, sn_1 = pcall(fZ)
            local so = not sm_1
            if so ~= false then
                so = m8()
            end
            if so then
                warn("[Jianke] loop error: " .. tostring(sn_1))
                task.wait(1)
            end
        end
    end)
end
ni = fns.fn346
m1 = function(gd, ge)
    local sD_1
    local sC_1
    sC_1, sD_1 = pcall(function()
        local sw_5
        local su_1, su_6, su_7
        if mI() then
            return false
        end
        local sB = if not ni(6) then 1 else 0
        if sB == 1 then
            return false
        end
        if gd == 3 then
            su_1 = nH()
        else
            local sw_1 = gd == 2 and "GreenDragon" or "RedDragon"
            su_1 = mX(sw_1)
        end
        if not su_1 then
            return false
        end
        local su_2 = os.clock()
        while true do
            if not (os.clock() - su_2 < 4) then
                local sB_1 = if not mT() then 1 else 0
                if sB_1 == 1 then
                    return false
                end
                task.wait(0.4)
                m4 = nil
                ns.startTimeLimitChallengeReq:FireServer(gd, ge)
                os.clock()
                local sv_2 = false
                while true do
                    if not (os.clock() - su_6 < 12) then
                        if m4 == nil then
                            return false
                        end
                        os.clock()
                        while true do
                            if not (os.clock() - su_7 < 100) then
                                return m4 == true
                            end
                            if not m8() then
                                return false
                            end
                            if m4 ~= nil then
                                return m4
                            end
                            local sw_3 = sv_2 and mT()
                            task.wait(0.5)
                        end
                        return false
                    end
                    if not m8() then
                        break
                    end
                    if not mT() then
                        os.clock()
                        while true do
                            if not (os.clock() - su_7 < 100) then
                                return m4 == true
                            end
                            if not m8() then
                                return false
                            end
                            if m4 ~= nil then
                                return m4
                            end
                            mT()
                            if sw_5 then
                                break
                            end
                            task.wait(0.5)
                        end
                        return false
                    end
                    if m4 ~= nil then
                        return false
                    end
                    task.wait(0.2)
                end
                return false
            end
            if not m8() then
                break
            end
            if mT() then
                local sB_2 = if not mT() then 1 else 0
                if sB_2 == 1 then
                    return false
                end
                task.wait(0.4)
                m4 = nil
                ns.startTimeLimitChallengeReq:FireServer(gd, ge)
                su_6 = os.clock()
                while true do
                    if not (os.clock() - su_6 < 12) then
                        return false
                    end
                    if not m8() then
                        break
                    end
                    if not mT() then
                        su_7 = os.clock()
                        while true do
                            if not (os.clock() - su_7 < 100) then
                                return m4 == true
                            end
                            if not m8() then
                                return false
                            end
                            if m4 ~= nil then
                                return m4
                            end
                            sw_5 = mT()
                            if sw_5 then
                                break
                            end
                            task.wait(0.5)
                        end
                        return false
                    end
                    if m4 ~= nil then
                        return false
                    end
                    task.wait(0.2)
                end
                return false
            end
            task.wait(0.2)
        end
        return false
    end)
    if not sC_1 then
        warn("[Jianke] attempt error: " .. tostring(sD_1))
        return false
    end
    return sD_1
end
mU = { Add1 = 0, Add5 = 1, Add10 = 2, Add50 = 3 }
oL(fn822)
oL(fn548)
oL(fn1103)
oL(fn1002)
oL(fn987)
nz = 0
oL(fns.fn192)
oL(fn1111)
oL(fns.fn194)
task.spawn(fns.antiAfkLoop)
Library:OnUnload(fn966)
local oM = getgenv().STATE
if not oM then
    tz_9 = getfenv() and getfenv().STATE
    oM = tz_9
end
tz_11 = oM
tz_5 = type(tz_11) == "table" and tz_11.onCleanup
if tz_5 then
    tz_11.onCleanup(function()
        if ng.Jianke_Library then
            pcall(function()
                ng.Jianke_Library:Unload()
            end)
        end
    end)
end
Library:Notify("+1 DMG 每复活已加载")
