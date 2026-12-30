-- RB0001 +1 Anime Loot Upgrade 新模板转换版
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
			LoadingSubtitle = "+1 Anime Loot Upgrade",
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


local kn
local UserInputService
local jM
local kt
local ka
local jS
local jz
local kg
local jY
local jF
local km
local j3
local jL
local ks
local AutoTrainConfig
local jR
local kz
local Label
local kf
local jX
local jE
local kl
local j2
local j8
local jQ
local ky
local jx
local ke
local connection2
local jD
local Toggles
local j1
local jJ
local connection
local jP
local kx
local jw
local kd
local CurrentCamera
local jC
local VirtualUser
local kp
local j6
local jO
local jU
local jB
local Options
local HttpService
local jH
local SaveManager
local j5
local Library
local kb
local jT
local jZ
local jG
local function autoTrainLoop()
    while true do
        task.wait(0.35)
        if Library.Unloaded then
            break
        end
        if Toggles.AutoTrain and Toggles.AutoTrain.Value then
            continue
        end
        local l7_1 = Toggles.AutoFarmDungeons and Toggles.AutoFarmDungeons.Value
        local l7_2 = Toggles.AutoFarmSelected and Toggles.AutoFarmSelected.Value
        if not (l7_1 or l7_2) then
            j5 = 1
            j1 = nil
            continue
        end
        local l7_4 = j6
        if l7_2 then
            local l8_1 = tonumber(Options.SelectedStage.Value) or 1
            l7_4 = l8_1
        end
        local l8_2 = jR(jO)
        if not l8_2 then
            continue
        end
        local l9_1 = l8_2.ClearedStage or 0
        local l9_2 = math.min(j5, l7_4, l9_1 + 1)
        if l9_2 < 1 then
            l9_2 = 1
        end
        j5 = l9_2
        kn(l9_2, j1 ~= l9_2)
        j1 = l9_2
        local ma_1 = l8_2.EnteredStage == l9_2
        if ma_1 then
            ma_1 = (l8_2.AliveEnemies or 0) == 0
        end
        if ma_1 then
            ma_1 = (l8_2.ClearedStage or 0) >= l9_2
        end
        if ma_1 then
            local l8_4 = Toggles.AutoOpenChest and Toggles.AutoOpenChest.Value and kp()
            if l8_4 then
                continue
            end
            if j5 < l7_4 then
                j5 += 1
                j1 = nil
            else
                local l7_5 = ka()
                local Level = workspace:FindFirstChild("Level")
                local ma_2 = Level and Level:FindFirstChild(tostring(l9_2))
                local l8_6 = ma_2
                if ma_2 then
                    ma_2 = l8_6:FindFirstChild("Start")
                end
                local l8_7 = ma_2
                if l7_5 and l8_7 then
                    l7_5.CFrame = l8_7.CFrame + Vector3.new(0, 4, 0)
                    task.wait(0.4)
                    kn(l9_2, true)
                end
            end
        end
    end
end
local function fn67()
    if not Toggles.WalkSpeedEnabled.Value then
        local n5 = jZ()
        if n5 then
            n5.WalkSpeed = 16
        end
    end
end
local function fn114()
    if not Toggles.Fly.Value then
        local n3 = jZ()
        if n3 then
            n3.PlatformStand = false
        end
    end
end
local function onCopyJoinScript_JobID()
    local lw = string.format('game:GetService("TeleportService"):TeleportToPlaceInstance(%d, "%s", game:GetService("Players").LocalPlayer)', game.PlaceId, kx)
    if setclipboard then
        setclipboard(lw)
    elseif toclipboard then
        toclipboard(lw)
    end
    Library:Notify("加入脚本已复制到剪贴板")
end
local function fn170(ab, ac, ad)
    return string.format("<b>%s</b> %s %s", ab, jL("-", "#5a6070"), jL(ac, ad))
end
local function onInputBegan()
    jF = tick()
end
local function fn206(fV, fW)
    local Type = fW.Type
    if Type == "Toggle" then
        return { idx = fV, type = "Toggle", value = fW.Value == true }
    elseif Type == "Slider" then
        return { idx = fV, type = "Slider", value = tostring(fW.Value) }
    elseif Type == "Dropdown" then
        return { idx = fV, type = "Dropdown", multi = fW.Multi == true, value = fW.Value }
    elseif Type == "Input" then
        local oJ = fW.Value or ""
        return { idx = fV, type = "Input", text = tostring(oJ) }
    elseif Type == "ColorPicker" then
        return { idx = fV, type = "ColorPicker", value = fW.Value:ToHex(), transparency = fW.Transparency }
    elseif Type == "KeyPicker" then
        return {
            idx = fV,
            type = "KeyPicker",
            mode = fW.Mode,
            key = fW.Value,
            modifiers = fW.Modifiers,
            toggled = fW.Toggled
        }
    else
        return nil
    end
end
local function fn253()
    if not workspace.CurrentCamera then
        return
    end
    VirtualUser:Button2Down(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
    task.wait(0.1)
    VirtualUser:Button2Up(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
    jC = tick()
end
local function worker()
    local lz_1
    while true do
        task.wait(1)
        if Library.Unloaded then
            break
        end
        local ly = math.floor(os.clock() - kd)
        if ly < 60 then
            lz_1 = ly .. "s"
        elseif ly < 3600 then
            lz_1 = string.format("%dm %ds", ly // 60, ly % 60)
        else
            lz_1 = string.format("%dh %dm", ly // 3600, ly % 3600 // 60)
        end
        Label:SetText(jB("会话时长", lz_1, kg))
    end
end
local function antiGameplayPauseLoop()
    while not Library.Unloaded do
        task.wait(1)
        if Toggles.AntiGameplayPause.Value then
            j3(true)
        end
    end
end
local function onJumpRequest()
    if Library.Unloaded then
        return
    end
    if Toggles.InfJump and Toggles.InfJump.Value then
        local nS_1 = jZ()
        if nS_1 then
            nS_1:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end
end
local function fn365()
    j3(false)
    connection:Disconnect()
    connection2:Disconnect()
    pcall(function()
        kf:FireServer("Off")
    end)
    print("Unloaded!")
end
local function autoClickLoop()
    while true do
        task.wait(3)
        if Library.Unloaded then
            break
        end
        if not (Toggles.AutoClick and Toggles.AutoClick.Value) then
            continue
        end
        local no_1 = jR(jx)
        if no_1 and no_1.Mode == "Off" then
            j8()
        end
    end
end
local function fn382(fN, fO)
    local oF_1 = (fN == "Toggle" and Toggles or Options)[fO]
    local oE_2 = type(oF_1) == "table" and oF_1.Type == fN
    return oE_2 and oF_1 or nil
end
local function onCopyEthereumAddress()
    j2(jG, "Copied Ethereum address")
end
local function onStepped()
    if Library.Unloaded then
        return
    end
    if Toggles.NoClip and Toggles.NoClip.Value then
        local Character = jY.Character
        if Character then
            for i, descendant in ipairs(Character:GetDescendants()) do
                local nH_2 = descendant:IsA("BasePart") and descendant.CanCollide
                if nH_2 then
                    descendant.CanCollide = false
                end
            end
        end
    end
end
local function onExportConfigToClipboard()
	return nil
end
local function fn473(bs, bt)
    local lF = ka()
    local Level = workspace:FindFirstChild("Level")
    local lH = Level and Level:FindFirstChild(tostring(bs))
    local lG_1 = lH
    if lH then
        lH = lG_1:FindFirstChild("Zone")
    end
    local lG_2 = lH
    if not (lF and lG_2) then
        return
    end
    local lH_2 = lG_2.CFrame + Vector3.new(0, 4, 0)
    if bt or (lF.Position - lH_2.Position).Magnitude > 8 then
        lF.CFrame = lH_2
    end
end
local function fn484()
    pcall(function()
        kf:FireServer(kt())
    end)
end
local function onRenderStepped(eJ)
    if Library.Unloaded then
        return
    end
    if Toggles.WalkSpeedEnabled and Toggles.WalkSpeedEnabled.Value then
        local nX_1 = jZ()
        if nX_1 then
            nX_1.WalkSpeed = Options.WalkSpeed.Value
        end
    end
    if Toggles.Fly and Toggles.Fly.Value then
        local nX_3 = ka()
        local nY = jZ()
        if nX_3 and nY then
            nY.PlatformStand = true
            local nY_1 = Vector3.zero
            local n2 = if UserInputService:IsKeyDown(Enum.KeyCode.W) then 1 else 0
            if n2 == 1 then
                nY_1 = nY_1 + CurrentCamera.CFrame.LookVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then
                nY_1 = nY_1 - CurrentCamera.CFrame.LookVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then
                nY_1 = nY_1 - CurrentCamera.CFrame.RightVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then
                nY_1 = nY_1 + CurrentCamera.CFrame.RightVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
                nY_1 = nY_1 + Vector3.new(0, 1, 0)
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
                nY_1 = nY_1 - Vector3.new(0, 1, 0)
            end
            nX_3.Velocity = Vector3.zero
            if nY_1.Magnitude > 0 then
                nX_3.CFrame = nX_3.CFrame + nY_1.Unit * Options.FlySpeed.Value * eJ
            end
        end
    end
end
local function fn511()
    if not (Toggles.AutoClick and Toggles.AutoClick.Value) then
        return "Off"
    end
    local ni_1 = jR(jx)
    if ni_1 and ni_1.OwnsOP then
        return "OP"
    end
    return "Free"
end
local function antiAfkLoop()
    while not Library.Unloaded do
        task.wait(2)
        if Toggles.AntiAfk.Value then
            local oA = tick() - jF
            local oB = tick() - jC
            if oA >= 300 and oB >= 60 then
                pcall(km)
            else
                if oA < 300 and oB >= 300 then
                    pcall(km)
                end
            end
        end
    end
end
local function fn525()
    local lp_1
    local lo_1
    if identifyexecutor then
        lp_1, lo_1 = identifyexecutor()
        local lq = lp_1 ~= ""
        local lr = type(lp_1) == "string" and lq
        if lr then
            local lq_1 = type(lo_1) == "string" and lo_1 ~= "" and lp_1 .. " " .. lo_1
            jP = lq_1 or lp_1
        end
    end
end
local function onCopyLitecoinAddress()
    j2(jM, "Copied Litecoin address")
end
local function onCopySolanaAddress()
    j2(jz, "Copied Solana address")
end
local function fn580()
    j3(Toggles.AntiGameplayPause.Value)
end
local function fn621(d7)
    local nr = 1
    for i, v in ipairs(AutoTrainConfig.EQUIPMENT) do
        local nt = v.Requirement or {}
        if nt.Type == "Free" then
            nr = math.max(nr, v.EquipmentId)
        else
            if nt.Type == "Rebirth" and d7 >= (nt.Amount or math.huge) then
                nr = math.max(nr, v.EquipmentId)
            end
        end
    end
    return nr
end
local function fn631()
    local Character = jY.Character
    local lm = Character and Character:FindFirstChildOfClass("Humanoid")
    return lm
end
local function onUnload()
    Library:Unload()
end
local function fn690(Y, Z)
    return string.format('<font color="%s">%s</font>', Z, Y)
end
local function fn699()
    local oP = {}
    for i, v in ipairs({ Toggles, Options }) do
        for k, v in pairs(v) do
            local oQ = type(v) == "table" and type(v.Type) == "string" and not SaveManager.Ignore[k]
            if oQ then
                local oQ_1 = jX(k, v)
                if oQ_1 then
                    oP[#oP + 1] = oQ_1
                end
            end
        end
    end
    table.sort(oP, function(f7, f8)
        if f7.type ~= f8.type then
            return f7.type < f8.type
        end
        return f7.idx < f8.idx
    end)
    return { objects = oP }
end
local function onOnClientEvent(bO)
    if type(bO) == "number" then
        jw[bO] = true
    end
end
local function fn729()
    local Character = jY.Character
    local lj = Character and Character:FindFirstChild("HumanoidRootPart")
    return lj
end
local function autoTrainLoop2()
    while true do
        task.wait(0.5)
        if Library.Unloaded then
            break
        end
        if not (Toggles.AutoTrain and Toggles.AutoTrain.Value) then
            kb = nil
            continue
        end
        local nC_1 = jR(jE)
        local nD_1 = nC_1 and nC_1.Rebirths or 0
        local nC_3 = jH(nD_1)
        if nC_3 ~= kb then
            local AFK_Area = workspace:FindFirstChild("AFK Area")
            local nE = AFK_Area and AFK_Area:FindFirstChild(tostring(nC_3))
            local nE_1 = ka()
            if nE and nE_1 then
                nE_1.CFrame = nE.CFrame + Vector3.new(0, 4, 0)
                kb = nC_3
            end
        end
    end
end
local function fn774()
    if next(jw) ~= nil then
        return true
    end
    local LocalChestEffects = workspace:FindFirstChild("LocalChestEffects")
    if LocalChestEffects then
        for i, descendant in ipairs(LocalChestEffects:GetDescendants()) do
            local lX_1 = descendant:IsA("ProximityPrompt") and descendant.ActionText == "Open"
            if lX_1 then
                return true
            end
        end
    end
    return false
end
local function onCopyBitcoinAddress()
    j2(jJ, "Copied Bitcoin address")
end
local function autoRebirthLoop()
    while true do
        task.wait(0.7)
        if Library.Unloaded then
            break
        end
        if not (Toggles.AutoRebirth and Toggles.AutoRebirth.Value) then
            continue
        end
        local nf_1 = jR(jE)
        if nf_1 and nf_1.CanRebirth and not nf_1.IsMax then
            pcall(function()
                kl:FireServer()
            end)
        end
    end
end
local function fn806(N, O)
    if setclipboard then
        setclipboard(N)
    elseif toclipboard then
        toclipboard(N)
    end
    Library:Notify(O)
end
local function fn813(cY)
    local mG = ky[cY.Quality] or 0
    local mJ = (cY.HealthBonus or 0) + (cY.Defense or 0) * 1000
    local mK = cY.AttackBonus
    local mQ = if mK then 1 else 0
    local mO = 252 * mQ + 1837 * (1 - mQ)
    local mP = 4026 * mQ + 1630 * (1 - mQ)
    if not ((mO * 3321 + mP * 2961 + mO * mP) % 16777213 == 13772430) then
        mK = 0
    end
    return mG * 1000000 + (mJ + mK * 1000 + (cY.CritRate or 0) * 1000)
end
local function onCopyUSDTAddress()
    j2(jD, "Copied USDT address")
end
local function onInputChanged(fr)
    local UserInputType = fr.UserInputType
    local ov = UserInputType == Enum.UserInputType.MouseMovement
    local oz = if ov then 1 else 0
    local ox = 285 * oz + 846 * (1 - oz)
    local oy = 3422 * oz + 2763 * (1 - oz)
    if not ((ox * 3054 + oy * 3349 + ox * oy) % 16777213 == 13305938) then
        ov = UserInputType == Enum.UserInputType.Gamepad1
    end
    if ov then
        jF = tick()
    end
end
local function onImportConfigFromClipboardTex()
	return nil
end
jw = nil
jx = nil
Label = nil
jz = nil
jB = nil
jC = nil
jD = nil
jE = nil
jF = nil
jG = nil
jH = nil
jJ = nil
jL = nil
jM = nil
jO = nil
jP = nil
jQ = nil
jR = nil
jS = nil
jT = nil
jU = nil
CurrentCamera = nil
connection2 = nil
jX = nil
jY = nil
jZ = nil
HttpService = nil
VirtualUser = nil
j1 = nil
j2 = nil
j3 = nil
UserInputService = nil
j5 = nil
j6 = nil
connection = nil
j8 = nil
AutoTrainConfig = nil
ka = nil
kb = nil
kd = nil
ke = nil
kf = nil
kg = nil
Options = nil
local jA, jI, jK, jN, WeaponConfig, kh
Toggles = nil
kl = nil
km = nil
kn = nil
SaveManager = nil
kp = nil
ks = nil
kt = nil
Library = nil
kx = nil
ky = nil
kz = nil
local kj, kq, kr, kw, kY
local kX_1
local kJ_1
local Window, kG_2
Library, SaveManager, Toggles, Options, UserInputService, VirtualUser, HttpService, jY, jT, jS, jO, jN, jK, jI, jE, jA, jx, kw, kq, kl, kj, kf, WeaponConfig, AutoTrainConfig, j6, kg, Window, jP, Label, kx, kJ_1, j2, jU, jL, jB, ka, jZ = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
Library = __BY_Library
local ThemeManager = __BY_ThemeManager
SaveManager = __BY_SaveManager
Toggles = Library.Toggles
Options = Library.Options
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
UserInputService = game:GetService("UserInputService")
VirtualUser = game:GetService("VirtualUser")
HttpService = game:GetService("HttpService")
jY = Players.LocalPlayer
local kL = "+1 Anime Loot Upgrade"
if (ka or ka or (kJ_1 or not ka)) and ((not Window or not ka) and (ka or not Options)) or not ((ka or ka or (kJ_1 or not ka)) and ((not Window or not ka) and (ka or not Options))) then
    jS = "https://rscripts.net/@Jianke"
else
    jY = "https://rscripts.net/@Jianke"
end
local Remote = ReplicatedStorage.Remote
local Event = Remote.Event
local Function = Remote.Function
jO = Function.Stage["[C-S]GetStageState"]
jN = Function.Weapon["[C-S]GetWeaponState"]
jK = Function.Equipment["[C-S]GetEquipmentState"]
jI = Function.Currency["[C-S]GetCurrencyData"]
jE = Function.Rebirth["[C-S]GetState"]
jA = Function.Talent["[C-S]GetState"]
jx = Function.AutoClick["[C-S]GetState"]
kw = Function.Equipment["[C-S]EquipItem"]
kq = Event.Chest["[C-S]RequestOpen"]
local kS = Event.Chest["[S-C]ChestSpawned"]
kl = Event.Rebirth["[C-S]TryRebirth"]
kj = Event.Talent["[C-S]Allocate"]
kf = Event.AutoClick["[C-S]SetMode"]
WeaponConfig = require(ReplicatedStorage.Config.WeaponConfig)
AutoTrainConfig = require(ReplicatedStorage.Config.AutoTrainConfig)
j6 = 14
j2 = fn806
jU = fn89
jL = fn690
jB = fn170
local kO = "#7fd47f"
local kN = "#6ec1ff"
kg = "#e8a34d"
local kM = "#8b93a3"
ka = fn729
jZ = fn631
if (not kq and not jx and (not jx and RunService) or kq and not j2 and (RunService or not RunService)) and ((RunService or RunService) and (jx and not j2) or (not RunService or jT or kq and jT)) or not ((not kq and not jx and (not jx and RunService) or kq and not j2 and (RunService or not RunService)) and ((RunService or RunService) and (jx and not j2) or (not RunService or jT or kq and jT))) then
    Window = Library:CreateWindow({
        Title = "剑客",
        Footer = { { Text = jT, Copyable = true }, "|", kL },
        Icon = 78539693571783,
        NotifySide = "Right",
        ShowCustomCursor = false,
        CornerRadius = 0
    })
else
    kL = Window:CreateWindow({
        Title = "剑客",
        Icon = 78539693571783,
        ShowCustomCursor = false,
        NotifySide = "Right",
        CornerRadius = 0,
        Footer = { "|", jT, { Text = Library, Copyable = true } }
    })
end
local kQ = {
    Main = Window:AddTab("主页", "gamepad-2"),
    Settings = Window:AddTab("设置", "settings")
}
kQ.Farm = kQ.Main:AddSubTab("刷", "swords")
kQ.Progress = kQ.Main:AddSubTab("进度", "trending-up")
jP = "Unknown"
pcall(fn525)
kx = tostring(game.JobId)
local kJ_2 = #kx > 18
if kJ_2 then
    local kA_1 = 1
    repeat
        if (kA_1 * 2 + 5) * 4 % 3 == ((kA_1 * 2 + 5) * 4 + 6) % 3 then
            kJ_2 = string.sub(kx, 1, 18) .. "..."
        else
            kx = string.sub(kJ_2, 1, 18) .. "..."
        end
        kA_1 = (kA_1 + 2) % 4
    until (kA_1 * 3 + 0) % 4 == 1
end
local kA_2 = kJ_2
local k5 = if kA_2 then 1 else 0
local k3 = 1382 * k5 + 3631 * (1 - k5)
local k4 = 2460 * k5 + 1531 * (1 - k5)
if not ((k3 * 866 + k4 * 2116 + k3 * k4) % 16777213 == 9801892) then
    kA_2 = kx
end
kY, kd, kG_2, jM, jJ, jG, jD, jz, kz, ks, kX_1 = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
if ((kG_2 and kG_2 or "LSZPqKSsD1x6QXea2H8JS17nXMLnmtew3w") and (false and not kG_2 or false) and ("#26a17b" or (not kG_2 or not kG_2) or (kG_2 or false) and false) or ("#26a17b" and (kG_2 and jz or not kG_2 and false) or "LSZPqKSsD1x6QXea2H8JS17nXMLnmtew3w" and (kG_2 or kG_2) and ((not kG_2 or false) and "#26a17b"))) and not ((kG_2 and kG_2 or "LSZPqKSsD1x6QXea2H8JS17nXMLnmtew3w") and (false and not kG_2 or false) and ("#26a17b" or (not kG_2 or not kG_2) or (kG_2 or false) and false) or ("#26a17b" and (kG_2 and jz or not kG_2 and false) or "LSZPqKSsD1x6QXea2H8JS17nXMLnmtew3w" and (kG_2 or kG_2) and ((not kG_2 or false) and "#26a17b"))) then
    local kA_3 = kd
    kY:AddLabel(kM("服务器", kA_3, jB), true)
    kY:AddButton({ Text = "复制加入脚本（Job ID）", Func = onCopyJoinScript_JobID })
    os.clock()
else
    kY = kA_2
    kd = os.clock()
end
task.spawn(worker)
jM = "LSZPqKSsD1x6QXea2H8JS17nXMLnmtew3w"
jJ = "bc1qwc9exvcn3ykjqnsa0t9gakuccr494ljjuuqj99"
jG = "0xaE95A405D007a6F858E5d35714111B075fEFb40a"
jD = "0xaE95A405D007a6F858E5d35714111B075fEFb40a"
jz = "Hq5jPHKDKjyHhccc6UULcbYTK6aKBBbTDmHNRXGKBKGp"
local kZ = "#345d9d"
if (not kY and false or "" or "bc1qwc9exvcn3ykjqnsa0t9gakuccr494ljjuuqj99") and not (not kY and false or "" or "bc1qwc9exvcn3ykjqnsa0t9gakuccr494ljjuuqj99") then
else
    kX_1 = "#f7931a"
end
local kW = "#627eea"
local kV = "#26a17b"
local kU = "#14f195"
local kJ_3 = "#0070ba"
local kI_1 = "#008cff"
kn, jR = nil, nil
kn = fn473
jR = function(bE)
    local lK_1
    local lJ_1
    lJ_1, lK_1 = pcall(function()
        return bE:InvokeServer()
    end)
    local lL = lJ_1 and type(lK_1) == "table"
    if lL then
        return lK_1
    end
    return nil
end
local DungeonFarmGroup = kQ.Farm:AddLeftGroupbox("地牢刷", "swords")
DungeonFarmGroup:AddToggle("AutoFarmDungeons", { Text = "自动刷地牢", Default = false })
DungeonFarmGroup:AddToggle("AutoFarmSelected", { Text = "自动刷已选地牢", Default = false })
local kB_2 = {}
local le = 1
local lc = j6
while le <= lc do
    local lf = le
    kB_2[lf] = tostring(lf)
    le += 1
end
jw, j5, j1, ky, kb, CurrentCamera, jF, jC, connection, connection2, kp, kr, kt, j8, jH, j3, km, kh, jX, jQ, ke = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
DungeonFarmGroup:AddDropdown("SelectedStage", { Values = kB_2, Default = "1", Multi = false })
local ChestsGroup = kQ.Farm:AddRightGroupbox("宝箱", "gift")
ChestsGroup:AddToggle("AutoOpenChest", { Text = "自动打开宝箱", Default = false })
jw = {}
kS.OnClientEvent:Connect(onOnClientEvent)
kp = fn774
j5 = 1
j1 = nil
task.spawn(autoTrainLoop)
task.spawn(function()
    while true do
        task.wait(0.25)
        if Library.Unloaded then
            break
        end
        if not (Toggles.AutoOpenChest and Toggles.AutoOpenChest.Value) then
            continue
        end
        for k in pairs(jw) do
            local mj = k
            pcall(function()
                kq:FireServer(mj)
            end)
            jw[mj] = nil
        end
        for i, descendant in ipairs(workspace:GetDescendants()) do
            local mp = descendant
            local me_1 = mp:IsA("ProximityPrompt") and mp.ActionText == "Open"
            if me_1 then
                pcall(function()
                    if fireproximityprompt then
                        fireproximityprompt(mp)
                    end
                end)
            end
        end
    end
end)
kL = kQ.Progress:AddLeftGroupbox("武器", "sword")
kL:AddToggle("AutoBuyWeapons", { Text = "自动购买武器", Default = false })
task.spawn(function()
    local mz = false
    repeat
        task.wait(0.6)
        if Library.Unloaded then
            mz = true
        else
            if not not (Toggles.AutoBuyWeapons and Toggles.AutoBuyWeapons.Value) then
                local ms_1 = jR(jN)
                local mt = jR(jI)
                if not (not ms_1 or not mt) then
                    local mu_1 = mt.Trophies or 0
                    local mv_1 = ms_1.Unlocked or {}
                    local WeaponArea = workspace:FindFirstChild("WeaponArea")
                    local mq = ka()
                    if not (not WeaponArea or not mq) then
                        for i, v in ipairs(WeaponConfig.WEAPONS) do
                            local mv_3 = v.UnlockType == "Trophies" and not mv_1[tostring(i)]
                            if mv_3 then
                                if mu_1 >= (v.UnlockCost or math.huge) then
                                    local mr = WeaponArea:FindFirstChild(tostring(i))
                                    if mr and firetouchinterest then
                                        pcall(function()
                                            firetouchinterest(mq, mr, 0)
                                            task.wait(0.1)
                                            firetouchinterest(mq, mr, 1)
                                        end)
                                    end
                                    break
                                end
                            end
                        end
                    end
                end
            end
        end
    until mz
end)
local EquipmentGroup = kQ.Progress:AddRightGroupbox("装备", "shirt")
EquipmentGroup:AddToggle("AutoEquipBest", { Text = "自动装备最佳装备", Default = false })
ky = { Common = 1, UnCommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythical = 6, Exclusive = 7 }
kr = fn813
task.spawn(function()
    while true do
        task.wait(1)
        if Library.Unloaded then
            break
        end
        if not (Toggles.AutoEquipBest and Toggles.AutoEquipBest.Value) then
            continue
        end
        local mR_1 = jR(jK)
        local mS = not mR_1 or type(mR_1.Items) ~= "table"
        if mS then
            continue
        end
        local mS_1 = {}
        for i, v in ipairs(mR_1.Items) do
            local Slot = v.Slot
            if Slot then
                local mU_1 = mS_1[Slot]
                local mV = not mU_1 or kr(v) > kr(mU_1)
                if mV then
                    mS_1[Slot] = v
                end
            end
        end
        local mU_2 = mR_1.Equipped or {}
        for k, v in pairs(mS_1) do
            local m7 = v
            if mU_2[k] ~= m7.Uid then
                pcall(function()
                    kw:InvokeServer(m7.Uid)
                end)
            end
        end
    end
end)
kM = kQ.Progress:AddLeftGroupbox("属性", "star")
kM:AddToggle("AutoAttribute", { Text = "自动属性", Default = false })
kM:AddDropdown("AttributeStat", { Values = { "Attack", "Defense", "Health" }, Default = "Attack", Multi = false })
task.spawn(function()
    local ne = false
    repeat
        local Value
        task.wait(0.5)
        if Library.Unloaded then
            ne = true
        else
            if not not (Toggles.AutoAttribute and Toggles.AutoAttribute.Value) then
                local na_1 = jR(jA)
                if not not na_1 then
                    local m9 = na_1.AvailablePoints or 0
                    if m9 > 0 then
                        Value = Options.AttributeStat.Value
                        pcall(function()
                            kj:FireServer(Value, m9)
                        end)
                    end
                end
            end
        end
    until ne
end)
local RebirthGroup = kQ.Progress:AddRightGroupbox("重生", "rotate-ccw")
RebirthGroup:AddToggle("AutoRebirth", { Text = "自动重生", Default = false })
task.spawn(autoRebirthLoop)
kN = kQ.Progress:AddRightGroupbox("自动点击", "mouse-pointer-click")
kN:AddToggle("AutoClick", { Text = "自动点击", Default = false })
kt = fn511
j8 = fn484
Toggles.AutoClick:OnChanged(j8)
task.spawn(autoClickLoop)
local AutoTrainGroup = kQ.Progress:AddLeftGroupbox("自动训练", "dumbbell")
AutoTrainGroup:AddToggle("AutoTrain", { Text = "自动训练", Default = false })
jH = fn621
kb = nil
task.spawn(autoTrainLoop2)
MovementGroup:AddSlider("WalkSpeed", { Text = "移速数值", Default = 32, Min = 16, Max = 250, Rounding = 0 })
FlyGroup:AddSlider("FlySpeed", { Text = "飞行速度", Default = 60, Min = 10, Max = 400, Rounding = 0 })
RunService.Stepped:Connect(onStepped)
UserInputService.JumpRequest:Connect(onJumpRequest)
CurrentCamera = workspace.CurrentCamera
RunService.RenderStepped:Connect(onRenderStepped)
Toggles.Fly:OnChanged(fn114)
Toggles.WalkSpeedEnabled:OnChanged(fn67)
j3 = function(e3)
    pcall(function()
        game:GetService("GuiService"):SetGameplayPausedNotificationEnabled(not e3)
    end)
    pcall(function()
        local RobloxNetworkPauseNotificati = game:GetService("CoreGui"):FindFirstChild("RobloxNetworkPauseNotification")
        if RobloxNetworkPauseNotificati then
            RobloxNetworkPauseNotificati.Enabled = not e3
        end
    end)
    if not e3 then
        return
    end
    pcall(function()
        if sethiddenproperty then
            sethiddenproperty(jY, "GameplayPaused", false)
        else
            jY.GameplayPaused = false
        end
    end)
end
Toggles.AntiGameplayPause:OnChanged(fn580)
task.spawn(antiGameplayPauseLoop)
local MenuGroup = kQ.Settings:AddLeftGroupbox("菜单", "settings")
Library.ToggleKeybind = Options.MenuKeybind
MenuGroup:AddLabel("菜单按键"):AddKeyPicker("MenuKeybind", { Default = "RightShift", NoUI = true, Text = "菜单按键" })
jF = tick()
jC = tick()
pcall(function()
    for i, v in ipairs(getconnections(jY.Idled)) do
        local op = v
        pcall(function()
            op:Disable()
        end)
    end
end)
km = fn253
connection = UserInputService.InputBegan:Connect(onInputBegan)
connection2 = UserInputService.InputChanged:Connect(onInputChanged)
MenuGroup:AddToggle("AntiAfk", { Text = "防挂机", Default = true })
task.spawn(antiAfkLoop)
MenuGroup:AddButton("卸载", onUnload)
Library:OnUnload(fn365)
ThemeManager:SetLibrary(Library)
ThemeManager:SetFolder("Jianke")
ThemeManager:SaveDefault("Linoria")
ThemeManager:ApplyToTab(kQ.Settings)
ThemeManager:LoadDefault()
SaveManager:SetLibrary(Library)
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({ "MenuKeybind", "SaveManager_ImportSource" })
SaveManager:SetFolder("Jianke/AnimeLootUpgrade")
kK = SaveManager:BuildConfigSection(kQ.Settings)
kh = fn382
jX = fn206
jQ = fn699
if not jw or kM or not jw and not j1 or (not jw or not jw) and (not kM and not kM) or (kM or not jw) and (not jw or j1) and (not jw or not jw or (j1 or not jw)) or not (not jw or kM or not jw and not j1 or (not jw or not jw) and (not kM and not kM) or (kM or not jw) and (not jw or j1) and (not jw or not jw or (j1 or not jw))) then
    ke = function(ga)
        local o8
        o8 = nil
        local o9 = type(ga) ~= "table" or type(ga.idx) ~= "string" or type(ga.type) ~= "string" or SaveManager.Ignore[ga.idx]
        if o9 then
            return false
        end
        o8 = kh(ga.type, ga.idx)
        if not o8 then
            return false
        end
        local o9_1 = pcall(function()
            if ga.type == "Input" then
                if type(ga.text) ~= "string" then
                    return
                end
                o8:SetValue(ga.text)
            elseif ga.type == "ColorPicker" then
                o8:SetValueRGB(Color3.fromHex(ga.value), ga.transparency)
            elseif ga.type == "KeyPicker" then
                o8:SetValue({ ga.key, ga.mode, ga.modifiers })
                if ga.mode == "Toggle" and ga.toggled ~= nil then
                    o8.Toggled = ga.toggled
                    o8:Update()
                end
            else
                o8:SetValue(ga.value)
            end
        end)
        return o9_1
    end
end
kK:AddDivider()
SaveManager:LoadAutoloadConfig()
