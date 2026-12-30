-- 游戏：+1 Fart to Break Doors（PlaceId 120285538222067）
-- 原文件：+1 Fart to Break Doors [120285538222067].lua
-- 说明：界面文案已译中文并套用 WindUI 模板，逻辑与内部标识保留原文。

-- ===== WindUI 适配层（白羽模板）===== 开始
-- ============================================================
-- 白羽 WindUI 适配层（Obsidian / Linoria API 兼容层）
-- 用途：转换器把本文件原样注入每个转换后脚本顶部（文件头注释之后、
--       原代码之前）。原代码里 Library / ThemeManager / SaveManager 的
--       远程 loadstring 赋值会被替换为 __BY_Library / __BY_ThemeManager /
--       __BY_SaveManager，本文件只对外暴露这六个 local，其余全部包在
--       do ... end 作用域内，不污染原脚本的变量空间。
-- 原则：元素状态以适配层为准（Toggles / Options 注册表），WindUI 控件
--       只是视图；所有 WindUI 调用都 pcall 包裹，控件创建失败时降级为
--       说明段落或纯状态对象，保证原脚本不因 UI 报错中断。
-- 已知降级：左右栏（Left / Right Groupbox）合并为单列分组；SubTab 与
--       Tabbox 的子页降级为同级 Tab；DependencyBox 不做显隐联动，控件
--       始终可见；主题由模板随机品质背景接管，ThemeManager 基本空操作；
--       Footer / Icon / NotifySide / ShowCustomCursor / CornerRadius /
--       AutoShow / Center 等窗口外观参数忽略；ScreenGui 为一个禁用的
--       占位 ScreenGui（可安全设置 Parent / Destroy，但不承载真实 UI）。
-- 2026-12-29 修复轮：手机悬浮按钮（44x44 可拖拽、点击切换窗口、位置记忆、
--       设置区开关找回）+ AddDraggableLabel/Button/ImageButton；配置命名空间
--       隔离（转换器注入 PlaceId，默认 Folder=BYConfig/<命名空间>，只设根目录
--       时自动补命名空间）；补齐 AddDialog/CreateDivider/AddWatermark 与
--       SetGlow/SetDPIScale/ApplyTheme 无害实现、CreateConfigManager/
--       CreateThemeManager 基础配置/主题区。下拉选项英文暂不译（下一轮做
--       显示/内部值分离）。
-- ============================================================

local __BY_Library, __BY_ThemeManager, __BY_SaveManager
local __BY_Fluent, __BY_Rayfield, __BY_InterfaceManager

do

-- 1. 基础状态与工具函数
local unpack = unpack or table.unpack

-- 配置命名空间：转换器按游戏 PlaceId 注入（无 PlaceId 用脚本名哈希）；
-- 未注入（占位符原样）时回退 default
local BY_NAMESPACE = "120285538222067"
if BY_NAMESPACE:sub(1, 2) == "__" then
	BY_NAMESPACE = "default"
end

local BY = {
	namespace = BY_NAMESPACE,
	windowVisible = true,
	floatGui = nil,         -- 悬浮层 ScreenGui（按钮/对话框/水印共用）
	floatButton = nil,      -- 主悬浮按钮句柄
	floatButtonVisible = true,
	dialogues = {},         -- AddDialog 注册表（Library.Dialogues）
	windUI = nil,           -- WindUI 库本体（懒加载，首次 CreateWindow / Notify 时）
	windTried = false,      -- 是否已尝试加载 WindUI（只试一次）
	background = nil,       -- 背景 / 主题模块
	themeInfo = nil,        -- Background.GetImage() 的返回值
	window = nil,           -- WindUI 原生窗口
	windowWrapper = nil,    -- 给原脚本的 Window 包装对象
	windowTitle = nil,
	sectionFunc = nil,      -- WindUI「功能」分区
	sectionSet = nil,       -- WindUI「设置」分区
	tabCount = 0,
	firstTabSelected = false,
	settingsTab = nil,      -- 第一个设置类 Tab（或自动补建的「窗口设置」）
	hideKeyInjected = false,
	hideKey = "L",          -- 隐藏界面默认键（原脚本有 MenuKeybind 时以原为准）
	hideKeybindWind = nil,  -- 设置区「隐藏界面」Keybind 的 WindUI 控件
	menuKeybindCreated = false,
	unloaded = false,
	unloadCallbacks = {},
	toggleKeybind = nil,    -- Library.ToggleKeybind 的真实存放处
	keypickers = {},        -- 全部 KeyPicker 元素（统一监听按键）
	keyListenerStarted = false,
	connections = {},
	configName = "default",
	configDropdown = nil,   -- 配置区「已有配置」下拉（用于刷新列表）
	library = nil,
	saveManager = nil,
	themeManager = nil,
}

local Toggles = {}
local Options = {}

-- 前向声明：悬浮层函数在第 6.5 节定义，设置区/窗口/Unload 处要用到
local toggleWindowVisibility, createFloatButton, setFloatVisible
local showDialog, destroyFloatLayer

local function toText(value, fallback)
	if value == nil then
		return fallback
	end
	local ok, text = pcall(tostring, value)
	if ok and text ~= nil and text ~= "" then
		return text
	end
	return fallback
end

local function clampNumber(value, minValue, maxValue)
	if minValue ~= nil and value < minValue then
		return minValue
	end
	if maxValue ~= nil and value > maxValue then
		return maxValue
	end
	return value
end

local function roundTo(value, decimals)
	local mult = 10 ^ (decimals or 0)
	return math.floor(value * mult + 0.5) / mult
end

-- 值相等判断（Multi 下拉的集合表做浅比较）
local function valueEquals(a, b)
	if a == b then
		return true
	end
	if type(a) == "table" and type(b) == "table" then
		for k, v in pairs(a) do
			if b[k] ~= v then
				return false
			end
		end
		for k, v in pairs(b) do
			if a[k] ~= v then
				return false
			end
		end
		return true
	end
	return false
end

-- 安全调用对象方法：按候选方法名依次尝试，任一成功即返回 true
local function tryMethod(obj, names, ...)
	if obj == nil then
		return false
	end
	local args = { ... }
	local argc = select("#", ...)
	for i = 1, #names do
		local ok, fn = pcall(function()
			return obj[names[i]]
		end)
		if ok and type(fn) == "function" then
			local ok2 = pcall(function()
				fn(obj, unpack(args, 1, argc))
			end)
			if ok2 then
				return true
			end
		end
	end
	return false
end

-- 通用占位对象：任意字段访问 / 调用都不报错，返回自身
local dummyFn
local dummy = setmetatable({}, {
	__index = function()
		return dummyFn
	end,
	__call = function()
		return dummy
	end,
})
dummyFn = function()
	return dummy
end

-- 拼接控件说明（Tooltip + 降级提示等）
local function joinDesc(parts)
	local out = {}
	for i = 1, #parts do
		local part = parts[i]
		if type(part) == "string" and part ~= "" then
			out[#out + 1] = part
		end
	end
	if #out == 0 then
		return nil
	end
	return table.concat(out, "；")
end

-- 判断是否为 Color3（typeof 只在 Roblox 环境存在，做守卫）
local function isColor3(value)
	if typeof ~= nil then
		local ok, result = pcall(typeof, value)
		return ok and result == "Color3"
	end
	return false
end

local function hexToColor(hex)
	if type(hex) ~= "string" then
		return nil
	end
	local ok, color = pcall(function()
		return Color3.fromHex(hex)
	end)
	if ok and isColor3(color) then
		return color
	end
	-- 手工解析兜底（#RRGGBB / RRGGBB）
	local clean = hex:gsub("#", "")
	if #clean == 6 then
		local r = tonumber(clean:sub(1, 2), 16)
		local g = tonumber(clean:sub(3, 4), 16)
		local b = tonumber(clean:sub(5, 6), 16)
		if r and g and b then
			local ok2, color2 = pcall(function()
				return Color3.fromRGB(r, g, b)
			end)
			if ok2 then
				return color2
			end
		end
	end
	return nil
end

local function colorToHex(color)
	if not isColor3(color) then
		return "#FFFFFF"
	end
	local ok, hex = pcall(function()
		return color:ToHex()
	end)
	if ok and type(hex) == "string" and hex ~= "" then
		if hex:sub(1, 1) ~= "#" then
			hex = "#" .. hex
		end
		return hex
	end
	local ok2, fallback = pcall(function()
		return string.format("#%02X%02X%02X",
			math.floor(color.R * 255 + 0.5),
			math.floor(color.G * 255 + 0.5),
			math.floor(color.B * 255 + 0.5))
	end)
	if ok2 then
		return fallback
	end
	return "#FFFFFF"
end

-- 键名归一化：接受字符串 / Enum.KeyCode / {key=, mode=} 表
local function normalizeKeyName(value)
	if type(value) == "string" and value ~= "" then
		return value
	end
	if value ~= nil and typeof ~= nil then
		local ok, kind = pcall(typeof, value)
		if ok and kind == "EnumItem" then
			local ok2, name = pcall(function()
				return value.Name
			end)
			if ok2 and type(name) == "string" then
				return name
			end
		end
	end
	return nil
end

-- 2. WindUI 懒加载（模板两处远程加载，不引入其它远程加载）
local function httpGetBody(url)
	local req = request
	if type(req) ~= "function" and type(syn) == "table" then
		req = syn.request
	end
	if type(req) ~= "function" then
		req = http_request
	end
	if type(req) ~= "function" then
		return nil
	end
	local ok, res = pcall(req, { Url = url })
	if not ok or res == nil then
		return nil
	end
	if type(res) == "string" then
		return res
	end
	if type(res) == "table" then
		return res.Body or res.body
	end
	return nil
end

local function loadRemoteModule(url)
	local body = httpGetBody(url)
	if type(body) ~= "string" or body == "" then
		return nil
	end
	local ok, fn = pcall(loadstring, body)
	if not ok or type(fn) ~= "function" then
		return nil
	end
	local ok2, result = pcall(fn)
	if not ok2 then
		return nil
	end
	return result
end

local function notifyRaw(title, content, duration)
	if BY.windUI ~= nil then
		local ok = pcall(function()
			BY.windUI:Notify({
				Title = toText(title, "提示"),
				Content = toText(content, ""),
				Duration = tonumber(duration) or 5,
			})
		end)
		if ok then
			return
		end
	end
	-- WindUI 不可用时降级为控制台输出
	local line = "[白羽] " .. toText(title, "提示")
	if content ~= nil and tostring(content) ~= "" then
		line = line .. "：" .. tostring(content)
	end
	if warn ~= nil then
		warn(line)
	else
		print(line)
	end
end

-- 注册随机品质背景主题并应用（首次加载与「重新随机背景」共用）
local function applyRandomBackground(notifyIt)
	if BY.windUI == nil or BY.background == nil then
		return false
	end
	if type(BY.background) ~= "table" or type(BY.background.GetImage) ~= "function" then
		return false
	end
	local ok, tb = pcall(BY.background.GetImage)
	if not ok or type(tb) ~= "table" or type(tb.theme) ~= "table" then
		return false
	end
	BY.themeInfo = tb
	if notifyIt then
		notifyRaw("背景已切换", "获得 " .. toText(tb.rarity, "未知") .. " 品质背景", 10)
	end
	pcall(function()
		BY.windUI:AddTheme({
			Name = tb.theme.Name,
			Accent = hexToColor(tb.theme.Accent),
			Background = hexToColor(tb.theme.Background),
			Outline = hexToColor(tb.theme.Outline),
			Text = hexToColor(tb.theme.Text),
			Placeholder = hexToColor(tb.theme.Placeholder),
			Button = hexToColor(tb.theme.Button),
			Icon = hexToColor(tb.theme.Icon),
		})
	end)
	if tb.theme.Name ~= nil then
		pcall(function()
			BY.windUI:SetTheme(tb.theme.Name)
		end)
	end
	return true
end

local function ensureWind()
	if BY.windTried then
		return BY.windUI
	end
	BY.windTried = true
	BY.windUI = loadRemoteModule("https://raw.githubusercontent.com/Zer0neK/o/refs/heads/main/U.lua")
	if BY.windUI == nil then
		return nil
	end
	BY.background = loadRemoteModule("https://raw.githubusercontent.com/Zer0neK/o/refs/heads/main/b.lua")
	applyRandomBackground(true)
	pcall(function()
		BY.windUI:SetNotificationLower(true)
	end)
	pcall(function()
		BY.windUI:SetFont("rbxassetid://12187366846")
	end)
	return BY.windUI
end

-- 设置窗口显隐键（MenuKeybind / 隐藏界面 Keybind 共用入口）
local function setMenuKey(keyName)
	keyName = normalizeKeyName(keyName)
	if keyName == nil or keyName == "None" then
		return
	end
	BY.hideKey = keyName
	if BY.window ~= nil and Enum ~= nil then
		pcall(function()
			local code = Enum.KeyCode[keyName]
			if code ~= nil then
				BY.window:SetToggleKey(code)
			end
		end)
	end
	-- 同步设置区「隐藏界面」控件显示（若已创建且不是它自己触发的）
	if BY.hideKeybindWind ~= nil and not BY._syncingHideKey then
		BY._syncingHideKey = true
		tryMethod(BY.hideKeybindWind, { "SetValue", "Set" }, keyName)
		BY._syncingHideKey = false
	end
end

-- 3. 元素对象（状态以适配层为准，WindUI 控件只是视图）
-- 前向声明：控件创建函数在第 4 节定义，元素方法里要用到
local createKeyPicker, createColorPicker

local elementMethods = {}
local elementFieldNames = {
	Value = true, Values = true, Multi = true, Mode = true,
	Transparency = true, Color = true, Min = true, Max = true,
	Rounding = true, Suffix = true, Prefix = true, AllowNull = true,
	DoesWrap = true, NoUI = true, State = true, Text = true,
	Type = true, Disabled = true, Visible = true,
	-- Fluent / Rayfield 元素字段：缺失时返回 nil，不能冒充成函数
	Title = true, Name = true, Description = true, Content = true,
	value = true, CurrentValue = true, Flag = true, flag = true,
}

-- 在 Values 里按字符串相等找回原始类型的值（Values 可能含数字等）
local function matchOriginalValue(values, raw)
	if type(values) == "table" then
		for i = 1, #values do
			if values[i] == raw or tostring(values[i]) == tostring(raw) then
				return values[i]
			end
		end
	end
	return raw
end

-- 各类型值归一化
local function normalizeValue(el, raw)
	local kind = el.Type
	if type(raw) == "table" and raw.Value ~= nil
		and kind ~= "ColorPicker" and kind ~= "KeyPicker"
		and not (kind == "Dropdown" and el.Multi) then
		raw = raw.Value
	end
	if kind == "Toggle" then
		return raw == true or raw == 1 or raw == "true"
	elseif kind == "Slider" then
		local num = tonumber(raw)
		if num == nil then
			num = tonumber(el.Value) or el._min or 0
		end
		num = clampNumber(num, el._min, el._max)
		return roundTo(num, el._rounding or 0)
	elseif kind == "Dropdown" then
		if el.Multi then
			local set = {}
			if type(raw) == "table" then
				-- 同时兼容数组 { "A", "B" } 与集合 { A = true }
				for k, v in pairs(raw) do
					if type(k) == "number" and v ~= nil and v ~= false then
						set[matchOriginalValue(el.Values, v)] = true
					elseif type(k) == "string" and v == true then
						set[matchOriginalValue(el.Values, k)] = true
					end
				end
			elseif raw ~= nil then
				set[matchOriginalValue(el.Values, raw)] = true
			end
			return set
		else
			if raw == nil then
				return nil
			end
			if type(raw) == "table" then
				-- 单选收到表时取第一个元素 / 第一个键
				if raw[1] ~= nil then
					raw = raw[1]
				else
					local firstKey = next(raw)
					if firstKey == nil then
						return nil
					end
					raw = firstKey
				end
			end
			return matchOriginalValue(el.Values, raw)
		end
	elseif kind == "Input" then
		if raw == nil then
			return ""
		end
		local text = tostring(raw)
		if el._numeric then
			text = text:gsub("[^%d%.%-]", "")
		end
		return text
	elseif kind == "ColorPicker" then
		if isColor3(raw) then
			return raw
		end
		if type(raw) == "string" then
			return hexToColor(raw) or el.Value
		end
		if type(raw) == "table" then
			-- 兼容 {hex=, transparency=} 与 Linoria 的 {hex, transparency}
			local hex = raw.hex or raw.Hex or raw[1]
			local transparency = raw.transparency
			if transparency == nil then
				transparency = raw.Transparency
			end
			if transparency == nil and type(raw[2]) == "number" then
				transparency = raw[2]
			end
			if type(transparency) == "number" then
				el.Transparency = clampNumber(transparency, 0, 1)
			end
			if isColor3(hex) then
				return hex
			end
			return hexToColor(hex) or el.Value
		end
		return el.Value
	elseif kind == "KeyPicker" then
		if type(raw) == "table" then
			-- 兼容 {key=, mode=} 与 Linoria 的 {key, mode}
			local mode = raw.mode or raw.Mode or raw[2]
			if type(mode) == "string" and mode ~= "" then
				el.Mode = mode
			end
			local key = normalizeKeyName(raw.key or raw.Key or raw[1])
			if key ~= nil then
				return key
			end
			return el.Value or "None"
		end
		local key = normalizeKeyName(raw)
		if key ~= nil then
			return key
		end
		return el.Value or "None"
	end
	return raw
end

-- 把适配层状态同步回 WindUI 控件（方法不保证存在，全部 pcall 尝试）
local function syncWindElement(el)
	if el._wind == nil then
		return
	end
	el._syncing = true
	local kind = el.Type
	if kind == "Toggle" then
		tryMethod(el._wind, { "SetValue", "Set" }, el.Value)
	elseif kind == "Slider" then
		tryMethod(el._wind, { "SetValue", "Set" }, el.Value)
	elseif kind == "Dropdown" then
		if el.Multi then
			local arr = {}
			for k in pairs(el.Value or {}) do
				arr[#arr + 1] = k
			end
			tryMethod(el._wind, { "SetValue", "Set" }, arr)
		else
			tryMethod(el._wind, { "SetValue", "Set" }, el.Value)
		end
	elseif kind == "Input" then
		tryMethod(el._wind, { "SetValue", "Set" }, el.Value)
	elseif kind == "ColorPicker" then
		tryMethod(el._wind, { "SetValue", "Set", "SetColor" }, el.Value)
	elseif kind == "KeyPicker" then
		tryMethod(el._wind, { "SetValue", "Set", "SetKeybind" }, el.Value)
	end
	el._syncing = false
end

-- 触发回调：原 Callback + 全部 OnChanged（KeyPicker 的 Callback 是状态回调，
-- 不在这里触发，改键时只触发 OnChanged）
local function fireValueCallbacks(el)
	if el.Type ~= "KeyPicker" and type(el._callback) == "function" then
		pcall(el._callback, el.Value)
	end
	local callbacks = el._callbacks
	for i = 1, #callbacks do
		pcall(callbacks[i], el.Value)
	end
end

-- 统一写值入口。source: "WindUI"（用户操作）/ "SetValue"（代码设置，
-- 即使值未变化也触发回调，与 Linoria 行为一致）/ 其它内部来源。
-- _setting 守卫防递归：回调里再对同一元素 SetValue 会被忽略。
local function applyValue(el, raw, source)
	if el._setting then
		return el.Value
	end
	local newValue = normalizeValue(el, raw)
	local changed = not valueEquals(el.Value, newValue)
	el.Value = newValue
	-- 同步 Fluent / Rayfield 风格的别名字段（gen2 读 .value，经典版读 .CurrentValue）
	el.value = newValue
	el.CurrentValue = newValue
	if el.Type == "ColorPicker" then
		el.Color = newValue
	end
	if el.Type == "KeyPicker" then
		if el._idx == "MenuKeybind" or BY.toggleKeybind == el then
			setMenuKey(newValue)
		end
	end
	if changed or source == "SetValue" then
		el._setting = true
		if source ~= "WindUI" then
			syncWindElement(el)
		end
		fireValueCallbacks(el)
		el._setting = false
	end
	return el.Value
end

-- 创建元素并注册到 Toggles / Options（Toggle 两边都注册，兼容两种取法）
local function makeElement(idx, kind, opts, group)
	opts = type(opts) == "table" and opts or {}
	local elTitle = toText(opts.Text or opts.Title or opts.Name, toText(idx, kind))
	local el = {
		_idx = idx,
		Type = kind,
		Text = elTitle,
		Title = elTitle,
		Name = elTitle,
		Value = nil,
		Disabled = opts.Disabled == true,
		Visible = true,
		_callbacks = {},
		_callback = nil,
		_group = group,
		_wind = nil,
		_setting = false,
		_syncing = false,
		_initializing = true,
	}
	setmetatable(el, {
		__index = function(t, k)
			-- 内部字段（_ 开头）与已知数据字段缺失时必须返回 nil，
			-- 不能被下面的方法兜底冒充成函数
			if type(k) == "string" and (k:sub(1, 1) == "_" or elementFieldNames[k]) then
				return nil
			end
			local method = elementMethods[k]
			if method ~= nil then
				return method
			end
			-- 未知方法兜底：可调用、不报错、返回元素自身便于链式调用
			return function()
				return t
			end
		end,
	})
	if idx ~= nil then
		if kind == "Toggle" then
			Toggles[idx] = el
			Options[idx] = el
		else
			Options[idx] = el
		end
	end
	return el
end

-- 元素通用方法
function elementMethods.OnChanged(el, fn)
	if type(fn) == "function" then
		el._callbacks[#el._callbacks + 1] = fn
	end
	return el
end

function elementMethods.SetValue(el, value)
	applyValue(el, value, "SetValue")
	return el
end

-- Rayfield 风格 Set：普通元素等价 SetValue；Label / Stat 更新显示文本
function elementMethods.Set(el, value)
	if el.Type == "Label" then
		el.Value = value
		el.value = value
		el.CurrentValue = value
		if el._statTitle ~= nil then
			el.Text = el._statTitle .. ": " .. toText(value, "")
		else
			el.Text = toText(value, el.Text)
		end
		el.Title = el.Text
		el.Name = el.Text
		tryMethod(el._wind, { "SetTitle", "SetText", "SetDesc" }, el.Text)
		return el
	end
	applyValue(el, value, "SetValue")
	return el
end

function elementMethods.SetText(el, text)
	el.Text = toText(text, el.Text)
	if el.Type == "Label" then
		el.Value = el.Text
	end
	tryMethod(el._wind, { "SetTitle", "SetText", "SetDesc" }, el.Text)
	return el
end

function elementMethods.SetDesc(el, desc)
	tryMethod(el._wind, { "SetDesc", "SetDescription" }, toText(desc, ""))
	return el
end
elementMethods.SetDescription = elementMethods.SetDesc
elementMethods.SetTitle = elementMethods.SetText
elementMethods.SetName = elementMethods.SetText

function elementMethods.SetValues(el, values)
	if type(values) == "table" then
		el.Values = values
	end
	if el._wind ~= nil then
		local done = tryMethod(el._wind, { "Refresh", "SetValues", "UpdateValues", "SetOptions" }, el.Values)
		if not done then
			-- WindUI 元素不支持刷新选项时，至少同步当前值
			syncWindElement(el)
		end
	end
	return el
end
elementMethods.Refresh = function(el)
	if el.Type == "Dropdown" then
		return elementMethods.SetValues(el, el.Values)
	end
	syncWindElement(el)
	return el
end

function elementMethods.SetValueRGB(el, color, transparency)
	if type(transparency) == "number" then
		el.Transparency = clampNumber(transparency, 0, 1)
	end
	applyValue(el, color, "SetValue")
	return el
end

function elementMethods.SetTransparency(el, transparency)
	if type(transparency) == "number" then
		el.Transparency = clampNumber(transparency, 0, 1)
	end
	return el
end

function elementMethods.GetState(el)
	if el.Type == "KeyPicker" then
		if el.Mode == "Always" then
			return true
		elseif el.Mode == "Hold" then
			return el._held == true
		else
			return el._state == true
		end
	end
	return el.Value
end

function elementMethods.SetState(el, state)
	if el.Type == "KeyPicker" then
		el._state = state == true
		el.State = elementMethods.GetState(el)
		if type(el._stateCallback) == "function" then
			pcall(el._stateCallback, el.State)
		end
		return el
	end
	applyValue(el, state, "SetValue")
	return el
end

function elementMethods.SetMode(el, mode)
	if type(mode) == "string" and mode ~= "" then
		el.Mode = mode
		el.State = elementMethods.GetState(el)
	end
	return el
end

function elementMethods.SetVisible(el, visible)
	el.Visible = visible ~= false
	tryMethod(el._wind, { "SetVisible", "SetVisibility" }, el.Visible)
	return el
end

function elementMethods.SetDisabled(el, disabled)
	el.Disabled = disabled == true
	tryMethod(el._wind, { "SetDisabled", "SetLocked" }, el.Disabled)
	return el
end
elementMethods.SetStateEnabled = function(el, enabled)
	return elementMethods.SetDisabled(el, enabled == false)
end

-- 链式附加：Toggle / Label 上挂 KeyPicker / ColorPicker
function elementMethods.AddKeyPicker(el, idx, opts)
	return createKeyPicker(el._group, idx, opts, el)
end

function elementMethods.AddColorPicker(el, idx, opts)
	return createColorPicker(el._group, idx, opts, el)
end

function elementMethods.Destroy(el)
	tryMethod(el._wind, { "Destroy", "Remove" })
	el._wind = nil
	return el
end

-- 按钮的程序化触发
function elementMethods.Fire(el)
	if type(el._func) == "function" and not el.Disabled then
		pcall(el._func)
	end
	return el
end
elementMethods.Click = elementMethods.Fire

-- 4. WindUI 控件创建（失败降级为说明段落，元素状态始终可用）
local function createWindControl(group, methodName, controlOpts, noPlaceholder)
	if group == nil or group._wind == nil then
		return nil
	end
	local ok, result = pcall(function()
		return group._wind[methodName](group._wind, controlOpts)
	end)
	if ok and result ~= nil then
		return result
	end
	if ok and result == nil and methodName ~= "Paragraph" then
		-- 控件创建成功但不返回元素对象：状态仍由适配层维护
		return nil
	end
	if not noPlaceholder and methodName ~= "Paragraph" then
		pcall(function()
			group._wind:Paragraph({
				Title = toText(controlOpts.Title, "控件"),
				Desc = "（控件创建失败，状态仍可通过脚本读写）",
			})
		end)
	end
	return nil
end

-- WindUI 回调统一入口：初始化 / 同步期间的回调不触发原脚本逻辑
local function windCallback(el)
	return function(value, extra)
		if el._initializing or el._syncing then
			return
		end
		if el.Type == "ColorPicker" and type(extra) == "number" then
			el.Transparency = clampNumber(extra, 0, 1)
		end
		applyValue(el, value, "WindUI")
	end
end

local function finishElement(el, windElement)
	el._wind = windElement
	el._initializing = false
	el.value = el.Value
	el.CurrentValue = el.Value
	return el
end

local function createToggle(group, idx, opts)
	opts = type(opts) == "table" and opts or {}
	local el = makeElement(idx, "Toggle", opts, group)
	el._callback = opts.Callback
	el.Value = normalizeValue(el, opts.Default)
	local desc = joinDesc({
		opts.Tooltip,
		opts.Risky and "高风险功能" or nil,
		el.Disabled and "已禁用" or nil,
	})
	local wind = createWindControl(group, "Toggle", {
		Title = el.Text,
		Desc = desc,
		Default = el.Value,
		Callback = windCallback(el),
	})
	return finishElement(el, wind)
end

local function createSlider(group, idx, opts)
	opts = type(opts) == "table" and opts or {}
	local el = makeElement(idx, "Slider", opts, group)
	el._callback = opts.Callback
	el._min = tonumber(opts.Min) or 0
	el._max = tonumber(opts.Max) or 100
	if el._max < el._min then
		el._max = el._min
	end
	el._rounding = tonumber(opts.Rounding) or 0
	el.Min = el._min
	el.Max = el._max
	el.Rounding = el._rounding
	el.Suffix = opts.Suffix
	el.Prefix = opts.Prefix
	local defaultValue = opts.Default
	if defaultValue == nil then
		defaultValue = el._min
	end
	el.Value = normalizeValue(el, defaultValue)
	local unit = nil
	if opts.Prefix ~= nil or opts.Suffix ~= nil then
		unit = "单位：" .. toText(opts.Prefix, "") .. "数值" .. toText(opts.Suffix, "")
	end
	local desc = joinDesc({ opts.Tooltip, unit, el.Disabled and "已禁用" or nil })
	local step = tonumber(opts.Step) or (10 ^ (-el._rounding))
	local wind = createWindControl(group, "Slider", {
		Title = el.Text,
		Desc = desc,
		Step = step,
		Value = { Min = el._min, Max = el._max, Default = el.Value },
		Callback = windCallback(el),
	})
	return finishElement(el, wind)
end

local function createDropdown(group, idx, opts)
	opts = type(opts) == "table" and opts or {}
	local el = makeElement(idx, "Dropdown", opts, group)
	el._callback = opts.Callback
	el.Values = type(opts.Values) == "table" and opts.Values or {}
	el.Multi = opts.Multi == true
	el.AllowNull = opts.AllowNull == true
	if opts.Default ~= nil then
		el.Value = normalizeValue(el, opts.Default)
	elseif el.Multi then
		el.Value = {}
	elseif el.AllowNull then
		el.Value = nil
	else
		el.Value = el.Values[1]
	end
	-- WindUI 侧选项统一转字符串，回调再映射回原始类型值
	local windValues = {}
	for i = 1, #el.Values do
		windValues[i] = tostring(el.Values[i])
	end
	local windDefault = nil
	if el.Multi then
		windDefault = {}
		for k in pairs(el.Value or {}) do
			windDefault[#windDefault + 1] = tostring(k)
		end
	elseif el.Value ~= nil then
		windDefault = tostring(el.Value)
	end
	local desc = joinDesc({
		opts.Tooltip,
		el.Multi and "可多选" or nil,
		el.Disabled and "已禁用" or nil,
	})
	local wind = createWindControl(group, "Dropdown", {
		Title = el.Text,
		Desc = desc,
		Values = windValues,
		Value = windDefault,
		Multi = el.Multi,
		Callback = windCallback(el),
	})
	return finishElement(el, wind)
end

local function createInput(group, idx, opts)
	opts = type(opts) == "table" and opts or {}
	local el = makeElement(idx, "Input", opts, group)
	el._callback = opts.Callback
	el._numeric = opts.Numeric == true
	el._finished = opts.Finished == true
	el.Value = normalizeValue(el, opts.Default)
	local desc = joinDesc({
		opts.Tooltip,
		el._numeric and "仅数字" or nil,
		el.Disabled and "已禁用" or nil,
	})
	local callback = windCallback(el)
	if el._finished then
		-- Finished 语义：停止输入约 0.6 秒后才触发（防抖近似）
		local rawCallback = callback
		callback = function(value)
			if el._initializing or el._syncing then
				return
			end
			el._inputToken = (el._inputToken or 0) + 1
			local token = el._inputToken
			if type(task) == "table" and type(task.delay) == "function" then
				task.delay(0.6, function()
					if el._inputToken == token then
						rawCallback(value)
					end
				end)
			else
				rawCallback(value)
			end
		end
	end
	local wind = createWindControl(group, "Input", {
		Title = el.Text,
		Desc = desc,
		Value = el.Value,
		Placeholder = toText(opts.Placeholder, "请输入"),
		Callback = callback,
	})
	return finishElement(el, wind)
end

local function createButton(group, idx, opts)
	opts = type(opts) == "table" and opts or {}
	local el = makeElement(idx, "Button", opts, group)
	el.Value = nil
	el._func = opts.Func or opts.Callback
	el._doubleClick = opts.DoubleClick == true
	el._lastClick = 0
	local desc = joinDesc({
		opts.Tooltip,
		el._doubleClick and "需连点两次确认" or nil,
		el.Disabled and "已禁用" or nil,
	})
	local wind = createWindControl(group, "Button", {
		Title = el.Text,
		Desc = desc,
		Callback = function()
			if el.Disabled then
				return
			end
			if el._doubleClick then
				local now = os.clock()
				if now - el._lastClick > 3 then
					el._lastClick = now
					notifyRaw("请再次点击确认", el.Text, 3)
					return
				end
				el._lastClick = 0
			end
			if type(el._func) == "function" then
				pcall(el._func)
			end
		end,
	})
	return finishElement(el, wind)
end

local function createLabel(group, idx, text, opts)
	opts = type(opts) == "table" and opts or {}
	local el = makeElement(idx, "Label", { Text = text }, group)
	el.Value = el.Text
	el.DoesWrap = opts.DoesWrap
	local wind = createWindControl(group, "Paragraph", {
		Title = el.Text,
		Desc = toText(opts.Desc or opts.Description, ""),
	})
	return finishElement(el, wind)
end

-- 5. KeyPicker：WindUI Keybind 控件 + 全局按键监听维护状态
local function fireKeyState(el)
	local state = elementMethods.GetState(el)
	el.State = state
	if type(el._stateCallback) == "function" then
		pcall(el._stateCallback, state)
	end
	if el._syncToggle and el._parentToggle ~= nil then
		applyValue(el._parentToggle, state, "KeyPicker")
	end
end

local function handleKeyInput(el, isDown)
	local mode = el.Mode or "Toggle"
	local before = elementMethods.GetState(el)
	if mode == "Hold" then
		el._held = isDown
	elseif mode == "Always" then
		el._held = true
	else
		if isDown then
			el._state = not (el._state == true)
		end
	end
	local after = elementMethods.GetState(el)
	el.State = after
	if after ~= before then
		fireKeyState(el)
	end
end

local function ensureKeyListener()
	if BY.keyListenerStarted then
		return
	end
	BY.keyListenerStarted = true
	local ok, service = pcall(function()
		return game:GetService("UserInputService")
	end)
	if not ok or service == nil then
		return
	end
	local function onInput(input, processed, isDown)
		if processed then
			return
		end
		local keyName, inputType = nil, nil
		pcall(function()
			keyName = input.KeyCode.Name
		end)
		pcall(function()
			inputType = input.UserInputType.Name
		end)
		for i = 1, #BY.keypickers do
			local el = BY.keypickers[i]
			if el.Value ~= nil and el.Value ~= "None"
				and (el.Value == keyName or el.Value == inputType) then
				handleKeyInput(el, isDown)
			end
		end
	end
	pcall(function()
		BY.connections[#BY.connections + 1] = service.InputBegan:Connect(function(input, processed)
			onInput(input, processed, true)
		end)
	end)
	pcall(function()
		BY.connections[#BY.connections + 1] = service.InputEnded:Connect(function(input, processed)
			onInput(input, processed, false)
		end)
	end)
end

createKeyPicker = function(group, idx, opts, parentEl)
	opts = type(opts) == "table" and opts or {}
	local el = makeElement(idx, "KeyPicker", opts, group)
	if opts.Text == nil and opts.Title == nil and parentEl ~= nil then
		el.Text = parentEl.Text
	end
	el.Mode = toText(opts.Mode, "Toggle")
	el.NoUI = opts.NoUI == true
	el._stateCallback = opts.Callback
	el._syncToggle = opts.SyncToggleState == true
	if parentEl ~= nil and parentEl.Type == "Toggle" then
		el._parentToggle = parentEl
		parentEl._keyPicker = el
		if el._syncToggle then
			el._state = parentEl.Value == true
			-- 开关被手动切换时同步按键状态（不反向触发状态回调，防循环）
			parentEl._callbacks[#parentEl._callbacks + 1] = function(value)
				el._state = value == true
				el.State = elementMethods.GetState(el)
			end
		end
	end
	el.Value = normalizeValue(el, opts.Default)
	el._held = false
	if el._state == nil then
		el._state = false
	end
	el.State = elementMethods.GetState(el)
	BY.keypickers[#BY.keypickers + 1] = el
	ensureKeyListener()
	local desc = joinDesc({
		opts.Tooltip,
		el.NoUI and "菜单按键" or nil,
		"模式：" .. el.Mode,
	})
	-- NoUI 也建控件（方便用户改键），但创建失败时不放占位段落
	local wind = createWindControl(group, "Keybind", {
		Title = el.Text,
		Desc = desc,
		Value = el.Value,
		Callback = function(value)
			if el._initializing or el._syncing then
				return
			end
			applyValue(el, value, "WindUI")
		end,
	}, el.NoUI)
	finishElement(el, wind)
	if idx == "MenuKeybind" then
		BY.menuKeybindCreated = true
		-- 原脚本常先写 Library.ToggleKeybind = Options.MenuKeybind（此时为 nil），
		-- 这里补上赋值并立即应用为窗口显隐键
		if BY.library ~= nil then
			BY.library.ToggleKeybind = el
		else
			BY.toggleKeybind = el
			setMenuKey(el.Value)
		end
	end
	return el
end

createColorPicker = function(group, idx, opts, parentEl)
	opts = type(opts) == "table" and opts or {}
	local el = makeElement(idx, "ColorPicker", opts, group)
	if opts.Text == nil and opts.Title == nil and parentEl ~= nil then
		el.Text = parentEl.Text
	end
	el._callback = opts.Callback
	el.Transparency = clampNumber(tonumber(opts.Transparency) or 0, 0, 1)
	if parentEl ~= nil then
		parentEl._colorPicker = el
	end
	local defaultColor = opts.Default
	if not isColor3(defaultColor) then
		defaultColor = hexToColor(defaultColor)
	end
	if defaultColor == nil then
		defaultColor = hexToColor("#FFFFFF")
	end
	el.Value = defaultColor
	el.Color = defaultColor
	local wind = createWindControl(group, "Colorpicker", {
		Title = el.Text,
		Desc = opts.Tooltip,
		Default = defaultColor,
		Callback = windCallback(el),
	})
	return finishElement(el, wind)
end

-- 6. Group / Tab / Window 包装对象（未知 Add* 方法兜底不报错）
local groupMethods, tabMethods, windowMethods = {}, {}, {}
local makeGroup, makeTab, createTab, tabDefaultGroup, ensureSettingsTab

-- 解析 AddXxx 的标题参数：字符串 / {Title=} / {Text=} / {Name=}
local function parseTitleArg(arg, fallback)
	if type(arg) == "string" and arg ~= "" then
		return arg
	end
	if type(arg) == "table" then
		return toText(arg.Title or arg.Text or arg.Name, fallback)
	end
	return fallback
end

local function isSettingsTitle(title)
	if type(title) ~= "string" then
		return false
	end
	if title:find("设置", 1, true) ~= nil then
		return true
	end
	local lower = title:lower()
	return lower:find("setting", 1, true) ~= nil
end

makeGroup = function(windSection, tabWrapper, title)
	local group = {
		_wind = windSection,
		_tab = tabWrapper,
		_title = title,
	}
	return setmetatable(group, {
		__index = function(t, k)
			if type(k) == "string" and k:sub(1, 1) == "_" then
				return nil
			end
			local method = groupMethods[k]
			if method ~= nil then
				return method
			end
			if type(k) == "string" and k:sub(1, 3) == "Add" then
				-- 未知 Add*：返回同分组占位，后续链式添加仍可用
				return function()
					return makeGroup(t._wind, t._tab, t._title)
				end
			end
			return function()
				return t
			end
		end,
	})
end

-- Group 控件添加方法
function groupMethods.AddToggle(group, idx, opts)
	return createToggle(group, idx, opts)
end

function groupMethods.AddSlider(group, idx, opts)
	return createSlider(group, idx, opts)
end

function groupMethods.AddDropdown(group, idx, opts)
	return createDropdown(group, idx, opts)
end

function groupMethods.AddInput(group, idx, opts)
	return createInput(group, idx, opts)
end

function groupMethods.AddKeyPicker(group, idx, opts)
	return createKeyPicker(group, idx, opts, nil)
end

function groupMethods.AddColorPicker(group, idx, opts)
	return createColorPicker(group, idx, opts, nil)
end

-- AddButton 三种写法：({Text,Func}) / ("文本", func) / ("键", {Text,Func})
function groupMethods.AddButton(group, arg1, arg2)
	if type(arg1) == "table" then
		return createButton(group, nil, arg1)
	end
	if type(arg1) == "string" and type(arg2) == "function" then
		return createButton(group, nil, { Text = arg1, Func = arg2 })
	end
	if type(arg1) == "string" and type(arg2) == "table" then
		local opts = arg2
		if opts.Text == nil and opts.Title == nil then
			opts = { Text = arg1, Func = opts.Func or opts.Callback,
				DoubleClick = opts.DoubleClick, Tooltip = opts.Tooltip, Disabled = opts.Disabled }
			return createButton(group, nil, opts)
		end
		return createButton(group, arg1, opts)
	end
	return createButton(group, nil, { Text = toText(arg1, "按钮") })
end

-- AddLabel 三种写法：("文本", wrap) / ({Text,DoesWrap}) / ("键", {Text})
function groupMethods.AddLabel(group, arg1, arg2)
	if type(arg1) == "table" then
		return createLabel(group, nil, parseTitleArg(arg1, "标签"), arg1)
	end
	if type(arg1) == "string" and type(arg2) == "table" and (arg2.Text ~= nil or arg2.Title ~= nil) then
		return createLabel(group, arg1, parseTitleArg(arg2, arg1), arg2)
	end
	local opts = {}
	if type(arg2) == "boolean" then
		opts.DoesWrap = arg2
	elseif type(arg2) == "table" then
		opts = arg2
	end
	return createLabel(group, nil, toText(arg1, "标签"), opts)
end

function groupMethods.AddParagraph(group, arg1, arg2)
	if type(arg1) == "table" then
		return createLabel(group, nil, parseTitleArg(arg1, "说明"), arg1)
	end
	return createLabel(group, nil, toText(arg1, "说明"), { Desc = toText(arg2, "") })
end
groupMethods.AddStatusLabel = groupMethods.AddParagraph

function groupMethods.AddDivider(group)
	return createLabel(group, nil, "────────", {})
end
groupMethods.CreateDivider = groupMethods.AddDivider

-- DependencyBox：降级为同分组控件集合，不做显隐联动（控件始终可见）
function groupMethods.AddDependencyBox(group)
	local box = makeGroup(group._wind, group._tab, group._title)
	box._isDependencyBox = true
	return box
end

function groupMethods.SetupDependencies(group, dependencies)
	group._dependencies = dependencies
	return group
end

-- DiscordBox：降级为复制邀请链接的按钮（无链接时降级为说明段落）

-- PlayerInfo：降级为玩家信息段落
function groupMethods.AddPlayerInfo(group, idx, opts)
	opts = type(opts) == "table" and opts or {}
	local title = parseTitleArg(opts, "用户信息")
	local desc = ""
	local player = opts.Player
	if player ~= nil then
		pcall(function()
			desc = tostring(player.DisplayName) .. " @" .. tostring(player.Name)
				.. "（ID：" .. tostring(player.UserId) .. "）"
		end)
	end
	return createLabel(group, idx, title, { Desc = desc })
end

-- Tabbox 的 AddTab：降级为同分区下的同级 Tab
function groupMethods.AddTab(group, title, icon)
	local isSettings = false
	if group._tab ~= nil then
		isSettings = group._tab._isSettings == true
	end
	return createTab(parseTitleArg(title, "页面"), isSettings)
end

function groupMethods.SetVisible(group, visible)
	group._visible = visible ~= false
	return group
end

function groupMethods.SetDisabled(group, disabled)
	group._disabled = disabled == true
	return group
end

-- Tab 包装对象
makeTab = function(windTab, windSection, title, isSettings)
	local tab = {
		_windTab = windTab,
		_section = windSection,
		_title = title,
		_isSettings = isSettings == true,
		_defaultGroup = nil,
	}
	return setmetatable(tab, {
		__index = function(t, k)
			if type(k) == "string" and k:sub(1, 1) == "_" then
				return nil
			end
			local method = tabMethods[k]
			if method ~= nil then
				return method
			end
			if type(k) == "string" and k:sub(1, 3) == "Add" then
				if k:find("Groupbox", 1, true) ~= nil or k:find("Box", 1, true) ~= nil then
					return function(self, title)
						return tabMethods.AddLeftGroupbox(t, title)
					end
				end
				if k:find("Tab", 1, true) ~= nil then
					return function(self, title)
						return createTab(parseTitleArg(title, "页面"), t._isSettings)
					end
				end
				-- 其它未知 Add* 委托默认分组兜底
				return function(self, ...)
					local group = tabDefaultGroup(t)
					return group[k](group, ...)
				end
			end
			return function()
				return t
			end
		end,
	})
end

-- Tab 上直接 AddToggle 等写法：委托到懒建的默认分组
tabDefaultGroup = function(tab)
	if tab._defaultGroup == nil then
		local windSection = nil
		if tab._windTab ~= nil then
			pcall(function()
				windSection = tab._windTab:Section({ Title = toText(tab._title, "功能") })
			end)
		end
		tab._defaultGroup = makeGroup(windSection, tab, tab._title)
	end
	return tab._defaultGroup
end

local function makeGroupbox(tab, title)
	local windSection = nil
	if tab._windTab ~= nil then
		pcall(function()
			windSection = tab._windTab:Section({ Title = title })
		end)
	end
	return makeGroup(windSection, tab, title)
end

-- 左右栏信息丢失：Left / Right Groupbox 都降级为单列分组
function tabMethods.AddLeftGroupbox(tab, title)
	return makeGroupbox(tab, parseTitleArg(title, "分组"))
end
tabMethods.AddRightGroupbox = tabMethods.AddLeftGroupbox
tabMethods.AddGroupbox = tabMethods.AddLeftGroupbox

-- Tabbox：返回分组占位，其 AddTab 建同级 Tab
local function makeTabbox(tab, title)
	local box = makeGroup(nil, tab, parseTitleArg(title, "页面组"))
	box._isTabbox = true
	return box
end
tabMethods.AddLeftTabbox = makeTabbox
tabMethods.AddRightTabbox = makeTabbox
tabMethods.AddTabbox = makeTabbox

-- SubTab：降级为同分区同级 Tab（只用子标题）
function tabMethods.AddSubTab(tab, title)
	return createTab(parseTitleArg(title, "页面"), tab._isSettings)
end

-- Tab 直接添加控件（委托默认分组）
local delegateNames = {
	"AddToggle", "AddSlider", "AddDropdown", "AddInput", "AddButton",
	"AddLabel", "AddParagraph", "AddStatusLabel", "AddDivider",
	"AddDependencyBox", "AddDiscordBox", "AddPlayerInfo", "CreateDivider",
	"AddKeyPicker", "AddColorPicker",
}
for i = 1, #delegateNames do
	local name = delegateNames[i]
	tabMethods[name] = function(tab, ...)
		local group = tabDefaultGroup(tab)
		return groupMethods[name](group, ...)
	end
end

function tabMethods.SetVisible(tab, visible)
	tab._visible = visible ~= false
	return tab
end

function tabMethods.Select(tab)
	tryMethod(tab._windTab, { "Select", "Open" })
	return tab
end

-- 设置区固定「隐藏界面」Keybind（默认 L，原脚本 MenuKeybind 优先）
local function injectHideKeybind(tab)
	if BY.hideKeyInjected then
		return
	end
	BY.hideKeyInjected = true
	local group = tabMethods.AddLeftGroupbox(tab, "窗口")
	if group._wind == nil then
		return
	end
	local ok, wind = pcall(function()
		return group._wind:Keybind({
			Title = "隐藏界面",
			Desc = "默认按键：L",
			Value = BY.hideKey,
			Callback = function(value)
				if BY._syncingHideKey then
					return
				end
				local keyName = normalizeKeyName(value)
				if keyName == nil then
					return
				end
				setMenuKey(keyName)
				-- 与原脚本 MenuKeybind 保持一致
				local menuEl = Options.MenuKeybind
				if menuEl ~= nil and menuEl.Value ~= keyName then
					applyValue(menuEl, keyName, "WindUI")
				end
			end,
		})
	end)
	if ok then
		BY.hideKeybindWind = wind
	end
	-- 手机悬浮按钮开关：按钮被隐藏/拖丢时可在此找回
	pcall(function()
		group._wind:Toggle({
			Title = "显示悬浮按钮",
			Desc = "手机端点按悬浮按钮呼出/收起窗口，可拖动",
			Default = BY.floatButtonVisible ~= false,
			Callback = function(value)
				setFloatVisible(value)
			end,
		})
	end)
end

-- 6.5 手机悬浮层：可拖拽悬浮按钮（呼出/收起窗口）、对话框、水印
-- 前向声明在 BY 状态后；本节在 createWindow / injectHideKeybind 之前定义，
-- 供窗口创建后立即生成悬浮按钮、设置区开关找回。
local function byLogOnce(key, message)
	if BY._logged == nil then
		BY._logged = {}
	end
	if BY._logged[key] then
		return
	end
	BY._logged[key] = true
	if warn ~= nil then
		warn("[白羽适配层] " .. message)
	else
		print("[白羽适配层] " .. message)
	end
end

-- 窗口显隐切换：优先 WindUI 自带 Toggle，兜底 SetVisible 取反
toggleWindowVisibility = function()
	if BY.window == nil then
		return false
	end
	if tryMethod(BY.window, { "Toggle", "ToggleVisibility" }) then
		BY.windowVisible = not (BY.windowVisible ~= false)
		return true
	end
	local target = not (BY.windowVisible ~= false)
	if tryMethod(BY.window, { "SetVisible", "SetVisibility" }, target) then
		BY.windowVisible = target
		return true
	end
	byLogOnce("toggleWindow", "WindUI 窗口无 Toggle/SetVisible 方法，悬浮按钮无法切换显隐")
	return false
end

local function floatParent()
	if type(gethui) == "function" then
		local ok, gui = pcall(gethui)
		if ok and gui ~= nil then
			return gui
		end
	end
	local ok, coreGui = pcall(function()
		return game:GetService("CoreGui")
	end)
	if ok and coreGui ~= nil then
		return coreGui
	end
	local ok2, playerGui = pcall(function()
		return game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui", 5)
	end)
	if ok2 then
		return playerGui
	end
	return nil
end

-- 悬浮层共用 ScreenGui（重复执行先销毁旧的，避免两个按钮）
local function ensureFloatGui()
	if BY.floatGui ~= nil then
		local ok, parent = pcall(function()
			return BY.floatGui.Parent
		end)
		if ok and parent ~= nil then
			return BY.floatGui
		end
		BY.floatGui = nil
	end
	local parent = floatParent()
	if parent == nil then
		return nil
	end
	pcall(function()
		local old = parent:FindFirstChild("BY_FloatGui")
		if old ~= nil then
			old:Destroy()
		end
	end)
	local ok, gui = pcall(function()
		local screenGui = Instance.new("ScreenGui")
		screenGui.Name = "BY_FloatGui"
		screenGui.ResetOnSpawn = false
		screenGui.DisplayOrder = 999
		screenGui.IgnoreGuiInset = true
		screenGui.Parent = parent
		return screenGui
	end)
	if ok then
		BY.floatGui = gui
		return gui
	end
	return nil
end

local function viewportSize()
	local ok, size = pcall(function()
		return workspace.CurrentCamera.ViewportSize
	end)
	if ok and size ~= nil then
		return size
	end
	return nil
end

local function clampGuiPosition(guiObject, x, y)
	local size = viewportSize()
	local width = 44
	local height = 44
	pcall(function()
		width = guiObject.AbsoluteSize.X
		height = guiObject.AbsoluteSize.Y
	end)
	if size ~= nil then
		x = clampNumber(x, 0, math.max(0, size.X - width))
		y = clampNumber(y, 0, math.max(0, size.Y - height))
	else
		x = math.max(0, x)
		y = math.max(0, y)
	end
	return x, y
end

-- 悬浮按钮位置记忆：BYConfig/<命名空间>/floatpos.txt（与配置文件夹独立，
-- 原脚本 SetFolder 改路径也不影响找回位置）
local function floatPosPath()
	return "BYConfig/" .. BY.namespace .. "/floatpos.txt"
end

local function loadFloatPosition()
	if type(readfile) ~= "function" or type(isfile) ~= "function" then
		return nil
	end
	local okExists, exists = pcall(isfile, floatPosPath())
	if not okExists or exists ~= true then
		return nil
	end
	local ok, text = pcall(readfile, floatPosPath())
	if not ok or type(text) ~= "string" then
		return nil
	end
	local x, y = text:match("^(-?%d+%.?%d*),(-?%d+%.?%d*)$")
	if x == nil then
		return nil
	end
	return tonumber(x), tonumber(y)
end

local function saveFloatPosition(x, y)
	if type(writefile) ~= "function" then
		return
	end
	if type(makefolder) == "function" then
		pcall(makefolder, "BYConfig")
		pcall(makefolder, "BYConfig/" .. BY.namespace)
	end
	pcall(writefile, floatPosPath(), string.format("%d,%d", math.floor(x), math.floor(y)))
end

-- 通用可拖拽：按下拖动移动，移动距离小且松开视为点击触发 onClick
local function makeDraggable(guiObject, onClick, onDragEnd)
	local handle = { gui = guiObject, _connections = {}, _destroyed = false }
	local dragging = false
	local dragInput = nil
	local startInputPos = nil
	local startGuiPos = nil
	local moved = 0
	local function disconnectAll()
		for i = 1, #handle._connections do
			pcall(function()
				handle._connections[i]:Disconnect()
			end)
		end
		handle._connections = {}
	end
	local function connect(signal, fn)
		local ok, conn = pcall(function()
			return signal:Connect(fn)
		end)
		if ok and conn ~= nil then
			handle._connections[#handle._connections + 1] = conn
			BY.connections[#BY.connections + 1] = conn
		end
	end
	local okInput, inputService = pcall(function()
		return game:GetService("UserInputService")
	end)
	if not okInput then
		inputService = nil
	end
	connect(guiObject.InputBegan, function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		dragging = true
		dragInput = input
		moved = 0
		startInputPos = input.Position
		startGuiPos = guiObject.AbsolutePosition
	end)
	if inputService ~= nil then
		connect(inputService.InputChanged, function(input)
			if not dragging or dragInput == nil then
				return
			end
			if input.UserInputType ~= Enum.UserInputType.MouseMovement
				and input.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			local delta = input.Position - startInputPos
			moved = math.max(moved, math.abs(delta.X), math.abs(delta.Y))
			if moved >= 6 then
				local x, y = clampGuiPosition(guiObject,
					startGuiPos.X + delta.X, startGuiPos.Y + delta.Y)
				pcall(function()
					guiObject.Position = UDim2.fromOffset(x, y)
				end)
			end
		end)
		connect(inputService.InputEnded, function(input)
			if not dragging then
				return
			end
			if input.UserInputType ~= Enum.UserInputType.MouseButton1
				and input.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			dragging = false
			dragInput = nil
			if moved < 6 then
				if type(onClick) == "function" then
					pcall(onClick)
				end
			elseif type(onDragEnd) == "function" then
				local pos = guiObject.AbsolutePosition
				pcall(onDragEnd, pos.X, pos.Y)
			end
		end)
	end
	function handle.Destroy(self)
		if handle._destroyed then
			return handle
		end
		handle._destroyed = true
		disconnectAll()
		pcall(function()
			guiObject:Destroy()
		end)
		return handle
	end
	function handle.SetVisible(self, visible)
		pcall(function()
			guiObject.Visible = visible ~= false
		end)
		return handle
	end
	function handle.SetText(self, text)
		pcall(function()
			guiObject.Text = toText(text, "")
		end)
		return handle
	end
	return setmetatable(handle, {
		__index = function(t, k)
			if type(k) == "string" and k:sub(1, 1) == "_" then
				return nil
			end
			return function()
				return t
			end
		end,
	})
end

local function styleFloatObject(obj, cornerRadius)
	pcall(function()
		obj.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
		obj.BackgroundTransparency = 0.25
		obj.BorderSizePixel = 0
		obj.AutoButtonColor = false
	end)
	pcall(function()
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, cornerRadius or 22)
		corner.Parent = obj
	end)
	pcall(function()
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(255, 255, 255)
		stroke.Transparency = 0.6
		stroke.Thickness = 1
		stroke.Parent = obj
	end)
end

-- 主悬浮按钮：44x44 半透明圆钮，点击切换窗口，拖动记位置
createFloatButton = function()
	if BY.floatButton ~= nil or BY.unloaded then
		return BY.floatButton
	end
	local gui = ensureFloatGui()
	if gui == nil then
		byLogOnce("floatGui", "悬浮按钮父级不可用（gethui/CoreGui/PlayerGui 均失败）")
		return nil
	end
	local ok, button = pcall(function()
		local btn = Instance.new("TextButton")
		btn.Name = "BY_FloatButton"
		btn.Size = UDim2.fromOffset(44, 44)
		btn.Text = "菜单"
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.TextSize = 14
		btn.Font = Enum.Font.GothamBold
		btn.ZIndex = 10
		local savedX, savedY = loadFloatPosition()
		if savedX ~= nil and savedY ~= nil then
			local x, y = clampGuiPosition(btn, savedX, savedY)
			btn.Position = UDim2.fromOffset(x, y)
		else
			btn.Position = UDim2.new(0, 12, 0.5, -22)
		end
		btn.Parent = gui
		return btn
	end)
	if not ok or button == nil then
		byLogOnce("floatButton", "悬浮按钮创建失败")
		return nil
	end
	styleFloatObject(button, 22)
	BY.floatButtonVisible = true
	BY.floatButton = makeDraggable(button, function()
		toggleWindowVisibility()
	end, function(x, y)
		saveFloatPosition(x, y)
	end)
	return BY.floatButton
end

-- 设置区开关找回：显隐主悬浮按钮（不存在时先创建）
setFloatVisible = function(visible)
	BY.floatButtonVisible = visible ~= false
	if visible ~= false and BY.floatButton == nil then
		createFloatButton()
	end
	if BY.floatButton ~= nil then
		BY.floatButton:SetVisible(visible ~= false)
	end
end

-- AddDraggableLabel：可拖拽标签（文本, 图标名忽略）
local function addDraggableLabel(text, icon)
	local gui = ensureFloatGui()
	if gui == nil then
		return dummy
	end
	local labelText = toText(text, "标签")
	local ok, label = pcall(function()
		local obj = Instance.new("TextLabel")
		obj.Name = "BY_DraggableLabel"
		obj.Size = UDim2.fromOffset(math.max(64, #labelText * 8 + 24), 32)
		obj.Position = UDim2.new(0, 12, 0, 64)
		obj.Text = labelText
		obj.TextColor3 = Color3.fromRGB(255, 255, 255)
		obj.TextSize = 13
		obj.Font = Enum.Font.GothamBold
		obj.ZIndex = 10
		obj.Parent = gui
		return obj
	end)
	if not ok or label == nil then
		return dummy
	end
	styleFloatObject(label, 16)
	return makeDraggable(label, nil, nil)
end

-- AddDraggableButton：可拖拽按钮（文本, 回调）或 ({Text,Func/Callback})
local function addDraggableButton(arg1, arg2)
	local text = "按钮"
	local func = nil
	if type(arg1) == "table" then
		text = toText(arg1.Text or arg1.Title, text)
		func = arg1.Func or arg1.Callback
	else
		text = toText(arg1, text)
		func = arg2
	end
	local gui = ensureFloatGui()
	if gui == nil then
		return dummy
	end
	local ok, button = pcall(function()
		local obj = Instance.new("TextButton")
		obj.Name = "BY_DraggableButton"
		obj.Size = UDim2.fromOffset(56, 44)
		obj.Position = UDim2.new(0, 12, 0.5, 32)
		obj.Text = text
		obj.TextColor3 = Color3.fromRGB(255, 255, 255)
		obj.TextSize = 13
		obj.Font = Enum.Font.GothamBold
		obj.ZIndex = 10
		obj.Parent = gui
		return obj
	end)
	if not ok or button == nil then
		return dummy
	end
	styleFloatObject(button, 22)
	return makeDraggable(button, func, nil)
end

-- AddDraggableImageButton：可拖拽图片按钮
-- ({Icon, IconSize, Size, Position, Callback/Func})
local function addDraggableImageButton(opts)
	opts = type(opts) == "table" and opts or {}
	local gui = ensureFloatGui()
	if gui == nil then
		return dummy
	end
	local icon = opts.Icon or opts.Image
	local image = ""
	if type(icon) == "number" then
		image = "rbxassetid://" .. tostring(icon)
	elseif type(icon) == "string" and icon ~= "" then
		if icon:match("^%d+$") then
			image = "rbxassetid://" .. icon
		else
			image = icon
		end
	end
	local func = opts.Callback or opts.Func
	local ok, button = pcall(function()
		local obj = Instance.new("ImageButton")
		obj.Name = "BY_DraggableImageButton"
		obj.Size = opts.Size or UDim2.fromOffset(44, 44)
		obj.Position = opts.Position or UDim2.new(0, 12, 0.5, 84)
		obj.Image = image
		obj.ZIndex = 10
		obj.Parent = gui
		return obj
	end)
	if not ok or button == nil then
		return dummy
	end
	styleFloatObject(button, 22)
	return makeDraggable(button, func, nil)
end

-- AddDialog：基础对话框（标题/内容/底部按钮回调），注册到 Library.Dialogues
showDialog = function(id, opts)
	opts = type(opts) == "table" and opts or {}
	local gui = ensureFloatGui()
	local dialogue = { Id = id, _destroyed = false }
	function dialogue.Dismiss(self)
		if dialogue._destroyed then
			return dialogue
		end
		dialogue._destroyed = true
		if dialogue._overlay ~= nil then
			pcall(function()
				dialogue._overlay:Destroy()
			end)
			dialogue._overlay = nil
		end
		return dialogue
	end
	dialogue.Destroy = dialogue.Dismiss
	dialogue.Close = dialogue.Dismiss
	if gui == nil then
		byLogOnce("dialogGui", "对话框父级不可用，降级为通知")
		notifyRaw(toText(opts.Title, "提示"), toText(opts.Description or opts.Content, ""), 10)
		return dialogue
	end
	-- 同 id 对话框先关旧的
	if BY.dialogues ~= nil and id ~= nil and BY.dialogues[id] ~= nil then
		pcall(function()
			BY.dialogues[id]:Dismiss()
		end)
	end
	local title = toText(opts.Title, "提示")
	local description = toText(opts.Description or opts.Content or opts.Text, "")
	local buttons = {}
	if type(opts.FooterButtons) == "table" then
		for i = 1, #opts.FooterButtons do
			if type(opts.FooterButtons[i]) == "table" then
				buttons[#buttons + 1] = opts.FooterButtons[i]
			end
		end
	end
	if #buttons == 0 and type(opts.Buttons) == "table" then
		for i = 1, #opts.Buttons do
			if type(opts.Buttons[i]) == "table" then
				buttons[#buttons + 1] = opts.Buttons[i]
			end
		end
	end
	if #buttons == 0 then
		buttons[1] = { Id = "ok", Title = "确定", Variant = "Primary", Order = 1 }
	end
	table.sort(buttons, function(a, b)
		return (tonumber(a.Order) or 0) < (tonumber(b.Order) or 0)
	end)
	local lines = 1
	for _ in description:gmatch("\n") do
		lines = lines + 1
	end
	lines = lines + math.floor(#description / 60)
	local height = clampNumber(150 + lines * 18, 190, 420)
	local ok, overlay = pcall(function()
		local dim = Instance.new("TextButton")
		dim.Name = "BY_DialogOverlay"
		dim.Size = UDim2.new(1, 0, 1, 0)
		dim.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		dim.BackgroundTransparency = 0.45
		dim.BorderSizePixel = 0
		dim.Text = ""
		dim.AutoButtonColor = false
		dim.ZIndex = 50
		dim.Parent = gui
		local frame = Instance.new("Frame")
		frame.Name = "BY_Dialog"
		frame.Size = UDim2.fromOffset(340, height)
		frame.Position = UDim2.new(0.5, -170, 0.5, -height / 2)
		frame.BackgroundColor3 = Color3.fromRGB(28, 28, 38)
		frame.BackgroundTransparency = 0.05
		frame.BorderSizePixel = 0
		frame.ZIndex = 51
		frame.Parent = dim
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 12)
		corner.Parent = frame
		local titleLabel = Instance.new("TextLabel")
		titleLabel.Size = UDim2.new(1, -32, 0, 36)
		titleLabel.Position = UDim2.fromOffset(16, 10)
		titleLabel.BackgroundTransparency = 1
		titleLabel.Text = title
		titleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
		titleLabel.TextSize = 17
		titleLabel.Font = Enum.Font.GothamBold
		titleLabel.TextXAlignment = Enum.TextXAlignment.Left
		titleLabel.ZIndex = 52
		titleLabel.Parent = frame
		local descLabel = Instance.new("TextLabel")
		descLabel.Size = UDim2.new(1, -32, 0, height - 110)
		descLabel.Position = UDim2.fromOffset(16, 50)
		descLabel.BackgroundTransparency = 1
		descLabel.Text = description
		descLabel.TextColor3 = Color3.fromRGB(220, 220, 230)
		descLabel.TextSize = 14
		descLabel.Font = Enum.Font.Gotham
		descLabel.TextWrapped = true
		descLabel.TextXAlignment = Enum.TextXAlignment.Left
		descLabel.TextYAlignment = Enum.TextYAlignment.Top
		descLabel.ZIndex = 52
		descLabel.Parent = frame
		local count = #buttons
		for i = 1, count do
			local spec = buttons[i]
			local btn = Instance.new("TextButton")
			btn.Name = "BY_DialogButton_" .. tostring(spec.Id or i)
			btn.Size = UDim2.new(1 / count, -20, 0, 40)
			btn.Position = UDim2.new((i - 1) / count, 12, 1, -54)
			btn.Text = toText(spec.Title or spec.Text, "确定")
			btn.TextColor3 = Color3.fromRGB(255, 255, 255)
			btn.TextSize = 14
			btn.Font = Enum.Font.GothamBold
			btn.BorderSizePixel = 0
			btn.AutoButtonColor = true
			btn.ZIndex = 52
			if spec.Variant == "Destructive" then
				btn.BackgroundColor3 = Color3.fromRGB(170, 50, 50)
			elseif spec.Variant == "Primary" then
				btn.BackgroundColor3 = Color3.fromRGB(60, 110, 220)
			else
				btn.BackgroundColor3 = Color3.fromRGB(70, 70, 85)
			end
			btn.Parent = frame
			local btnCorner = Instance.new("UICorner")
			btnCorner.CornerRadius = UDim.new(0, 8)
			btnCorner.Parent = btn
			btn.MouseButton1Click:Connect(function()
				local callback = spec.Callback or spec.Func
				dialogue:Dismiss()
				if type(callback) == "function" then
					pcall(callback)
				end
			end)
		end
		if opts.OutsideClickDismiss ~= false then
			dim.MouseButton1Click:Connect(function()
				dialogue:Dismiss()
			end)
		end
		return dim
	end)
	if not ok or overlay == nil then
		byLogOnce("dialog", "对话框创建失败，降级为通知")
		notifyRaw(title, description, 10)
		return dialogue
	end
	dialogue._overlay = overlay
	if BY.dialogues == nil then
		BY.dialogues = {}
	end
	if id ~= nil then
		BY.dialogues[id] = dialogue
	end
	return dialogue
end

-- AddWatermark：左上角小字水印，函数文本每秒刷新
local function addWatermark(items)
	local gui = ensureFloatGui()
	local handle = { _destroyed = false }
	function handle.Destroy(self)
		if handle._destroyed then
			return handle
		end
		handle._destroyed = true
		if handle._label ~= nil then
			pcall(function()
				handle._label:Destroy()
			end)
			handle._label = nil
		end
		return handle
	end
	function handle.SetVisible(self, visible)
		if handle._label ~= nil then
			pcall(function()
				handle._label.Visible = visible ~= false
			end)
		end
		return handle
	end
	if gui == nil then
		return setmetatable(handle, { __index = function(t) return function() return t end end })
	end
	local function renderText()
		local parts = {}
		if type(items) == "table" then
			for i = 1, #items do
				local item = items[i]
				local text = nil
				if type(item) == "table" then
					text = item.Text
				elseif type(item) == "string" then
					text = item
				end
				if type(text) == "function" then
					local ok, value = pcall(text)
					text = ok and value or nil
				end
				if text ~= nil and tostring(text) ~= "" then
					parts[#parts + 1] = tostring(text)
				end
			end
		elseif items ~= nil then
			parts[1] = tostring(items)
		end
		return table.concat(parts, " | ")
	end
	local ok, label = pcall(function()
		local obj = Instance.new("TextLabel")
		obj.Name = "BY_Watermark"
		obj.Size = UDim2.fromOffset(420, 24)
		obj.Position = UDim2.fromOffset(10, 10)
		obj.BackgroundTransparency = 0.55
		obj.BackgroundColor3 = Color3.fromRGB(20, 20, 28)
		obj.BorderSizePixel = 0
		obj.Text = renderText()
		obj.TextColor3 = Color3.fromRGB(255, 255, 255)
		obj.TextSize = 12
		obj.Font = Enum.Font.Gotham
		obj.TextXAlignment = Enum.TextXAlignment.Left
		obj.ZIndex = 9
		obj.Parent = gui
		return obj
	end)
	if ok and label ~= nil then
		handle._label = label
		if type(task) == "table" and type(task.spawn) == "function" then
			task.spawn(function()
				while not handle._destroyed and not BY.unloaded do
					task.wait(1)
					if handle._label == nil then
						break
					end
					pcall(function()
						handle._label.Text = renderText()
					end)
				end
			end)
		end
	end
	return setmetatable(handle, {
		__index = function(t, k)
			if type(k) == "string" and k:sub(1, 1) == "_" then
				return nil
			end
			return function()
				return t
			end
		end,
	})
end

-- Unload 时销毁整个悬浮层（按钮/对话框/水印）
destroyFloatLayer = function()
	if BY.dialogues ~= nil then
		for _, dialogue in pairs(BY.dialogues) do
			pcall(function()
				dialogue:Dismiss()
			end)
		end
		for key in pairs(BY.dialogues) do
			BY.dialogues[key] = nil
		end
	end
	BY.floatButton = nil
	if BY.floatGui ~= nil then
		pcall(function()
			BY.floatGui:Destroy()
		end)
		BY.floatGui = nil
	end
end

createTab = function(title, isSettings)
	title = toText(title, "功能")
	local section = isSettings and BY.sectionSet or BY.sectionFunc
	local windTab = nil
	if section ~= nil then
		pcall(function()
			windTab = section:Tab({ Title = title })
		end)
	end
	BY.tabCount = BY.tabCount + 1
	local tab = makeTab(windTab, section, title, isSettings)
	if BY.windowWrapper ~= nil then
		BY.windowWrapper.Tabs[title] = tab
	end
	if isSettings and BY.settingsTab == nil then
		BY.settingsTab = tab
	end
	if not BY.firstTabSelected and BY.window ~= nil then
		BY.firstTabSelected = true
		pcall(function()
			BY.window:SelectTab(1)
		end)
	end
	if isSettings then
		injectHideKeybind(tab)
	end
	return tab
end

-- 没有设置类 Tab 时补建「窗口设置」（保证隐藏界面 Keybind 有处可改）
ensureSettingsTab = function()
	if BY.settingsTab ~= nil then
		return BY.settingsTab
	end
	if BY.windowWrapper == nil then
		return nil
	end
	return createTab("窗口设置", true)
end

-- Window 包装对象
local function makeWindowWrapper()
	local window = { Tabs = {} }
	return setmetatable(window, {
		__index = function(t, k)
			if type(k) == "string" and k:sub(1, 1) == "_" then
				return nil
			end
			local method = windowMethods[k]
			if method ~= nil then
				return method
			end
			if type(k) == "string" and k:sub(1, 3) == "Add" then
				return function(self, title)
					local name = parseTitleArg(title, "页面")
					return createTab(name, isSettingsTitle(name))
				end
			end
			return function()
				return t
			end
		end,
	})
end

function windowMethods.AddTab(window, title, icon)
	local name = parseTitleArg(title, "功能")
	return createTab(name, isSettingsTitle(name))
end
windowMethods.AddSubTab = windowMethods.AddTab
windowMethods.AddPage = windowMethods.AddTab

function windowMethods.SelectTab(window, index)
	if BY.window ~= nil then
		pcall(function()
			BY.window:SelectTab(tonumber(index) or 1)
		end)
	end
	return window
end

function windowMethods.SetToggleKey(window, key)
	setMenuKey(key)
	return window
end

function windowMethods.Toggle(window)
	toggleWindowVisibility()
	return window
end

-- AddDialog(id, {Title, Description, FooterButtons}) 基础对话框
function windowMethods.AddDialog(window, id, opts)
	if type(id) == "table" and opts == nil then
		opts = id
		id = nil
	end
	return showDialog(id, opts)
end

-- SetGlow：WindUI 无辉光接口时无害记录（纯视觉降级）
function windowMethods.SetGlow(window, enabled, opts)
	BY.glowEnabled = enabled == true
	BY.glowOptions = opts
	if not tryMethod(BY.window, { "SetGlow" }, enabled, opts) then
		byLogOnce("setGlow", "SetGlow 无对应 WindUI 接口，已忽略（纯视觉）")
	end
	return window
end

function windowMethods.SetDPIScale(window, scale)
	BY.dpiScale = tonumber(scale)
	if not tryMethod(BY.window, { "SetDPIScale" }, scale) then
		byLogOnce("setDPI", "SetDPIScale 无对应 WindUI 接口，已忽略（纯视觉）")
	end
	return window
end

function windowMethods.AddWatermark(window, items)
	return addWatermark(items)
end

function windowMethods.AddDraggableLabel(window, text, icon)
	return addDraggableLabel(text, icon)
end

function windowMethods.AddDraggableButton(window, arg1, arg2)
	return addDraggableButton(arg1, arg2)
end

function windowMethods.AddDraggableImageButton(window, opts)
	return addDraggableImageButton(opts)
end

function windowMethods.Destroy(window)
	if BY.library ~= nil then
		BY.library:Unload()
	end
	return window
end

-- 7. CreateWindow：按用户模板建 WindUI 窗口 +「功能」「设置」两大分区
local function createWindow(opts)
	if BY.windowWrapper ~= nil then
		return BY.windowWrapper
	end
	opts = type(opts) == "table" and opts or {}
	ensureWind()
	-- Fluent 包装层传入的 MinimizeKey 作为初始隐藏键（Obsidian 路径不传，行为不变）
	if opts._byMinimizeKey ~= nil then
		local keyName = normalizeKeyName(opts._byMinimizeKey)
		if keyName ~= nil and keyName ~= "None" then
			BY.hideKey = keyName
		end
	end
	local title = toText(opts.Title or opts.Name, "白羽脚本")
	BY.windowTitle = title
	if BY.windUI ~= nil then
		local tb = BY.themeInfo
		local themeName = nil
		local backgroundUrl = "rbxassetid://117645117800059"
		if type(tb) == "table" then
			if type(tb.theme) == "table" then
				themeName = tb.theme.Name
			end
			if type(tb.url) == "string" and tb.url ~= "" then
				backgroundUrl = tb.url
			end
		end
		local ok, win = pcall(function()
			return BY.windUI:CreateWindow({
				Title = title,
				Folder = toText(opts.Folder, "SG"),
				Size = UDim2.fromOffset(550, 420),
				Theme = themeName,
				Background = backgroundUrl,
				SideBarWidth = 150,
				HideSearchBar = true,
				ScrollBarEnabled = false,
			})
		end)
		if ok then
			BY.window = win
		end
		if BY.window ~= nil then
			if themeName ~= nil then
				pcall(function()
					BY.windUI:SetTheme(themeName)
				end)
			end
			pcall(function()
				BY.sectionFunc = BY.window:Section({ Title = "功能", Opened = true })
			end)
			pcall(function()
				BY.sectionSet = BY.window:Section({ Title = "设置", Opened = true })
			end)
			-- 初始隐藏键 L（原脚本 MenuKeybind 创建后会覆盖）
			setMenuKey(BY.hideKey)
			-- 手机悬浮按钮：无键盘时点按呼出/收起窗口
			createFloatButton()
		end
	end
	BY.windowWrapper = makeWindowWrapper()
	return BY.windowWrapper
end

-- 8. Library 本体
local libraryMethods = {}

-- ScreenGui 占位：真实但禁用的 ScreenGui，可安全设置 Parent / Destroy，
-- 不承载真实 UI（WindUI 窗口由库自身管理）
local function makeScreenGuiPlaceholder()
	local ok, gui = pcall(function()
		return Instance.new("ScreenGui")
	end)
	if ok and gui ~= nil then
		pcall(function()
			gui.Name = "BY_WindUI_Adapter"
			gui.Enabled = false
			gui.ResetOnSpawn = false
		end)
		return gui
	end
	return dummy
end

local Library = {
	Toggles = Toggles,
	Options = Options,
	Dialogues = BY.dialogues,
	NotifySide = "Right",
	ShowCustomCursor = false,
	ScreenGui = makeScreenGuiPlaceholder(),
}
BY.library = Library

-- Unloaded / ToggleKeybind 不存原始表，统一走 BY 状态，
-- 保证每次赋值都能被拦截（原脚本常先赋 nil 再创建 MenuKeybind）
setmetatable(Library, {
	__index = function(t, k)
		if k == "Unloaded" then
			return BY.unloaded
		end
		if k == "ToggleKeybind" then
			return BY.toggleKeybind
		end
		local method = libraryMethods[k]
		if method ~= nil then
			return method
		end
		-- 未知字段 / 方法兜底：可索引可调用的占位对象，不报错
		return dummy
	end,
	__newindex = function(t, k, v)
		if k == "Unloaded" then
			BY.unloaded = v == true
			return
		end
		if k == "ToggleKeybind" then
			BY.toggleKeybind = v
			if type(v) == "table" and type(v.Value) == "string" then
				BY.menuKeybindCreated = true
				setMenuKey(v.Value)
			end
			return
		end
		rawset(t, k, v)
	end,
	-- 兼容 loadstring(...) 未立即调用、之后 Library() 的形态
	__call = function(t)
		return t
	end,
})

-- 兼容 Library:Method(...) 与 Library.Method(...) 两种调用
local function shiftSelf(self, arg1, arg2, arg3)
	if self == Library then
		return arg1, arg2, arg3
	end
	return self, arg1, arg2
end

function libraryMethods.CreateWindow(self, opts)
	local realOpts = shiftSelf(self, opts)
	return createWindow(realOpts)
end

-- Notify 三种写法：("文本", 时长) / ({Title,Description,Time}) / ("标题","内容",时长)
function libraryMethods.Notify(self, arg1, arg2, arg3)
	local a, b, c = shiftSelf(self, arg1, arg2, arg3)
	ensureWind()
	if type(a) == "table" then
		local title = toText(a.Title, "提示")
		local content = a.Description or a.Content or a.Text or ""
		local duration = a.Time or a.Duration or 5
		notifyRaw(title, content, duration)
	elseif type(b) == "string" then
		notifyRaw(toText(a, "提示"), b, c)
	else
		notifyRaw("提示", toText(a, ""), b)
	end
end

function libraryMethods.OnUnload(self, fn)
	local realFn = shiftSelf(self, fn)
	if type(realFn) == "function" then
		if BY.unloaded then
			pcall(realFn)
		else
			BY.unloadCallbacks[#BY.unloadCallbacks + 1] = realFn
		end
	end
	return Library
end

-- Unload：置 Unloaded、跑 OnUnload 回调、断按键监听、销毁窗口；重复调用安全
function libraryMethods.Unload(self)
	if BY.unloaded then
		return Library
	end
	BY.unloaded = true
	local callbacks = BY.unloadCallbacks
	BY.unloadCallbacks = {}
	for i = 1, #callbacks do
		pcall(callbacks[i])
	end
	for i = 1, #BY.connections do
		pcall(function()
			BY.connections[i]:Disconnect()
		end)
	end
	BY.connections = {}
	destroyFloatLayer()
	if BY.window ~= nil then
		if not tryMethod(BY.window, { "Destroy" }) then
			tryMethod(BY.window, { "Close" })
		end
		BY.window = nil
	end
	pcall(function()
		Library.ScreenGui:Destroy()
	end)
	return Library
end

function libraryMethods.SetNotifySide(self, side)
	local realSide = shiftSelf(self, side)
	if type(realSide) == "string" then
		Library.NotifySide = realSide
	end
	return Library
end

function libraryMethods.Toggle(self)
	toggleWindowVisibility()
	return Library
end

function libraryMethods.SetWatermarkVisibility(self, visible)
	return Library
end

function libraryMethods.AddDialog(self, id, opts)
	local realId, realOpts = shiftSelf(self, id, opts)
	if type(realId) == "table" and realOpts == nil then
		realOpts = realId
		realId = nil
	end
	return showDialog(realId, realOpts)
end

function libraryMethods.AddDraggableLabel(self, text, icon)
	local realText, realIcon = shiftSelf(self, text, icon)
	return addDraggableLabel(realText, realIcon)
end

function libraryMethods.AddDraggableButton(self, arg1, arg2)
	local realArg1, realArg2 = shiftSelf(self, arg1, arg2)
	return addDraggableButton(realArg1, realArg2)
end

function libraryMethods.AddDraggableImageButton(self, opts)
	return addDraggableImageButton(shiftSelf(self, opts))
end

function libraryMethods.AddWatermark(self, items)
	return addWatermark(shiftSelf(self, items))
end

function libraryMethods.SetGlow(self, enabled, opts)
	local realEnabled, realOpts = shiftSelf(self, enabled, opts)
	BY.glowEnabled = realEnabled == true
	BY.glowOptions = realOpts
	if not tryMethod(BY.window, { "SetGlow" }, realEnabled, realOpts) then
		byLogOnce("setGlow", "SetGlow 无对应 WindUI 接口，已忽略（纯视觉）")
	end
	return Library
end

function libraryMethods.SetDPIScale(self, scale)
	local realScale = shiftSelf(self, scale)
	BY.dpiScale = tonumber(realScale)
	if not tryMethod(BY.window, { "SetDPIScale" }, realScale) then
		byLogOnce("setDPI", "SetDPIScale 无对应 WindUI 接口，已忽略（纯视觉）")
	end
	return Library
end

function libraryMethods.ApplyTheme(self, name)
	local realName = shiftSelf(self, name)
	BY.appliedTheme = realName
	byLogOnce("applyTheme", "ApplyTheme 由随机品质背景接管，已忽略主题名：" .. toText(realName, ""))
	return Library
end

-- 9. SaveManager：本地 JSON 配置（writefile 等不存在时降级提示）
local saveMethods = {}

local SaveManager = {
	-- 默认按游戏命名空间隔离；原脚本 SetFolder 设子文件夹时以原为准
	Folder = "BYConfig/" .. BY.namespace,
	SubFolder = nil,
	Ignore = {},
	Library = nil,
}
BY.saveManager = SaveManager
setmetatable(SaveManager, {
	__index = function(t, k)
		if k == "SubFolder" or k == "Library" then
			return nil
		end
		local method = saveMethods[k]
		if method ~= nil then
			return method
		end
		return dummy
	end,
	__call = function(t)
		return t
	end,
})

local function saveShift(self, arg1, arg2)
	if self == SaveManager then
		return arg1, arg2
	end
	return self, arg1
end

function saveMethods.SetLibrary(self, lib)
	SaveManager.Library = saveShift(self, lib) or Library
	return SaveManager
end

function saveMethods.SetFolder(self, folder)
	local name = saveShift(self, folder)
	if type(name) == "string" and name ~= "" then
		-- 只设共用根目录（如 OuroborosHub）时补游戏命名空间，避免串配置；
		-- 已带子文件夹的隔离路径原样保留
		if name:find("/", 1, true) == nil then
			name = name .. "/" .. BY.namespace
		end
		SaveManager.Folder = name
	end
	return SaveManager
end

function saveMethods.SetSubFolder(self, folder)
	local name = saveShift(self, folder)
	if type(name) == "string" and name ~= "" then
		SaveManager.SubFolder = name
	end
	return SaveManager
end

function saveMethods.SetIgnoreIndexes(self, indexes)
	local list = saveShift(self, indexes)
	if type(list) == "table" then
		for k, v in pairs(list) do
			if type(k) == "number" and type(v) == "string" then
				SaveManager.Ignore[v] = true
			elseif type(k) == "string" and v then
				SaveManager.Ignore[k] = true
			end
		end
	end
	return SaveManager
end

-- 主题相关索引（IgnoreThemeSettings 时排除；模板自带主题）
local themeIndexKeys = {
	"BackgroundColor", "MainColor", "AccentColor", "OutlineColor",
	"FontColor", "FontFace", "Theme", "CurrentTheme",
}

function saveMethods.IgnoreThemeSettings(self)
	for i = 1, #themeIndexKeys do
		SaveManager.Ignore[themeIndexKeys[i]] = true
	end
	return SaveManager
end

-- JSON 编解码：优先 HttpService，编码另有手工兜底
local function jsonEncodeFallback(value)
	local kind = type(value)
	if kind == "nil" then
		return "null"
	elseif kind == "boolean" then
		return tostring(value)
	elseif kind == "number" then
		return tostring(value)
	elseif kind == "string" then
		local escaped = value:gsub("\\", "\\\\"):gsub('"', '\\"')
			:gsub("\n", "\\n"):gsub("\r", "\\r"):gsub("\t", "\\t")
		return '"' .. escaped .. '"'
	elseif kind == "table" then
		local isArray = true
		local count = 0
		for k in pairs(value) do
			count = count + 1
			if type(k) ~= "number" then
				isArray = false
			end
		end
		local parts = {}
		if isArray then
			for i = 1, #value do
				parts[#parts + 1] = jsonEncodeFallback(value[i])
			end
			return "[" .. table.concat(parts, ",") .. "]"
		else
			for k, v in pairs(value) do
				parts[#parts + 1] = jsonEncodeFallback(tostring(k)) .. ":" .. jsonEncodeFallback(v)
			end
			return "{" .. table.concat(parts, ",") .. "}"
		end
	end
	return "null"
end

local function getHttpService()
	local ok, service = pcall(function()
		return game:GetService("HttpService")
	end)
	if ok then
		return service
	end
	return nil
end

local function jsonEncode(data)
	local service = getHttpService()
	if service ~= nil then
		local ok, text = pcall(function()
			return service:JSONEncode(data)
		end)
		if ok and type(text) == "string" then
			return text
		end
	end
	return jsonEncodeFallback(data)
end

local function jsonDecode(text)
	if type(text) ~= "string" or text == "" then
		return nil
	end
	local service = getHttpService()
	if service ~= nil then
		local ok, data = pcall(function()
			return service:JSONDecode(text)
		end)
		if ok then
			return data
		end
	end
	return nil
end

-- 配置文件路径与目录
local function sanitizeConfigName(name)
	name = toText(name, BY.configName or "default")
	name = name:gsub("[\\/:*?\"<>|]", "_")
	if name == "" then
		name = "default"
	end
	return name
end

local function configFolderPath()
	local path = toText(SaveManager.Folder, "BYConfig/" .. BY.namespace)
	if type(SaveManager.SubFolder) == "string" and SaveManager.SubFolder ~= "" then
		path = path .. "/" .. SaveManager.SubFolder
	end
	return path
end

local function configFilePath(name)
	return configFolderPath() .. "/" .. sanitizeConfigName(name) .. ".json"
end

local function autoloadFilePath()
	return configFolderPath() .. "/autoload.txt"
end

local function hasFileApi()
	return type(writefile) == "function" and type(readfile) == "function"
		and type(isfile) == "function"
end

local function ensureFolder(path)
	if type(makefolder) ~= "function" then
		return
	end
	local current = ""
	for part in path:gmatch("[^/]+") do
		if current == "" then
			current = part
		else
			current = current .. "/" .. part
		end
		local exists = false
		if type(isfolder) == "function" then
			local ok, result = pcall(isfolder, current)
			exists = ok and result == true
		end
		if not exists then
			pcall(makefolder, current)
		end
	end
end

-- 序列化：跳过 Ignore 索引与不可保存类型，输出 Linoria 兼容的数组格式
local savableTypes = {
	Toggle = true, Slider = true, Dropdown = true,
	Input = true, ColorPicker = true, KeyPicker = true,
}

local function encodeElementValue(el)
	local kind = el.Type
	if kind == "Dropdown" and el.Multi then
		local arr = {}
		for k in pairs(el.Value or {}) do
			arr[#arr + 1] = tostring(k)
		end
		table.sort(arr)
		return arr
	elseif kind == "ColorPicker" then
		return { hex = colorToHex(el.Value), transparency = el.Transparency or 0 }
	elseif kind == "KeyPicker" then
		return { key = el.Value, mode = el.Mode or "Toggle" }
	end
	return el.Value
end

local function serializeConfig()
	local seen = {}
	local keys = {}
	local function collect(registry)
		for key, el in pairs(registry) do
			if not seen[key] and type(el) == "table" and savableTypes[el.Type]
				and not SaveManager.Ignore[key] then
				seen[key] = true
				keys[#keys + 1] = key
			end
		end
	end
	collect(Toggles)
	collect(Options)
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	local entries = {}
	for i = 1, #keys do
		local key = keys[i]
		local el = Options[key] or Toggles[key]
		entries[#entries + 1] = {
			idx = key,
			type = el.Type,
			value = encodeElementValue(el),
		}
	end
	return entries
end

-- 应用配置数据：兼容数组格式 [{idx,type,value}] 与映射格式 {键={type,value}}
local function applyConfigData(data)
	if type(data) ~= "table" then
		return 0
	end
	local entries = {}
	if #data > 0 or data[1] ~= nil then
		for i = 1, #data do
			if type(data[i]) == "table" and data[i].idx ~= nil then
				entries[#entries + 1] = data[i]
			end
		end
	else
		for key, item in pairs(data) do
			if type(item) == "table" and (item.type ~= nil or item.Type ~= nil) then
				entries[#entries + 1] = { idx = key, type = item.type or item.Type, value = item.value }
			else
				entries[#entries + 1] = { idx = key, value = item }
			end
		end
	end
	local applied = 0
	for i = 1, #entries do
		local entry = entries[i]
		local el = Options[entry.idx] or Toggles[entry.idx]
		if el ~= nil and not SaveManager.Ignore[entry.idx] then
			if el.Type == "ColorPicker" and type(entry.value) == "table" then
				local transparency = entry.value.transparency
				if transparency == nil then
					transparency = entry.value.Transparency
				end
				if transparency == nil and type(entry.value[2]) == "number" then
					transparency = entry.value[2]
				end
				elementMethods.SetValueRGB(el, entry.value, transparency)
			else
				applyValue(el, entry.value, "SetValue")
			end
			applied = applied + 1
		end
	end
	return applied
end

local function listConfigNames()
	local names = {}
	if type(listfiles) ~= "function" then
		return names
	end
	ensureFolder(configFolderPath())
	local ok, files = pcall(listfiles, configFolderPath())
	if not ok or type(files) ~= "table" then
		return names
	end
	for i = 1, #files do
		local fileName = tostring(files[i]):match("([^/\\]+)%.json$")
		if fileName ~= nil and fileName ~= "" then
			names[#names + 1] = fileName
		end
	end
	table.sort(names)
	return names
end

local function refreshConfigDropdown()
	if BY.configDropdown ~= nil then
		elementMethods.SetValues(BY.configDropdown, listConfigNames())
	end
end

function saveMethods.Save(self, name)
	local realName = sanitizeConfigName(saveShift(self, name))
	BY.configName = realName
	if not hasFileApi() then
		notifyRaw("配置保存失败", "当前注入器不支持文件读写", 5)
		return false
	end
	ensureFolder(configFolderPath())
	local ok = pcall(writefile, configFilePath(realName), jsonEncode(serializeConfig()))
	if ok then
		notifyRaw("配置已保存", realName, 5)
		refreshConfigDropdown()
		return true
	end
	notifyRaw("配置保存失败", realName, 5)
	return false
end

function saveMethods.Load(self, name)
	local realName = sanitizeConfigName(saveShift(self, name))
	BY.configName = realName
	if not hasFileApi() then
		notifyRaw("配置加载失败", "当前注入器不支持文件读写", 5)
		return false
	end
	local path = configFilePath(realName)
	local exists = false
	local okExists, result = pcall(isfile, path)
	exists = okExists and result == true
	if not exists then
		notifyRaw("配置不存在", realName, 5)
		return false
	end
	local ok, text = pcall(readfile, path)
	if not ok then
		notifyRaw("配置读取失败", realName, 5)
		return false
	end
	local applied = applyConfigData(jsonDecode(text))
	notifyRaw("配置已加载", realName .. "（" .. applied .. " 项）", 5)
	return true
end

function saveMethods.Delete(self, name)
	local realName = sanitizeConfigName(saveShift(self, name))
	if type(delfile) ~= "function" then
		notifyRaw("配置删除失败", "当前注入器不支持删除文件", 5)
		return false
	end
	local ok = pcall(delfile, configFilePath(realName))
	if ok then
		notifyRaw("配置已删除", realName, 5)
		refreshConfigDropdown()
		return true
	end
	notifyRaw("配置删除失败", realName, 5)
	return false
end

function saveMethods.ExportConfig(self)
	return jsonEncode(serializeConfig())
end

function saveMethods.ImportConfig(self, json)
	local data = saveShift(self, json)
	if type(data) == "string" then
		data = jsonDecode(data)
	end
	local applied = applyConfigData(data)
	if applied > 0 then
		notifyRaw("配置已导入", applied .. " 项", 5)
		return true
	end
	notifyRaw("配置导入失败", "内容无法解析或无匹配项", 5)
	return false
end
saveMethods.LoadConfigFromJSON = saveMethods.ImportConfig

function saveMethods.SetAutoload(self, name)
	local realName = sanitizeConfigName(saveShift(self, name))
	if not hasFileApi() then
		notifyRaw("自动加载设置失败", "当前注入器不支持文件读写", 5)
		return false
	end
	ensureFolder(configFolderPath())
	local ok = pcall(writefile, autoloadFilePath(), realName)
	if ok then
		notifyRaw("已设为自动加载", realName, 5)
		return true
	end
	return false
end

local function readAutoloadName()
	if not hasFileApi() then
		return nil
	end
	local okExists, exists = pcall(isfile, autoloadFilePath())
	if not okExists or exists ~= true then
		return nil
	end
	local ok, text = pcall(readfile, autoloadFilePath())
	if not ok or type(text) ~= "string" then
		return nil
	end
	text = text:gsub("^%s+", ""):gsub("%s+$", "")
	if text == "" then
		return nil
	end
	return text
end

function saveMethods.LoadAutoloadConfig(self)
	-- 顺带补建设置区，保证「隐藏界面」Keybind 可见可改
	ensureSettingsTab()
	local name = readAutoloadName()
	if name == nil then
		return false
	end
	return saveMethods.Load(SaveManager, name)
end

-- 配置区 UI：配置名输入 / 已有配置下拉 / 保存加载删除 / 自动加载开关
function saveMethods.BuildConfigSection(self, tab)
	local realTab = saveShift(self, tab)
	local group = nil
	if type(realTab) == "table" and type(realTab.AddLeftGroupbox) == "function" then
		local ok, result = pcall(function()
			return realTab:AddLeftGroupbox("配置")
		end)
		if ok then
			group = result
		end
	end
	if group == nil then
		local settingsTab = ensureSettingsTab()
		if settingsTab ~= nil then
			group = tabMethods.AddLeftGroupbox(settingsTab, "配置")
		else
			group = makeGroup(nil, nil, "配置")
		end
	end
	local nameInput = groupMethods.AddInput(group, "BY_ConfigName", {
		Text = "配置名称",
		Default = BY.configName,
		Placeholder = "输入配置名",
		Callback = function(value)
			if value ~= nil and value ~= "" then
				BY.configName = value
			end
		end,
	})
	SaveManager.Ignore["BY_ConfigName"] = true
	if type(listfiles) == "function" then
		BY.configDropdown = groupMethods.AddDropdown(group, "BY_ConfigList", {
			Text = "已有配置",
			Values = listConfigNames(),
			AllowNull = true,
			Callback = function(value)
				if value ~= nil and value ~= "" then
					BY.configName = tostring(value)
					applyValue(nameInput, BY.configName, "SetValue")
				end
			end,
		})
		SaveManager.Ignore["BY_ConfigList"] = true
	end
	groupMethods.AddButton(group, {
		Text = "保存配置",
		Func = function()
			saveMethods.Save(SaveManager, BY.configName)
		end,
	})
	groupMethods.AddButton(group, {
		Text = "加载配置",
		Func = function()
			saveMethods.Load(SaveManager, BY.configName)
		end,
	})
	groupMethods.AddButton(group, {
		Text = "删除配置",
		DoubleClick = true,
		Func = function()
			saveMethods.Delete(SaveManager, BY.configName)
		end,
	})
	local autoloadName = readAutoloadName()
	local autoloadToggle = groupMethods.AddToggle(group, "BY_AutoloadToggle", {
		Text = "自动加载此配置",
		Default = autoloadName ~= nil,
		Tooltip = autoloadName ~= nil and ("当前自动加载：" .. autoloadName) or "下次启动自动加载当前配置名",
		Callback = function(value)
			if value then
				saveMethods.SetAutoload(SaveManager, BY.configName)
			else
				if type(delfile) == "function" then
					pcall(delfile, autoloadFilePath())
				elseif hasFileApi() then
					pcall(writefile, autoloadFilePath(), "")
				end
				notifyRaw("已取消自动加载", "", 5)
			end
		end,
	})
	SaveManager.Ignore["BY_AutoloadToggle"] = true
	return group
end

-- 10. ThemeManager：模板自带随机品质背景，基本空操作
local themeMethods = {}

local ThemeManager = {
	Folder = "BYConfig",
	SubFolder = nil,
	Library = nil,
	DefaultTheme = nil,
}
BY.themeManager = ThemeManager
setmetatable(ThemeManager, {
	__index = function(t, k)
		if k == "SubFolder" or k == "Library" or k == "DefaultTheme" then
			return nil
		end
		local method = themeMethods[k]
		if method ~= nil then
			return method
		end
		return dummy
	end,
	__call = function(t)
		return t
	end,
})

local function themeShift(self, arg1, arg2)
	if self == ThemeManager then
		return arg1, arg2
	end
	return self, arg1
end

function themeMethods.SetLibrary(self, lib)
	ThemeManager.Library = themeShift(self, lib) or Library
	return ThemeManager
end

function themeMethods.SetFolder(self, folder)
	local name = themeShift(self, folder)
	if type(name) == "string" and name ~= "" then
		ThemeManager.Folder = name
	end
	return ThemeManager
end

function themeMethods.SetSubFolder(self, folder)
	local name = themeShift(self, folder)
	if type(name) == "string" and name ~= "" then
		ThemeManager.SubFolder = name
	end
	return ThemeManager
end

function themeMethods.SetIgnoreIndexes(self, indexes)
	return SaveManager:SetIgnoreIndexes(themeShift(self, indexes))
end

function themeMethods.IgnoreThemeSettings(self)
	return SaveManager:IgnoreThemeSettings()
end

-- ApplyToTab：加说明段落 + 重新随机背景按钮（窗口背景图不随之更换，
-- WindUI 无公开换图接口，主题配色会更新）
function themeMethods.ApplyToTab(self, tab)
	local realTab = themeShift(self, tab)
	local group = nil
	if type(realTab) == "table" and type(realTab.AddLeftGroupbox) == "function" then
		local ok, result = pcall(function()
			return realTab:AddLeftGroupbox("主题")
		end)
		if ok then
			group = result
		end
	end
	if group == nil then
		local settingsTab = ensureSettingsTab()
		if settingsTab ~= nil then
			group = tabMethods.AddLeftGroupbox(settingsTab, "主题")
		else
			group = makeGroup(nil, nil, "主题")
		end
	end
	local rarity = "未知"
	if type(BY.themeInfo) == "table" then
		rarity = toText(BY.themeInfo.rarity, "未知")
	end
	groupMethods.AddLabel(group, "随机品质背景", {
		Desc = "当前品质：" .. rarity .. "；每次启动随机抽取",
	})
	groupMethods.AddButton(group, {
		Text = "重新随机背景",
		Tooltip = "更新主题配色，窗口背景图下次启动生效",
		Func = function()
			ensureWind()
			if applyRandomBackground(true) then
				notifyRaw("主题已更新", "背景图下次启动生效", 5)
			else
				notifyRaw("重新随机失败", "背景模块不可用", 5)
			end
		end,
	})
	return group
end
themeMethods.AddThemeOptions = themeMethods.ApplyToTab

-- 默认主题存取：空操作返回 true（随机背景接管，无需持久化）
function themeMethods.SaveDefault(self, name)
	ThemeManager.DefaultTheme = themeShift(self, name)
	return true
end

function themeMethods.LoadDefault(self)
	return true
end

function themeMethods.SetDefaultTheme(self, name)
	ThemeManager.DefaultTheme = themeShift(self, name)
	return true
end
themeMethods.SetStartupTheme = themeMethods.SetDefaultTheme
themeMethods.LoadAutoload = themeMethods.LoadDefault

-- ApplyTheme：随机品质背景接管，无害记录
function themeMethods.ApplyTheme(self, name)
	local realName = themeShift(self, name)
	ThemeManager.DefaultTheme = realName
	BY.appliedTheme = realName
	byLogOnce("applyTheme", "ApplyTheme 由随机品质背景接管，已忽略主题名：" .. toText(realName, ""))
	return ThemeManager
end

-- 11. Fluent 兼容层（Fluent / Fluent-Renewed API）
-- 实际 API 面（13 个原文件盘点）：CreateWindow({Title,SubTitle,TabWidth,
-- Size,Resize,MinSize,Acrylic,Theme,Image,MinimizeKey})、Window:AddTab/
-- CreateTab/Tab({Title,Icon})、Tab:AddToggle/CreateToggle(id,{Title,
-- Description,Default,Callback})、AddSlider/CreateSlider(id,{Title,Default,
-- Min,Max,Rounding,Callback})、AddDropdown/CreateDropdown(id,{Title,Values,
-- Multi,Default,Callback})、AddButton/CreateButton({Title,Description,
-- Callback})、AddParagraph(id,{Title,Content})、AddInput(id,{Title,Default,
-- Placeholder,Numeric,Finished,Callback})、Notify({Title,Content,
-- SubContent,Duration})、Options[id].Value / :OnChanged / :SetValue /
-- :SetValues、Window:SelectTab/Minimize、Fluent.Destroy/Unload、Version。
-- AddColorpicker/AddKeybind 原文件未出现，按 Fluent 官方形态一并支持。
-- 全部复用上面的窗口/Tab/控件创建与 Toggles/Options 注册表；参数归一化
-- 只做字段改名（Description->Tooltip 等），状态与回调语义与 Obsidian 一致。

local function compatGroupOf(self)
	if self._group ~= nil then
		return self._group
	end
	return tabDefaultGroup(self._tab)
end

local function fluentNormalize(kind, opts)
	opts = type(opts) == "table" and opts or {}
	local o = {
		Text = opts.Title or opts.Text or opts.Name,
		Tooltip = opts.Description or opts.Tooltip,
		Default = opts.Default,
		Callback = opts.Callback,
		Disabled = opts.Disabled,
	}
	if kind == "Slider" then
		o.Min = opts.Min
		o.Max = opts.Max
		o.Rounding = opts.Rounding
	elseif kind == "Dropdown" then
		o.Values = opts.Values or opts.Options
		o.Multi = opts.Multi
		o.AllowNull = opts.AllowNull
		-- Fluent 单选 Default 可能是 Values 的数字下标
		if type(o.Default) == "number" and type(o.Values) == "table"
			and type(o.Values[o.Default]) == "string" then
			o.Default = o.Values[o.Default]
		end
	elseif kind == "Input" then
		o.Placeholder = opts.Placeholder
		o.Numeric = opts.Numeric
		o.Finished = opts.Finished
	elseif kind == "ColorPicker" then
		o.Transparency = opts.Transparency
	elseif kind == "KeyPicker" then
		o.Mode = opts.Mode
	end
	return o
end

-- Fluent 控件创建：id + opts（Button/Paragraph 也兼容只传 opts 表）
local function fluentControl(self, kind, id, opts)
	local group = compatGroupOf(self)
	if type(id) == "table" and opts == nil then
		opts = id
		id = nil
	end
	opts = type(opts) == "table" and opts or {}
	local ok, el = pcall(function()
		if kind == "Toggle" then
			return createToggle(group, id, fluentNormalize(kind, opts))
		elseif kind == "Slider" then
			return createSlider(group, id, fluentNormalize(kind, opts))
		elseif kind == "Dropdown" then
			return createDropdown(group, id, fluentNormalize(kind, opts))
		elseif kind == "Input" then
			return createInput(group, id, fluentNormalize(kind, opts))
		elseif kind == "ColorPicker" then
			return createColorPicker(group, id, fluentNormalize(kind, opts), nil)
		elseif kind == "KeyPicker" then
			return createKeyPicker(group, id, fluentNormalize(kind, opts), nil)
		elseif kind == "Button" then
			local o = fluentNormalize(kind, opts)
			return createButton(group, id, {
				Text = o.Text, Tooltip = o.Tooltip,
				Func = o.Callback, Disabled = o.Disabled,
			})
		elseif kind == "Paragraph" or kind == "Label" then
			local title = opts.Title or opts.Text or opts.Name
			if title == nil and type(id) == "string" then
				title = id
			end
			return createLabel(group, id, toText(title, "说明"), {
				Desc = toText(opts.Content or opts.Description or opts.Desc, ""),
			})
		end
		return nil
	end)
	if ok and el ~= nil then
		return el
	end
	-- 降级：返回纯状态元素，保证 Options[id] / OnChanged 不报错
	local fallback = makeElement(id, kind == "Paragraph" and "Label" or kind, opts, group)
	fallback.Value = opts.Default
	fallback.value = fallback.Value
	fallback.CurrentValue = fallback.Value
	return fallback
end

local fluentTabMethods = {}
local fluentControlKinds = {
	AddToggle = "Toggle", CreateToggle = "Toggle",
	AddSlider = "Slider", CreateSlider = "Slider",
	AddDropdown = "Dropdown", CreateDropdown = "Dropdown",
	AddInput = "Input", CreateInput = "Input",
	AddButton = "Button", CreateButton = "Button",
	AddParagraph = "Paragraph", CreateParagraph = "Paragraph",
	AddLabel = "Label", CreateLabel = "Label",
	AddColorpicker = "ColorPicker", AddColorPicker = "ColorPicker",
	CreateColorpicker = "ColorPicker", CreateColorPicker = "ColorPicker",
	AddKeybind = "KeyPicker", AddKeyBind = "KeyPicker",
	CreateKeybind = "KeyPicker", CreateKeyBind = "KeyPicker",
}
for methodName, kind in pairs(fluentControlKinds) do
	local capturedKind = kind
	fluentTabMethods[methodName] = function(self, id, opts)
		return fluentControl(self, capturedKind, id, opts)
	end
end

local makeFluentTab, makeFluentSection

makeFluentSection = function(group, title)
	local section = { _group = group, _title = title }
	return setmetatable(section, {
		__index = function(t, k)
			if type(k) == "string" and k:sub(1, 1) == "_" then
				return nil
			end
			local method = fluentTabMethods[k]
			if method ~= nil then
				return method
			end
			return function()
				return t
			end
		end,
	})
end

function fluentTabMethods.AddSection(self, arg)
	local title = parseTitleArg(arg, "分组")
	if self._tab ~= nil then
		return makeFluentSection(tabMethods.AddLeftGroupbox(self._tab, title), title)
	end
	return makeFluentSection(self._group, title)
end
fluentTabMethods.CreateSection = fluentTabMethods.AddSection

function fluentTabMethods.AddDivider(self)
	local group = compatGroupOf(self)
	return groupMethods.AddDivider(group)
end
fluentTabMethods.CreateDivider = fluentTabMethods.AddDivider

-- 供 SaveManager:BuildConfigSection / InterfaceManager 复用 Obsidian 分组
function fluentTabMethods.AddLeftGroupbox(self, title)
	if self._tab ~= nil then
		return tabMethods.AddLeftGroupbox(self._tab, parseTitleArg(title, "分组"))
	end
	return self._group
end
fluentTabMethods.AddRightGroupbox = fluentTabMethods.AddLeftGroupbox
fluentTabMethods.AddGroupbox = fluentTabMethods.AddLeftGroupbox

function fluentTabMethods.Select(self)
	if self._tab ~= nil then
		tabMethods.Select(self._tab)
	end
	return self
end

makeFluentTab = function(internalTab, title)
	local tab = { _tab = internalTab, _title = title }
	return setmetatable(tab, {
		__index = function(t, k)
			if type(k) == "string" and k:sub(1, 1) == "_" then
				return nil
			end
			local method = fluentTabMethods[k]
			if method ~= nil then
				return method
			end
			if type(k) == "string" and (k:sub(1, 3) == "Add" or k:sub(1, 6) == "Create") then
				-- 未知 Add*/Create*：降级为说明段落元素，不中断脚本
				return function(self, id, opts)
					return fluentControl(t, "Paragraph", id, opts)
				end
			end
			return function()
				return t
			end
		end,
	})
end

local fluentWindowMethods = {}

local function fluentAddTab(self, arg)
	local title = parseTitleArg(arg, "功能")
	local internalTab = createTab(title, isSettingsTitle(title))
	return makeFluentTab(internalTab, title)
end
fluentWindowMethods.AddTab = fluentAddTab
fluentWindowMethods.CreateTab = fluentAddTab
fluentWindowMethods.Tab = fluentAddTab

function fluentWindowMethods.SelectTab(self, index)
	if BY.window ~= nil then
		pcall(function()
			BY.window:SelectTab(tonumber(index) or 1)
		end)
	end
	return self
end

function fluentWindowMethods.Minimize(self)
	tryMethod(BY.window, { "Toggle", "ToggleVisibility", "Minimize" })
	return self
end
fluentWindowMethods.Toggle = fluentWindowMethods.Minimize

function fluentWindowMethods.Destroy(self)
	libraryMethods.Unload(Library)
	return self
end

function fluentWindowMethods.SetGlow(self, enabled, opts)
	return windowMethods.SetGlow(self, enabled, opts)
end

function fluentWindowMethods.AddDialog(self, id, opts)
	return windowMethods.AddDialog(self, id, opts)
end

local function makeFluentWindow()
	local window = { Tabs = {} }
	return setmetatable(window, {
		__index = function(t, k)
			if type(k) == "string" and k:sub(1, 1) == "_" then
				return nil
			end
			local method = fluentWindowMethods[k]
			if method ~= nil then
				return method
			end
			if type(k) == "string" and k:find("Tab", 1, true) ~= nil then
				return fluentAddTab
			end
			return function()
				return t
			end
		end,
	})
end

local fluentMethods = {}
local Fluent = {
	Options = Options,
	Toggles = Toggles,
	Version = "1.0-BY",
	Themes = {},
}
BY.fluent = Fluent
setmetatable(Fluent, {
	__index = function(t, k)
		if k == "Unloaded" then
			return BY.unloaded
		end
		local method = fluentMethods[k]
		if method ~= nil then
			return method
		end
		return dummy
	end,
	__newindex = function(t, k, v)
		if k == "Unloaded" then
			BY.unloaded = v == true
			return
		end
		rawset(t, k, v)
	end,
	-- 兼容 loadstring(...) 未立即调用、之后 Fluent() 的形态
	__call = function(t)
		return t
	end,
})

local function fluentShift(self, arg1, arg2)
	if self == Fluent then
		return arg1, arg2
	end
	return self, arg1
end

function fluentMethods.CreateWindow(self, opts)
	local realOpts = fluentShift(self, opts)
	realOpts = type(realOpts) == "table" and realOpts or {}
	createWindow({
		Title = realOpts.Title or realOpts.Name,
		Folder = realOpts.Folder,
		_byMinimizeKey = realOpts.MinimizeKey,
	})
	if Fluent.Window == nil then
		Fluent.Window = makeFluentWindow()
	end
	return Fluent.Window
end
fluentMethods.Window = fluentMethods.CreateWindow

function fluentMethods.Notify(self, arg1, arg2, arg3)
	local a, b = fluentShift(self, arg1, arg2)
	ensureWind()
	if type(a) == "table" then
		local content = toText(a.Content or a.Description or a.Text, "")
		if a.SubContent ~= nil and tostring(a.SubContent) ~= "" then
			content = content .. "\n" .. tostring(a.SubContent)
		end
		notifyRaw(toText(a.Title, "提示"), content, a.Duration or a.Time or 5)
	elseif type(b) == "string" then
		notifyRaw(toText(a, "提示"), b, arg3)
	else
		notifyRaw("提示", toText(a, ""), b)
	end
	return Fluent
end

function fluentMethods.Destroy(self)
	libraryMethods.Unload(Library)
	return Fluent
end
fluentMethods.Unload = fluentMethods.Destroy

function fluentMethods.SetTheme(self, theme)
	-- 主题由模板随机品质背景接管，忽略 Fluent 主题名
	return Fluent
end

-- 12. Fluent InterfaceManager：界面设置区（主题说明 + 菜单键）
local interfaceMethods = {}
local InterfaceManager = {
	Folder = "BYConfig",
	Library = nil,
}
BY.interfaceManager = InterfaceManager
setmetatable(InterfaceManager, {
	__index = function(t, k)
		if k == "Library" then
			return nil
		end
		local method = interfaceMethods[k]
		if method ~= nil then
			return method
		end
		return dummy
	end,
	__call = function(t)
		return t
	end,
})

local function interfaceShift(self, arg1, arg2)
	if self == InterfaceManager then
		return arg1, arg2
	end
	return self, arg1
end

function interfaceMethods.SetLibrary(self, lib)
	InterfaceManager.Library = interfaceShift(self, lib) or Fluent
	return InterfaceManager
end

function interfaceMethods.SetFolder(self, folder)
	local name = interfaceShift(self, folder)
	if type(name) == "string" and name ~= "" then
		InterfaceManager.Folder = name
	end
	return InterfaceManager
end

function interfaceMethods.SetIgnoreIndexes(self, indexes)
	return SaveManager:SetIgnoreIndexes(interfaceShift(self, indexes))
end

function interfaceMethods.IgnoreThemeSettings(self)
	return SaveManager:IgnoreThemeSettings()
end

-- BuildInterfaceSection(tab)：界面分组（随机背景说明/重抽 + MenuKeybind）
function interfaceMethods.BuildInterfaceSection(self, tab)
	local realTab = interfaceShift(self, tab)
	local group = nil
	if type(realTab) == "table" and type(realTab.AddLeftGroupbox) == "function" then
		local ok, result = pcall(function()
			return realTab:AddLeftGroupbox("界面")
		end)
		if ok then
			group = result
		end
	end
	if group == nil then
		local settingsTab = ensureSettingsTab()
		if settingsTab ~= nil then
			group = tabMethods.AddLeftGroupbox(settingsTab, "界面")
		else
			group = makeGroup(nil, nil, "界面")
		end
	end
	local rarity = "未知"
	if type(BY.themeInfo) == "table" then
		rarity = toText(BY.themeInfo.rarity, "未知")
	end
	groupMethods.AddLabel(group, "随机品质背景", {
		Desc = "当前品质：" .. rarity .. "；每次启动随机抽取",
	})
	groupMethods.AddButton(group, {
		Text = "重新随机背景",
		Tooltip = "更新主题配色，窗口背景图下次启动生效",
		Func = function()
			ensureWind()
			if applyRandomBackground(true) then
				notifyRaw("主题已更新", "背景图下次启动生效", 5)
			else
				notifyRaw("重新随机失败", "背景模块不可用", 5)
			end
		end,
	})
	if Options.MenuKeybind == nil then
		createKeyPicker(group, "MenuKeybind", {
			Text = "菜单按键",
			Default = BY.hideKey,
			Mode = "Toggle",
			NoUI = true,
		}, nil)
	end
	return group
end
interfaceMethods.BuildConfigSection = interfaceMethods.BuildInterfaceSection

-- 13. Rayfield 兼容层（经典版 sirius.menu/rayfield + gen2 sirius.menu/gen2）
-- 实际 API 面：CreateWindow({Name,LoadingTitle,LoadingSubtitle,
-- ConfigurationSaving={Enabled,FolderName,FileName},Discord,KeySystem}) /
-- gen2 ({name,subtitle,theme,configuration={autoSave,autoLoad,fileName,
-- customFolder}})、CreateTab("名") / CreateTab({name})、CreateSection、
-- CreateToggle({Name,CurrentValue,Flag,Callback} / {name,value,flag,
-- callback})、CreateSlider({Range,Increment,Suffix,CurrentValue} /
-- {range,increment,value})、CreateDropdown({Options,CurrentOption,
-- MultipleOptions,Flag} / {options,multiSelect,value,flag})、
-- CreateButton、CreateKeybind({value=Enum.KeyCode,flag,callback})、
-- CreateStat({name,value}) + element:Set(v)、Window:Notify({title,content,
-- duration}) / Rayfield:Notify({Title,Content,Duration})、
-- Rayfield:LoadConfiguration()。CreateLabel/Paragraph/Input/ColorPicker
-- 原文件未出现，按 Rayfield 官方形态一并支持。
-- Flag 注册到同一 Options/Toggles；配置复用 SaveManager 的 JSON 格式。

local rayfieldConfig = {
	enabled = false,
	autoSave = false,
	autoLoad = false,
	loadPending = false,
	savedValues = nil,
	saveToken = 0,
}

local function rayfieldSaveSilent()
	if not hasFileApi() then
		return false
	end
	ensureFolder(configFolderPath())
	local ok = pcall(writefile, configFilePath(BY.configName), jsonEncode(serializeConfig()))
	return ok
end

local function rayfieldScheduleSave()
	rayfieldConfig.saveToken = rayfieldConfig.saveToken + 1
	local token = rayfieldConfig.saveToken
	if type(task) == "table" and type(task.delay) == "function" then
		task.delay(0.5, function()
			if rayfieldConfig.saveToken == token then
				rayfieldSaveSilent()
			end
		end)
	else
		rayfieldSaveSilent()
	end
end

-- 读取已保存配置为 idx->value 映射（兼容本适配层数组格式与映射格式）
local function rayfieldReadSaved()
	if rayfieldConfig.savedValues ~= nil then
		return rayfieldConfig.savedValues
	end
	local map = {}
	rayfieldConfig.savedValues = map
	if not hasFileApi() then
		return map
	end
	local path = configFilePath(BY.configName)
	local okExists, exists = pcall(isfile, path)
	if not (okExists and exists == true) then
		return map
	end
	local ok, text = pcall(readfile, path)
	if not ok then
		return map
	end
	local data = jsonDecode(text)
	if type(data) ~= "table" then
		return map
	end
	if #data > 0 or data[1] ~= nil then
		for i = 1, #data do
			if type(data[i]) == "table" and data[i].idx ~= nil then
				map[data[i].idx] = data[i].value
			end
		end
	else
		for key, item in pairs(data) do
			if type(item) == "table" and (item.type ~= nil or item.Type ~= nil) then
				map[key] = item.value
			else
				map[key] = item
			end
		end
	end
	return map
end

local function rayfieldLoadConfiguration()
	rayfieldConfig.loadPending = true
	rayfieldConfig.savedValues = nil
	local applied = 0
	local saved = rayfieldReadSaved()
	for idx, value in pairs(saved) do
		local el = Options[idx] or Toggles[idx]
		if el ~= nil then
			applyValue(el, value, "SetValue")
			applied = applied + 1
		end
	end
	return applied > 0
end

local function incrementToRounding(increment)
	local step = tonumber(increment)
	if step == nil or step >= 1 then
		return 0
	end
	local rounding = 0
	local scaled = step
	while scaled < 1 and rounding < 6 do
		scaled = scaled * 10
		rounding = rounding + 1
	end
	return rounding
end

-- Rayfield 控件创建：opts 单表，Flag/flag 为注册 id
local function rayfieldControl(self, kind, opts)
	local group = compatGroupOf(self)
	if type(opts) == "string" then
		opts = { Name = opts }
	end
	opts = type(opts) == "table" and opts or {}
	local flag = opts.Flag or opts.flag
	local title = opts.Name or opts.name or opts.Title or opts.title
	local callback = opts.Callback or opts.callback
	local ok, el = pcall(function()
		if kind == "Toggle" then
			local default = opts.CurrentValue
			if default == nil then
				default = opts.value
			end
			if default == nil then
				default = opts.Default
			end
			return createToggle(group, flag, {
				Text = title, Tooltip = opts.Description or opts.description,
				Default = default, Callback = callback,
			})
		elseif kind == "Slider" then
			local range = opts.Range or opts.range or {}
			local default = opts.CurrentValue
			if default == nil then
				default = opts.value
			end
			if default == nil then
				default = opts.Default
			end
			local increment = opts.Increment or opts.increment
			return createSlider(group, flag, {
				Text = title, Tooltip = opts.Description or opts.description,
				Min = range[1] or opts.Min, Max = range[2] or opts.Max,
				Rounding = incrementToRounding(increment),
				Step = tonumber(increment),
				Suffix = opts.Suffix or opts.suffix,
				Default = default, Callback = callback,
			})
		elseif kind == "Dropdown" then
			local multi = opts.MultipleOptions == true or opts.multiSelect == true
				or opts.Multi == true
			local default = opts.CurrentOption
			if default == nil then
				default = opts.value
			end
			if default == nil then
				default = opts.Default
			end
			-- 经典版回调收到选中表 {值}，gen2 收到值本身/数组
			local classic = opts.CurrentOption ~= nil or opts.MultipleOptions ~= nil
			local wrapped = callback
			if type(callback) == "function" then
				wrapped = function(value)
					if multi then
						local arr = {}
						if type(value) == "table" then
							for k in pairs(value) do
								arr[#arr + 1] = k
							end
						elseif value ~= nil then
							arr[1] = value
						end
						pcall(callback, arr)
					elseif classic then
						pcall(callback, { value })
					else
						pcall(callback, value)
					end
				end
			end
			return createDropdown(group, flag, {
				Text = title, Tooltip = opts.Description or opts.description,
				Values = opts.Options or opts.options or opts.Values,
				Multi = multi, AllowNull = true,
				Default = default, Callback = wrapped,
			})
		elseif kind == "Button" then
			return createButton(group, flag, {
				Text = title, Tooltip = opts.Description or opts.description,
				Func = callback,
			})
		elseif kind == "Input" then
			local default = opts.CurrentValue
			if default == nil then
				default = opts.value
			end
			if default == nil then
				default = opts.Default
			end
			return createInput(group, flag, {
				Text = title, Tooltip = opts.Description or opts.description,
				Default = default,
				Placeholder = opts.PlaceholderText or opts.placeholder or opts.Placeholder,
				Numeric = opts.Numeric,
				Finished = opts.RemoveTextAfterFocusLost ~= false,
				Callback = callback,
			})
		elseif kind == "KeyPicker" then
			local default = opts.CurrentKeybind
			if default == nil then
				default = opts.value
			end
			if default == nil then
				default = opts.Default
			end
			return createKeyPicker(group, flag, {
				Text = title, Tooltip = opts.Description or opts.description,
				Default = normalizeKeyName(default) or "None",
				Mode = opts.HoldToInteract and "Hold" or (opts.Mode or "Toggle"),
				Callback = callback,
			}, nil)
		elseif kind == "ColorPicker" then
			local default = opts.Color or opts.value or opts.Default
			return createColorPicker(group, flag, {
				Text = title, Tooltip = opts.Description or opts.description,
				Default = default, Transparency = opts.Transparency,
				Callback = callback,
			}, nil)
		elseif kind == "Stat" then
			local statTitle = toText(title, "状态")
			local stat = createLabel(group, flag, statTitle .. ": " .. toText(opts.value, "0"), {})
			stat._statTitle = statTitle
			stat.Value = opts.value
			stat.value = opts.value
			stat.CurrentValue = opts.value
			return stat
		elseif kind == "Paragraph" or kind == "Label" then
			local labelTitle = title or opts.Title
			return createLabel(group, flag, toText(labelTitle, "说明"), {
				Desc = toText(opts.Content or opts.content or opts.Description, ""),
			})
		end
		return nil
	end)
	if not ok or el == nil then
		el = makeElement(flag, kind == "Stat" and "Label" or kind, { Text = title }, group)
		el.Value = opts.value
		el.value = el.Value
		el.CurrentValue = el.Value
	end
	if flag ~= nil then
		el.Flag = flag
		el.flag = flag
	end
	-- 配置自动保存 / 自动加载（gen2 configuration 与经典 ConfigurationSaving）
	if flag ~= nil and rayfieldConfig.enabled then
		if rayfieldConfig.autoSave and kind ~= "Button" and kind ~= "Label"
			and kind ~= "Paragraph" and kind ~= "Stat" then
			el._callbacks[#el._callbacks + 1] = function()
				rayfieldScheduleSave()
			end
		end
		if rayfieldConfig.autoLoad or rayfieldConfig.loadPending then
			local saved = rayfieldReadSaved()
			if saved[flag] ~= nil then
				applyValue(el, saved[flag], "SetValue")
			end
		end
	end
	return el
end

local rayfieldTabMethods = {}
local rayfieldControlKinds = {
	CreateToggle = "Toggle", AddToggle = "Toggle",
	CreateSlider = "Slider", AddSlider = "Slider",
	CreateDropdown = "Dropdown", AddDropdown = "Dropdown",
	CreateButton = "Button", AddButton = "Button",
	CreateInput = "Input", AddInput = "Input",
	CreateKeybind = "KeyPicker", AddKeybind = "KeyPicker",
	CreateColorPicker = "ColorPicker", AddColorPicker = "ColorPicker",
	CreateLabel = "Label", AddLabel = "Label",
	CreateParagraph = "Paragraph", AddParagraph = "Paragraph",
	CreateStat = "Stat", AddStat = "Stat",
}
for methodName, kind in pairs(rayfieldControlKinds) do
	local capturedKind = kind
	rayfieldTabMethods[methodName] = function(self, opts)
		return rayfieldControl(self, capturedKind, opts)
	end
end

local makeRayfieldTab

local function makeRayfieldSection(group, title)
	local section = { _group = group, _title = title }
	return setmetatable(section, {
		__index = function(t, k)
			if type(k) == "string" and k:sub(1, 1) == "_" then
				return nil
			end
			local method = rayfieldTabMethods[k]
			if method ~= nil then
				return method
			end
			return function()
				return t
			end
		end,
	})
end

function rayfieldTabMethods.CreateSection(self, arg)
	local title = parseTitleArg(arg, "分组")
	if type(arg) == "table" and arg.name ~= nil then
		title = toText(arg.name, title)
	end
	if self._tab ~= nil then
		return makeRayfieldSection(tabMethods.AddLeftGroupbox(self._tab, title), title)
	end
	return makeRayfieldSection(self._group, title)
end
rayfieldTabMethods.AddSection = rayfieldTabMethods.CreateSection
-- OuroFlow（Rayfield 形态）用 Obsidian 风格分组：Tab:AddLeftGroupbox({Name=...})
-- 返回分组，组上再 CreateToggle 等，映射到同一 Section 实现。
function rayfieldTabMethods.CreateDivider(self, opts)
	local group = compatGroupOf(self)
	return groupMethods.AddDivider(group)
end
rayfieldTabMethods.AddDivider = rayfieldTabMethods.CreateDivider
rayfieldTabMethods.AddLeftGroupbox = rayfieldTabMethods.CreateSection
rayfieldTabMethods.AddRightGroupbox = rayfieldTabMethods.CreateSection
rayfieldTabMethods.AddGroupbox = rayfieldTabMethods.CreateSection

makeRayfieldTab = function(internalTab, title)
	local tab = { _tab = internalTab, _title = title }
	return setmetatable(tab, {
		__index = function(t, k)
			if type(k) == "string" and k:sub(1, 1) == "_" then
				return nil
			end
			local method = rayfieldTabMethods[k]
			if method ~= nil then
				return method
			end
			if type(k) == "string" and (k:sub(1, 3) == "Add" or k:sub(1, 6) == "Create") then
				return function(self, opts)
					return rayfieldControl(t, "Label", opts)
				end
			end
			return function()
				return t
			end
		end,
	})
end

local rayfieldWindowMethods = {}

local function rayfieldCreateTab(self, arg)
	local title = parseTitleArg(arg, "功能")
	if type(arg) == "table" and arg.name ~= nil then
		title = toText(arg.name, title)
	end
	local internalTab = createTab(title, isSettingsTitle(title))
	return makeRayfieldTab(internalTab, title)
end
rayfieldWindowMethods.CreateTab = rayfieldCreateTab
rayfieldWindowMethods.AddTab = rayfieldCreateTab

local function rayfieldNotify(arg)
	ensureWind()
	if type(arg) == "table" then
		notifyRaw(
			toText(arg.Title or arg.title, "提示"),
			toText(arg.Content or arg.content or arg.Description, ""),
			arg.Duration or arg.duration or 5)
	else
		notifyRaw("提示", toText(arg, ""), 5)
	end
end

function rayfieldWindowMethods.Notify(self, arg)
	rayfieldNotify(arg)
	return self
end

function rayfieldWindowMethods.Destroy(self)
	libraryMethods.Unload(Library)
	return self
end

function rayfieldWindowMethods.SetVisibility(self, visible)
	if visible == false then
		toggleWindowVisibility()
	end
	return self
end

-- OuroFlow CreateConfigManager({Name,Side})：在设置区生成基础配置区
-- （保存/加载/删除/自动加载）；Rayfield 自动保存路径保持不变
function rayfieldWindowMethods.CreateConfigManager(self, opts)
	if not BY.configManagerBuilt then
		BY.configManagerBuilt = true
		local settingsTab = ensureSettingsTab()
		if settingsTab ~= nil then
			saveMethods.BuildConfigSection(SaveManager, settingsTab)
		end
	end
	return self
end

-- OuroFlow CreateThemeManager({Name,Side})：在设置区生成基础主题区
function rayfieldWindowMethods.CreateThemeManager(self, opts)
	if not BY.themeManagerBuilt then
		BY.themeManagerBuilt = true
		local settingsTab = ensureSettingsTab()
		if settingsTab ~= nil then
			themeMethods.ApplyToTab(ThemeManager, settingsTab)
		end
	end
	return self
end

function rayfieldWindowMethods.SetGlow(self, enabled, opts)
	windowMethods.SetGlow(self, enabled, opts)
	return self
end

function rayfieldWindowMethods.AddDialog(self, id, opts)
	return windowMethods.AddDialog(self, id, opts)
end

local function makeRayfieldWindow()
	local window = {}
	return setmetatable(window, {
		__index = function(t, k)
			if type(k) == "string" and k:sub(1, 1) == "_" then
				return nil
			end
			local method = rayfieldWindowMethods[k]
			if method ~= nil then
				return method
			end
			if type(k) == "string" and k:find("Tab", 1, true) ~= nil then
				return rayfieldCreateTab
			end
			return function()
				return t
			end
		end,
	})
end

local rayfieldMethods = {}
local Rayfield = {
	Options = Options,
	Toggles = Toggles,
	Flags = Options,
}
BY.rayfield = Rayfield
setmetatable(Rayfield, {
	__index = function(t, k)
		if k == "Unloaded" then
			return BY.unloaded
		end
		local method = rayfieldMethods[k]
		if method ~= nil then
			return method
		end
		return dummy
	end,
	__newindex = function(t, k, v)
		if k == "Unloaded" then
			BY.unloaded = v == true
			return
		end
		rawset(t, k, v)
	end,
	__call = function(t)
		return t
	end,
})

local function rayfieldShift(self, arg1, arg2)
	if self == Rayfield then
		return arg1, arg2
	end
	return self, arg1
end

function rayfieldMethods.CreateWindow(self, opts)
	local realOpts = rayfieldShift(self, opts)
	realOpts = type(realOpts) == "table" and realOpts or {}
	-- 配置保存：经典 ConfigurationSaving / gen2 configuration
	local saving = realOpts.ConfigurationSaving
	if type(saving) == "table" and saving.Enabled ~= false then
		rayfieldConfig.enabled = true
		rayfieldConfig.autoSave = true
		if type(saving.FolderName) == "string" and saving.FolderName ~= "" then
			local folderName = saving.FolderName
			if folderName:find("/", 1, true) == nil then
				folderName = folderName .. "/" .. BY.namespace
			end
			SaveManager.Folder = folderName
		end
		if type(saving.FileName) == "string" and saving.FileName ~= "" then
			BY.configName = sanitizeConfigName(saving.FileName)
		end
	end
	local configuration = realOpts.configuration
	if type(configuration) == "table" then
		rayfieldConfig.enabled = true
		rayfieldConfig.autoSave = configuration.autoSave == true
		rayfieldConfig.autoLoad = configuration.autoLoad == true
		if type(configuration.customFolder) == "string" and configuration.customFolder ~= "" then
			local customFolder = configuration.customFolder
			if customFolder:find("/", 1, true) == nil then
				customFolder = customFolder .. "/" .. BY.namespace
			end
			SaveManager.Folder = customFolder
		end
		if type(configuration.fileName) == "string" and configuration.fileName ~= "" then
			BY.configName = sanitizeConfigName(configuration.fileName)
		end
	end
	createWindow({
		Title = realOpts.Name or realOpts.name or realOpts.LoadingTitle,
		Folder = realOpts.Folder,
	})
	if Rayfield.Window == nil then
		Rayfield.Window = makeRayfieldWindow()
	end
	return Rayfield.Window
end

function rayfieldMethods.Notify(self, arg)
	rayfieldNotify(rayfieldShift(self, arg))
	return Rayfield
end

function rayfieldMethods.LoadConfiguration(self)
	local ok, result = pcall(rayfieldLoadConfiguration)
	if ok then
		return result
	end
	return false
end
rayfieldMethods.LoadConfig = rayfieldMethods.LoadConfiguration

function rayfieldMethods.SaveConfiguration(self)
	return rayfieldSaveSilent()
end

function rayfieldMethods.Destroy(self)
	libraryMethods.Unload(Library)
	return Rayfield
end
rayfieldMethods.Unload = rayfieldMethods.Destroy

function rayfieldMethods.SetVisibility(self, visible)
	local realVisible = rayfieldShift(self, visible)
	if realVisible == false then
		tryMethod(BY.window, { "Toggle", "ToggleVisibility" })
	end
	return Rayfield
end

-- 14. 对外导出（转换器把原代码的远程加载赋值替换为这些变量）
__BY_Library = Library
__BY_ThemeManager = ThemeManager
__BY_SaveManager = SaveManager
__BY_Fluent = Fluent
__BY_Rayfield = Rayfield
__BY_InterfaceManager = InterfaceManager

end
-- ===== WindUI 适配层（白羽模板）===== 结束

local wQ
local vQ
local we
local wW
local vW
local wD
local wk
local v1
local vJ
local wq
local wP
local vP
local ww
local wd
local vV
local v0
local vI
local wp
local v6
local wO
local LocalPlayer
local wv
local wc
local wU
local vU
local wB
local wi
local wH
local vH
local wo
local v5
local State
local vN
local wu
local wb
local wT
local vT
local wG
local vG
local wn
local wM
local vM
local wt
local wa
local wS
local vS
local wz
local CoreGui
local wF
local v3
local wL
local vL
local ws
local v9
local wR
local vR
local wy
local wf
local vX
local wE
local wl
local wK
local vK
local v8
local function fn35(iF)
    if iF then
        wf(ww, vT)
    else
        wd(ww)
    end
end
local function fn50(jy)
    if jy then
        wf(wl, wc)
    else
        wd(wl)
    end
end
local function fn51(fH)
    local BR = fH ~= ""
    local BS = type(fH) == "string" and BR
    local BS_1 = BS and fH
    local BW = if BS_1 then 1 else 0
    local BU = 3569 * BW + 2519 * (1 - BW)
    local BV = 776 * BW + 1722 * (1 - BW)
    if not ((BU * 434 + BV * 4065 + BU * BV) % 16777213 == 7472930) then
        BS_1 = nil
    end
    vQ.plate = BS_1
end
local function fn57(gx, gy)
    wW.targets = wM(gx, gy)
end
local function fn65()
    local Eh_1
    local Ef_1
    local Ee_1
    Ef_1, Ee_1 = wi()
    if not Ef_1 then
        wb("The daily reward values are not loaded")
        return
    end
    local Eg = Ee_1 + 86400 - os.time()
    local Eg_1
    if Eg > 0 then
        wb(string.format("Daily reward in %dh %dm", Eg // 3600, Eg % 3600 // 60))
        return
    end
    if not wq("ClaimDailyReward", Ef_1) then
        wb("The daily reward remote is not available")
        return
    end
    task.wait(1)
    Eh_1, Eg_1 = wi()
    if Eg_1 and Eg_1 > Ee_1 then
        wD("Claimed daily reward day " .. Ef_1)
        local Eg_2 = Eh_1 and Eh_1 - 1 or Ef_1
        wb("Claimed daily reward day " .. tostring(Eg_2))
    else
        wb("The server refused the daily reward")
    end
end
local function fn66()
    local zw_1
    local zv_1
    zv_1, zw_1 = {}, {}
    for i, v in ipairs(wv()) do
        if v.Cost >= 0 then
            local zx = string.format("%s (%s cash)", v.Name, wt(v.Cost))
            table.insert(zv_1, zx)
            zw_1[zx] = v.Index
        end
    end
    return zv_1, zw_1
end
local function fn88(aI)
    local HiddenStats = LocalPlayer:FindFirstChild("HiddenStats")
    local xS = HiddenStats and HiddenStats:FindFirstChild(aI)
    local xR_1 = xS
    if xS then
        xS = tonumber(xR_1.Value)
    end
    return xS or 0
end
local function fn131(dD, dE)
    local Aw = {}
    for k in pairs(v9(dD)) do
        local Ax = dE and dE[k]
        if Ax ~= nil then
            Aw[Ax] = true
        else
            Aw[k] = true
        end
    end
    return Aw
end
local function fn178()
    local ym_1
    local yl_2, yl_4, yl_5, yl_6
    local yh = { Farts = {}, Foods = {}, Eggs = {}, Areas = {}, DoorCounts = {}, Spins = {}, Playtime = {} }
    local MainModules = vG:FindFirstChild("MainModules")
    local yj = MainModules and MainModules:FindFirstChild("Config")
    local yj_10, yj_14, yj_17, yj_19
    local yk_2, yk_10, yk_11
    if yj then
        local FartStats = yj:FindFirstChild("FartStats")
        local yl_1 = FartStats and FartStats:IsA("ModuleScript")
        if yl_1 then
            yl_2, ym_1 = pcall(require, FartStats)
            local yj_2 = yl_2 and type(ym_1) == "table" and type(ym_1.farts) == "table"
            if yj_2 then
                for i, v in ipairs(ym_1.farts) do
                    local yj_3 = type(v) == "table" and type(v.Name) == "string"
                    if yj_3 then
                        local insert = table.insert
                        local Farts = yh.Farts
                        local Name = v.Name
                        local yn_1 = tonumber(v.Cost) or 0
                        insert(Farts, { Index = i, Name = Name, Cost = yn_1, Entry = v })
                    end
                end
            end
        end
        local DoorStats = yj:FindFirstChild("DoorStats")
        local yk_1 = DoorStats and DoorStats:IsA("ModuleScript")
        if yk_1 then
            yk_2, yl_4 = pcall(require, DoorStats)
            local yj_6 = yk_2 and type(yl_4) == "table"
            if yj_6 then
                for k, v in pairs(yl_4) do
                    local yj_7 = type(k) == "string" and type(v) == "table"
                    if yj_7 then
                        local yj_8 = 0
                        for k in pairs(v) do
                            yj_8 += 1
                        end
                        yh.DoorCounts[k] = yj_8
                    end
                end
            end
        end
    end
    local yj_9 = MainModules and MainModules:FindFirstChild("Config")
    local yk_3 = yj_9
    if yj_9 then
        yj_9 = yk_3:IsA("ModuleScript")
    end
    if yj_9 then
        yj_10, yl_5 = pcall(require, yk_3)
        local yk_4 = yj_10 and type(yl_5) == "table"
        if yk_4 then
            if type(yl_5.trainning_foods) == "table" then
                local yJ = 0
                while yJ <= 200 do
                    local yK = yJ
                    local yj_11 = yl_5.trainning_foods[yK]
                    local yk_5 = type(yj_11) == "table" and type(yj_11.Name) == "string"
                    if yk_5 then
                        local insert = table.insert
                        local Foods = yh.Foods
                        local Name = yj_11.Name
                        local yo_1 = tonumber(yj_11.Cost) or -1
                        insert(Foods, { Index = yK, Name = Name, Cost = yo_1 })
                    end
                    yJ += 1
                end
            end
            if type(yl_5.Areas) == "table" then
                for i, v in ipairs(yl_5.Areas) do
                    local yj_12 = type(v) == "table" and type(v.Name) == "string"
                    if yj_12 then
                        yh.Areas[i] = v.Name
                    end
                end
            end
        end
    end
    local yj_13 = MainModules and MainModules:FindFirstChild("SpinModule")
    local yk_7 = yj_13
    if yj_13 then
        yj_13 = yk_7:IsA("ModuleScript")
    end
    if yj_13 then
        yj_14, yl_6 = pcall(require, yk_7)
        local yk_8 = yj_14 and type(yl_6) == "table" and type(yl_6.Spin) == "table" and type(yl_6.Spin.Rewards) == "table"
        if yk_8 then
            for k, v in pairs(yl_6.Spin.Rewards) do
                if type(v) == "table" then
                    local insert = table.insert
                    local Spins = yh.Spins
                    local yl_7 = tostring(k)
                    local ym_4 = v.Reward or "Reward"
                    local yn_3 = tostring(ym_4)
                    local Amount = v.Amount
                    local yp = tonumber(v.Rarity) or 1
                    insert(Spins, { Key = yl_7, Reward = yn_3, Amount = Amount, Rarity = yp })
                end
            end
            table.sort(yh.Spins, function(bQ, bR)
                return bQ.Key < bR.Key
            end)
        end
    end
    local yj_16 = MainModules and MainModules:FindFirstChild("PlaytimeRewards")
    local yi_1 = yj_16
    if yj_16 then
        yj_16 = yi_1:FindFirstChild("Rewards")
    end
    local yi_2 = yj_16
    if yj_16 then
        yj_16 = yi_2:IsA("ModuleScript")
    end
    if yj_16 then
        yj_17, yk_10 = pcall(require, yi_2)
        local yi_3 = yj_17 and type(yk_10) == "table"
        if yi_3 then
            for k in pairs(yk_10) do
                if tonumber(k) then
                    table.insert(yh.Playtime, tonumber(k))
                end
            end
            table.sort(yh.Playtime)
        end
    end
    local Config = vG:FindFirstChild("Config")
    local yj_18 = Config and Config:FindFirstChild("Config")
    local yi_5 = yj_18
    if yj_18 then
        yj_18 = yi_5:IsA("ModuleScript")
    end
    if yj_18 then
        yj_19, yk_11 = pcall(require, yi_5)
        local yi_6 = yj_19 and type(yk_11) == "table" and type(yk_11.Eggs) == "table"
        if yi_6 then
            for k, v in pairs(yk_11.Eggs) do
                if type(v) == "table" then
                    local insert = table.insert
                    local Eggs = yh.Eggs
                    local yk_12 = v.EggName or k
                    local yl_8 = tostring(yk_12)
                    local ym_5 = tonumber(v.Price) or 0
                    insert(Eggs, { Name = yl_8, Price = ym_5 })
                end
            end
            table.sort(yh.Eggs, function(b9, ca)
                if b9.Price == ca.Price then
                    return b9.Name < ca.Name
                end
                return b9.Price < ca.Price
            end)
        end
    end
    return yh
end
local function fn199()
    local Af = {}
    for i, v in ipairs(wn()) do
        table.insert(Af, v.Name)
    end
    return Af
end
local function fn204(id, ie)
    local DB = id == ""
    local DC = type(id) ~= "string" or DB
    if DC then
        wB.egg = nil
        return
    end
    local DC_1 = ie and ie[id] or id
    wB.egg = DC_1
end
local function fn212(g4)
    local Pets = vG:FindFirstChild("Pets")
    local CF = Pets and Pets:FindFirstChild(tostring(g4))
    local CE_1 = CF
    if CF then
        CF = CE_1:FindFirstChild("ClicksMultiplier")
    end
    local CE_2 = CF
    local CF_1 = not CE_2 or not CE_2:IsA("StringValue")
    if CF_1 then
        return 1
    end
    local CF_2 = CE_2.Value or ""
    local CE_3 = tostring(CF_2):match("[%d,%.]+")
    local CF_3 = CE_3 and tonumber((CE_3:gsub(",", "")))
    local CE_4 = CF_3
    if CF_3 then
        CF_3 = CE_4 > 0
    end
    if CF_3 then
        return CE_4
    end
    return 1
end
local function fn214(iK)
    local D4 = tonumber(iK) or 15
    ww.interval = math.max(D4, 1)
end
local function fn231()
    local Character = LocalPlayer.Character
    local x6 = Character and Character:FindFirstChildOfClass("Humanoid")
    return x6 or nil
end
local function fn244(jD, jE)
    local ES = jD == ""
    local ET = type(jD) ~= "string"
    local EY = if ET then 1 else 0
    local EW = 920 * EY + 3708 * (1 - EY)
    local EX = 4003 * EY + 2913 * (1 - EY)
    if not ((EW * 683 + EX * 2467 + EW * EX) % 16777213 == 14186521) then
        ET = ES
    end
    if ET or jD == wo then
        wl.reward = nil
        return
    end
    local ET_1 = jE and jE[jD]
    local EY_1 = if ET_1 then 1 else 0
    local EW_1 = 1458 * EY_1 + 2159 * (1 - EY_1)
    local EX_1 = 3571 * EY_1 + 3912 * (1 - EY_1)
    if not ((EW_1 * 1180 + EX_1 * 1744 + EW_1 * EX_1) % 16777213 == 13154782) then
        ET_1 = nil
    end
    wl.reward = ET_1
end
local function fn250(jI)
    local E_ = tonumber(jI) or 1.5
    wl.interval = math.max(E_, 0.5)
end
local function fn283()
    return vK().Foods
end
local function fn298()
    local zG_1
    local zF_1
    zG_1, zF_1 = {}, {}
    for i, v in ipairs(wk()) do
        local zH = string.format("%s (%s cash)", v.Name, wt(v.Price))
        table.insert(zG_1, zH)
        zF_1[zH] = v.Name
    end
    return zG_1, zF_1
end
local function fn314()
    return vK().Eggs
end
local function fn321(hL)
    local Df = tonumber(hL) or 10
    wH.interval = math.max(Df, 1)
end
local function fn336(U)
    local xt = typeof(cloneref) == "function" and typeof(U) == "Instance"
    if xt then
        return cloneref(U)
    end
    return U
end
local function fn365()
    local zm_1
    local zl_1
    zm_1, zl_1 = {}, {}
    for i, v in ipairs(wG()) do
        local zn = string.format("%s (%s cash)", v.Name, wt(v.Cost))
        table.insert(zm_1, zn)
        zl_1[zn] = v.Name
    end
    return zm_1, zl_1
end
local function fn374()
    local BP = if LocalPlayer:GetAttribute("Trainning") == true then 1 else 0
    if BP == 1 then
        wb("Training, fart power " .. wt(we("FartPower")))
        return
    end
    local BI = wE()
    if not BI then
        wb("No training plate is loaded")
        return
    end
    local ProximityPrompt = BI.Plate:FindFirstChildOfClass("ProximityPrompt")
    if not ProximityPrompt then
        wb("The training prompt is missing on " .. BI.Name)
        return
    end
    local BK = vQ.stand and not vM(BI.Plate)
    if BK then
        wb("Could not stand on " .. BI.Name)
        return
    end
    local BK_1 = v3()
    local BL = BK_1 and (BK_1.Position - BI.Plate.Position).Magnitude > math.max(ProximityPrompt.MaxActivationDistance - 1, 4)
    if BL then
        wb("Too far from " .. BI.Name .. " to train")
        return
    end
    if BI.Plate:GetAttribute("IsUsing") == true then
        wb(BI.Name .. " is already being used")
        return
    end
    vN(ProximityPrompt)
    task.wait(0.6)
    if LocalPlayer:GetAttribute("Trainning") == true then
        wb("Training on " .. BI.Name)
    end
end
local function fn405(hG)
    if hG then
        wf(wH, v5)
    else
        wd(wH)
    end
end
local function fn408(f1)
    if f1 then
        wf(vL, wP)
    else
        wd(vL)
    end
end
local function fn409(aj)
    State.Status = tostring(aj)
end
local function fn427()
    local PlayerGui = LocalPlayer:FindFirstChild("PlayerGui")
    local DM = PlayerGui and PlayerGui:FindFirstChild("PlaytimeRewards")
    local DL_1 = DM
    if DM then
        DM = DL_1:FindFirstChild("ClaimableRewards")
    end
    local DL_2 = DM
    if DM then
        DM = tonumber(DL_2.Value)
    end
    return DM or 0
end
local function fn434(aP)
    local leaderstats = LocalPlayer:FindFirstChild("leaderstats")
    local xY = leaderstats and leaderstats:FindFirstChild(aP)
    local xX_1 = xY
    if xY then
        xY = tonumber(xX_1.Value)
    end
    return xY or 0
end
local function fn489()
    return State.Catalog or vP
end
local function fn490()
    local AQ = wT()
    local AW = 1
    while AW <= AQ do
        local AX = AW
        local AR = not vW() or v0.stopped
        if AR then
            return false
        end
        local AR_1 = v8(AX)
        if AR_1 and AR_1.success then
            local AR_2 = AR_1.doorDestroyed and AX + 1 or AX
            State.DoorIndex = AR_2
            if State.DoorIndex > AQ then
                State.DoorIndex = 1
            end
            State.DoorMisses = 0
            return true
        end
        AW += 1
    end
    return false
end
local function fn497(am, an)
    local xA = vG:FindFirstChild("Remotes")
    for k in tostring(am):gmatch("[^%.]+") do
        if not xA then
            return nil
        end
        xA = xA:FindFirstChild(k)
    end
    local xB = xA and xA:IsA(an)
    if xB then
        return xA
    end
    return nil
end
local function fn560(ek)
    local AN_1
    local AM_1
    AM_1, AN_1 = vH("DoorEvents.RequestDoorDamage", ek)
    local AO = not AM_1 or type(AN_1) ~= "table"
    if AO then
        return nil
    end
    return AN_1
end
local function fn563(fB)
    if fB then
        wf(vQ, vI)
    else
        wd(vQ)
        wq("Trainning.EndTrain")
    end
end
local function fn568()
    return vK().Farts
end
local function fn579()
    local Bj = wn()
    if #Bj == 0 then
        return nil
    end
    local plate = vQ.plate
    local Bl = plate ~= ""
    local Bm = type(plate) == "string" and Bl
    if Bm then
        for i, v in ipairs(Bj) do
            if v.Name == plate then
                return v
            end
        end
    end
    for i, v in ipairs(Bj) do
        if v.Plate:GetAttribute("IsUsing") ~= true then
            return v
        end
    end
    return Bj[1]
end
local function fn603()
    local Character = LocalPlayer.Character
    local x3 = Character and Character:FindFirstChild("HumanoidRootPart")
    return x3 or nil
end
local function fn617(ii)
    local DE = tonumber(tostring(ii):match("%d+"))
    local DG = DE or 1
    wB.amount = math.max(DG, 1)
end
local function worker()
    local y9_1
    local y8_1
    y8_1, y9_1 = pcall(vV)
    local za = y8_1 and type(y9_1) == "table"
    if za then
        State.Catalog = y9_1
    end
    wL = true
end
local function fn657()
    local PlayerStats = LocalPlayer:FindFirstChild("PlayerStats")
    local Ep = PlayerStats and PlayerStats:FindFirstChild("Spin")
    local Eo_1 = Ep
    if Ep then
        Ep = tonumber(Eo_1.Value)
    end
    return Ep or 0
end
local function fn697(dx)
    local An = {}
    if type(dx) == "table" then
        for k, v in pairs(dx) do
            local Ao = v == true and type(k) == "string"
            if Ao then
                An[k] = true
            elseif type(v) == "string" then
                An[v] = true
            end
        end
    end
    return An
end
local function fn744()
    return not wu.Unloaded
end
local function fn754(ae, af)
    if not vW() then
        return
    end
    local Notifications = State.Notifications
    local xx = tostring(ae)
    local xy = af or 5
    table.insert(Notifications, { text = xx, time = xy })
    if #State.Notifications > 12 then
        table.remove(State.Notifications, 1)
    end
end
local function fn756()
    wd(v0)
    wd(vQ)
    wd(vL)
    wd(wW)
    wd(wQ)
    wd(wH)
    wd(wB)
    wd(ww)
    wd(wp)
    wd(wl)
end
local function fn872()
    local Playtime = vK().Playtime
    if #Playtime == 0 then
        wb("The playtime reward list is not available")
        return
    end
    local DS = wF()
    if DS <= 0 then
        wb("No playtime reward is ready yet")
        return
    end
    for i, v in ipairs(Playtime) do
        local DR_1 = not vW()
        local D1 = if DR_1 then 1 else 0
        local D_ = 2485 * D1 + 1685 * (1 - D1)
        local D0 = 2980 * D1 + 2044 * (1 - D1)
        if not ((D_ * 3646 + D0 * 1027 + D_ * D0) % 16777213 == 2748857) then
            DR_1 = ww.stopped
        end
        if DR_1 then
            return
        end
        wq("PlaytimeRewards.ClaimRewards", v)
        task.wait(0.2)
    end
    task.wait(0.5)
    local DR_2 = wF()
    if DR_2 < DS then
        wD("Claimed " .. DS - DR_2 .. " playtime rewards")
        wb("Claimed " .. DS - DR_2 .. " playtime rewards")
    else
        wb("The server refused the playtime rewards")
    end
end
local function fn882(hO)
    for i, v in ipairs(wk()) do
        if v.Name == hO then
            return v
        end
    end
    return nil
end
local function fn891()
    local B5 = wv()
    local B5_3
    if #B5 == 0 then
        wb("The food list is not available")
        return
    end
    local B6 = we("Trainning_Item_Unlocked")
    local B6_1
    local targets = wW.targets
    if next(targets) ~= nil then
        local B8_1 = false
        for k in pairs(targets) do
            local B7_1 = tonumber(k) or 0
            if B7_1 > B6 then
                B8_1 = true
                break
            end
        end
        if not B8_1 then
            wb("Every selected food is owned")
            return
        end
    end
    local B7_2 = nil
    for i, v in ipairs(B5) do
        if v.Index == B6 + 1 and v.Cost >= 0 then
            B7_2 = v
            break
        end
    end
    if not B7_2 then
        wb("Every food is already unlocked")
        return
    end
    local B5_2 = we("Cash")
    if B5_2 < B7_2.Cost then
        wb(string.format("%s costs %s cash, %s now", B7_2.Name, wt(B7_2.Cost), wt(B5_2)))
        return
    end
    B5_3, B6_1 = vH("StatsChangeEvents.FoodPurchase", B7_2.Index)
    local B8_2 = not B5_3 or type(B6_1) ~= "table"
    if B8_2 then
        wb("The server refused " .. B7_2.Name)
        return
    end
    task.wait(0.3)
    if we("Trainning_Item_Unlocked") >= B7_2.Index then
        wq("StatsChangeEvents.FoodEquip", B7_2.Index)
        wD("Bought and equipped " .. B7_2.Name)
        wb("Bought " .. B7_2.Name)
    else
        wb("Could not buy " .. B7_2.Name)
    end
end
local function fn964()
    local EK = wz()
    if EK < 1 then
        wb("No spins left")
        return
    end
    local EL = wl.reward or vX()
    if not EL then
        wb("The spin reward list is not available")
        return
    end
    if not wq("Events.Spin", EL) then
        wb("The spin remote is not available")
        return
    end
    task.wait(1)
    local EL_1 = wz()
    if EL_1 < EK then
        wb(string.format("Spun for %s, %d left", EL, EL_1))
    else
        wb("The server refused the spin")
    end
end
local function fn968(h8)
    if h8 then
        wf(wB, v1)
    else
        wd(wB)
    end
end
local function fn983(eU)
    local Bc = tonumber(eU) or 0.15
    v0.interval = math.max(Bc, 0.05)
end
local function fn999(d7)
    d7.stopped = true
    local AK = d7.generation or 0
    d7.generation = AK + 1
end
local function fn1004(a3)
    local x8 = tonumber(a3) or 0
    local x9 = x8
    local x8_1 = 1
    local ya = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc", "Ud" }
    while x9 >= 1000 and x8_1 < 13 do
        x9 = x9 / 1000
        x8_1 += 1
    end
    if x8_1 == 1 then
        return string.format("%d", x9)
    end
    return string.format("%.2f%s", x9, ya[x8_1])
end
local function fn1012()
    local Dw = if not vR("TryPurchaseHatch", "RemoteFunction") then 1 else 0
    if Dw == 1 then
        wb("The egg remote is not available")
        return
    end
    local Do = ws(wB.egg)
    if not Do then
        wb("Pick an egg to hatch first")
        return
    end
    local max = math.max
    local Dp_2
    local floor = math.floor
    local Dr = tonumber(wB.amount) or 1
    local Dr_2
    local Dq_1 = max(floor(Dr), 1)
    local Dp_1 = we("Cash")
    local Dr_1 = Do.Price * Dq_1
    if Dp_1 < Dr_1 then
        wb(string.format("%s x%d costs %s cash, %s now", Do.Name, Dq_1, wt(Dr_1), wt(Dp_1)))
        return
    end
    Dp_2, Dr_2 = vH("TryPurchaseHatch", Do.Name, Dq_1)
    local Ds = not Dp_2 or type(Dr_2) ~= "table"
    if Ds then
        wb("The server refused " .. Do.Name)
        return
    end
    if Dr_2.Message then
        wb(Do.Name .. ": " .. tostring(Dr_2.Message))
        return
    end
    if Dr_2.RewardedPets then
        local Dp_3 = type(Dr_2.RewardedPets) == "table" and #Dr_2.RewardedPets
        local Dr_3 = Dp_3 or Dq_1
        local format = string.format
        local Ds_1 = Dr_3 == 1 and "" or "s"
        wb(format("Hatched %d pet%s from %s", Dr_3, Ds_1, Do.Name))
        return
    end
    wb("Hatched " .. Do.Name)
end
local function fn1015()
    return CoreGui
end
local function fn1027()
    local CQ_1
    local CP_3
    local CM_1
    local CL_1
    CL_1, CM_1 = vH("GetPetState")
    local CN = not CL_1 or type(CM_1) ~= "table" or type(CM_1.inventory) ~= "table"
    if CN then
        wb("The pet inventory is not available")
        return
    end
    local CL_2 = tonumber(CM_1.maxEquip) or 3
    local CN_1 = {}
    for k, v in pairs(CM_1.inventory) do
        if type(v) == "table" then
            local insert = table.insert
            local CM_2 = v.name or "Pet"
            insert(CN_1, { Uid = k, Name = tostring(CM_2), Equipped = v.equipped == true, Multiplier = wa(v.name) })
        end
    end
    if #CN_1 == 0 then
        wb("You do not own any pets yet")
        return
    end
    table.sort(CN_1, function(hq, hr)
        if hq.Multiplier == hr.Multiplier then
            return hq.Name < hr.Name
        end
        return hq.Multiplier > hr.Multiplier
    end)
    local CL_4 = {}
    local CM_3 = math.min(CL_2, #CN_1)
    local C0 = 1
    while C0 <= CM_3 do
        local C1 = C0
        CL_4[CN_1[C1].Uid] = true
        C0 += 1
    end
    local CM_4 = 0
    for i, v in ipairs(CN_1) do
        if v.Equipped and not CL_4[v.Uid] then
            if vH("ToggleEquipPet", v.Uid, "") then
                CM_4 += 1
                task.wait(0.1)
            end
        end
    end
    for i, v in ipairs(CN_1) do
        if CL_4[v.Uid] and not v.Equipped then
            CP_3, CQ_1 = vH("ToggleEquipPet", v.Uid, v.Name)
            local CR = CP_3 and type(CQ_1) == "table" and CQ_1.Success
            if CR then
                CM_4 += 1
                task.wait(0.1)
            end
        end
    end
    if CM_4 > 0 then
        wD("Equipped your best " .. math.min(CL_2, #CN_1) .. " pets")
    end
    wb(string.format("Best pet %s x%s", CN_1[1].Name, wt(CN_1[1].Multiplier)))
end
local function fn1047()
    return math.ceil(5000 * 2.8 ^ wK("Rebirths"))
end
local function fn1051(i1)
    if i1 then
        wf(wp, vU)
    else
        wd(wp)
    end
end
local function fn1052()
    local Spins = vK().Spins
    if #Spins == 0 then
        return nil
    end
    local Ev = 0
    for i, v in ipairs(Spins) do
        Ev += v.Rarity
    end
    if Ev <= 0 then
        return Spins[math.random(#Spins)].Key
    end
    local Ew = math.random() * Ev
    local Ev_1 = 0
    for i, v in ipairs(Spins) do
        Ev_1 += v.Rarity
        if Ew <= Ev_1 then
            return v.Key
        end
    end
    return Spins[#Spins].Key
end
local function fn1085(gV)
    if gV then
        wf(wQ, wy)
    else
        wd(wQ)
    end
end
local function fn1087(g_, g0)
    wQ.targets = wM(g_, g0)
end
local function fn1091(X)
    return type(X) == "function"
end
local function fn1109()
    local Cl = wG()
    local Cl_2
    if #Cl == 0 then
        wb("The fart list is not available")
        return
    end
    local Cm = we("Fart_Unlocked")
    local Cm_1
    local targets = wQ.targets
    if next(targets) ~= nil then
        local Co_1 = false
        for i, v in ipairs(Cl) do
            if targets[v.Name] and v.Index > Cm then
                Co_1 = true
                break
            end
        end
        if not Co_1 then
            wb("Every selected fart power is owned")
            return
        end
    end
    local Cn_1 = Cl[Cm + 1]
    if not Cn_1 then
        wb("Every fart power is already owned")
        return
    end
    local Cl_1 = we("Cash")
    if Cl_1 < Cn_1.Cost then
        wb(string.format("%s costs %s cash, %s now", Cn_1.Name, wt(Cn_1.Cost), wt(Cl_1)))
        return
    end
    Cl_2, Cm_1 = vH("StatsChangeEvents.FartPurchase", Cn_1.Entry)
    local Co_2 = not Cl_2 or type(Cm_1) ~= "table"
    if Co_2 then
        wb("The server refused " .. Cn_1.Name)
        return
    end
    task.wait(0.3)
    local Cz = if we("Fart_Unlocked") >= Cn_1.Index then 1 else 0
    if Cz == 1 then
        wD("Bought " .. Cn_1.Name)
        wb("Bought " .. Cn_1.Name)
    else
        wb("Could not buy " .. Cn_1.Name)
    end
end
local function fn1139()
    local A6 = if not vR("DoorEvents.RequestDoorDamage", "RemoteFunction") then 1 else 0
    if A6 == 1 then
        wb("The door remote is not available")
        return
    end
    local AZ = wT()
    if State.DoorIndex < 1 or State.DoorIndex > AZ then
        State.DoorIndex = 1
    end
    local A__1 = State.DoorIndex
    local A0 = v8(A__1)
    if A0 and A0.success then
        State.DoorMisses = 0
        if A0.doorDestroyed then
            State.DoorIndex = A__1 + 1
            if State.DoorIndex > AZ then
                State.DoorIndex = 1
                wb("Cleared door " .. A__1 .. ", starting the run again")
            else
                wb("Broke door " .. A__1 .. "/" .. AZ)
            end
        else
            local A1_1 = tonumber(A0.healthLeft)
            local format = string.format
            local A2 = A1_1 and wt(A1_1)
            local A1_2 = A2 or "some"
            wb(format("Door %d/%d, %s health left", A__1, AZ, A1_2))
        end
        return
    end
    State.DoorMisses = State.DoorMisses + 1
    if State.DoorMisses >= 6 then
        State.DoorMisses = 0
        wb("Looking for the current door")
        if not wO() then
            wb("No door accepted damage, waiting")
        end
    end
end
local function fn1142()
    local zh = v6()
    local DoorCounts = vK().DoorCounts
    return zh and DoorCounts[zh] or 50
end
local function fn1152(fJ)
    vQ.stand = fJ == true
end
local function fn1177()
    local z2 = {}
    local TrainningArea = wS:FindFirstChild("TrainningArea")
    if not TrainningArea then
        return z2
    end
    for i, child in ipairs(TrainningArea:GetChildren()) do
        local Plate = child:FindFirstChild("Plate")
        local z4 = Plate and Plate:IsA("BasePart")
        if z4 then
            table.insert(z2, { Name = child.Name, Plate = Plate })
        end
    end
    table.sort(z2, function(dn, dp)
        return dn.Name < dp.Name
    end)
    return z2
end
local function fn1178(i6)
    local Em = tonumber(i6) or 30
    wp.interval = math.max(Em, 5)
end
local function fn1181(gs)
    if gs then
        wf(wW, vS)
    else
        wd(wW)
    end
end
local function fn1196()
    local DayReward = LocalPlayer:FindFirstChild("DayReward")
    local LastClaimTime = LocalPlayer:FindFirstChild("LastClaimTime")
    if not DayReward or not LastClaimTime then
        return nil
    end
    local D8_1 = tonumber(DayReward.Value) or 1
    local D6_1 = (tonumber(LastClaimTime.Value))
    local Ed = if D6_1 then 1 else 0
    local Eb = 497 * Ed + 3254 * (1 - Ed)
    local Ec = 2287 * Ed + 1982 * (1 - Ed)
    if not ((Eb * 2762 + Ec * 1010 + Eb * Ec) % 16777213 == 4819223) then
        D6_1 = 0
    end
    return D8_1, D6_1
end
local function fn1219()
    local Areas = vK().Areas
    local zf = Areas[we("Equipped_Area")] or Areas[1]
    return zf
end
local function fn1241(il)
    local DJ = tonumber(il) or 2
    wB.interval = math.max(DJ, 0.5)
end
local function fn1247()
    local zQ_1
    local zP_1
    zP_1, zQ_1 = { wo }, {}
    for i, v in ipairs(vK().Spins) do
        local Amount = v.Amount
        local Reward = v.Reward
        local zU = type(Amount) == "number" and wt(Amount)
        local zV = zU or tostring(Amount)
        local zR_1 = string.format("%s +%s", Reward, zV)
        table.insert(zP_1, zR_1)
        zQ_1[zR_1] = v.Key
    end
    return zP_1, zQ_1
end
local function fn1254(eO)
    if eO then
        State.DoorMisses = 0
        wf(v0, wR)
    else
        wd(v0)
    end
end
local function fn1269()
    gethui = wU
end
local function fn1275()
    local BZ_1
    local BX = vJ()
    local BY = we("FartPower")
    local BY_1
    if BY < BX then
        wb(string.format("Rebirth at %s fart power, %s now", wt(BX), wt(BY)))
        return
    end
    local BX_1 = wK("Rebirths")
    BY_1, BZ_1 = vH("StatsChangeEvents.Rebirth")
    local B_ = not BY_1 or type(BZ_1) ~= "table" or BZ_1.success ~= true
    if B_ then
        wb("The server refused the rebirth")
        return
    end
    task.wait(0.5)
    local BY_2 = wK("Rebirths")
    if BY_2 > BX_1 then
        wD("Rebirthed, now at " .. BY_2)
        wb("Rebirthed, now at " .. BY_2)
    end
end
local function fn1284(f6)
    local B3 = tonumber(f6) or 5
    vL.interval = math.max(B3, 1)
end
vG = nil
vH = nil
vI = nil
vJ = nil
vK = nil
vL = nil
vM = nil
vN = nil
LocalPlayer = nil
vP = nil
vQ = nil
vR = nil
vS = nil
vT = nil
vU = nil
vV = nil
vW = nil
vX = nil
v0 = nil
v1 = nil
v3 = nil
v5 = nil
v6 = nil
v8 = nil
v9 = nil
wa = nil
wb = nil
wc = nil
wd = nil
we = nil
wf = nil
CoreGui = nil
wi = nil
wk = nil
wl = nil
wn = nil
wo = nil
wp = nil
wq = nil
local Players, vY, Workspace, v_, Lighting, v4, TeleportService, wh, wj, GuiService, HttpService
ws = nil
wt = nil
wu = nil
wv = nil
ww = nil
wy = nil
wz = nil
wB = nil
wD = nil
wE = nil
wF = nil
wG = nil
wH = nil
wK = nil
wL = nil
wM = nil
State = nil
wO = nil
wP = nil
wQ = nil
wR = nil
wS = nil
wT = nil
wU = nil
wW = nil
local VirtualUser, wA, UserInputService, wI, RunService, wV
if not game:IsLoaded() then
    game.Loaded:Wait()
end
Players, RunService, UserInputService, VirtualUser, HttpService, GuiService, CoreGui, TeleportService, Lighting, Workspace, LocalPlayer, wU = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
RunService = game:GetService("RunService")
UserInputService = game:GetService("UserInputService")
VirtualUser = game:GetService("VirtualUser")
HttpService = game:GetService("HttpService")
GuiService = game:GetService("GuiService")
CoreGui = game:GetService("CoreGui")
TeleportService = game:GetService("TeleportService")
Lighting = game:GetService("Lighting")
Workspace = game:GetService("Workspace")
LocalPlayer = Players.LocalPlayer
local wY = "OuroborosFartBreakDoors"
local wY_1
wU = fn1015
if getgenv then
    getgenv().gethui = wU
end
wu, vG, wS, State, v_, v4, vW, wD, wb, vR, wq, vH, we, wK, v3, wV, wt, vV = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
pcall(fn1269)
local function w0(t)
    local xm
    local xk
    local xl
    xk = nil
    xl = nil
    xm = nil
    local xn = t ~= ""
    local xo = type(t) == "string" and xn
    assert(xo, "A namespace is required")
    assert(type(getgenv) == "function", "getgenv is unavailable")
    xk = getgenv()
    assert(type(xk) == "table", "getgenv did not return a table")
    local xn_1 = xk[t]
    if xn_1 ~= nil then
        local xo_1 = type(xn_1) == "table" and type(xn_1.Unload) == "function"
        assert(xo_1, "Namespace is occupied")
        xn_1.Unload()
        assert(xk[t] == nil, "Previous instance did not release its namespace")
    end
    xl = {}
    xm = { State = {}, Unloaded = false }
    xm.Track = function(z)
        assert(type(z) == "function", "Cleanup must be callable")
        if xm.Unloaded then
            z()
        else
            table.insert(xl, z)
        end
        return z
    end
    xm.Unload = function()
        local xd_1
        local xc_1
        if xm.Unloaded then
            return
        end
        xm.Unloaded = true
        local xa = {}
        local xh = #xl
        local xg = -1
        while false and xh <= 1 or true and xh >= 1 do
            local xi = xh
            local xb_1 = table.remove(xl, xi)
            xc_1, xd_1 = pcall(xb_1)
            if not xc_1 then
                table.insert(xa, tostring(xd_1))
            end
            xh += xg
        end
        table.clear(xm.State)
        if #xa > 0 then
            error("Cleanup incomplete: " .. table.concat(xa, "; "), 0)
        end
        if xk[t] == xm then
            xk[t] = nil
        end
    end
    xk[t] = xm
    return xm
end
v_ = function(M, N)
    local xr = type(M) == "table" and type(M.Track) == "function"
    assert(xr, "FeatureAPI required")
    local xr_1 = type(N) == "table" and type(N.OnUnload) == "function"
    assert(xr_1, "UI library required")
    assert(type(N.Unload) == "function", "UI unload required")
    M.Track(function()
        if not N.Unloaded then
            N:Unload()
        end
    end)
    N:OnUnload(function()
        M.Unload()
    end)
end
if ((wD or wV) and (State and v3) or (not wV or not wV) and (not wV and State)) and (not wD and not wD or (wV or State) or (not v3 or wD or not v3 and not wD)) and not (((wD or wV) and (State and v3) or (not wV or not wV) and (not wV and State)) and (not wD and not wD or (wV or State) or (not v3 or wD or not v3 and not wD))) then
    wu(w0)
else
    wu = w0(wY)
end
v4 = fn1091
vW = fn744
vG = fn336(ReplicatedStorage)
wS = fn336(Workspace)
State = wu.State
State.Notifications = {}
State.Status = "Idle"
State.Catalog = nil
State.DoorIndex = 1
State.DoorMisses = 0
wD = fn754
wb = fn409
vR = fn497
wq = function(at, ...)
    local xI
    local xH
    xH = nil
    xI = nil
    xI = vR(at, "RemoteEvent")
    if not xI then
        return false
    end
    xH = table.pack(...)
    return (pcall(function()
        xI:FireServer(table.unpack(xH, 1, xH.n))
    end))
end
vH = function(aA, ...)
    local xO
    local xN
    xN = nil
    xO = nil
    xO = vR(aA, "RemoteFunction")
    if not xO then
        return false, "remote unavailable"
    end
    xN = table.pack(...)
    local xP = table.pack(pcall(function()
        return xO:InvokeServer(table.unpack(xN, 1, xN.n))
    end))
    if not xP[1] then
        return false, "remote rejected"
    end
    return true, table.unpack(xP, 2, xP.n)
end
we = fn88
wK = fn434
v3 = fn603
wV = fn231
wt = fn1004
vV = fn178
wL = nil
wL = false
task.spawn(worker)
local w2 = os.clock() + 15
while true do
    local wX = not wL and os.clock() < w2
    if wX then
        task.wait(0.05)
        continue
    end
    break
end
vP, wo, v0, vQ, vL, wW, wQ, wH, wB, ww, wp, wl, vK, wG, wv, wk, v6, wT, wh, wI, vY, wj, wn, wA, v9, wM, wf, wd, v8, wO, wR, vN, wE, vM, vI, vJ, wP, vS, wy, wa, v5, ws, v1, wF, vT, wi, vU, wz, vX, wc, wY_1 = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
vP = { Farts = {}, Foods = {}, Eggs = {}, Areas = {}, DoorCounts = {}, Spins = {}, Playtime = {} }
vK = fn489
wG = fn568
wv = fn283
wk = fn314
v6 = fn1219
wT = fn1142
wh = fn365
wI = fn66
vY = fn298
wo = "Random"
wj = fn1247
wn = fn1177
if vJ and not wP and false or false and not vJ and (not vJ or not vJ) or not (vJ and not wP and false or false and not vJ and (not vJ or not vJ)) then
    wA = fn199
    v9 = fn697
    wM = fn131
else
    wM = fn199
    wA = fn697
    v9 = fn131
end
v0 = { interval = 0.15 }
vQ = { interval = 1, plate = nil, stand = true }
if (not wY_1 and wY_1 or (wA or not wY_1)) and (wY_1 and wY_1 or (wY_1 or wA)) or not ((not wY_1 and wY_1 or (wA or not wY_1)) and (wY_1 and wY_1 or (wY_1 or wA))) then
    vL = { interval = 5 }
else
    wA = { interval = 5 }
end
wW = { interval = 3, targets = {} }
wQ = { interval = 3, targets = {} }
wH = { interval = 10 }
wB = { interval = 2, egg = nil, amount = 1 }
ww = { interval = 15 }
wp = { interval = 30 }
wl = { interval = 1.5, reward = nil }
wf = function(dV, dW)
    local generation
    local AI = dV.generation or 0
    dV.generation = AI + 1
    dV.stopped = false
    generation = dV.generation
    task.spawn(function()
        local AF_1
        while true do
            local AE = vW() and not dV.stopped and dV.generation == generation
            local AE_1
            if AE then
                AE_1, AF_1 = pcall(dW)
                if not AE_1 then
                    warn("[Ouroboros] loop error: " .. tostring(AF_1))
                end
                local AE_2 = not vW() or dV.stopped or dV.generation ~= generation
                if AE_2 then
                    break
                end
                task.wait(dV.interval)
                continue
            end
            break
        end
    end)
end
wd = fn999
wu.Track(fn756)
v8 = fn560
wO = fn490
wR = fn1139
v0.SetEnabled = fn1254
v0.SetDelay = fn983
vN = function(eX)
    if v4(fireproximityprompt) then
        if pcall(fireproximityprompt, eX) then
            return true
        end
        return (pcall(function()
            eX:InputHoldBegin()
            local Bg = tonumber(eX.HoldDuration) or 0
            task.wait(math.max(Bg, 0) + 0.15)
            eX:InputHoldEnd()
        end))
    end
    return (pcall(function()
        eX:InputHoldBegin()
        local Bg = tonumber(eX.HoldDuration) or 0
        task.wait(math.max(Bg, 0) + 0.15)
        eX:InputHoldEnd()
    end))
end
wE = fn579
vM = function(e9)
    local BA = v3()
    if not BA then
        return false
    elseif (BA.Position - e9.Position).Magnitude <= 8 then
        return true
    else
        local BB = pcall(function()
            BA.CFrame = CFrame.new(e9.Position + Vector3.new(0, 4, 0))
            BA.AssemblyLinearVelocity = Vector3.zero
        end)
        if not BB then
            return false
        end
        local BB_1 = os.clock() + 4
        while true do
            local BC = vW() and os.clock() < BB_1
            if BC then
                task.wait(0.15)
                local BC_1 = wV()
                if BC_1 and BC_1.FloorMaterial ~= Enum.Material.Air then
                    return true
                end
                continue
            end
            break
        end
        return false
    end
end
vI = fn374
vQ.SetEnabled = fn563
vQ.SetPlate = fn51
vQ.SetStand = fn1152
vJ = fn1047
wP = fn1275
vL.SetEnabled = fn408
vL.SetDelay = fn1284
vS = fn891
wW.SetEnabled = fn1181
wW.SetTargets = fn57
wy = fn1109
wQ.SetEnabled = fn1085
wQ.SetTargets = fn1087
wa = fn212
v5 = fn1027
wH.SetEnabled = fn405
wH.SetDelay = fn321
ws = fn882
v1 = fn1012
wB.SetEnabled = fn968
wB.SetEgg = fn204
wB.SetAmount = fn617
wB.SetDelay = fn1241
wF = fn427
vT = fn872
ww.SetEnabled = fn35
ww.SetDelay = fn214
wi = fn1196
vU = fn65
wp.SetEnabled = fn1051
wp.SetDelay = fn1178
wz = fn657
vX = fn1052
wc = fn964
wl.SetEnabled = fn50
wl.SetReward = fn244
wl.SetDelay = fn250
local function wY_2()
    local JP
    local JJ
    JJ = nil
    JP = nil
    local ThemeManager, Options, JE, JF, JG, JH, Library, Toggles, JL, JM, JO, JQ, SaveManager, JS, JT, JU, JV, JW, JX
    JE = "+1 Fart to Break Doors"
    JG = "https://rscripts.net/@Ouroboros"
    JW = "https://ouroboros-hub-rbx.web.app/"
    Library = __BY_Library
    ThemeManager = __BY_ThemeManager
    SaveManager = __BY_SaveManager
    Toggles = Library.Toggles
    Options = Library.Options
    v_(wu, Library)
    JS, JL = wh()
    JT, JM = wI()
    JU, JO = vY()
    JV = wA()
    JH, JX = wj()
    JQ = { "1x", "3x" }
    JJ = function(j7, j8)
        local E1 = v4(setclipboard) and setclipboard
        local E2 = E1
        if not E2 then
            local E1_1 = v4(toclipboard) and toclipboard
            E2 = E1_1 or nil
        end
        local E1_2 = E2
        if not E1_2 then
            Library:Notify("剪贴板不可用")
            return
        end
        local E2_1 = pcall(E1_2, j7)
        if E2_1 then
            Library:Notify(j8)
        else
            Library:Notify("复制失败")
        end
    end
    local Window = Library:CreateWindow({
        Title = "Ouroboros",
        Font = Enum.Font.BuilderSans,
        Footer = { { Text = JP, Copyable = true }, "|", JE, "|", "v0.1" },
        Icon = 78539693571783,
        NotifySide = "Right",
        ShowCustomCursor = false,
        CornerRadius = 0,
        SidebarCompacted = true,
        TabSwipeFrom = "bottom",
        Animations = { TabSwitch = true }
    })
    Window:SetGlow(false)
    JF = {
        Info = Window:AddTab("信息", "info"),
        Main = Window:AddTab("主页", "gamepad-2"),
        Player = Window:AddTab("玩家", "person-standing"),
        Settings = Window:AddTab("设置", "settings")
    }
    local function JZ_1()
        local Fh
        Fh = nil
        local Label
        local DoorsGroup = JF.Main:AddLeftGroupbox("门", "door-open")
        Label = DoorsGroup:AddLabel(State.Status, true)
        DoorsGroup:AddDivider()
        DoorsGroup:AddToggle("AutoDoors", {
            Text = "自动破坏门",
            Default = false,
            Tooltip = "发送  门伤害远程为  门  服务器预期下一个, 所以你做不有到行走  等级.",
            Callback = function(kx)
                v0.SetEnabled(kx)
            end
        })
        DoorsGroup:AddSlider("DoorDelay", {
            Text = "击中延迟",
            Default = 0.15,
            Min = 0.05,
            Max = 2,
            Rounding = 2,
            Suffix = "s",
            Tooltip = " 服务器仅接受一击中每个一半秒, 额外调用是直接已拒绝.",
            Callback = function(kB)
                v0.SetDelay(kB)
            end
        })
        local TrainingGroup = JF.Main:AddLeftGroupbox("训练", "dumbbell")
        TrainingGroup:AddToggle("AutoTrain", {
            Text = "自动训练",
            Default = false,
            Tooltip = "触发  盘子提示和重启它每当训练停止.",
            Callback = function(kE)
                vQ.SetEnabled(kE)
            end
        })
        local Fk = JV[1] or ""
        TrainingGroup:AddDropdown("TrainPlate", {
            Text = "训练盘子",
            Values = JV,
            Default = Fk,
            Multi = false,
            AllowNull = true,
            Tooltip = "离开这空到使用  第一盘子没人是站立开启.",
            Callback = function(kJ)
                vQ.SetPlate(kJ)
            end
        })
        TrainingGroup:AddToggle("TrainStand", {
            Text = "站立开启盘子",
            Default = true,
            Tooltip = "移动你到  盘子,  提示仅开火当你是在内它的范围.",
            Callback = function(kL)
                vQ.SetStand(kL)
            end
        })
        local RewardsGroup = JF.Main:AddLeftGroupbox("奖励", "gift")
        RewardsGroup:AddToggle("AutoPlaytime", {
            Text = "自动领取奖励",
            Default = false,
            Tooltip = "领取每个游玩时长奖励作为很快作为它的计时器完成.",
            Callback = function(kO)
                ww.SetEnabled(kO)
            end
        })
        RewardsGroup:AddSlider("PlaytimeDelay", {
            Text = "奖励检查延迟",
            Default = 15,
            Min = 1,
            Max = 120,
            Rounding = 0,
            Suffix = "s",
            Callback = function(kS)
                ww.SetDelay(kS)
            end
        })
        RewardsGroup:AddToggle("AutoDaily", {
            Text = "自动领取每日奖励",
            Default = false,
            Tooltip = "领取  每日奖励一次  二十四小时冷却是超过.",
            Callback = function(kU)
                wp.SetEnabled(kU)
            end
        })
        RewardsGroup:AddDivider("旋转转盘")
        RewardsGroup:AddToggle("AutoSpin", {
            Text = "自动旋转转盘",
            Default = false,
            Tooltip = "花费你的旋转一在  时间,  奖励是已选开启  客户端.",
            Callback = function(kY)
                wl.SetEnabled(kY)
            end
        })
        RewardsGroup:AddDropdown("SpinReward", {
            Text = "旋转奖励",
            Values = JH,
            Default = JH[1],
            Multi = false,
            AllowNull = false,
            Tooltip = "随机抽取  相同概率  游戏使用,  指定奖励询问  服务器为那一每个时间.",
            Callback = function(k2)
                wl.SetReward(k2, JX)
            end
        })
        RewardsGroup:AddSlider("SpinDelay", {
            Text = "旋转延迟",
            Default = 1.5,
            Min = 0.5,
            Max = 15,
            Rounding = 1,
            Suffix = "s",
            Callback = function(k6)
                wl.SetDelay(k6)
            end
        })
        local ProgressGroup = JF.Main:AddRightGroupbox("进度", "trending-up")
        ProgressGroup:AddToggle("AutoRebirth", {
            Text = "自动重生",
            Default = false,
            Tooltip = "重生作为很快作为你的放屁力量达到  要求.",
            Callback = function(k9)
                vL.SetEnabled(k9)
            end
        })
        ProgressGroup:AddSlider("RebirthDelay", {
            Text = "重生检查延迟",
            Default = 5,
            Min = 1,
            Max = 60,
            Rounding = 0,
            Suffix = "s",
            Callback = function(ld)
                vL.SetDelay(ld)
            end
        })
        local ShopsGroup = JF.Main:AddRightGroupbox("商店", "shopping-cart")
        ShopsGroup:AddToggle("AutoFood", {
            Text = "自动购买食物",
            Default = false,
            Tooltip = "购买  下一个食物在  列表和装备它, 食物解锁在订单.",
            Callback = function(lg)
                wW.SetEnabled(lg)
            end
        })
        ShopsGroup:AddDropdown("FoodTargets", {
            Text = "食物",
            Values = JT,
            Default = {},
            Multi = true,
            AllowNull = true,
            Tooltip = "购买中停止一次每个已勾选食物是已拥有, 离开一切未勾选到保留购买中.",
            Callback = function(ll)
                wW.SetTargets(ll, JM)
            end
        })
        ShopsGroup:AddDivider("放屁力量")
        ShopsGroup:AddToggle("AutoFarts", {
            Text = "自动购买放屁力量",
            Default = false,
            Tooltip = "购买  下一个放屁力量当你罐买得起它,  服务器装备它为你.",
            Callback = function(lp)
                wQ.SetEnabled(lp)
            end
        })
        ShopsGroup:AddDropdown("FartTargets", {
            Text = "放屁力量",
            Values = JS,
            Default = {},
            Multi = true,
            AllowNull = true,
            Tooltip = "购买中停止一次每个已勾选放屁力量是已拥有, 更便宜个是仍已购买第一因为他们解锁在订单.",
            Callback = function(lu)
                wQ.SetTargets(lu, JL)
            end
        })
        local PetsGroup = JF.Main:AddRightGroupbox("宠物", "paw-print")
        PetsGroup:AddToggle("AutoEquipPets", {
            Text = "自动装备最佳宠物",
            Default = false,
            Tooltip = "保留你的最高倍率宠物已装备上到你的槽位上限.",
            Callback = function(lz)
                wH.SetEnabled(lz)
            end
        })
        PetsGroup:AddSlider("PetDelay", {
            Text = "装备检查延迟",
            Default = 10,
            Min = 1,
            Max = 120,
            Rounding = 0,
            Suffix = "s",
            Callback = function(lD)
                wH.SetDelay(lD)
            end
        })
        PetsGroup:AddDivider("蛋")
        PetsGroup:AddToggle("AutoEggs", {
            Text = "自动购买蛋",
            Default = false,
            Tooltip = "孵化  已选蛋每当你罐买得起它.",
            Callback = function(lF)
                wB.SetEnabled(lF)
            end
        })
        local Fk_1 = JU[1]
        local Fo = if Fk_1 then 1 else 0
        local Fm = 1228 * Fo + 2451 * (1 - Fo)
        local Fn = 2884 * Fo + 1119 * (1 - Fo)
        if not ((Fm * 1569 + Fn * 454 + Fm * Fn) % 16777213 == 6777620) then
            Fk_1 = ""
        end
        PetsGroup:AddDropdown("EggChoice", {
            Text = "蛋",
            Values = JU,
            Default = Fk_1,
            Multi = false,
            AllowNull = true,
            Tooltip = "蛋外部你的已解锁世界是已拒绝通过  服务器.",
            Callback = function(lK)
                wB.SetEgg(lK, JO)
            end
        })
        PetsGroup:AddDropdown("EggAmount", {
            Text = "数量",
            Values = JQ,
            Default = JQ[1],
            Multi = false,
            AllowNull = false,
            Tooltip = "三在  时间需要  三倍孵化游戏通行证, 否则  服务器拒绝它.",
            Callback = function(lP)
                wB.SetAmount(lP)
            end
        })
        PetsGroup:AddSlider("EggDelay", {
            Text = "孵化延迟",
            Default = 2,
            Min = 0.5,
            Max = 30,
            Rounding = 1,
            Suffix = "s",
            Callback = function(lR)
                wB.SetDelay(lR)
            end
        })
        Fh = task.spawn(function()
            while not Library.Unloaded do
                pcall(function()
                    local l6 = string.format("Cash %s  |  Power %s  |  Rebirths %d  |  Doors %d", wt(we("Cash")), wt(we("FartPower")), wK("Rebirths"), we("Doorbroken"))
                    Label:SetText(l6 .. "  |  " .. tostring(State.Status))
                end)
                local Fc = false
                repeat
                    local E8
                    if State.Notifications and #State.Notifications > 0 then
                        E8 = table.remove(State.Notifications, 1)
                        pcall(function()
                            Library:Notify(E8.text, E8.time)
                        end)
                    else
                        Fc = true
                    end
                until Fc
                task.wait(0.3)
            end
        end)
        wu.Track(function()
            local Fg = if coroutine.status(Fh) ~= "dead" then 1 else 0
            if Fg == 1 then
                pcall(task.cancel, Fh)
            end
        end)
    end
    JZ_1()
    local function JY_1()
        local FN
        local FF
        local FD
        local FM
        FD = nil
        FF = nil
        FM = nil
        FN = nil
        local FB, FC, Label, FG, FH, FI, FJ, Label3, Label2
        FD = function(mk)
            return (tostring(mk):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"):gsub("'", "&apos;"))
        end
        FN = function(mm, mn)
            return string.format('<font color="%s">%s</font>', mn, FD(mm))
        end
        FH = function(mq, mr, ms)
            return string.format("<b>%s</b> %s %s", mq, FN("-", "#5a6070"), FN(mr, ms))
        end
        FB = "#7fd47f"
        FJ = "#e8a34d"
        local FO = "#8b93a3"
        local FP = {}
        local FQ = "#6ec1ff"
        local FW = if not vR("DoorEvents.RequestDoorDamage", "RemoteFunction") then 1 else 0
        if FW == 1 then
            table.insert(FP, "doors")
        end
        if not vR("StatsChangeEvents.Rebirth", "RemoteFunction") then
            table.insert(FP, "rebirths")
        end
        if not vR("StatsChangeEvents.FoodPurchase", "RemoteFunction") then
            table.insert(FP, "food")
        end
        if not vR("StatsChangeEvents.FartPurchase", "RemoteFunction") then
            table.insert(FP, "fart powers")
        end
        if not vR("TryPurchaseHatch", "RemoteFunction") then
            table.insert(FP, "eggs")
        end
        if not vR("ToggleEquipPet", "RemoteFunction") then
            table.insert(FP, "pets")
        end
        if not v4(fireproximityprompt) then
            table.insert(FP, "training")
        end
        local FR = #FP == 0 and "ready"
        local FS = FR or "limited: " .. table.concat(FP, ", ")
        FI = "Unknown"
        pcall(function()
            local Fq_1
            local Fp_1
            if v4(identifyexecutor) then
                Fq_1, Fp_1 = identifyexecutor()
                local Fr = Fq_1 ~= ""
                local Fs = type(Fq_1) == "string" and Fr
                if Fs then
                    local Fr_1 = type(Fp_1) == "string" and Fp_1 ~= "" and Fq_1 .. " " .. Fp_1
                    FI = Fr_1 or Fq_1
                end
            end
        end)
        FM = os.clock()
        FG = function()
            local Fu = math.floor(os.clock() - FM)
            if Fu < 60 then
                return Fu .. "s"
            elseif Fu < 3600 then
                return string.format("%dm %ds", Fu // 60, Fu % 60)
            else
                return string.format("%dh %dm", Fu // 3600, Fu % 3600 // 60)
            end
        end
        local UserGroup = JF.Info:AddLeftGroupbox("用户", "circle-user")
        UserGroup:AddPlayerInfo("InfoUserCard", { Player = LocalPlayer, Title = "用户", HeaderIcon = "user", Collapsible = false })
        UserGroup:AddLabel(FH("用户", LocalPlayer.DisplayName .. " @" .. LocalPlayer.Name, FB), true)
        UserGroup:AddLabel(FH("用户ID", tostring(LocalPlayer.UserId), FQ), true)
        UserGroup:AddLabel(FH("执行器", FI .. "  " .. FS, FB), true)
        UserGroup:AddDivider()
        Label3 = UserGroup:AddLabel(FH("会话", FG(), FJ), true)
        UserGroup:AddDivider()
        UserGroup:AddButton({
            Text = "复制用户名",
            Func = function()
                JJ(LocalPlayer.Name, "Copied username")
            end
        })
        UserGroup:AddButton({
            Text = "复制资料链接",
            Func = function()
                JJ("https://www.roblox.com/users/" .. tostring(LocalPlayer.UserId) .. "/profile", "Copied profile link")
            end
        })
        local SessionGroup = JF.Info:AddRightGroupbox("会话", "signal")
        SessionGroup:AddLabel(FH("游戏", JE, FQ), true)
        Label2 = SessionGroup:AddLabel(FH("玩家", "0/0", FB), true)
        FC = tostring(game.JobId)
        local FQ_1 = #FC > 18 and string.sub(FC, 1, 18) .. "..."
        local FR_2 = FQ_1
        local FZ = if FR_2 then 1 else 0
        local FX = 3604 * FZ + 1947 * (1 - FZ)
        local FY = 3398 * FZ + 67 * (1 - FZ)
        if not ((FX * 3088 + FY * 1726 + FX * FY) % 16777213 == 12463279) then
            FR_2 = FC
        end
        local FQ_2 = FR_2
        SessionGroup:AddLabel(FH("Job", FQ_2, FO), true)
        Label = SessionGroup:AddLabel(FH("Ping", "0 毫秒", FJ), true)
        SessionGroup:AddDivider()
        SessionGroup:AddButton({
            Text = "重新加入地点",
            Func = function()
                TeleportService:Teleport(game.PlaceId, LocalPlayer)
            end
        })
        SessionGroup:AddButton({
            Text = "复制 Job ID",
            Func = function()
                JJ(FC, "Copied Job ID")
            end
        })
        FF = task.spawn(function()
            local Fx_1
            local Fw_1
            while true do
                task.wait(1)
                if Library.Unloaded then
                    break
                end
                Label3:SetText(FH("会话", FG(), FJ))
                Label2:SetText(FH("玩家", #Players:GetPlayers() .. "/" .. tostring(Players.MaxPlayers), FB))
                Fw_1, Fx_1 = pcall(function()
                    return math.floor(game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue())
                end)
                local Fw_2 = Fw_1 and Fx_1 .. " ms" or "n/a"
                Label:SetText(FH("Ping", Fw_2, FJ))
            end
        end)
        wu.Track(function()
            if coroutine.status(FF) ~= "dead" then
                task.cancel(FF)
            end
        end)
    end
    JY_1()
    local function JY_2()
        local nF
        local nI
        local nG
        local nH
        local MovementGroup = JF.Player:AddLeftGroupbox("移动", "footprints")
        MovementGroup:AddToggle("WalkSpeedEnabled", { Text = "移速", Default = false })
        MovementGroup:AddSlider("WalkSpeed", { Text = "移速数值", Default = 32, Min = 16, Max = 250, Rounding = 0 })
        MovementGroup:AddToggle("InfJump", { Text = "无限跳", Default = false })
        MovementGroup:AddToggle("NoClip", { Text = "穿墙", Default = false })
        MovementGroup:AddToggle("InstantProximityPrompt", { Text = "立即交互", Default = false })
        local FlyGroup = JF.Player:AddRightGroupbox("飞行", "feather")
        FlyGroup:AddToggle("Fly", { Text = "飞行", Default = false })
        FlyGroup:AddSlider("FlySpeed", { Text = "飞行速度", Default = 60, Min = 10, Max = 400, Rounding = 0 })
        nH = {}
        nI = {}
        nG = {}
        nF = {}
        local nE = {}
        local function nJ()
            for k, v in nF do
                if k.Parent then
                    k.CanCollide = v
                end
            end
            table.clear(nF)
        end
        local function nN()
            for k, v in nG do
                if k.Parent then
                    k.WalkSpeed = v
                end
            end
            table.clear(nG)
        end
        local function nR()
            for k, v in nH do
                if k.Parent then
                    k.PlatformStand = v
                end
            end
            table.clear(nH)
        end
        local function nV(nW)
            local Gn = if not nW:IsA("ProximityPrompt") then 1 else 0
            if Gn == 1 then
                return
            end
            if nI[nW] == nil then
                nI[nW] = {
                    HoldDuration = nW.HoldDuration,
                    MaxActivationDistance = nW.MaxActivationDistance,
                    RequiresLineOfSight = nW.RequiresLineOfSight
                }
            end
            nW.HoldDuration = 0
            nW.MaxActivationDistance = 50
            nW.RequiresLineOfSight = false
        end
        local function nY()
            for k, v in nI do
                if k.Parent then
                    k.HoldDuration = v.HoldDuration
                    k.MaxActivationDistance = v.MaxActivationDistance
                    k.RequiresLineOfSight = v.RequiresLineOfSight
                end
            end
            table.clear(nI)
        end
        Toggles.Fly:OnChanged(function()
            if not Toggles.Fly.Value then
                nR()
            end
        end)
        Toggles.WalkSpeedEnabled:OnChanged(function()
            if not Toggles.WalkSpeedEnabled.Value then
                nN()
            end
        end)
        Toggles.NoClip:OnChanged(function()
            if not Toggles.NoClip.Value then
                nJ()
            end
        end)
        Toggles.InstantProximityPrompt:OnChanged(function()
            if Toggles.InstantProximityPrompt.Value then
                for k, v in Workspace:QueryDescendants("ProximityPrompt") do
                    pcall(nV, v)
                end
            else
                nY()
            end
        end)
        table.insert(nE, Workspace.DescendantAdded:Connect(function(og)
            if Toggles.InstantProximityPrompt.Value then
                nV(og)
            end
        end))
        table.insert(nE, RunService.Stepped:Connect(function()
            if Library.Unloaded then
                return
            end
            local Character = LocalPlayer.Character
            if Toggles.NoClip.Value and Character then
                for k, v in Character:QueryDescendants("BasePart") do
                    if nF[v] == nil then
                        nF[v] = v.CanCollide
                    end
                    v.CanCollide = false
                end
            end
        end))
        table.insert(nE, UserInputService.JumpRequest:Connect(function()
            if Library.Unloaded then
                return
            end
            local Character = LocalPlayer.Character
            local GT = Character and Character:FindFirstChildOfClass("Humanoid")
            if Toggles.InfJump.Value and GT then
                GT:ChangeState(Enum.HumanoidStateType.Jumping)
            end
        end))
        table.insert(nE, RunService.RenderStepped:Connect(function(oF)
            if Library.Unloaded then
                return
            end
            local Character = LocalPlayer.Character
            local GZ = Character and Character:FindFirstChildOfClass("Humanoid")
            local G_ = Character
            if G_ then
                G_ = Character:FindFirstChild("HumanoidRootPart")
            end
            local GY_1 = G_
            local CurrentCamera = Workspace.CurrentCamera
            if Toggles.WalkSpeedEnabled.Value and GZ then
                if nG[GZ] == nil then
                    nG[GZ] = GZ.WalkSpeed
                end
                GZ.WalkSpeed = Options.WalkSpeed.Value
            end
            if Toggles.Fly.Value and GY_1 and GZ and CurrentCamera then
                if nH[GZ] == nil then
                    nH[GZ] = GZ.PlatformStand
                end
                GZ.PlatformStand = true
                local G__4 = Vector3.zero
                if not UserInputService:GetFocusedTextBox() then
                    if UserInputService:IsKeyDown(Enum.KeyCode.W) then
                        G__4 += CurrentCamera.CFrame.LookVector
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.S) then
                        G__4 -= CurrentCamera.CFrame.LookVector
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.A) then
                        G__4 -= CurrentCamera.CFrame.RightVector
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.D) then
                        G__4 += CurrentCamera.CFrame.RightVector
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
                        G__4 += Vector3.new(0, 1, 0)
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
                        G__4 -= Vector3.new(0, 1, 0)
                    end
                end
                GY_1.AssemblyLinearVelocity = Vector3.zero
                if G__4.Magnitude > 0 then
                    GY_1.CFrame = GY_1.CFrame + G__4.Unit * Options.FlySpeed.Value * oF
                end
            end
        end))
        wu.Track(function()
            for k, v in nE do
                v:Disconnect()
            end
            nJ()
            nN()
            nR()
            nY()
        end)
    end
    JY_2()
    local function JY_3()
        local If, Ig, Ih, Ii, Ij, Ik, Il, Im, In, Label, Ip, Iq, Ir, Is
        Ip = {}
        Ij = {}
        Ig = nil
        Ih = 0
        Ir = 0
        Il = false
        Im = os.clock()
        local MenuGroup = JF.Settings:AddLeftGroupbox("菜单", "logs")
        MenuGroup:AddToggle("AntiAfk", { Text = "防挂机", Default = true })
        Label = MenuGroup:AddLabel("AFK 触发次数: 0")
        Is = function()
            local CurrentCamera
            CurrentCamera = Workspace.CurrentCamera
            local Hk = not CurrentCamera or not v4(VirtualUser.CaptureController) or not v4(VirtualUser.ClickButton2)
            if Hk then
                return false
            end
            local Hk_1 = pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.new(0, 0), CurrentCamera.CFrame)
            end)
            if not Hk_1 then
                return false
            end
            Ih += 1
            Im = os.clock()
            pcall(function()
                Label:SetText("AFK 触发次数: " .. Ih)
            end)
            return true
        end
        In = function(po)
            pcall(function()
                GuiService:SetGameplayPausedNotificationEnabled(not po)
            end)
            pcall(function()
                local RobloxNetworkPauseNotificati = CoreGui:FindFirstChild("RobloxNetworkPauseNotification")
                if RobloxNetworkPauseNotificati then
                    RobloxNetworkPauseNotificati.Enabled = not po
                end
            end)
            if not po then
                return
            end
            pcall(function()
                if sethiddenproperty then
                    sethiddenproperty(LocalPlayer, "GameplayPaused", false)
                else
                    LocalPlayer.GameplayPaused = false
                end
            end)
        end
        Ik = function(pE)
            if pE.ClassName == "ParticleEmitter" or pE.ClassName == "Trail" or pE.ClassName == "Smoke" or pE.ClassName == "Fire" or pE.ClassName == "Sparkles" or pE.ClassName == "Explosion" or pE.ClassName == "Beam" then
                if Ip[pE] == nil then
                    Ip[pE] = pE.Enabled
                end
                pcall(function()
                    pE.Enabled = false
                end)
            end
        end
        Ii = function()
            for k, v in Ip do
                local Hw = k
                local Hy = v
                if Hw.Parent then
                    pcall(function()
                        Hw.Enabled = Hy
                    end)
                end
            end
            table.clear(Ip)
            if Ig then
                pcall(function()
                    settings().Rendering.QualityLevel = Ig.Quality
                end)
                Lighting.GlobalShadows = Ig.Shadows
                Lighting.FogEnd = Ig.Fog
                Ig = nil
            end
        end
        MenuGroup:AddToggle("AntiGameplayPause", { Text = "防游戏暂停", Default = true })
        MenuGroup:AddToggle("AutoReconnect", { Text = "被踢后自动重连", Default = false })
        MenuGroup:AddToggle("Disable3D", {
            Text = "禁用 3D 渲染",
            Default = false,
            Callback = function(pT)
                pcall(function()
                    RunService:Set3dRenderingEnabled(not pT)
                end)
            end
        })
        MenuGroup:AddToggle("FpsBoost", {
            Text = "FPS 加速",
            Default = false,
            Callback = function(pY)
                if pY then
                    if not Ig then
                        Ig = {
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
                        pcall(Ik, v)
                    end
                else
                    Ii()
                end
            end
        })
        MenuGroup:AddToggle("HideUiOnStart", { Text = "启动时隐藏 UI", Default = false })
        MenuGroup:AddLabel("菜单按键"):AddKeyPicker("MenuKeybind", { Default = "RightShift", NoUI = true, Text = "菜单按键" })
        Library.ToggleKeybind = Options.MenuKeybind
        In(true)
        local ScriptGroup = JF.Settings:AddLeftGroupbox("脚本", "terminal")
        ScriptGroup:AddButton({
            Text = "卸载脚本",
            Func = function()
                Library:Unload()
            end
        })
        Toggles.AntiGameplayPause:OnChanged(function()
            In(Toggles.AntiGameplayPause.Value)
        end)
        if Toggles.AntiGameplayPause.Value then
            In(true)
        end
        table.insert(Ij, LocalPlayer.Idled:Connect(function()
            if Toggles.AntiAfk.Value and not Library.Unloaded then
                Is()
            end
        end))
        table.insert(Ij, Workspace.DescendantAdded:Connect(function(qg)
            if Toggles.FpsBoost.Value then
                Ik(qg)
            end
        end))
        If = function(qk)
            if Il or Library.Unloaded or not Toggles.AutoReconnect.Value then
                return
            end
            Il = true
            local HO = Ir
            local HP_1 = pcall(function()
                if qk then
                    TeleportService:Teleport(game.PlaceId, LocalPlayer)
                else
                    TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
                end
            end)
            if not HP_1 then
                Il = false
                if not qk and HO == Ir then
                    task.delay(1.5, function()
                        if HO == Ir then
                            If(true)
                        end
                    end)
                end
            end
        end
        table.insert(Ij, TeleportService.TeleportInitFailed:Connect(function(qC)
            local HW
            if qC == LocalPlayer and Il then
                Il = false
                HW = Ir
                task.delay(3, function()
                    if HW == Ir then
                        If(true)
                    end
                end)
            end
        end))
        task.spawn(function()
            local RobloxPromptGui = CoreGui:WaitForChild("RobloxPromptGui", 30)
            local H0 = RobloxPromptGui and RobloxPromptGui:WaitForChild("promptOverlay", 30)
            if Library.Unloaded or not H0 then
                return
            end
            table.insert(Ij, H0.ChildAdded:Connect(function(qR)
                if qR.Name == "ErrorPrompt" then
                    If(false)
                end
            end))
        end)
        Iq = task.spawn(function()
            while not Library.Unloaded do
                if Toggles.AntiGameplayPause.Value then
                    In(true)
                end
                local H6 = Toggles.AntiAfk.Value and os.clock() - Im >= 60
                if H6 then
                    Is()
                end
                task.wait(1)
            end
        end)
        wu.Track(function()
            Ir += 1
            for k, v in Ij do
                v:Disconnect()
            end
            pcall(task.cancel, Iq)
            In(false)
            Ii()
            pcall(function()
                RunService:Set3dRenderingEnabled(true)
            end)
        end)
    end
    JY_3()
    local function JY_4()
        local Jn, Jo, Jp, Jq
        ThemeManager:SetLibrary(Library)
        ThemeManager:SetFolder("OuroborosHub")
        ThemeManager:SaveDefault("Evil Hello Kitty")
        ThemeManager:ApplyToTab(JF.Settings)
        SaveManager:SetLibrary(Library)
        SaveManager:IgnoreThemeSettings()
        SaveManager:SetIgnoreIndexes({ "MenuKeybind", "SaveManager_ImportSource" })
        SaveManager:SetFolder("OuroborosHub/FartToBreakDoors")
        local Jr = SaveManager:BuildConfigSection(JF.Settings)
        Jq = function(rh, ri)
            local Iw_1 = (rh == "Toggle" and Toggles or Options)[ri]
            local Iv_2 = type(Iw_1) == "table" and Iw_1.Type == rh
            local Iv_3 = Iv_2 and Iw_1
            local IE = if Iv_3 then 1 else 0
            local IC = 631 * IE + 684 * (1 - IE)
            local ID = 1113 * IE + 158 * (1 - IE)
            if not ((IC * 3954 + ID * 475 + IC * ID) % 16777213 == 3725952) then
                Iv_3 = nil
            end
            return Iv_3
        end
        Jo = function(rr, rs)
            local Type = rs.Type
            if Type == "Toggle" then
                return { idx = rr, type = "Toggle", value = rs.Value == true }
            elseif Type == "Slider" then
                return { idx = rr, type = "Slider", value = tostring(rs.Value) }
            elseif Type == "Dropdown" then
                return { idx = rr, type = "Dropdown", multi = rs.Multi == true, value = rs.Value }
            elseif Type == "Input" then
                local IG = rs.Value or ""
                return { idx = rr, type = "Input", text = tostring(IG) }
            elseif Type == "ColorPicker" then
                return { idx = rr, type = "ColorPicker", value = rs.Value:ToHex(), transparency = rs.Transparency }
            elseif Type == "KeyPicker" then
                return {
                    idx = rr,
                    type = "KeyPicker",
                    mode = rs.Mode,
                    key = rs.Value,
                    modifiers = rs.Modifiers,
                    toggled = rs.Toggled
                }
            else
                return nil
            end
        end
        Jn = function()
            local IJ = {}
            for i, v in ipairs({ Toggles, Options }) do
                for k, v in pairs(v) do
                    local IK = type(v) == "table" and type(v.Type) == "string" and not SaveManager.Ignore[k]
                    if IK then
                        local IK_1 = Jo(k, v)
                        if IK_1 then
                            IJ[#IJ + 1] = IK_1
                        end
                    end
                end
            end
            table.sort(IJ, function(rC, rD)
                if rC.type ~= rD.type then
                    return rC.type < rD.type
                end
                return rC.idx < rD.idx
            end)
            return { objects = IJ }
        end
        Jp = function(rF)
            local I2
            I2 = nil
            local I3 = type(rF) ~= "table" or type(rF.idx) ~= "string" or type(rF.type) ~= "string" or SaveManager.Ignore[rF.idx]
            if I3 then
                return false
            end
            I2 = Jq(rF.type, rF.idx)
            if not I2 then
                return false
            end
            local I3_1 = pcall(function()
                if rF.type == "Input" then
                    if type(rF.text) ~= "string" then
                        return
                    end
                    I2:SetValue(rF.text)
                elseif rF.type == "ColorPicker" then
                    I2:SetValueRGB(Color3.fromHex(rF.value), rF.transparency)
                elseif rF.type == "KeyPicker" then
                    I2:SetValue({ rF.key, rF.mode, rF.modifiers })
                    if rF.mode == "Toggle" and rF.toggled ~= nil then
                        I2.Toggled = rF.toggled
                        I2:Update()
                    end
                else
                    I2:SetValue(rF.value)
                end
            end)
            return I3_1
        end
        Jr:AddDivider()
        Jr:AddInput("SaveManager_ImportSource", { Text = "在此粘贴导出的配置", Finished = true, AllowEmpty = true })
        Jr:AddButton("导出配置到剪贴板", function()
            local I6_1
            local I5_1
            I5_1, I6_1 = pcall(HttpService.JSONEncode, HttpService, Jn())
            if I5_1 then
                local I5_2 = v4(setclipboard) and setclipboard
                local I7 = I5_2
                if not I7 then
                    local I5_3 = v4(toclipboard) and toclipboard
                    I7 = I5_3 or nil
                end
                local I5_4 = I7
                local I7_1 = type(I5_4) == "function" and pcall(I5_4, I6_1)
                if I7_1 then
                    Library:Notify("配置已复制到剪贴板", 6)
                    return
                end
                Library:Notify("你的执行器不支持复制到剪贴板")
                return
            end
            Library:Notify("配置编码失败")
        end)
        Jr:AddButton("从剪贴板文本导入配置", function()
            local Jc_1
            local Ja = Options.SaveManager_ImportSource.Value or ""
            local Ja_1
            local Jb = tostring(Ja):match("^%s*(.-)%s*$")
            if Jb == "" then
                Library:Notify("请先将导出的配置粘贴到框中")
                return
            end
            if #Jb > 262144 then
                Library:Notify("该配置过大")
                return
            end
            Ja_1, Jc_1 = pcall(HttpService.JSONDecode, HttpService, Jb)
            local Jb_1 = not Ja_1 or type(Jc_1) ~= "table"
            local Jg = if Jb_1 then 1 else 0
            local Je = 742 * Jg + 1814 * (1 - Jg)
            local Jf = 3223 * Jg + 1819 * (1 - Jg)
            if not ((Je * 357 + Jf * 437 + Je * Jf) % 16777213 == 4064811) then
                Jb_1 = type(Jc_1.objects) ~= "table"
            end
            if Jb_1 then
                Library:Notify("这不是有效的导出配置")
                return
            end
            if #Jc_1.objects > 2048 then
                Library:Notify("该配置记录过多")
                return
            end
            local Ja_2 = 0
            for i, v in ipairs(Jc_1.objects) do
                if Jp(v) then
                    Ja_2 += 1
                end
            end
            if Ja_2 == 0 then
                Library:Notify("该配置中没有与本脚本匹配的设置")
                return
            end
            Options.SaveManager_ImportSource:SetValue("")
            local Jc_2 = Ja_2 == 1 and ""
            local Jg_1 = if Jc_2 then 1 else 0
            local Je_1 = 2019 * Jg_1 + 1818 * (1 - Jg_1)
            local Jf_1 = 2182 * Jg_1 + 2814 * (1 - Jg_1)
            if not ((Je_1 * 3559 + Jf_1 * 2784 + Je_1 * Jf_1) % 16777213 == 888554) then
                Jc_2 = "s"
            end
            Library:Notify(("已导入 %d 项设置%s"):format(Ja_2, Jc_2), 6)
        end)
        ThemeManager:LoadDefault()
        SaveManager:LoadAutoloadConfig()
        if Options.DoorDelay then
            v0.SetDelay(Options.DoorDelay.Value)
        end
        if Options.TrainPlate then
            vQ.SetPlate(Options.TrainPlate.Value)
        end
        if Toggles.TrainStand then
            vQ.SetStand(Toggles.TrainStand.Value)
        end
        if Options.RebirthDelay then
            vL.SetDelay(Options.RebirthDelay.Value)
        end
        if Options.FoodTargets then
            wW.SetTargets(Options.FoodTargets.Value, JM)
        end
        if Options.FartTargets then
            wQ.SetTargets(Options.FartTargets.Value, JL)
        end
        if Options.PetDelay then
            wH.SetDelay(Options.PetDelay.Value)
        end
        if Options.EggChoice then
            wB.SetEgg(Options.EggChoice.Value, JO)
        end
        if Options.EggAmount then
            wB.SetAmount(Options.EggAmount.Value)
        end
        if Options.EggDelay then
            wB.SetDelay(Options.EggDelay.Value)
        end
        if Options.PlaytimeDelay then
            ww.SetDelay(Options.PlaytimeDelay.Value)
        end
        if Options.SpinReward then
            wl.SetReward(Options.SpinReward.Value, JX)
        end
        if Options.SpinDelay then
            wl.SetDelay(Options.SpinDelay.Value)
        end
        if Toggles.AutoDoors then
            v0.SetEnabled(Toggles.AutoDoors.Value)
        end
        if Toggles.AutoTrain then
            vQ.SetEnabled(Toggles.AutoTrain.Value)
        end
        if Toggles.AutoRebirth then
            vL.SetEnabled(Toggles.AutoRebirth.Value)
        end
        if Toggles.AutoFood then
            wW.SetEnabled(Toggles.AutoFood.Value)
        end
        if Toggles.AutoFarts then
            wQ.SetEnabled(Toggles.AutoFarts.Value)
        end
        if Toggles.AutoEquipPets then
            wH.SetEnabled(Toggles.AutoEquipPets.Value)
        end
        if Toggles.AutoEggs then
            wB.SetEnabled(Toggles.AutoEggs.Value)
        end
        if Toggles.AutoPlaytime then
            ww.SetEnabled(Toggles.AutoPlaytime.Value)
        end
        if Toggles.AutoDaily then
            wp.SetEnabled(Toggles.AutoDaily.Value)
        end
        if Toggles.AutoSpin then
            wl.SetEnabled(Toggles.AutoSpin.Value)
        end
        if Toggles.HideUiOnStart.Value then
            Library:Toggle(false)
        end
    end
    JY_4()
end
wY_2()
