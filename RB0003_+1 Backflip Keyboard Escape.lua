-- RB0003 +1 Backflip Keyboard Escape 新模板转换版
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
			LoadingSubtitle = "+1 Backflip Keyboard Escape",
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


local hK
local LocalPlayer
local g8
local gQ
local hx
local he
local gW
local hD
local Items
local g1
local hJ
local hq
local AuraConfigurations
local hP
local Rebirth
local Worlds
local TrailConfigurations
local gV
local hC
local hj
local g0
local hI
local Shoes
local Options
local AuraAction
local hv
local hc
local gU
local hB
local hi
local Shoe
local ItemShopRequest
local connection3
local g5
local connection2
local hu
local Toggles
local gT
local hA
local hh
local gZ
local hG
local hn
local Request
local hM
local ht
local RequestWin
local TrailAction
local Library
local hg
local gY
local UserInputService
local hm
local g3
local ItemAction
local hs
local g9
local gR
local VirtualUser
local hf
local gX
local hE
local hl
local connection
local function fn21(ag, ah, ai)
    return string.format("<b>%s</b> %s %s", ag, hK("-", "#5a6070"), hK(ah, ai))
end
local function worker6()
    while not Library.Unloaded do
        if g0("AutoBuyTrails") then
            pcall(gQ, "Trails", TrailConfigurations.Trails, TrailAction, "SpeedBoost")
        end
        if g0("AutoBuyAuras") then
            pcall(gQ, "Auras", AuraConfigurations.Auras, AuraAction, "WinBoost")
        end
        task.wait(1)
    end
end
local function fn65(N)
    local iu = Toggles[N]
    return iu ~= nil and iu.Value == true
end
local function fn82()
    local jO = hm()
    local jP = jO.Rebirths or 0
    local jP_1 = jO.Level
    local jU = if jP_1 then 1 else 0
    local jS = 1051 * jU + 1427 * (1 - jU)
    local jT = 930 * jU + 2510 * (1 - jU)
    if not ((jS * 196 + jT * 608 + jS * jT) % 16777213 == 1748866) then
        jP_1 = 1
    end
    if jP_1 < Rebirth.GetRequiredLevel(jP) then
        return
    end
    Request:InvokeServer()
end
local function fn89(cz, cA, cB, cC)
    local ID
    local ki = hm().Wins or 0
    local ki_1
    ID, ki_1 = nil, -1
    for i, v in ipairs(cA) do
        local kl_1 = gT(cz, v.ID)
        local km = not kl_1
        if km ~= false then
            km = typeof(v.WinCost) == "number"
        end
        if km then
            km = ki >= v.WinCost
        end
        if km then
            cB:FireServer("BuyWins", v.ID)
            return
        end
        if kl_1 then
            local kl_2 = v[cC] or 0
            if kl_2 > ki_1 then
                ID, ki_1 = v.ID, kl_2
            end
        end
    end
    local kl_3 = ID and hq(cz) ~= ID
    if kl_3 then
        cB:FireServer("Equip", ID)
    end
end
local function worker7()
    while not Library.Unloaded do
        if g0("AutoBuyItemShop") then
            pcall(hg)
        end
        task.wait(3)
    end
end
local function worker2()
    while not Library.Unloaded do
        if g0("AutoFarmWins") then
            pcall(hG)
        elseif g0("AutoTreadmill") then
            pcall(g5)
        elseif hB then
            hB = nil
        end
        local lh = g0("AutoFarmWins") and hD("WinDelay", 0.55)
        local li = lh or 0.5
        task.wait(li)
    end
end
local function worker3()
    while not Library.Unloaded do
        if g0("AutoJump") then
            pcall(hx)
        end
        task.wait(0.3)
    end
end
local function fn163()
    local i9 = hj[hD("WinAmount", "")]
    if not i9 then
        return nil
    end
    local ja = Worlds.GetGiveWins()
    local jb = ja and ja:FindFirstChild(i9.Name)
    if not jb then
        return nil
    end
    return i9.Name, gX(jb, jb:FindFirstChild("Touch"))
end
local function fn213()
    if not workspace.CurrentCamera then
        return
    end
    VirtualUser:Button2Down(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
    task.wait(0.1)
    VirtualUser:Button2Up(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
    hE = tick()
end
local function fn218()
    local jr_1
    local jq_1
    local jp = Worlds.GetTreadmills()
    if not jp then
        return nil
    end
    jr_1, jq_1 = nil, -1
    for i, child in jp:GetChildren() do
        local attr = child:GetAttribute("SpeedMultiplier")
        local js = typeof(attr) == "number" and child:GetAttribute("PersonalTreadmill") ~= true
        if js then
            local js_1 = attr > jq_1 and hi(child)
            if js_1 then
                jr_1, jq_1 = child, attr
            end
        end
    end
    if not jr_1 then
        return nil
    end
    return jr_1.Name, gX(jr_1, nil)
end
local function fn220()
    local kv = gR()
    if not kv then
        return
    end
    kv.Jump = true
    if firesignal then
        pcall(firesignal, UserInputService.JumpRequest)
    end
end
local function fn236()
    local Character = LocalPlayer.Character
    if not Character or not Character.PrimaryPart then
        return nil
    end
    return Character
end
local function onCopyJoinScript_JobID()
    local kT = string.format('game:GetService("TeleportService"):TeleportToPlaceInstance(%d, "%s", game:GetService("Players").LocalPlayer)', game.PlaceId, hP)
    if setclipboard then
        setclipboard(kT)
    elseif toclipboard then
        toclipboard(kT)
    end
    Library:Notify("加入脚本已复制到剪贴板")
end
local function worker5()
    while not Library.Unloaded do
        if g0("AutoBuyShoes") then
            pcall(g8)
        end
        task.wait(1)
    end
end
local function onInputBegan()
    hI = tick()
end
local function fn318()
    hB = nil
    connection:Disconnect()
    connection2:Disconnect()
    connection3:Disconnect()
    print("+1 Backflip Keyboard Escape unloaded")
end
local function worker9()
    while not Library.Unloaded do
        task.wait(2)
        if g0("AntiAfk") then
            local lt = tick() - hI
            local lu = tick() - hE
            if lt >= 300 and lu >= 60 then
                pcall(he)
            else
                if lt < 300 and lu >= 300 then
                    pcall(he)
                end
            end
        end
    end
end
local function fn343(cm, cn)
    local j9 = hc(cm)
    local ka = j9 ~= nil and j9:FindFirstChild(cn) ~= nil
    return ka
end
local function onUnload()
    Library:Unload()
end
local function fn366()
    local iK = hf()
    local iL = iK and iK:FindFirstChildOfClass("Humanoid")
    return iL
end
local function fn377()
    local jM_1
    local jL_1
    jL_1, jM_1 = hA()
    if not jM_1 then
        return
    end
    hv = true
    hB = jM_1
end
local function fn379()
    table.clear(hs)
    table.clear(hn)
    table.clear(hj)
    local iV = Worlds.GetGiveWins()
    if not iV then
        return
    end
    for i, child in iV:GetChildren() do
        local attr = child:GetAttribute("WinAmount")
        local iW = typeof(attr) == "number" and child:GetAttribute("DoubleWinsProduct") ~= true
        if iW then
            hs[#hs + 1] = { Name = child.Name, Amount = attr }
        end
    end
    table.sort(hs, function(a3, a4)
        return a3.Amount < a4.Amount
    end)
    for i, v in ipairs(hs) do
        local iV_2 = string.format("%s Wins (%s)", hM(v.Amount), v.Name)
        v.Label = iV_2
        hn[#hn + 1] = iV_2
        hj[iV_2] = v
    end
end
local function fn399(ad, ae)
    return string.format('<font color="%s">%s</font>', ae, ad)
end
local function fn442(ap)
    local iB = string.format("%d", ap)
    local iB_1
    local iC = iB
    repeat
        iC, iB_1 = iC:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
    until iB_1 == 0
    return iC
end
local function fn452()
    local jE_1
    local jD_1
    jE_1, jD_1 = gY()
    if not jE_1 or not jD_1 then
        return
    end
    hv = false
    hB = jD_1
    RequestWin:FireServer(jE_1)
end
local function onHeartbeat()
    if not hB then
        return
    end
    local iN = hf()
    if not iN then
        return
    end
    local iO = hv and (iN:GetPivot().Position - hB.Position).Magnitude < 8
    if iO then
        return
    end
    iN:PivotTo(hB)
end
local function fn466()
    return hJ.Data
end
local function fn493(bv)
    local jl = hh[bv.Name]
    if jl then
        local OwnedTreadmills = hm().OwnedTreadmills
        local jn = typeof(OwnedTreadmills) == "table" and OwnedTreadmills[jl] == true
        return jn
    end
    local jl_1 = gV(bv)
    if typeof(jl_1) ~= "number" then
        return false
    end
    local jm_2 = hm().Rebirths or 0
    return jm_2 >= jl_1
end
local function fn503(bn)
    local GUI = bn:FindFirstChild("GUI")
    local je = GUI and GUI:FindFirstChild("RebirthText", true)
    local jf = je
    if je then
        je = jf:IsA("TextLabel")
    end
    if je then
        local je_1 = tonumber(jf.Text:match("(%d+)%s*Rebirth"))
        local Name = bn.Name
        local jg = je_1 or false
        g1[Name] = jg
    elseif GUI then
        g1[bn.Name] = 0
    end
    return g1[bn.Name]
end
local function onInputChanged(d_)
    local UserInputType = d_.UserInputType
    if UserInputType == Enum.UserInputType.MouseMovement or UserInputType == Enum.UserInputType.Gamepad1 then
        hI = tick()
    end
end
local function worker4()
    while not Library.Unloaded do
        if g0("AutoRebirth") then
            pcall(hC)
        end
        task.wait(2)
    end
end
local function fn545()
    local kz_1
    local ky_1
    local kx_1
    kx_1, ky_1, kz_1 = pcall(function()
        return ItemShopRequest:InvokeServer("GetStock")
    end)
    local kA = not kx_1 or ky_1 ~= true or typeof(kz_1) ~= "table"
    if kA then
        return
    end
    local ky_2 = kz_1.Items or {}
    for i, v in ipairs(ky_2) do
        local ky_3 = v.Count or 0
        local kx_4 = Items.GetWinPrice(v.ItemId)
        local kz_2 = ky_3 > 0 and typeof(kx_4) == "number"
        if kz_2 then
            local ky_4 = hm().Wins or 0
            kz_2 = ky_4 >= kx_4
        end
        if kz_2 then
            ItemShopRequest:InvokeServer("BuyWins", v.Slot, v.ItemId)
            task.wait(0.2)
        end
    end
end
local function fn547(cj)
    return LocalPlayer:FindFirstChild(cj)
end
local function worker8()
    while not Library.Unloaded do
        if g0("AutoEquipBestItems") then
            pcall(function()
                ItemAction:FireServer("EquipBest")
            end)
        end
        task.wait(3)
    end
end
local function fn595()
    local jV = hm()
    local jW = Worlds.GetCurrent()
    local jX_1 = jW and jW.Id or 1
    local jW_2 = Shoes.GetNextUnlockableShoeName(jV.OwnedShoes, jX_1)
    if not jW_2 then
        return
    end
    local jX_2 = Shoes.GetWinsCost(jW_2)
    local jY = typeof(jX_2) ~= "number"
    local j8 = if jY then 1 else 0
    local j6 = 2689 * j8 + 1624 * (1 - j8)
    local j7 = 703 * j8 + 3015 * (1 - j8)
    if not ((j6 * 2398 + j7 * 950 + j6 * j7) % 16777213 == 9006439) then
        local jZ = jV.Wins
        local j5 = if jZ then 1 else 0
        local j3 = 3611 * j5 + 3458 * (1 - j5)
        local j4 = 1854 * j5 + 2003 * (1 - j5)
        if not ((j3 * 583 + j4 * 3342 + j3 * j4) % 16777213 == 14996075) then
            jZ = 0
        end
        jY = jZ < jX_2
    end
    if jY then
        return
    end
    Shoe.Unlock:FireServer(jW_2)
end
local function fn609(S, T)
    local ix = Options[S]
    if ix == nil or ix.Value == nil then
        return T
    end
    return ix.Value
end
local function fn611(aM, aN)
    local iQ = aN and aN:IsA("BasePart")
    if iQ then
        local Position = aN.Position
        return CFrame.new(Position.X, Position.Y + aN.Size.Y / 2 + 3.5, Position.Z)
    end
    local Position = aM:GetPivot().Position
    return CFrame.new(Position.X, Position.Y + 4, Position.Z)
end
local function worker()
    local kW_1
    while true do
        task.wait(1)
        if Library.Unloaded then
            break
        end
        local kV = math.floor(os.clock() - hl)
        if kV < 60 then
            kW_1 = kV .. "s"
        elseif kV < 3600 then
            kW_1 = string.format("%dm %ds", kV // 60, kV % 60)
        else
            kW_1 = string.format("%dh %dm", kV // 3600, kV % 3600 // 60)
        end
        gU:SetText(hu("会话时长", kW_1, gW))
    end
end
local function fn655()
    Library.ScreenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")
end
local function fn668(cs)
    local kc = hc(cs)
    local kd = kc and kc:FindFirstChild("Equipped")
    local kc_1 = kd
    if kd then
        kd = kc_1:IsA("StringValue")
    end
    if kd then
        return kc_1.Value
    end
    return ""
end
local function fn692()
    local kM_1
    local kL_1
    if identifyexecutor then
        kM_1, kL_1 = identifyexecutor()
        local kN = kM_1 ~= ""
        local kO = type(kM_1) == "string" and kN
        if kO then
            local kN_1 = type(kL_1) == "string" and kL_1 ~= "" and kM_1 .. " " .. kL_1
            local kL_2 = kN_1
            local kS = if kL_2 then 1 else 0
            local kQ = 3922 * kS + 1602 * (1 - kS)
            local kR = 746 * kS + 1963 * (1 - kS)
            if not ((kQ * 1771 + kR * 681 + kQ * kR) % 16777213 == 10379700) then
                kL_2 = kM_1
            end
            ht = kL_2
        end
    end
end
Rebirth = nil
gQ = nil
gR = nil
TrailAction = nil
gT = nil
gU = nil
gV = nil
gW = nil
gX = nil
gY = nil
gZ = nil
Shoe = nil
g0 = nil
g1 = nil
connection = nil
g3 = nil
Request = nil
g5 = nil
Options = nil
AuraConfigurations = nil
g8 = nil
g9 = nil
RequestWin = nil
Toggles = nil
hc = nil
TrailConfigurations = nil
he = nil
hf = nil
hg = nil
hh = nil
hi = nil
hj = nil
Items = nil
hl = nil
hm = nil
hn = nil
connection3 = nil
Shoes = nil
hq = nil
LocalPlayer = nil
hs = nil
ht = nil
hu = nil
hv = nil
Worlds = nil
hx = nil
VirtualUser = nil
Library = nil
hA = nil
hB = nil
hC = nil
hD = nil
hE = nil
UserInputService = nil
hG = nil
ItemShopRequest = nil
hI = nil
hJ = nil
hK = nil
ItemAction = nil
hM = nil
connection2 = nil
AuraAction = nil
hP = nil
local h1_1
local hV_1, GameInfoGroup
UserInputService, VirtualUser, LocalPlayer = nil, nil, nil
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
UserInputService = game:GetService("UserInputService")
VirtualUser = game:GetService("VirtualUser")
LocalPlayer = Players.LocalPlayer
if getgenv then
    getgenv().gethui = function()
        return LocalPlayer:WaitForChild("PlayerGui")
    end
end
RequestWin, Request, Shoe, TrailAction, AuraAction, ItemAction, ItemShopRequest, Worlds, Shoes, Items, TrailConfigurations, AuraConfigurations, Rebirth, hJ, Library, Toggles, Options, g9, g3, h1_1, gW, hB, hv, connection, hs, hn, hj, hh, g0, hD, gZ, hK, hu, hM, hm, hf, gR, gX, hV_1, gY = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
local h2 = "+1 Backflip Keyboard Escape"
local Events = ReplicatedStorage:WaitForChild("Events")
local hU_1
RequestWin = Events:WaitForChild("WinButtons"):WaitForChild("RequestWin")
Request = Events:WaitForChild("Rebirth"):WaitForChild("Request")
Shoe = Events:WaitForChild("Shoe")
TrailAction = Events:WaitForChild("TrailAction")
AuraAction = Events:WaitForChild("AuraAction")
ItemAction = Events:WaitForChild("ItemAction")
ItemShopRequest = Events:WaitForChild("ItemShopRequest")
local Config = ReplicatedStorage:WaitForChild("Config")
local hX_3
Worlds = require(Config:WaitForChild("Worlds"))
Shoes = require(Config:WaitForChild("Shoes"))
Items = require(Config:WaitForChild("Items"))
local Modules = ReplicatedStorage:WaitForChild("Modules")
TrailConfigurations = require(Modules:WaitForChild("TrailConfigurations"))
AuraConfigurations = require(Modules:WaitForChild("AuraConfigurations"))
local ProductConfigurations = require(Modules:WaitForChild("ProductConfigurations"))
local Utility = ReplicatedStorage:WaitForChild("Utility")
Rebirth = require(Utility:WaitForChild("Rebirth"))
local PlayerData = require(Utility:WaitForChild("PlayerData"))
hJ = PlayerData.GetLocalPlayerReplicaWait()
Library = __BY_Library
pcall(fn655)
local ThemeManager = __BY_ThemeManager
local SaveManager = __BY_SaveManager
Toggles = Library.Toggles
Options = Library.Options
g0 = fn65
hD = fn609
if ("#7fd47f" or h1_1 and hV_1) and (not hV_1 and not hV_1 and (not g3 and not g3)) and not (("#7fd47f" or h1_1 and hV_1) and (not hV_1 and not hV_1 and (not g3 and not g3))) then
    gZ = "https://rscripts.net/@Jianke"
    g3 = fn324
else
    g3 = "https://rscripts.net/@Jianke"
    gZ = fn324
end
hK = fn399
hu = fn21
local h1_2 = "#7fd47f"
local h0 = "#6ec1ff"
gW = "#e8a34d"
local h3 = "#8b93a3"
hM = fn442
hm = fn466
hf = fn236
gR = fn366
hB = nil
hv = false
connection = RunService.Heartbeat:Connect(onHeartbeat)
gX = fn611
hs = {}
hn = {}
hj = {}
fn379()
gY = fn163
hh = {}
for k, v in pairs(ProductConfigurations.TreadmillProducts) do
    if typeof(v.ModelName) == "string" then
        hh[v.ModelName] = k
    end
end
g1, gV, hi, hA, hG, g5, hC, g8, hc, gT, hq, gQ, hx, hg = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
if (not gQ or not hc) and (not hc and not gQ) and ((not gQ or not gQ) and (not gQ or not gQ)) or not ((not gQ or not hc) and (not hc and not gQ) and ((not gQ or not gQ) and (not gQ or not gQ))) then
    g1 = {}
    gV = fn503
else
    gV = {}
    g1 = fn503
end
hi = fn493
hA = fn218
hG = fn452
g5 = fn377
hC = fn82
g8 = fn595
hc = fn547
gT = fn343
hq = fn668
gQ = fn89
hx = fn220
hg = fn545
local Window = Library:CreateWindow({
    Title = "剑客",
    Footer = { { Text = g9, Copyable = true }, "|", h2 },
    Icon = 12645376577,
    NotifySide = "Right",
    Size = UDim2.fromOffset(900, 640),
    ShowCustomCursor = false,
    CornerRadius = 10
})
local ItemsGroup
Library.ShowCustomCursor = false
local hT_1 = {
    Farm = Window:AddTab("刷", "gamepad-2"),
    Shop = Window:AddTab("商店", "shopping-cart"),
    Settings = Window:AddTab("设置", "settings")
}
ht, GameInfoGroup, gU, hP, hU_1 = nil, nil, nil, nil, nil
local hR_1 = 10
repeat
    local hS_2 = (hR_1 * 2 + 1) % 3 + 1
    if hS_2 <= 2 then
        if hS_2 <= 1 then
            local hS_3 = (vector.create((hR_1 * 2 + 7) % 11 + 1, (hR_1 * 9 + 6) % 13 + 1, (hR_1 * 12 + 13) % 17 + 1))
            local hW_1 = (vector.create((hR_1 * 3 + 9) % 11 + 1, (hR_1 * 8 + 13) % 13 + 1, (hR_1 * 2 + 4) % 17 + 1))
            local hX_1 = (vector.create((hR_1 * 3 + 2) % 11 + 1, (hR_1 * 11 + 13) % 13 + 1, (hR_1 * 14 + 11) % 17 + 1))
            local hY_1 = (vector.create((hR_1 * 1 + 7) % 5 + 1, (hR_1 * 4 + 7) % 7 + 1, (hR_1 * 2 + 5) % 9 + 1))
            if vector.dot(vector.cross(hS_3, (vector.cross(hW_1, hX_1))), hY_1) == vector.dot(hW_1 * vector.dot(hS_3, hX_1) - hX_1 * vector.dot(hS_3, hW_1), hY_1) then
                ht = "Unknown"
                pcall(fn692)
            else
                hT_1 = "Unknown"
                pcall(fn692)
            end
            hR_1 = (hR_1 + 5) % 12
        else
            if (hR_1 * 1 + 1) * 13 % 4 == ((hR_1 * 1 + 1) * 13 + 12) % 4 then
                hP = tostring(game.JobId)
            else
                gU = tostring(game.JobId)
            end
            hR_1 = (hR_1 + 8) % 12
        end
    else
        local hS_4 = (vector.create((hR_1 * 1 + 6) % 11 + 1, (hR_1 * 2 + 2) % 13 + 1, (hR_1 * 11 + 17) % 17 + 1))
        local hW_2 = (vector.create((hR_1 * 5 + 3) % 11 + 1, (hR_1 * 8 + 2) % 13 + 1, (hR_1 * 8 + 14) % 17 + 1))
        local lX = vector.cross(hS_4, hW_2)
        local lY = vector.dot(hS_4, hW_2)
        if vector.dot(lX, lX) + lY * lY == vector.dot(hS_4, hS_4) * vector.dot(hW_2, hW_2) + 5 then
            hP = #hU_1 > 18
        else
            hU_1 = #hP > 18
        end
        hR_1 = (hR_1 + 2) % 12
    end
until (hR_1 * 7 + 2) % 12 == 9
if hU_1 then
    local hQ_3 = 5
    repeat
        local hR_2 = {
            "fgidjqojad",
            "tde",
            "zmydkznt",
            "rzfyfuklsh",
            "nawgtam",
            "dljj",
            "uktzvcioae",
            "rthbvy",
            "evpckv",
            "aaxielqdkbtu",
            "lxcnfzfy",
            "fzqxfkjxb",
            "rwngr",
            "ofqdmmh",
            "izgoahvq"
        }
        if hR_2[(hQ_3 * 39 + 92) % 15 + 1] < hR_2[(hQ_3 * 39 + 92) % 15 + 1] then
            hP = string.sub(hU_1, 1, 18) .. "..."
        else
            hU_1 = string.sub(hP, 1, 18) .. "..."
        end
        hQ_3 = (hQ_3 + 5) % 8
    until (hQ_3 * 3 + 7) % 8 == 5
end
local hQ_4 = hU_1 or hP
hl = nil
hl = os.clock()
task.spawn(worker)
local h__1 = hT_1.Farm:AddLeftGroupbox("胜利", "trophy")
h__1:AddToggle("AutoFarmWins", { Text = "自动刷胜利", Default = false })
local hQ_5 = hn[1] or ""
ItemsGroup, hX_3, hI, hE, connection2, connection3, he = nil, nil, nil, nil, nil, nil, nil
h__1:AddDropdown("WinAmount", { Values = hn, Default = hQ_5, Searchable = true, Text = "胜利数量" })
h__1:AddSlider("WinDelay", { Text = "胜利延迟", Default = 0.55, Min = 0.3, Max = 3, Rounding = 2 })
local TrainingGroup = hT_1.Farm:AddRightGroupbox("训练", "footprints")
TrainingGroup:AddToggle("AutoTreadmill", { Text = "自动跑步机", Default = false })
TrainingGroup:AddToggle("AutoJump", { Text = "自动跳跃", Default = false })
TrainingGroup:AddToggle("AutoRebirth", { Text = "自动重生", Default = false })
local ShoesGroup = hT_1.Shop:AddLeftGroupbox("鞋", "footprints")
if ((hI or not hX_3) and (hX_3 and hX_3) and (not hX_3 or not hI or hX_3 and hX_3) or (hX_3 and hI or hI and hX_3) and ((not hX_3 or not hI) and (not hI or not hX_3))) and not ((hI or not hX_3) and (hX_3 and hX_3) and (not hX_3 or not hI or hX_3 and hX_3) or (hX_3 and hI or hI and hX_3) and ((not hX_3 or not hI) and (not hI or not hX_3))) then
    ItemsGroup:AddToggle("AutoBuyShoes", { Text = "自动购买鞋", Default = false })
    hT_1 = ShoesGroup.Shop:AddLeftGroupbox("物品", "backpack")
else
    ShoesGroup:AddToggle("AutoBuyShoes", { Text = "自动购买鞋", Default = false })
    ItemsGroup = hT_1.Shop:AddLeftGroupbox("物品", "backpack")
end
ItemsGroup:AddToggle("AutoBuyItemShop", { Text = "自动购买物品商店", Default = false })
ItemsGroup:AddToggle("AutoEquipBestItems", { Text = "自动装备最佳物品", Default = false })
local CosmeticsGroup = hT_1.Shop:AddRightGroupbox("外观", "sparkles")
CosmeticsGroup:AddToggle("AutoBuyTrails", { Text = "自动购买拖尾", Default = false })
CosmeticsGroup:AddToggle("AutoBuyAuras", { Text = "自动购买光环", Default = false })
local MenuGroup = hT_1.Settings:AddLeftGroupbox("菜单", "wrench")
MenuGroup:AddLabel("菜单按键"):AddKeyPicker("MenuKeybind", { Default = "RightShift", NoUI = true, Text = "菜单按键" })
hI = tick()
hE = tick()
pcall(function()
    for i, v in ipairs(getconnections(LocalPlayer.Idled)) do
        local k7 = v
        pcall(function()
            k7:Disable()
        end)
    end
end)
he = fn213
connection2 = UserInputService.InputBegan:Connect(onInputBegan)
connection3 = UserInputService.InputChanged:Connect(onInputChanged)
MenuGroup:AddToggle("AntiAfk", { Text = "防挂机", Default = true })
MenuGroup:AddButton("卸载", onUnload)
Library.ToggleKeybind = Options.MenuKeybind
Library:OnUnload(fn318)
ThemeManager:SetLibrary(Library)
ThemeManager:SetFolder("Jianke")
ThemeManager:SaveDefault("Monochrome")
SaveManager:SetLibrary(Library)
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({ "MenuKeybind" })
SaveManager:SetFolder("Jianke/Plus1BackflipKeyboardEscape")
SaveManager:BuildConfigSection(hT_1.Settings)
ThemeManager:ApplyToTab(hT_1.Settings)
ThemeManager:LoadDefault()
SaveManager:LoadAutoloadConfig()
task.spawn(worker2)
task.spawn(worker3)
task.spawn(worker4)
task.spawn(worker5)
task.spawn(worker6)
task.spawn(worker7)
task.spawn(worker8)
task.spawn(worker9)
Library:Notify("+1 后空翻键盘逃脱已加载")
