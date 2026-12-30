-- 游戏：+1 Chop Trees for Treasure（PlaceId 110730550789828）
-- 原文件：+1 Chop Trees for Treasure [110730550789828].lua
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
local BY_NAMESPACE = "110730550789828"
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

local fns = {}
local R4_1, R4_2, R4_3, R4_4, R4_5, R4_7, R4_9, R4_10, R4_12, R4_13, R4_14, R4_16, R4_17, R4_18, CoreGui, R4_20, R4_21, R4_22, R4_23, R4_24, R4_25, R4_31, R4_32, R4_37
R4_2 = nil
R4_3 = nil
R4_5 = nil
R4_7 = nil
R4_9 = nil
R4_10 = nil
R4_12 = nil
R4_13 = nil
R4_14 = nil
R4_16 = nil
R4_18 = nil
CoreGui = nil
R4_21 = nil
R4_22 = nil
R4_24 = nil
R4_25 = nil
local Bc
local BB
local B_
local A_
local Co
local Bo
local BN
local AN
local Cb
local Bb
local CA
local BA
local LocalPlayer
local AZ
local Cn
local Bn
local CM
local AM
local Ca
local Ba
local Cz
local CY
local BY
local AY
local Bm
local CL
local BL
local AL
local B9
local A9
local Cy
local By
local CX
local BX
local Cl
local Bl
local BK
local A8
local Cx
local Bx
local CW
local BW
local AW
local Ck
local Bk
local CJ
local BJ
local B7
local A7
local Cw
local Bw
local CV
local BV
local AV
local Bj
local A6
local Bv
local BU
local connection
local Ci
local Bi
local CH
local BH
local B5
local A5
local Cu
local Bu
local CT
local BT
local AT
local BG
local connection2
local A4
local Ct
local Bt
local CS
local BS
local AS
local Cg
local Bg
local CF
local BF
local B3
local A3
local Cs
local Bs
local CR
local BR
local AR
local Cf
local Bf
local CE
local BE
local B2
local A2
local Cr
local Br
local CQ
local BQ
local AQ
local Ce
local Be
local CD
local BD
local B1
function fns.fn15()
    return CoreGui
end
function fns.fn31()
    local Fk = Bg ~= nil and Bi ~= nil and type(Bi.Auras) == "table"
    return Fk
end
function fns.fn46()
    return B7()
end
function fns.fn47()
    local HC_1
    local HB_1
    HB_1, HC_1 = R4_9(Bc.ChopZones)
    local HD = {}
    if #Cz == 0 then
        Co()
    end
    for i, v in ipairs(Cz) do
        if HC_1 == 0 or HB_1[v] then
            local HE_1 = Cu[v]
            local HF = HE_1 and CV:FindFirstChild(HE_1.zone)
            local HG = HF
            if HF then
                HF = HG:FindFirstChild(HE_1.part)
            end
            local HE_2 = HF
            if HE_2 then
                table.insert(HD, HE_2)
            end
        end
    end
    return HD
end
function fns.fn55(iT)
    local Js = tonumber(iT)
    if Js then
        Bc.LootRadius = math.clamp(Js, R4_16, 500)
    end
end
function fns.fn74()
    local Md_1
    local Mc_1
    local Mg_1, Mg_3, Mg_4
    if not Bc.AutoCraft then
        return
    end
    CT(false)
    local L9 = type(CY.treasureDiscovered) == "table" and CY.treasureDiscovered
    local Ma = L9 or nil
    if not Ma then
        return
    end
    local Ma_1 = (tonumber(CY.wood))
    local Mp = if Ma_1 then 1 else 0
    local Mn = 4093 * Mp + 1820 * (1 - Mp)
    local Mo = 3876 * Mp + 1471 * (1 - Mp)
    if not ((Mn * 850 + Mo * 2673 + Mn * Mo) % 16777213 == 12926853) then
        Ma_1 = 0
    end
    local Mb = Ma_1
    local Ma_2 = Cb()
    Mc_1, Md_1 = R4_9(Bc.CraftIds)
    for i, v in ipairs(Be.Craftable) do
        local Me = not Bc.AutoCraft or not AT()
        local Me_4, Me_6, Me_7
        if Me then
            return
        end
        local Me_1 = type(v) == "table" and type(v.id) == "string" and not Ma_2[v.id]
        if Me_1 then
            local Me_2 = v.name or v.id
            local Mf = tostring(Me_2)
            if Md_1 == 0 or Mc_1[Mf] then
                Me_4, Mg_1 = pcall(Be.woodCost, v)
                local Mh = Me_4 and tonumber(Mg_1)
                if Mb >= (Mh or 0) then
                    Me_6, Mg_3 = pcall(Be.hasIngredients, v, Ma)
                    if Me_6 and Mg_3 == true then
                        Me_7, Mg_4 = R4_22(A4, v.id)
                        if Me_7 and Mg_4 == "ok" then
                            Bc.Crafted = Bc.Crafted + 1
                            A8("Crafted " .. Mf)
                            CT(true)
                            return
                        end
                    end
                end
            end
        end
    end
end
function fns.fn86()
    local L0 = {}
    if type(CY.ownedArtifacts) == "table" then
        for k, v in pairs(CY.ownedArtifacts) do
            if type(v) == "string" then
                L0[v] = true
            else
                local L1 = v == true and type(k) == "string"
                if L1 then
                    L0[k] = true
                end
            end
        end
    end
    return L0
end
function fns.fn94()
    return not Bs.Unloaded
end
function fns.fn107(iX)
    Bc.LootTeleport = iX == true
end
function fns.fn117()
    if AS then
        if AS.Parent then
            AS.Anchored = false
        end
        AS = nil
    end
end
function fns.fn123(oj)
    Bc.AutoTrain = oj == true
    if Bc.AutoTrain then
        if not Ct() then
            Bc.AutoTrain = false
            A8("Training system unavailable")
            return
        end
        CR("train", Bu, Bt)
    else
        R4_12("train")
        local M7 = Ct() and A7(AQ.stopTraining)
        if M7 then
            pcall(AQ.stopTraining)
        end
    end
end
function fns.fn151(gp, gq)
    local Id_1
    local Ic_1
    Ic_1, Id_1 = pcall(gq.GetPivot, gq)
    if not Ic_1 then
        return false
    end
    local Position = Id_1.Position
    local Id_2 = Vector3.new(gp.Position.X - Position.X, 0, gp.Position.Z - Position.Z)
    if Id_2.Magnitude < 0.5 then
        Id_2 = Vector3.new(0, 0, 1)
    end
    local Ie = Position + Id_2.Unit * CL + Vector3.new(0, CJ, 0)
    if (gp.Position - Ie).Magnitude <= CD then
        return true
    end
    gp.AssemblyLinearVelocity = Vector3.zero
    gp.CFrame = CFrame.lookAt(Ie, Vector3.new(Position.X, Ie.Y, Position.Z))
    return true
end
function fns.fn172()
    local Lt_1
    local Ls_1, Ls_3
    if not Bc.AutoRebirth then
        return
    end
    local Lr = Cf()
    local Lr_3
    if Lr >= 200 then
        return
    end
    Ls_1, Lt_1 = pcall(A9.rebirthLevelRequirement, Lr)
    local Lr_1 = Ls_1 and tonumber(Lt_1)
    local Ls_2 = Lr_1 or nil
    local Lr_2 = not Ls_2 or R4_13() < Ls_2
    if Lr_2 then
        return
    end
    Lr_3, Ls_3 = R4_22(Bk)
    if Lr_3 and Ls_3 == "ok" then
        A8("Rebirthed")
        CT(true)
    end
end
function fns.fn198(hT)
    local IP = string.match(hT.Name, "^Treasure_(.+)$")
    if not IP then
        return nil
    end
    local IQ = tonumber(IP)
    if IQ ~= nil and BU[IQ] ~= nil then
        return IQ
    elseif BU[IP] ~= nil then
        return IP
    elseif IQ ~= nil then
        return IQ
    else
        return IP
    end
end
function fns.fn239(nf)
    Bc.AutoCraft = nf == true
    if Bc.AutoCraft then
        local Mz = if not B1() then 1 else 0
        if Mz == 1 then
            Bc.AutoCraft = false
            A8("Craft remote unavailable")
            return
        end
        CR("craft", Cg, BE)
    else
        R4_12("craft")
    end
end
function fns.fn257()
    local FX = #CH == 0 and BB and type(BB.RARITY_ORDER) == "table"
    if FX then
        for i, v in ipairs(BB.RARITY_ORDER) do
            table.insert(CH, tostring(v))
        end
    end
    return CH
end
function fns.fn292()
    gethui = R4_24
end
function fns.fn306()
    local E7 = BW ~= nil and BB ~= nil and type(BB.BY_ID) == "table"
    return E7
end
function fns.fn340(fo)
    local Hb = 0
    local Hc = {}
    if type(fo) == "table" then
        for k, v in pairs(fo) do
            local Hd
            if v == true then
                Hd = k
            elseif type(v) == "string" then
                Hd = v
            end
            local He = Hd ~= ""
            local Hf = type(Hd) == "string" and He
            if Hf then
                Hc[Hd] = true
                Hb += 1
            end
        end
    end
    return Hc, Hb
end
function fns.fn360()
    local Fm = AQ ~= nil and A7(AQ.isTraining)
    return Fm
end
function fns.fn387()
    local KB_1
    local KA_1
    if not Bc.AutoBuyChoppers then
        return
    end
    CT(false)
    local Ky = CF()
    local Kz = R4_18()
    KB_1, KA_1 = nil, nil
    for i, v in ipairs(BR()) do
        local KC_1 = type(v) == "table" and type(v.id) == "string" and not Ky[v.id]
        if KC_1 then
            local KC_2 = tonumber(v.price)
            if KC_2 and KC_2 <= Kz and (not KA_1 or KC_2 > KA_1) then
                KB_1 = v
                KA_1 = KC_2
            end
        end
    end
    local KC_3 = KB_1 and A5(BD, KB_1.id)
    if KC_3 then
        local Ky_1 = KB_1.name or KB_1.id
        A8("Bought " .. tostring(Ky_1))
        CT(true)
    end
end
function fns.fn389(lE)
    local Lp = lE or {}
    Bc.UpgradeIds = Lp
end
function fns.fn397()
    local GB_3
    local Gw = {}
    local Gx = {}
    local Gy = {}
    for i, v in ipairs(R4_2()) do
        for i, child in ipairs(v:GetChildren()) do
            local Name = child.Name
            local GA = (child:IsA("Model"))
            if GA then
                local GB_1 = string.match(Name, "^Train%d+$") or string.match(Name, "^RobuxTrain%d+$")
                GA = GB_1
            end
            if GA then
                local Stand = child:FindFirstChild("Stand")
                local GB_2 = Stand and Stand:IsA("BasePart")
                if GB_2 then
                    local GA_2 = Ce[Name]
                    if GA_2 == 0 then
                        GB_3 = "free"
                    elseif GA_2 then
                        GB_3 = GA_2 .. " rebirths"
                    else
                        GB_3 = "gamepass"
                    end
                    table.insert(Gx, {
                        label = string.format("%s - %s (%s)", v.Name, Name, GB_3),
                        zone = v.Name,
                        pad = Name,
                        need = GA_2
                    })
                end
            end
        end
    end
    table.sort(Gx, function(eD, eE)
        if eD.zone ~= eE.zone then
            return eD.zone < eE.zone
        end
        return eD.label < eE.label
    end)
    for i, v in ipairs(Gx) do
        table.insert(Gw, v.label)
        Gy[v.label] = v
    end
    R4_3 = Gw
    Ck = Gy
    return R4_3
end
function fns.fn407(mc, md)
    local LH_1
    local LG_1
    local LE = md == ""
    local LE_1
    local LF = type(md) ~= "string" or LE
    local LF_1
    if LF then
        return true
    end
    LE_1, LF_1 = Cs(mc)
    LG_1, LH_1 = Cs(md)
    if LE_1 ~= LG_1 then
        return LE_1 > LG_1
    end
    return LF_1 > LH_1
end
function fns.fn410()
    local JM_1
    if not Bc.AutoSell then
        return
    end
    CT(false)
    local JK = B_()
    local JL = not JK or JK < 1
    local JL_2
    if JL then
        return
    end
    local JL_1 = tonumber(Bc.SellAtCount) or 1
    if JK < JL_1 then
        return
    end
    JM_1, JL_2 = R4_9(Bc.SellRarities)
    if JL_2 == 0 then
        if Cl() then
            Bc.Sold = Bc.Sold + JK
            A8("Sold " .. JK .. " treasure")
            CT(true)
        end
        return
    end
    local treasureStock = CY.treasureStock
    local JL_3 = 0
    for k, v in pairs(treasureStock) do
        local JK_2 = not Bc.AutoSell or not AT()
        if JK_2 then
            break
        else
            local JK_3 = BB.BY_ID[k]
            local JN = tonumber(v) or 0
            local JO = JK_3 and JN > 0 and JM_1[tostring(JK_3.rarity)]
            if JO then
                if A5(BJ, k) then
                    JL_3 += JN
                end
                task.wait(0.1)
            end
        end
    end
    if JL_3 > 0 then
        Bc.Sold = Bc.Sold + JL_3
        A8("Sold " .. JL_3 .. " treasure")
        CT(true)
    end
end
function fns.fn417(h6, h7, h8)
    local IZ = os.clock()
    local IZ_2, IZ_4
    local I_ = h8 or BV
    local I__1, I__2
    local I0 = IZ + I_
    while true do
        local IZ_1 = AT() and os.clock() < I0
        if not IZ_1 then
            IZ_2, I__1 = R4_10()
            return I__1 ~= nil and (I__1.Position - h6).Magnitude <= h7
        end
        IZ_4, I__2 = R4_10()
        if not I__2 then
            return false
        end
        if (I__2.Position - h6).Magnitude <= h7 then
            break
        end
        I__2.AssemblyLinearVelocity = Vector3.zero
        I__2.CFrame = CFrame.new(h6 + Vector3.new(0, 3, 0))
        task.wait(0.1)
    end
    return true
end
function fns.onOnClientEvent2(ov)
    if type(ov) ~= "table" then
        return
    end
    for k, v in pairs(ov) do
        CY[k] = v
    end
end
function fns.fn440(mw)
    Bc.AutoRollAura = mw == true
    if Bc.AutoRollAura then
        local LX = if not CM() then 1 else 0
        if LX == 1 then
            Bc.AutoRollAura = false
            A8("Aura remote unavailable")
            return
        end
        CR("aura", BA, AW)
    else
        R4_12("aura")
    end
end
function fns.fn452()
    local Jv = type(CY.treasureStock) == "table" and CY.treasureStock
    local Jw = Jv
    local JD = if Jw then 1 else 0
    local JB = 3497 * JD + 128 * (1 - JD)
    local JC = 3971 * JD + 876 * (1 - JD)
    if not ((JB * 1228 + JC * 2718 + JB * JC) % 16777213 == 12196868) then
        Jw = nil
    end
    local Jv_1 = Jw
    if not Jv_1 then
        return nil
    end
    local Jw_1 = 0
    for k, v in pairs(Jv_1) do
        local Jv_2 = tonumber(v) or 0
        Jw_1 += Jv_2
    end
    return Jw_1
end
function fns.fn496()
    local Fi = Bk ~= nil and A9 ~= nil and A7(A9.rebirthLevelRequirement)
    return Fi
end
function fns.fn504()
    local LL_1, LL_3
    if not Bc.AutoRollAura then
        return
    end
    CT(false)
    local LK = Bc.AuraMode == "Lucky Reroll" and "lucky" or nil
    local LK_2, LK_4
    if LK == "lucky" then
        local LK_1 = tonumber(CY.luckyAuraRerolls) or 0
        if LK_1 < 1 then
            A8("No lucky rerolls left")
            return
        end
    elseif A7(Bi.spinCost) then
        LK_2, LL_1 = pcall(Bi.spinCost, CY.zone2Unlocked == true)
        local LM_1 = LK_2 and tonumber(LL_1)
        local LK_3 = LM_1 or nil
        local LL_2 = LK_3
        if LK_3 then
            LK_3 = R4_18() < LL_2
        end
        if LK_3 then
            return
        end
    end
    LK_4, LL_3 = R4_22(Bg, LK)
    local LJ_2 = not LK_4 or type(LL_3) ~= "table" or LL_3.ok ~= true or type(LL_3.auraId) ~= "string"
    if LJ_2 then
        return
    end
    if type(LL_3.luckyAuraRerolls) == "number" then
        CY.luckyAuraRerolls = LL_3.luckyAuraRerolls
    end
    local LJ_3 = type(CY.equippedAura) == "string" and CY.equippedAura
    local LK_5 = LJ_3
    local LQ = if LK_5 then 1 else 0
    local LO = 3291 * LQ + 4010 * (1 - LQ)
    local LP = 2217 * LQ + 1725 * (1 - LQ)
    if not ((LO * 2677 + LP * 591 + LO * LP) % 16777213 == 639188) then
        LK_5 = ""
    end
    local LJ_4 = "equip"
    local LM_2 = LK_5
    local LK_6 = Bc.AuraKeepBest and not BG(LL_3.auraId, LM_2)
    if LK_6 then
        LJ_4 = "keep"
    end
    A5(Bb, LJ_4, LL_3.auraId)
    if LJ_4 == "equip" then
        CY.equippedAura = LL_3.auraId
    end
    A8("Rolled " .. LL_3.auraId)
    CT(true)
end
function fns.fn508()
    local EQ_1
    local EP = CX and A7(CX.get)
    local EP_1
    if EP then
        EP_1, EQ_1 = pcall(CX.get)
        local ER = EP_1 and type(EQ_1) == "string"
        if ER and EQ_1 ~= "" then
            return EQ_1
        end
        local attr = LocalPlayer:GetAttribute("SpawnZone")
        local EQ_2 = type(attr) == "string" and attr
        return EQ_2 or "Zone1"
    end
    local attr = LocalPlayer:GetAttribute("SpawnZone")
    local EQ_3 = type(attr) == "string" and attr
    return EQ_3 or "Zone1"
end
function fns.fn523(aw)
    Bc.Status = aw
end
function fns.fn533()
    local Gg = #A6 == 0 and Be and type(Be.Craftable) == "table"
    if Gg then
        for i, v in ipairs(Be.Craftable) do
            local Gg_1 = type(v) == "table" and type(v.id) == "string"
            if Gg_1 then
                local Gg_2 = v.name or v.id
                local Gh = tostring(Gg_2)
                table.insert(A6, Gh)
                A_[Gh] = v
            end
        end
    end
    return A6
end
function fns.fn536()
    if not BJ then
        return false
    end
    return (pcall(function()
        BJ:FireServer(nil)
    end))
end
function fns.fn540()
    local Character = LocalPlayer.Character
    local Ep = not Character
    local Ev = if Ep then 1 else 0
    local Et = 173 * Ev + 2916 * (1 - Ev)
    local Eu = 2704 * Ev + 1333 * (1 - Ev)
    if not ((Et * 1182 + Eu * 3934 + Et * Eu) % 16777213 == 11309814) then
        Ep = not Character.Parent
    end
    if Ep then
        return nil, nil, nil
    end
    local HumanoidRootPart = Character:FindFirstChild("HumanoidRootPart")
    local Humanoid = Character:FindFirstChildOfClass("Humanoid")
    local Er = not HumanoidRootPart
    local Ey = if Er then 1 else 0
    local Ew = 2418 * Ey + 1592 * (1 - Ey)
    local Ex = 2026 * Ey + 860 * (1 - Ey)
    if not ((Ew * 3170 + Ex * 1254 + Ew * Ex) % 16777213 == 15104532) then
        Er = not HumanoidRootPart:IsA("BasePart")
    end
    if Er then
        return Character, nil, Humanoid
    end
    return Character, HumanoidRootPart, Humanoid
end
function fns.fn550()
    local leaderstats = LocalPlayer:FindFirstChild("leaderstats")
    local ED = leaderstats
    if ED then
        local EE = leaderstats:FindFirstChild("Cash") or leaderstats:FindFirstChild("Wins")
        ED = EE
    end
    local EC_1 = ED
    if EC_1 then
        local ED_1 = tonumber(EC_1.Value) or 0
        return ED_1
    end
    local EC_2 = tonumber(CY.cash) or 0
    return EC_2
end
function fns.fn579(nn)
    local MB = nn or {}
    Bc.CraftIds = MB
end
function fns.fn597()
    connection2:Disconnect()
    table.clear(CY)
end
function fns.fn600(ld)
    Bc.AutoBuyChoppers = ld == true
    if Bc.AutoBuyChoppers then
        if not Bn() then
            Bc.AutoBuyChoppers = false
            A8("Shop remote unavailable")
            return
        end
        CR("buyChoppers", BK, Ci)
    else
        R4_12("buyChoppers")
    end
end
function fns.fn617()
    local Fq = AY ~= nil and Be ~= nil and A7(Be.get)
    return Fq
end
function fns.fn622(gD, gE, gF)
    local Ik_1
    local Ii_1
    local Ih_1
    Ih_1, Ii_1 = R4_10()
    if not Ii_1 then
        return
    end
    Ii_1.AssemblyLinearVelocity = Vector3.zero
    Ii_1.CFrame = gD
    Ii_1.Anchored = true
    AS = Ii_1
    local Ih_2 = os.clock() + gE
    while true do
        local Ij = AT() and os.clock() < Ih_2
        local Ij_2
        if Ij then
            local Ij_1 = gF and gF()
            if Ij_1 then
                R4_25()
                return
            end
            task.wait(0.1)
            Ij_2, Ik_1 = R4_10()
            if Ik_1 ~= Ii_1 then
                break
            end
            continue
        end
        R4_25()
        return
    end
    R4_25()
    return
end
function fns.fn625()
    local DO = tostring(Bc.Status)
    local DP = Bc.Chopped or 0
    local DQ = Bc.Looted
    local DW = if DQ then 1 else 0
    local DU = 1833 * DW + 1592 * (1 - DW)
    local DV = 3389 * DW + 2149 * (1 - DW)
    if not ((DU * 1222 + DV * 3913 + DU * DV) % 16777213 == 4935907) then
        DQ = 0
    end
    local DR = Bc.Sold or 0
    local DS = Bc.Crafted or 0
    return string.format("%s  |  trees %d  |  looted %d  |  sold %d  |  crafted %d", DO, DP, DQ, DR, DS)
end
function fns.fn645()
    connection:Disconnect()
    table.clear(BU)
end
function fns.fn647()
    local EX = {}
    for i, child in ipairs(CV:GetChildren()) do
        local EY = child:IsA("Folder") and string.match(child.Name, "^Zone%d+$")
        if EY then
            table.insert(EX, child)
        end
    end
    table.sort(EX, function(cB, cC)
        return cB.Name < cC.Name
    end)
    return EX
end
function fns.fn655(lu)
    Bc.AutoBuyUpgrades = lu == true
    if Bc.AutoBuyUpgrades then
        local Lm = not Bn() or type(Bo.List) ~= "table"
        if Lm then
            Bc.AutoBuyUpgrades = false
            A8("Upgrade remote unavailable")
            return
        end
        CR("upgrades", BK, AR)
    else
        R4_12("upgrades")
    end
end
function fns.fn707(fA)
    if not fA or not fA.Parent then
        return false
    end
    local Hv_1 = Cy(fA)
    if not Hv_1 then
        return false
    end
    return Hv_1.CanQuery and Hv_1.LocalTransparencyModifier < 0.5
end
function fns.fn748()
    local Fo = A4 ~= nil and Be ~= nil and type(Be.Craftable) == "table" and A7(Be.hasIngredients) and A7(Be.woodCost)
    return Fo
end
function fns.fn750()
    local Fs = {}
    if not CE() then
        table.insert(Fs, "chopping")
    end
    if not Ca() then
        table.insert(Fs, "looting")
    end
    if not BL() then
        table.insert(Fs, "selling")
    end
    local Fw = if not Bn() then 1 else 0
    if Fw == 1 then
        table.insert(Fs, "shop")
    end
    if not AV() then
        table.insert(Fs, "rebirth")
    end
    if not CM() then
        table.insert(Fs, "auras")
    end
    if not Ct() then
        table.insert(Fs, "training")
    end
    if not B1() then
        table.insert(Fs, "crafting")
    end
    local Fz = if not R4_14() then 1 else 0
    if Fz == 1 then
        table.insert(Fs, "artifacts")
    end
    return Fs
end
function fns.fn777(js)
    Bc.AutoSell = js == true
    if Bc.AutoSell then
        if not BL() then
            Bc.AutoSell = false
            A8("Sell remote unavailable")
            return
        end
        CR("sell", BQ, Bl)
    else
        R4_12("sell")
    end
end
function fns.fn787(ll)
    Bc.AutoEquipChopper = ll == true
    if Bc.AutoEquipChopper then
        if not Bx or not Bv then
            Bc.AutoEquipChopper = false
            A8("Equip remote unavailable")
            return
        end
        CR("equipChopper", BK, CA)
    else
        R4_12("equipChopper")
    end
end
function fns.fn796(nO)
    Bc.AutoEquipArtifact = nO == true
    if Bc.AutoEquipArtifact then
        if not R4_14() then
            Bc.AutoEquipArtifact = false
            A8("Artifact remote unavailable")
            return
        end
        CR("equipArtifact", Cg, BT)
    else
        R4_12("equipArtifact")
    end
end
function fns.fn843()
    return Co()
end
function fns.fn877(U)
    local DL = typeof(cloneref) == "function" and typeof(U) == "Instance"
    if DL then
        return cloneref(U)
    end
    return U
end
function fns.fn893()
    local M2_1
    if not Bc.AutoTrain then
        return
    end
    if AQ.isTraining() then
        A8("Training")
        return
    end
    local TrainArea = Bc.TrainArea
    local M0 = TrainArea == ""
    local M1 = type(TrainArea) ~= "string"
    local M1_3
    local M6 = if M1 then 1 else 0
    local M4 = 3597 * M6 + 2833 * (1 - M6)
    local M5 = 4001 * M6 + 3955 * (1 - M6)
    if not ((M4 * 2192 + M5 * 1650 + M4 * M5) % 16777213 == 12100658) then
        M1 = M0
    end
    if M1 then
        A8("Pick a training area")
        return
    end
    local M0_1 = Ck[TrainArea]
    if not M0_1 then
        B7()
        M0_1 = Ck[TrainArea]
    end
    if not M0_1 then
        A8("Training area missing")
        return
    end
    local M__1 = M0_1.need and Cf() < M0_1.need
    if M__1 then
        A8(string.format("Training needs %d rebirths", M0_1.need))
        return
    end
    local M__2 = CV:FindFirstChild(M0_1.zone)
    local M1_1 = M__2 and M__2:FindFirstChild(M0_1.pad)
    local M__3 = M1_1
    if M1_1 then
        M1_1 = M__3:FindFirstChild("Stand")
    end
    local M__4 = M1_1
    local M1_2 = not M__4 or not M__4:IsA("BasePart")
    if M1_2 then
        A8("Training pad missing")
        return
    end
    M1_3, M2_1 = R4_10()
    if not M2_1 then
        return
    end
    A8("Moving to " .. M0_1.pad)
    M2_1.AssemblyLinearVelocity = Vector3.zero
    M2_1.CFrame = M__4.CFrame + Vector3.new(0, 3.5, 0)
    task.wait(0.35)
    local M0_2 = not Bc.AutoTrain or AQ.isTraining()
    if M0_2 then
        return
    end
    if A7(firetouchinterest) then
        local Character = LocalPlayer.Character
        local M1_4 = Character and Character:FindFirstChild("HumanoidRootPart")
        local M0_4 = M1_4
        if M1_4 then
            M1_4 = M__4.Parent
        end
        if M1_4 then
            pcall(firetouchinterest, M0_4, M__4, 0)
            task.wait(0.1)
            pcall(firetouchinterest, M0_4, M__4, 1)
        end
    end
end
function fns.fn897()
    if #R4_3 == 0 then
        B7()
    end
    return R4_3
end
function fns.fn900()
    local HO = {}
    for i, v in ipairs(Ba()) do
        for i, child in ipairs(v:GetChildren()) do
            if child:IsA("Model") then
                table.insert(HO, child)
            end
        end
    end
    Bw = HO
    Bf = os.clock()
end
function fns.fn903(nq)
    local ME_1
    local MD_1
    MD_1, ME_1 = pcall(Be.get, nq)
    local MF = not MD_1 or type(ME_1) ~= "table"
    if MF then
        return -1, -1, -1
    end
    local MD_2 = tonumber(ME_1.strengthMult) or 0
    local MF_1 = tonumber(ME_1.cashMult) or 0
    local MG = tonumber(ME_1.speedMult) or 0
    return MD_2, MF_1, MG
end
function fns.fn935(jC)
    local J0 = tonumber(jC)
    if J0 then
        Bc.SellAtCount = math.clamp(math.floor(J0), 1, 500)
    end
end
function fns.fn958(hK)
    local IK = hK or {}
    Bc.ChopZones = IK
    R4_21 = nil
    Bf = 0
end
function fns.fn961()
    local E5 = B3 ~= nil and BH ~= nil and A7(BH.zoneIndexFromName)
    return E5
end
function fns.fn1017()
    local id
    local KQ_1
    if not Bc.AutoEquipChopper then
        return
    end
    CT(false)
    local KP = CF()
    id, KQ_1 = nil, -1
    for i, v in ipairs(BR()) do
        local KS_1 = type(v) == "table" and type(v.id) == "string" and KP[v.id]
        if KS_1 then
            local KS_2 = A3(v.id)
            if KS_2 > KQ_1 then
                id = v.id
                KQ_1 = KS_2
            end
        end
    end
    local KS_3 = id and id ~= CY.equippedChopper and A5(Bx, id)
    if KS_3 then
        CY.equippedChopper = id
        A8("Equipped " .. id)
        CT(true)
    end
end
function fns.fn1020(ga)
    local H4_1
    local H2_1
    local H3_1
    local H1 = os.clock() - Bf > Cr or #Bw == 0
    local H1_1
    if H1 then
        BN()
    end
    H2_1, H1_1 = nil, math.huge
    for i, v in ipairs(Bw) do
        if B2(v) then
            H3_1, H4_1 = pcall(v.GetPivot, v)
            if H3_1 then
                local Magnitude = (H4_1.Position - ga).Magnitude
                if Magnitude < H1_1 then
                    H2_1 = v
                    H1_1 = Magnitude
                end
            end
        end
    end
    return H2_1
end
function fns.fn1061(l4)
    local LB_1
    local LA = not Bi or not A7(Bi.get)
    local LA_1
    if LA then
        return 0, 0
    end
    LA_1, LB_1 = pcall(Bi.get, l4)
    local LC = not LA_1 or type(LB_1) ~= "table"
    if LC then
        return 0, 0
    end
    local LA_2 = tonumber(LB_1.strengthMult) or 0
    local LC_1 = tonumber(LB_1.runSpeedPct) or 0
    return LA_2, LC_1
end
function fns.fn1065(mG)
    Bc.AuraKeepBest = mG == true
end
function fns.fn1069(jA)
    local JZ = jA or {}
    Bc.SellRarities = JZ
end
function fns.fn1072()
    local EJ = By("Rebirths") or tonumber(CY.rebirths)
    local EK = EJ
    local EO = if EK then 1 else 0
    local EM = 1553 * EO + 928 * (1 - EO)
    local EN = 3849 * EO + 617 * (1 - EO)
    if not ((EM * 3670 + EN * 406 + EM * EN) % 16777213 == 13239701) then
        EK = 0
    end
    return EK
end
function fns.fn1077(a2, a3)
    local D6 = AM(AL, a2, 20)
    local D7 = D6 and D6:IsA(a3)
    if D7 then
        return D6
    end
    return nil
end
function fns.fn1080()
    local Kf_1
    local Ke = Bv and A7(Bv.ladderForZone)
    local Ke_1, Ke_3
    if Ke then
        Ke_1, Kf_1 = pcall(Bv.ladderForZone, R4_7())
        local Kg = Ke_1 and type(Kf_1) == "table" and #Kf_1 > 0
        if Kg then
            return Kf_1
        end
        if Ke_3 then
            return Bv.Choppers
        end
        return {}
    end
    Ke_3 = Bv and type(Bv.Choppers) == "table"
    if Ke_3 then
        return Bv.Choppers
    end
    return {}
end
function fns.fn1083(bO)
    if not AN then
        return
    end
    local El = os.clock()
    local Em = not bO
    if Em ~= false then
        Em = El - CS < Bm
    end
    if Em then
        return
    end
    CS = El
    A5(AN)
end
function fns.fn1092()
    local MO_1
    local MN_1
    local ML_1
    local MK_1
    local MJ_1
    local MI_1
    local MM_1
    if not Bc.AutoEquipArtifact then
        return
    end
    CT(false)
    ML_1, MK_1, MJ_1, MI_1 = nil, -1, -1, -1
    for k in pairs(Cb()) do
        MM_1, MN_1, MO_1 = Cw(k)
        local MP = MM_1 > MK_1
        if not MP then
            MP = MM_1 == MK_1 and MN_1 > MJ_1
        end
        if not MP then
            MP = MM_1 == MK_1 and MN_1 == MJ_1 and MO_1 > MI_1
        end
        if MP then
            ML_1 = k
            MK_1 = MM_1
            MJ_1 = MN_1
            MI_1 = MO_1
        end
    end
    local MM_2 = ML_1 and ML_1 ~= CY.equippedArtifact and A5(AY, ML_1)
    if MM_2 then
        CY.equippedArtifact = ML_1
        A8("Equipped " .. ML_1)
        CT(true)
    end
end
function fns.fn1125()
    local IC_1
    if not Bc.AutoChop then
        return
    end
    local IB = Bc.AutoTrain and Ct() and AQ.isTraining()
    local IB_1
    if IB then
        A8("Training")
        return
    end
    IB_1, IC_1 = R4_10()
    if not IC_1 then
        A8("Waiting for character")
        return
    end
    local IB_2 = R4_21 and not B2(R4_21)
    if IB_2 then
        Bc.Chopped = Bc.Chopped + 1
        R4_21 = nil
    end
    local IB_3 = R4_21 and os.clock() - Bj > Cx
    if IB_3 then
        R4_21 = nil
    end
    if not R4_21 then
        R4_21 = AZ(IC_1.Position)
        local IB_4 = R4_21 and os.clock()
        Bj = IB_4 or 0
    end
    if not R4_21 then
        Br()
        A8("Waiting for trees")
        return
    end
    A8("Chopping")
    BS(IC_1, R4_21)
end
function fns.fn1138(hA)
    Bc.AutoChop = hA == true
    if Bc.AutoChop then
        if not CE() then
            Bc.AutoChop = false
            A8("Chop remote unavailable")
            return
        end
        R4_21 = nil
        BN()
        CR("chop", CQ, A2)
    else
        R4_12("chop")
        R4_21 = nil
        if Bc.Status ~= "Idle" then
            A8("Idle")
        end
    end
end
function fns.fn1171()
    local FB = {}
    local FC = BH
    local FD = {}
    if FC then
        FC = A7(BH.zoneIndexFromName)
    end
    if FC then
        local FC_1 = {}
        for i, v in ipairs(R4_2()) do
            for i, child in ipairs(v:GetChildren()) do
                if child:IsA("BasePart") then
                    local FE = BH.zoneIndexFromName(child.Name)
                    if FE then
                        table.insert(FC_1, { label = string.format("%s - Zone %d", v.Name, FE), index = FE, zone = v.Name, part = child.Name })
                    end
                end
            end
        end
        table.sort(FC_1, function(dI, dJ)
            if dI.zone ~= dJ.zone then
                return dI.zone < dJ.zone
            end
            return dI.index < dJ.index
        end)
        for i, v in ipairs(FC_1) do
            table.insert(FB, v.label)
            FD[v.label] = v
        end
    end
    Cz = FB
    Cu = FD
    return Cz
end
function fns.fn1189(jX)
    local Kp_1, Kp_2, Kp_3
    local Ko = Bv and A7(Bv.effectiveStrength)
    local Ko_1, Ko_3, Ko_4, Ko_5
    if Ko then
        Ko_1, Kp_1 = pcall(Bv.effectiveStrength, jX)
        local Kq_1 = Ko_1 and type(Kp_1) == "number" and Kp_1 > 0
        if Kq_1 then
            return Kp_1
        end
        local Ko_2 = Bv and A7(Bv.strengthOf)
        if Ko_4 then
            Ko_3, Kp_2 = pcall(Bv.strengthOf, jX)
            local Kq_2 = Ko_3 and type(Kp_2) == "number"
            if Kq_2 then
                return Kp_2
            end
            return 0
        end
        return 0
    end
    Ko_4 = Bv and A7(Bv.strengthOf)
    if Ko_4 then
        Ko_5, Kp_3 = pcall(Bv.strengthOf, jX)
        local Kq_3 = Ko_5 and type(Kp_3) == "number"
        if Kq_3 then
            return Kp_3
        end
        return 0
    end
    return 0
end
function fns.fn1192(X)
    return type(X) == "function"
end
function fns.fn1194()
    local LocalTreasureDrops = CV:FindFirstChild("LocalTreasureDrops")
    local IN = LocalTreasureDrops and LocalTreasureDrops:IsA("Folder")
    if IN then
        return LocalTreasureDrops
    end
    return nil
end
function fns.fn1204(fv)
    for i, descendant in ipairs(fv:GetDescendants()) do
        local Hn = descendant:IsA("BasePart") and descendant.Name ~= "ChopBlocker" and descendant.Name ~= "TreeHpAdornee"
        if Hn then
            return descendant
        end
    end
    return nil
end
function fns.fn1244()
    table.clear(CW)
end
function fns.fn1270(iR)
    local Jm = {}
    local Jn = iR
    local Jr = if Jn then 1 else 0
    local Jp = 4001 * Jr + 1093 * (1 - Jr)
    local Jq = 1114 * Jr + 2217 * (1 - Jr)
    if not ((Jp * 2796 + Jq * 1298 + Jp * Jq) % 16777213 == 312669) then
        Jn = Jm
    end
    Bc.LootRarities = Jn
end
local function fn1282(hZ)
    local IX_1
    local IW_1
    IX_1, IW_1 = R4_9(Bc.LootRarities)
    if IW_1 == 0 then
        return true
    end
    local IW_2 = BU[hZ]
    if not IW_2 then
        return false
    end
    return IX_1[IW_2] == true
end
local function fn1298()
    if #Cz == 0 then
        Co()
    end
    return Cz
end
local function fn1312(b2)
    local leaderstats = LocalPlayer:FindFirstChild("leaderstats")
    local EA = leaderstats and leaderstats:FindFirstChild(b2)
    if EA then
        return tonumber(EA.Value)
    end
    return nil
end
local function fn1329()
    local Fc = BJ ~= nil and BB ~= nil and type(BB.BY_ID) == "table"
    return Fc
end
local function fn1339(lW)
    Bc.AutoRebirth = lW == true
    if Bc.AutoRebirth then
        if not AV() then
            Bc.AutoRebirth = false
            A8("Rebirth remote unavailable")
            return
        end
        CR("rebirth", BF, Cn)
    else
        R4_12("rebirth")
    end
end
local function fn1340(ot)
    if type(ot) == "string" then
        Bc.TrainArea = ot
    end
end
local function onOnClientEvent(eO, eP)
    if type(eP) ~= "table" then
        return
    end
    for k, v in pairs(eP) do
        local GU = type(v) == "table" and v.dropId ~= nil and type(v.id) == "string"
        if GU then
            local GU_1 = BB.BY_ID[v.id]
            local dropId = v.dropId
            local GW = GU_1 and tostring(GU_1.rarity)
            local GU_2 = GW or nil
            BU[dropId] = GU_2
        end
    end
end
local function fn1361(aJ)
    local D3_1
    local D2_1
    if not aJ then
        return nil
    end
    D2_1, D3_1 = pcall(require, aJ)
    local D4 = D2_1 and type(D3_1) == "table"
    if D4 then
        return D3_1
    end
    return nil
end
local function fn1367()
    return BD ~= nil and R4_5 ~= nil and Bv ~= nil and Bo ~= nil
end
local function fn1412()
    local K3_1
    local K2_1
    if not Bc.AutoBuyUpgrades then
        return
    end
    CT(false)
    K3_1, K2_1 = R4_9(Bc.UpgradeIds)
    local K4 = type(CY.upgrades) == "table" and CY.upgrades
    local K6 = K4 or {}
    local K6_7, K6_9
    local K5_1 = R4_18()
    for i, v in ipairs(Bo.List) do
        local K6_1 = not Bc.AutoBuyUpgrades or not AT()
        if K6_1 then
            return
        end
        local K6_2 = type(v) == "table" and type(v.id) == "string"
        if K6_2 then
            local K6_3 = v.name or v.id
            local K7 = tostring(K6_3)
            if K2_1 == 0 or K3_1[K7] then
                local K6_5 = tonumber(K6[v.id]) or 0
                local K8_2
                local K6_6 = tonumber(v.maxLevel) or 0
                local K9_1
                if K6_5 < K6_6 then
                    K6_7, K9_1 = pcall(Bo.cost, v.id, K6_5)
                    local K8_1 = K6_7 and tonumber(K9_1)
                    local K6_8 = K8_1 or nil
                    local K9_2 = K6_8
                    if K6_8 then
                        K6_8 = K9_2 <= K5_1
                    end
                    if K6_8 then
                        K6_9, K8_2 = R4_22(R4_5, v.id, false)
                        if K6_9 and K8_2 ~= "broke" then
                            A8("Upgraded " .. K7)
                            CT(true)
                            return
                        end
                    end
                end
            end
        end
    end
end
local function fn1419()
    local EG = By("Level") or tonumber(CY.level)
    return EG or 0
end
local function fn1429()
    local F4 = #B5 == 0 and Bo and type(Bo.List) == "table"
    if F4 then
        for i, v in ipairs(Bo.List) do
            local F4_1 = type(v) == "table" and type(v.id) == "string"
            if F4_1 then
                local F4_2 = v.name or v.id
                local F5 = tostring(F4_2)
                table.insert(B5, F5)
                BY[F5] = v.id
            end
        end
    end
    return B5
end
local function fn1446(iJ)
    Bc.AutoLoot = iJ == true
    if Bc.AutoLoot then
        if not Ca() then
            Bc.AutoLoot = false
            A8("Loot remote unavailable")
            return
        end
        CR("loot", B9, BX)
    else
        R4_12("loot")
    end
end
local function fn1453(mE)
    if mE == "Cash" or mE == "Lucky Reroll" then
        Bc.AuraMode = mE
    end
end
local function fn1482(fj)
    CW[fj] = nil
end
local function fn1533()
    local J2 = {}
    if type(CY.ownedChoppers) == "table" then
        for k, v in pairs(CY.ownedChoppers) do
            local J3_1 = v == true and type(k) == "string"
            if J3_1 then
                J2[k] = true
            elseif type(v) == "string" then
                J2[v] = true
            end
        end
    end
    local J3_2 = Bv and type(Bv.StarterId) == "string"
    if J3_2 then
        J2[Bv.StarterId] = true
    end
    return J2
end
AL = nil
AM = nil
AN = nil
R4_25 = nil
R4_9 = nil
AQ = nil
AR = nil
AS = nil
AT = nil
connection = nil
AV = nil
AW = nil
AY = nil
AZ = nil
A_ = nil
R4_18 = nil
R4_2 = nil
A2 = nil
A3 = nil
A4 = nil
A5 = nil
A6 = nil
A7 = nil
A8 = nil
A9 = nil
Ba = nil
Bb = nil
Bc = nil
R4_12 = nil
Be = nil
Bf = nil
Bg = nil
Bi = nil
Bj = nil
Bk = nil
Bl = nil
Bm = nil
Bn = nil
Bo = nil
R4_21 = nil
R4_5 = nil
Br = nil
Bs = nil
Bt = nil
Bu = nil
Bv = nil
Bw = nil
local Players, AX, Bh
Bx = nil
By = nil
BA = nil
BB = nil
R4_14 = nil
BD = nil
BE = nil
BF = nil
BG = nil
BH = nil
BJ = nil
BK = nil
BL = nil
BN = nil
R4_24 = nil
R4_7 = nil
BQ = nil
BR = nil
BS = nil
BT = nil
BU = nil
BV = nil
BW = nil
BX = nil
BY = nil
LocalPlayer = nil
B_ = nil
R4_16 = nil
B1 = nil
B2 = nil
B3 = nil
connection2 = nil
B5 = nil
B7 = nil
B9 = nil
Ca = nil
Cb = nil
R4_10 = nil
Ce = nil
Cf = nil
Cg = nil
Ci = nil
local Bz, BI, BM, Workspace, B8, Lighting, Ch, TeleportService
Ck = nil
Cl = nil
Cn = nil
Co = nil
CoreGui = nil
R4_3 = nil
Cr = nil
Cs = nil
Ct = nil
Cu = nil
Cw = nil
Cx = nil
Cy = nil
Cz = nil
CA = nil
R4_13 = nil
CD = nil
CE = nil
CF = nil
CH = nil
CJ = nil
CL = nil
CM = nil
R4_22 = nil
CQ = nil
CR = nil
CS = nil
CT = nil
CV = nil
CW = nil
CX = nil
CY = nil
local GuiService, HttpService, VirtualUser, UserInputService, RunService
local Cm
GuiService = nil
HttpService = nil
local CG
VirtualUser = nil
UserInputService = nil
local CN
RunService = nil
local CU
if not game:IsLoaded() then
    game.Loaded:Wait()
end
Players, RunService, UserInputService, VirtualUser, HttpService, GuiService, CoreGui, TeleportService, Lighting, Workspace, LocalPlayer, R4_24 = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
Players = game:GetService("Players")
local R4_15 = game:GetService("ReplicatedStorage")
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
local R4_29 = "OuroborosChopTreesForTreasure"
R4_24 = fns.fn15
if getgenv then
    getgenv().gethui = R4_24
end
Bs, AL, CV, CQ, CL, CJ, CD, Cx, Cr, Cm, Cg, B9, R4_16, BV, BQ, BK, BF, BA, Bu, Bm, Bh, Bc, BH, BB, Bv, Bo, Bi, Be, A9, R4_1, R4_37, B8, A7, AT, A8, AM, R4_31 = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
if (false and (R4_1 and false) and (Bi or R4_1 or Bi and false) and (Bi and false and false or 0.4 and (Bi or 96)) or (not Bi and 96 or (Bi or B9) or (not R4_1 or false) and R4_1) and (2.5 and (B9 or R4_1 or 96))) and not (false and (R4_1 and false) and (Bi or R4_1 or Bi and false) and (Bi and false and false or 0.4 and (Bi or 96)) or (not Bi and 96 or (Bi or B9) or (not R4_1 or false) and R4_1) and (2.5 and (B9 or R4_1 or 96))) then
    pcall(fns.fn292)
    AL = function(t)
        local DB
        local Dz
        local DA
        Dz = nil
        DA = nil
        DB = nil
        local DC = t ~= ""
        local DD = type(t) == "string" and DC
        assert(DD, "A namespace is required")
        assert(type(getgenv) == "function", "getgenv is unavailable")
        Dz = getgenv()
        assert(type(Dz) == "table", "getgenv did not return a table")
        local DC_2 = Dz[t]
        if DC_2 ~= nil then
            local DD_2 = type(DC_2) == "table" and type(DC_2.Unload) == "function"
            assert(DD_2, "Namespace is occupied")
            DC_2.Unload()
            assert(Dz[t] == nil, "Previous instance did not release its namespace")
        end
        DA = {}
        DB = { State = {}, Unloaded = false }
        DB.Track = function(z)
            assert(type(z) == "function", "Cleanup must be callable")
            if DB.Unloaded then
                z()
            else
                table.insert(DA, z)
            end
            return z
        end
        DB.Unload = function()
            local Dp_2
            local Do_2
            if DB.Unloaded then
                return
            end
            DB.Unloaded = true
            local Dm = {}
            local Dt = #DA
            local Ds = -1
            while false and Dt <= 1 or true and Dt >= 1 do
                local Du = Dt
                local Dn_2 = table.remove(DA, Du)
                Do_2, Dp_2 = pcall(Dn_2)
                if not Do_2 then
                    table.insert(Dm, tostring(Dp_2))
                end
                Dt += Ds
            end
            table.clear(DB.State)
            if #Dm > 0 then
                error("Cleanup incomplete: " .. table.concat(Dm, "; "), 0)
            end
            if Dz[t] == DB then
                Dz[t] = nil
            end
        end
        Dz[t] = DB
        return DB
    end
else
    pcall(fns.fn292)
    R4_37 = function(t)
        local DB
        local Dz
        local DA
        Dz = nil
        DA = nil
        DB = nil
        local DC = t ~= ""
        local DD = type(t) == "string" and DC
        assert(DD, "A namespace is required")
        assert(type(getgenv) == "function", "getgenv is unavailable")
        Dz = getgenv()
        assert(type(Dz) == "table", "getgenv did not return a table")
        local DC_1 = Dz[t]
        if DC_1 ~= nil then
            local DD_1 = type(DC_1) == "table" and type(DC_1.Unload) == "function"
            assert(DD_1, "Namespace is occupied")
            DC_1.Unload()
            assert(Dz[t] == nil, "Previous instance did not release its namespace")
        end
        DA = {}
        DB = { State = {}, Unloaded = false }
        DB.Track = function(z)
            assert(type(z) == "function", "Cleanup must be callable")
            if DB.Unloaded then
                z()
            else
                table.insert(DA, z)
            end
            return z
        end
        DB.Unload = function()
            local Dp_1
            local Do_1
            if DB.Unloaded then
                return
            end
            DB.Unloaded = true
            local Dm = {}
            local Dt = #DA
            local Ds = -1
            while false and Dt <= 1 or true and Dt >= 1 do
                local Du = Dt
                local Dn_1 = table.remove(DA, Du)
                Do_1, Dp_1 = pcall(Dn_1)
                if not Do_1 then
                    table.insert(Dm, tostring(Dp_1))
                end
                Dt += Ds
            end
            table.clear(DB.State)
            if #Dm > 0 then
                error("Cleanup incomplete: " .. table.concat(Dm, "; "), 0)
            end
            if Dz[t] == DB then
                Dz[t] = nil
            end
        end
        Dz[t] = DB
        return DB
    end
end
B8 = function(M, N)
    local DJ = type(M) == "table" and type(M.Track) == "function"
    assert(DJ, "FeatureAPI required")
    local DJ_1 = type(N) == "table" and type(N.OnUnload) == "function"
    assert(DJ_1, "UI library required")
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
Bs = R4_37(R4_29)
local R4_36 = fns.fn877
A7 = fns.fn1192
AT = fns.fn94
AL = R4_36(R4_15)
CV = R4_36(Workspace)
CQ = 0.2
CL = 4
CJ = 3.5
CD = 2.5
Cx = 60
Cr = 3
Cm = 4
Cg = 4
B9 = 0.4
R4_16 = 12
BV = 6
BQ = 4
BK = 3
BF = 5
BA = 1.5
Bu = 2
Bm = 10
if (R4_31 or A9) and (false or R4_31) and (not A9 and A9 or false and A9) or not ((R4_31 or A9) and (false or R4_31) and (not A9 and A9 or false and A9)) then
    Bh = 8
    Bc = Bs.State
    Bc.AutoChop = false
    Bc.AutoLoot = false
    Bc.AutoSell = false
    Bc.AutoBuyChoppers = false
    Bc.AutoEquipChopper = false
    Bc.AutoBuyUpgrades = false
    Bc.AutoRebirth = false
    Bc.AutoRollAura = false
    Bc.AutoTrain = false
    Bc.AutoCraft = false
    Bc.AutoEquipArtifact = false
    Bc.ChopZones = {}
    Bc.CraftIds = {}
    Bc.LootRarities = {}
    Bc.SellRarities = {}
    Bc.UpgradeIds = {}
    Bc.LootRadius = 120
    Bc.LootTeleport = false
    Bc.SellAtCount = 1
    Bc.AuraMode = "Cash"
    Bc.AuraKeepBest = true
    Bc.TrainArea = ""
    Bc.Status = "Idle"
    Bc.Chopped = 0
    Bc.Looted = 0
    Bc.Sold = 0
    Bc.Crafted = 0
    A8 = fns.fn523
else
    Bs = 8
    Bh = A8.State
    Bh.AutoChop = false
    Bh.AutoLoot = false
    Bh.AutoSell = false
    Bh.AutoBuyChoppers = false
    Bh.AutoEquipChopper = false
    Bh.AutoBuyUpgrades = false
    Bh.AutoRebirth = false
    Bh.AutoRollAura = false
    Bh.AutoTrain = false
    Bh.AutoCraft = false
    Bh.AutoEquipArtifact = false
    Bh.ChopZones = {}
    Bh.CraftIds = {}
    Bh.LootRarities = {}
    Bh.SellRarities = {}
    Bh.UpgradeIds = {}
    Bh.LootRadius = 120
    Bh.LootTeleport = false
    Bh.SellAtCount = 1
    Bh.AuraMode = "Cash"
    Bh.AuraKeepBest = true
    Bh.TrainArea = ""
    Bh.Status = "Idle"
    Bh.Chopped = 0
    Bh.Looted = 0
    Bh.Sold = 0
    Bh.Crafted = 0
    Bc = fns.fn523
end
Bs.GetStatus = fns.fn625
AM = function(aA, aB, aC)
    local D__1
    local DZ_1
    if not aA then
        return nil
    end
    DZ_1, D__1 = pcall(function()
        local DX = aC or 20
        return aA:WaitForChild(aB, DX)
    end)
    return DZ_1 and D__1 or nil
end
R4_31 = fn1361
local R4_30 = AM(AL, "Shared")
BH = R4_31(AM(R4_30, "TreeZonesData"))
BB = R4_31(AM(R4_30, "TreasureData"))
Bv = R4_31(AM(R4_30, "ChoppersData"))
Bo = R4_31(AM(R4_30, "UpgradesData"))
Bi = R4_31(AM(R4_30, "AurasData"))
Be = R4_31(AM(R4_30, "ArtifactsData"))
A9 = R4_31(AM(R4_30, "PlayerLevels"))
R4_1 = AM(AM(LocalPlayer, "PlayerScripts"), "Client")
R4_36 = R4_1 and R4_1:FindFirstChild("TrainingSystem")
AQ = R4_31(R4_36)
R4_36 = R4_1 and R4_1:FindFirstChild("CurrentZone")
CX = R4_31(R4_36)
R4_36 = R4_1 and R4_1:FindFirstChild("TreasureDrops")
CN, B3, BW, R4_30, BM, BJ, BD, Bx, R4_5, Bk, Bg, Bb, A4, AY, R4_17, AN, CY, CS, Cz, Cu, CH, B5, BY, A6, A_, R4_3, Ck, Ce, BU, R4_37, R4_15, R4_22, A5, CT, R4_10, By, R4_18, R4_13, Cf, R4_7, R4_2, CE, Ca, BL, Bn, AV, CM, Ct, B1, R4_14, Co, B7 = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
R4_29 = 61
repeat
    R4_1 = (R4_29 * 13 + 19) % 22 + 1
    if R4_1 <= 11 then
        if R4_1 <= 6 then
            if R4_1 <= 3 then
                if R4_1 <= 2 then
                    if R4_1 <= 1 then
                        if (R4_29 * 3 + 3) * 9 % 4 == ((R4_29 * 3 + 3) * 9 + 11) % 4 then
                            R4_15 = BW("ChopTreeHit", "RemoteEvent")
                            B3 = BW("LootTreasure", "RemoteFunction")
                        else
                            B3 = R4_15("ChopTreeHit", "RemoteEvent")
                            BW = R4_15("LootTreasure", "RemoteFunction")
                        end
                        R4_29 = (R4_29 + 127) % 176
                    else
                        local TL = bit32.rrotate(bit32.bxor(bit32.lrotate(R4_29, 15), string.byte(tostring(Bn))), 26)
                        if bit32.bxor(bit32.bxor(bit32.bxor(bit32.bxor(bit32.band(TL, 3228462073), 1632489735), (bit32.bxor(bit32.band(TL, 1066505222), 3458433761))), 1632489735), 3458433761) ~= TL then
                            R4_15 = R4_30("TreasureDrop", "RemoteEvent")
                        else
                            R4_30 = R4_15("TreasureDrop", "RemoteEvent")
                        end
                        R4_29 = (R4_29 + 149) % 176
                    end
                else
                    R4_20 = (vector.create((R4_29 * 1 + 4) % 11 + 1, (R4_29 * 10 + 7) % 13 + 1, (R4_29 * 2 + 14) % 17 + 1))
                    R4_4 = (vector.create((R4_29 * 7 + 9) % 11 + 1, (R4_29 * 3 + 10) % 13 + 1, (R4_29 * 15 + 2) % 17 + 1))
                    local Tk = vector.dot(R4_20, R4_4)
                    if Tk * Tk >= vector.dot(R4_20, R4_20) * vector.dot(R4_4, R4_4) + 1 then
                        BJ = Bx("EndChopRun", "RemoteEvent")
                        R4_15 = Bx("SellTreasure", "RemoteEvent")
                        BM = Bx("BuyChopper", "RemoteEvent")
                        BD = Bx("EquipChopper", "RemoteEvent")
                    else
                        BM = R4_15("EndChopRun", "RemoteEvent")
                        BJ = R4_15("SellTreasure", "RemoteEvent")
                        BD = R4_15("BuyChopper", "RemoteEvent")
                        Bx = R4_15("EquipChopper", "RemoteEvent")
                    end
                    R4_29 = (R4_29 + 105) % 176
                end
            elseif R4_1 <= 5 then
                if R4_1 <= 4 then
                    R4_20 = (vector.create((R4_29 * 3 + 4) % 11 + 1, (R4_29 * 4 + 11) % 13 + 1, (R4_29 * 8 + 1) % 17 + 1))
                    R4_4 = (vector.create((R4_29 * 7 + 7) % 11 + 1, (R4_29 * 11 + 13) % 13 + 1, (R4_29 * 5 + 8) % 17 + 1))
                    local To = vector.cross(R4_20, R4_4)
                    local Tp = vector.dot(R4_20, R4_4)
                    if vector.dot(To, To) + Tp * Tp == vector.dot(R4_20, R4_20) * vector.dot(R4_4, R4_4) then
                        R4_5 = R4_15("BuyUpgrade", "RemoteFunction")
                        Bk = R4_15("RebirthFunc", "RemoteFunction")
                    else
                        R4_15 = Bk("BuyUpgrade", "RemoteFunction")
                        R4_5 = Bk("RebirthFunc", "RemoteFunction")
                    end
                    R4_29 = (R4_29 + 17) % 176
                else
                    R4_20 = { "cpb", "wybhfjqrdmv", "bnypkhht", "uaeq", "qdstrqbry", "vmlzxjuyotnk", "tpsn", "widraisxiyl" }
                    if R4_20[(R4_29 * 37 + 64) % 8 + 1] <= R4_20[(R4_29 * 37 + 64) % 8 + 1] then
                        Bg = R4_15("SpinAura", "RemoteFunction")
                        Bb = R4_15("ChooseRolledAura", "RemoteEvent")
                        A4 = R4_15("CraftArtifact", "RemoteFunction")
                    else
                        Bb = A4("SpinAura", "RemoteFunction")
                        R4_15 = A4("ChooseRolledAura", "RemoteEvent")
                        Bg = A4("CraftArtifact", "RemoteFunction")
                    end
                    R4_29 = (R4_29 + 149) % 176
                end
            else
                local Tw = bit32.rrotate(bit32.bxor(bit32.lrotate(R4_29, 15), string.byte(tostring(Bx))), 20)
                if bit32.bxor(bit32.lrotate(bit32.bxor(Tw, 2130413702), 16), 2290515707) == bit32.lrotate(Tw, 16) then
                    AY = R4_15("EquipArtifact", "RemoteEvent")
                else
                    R4_15 = AY("EquipArtifact", "RemoteEvent")
                end
                R4_29 = (R4_29 + 127) % 176
            end
        elseif R4_1 <= 9 then
            if R4_1 <= 8 then
                if R4_1 <= 7 then
                    if ((not CS or not Bx or AY and not Bg or (not Bx or not CS) and (Bx or not A6)) and ((CS or AY) and (Bg or not Bx) and (not AY and Bx and (A6 and Bx))) or (not CS or not Bg) and (not Bx or not AY) and ((Bx or not Bg) and (AY and not A6)) and (CS and CS and (CS and not Bx) or (A6 and not CS or A6 and not Bg))) and not ((not CS or not Bx or AY and not Bg or (not Bx or not CS) and (Bx or not A6)) and ((CS or AY) and (Bg or not Bx) and (not AY and Bx and (A6 and Bx))) or (not CS or not Bg) and (not Bx or not AY) and ((Bx or not Bg) and (AY and not A6)) and (CS and CS and (CS and not Bx) or (A6 and not CS or A6 and not Bg))) then
                        R4_15 = R4_17("AxeDataSync", "RemoteEvent")
                    else
                        R4_17 = R4_15("AxeDataSync", "RemoteEvent")
                    end
                    R4_29 = (R4_29 + 83) % 176
                else
                    R4_20 = { "kakbt", "vpdhbv", "fjhnuldtbx", "cto", "qfxvc", "nthmuuk", "obwwwfauhm" }
                    local Tv = R4_29
                    R4_4 = R4_20[Tv % 7 + 1]
                    if R4_4:len() >= R4_4:reverse():rep(Tv % 3 + 2):len() then
                        R4_22 = false
                        R4_15 = {}
                        AN = 0
                        CS = function(bq, ...)
                            local Ee
                            local Ec
                            local Ef
                            local Ed
                            Ec = nil
                            Ed = nil
                            Ee = nil
                            Ef = nil
                            if not bq then
                                return false, nil
                            end
                            Ed = table.pack(...)
                            Ef, Ec, Ee = false, false, nil
                            task.spawn(function()
                                local bz, bA = pcall(function()
                                    return bq:InvokeServer(table.unpack(Ed, 1, Ed.n))
                                end)
                                Ec = bz
                                Ee = bA
                                Ef = true
                            end)
                            local Eg = os.clock() + Bh
                            while true do
                                local Eh = not Ef and os.clock() < Eg and AT()
                                if Eh then
                                    task.wait(0.1)
                                    continue
                                end
                                break
                            end
                            if not Ef then
                                return false, nil
                            end
                            return Ec, Ee
                        end
                        CY = function(bJ, ...)
                            local Ej
                            Ej = nil
                            if not bJ then
                                return false
                            end
                            Ej = table.pack(...)
                            return (pcall(function()
                                bJ:FireServer(table.unpack(Ej, 1, Ej.n))
                            end))
                        end
                    else
                        AN = R4_15("RequestSync", "RemoteEvent")
                        CY = {}
                        CS = 0
                        R4_22 = function(bq, ...)
                            local Ee
                            local Ec
                            local Ef
                            local Ed
                            Ec = nil
                            Ed = nil
                            Ee = nil
                            Ef = nil
                            if not bq then
                                return false, nil
                            end
                            Ed = table.pack(...)
                            Ef, Ec, Ee = false, false, nil
                            task.spawn(function()
                                local bz, bA = pcall(function()
                                    return bq:InvokeServer(table.unpack(Ed, 1, Ed.n))
                                end)
                                Ec = bz
                                Ee = bA
                                Ef = true
                            end)
                            local Eg = os.clock() + Bh
                            while true do
                                local Eh = not Ef and os.clock() < Eg and AT()
                                if Eh then
                                    task.wait(0.1)
                                    continue
                                end
                                break
                            end
                            if not Ef then
                                return false, nil
                            end
                            return Ec, Ee
                        end
                        A5 = function(bJ, ...)
                            local Ej
                            Ej = nil
                            if not bJ then
                                return false
                            end
                            Ej = table.pack(...)
                            return (pcall(function()
                                bJ:FireServer(table.unpack(Ej, 1, Ej.n))
                            end))
                        end
                    end
                    R4_29 = (R4_29 + 149) % 176
                end
            else
                if (R4_29 * 3 + 4) * 5 % 4 == ((R4_29 * 3 + 4) * 5 + 6) % 4 then
                    By = fns.fn1083
                    R4_18 = fns.fn540
                    CT = fn1312
                    R4_10 = fns.fn550
                else
                    CT = fns.fn1083
                    R4_10 = fns.fn540
                    By = fn1312
                    R4_18 = fns.fn550
                end
                R4_29 = (R4_29 + 127) % 176
            end
        elseif R4_1 <= 10 then
            R4_20 = (vector.create((R4_29 * 1 + 9) % 11 + 1, (R4_29 * 4 + 11) % 13 + 1, (R4_29 * 11 + 12) % 17 + 1))
            local U4 = vector.floor(R4_20) + vector.ceil(R4_20 * -1)
            if vector.dot(U4, U4) == 0 then
                R4_13 = fn1419
                Cf = fns.fn1072
                R4_7 = fns.fn508
                R4_2 = fns.fn647
                CE = fns.fn961
            else
                CE = fn1419
                R4_13 = fns.fn1072
                Cf = fns.fn508
                R4_7 = fns.fn647
                R4_2 = fns.fn961
            end
            R4_29 = (R4_29 + 83) % 176
        else
            R4_20 = (vector.create((R4_29 * 3 + 9) % 11 + 1, (R4_29 * 3 + 1) % 13 + 1, (R4_29 * 8 + 4) % 17 + 1))
            R4_4 = (vector.create((R4_29 * 3 + 9) % 11 + 1, (R4_29 * 5 + 8) % 13 + 1, (R4_29 * 6 + 16) % 17 + 1))
            R4_32 = (vector.create((R4_29 * 4 + 6) % 11 + 1, (R4_29 * 4 + 1) % 13 + 1, (R4_29 * 13 + 14) % 17 + 1))
            R4_23 = (vector.create((R4_29 * 2 + 3) % 11 + 1, (R4_29 * 4 + 5) % 13 + 1, (R4_29 * 15 + 3) % 17 + 1))
            if vector.dot(vector.cross(R4_20, R4_4), (vector.cross(R4_32, R4_23))) == vector.dot(R4_20, R4_32) * vector.dot(R4_4, R4_23) - vector.dot(R4_20, R4_23) * vector.dot(R4_4, R4_32) then
                Ca = fns.fn306
                BL = fn1329
                Bn = fn1367
            else
                Bn = fns.fn306
                Ca = fn1329
                BL = fn1367
            end
            R4_29 = (R4_29 + 149) % 176
        end
    elseif R4_1 <= 17 then
        if R4_1 <= 14 then
            if R4_1 <= 13 then
                if R4_1 <= 12 then
                    if not R4_5 and B1 or not B1 and not B1 or not B1 and R4_5 and (not R4_5 and B1) or not (not R4_5 and B1 or not B1 and not B1 or not B1 and R4_5 and (not R4_5 and B1)) then
                        AV = fns.fn496
                        CM = fns.fn31
                        Ct = fns.fn360
                        B1 = fns.fn748
                    else
                        B1 = fns.fn496
                        Ct = fns.fn31
                        CM = fns.fn360
                        AV = fns.fn748
                    end
                    R4_29 = (R4_29 + 127) % 176
                else
                    R4_20 = (vector.create((R4_29 * 2 + 6) % 11 + 1, (R4_29 * 11 + 13) % 13 + 1, (R4_29 * 3 + 8) % 17 + 1))
                    R4_4 = (vector.create((R4_29 * 1 + 4) % 11 + 1, (R4_29 * 2 + 1) % 13 + 1, (R4_29 * 9 + 13) % 17 + 1))
                    local Tx = vector.dot(R4_20, R4_4)
                    if Tx * Tx >= vector.dot(R4_20, R4_20) * vector.dot(R4_4, R4_4) + 1 then
                        Cz = fns.fn617
                        R4_14.Support = fns.fn750
                        Bs = {}
                    else
                        R4_14 = fns.fn617
                        Bs.Support = fns.fn750
                        Cz = {}
                    end
                    R4_29 = (R4_29 + 61) % 176
                end
            else
                R4_20 = (vector.create((R4_29 * 6 + 9) % 11 + 1, (R4_29 * 8 + 12) % 13 + 1, (R4_29 * 9 + 8) % 17 + 1))
                R4_4 = (vector.create((R4_29 * 5 + 1) % 11 + 1, (R4_29 * 4 + 4) % 13 + 1, (R4_29 * 11 + 7) % 17 + 1))
                R4_32 = (vector.create((R4_29 * 5 + 5) % 11 + 1, (R4_29 * 10 + 9) % 13 + 1, (R4_29 * 2 + 15) % 17 + 1))
                R4_23 = (vector.create((R4_29 * 5 + 8) % 11 + 1, (R4_29 * 8 + 10) % 13 + 1, (R4_29 * 10 + 1) % 17 + 1))
                if vector.dot(vector.cross(R4_20, R4_4), (vector.cross(R4_32, R4_23))) == vector.dot(R4_20, R4_32) * vector.dot(R4_4, R4_23) - vector.dot(R4_20, R4_23) * vector.dot(R4_4, R4_32) then
                    Cu = {}
                    Co = fns.fn1171
                else
                    Co = {}
                    Cu = fns.fn1171
                end
                R4_29 = (R4_29 + 171) % 176
            end
        elseif R4_1 <= 16 then
            if R4_1 <= 15 then
                R4_20 = {
                    "snr",
                    "kdebvtljetiv",
                    "iuynkrucgj",
                    "iaoa",
                    "omwte",
                    "tgcjddgme",
                    "kusrav",
                    "ilty",
                    "gaf",
                    "ddqyvmeikvt",
                    "bpajmgjlx",
                    "snf",
                    "svawoepbrym",
                    "teaq"
                }
                if R4_20[(R4_29 * 42 + 45) % 14 + 1] <= R4_20[(R4_29 * 42 + 45) % 14 + 1] then
                    Bs.ChopZoneValues = fn1298
                    Bs.RefreshChopZones = fns.fn843
                    CH = {}
                    Bs.RarityValues = fns.fn257
                    B5 = {}
                    BY = {}
                else
                    BY.ChopZoneValues = fn1298
                    BY.RefreshChopZones = fns.fn843
                    Bs = {}
                    BY.RarityValues = fns.fn257
                    CH = {}
                    B5 = {}
                end
                R4_29 = (R4_29 + 149) % 176
            else
                if (R4_29 * 3 + 1) * 13 % 4 == ((R4_29 * 3 + 1) * 13 + 12) % 4 then
                    Bs.UpgradeValues = fn1429
                    A6 = {}
                else
                    A6.UpgradeValues = fn1429
                    Bs = {}
                end
                R4_29 = (R4_29 + 83) % 176
            end
        else
            if R4_29 * 74246017 + 1 + 7 >= R4_29 * 74246017 + 1 + 7 + 3 then
                Bs = {}
                A_.CraftValues = fns.fn533
                Ck = {}
                R4_3 = {}
            else
                A_ = {}
                Bs.CraftValues = fns.fn533
                R4_3 = {}
                Ck = {}
            end
            R4_29 = (R4_29 + 17) % 176
        end
    elseif R4_1 <= 20 then
        if R4_1 <= 19 then
            if R4_1 <= 18 then
                R4_20 = (vector.create((R4_29 * 5 + 9) % 11 + 1, (R4_29 * 4 + 9) % 13 + 1, (R4_29 * 12 + 17) % 17 + 1))
                R4_4 = (vector.create((R4_29 * 4 + 9) % 11 + 1, (R4_29 * 9 + 10) % 13 + 1, (R4_29 * 2 + 5) % 17 + 1))
                local Wo = vector.cross(R4_20, R4_4)
                local Wp = vector.dot(R4_20, R4_4)
                if vector.dot(Wo, Wo) + Wp * Wp == vector.dot(R4_20, R4_20) * vector.dot(R4_4, R4_4) + 4 then
                    Co = { Train6 = 13, Train1 = 0, Train3 = 5, Train5 = 11, Train2 = 2, Train7 = 15, Train4 = 8 }
                else
                    Ce = { Train1 = 0, Train2 = 2, Train3 = 5, Train4 = 8, Train5 = 11, Train6 = 13, Train7 = 15 }
                end
                R4_29 = (R4_29 + 105) % 176
            else
                R4_20 = (vector.create((R4_29 * 1 + 1) % 11 + 1, (R4_29 * 8 + 12) % 13 + 1, (R4_29 * 1 + 6) % 17 + 1))
                R4_4 = (vector.create((R4_29 * 3 + 6) % 11 + 1, (R4_29 * 4 + 2) % 13 + 1, (R4_29 * 13 + 15) % 17 + 1))
                R4_32 = (vector.create((R4_29 * 5 + 4) % 11 + 1, (R4_29 * 8 + 13) % 13 + 1, (R4_29 * 12 + 6) % 17 + 1))
                R4_23 = (vector.create((R4_29 * 3 + 4) % 5 + 1, (R4_29 * 2 + 4) % 7 + 1, (R4_29 * 2 + 3) % 9 + 1))
                if vector.dot(vector.cross(R4_20, (vector.cross(R4_4, R4_32))), R4_23) == vector.dot(R4_4 * vector.dot(R4_20, R4_32) - R4_32 * vector.dot(R4_20, R4_4), R4_23) then
                    B7 = fns.fn397
                    Bs.TrainAreaValues = fns.fn897
                    Bs.RefreshTrainAreas = fns.fn46
                    BU = {}
                else
                    BU = fns.fn397
                    B7.TrainAreaValues = fns.fn897
                    B7.RefreshTrainAreas = fns.fn46
                    Bs = {}
                end
                R4_29 = (R4_29 + 171) % 176
            end
        else
            if R4_29 * 48252585 + 8 + 5 >= R4_29 * 48252585 + 8 + 5 + 5 then
                R4_30 = R4_37
            else
                R4_37 = R4_30
            end
            R4_29 = (R4_29 + 149) % 176
        end
    elseif R4_1 <= 21 then
        if Bn or CH or (Bn or Bn) or (Bn or R4_5) and (CH or R4_5) or not (Bn or CH or (Bn or Bn) or (Bn or R4_5) and (CH or R4_5)) then
            CN = R4_31(R4_36)
        else
            R4_36 = R4_31(CN)
        end
        R4_29 = (R4_29 + 149) % 176
    else
        R4_1 = (vector.create((R4_29 * 4 + 7) % 11 + 1, (R4_29 * 10 + 6) % 13 + 1, (R4_29 * 5 + 8) % 17 + 1))
        R4_20 = (vector.create((R4_29 * 5 + 6) % 11 + 1, (R4_29 * 3 + 5) % 13 + 1, (R4_29 * 3 + 1) % 17 + 1))
        local UW = vector.dot(R4_1, R4_20)
        if UW * UW <= vector.dot(R4_1, R4_1) * vector.dot(R4_20, R4_20) then
            R4_15 = fns.fn1077
        else
            A4 = fns.fn1077
        end
        R4_29 = (R4_29 + 61) % 176
    end
until (R4_29 * 105 + 137) % 176 == 74
if R4_37 then
    R4_37 = BB
end
if R4_37 then
    R4_36 = 0
    repeat
        if R4_36 * 65253087 + 10 + 4 >= R4_36 * 65253087 + 10 + 4 + 1 then
            BB = type(R4_37.BY_ID) == "table"
        else
            R4_37 = type(BB.BY_ID) == "table"
        end
        R4_36 = (R4_36 + 1) % 4
    until (R4_36 * 3 + 3) % 4 == 2
end
if R4_37 then
    connection = nil
    R4_36 = 0
    repeat
        R4_29 = (R4_36 * 1 + 0) % 2 + 1
        if R4_29 <= 1 then
            if (R4_36 * 2 + 6) * 16 % 3 == ((R4_36 * 2 + 6) * 16 + 5) % 3 then
                R4_30 = connection.OnClientEvent:Connect(onOnClientEvent)
            else
                connection = R4_30.OnClientEvent:Connect(onOnClientEvent)
            end
            R4_36 = (R4_36 + 5) % 8
        else
            R4_29 = {
                "nsdexzi",
                "egmjkl",
                "xaah",
                "njvw",
                "hptxu",
                "ypimrfnc",
                "lnsykqik",
                "hwrci",
                "ujmiqg",
                "ogckoby",
                "uhavknngz",
                "gsunjoe",
                "ygf"
            }
            if R4_29[(R4_36 * 65 + 45) % 13 + 1] < R4_29[(R4_36 * 65 + 45) % 13 + 1] then
                Bs.Track(fns.fn645)
            else
                Bs.Track(fns.fn645)
            end
            R4_36 = (R4_36 + 5) % 8
        end
    until (R4_36 * 5 + 5) % 8 == 7
end
CW, Bw, R4_21, Bj, Bf, AS, Bz, CR, R4_12, R4_9, Cy, B2, Ba, BN, AZ, BS, R4_25, CU, Br, A2, CG, Ch, BI, AX, BX, Cl, B_, Bl, CF, BR, A3, Ci, CA, AR, Cn, Cs, BG, AW, Cb, BE, Cw, BT, Bt = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
R4_29 = 131
repeat
    R4_36 = (R4_29 * 5 + 13) % 17 + 1
    if R4_36 <= 9 then
        if R4_36 <= 5 then
            if R4_36 <= 3 then
                if R4_36 <= 2 then
                    if R4_36 <= 1 then
                        R4_15 = (vector.create((R4_29 * 3 + 5) % 11 + 1, (R4_29 * 7 + 13) % 13 + 1, (R4_29 * 7 + 10) % 17 + 1))
                        R4_37 = (vector.create((R4_29 * 5 + 7) % 11 + 1, (R4_29 * 6 + 4) % 13 + 1, (R4_29 * 3 + 6) % 17 + 1))
                        local TD = vector.cross(R4_15, R4_37)
                        local TE = vector.dot(R4_15, R4_37)
                        if vector.dot(TD, TD) + TE * TE == vector.dot(R4_15, R4_15) * vector.dot(R4_37, R4_37) then
                            AW = fns.fn504
                        else
                            AX = fns.fn504
                        end
                        R4_29 = (R4_29 + 126) % 136
                    else
                        R4_15 = (vector.create((R4_29 * 6 + 1) % 11 + 1, (R4_29 * 8 + 13) % 13 + 1, (R4_29 * 11 + 4) % 17 + 1))
                        R4_37 = (vector.create((R4_29 * 5 + 3) % 11 + 1, (R4_29 * 5 + 11) % 13 + 1, (R4_29 * 1 + 17) % 17 + 1))
                        R4_30 = (vector.create((R4_29 * 1 + 5) % 11 + 1, (R4_29 * 4 + 9) % 13 + 1, (R4_29 * 7 + 5) % 17 + 1))
                        R4_1 = (vector.create((R4_29 * 5 + 7) % 5 + 1, (R4_29 * 4 + 1) % 7 + 1, (R4_29 * 1 + 6) % 9 + 1))
                        if vector.dot(vector.cross(R4_15, (vector.cross(R4_37, R4_30))), R4_1) == vector.dot(R4_37 * vector.dot(R4_15, R4_30) - R4_30 * vector.dot(R4_15, R4_37), R4_1) + 4 then
                            Cb.SetAutoRollAura = fns.fn440
                            Cb.SetAuraMode = fn1453
                            Cb.SetAuraKeepBest = fns.fn1065
                            Bs = fns.fn86
                        else
                            Bs.SetAutoRollAura = fns.fn440
                            Bs.SetAuraMode = fn1453
                            Bs.SetAuraKeepBest = fns.fn1065
                            Cb = fns.fn86
                        end
                        R4_29 = (R4_29 + 58) % 136
                    end
                else
                    R4_15 = (vector.create((R4_29 * 4 + 5) % 11 + 1, (R4_29 * 1 + 12) % 13 + 1, (R4_29 * 6 + 9) % 17 + 1))
                    local Ts = vector.floor(R4_15) + vector.ceil(R4_15 * -1)
                    if vector.dot(Ts, Ts) == 1 then
                        Cw = fns.fn74
                        BT.SetAutoCraft = fns.fn239
                        BT.SetCraftIds = fns.fn579
                        BE = fns.fn903
                        Bs = fns.fn1092
                    else
                        BE = fns.fn74
                        Bs.SetAutoCraft = fns.fn239
                        Bs.SetCraftIds = fns.fn579
                        Cw = fns.fn903
                        BT = fns.fn1092
                    end
                    R4_29 = (R4_29 + 7) % 136
                end
            elseif R4_36 <= 4 then
                if ((not AS or not AS) and (not BR or AZ) or (Cb or AS) and (not Ba and Cb)) and (AZ and AZ and (BR or Cb) or not Ba and BR and (Ba or AS)) or ((Cy or not AS or Cy and not AS) and (Cb and not Ba and (BR and not AS)) or (Cb and BR or (not BR or AZ)) and (not Cy or Cy or not AS and not BR)) or not (((not AS or not AS) and (not BR or AZ) or (Cb or AS) and (not Ba and Cb)) and (AZ and AZ and (BR or Cb) or not Ba and BR and (Ba or AS)) or ((Cy or not AS or Cy and not AS) and (Cb and not Ba and (BR and not AS)) or (Cb and BR or (not BR or AZ)) and (not Cy or Cy or not AS and not BR))) then
                    Bs.SetAutoEquipArtifact = fns.fn796
                    Bt = fns.fn893
                else
                    Bt.SetAutoEquipArtifact = fns.fn796
                    Bs = fns.fn893
                end
                R4_29 = (R4_29 + 109) % 136
            else
                R4_15 = (vector.create((R4_29 * 5 + 2) % 11 + 1, (R4_29 * 10 + 4) % 13 + 1, (R4_29 * 11 + 9) % 17 + 1))
                R4_37 = (vector.create((R4_29 * 4 + 2) % 11 + 1, (R4_29 * 6 + 8) % 13 + 1, (R4_29 * 6 + 9) % 17 + 1))
                R4_30 = (vector.create((R4_29 * 1 + 9) % 11 + 1, (R4_29 * 2 + 4) % 13 + 1, (R4_29 * 14 + 2) % 17 + 1))
                R4_1 = (vector.create((R4_29 * 3 + 3) % 5 + 1, (R4_29 * 4 + 1) % 7 + 1, (R4_29 * 3 + 4) % 9 + 1))
                if vector.dot(vector.cross(R4_15, (vector.cross(R4_37, R4_30))), R4_1) == vector.dot(R4_37 * vector.dot(R4_15, R4_30) - R4_30 * vector.dot(R4_15, R4_37), R4_1) then
                    Bs.SetAutoTrain = fns.fn123
                    Bs.SetTrainArea = fn1340
                else
                    Bs.SetAutoTrain = fns.fn123
                    Bs.SetTrainArea = fn1340
                end
                R4_29 = (R4_29 + 41) % 136
            end
        elseif R4_36 <= 7 then
            if R4_36 <= 6 then
                R4_15 = (vector.create((R4_29 * 6 + 6) % 11 + 1, (R4_29 * 1 + 13) % 13 + 1, (R4_29 * 9 + 17) % 17 + 1))
                R4_37 = (vector.create((R4_29 * 6 + 3) % 11 + 1, (R4_29 * 9 + 10) % 13 + 1, (R4_29 * 11 + 13) % 17 + 1))
                local TF = vector.dot(R4_15, R4_37)
                if TF * TF >= vector.dot(R4_15, R4_15) * vector.dot(R4_37, R4_37) + 1 then
                    R4_12 = {}
                    CW = function(e1, e2, e3)
                        local G9
                        if CW[e1] then
                            return
                        end
                        G9 = {}
                        CW[e1] = G9
                        task.spawn(function()
                            local G7_2
                            while true do
                                local G6 = AT() and CW[e1] == G9
                                local G6_2
                                if G6 then
                                    G6_2, G7_2 = pcall(e3)
                                    if not G6_2 then
                                        A8("Error: " .. tostring(G7_2):sub(1, 60))
                                    end
                                    if CW[e1] ~= G9 then
                                        break
                                    end
                                    task.wait(e2)
                                    continue
                                end
                                break
                            end
                            if CW[e1] == G9 then
                                CW[e1] = nil
                            end
                        end)
                    end
                    CR = fn1482
                else
                    CW = {}
                    CR = function(e1, e2, e3)
                        local G9
                        if CW[e1] then
                            return
                        end
                        G9 = {}
                        CW[e1] = G9
                        task.spawn(function()
                            local G7_1
                            while true do
                                local G6 = AT() and CW[e1] == G9
                                local G6_1
                                if G6 then
                                    G6_1, G7_1 = pcall(e3)
                                    if not G6_1 then
                                        A8("Error: " .. tostring(G7_1):sub(1, 60))
                                    end
                                    if CW[e1] ~= G9 then
                                        break
                                    end
                                    task.wait(e2)
                                    continue
                                end
                                break
                            end
                            if CW[e1] == G9 then
                                CW[e1] = nil
                            end
                        end)
                    end
                    R4_12 = fn1482
                end
                R4_29 = (R4_29 + 24) % 136
            else
                R4_15 = { "vmz", "jsfqw", "ktbjmfrs", "xbnw", "kcupzfj", "udpypcozup", "bwmjlobywpw", "joubxpnwl" }
                local TJ = R4_29
                R4_37 = R4_15[TJ % 8 + 1]
                if R4_37:len() >= R4_37:gsub("(.)", "%1%1", TJ % 3 % 2 + 1):len() then
                    B2.Track(fns.fn1244)
                    Bs = fns.fn340
                    R4_9 = fns.fn1204
                    Cy = fns.fn707
                else
                    Bs.Track(fns.fn1244)
                    R4_9 = fns.fn340
                    Cy = fns.fn1204
                    B2 = fns.fn707
                end
                R4_29 = (R4_29 + 58) % 136
            end
        elseif R4_36 <= 8 then
            if R4_29 * 22361369 + 8 + 4 >= R4_29 * 22361369 + 8 + 4 + 2 then
                R4_21 = {}
                Bw = nil
            else
                Bw = {}
                R4_21 = nil
            end
            R4_29 = (R4_29 + 75) % 136
        else
            R4_15 = (vector.create((R4_29 * 3 + 8) % 11 + 1, (R4_29 * 2 + 5) % 13 + 1, (R4_29 * 13 + 9) % 17 + 1))
            R4_37 = (vector.create((R4_29 * 1 + 1) % 11 + 1, (R4_29 * 9 + 8) % 13 + 1, (R4_29 * 11 + 3) % 17 + 1))
            R4_30 = (vector.create((R4_29 * 4 + 7) % 5 + 1, (R4_29 * 3 + 5) % 7 + 1, (R4_29 * 4 + 1) % 9 + 1))
            if math.abs((vector.angle(R4_15, R4_37, R4_30))) - math.abs((vector.angle(R4_37, R4_15, R4_30))) == 2 then
                Bf = 0
            else
                Bj = 0
            end
            R4_29 = (R4_29 + 7) % 136
        end
    elseif R4_36 <= 13 then
        if R4_36 <= 11 then
            if R4_36 <= 10 then
                if R4_29 * 10990895 + 11 + 3 >= R4_29 * 10990895 + 11 + 3 + 2 then
                    CF = 0
                else
                    Bf = 0
                end
                R4_29 = (R4_29 + 126) % 136
            else
                R4_15 = {
                    "sepwbngehdc",
                    "tnngcdfd",
                    "yygu",
                    "qdsldfi",
                    "rtcgghpnnnj",
                    "jofcfjlyqvy",
                    "xozhcqlp",
                    "trcgnyus",
                    "sbcnx",
                    "zuczibjyr",
                    "wveybic",
                    "nnjrgmy",
                    "wynlkehzledl",
                    "crjxx",
                    "ikcvguuip"
                }
                if R4_15[(R4_29 * 69 + 17) % 15 + 1] < R4_15[(R4_29 * 69 + 17) % 15 + 1] then
                    AS = fns.fn47
                    Ba = fns.fn900
                    BS = fns.fn1020
                    AZ = fns.fn151
                    BN = nil
                else
                    Ba = fns.fn47
                    BN = fns.fn900
                    AZ = fns.fn1020
                    BS = fns.fn151
                    AS = nil
                end
                R4_29 = (R4_29 + 126) % 136
            end
        elseif R4_36 <= 12 then
            if (R4_29 * 1 + 8) * 17 % 4 == ((R4_29 * 1 + 8) * 17 + 15) % 4 then
                CU = fns.fn117
                R4_25.Track(CU)
                Bs = fns.fn622
            else
                R4_25 = fns.fn117
                Bs.Track(R4_25)
                CU = fns.fn622
            end
            R4_29 = (R4_29 + 41) % 136
        else
            local Tl = bit32.rrotate(bit32.bxor(bit32.lrotate(R4_29, 13), string.byte(tostring(CR))), 17)
            if bit32.bxor(bit32.lrotate(bit32.bxor(Tl, 1995097301), 22), 895335089) == bit32.lrotate(Tl, 22) then
                Bz = false
                Br = function()
                    if Bz then
                        return
                    end
                    Bz = true
                    local Io = R4_21
                    local Ip = not Io or B2(Io)
                    if Ip then
                        Io = nil
                        for i, v in ipairs(Bw) do
                            local Ip_5 = v.Parent and not B2(v)
                            if Ip_5 then
                                Io = v
                                break
                            end
                        end
                    end
                    A8("Banking run")
                    local Ip_6 = CN and A7(CN.endRun)
                    if Ip_6 then
                        pcall(CN.endRun)
                    else
                        A5(BM)
                    end
                    if Bc.AutoChop then
                        local Ip_7 = CV:FindFirstChild(R4_7())
                        local Iq = Ip_7 and Ip_7:FindFirstChild("StartLine")
                        local Ip_8 = Iq
                        if Iq then
                            Iq = Ip_8:IsA("BasePart")
                        end
                        if Iq then
                            CU(Ip_8.CFrame * CFrame.new(0, 3, -12), Cm, function()
                                local Im = Io ~= nil and B2(Io)
                                return Im
                            end)
                        end
                    end
                    R4_21 = nil
                    BN()
                    CT(true)
                    Bz = false
                end
                A2 = fns.fn1125
                Bs.SetAutoChop = fns.fn1138
                Bs.SetChopZones = fns.fn958
                CG = fns.fn1194
                Ch = fns.fn198
            else
                Ch = false
                A2 = function()
                    if Bz then
                        return
                    end
                    Bz = true
                    local Io = R4_21
                    local Ip = not Io or B2(Io)
                    if Ip then
                        Io = nil
                        for i, v in ipairs(Bw) do
                            local Ip_1 = v.Parent and not B2(v)
                            if Ip_1 then
                                Io = v
                                break
                            end
                        end
                    end
                    A8("Banking run")
                    local Ip_2 = CN and A7(CN.endRun)
                    if Ip_2 then
                        pcall(CN.endRun)
                    else
                        A5(BM)
                    end
                    if Bc.AutoChop then
                        local Ip_3 = CV:FindFirstChild(R4_7())
                        local Iq = Ip_3 and Ip_3:FindFirstChild("StartLine")
                        local Ip_4 = Iq
                        if Iq then
                            Iq = Ip_4:IsA("BasePart")
                        end
                        if Iq then
                            CU(Ip_4.CFrame * CFrame.new(0, 3, -12), Cm, function()
                                local Im = Io ~= nil and B2(Io)
                                return Im
                            end)
                        end
                    end
                    R4_21 = nil
                    BN()
                    CT(true)
                    Bz = false
                end
                CG = fns.fn1125
                Br.SetAutoChop = fns.fn1138
                Br.SetChopZones = fns.fn958
                Bs = fns.fn1194
                Bz = fns.fn198
            end
            R4_29 = (R4_29 + 58) % 136
        end
    elseif R4_36 <= 15 then
        if R4_36 <= 14 then
            local Wn = bit32.rrotate(bit32.bxor(bit32.lrotate(R4_29, 1), string.byte(tostring(BX))), 19)
            if bit32.bxor(bit32.bxor(bit32.bxor(bit32.bxor(bit32.band(Wn, 1525526993), 2580581276), (bit32.bxor(bit32.band(Wn, 2769440302), 3183085860))), 2580581276), 3183085860) ~= Wn then
                BX = fn1282
                BI = fns.fn417
                AX = function()
                    local I8_4, I8_6
                    if not Bc.AutoLoot then
                        return
                    end
                    local I5 = CG()
                    if not I5 then
                        return
                    end
                    local I6 = tonumber(Bc.LootRadius) or 120
                    local I6_7, I6_10
                    for i, child in ipairs(I5:GetChildren()) do
                        local Jk = child
                        local I5_5 = not Bc.AutoLoot or not AT()
                        if I5_5 then
                            return
                        end
                        local I5_6 = Jk:IsA("BasePart") and Jk.Parent
                        if I5_6 then
                            local I5_7 = Ch(Jk)
                            local I6_6 = I5_7 ~= nil and BI(I5_7)
                            if I6_6 then
                                I6_7, I8_4 = R4_10()
                                if not I8_4 then
                                    return
                                end
                                local Magnitude = (Jk.Position - I8_4.Position).Magnitude
                                local I8_5 = Magnitude <= R4_16
                                local I9 = not I8_5
                                if I9 ~= false then
                                    I9 = Magnitude <= I6
                                end
                                if I9 then
                                    if Bc.LootTeleport then
                                        I8_5 = AX(Jk.Position, 10, BV)
                                    else
                                        I8_5 = true
                                    end
                                end
                                if I8_5 and Jk.Parent then
                                    I6_10, I8_6 = R4_22(BW, I5_7)
                                    if I6_10 and I8_6 == "ok" then
                                        Bc.Looted = Bc.Looted + 1
                                        BU[I5_7] = nil
                                        if Jk.Parent then
                                            pcall(function()
                                                Jk:Destroy()
                                            end)
                                        end
                                    else
                                        if I6_10 and I8_6 == "full" then
                                            Br()
                                            return
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            else
                BI = fn1282
                AX = fns.fn417
                BX = function()
                    local I8_1, I8_3
                    if not Bc.AutoLoot then
                        return
                    end
                    local I5 = CG()
                    if not I5 then
                        return
                    end
                    local I6 = tonumber(Bc.LootRadius) or 120
                    local I6_2, I6_5
                    for i, child in ipairs(I5:GetChildren()) do
                        local Jk = child
                        local I5_1 = not Bc.AutoLoot or not AT()
                        if I5_1 then
                            return
                        end
                        local I5_2 = Jk:IsA("BasePart") and Jk.Parent
                        if I5_2 then
                            local I5_3 = Ch(Jk)
                            local I6_1 = I5_3 ~= nil and BI(I5_3)
                            if I6_1 then
                                I6_2, I8_1 = R4_10()
                                if not I8_1 then
                                    return
                                end
                                local Magnitude = (Jk.Position - I8_1.Position).Magnitude
                                local I8_2 = Magnitude <= R4_16
                                local I9 = not I8_2
                                if I9 ~= false then
                                    I9 = Magnitude <= I6
                                end
                                if I9 then
                                    if Bc.LootTeleport then
                                        I8_2 = AX(Jk.Position, 10, BV)
                                    else
                                        I8_2 = true
                                    end
                                end
                                if I8_2 and Jk.Parent then
                                    I6_5, I8_3 = R4_22(BW, I5_3)
                                    if I6_5 and I8_3 == "ok" then
                                        Bc.Looted = Bc.Looted + 1
                                        BU[I5_3] = nil
                                        if Jk.Parent then
                                            pcall(function()
                                                Jk:Destroy()
                                            end)
                                        end
                                    else
                                        if I6_5 and I8_3 == "full" then
                                            Br()
                                            return
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
            R4_29 = (R4_29 + 7) % 136
        else
            if (R4_29 * 1 + 7) * 17 % 4 == ((R4_29 * 1 + 7) * 17 + 8) % 4 then
                Bs.SetAutoLoot = fn1446
                Bs.SetLootRarities = fns.fn1270
                Bs.SetLootRadius = fns.fn55
                Bs.SetLootTeleport = fns.fn107
                Cl = fns.fn536
                B_ = fns.fn452
                Bl = fns.fn410
                Bs.SetAutoSell = fns.fn777
                Bs.SetSellRarities = fns.fn1069
                Bs.SetSellAtCount = fns.fn935
                CF = fn1533
                BR = fns.fn1080
            else
                CF.SetAutoLoot = fn1446
                CF.SetLootRarities = fns.fn1270
                CF.SetLootRadius = fns.fn55
                CF.SetLootTeleport = fns.fn107
                B_ = fns.fn536
                BR = fns.fn452
                Bs = fns.fn410
                CF.SetAutoSell = fns.fn777
                CF.SetSellRarities = fns.fn1069
                CF.SetSellAtCount = fns.fn935
                Bl = fn1533
                Cl = fns.fn1080
            end
            R4_29 = (R4_29 + 7) % 136
        end
    elseif R4_36 <= 16 then
        if (R4_29 * 1 + 1) * 13 % 4 == ((R4_29 * 1 + 1) * 13 + 11) % 4 then
            AR = fns.fn1189
            A3 = fns.fn387
            Ci = fns.fn1017
            CA = fn1412
        else
            A3 = fns.fn1189
            Ci = fns.fn387
            CA = fns.fn1017
            AR = fn1412
        end
        R4_29 = (R4_29 + 7) % 136
    else
        R4_36 = (vector.create((R4_29 * 7 + 8) % 11 + 1, (R4_29 * 6 + 5) % 13 + 1, (R4_29 * 2 + 7) % 17 + 1))
        R4_15 = (vector.create((R4_29 * 1 + 3) % 11 + 1, (R4_29 * 7 + 4) % 13 + 1, (R4_29 * 5 + 16) % 17 + 1))
        local Wt = vector.dot(R4_36, R4_15)
        if Wt * Wt <= vector.dot(R4_36, R4_36) * vector.dot(R4_15, R4_15) then
            Bs.SetAutoBuyChoppers = fns.fn600
            Bs.SetAutoEquipChopper = fns.fn787
            Bs.SetAutoBuyUpgrades = fns.fn655
            Bs.SetUpgradeIds = fns.fn389
            Cn = fns.fn172
            Bs.SetAutoRebirth = fn1339
            Cs = fns.fn1061
            BG = fns.fn407
        else
            Cn.SetAutoBuyChoppers = fns.fn600
            Cn.SetAutoEquipChopper = fns.fn787
            Cn.SetAutoBuyUpgrades = fns.fn655
            Cn.SetUpgradeIds = fns.fn389
            Cs = fns.fn172
            Cn.SetAutoRebirth = fn1339
            BG = fns.fn1061
            Bs = fns.fn407
        end
        R4_29 = (R4_29 + 41) % 136
    end
until (R4_29 * 107 + 79) % 136 == 122
if R4_17 then
    connection2 = nil
    R4_36 = 7
    repeat
        R4_29 = (R4_36 * 1 + 0) % 2 + 1
        if R4_29 <= 1 then
            if R4_36 * 58420365 + 2 + 5 >= R4_36 * 58420365 + 2 + 5 + 3 then
                Bs.Track(fns.fn597)
            else
                Bs.Track(fns.fn597)
            end
            R4_36 = (R4_36 + 7) % 8
        else
            R4_29 = (vector.create((R4_36 * 6 + 3) % 11 + 1, (R4_36 * 10 + 3) % 13 + 1, (R4_36 * 9 + 10) % 17 + 1))
            R4_15 = (vector.create((R4_36 * 7 + 5) % 11 + 1, (R4_36 * 8 + 9) % 13 + 1, (R4_36 * 13 + 14) % 17 + 1))
            local U3 = vector.dot(R4_29, R4_15)
            if U3 * U3 >= vector.dot(R4_29, R4_29) * vector.dot(R4_15, R4_15) + 1 then
                R4_17 = connection2.OnClientEvent:Connect(fns.onOnClientEvent2)
            else
                connection2 = R4_17.OnClientEvent:Connect(fns.onOnClientEvent2)
            end
            R4_36 = (R4_36 + 5) % 8
        end
    until (R4_36 * 1 + 7) % 8 == 2
end
CT(true)
R4_29 = function()
    local oE = "v0.2"
    local oD = "+1 Chop Trees for Treasure"
    local oG = "https://rscripts.net/@Ouroboros"
    local oH = "https://ouroboros-hub-rbx.web.app/"
    local Library = __BY_Library
    local ThemeManager = __BY_ThemeManager
    local SaveManager = __BY_SaveManager
    local Toggles = Library.Toggles
    local Options = Library.Options
    B8(Bs, Library)
    local function oQ(oR, oS)
        local Nk = A7(setclipboard) and setclipboard
        local Nl = Nk
        if not Nl then
            local Nk_1 = A7(toclipboard) and toclipboard
            Nl = Nk_1 or nil
        end
        local Nk_2 = Nl
        if not Nk_2 then
            Library:Notify("剪贴板不可用")
            return
        end
        local Nl_1 = pcall(Nk_2, oR)
        if Nl_1 then
            Library:Notify(oS)
        else
            Library:Notify("复制失败")
        end
    end
    local Window = Library:CreateWindow({
        Title = "Ouroboros",
        Font = Enum.Font.BuilderSans,
        Footer = { { Text = oF, Copyable = true }, "|", oD, "|", oE },
        Icon = 78539693571783,
        NotifySide = "Right",
        ShowCustomCursor = false,
        CornerRadius = 0,
        SidebarCompacted = true,
        TabSwipeFrom = "bottom",
        Animations = { TabSwitch = true }
    })
    Window:SetGlow(false)
    local o4 = {
        [1] = Window:AddTab("信息", "info"),
        [2] = Window:AddTab("主页", "gamepad-2"),
        [3] = Window:AddTab("玩家", "person-standing"),
        [4] = Window:AddTab("设置", "settings")
    }
    local o5 = o4[2]:AddSubTab("砍伐", "axe")
    local o6 = o4[2]:AddSubTab("宝藏", "gem")
    local o7 = o4[2]:AddSubTab("商店", "shopping-cart")
    local o8 = o4[2]:AddSubTab("神器", "shield")
    local o9 = o4[2]:AddSubTab("进度", "trending-up")
    local function pe(pf, pg)
        pcall(function()
            local Nr = pf and A7(pf.SetValues)
            if Nr then
                pf:SetValues(pg)
            end
        end)
    end
    local function pm()
        local pT
        local ChoppingGroup = o5:AddRightGroupbox("砍伐中", "axe")
        local Label = ChoppingGroup:AddLabel(Bs.GetStatus(), true)
        ChoppingGroup:AddDivider()
        ChoppingGroup:AddToggle("AutoChop", {
            Text = "自动砍伐树",
            Default = false,
            Tooltip = "移动你到  最近站立树所以  游戏保留挥砍在它, 则重置  奔跑当  区域是已清除.",
            Callback = function(pr)
                Bs.SetAutoChop(pr)
            end
        })
        ChoppingGroup:AddDropdown("ChopZones", {
            Text = "区域过滤",
            Values = Bs.ChopZoneValues(),
            Default = {},
            Multi = true,
            AllowNull = true,
            Expandable = true,
            Tooltip = "仅砍伐树在这些树区域. 离开空到使用每个已加载区域.",
            Callback = function(pt)
                Bs.SetChopZones(pt)
            end
        })
        ChoppingGroup:AddButton({
            Text = "刷新区域列表",
            Func = function()
                local Nt = Bs.RefreshChopZones()
                pe(Options.ChopZones, Nt)
                local Nu = #Nt
                local Nw = #Nt == 1 and "" or "s"
                Library:Notify(("已找到 %d 树区域%s"):format(Nu, Nw))
            end
        })
        local TrainingGroup = o5:AddLeftGroupbox("训练", "dumbbell")
        TrainingGroup:AddToggle("AutoTrain", {
            Text = "自动训练",
            Default = false,
            Tooltip = "站立开启  已选训练垫和开始  游戏s 训练挥动循环.",
            Callback = function(pE)
                Bs.SetAutoTrain(pE)
            end
        })
        TrainingGroup:AddDropdown("TrainArea", {
            Text = "训练区域",
            Values = Bs.TrainAreaValues(),
            Default = 1,
            Multi = false,
            AllowNull = true,
            Tooltip = "垫到训练开启.  游戏拒绝重生已锁定垫直到你满足  要求.",
            Callback = function(pG)
                Bs.SetTrainArea(pG)
            end
        })
        TrainingGroup:AddButton({
            Text = "刷新训练区域",
            Func = function()
                local Ny = Bs.RefreshTrainAreas()
                pe(Options.TrainArea, Ny)
                local Nz = #Ny
                local NB = #Ny == 1 and "" or "s"
                Library:Notify(("已找到 %d 训练区域%s"):format(Nz, NB))
            end
        })
        pT = task.spawn(function()
            local ND = 0
            while true do
                task.wait(0.5)
                if Library.Unloaded then
                    break
                end
                Label:SetText(Bs.GetStatus())
                ND += 1
                if ND % 20 == 0 then
                    pe(Options.ChopZones, Bs.RefreshChopZones())
                    pe(Options.TrainArea, Bs.RefreshTrainAreas())
                end
            end
        end)
        Bs.Track(function()
            local NI = if coroutine.status(pT) ~= "dead" then 1 else 0
            if NI == 1 then
                pcall(task.cancel, pT)
            end
        end)
    end
    local function pV()
        local LootGroup = o6:AddRightGroupbox("战利品", "sparkles")
        LootGroup:AddToggle("AutoLoot", {
            Text = "自动拾取战利品宝藏",
            Default = false,
            Tooltip = "领取  宝藏已掉落通过  树你砍伐, 则结束  奔跑到银行它一次你的背包填充.",
            Callback = function(pY)
                Bs.SetAutoLoot(pY)
            end
        })
        LootGroup:AddDropdown("LootRarities", {
            Text = "稀有度过滤",
            Values = Bs.RarityValues(),
            Default = {},
            Multi = true,
            AllowNull = true,
            Expandable = true,
            Tooltip = "仅战利品这些稀有度. 离开空到战利品一切.",
            Callback = function(p0)
                Bs.SetLootRarities(p0)
            end
        })
        LootGroup:AddSlider("LootRadius", {
            Text = "战利品半径",
            Default = 120,
            Min = 12,
            Max = 500,
            Rounding = 0,
            Tooltip = "忽略掉落更远离开比这许多格.",
            Callback = function(p2)
                Bs.SetLootRadius(p2)
            end
        })
        LootGroup:AddToggle("LootTeleport", {
            Text = "传送到远处掉落",
            Default = false,
            Tooltip = "移动到掉落外部  游戏s 拥有 12 格战利品范围之前领取中他们.",
            Callback = function(p4)
                Bs.SetLootTeleport(p4)
            end
        })
        local SellGroup = o6:AddLeftGroupbox("出售", "banknote")
        SellGroup:AddToggle("AutoSell", {
            Text = "自动出售宝藏",
            Default = false,
            Tooltip = "出售已存储宝藏一次仓库通行证  阈值下方.",
            Callback = function(p7)
                Bs.SetAutoSell(p7)
            end
        })
        SellGroup:AddDropdown("SellRarities", {
            Text = "稀有度过滤",
            Values = Bs.RarityValues(),
            Default = {},
            Multi = true,
            AllowNull = true,
            Expandable = true,
            Tooltip = "仅出售这些稀有度. 离开空到出售你的整个仓库在一次.",
            Callback = function(p9)
                Bs.SetSellRarities(p9)
            end
        })
        SellGroup:AddSlider("SellAtCount", {
            Text = "出售在库存数量",
            Default = 1,
            Min = 1,
            Max = 200,
            Rounding = 0,
            Tooltip = "出售一次你的已存入宝藏库存按住在最少这许多物品. 宝藏仅达到  库存当  砍伐奔跑结束.",
            Callback = function(qb)
                Bs.SetSellAtCount(qb)
            end
        })
    end
    local function qd()
        local ChoppersGroup = o7:AddRightGroupbox("直升机", "axe")
        ChoppersGroup:AddToggle("AutoBuyChoppers", {
            Text = "自动购买直升机",
            Default = false,
            Tooltip = "购买  最多昂贵直升机你罐当前买得起从这区域s 梯子.",
            Callback = function(qg)
                Bs.SetAutoBuyChoppers(qg)
            end
        })
        ChoppersGroup:AddToggle("AutoEquipChopper", {
            Text = "自动装备最佳直升机",
            Default = false,
            Tooltip = "保留你的最强已拥有直升机已装备.",
            Callback = function(qj)
                Bs.SetAutoEquipChopper(qj)
            end
        })
        local UpgradesGroup = o7:AddLeftGroupbox("升级", "circle-arrow-up")
        UpgradesGroup:AddToggle("AutoBuyUpgrades", {
            Text = "自动购买升级",
            Default = false,
            Tooltip = "购买一买得起等级在  时间为  已选升级.",
            Callback = function(qm)
                Bs.SetAutoBuyUpgrades(qm)
            end
        })
        UpgradesGroup:AddDropdown("UpgradeIds", {
            Text = "升级过滤",
            Values = Bs.UpgradeValues(),
            Default = {},
            Multi = true,
            AllowNull = true,
            Expandable = true,
            Tooltip = "仅购买这些升级. 离开空到购买每个升级.",
            Callback = function(qo)
                Bs.SetUpgradeIds(qo)
            end
        })
    end
    local function qq()
        local CraftingGroup = o8:AddRightGroupbox("合成", "hammer")
        CraftingGroup:AddToggle("AutoCraft", {
            Text = "自动合成神器",
            Default = false,
            Tooltip = "合成  神器作为很快作为它的宝藏发现和木头花费是已达成.",
            Callback = function(qt)
                Bs.SetAutoCraft(qt)
            end
        })
        CraftingGroup:AddDropdown("CraftIds", {
            Text = "神器过滤",
            Values = Bs.CraftValues(),
            Default = {},
            Multi = true,
            AllowNull = true,
            Searchable = true,
            Expandable = true,
            Tooltip = "仅合成这些神器. 离开空到合成每个配方你罐买得起.",
            Callback = function(qw)
                Bs.SetCraftIds(qw)
            end
        })
        local EquipGroup = o8:AddLeftGroupbox("装备", "shield")
        EquipGroup:AddToggle("AutoEquipArtifact", {
            Text = "自动装备最佳神器",
            Default = false,
            Tooltip = "保留  已拥有神器与  最高力量倍率已装备, 打破平局开启现金则速度.",
            Callback = function(qz)
                Bs.SetAutoEquipArtifact(qz)
            end
        })
    end
    local function qB()
        local RebirthGroup = o9:AddRightGroupbox("重生", "rotate-ccw")
        RebirthGroup:AddToggle("AutoRebirth", {
            Text = "自动重生",
            Default = false,
            Tooltip = "重生作为很快作为你达到  所需等级.",
            Callback = function(qE)
                Bs.SetAutoRebirth(qE)
            end
        })
        local AurasGroup = o9:AddLeftGroupbox("光环", "wand-sparkles")
        AurasGroup:AddToggle("AutoRollAura", {
            Text = "自动抽取光环",
            Default = false,
            Tooltip = "旋转  光环转盘当你罐支付为它.",
            Callback = function(qI)
                Bs.SetAutoRollAura(qI)
            end
        })
        AurasGroup:AddDropdown("AuraMode", {
            Text = "旋转货币",
            Values = { "Cash", "Lucky Reroll" },
            Default = "Cash",
            Multi = false,
            AllowNull = false,
            Tooltip = "花费现金或你的幸运重抽.",
            Callback = function(qK)
                Bs.SetAuraMode(qK)
            end
        })
        AurasGroup:AddToggle("AuraKeepBest", {
            Text = "保留最佳光环",
            Default = true,
            Tooltip = "仅装备  已抽取光环当它击败  一你已经穿戴.",
            Callback = function(qM)
                Bs.SetAuraKeepBest(qM)
            end
        })
    end
    pm()
    pV()
    qd()
    qq()
    qB()
    local function qO()
        local N1
        local NY
        local N6
        local N2
        NY = nil
        N1 = nil
        N2 = nil
        N6 = nil
        local NZ, N_, Label, N3, N4, N5, N7, Label2, Label3
        N6 = function(qQ)
            return (tostring(qQ):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"):gsub("'", "&apos;"))
        end
        N2 = function(qS, qT)
            return string.format('<font color="%s">%s</font>', qT, N6(qS))
        end
        N7 = function(qW, qX, qY)
            return string.format("<b>%s</b> %s %s", qW, N2("-", "#5a6070"), N2(qX, qY))
        end
        local Oa = "#6ec1ff"
        N5 = "#7fd47f"
        local Ob = "#8b93a3"
        N_ = "#e8a34d"
        local Oc = Bs.Support()
        local Od = #Oc == 0 and "ready"
        local Oe = Od or "limited: " .. table.concat(Oc, ", ")
        N3 = "Unknown"
        pcall(function()
            local NK_1
            local NJ_1
            if A7(identifyexecutor) then
                NK_1, NJ_1 = identifyexecutor()
                local NL = NK_1 ~= ""
                local NM = type(NK_1) == "string" and NL
                if NM then
                    local NL_1 = type(NJ_1) == "string" and NJ_1 ~= "" and NK_1 .. " " .. NJ_1
                    N3 = NL_1 or NK_1
                end
            end
        end)
        NY = os.clock()
        N4 = function()
            local NO = math.floor(os.clock() - NY)
            if NO < 60 then
                return NO .. "s"
            elseif NO < 3600 then
                return string.format("%dm %ds", NO // 60, NO % 60)
            else
                return string.format("%dh %dm", NO // 3600, NO % 3600 // 60)
            end
        end
        local UserGroup = o4[1]:AddLeftGroupbox("用户", "circle-user")
        UserGroup:AddPlayerInfo("InfoUserCard", { Player = LocalPlayer, Title = "用户", HeaderIcon = "user", Collapsible = false })
        UserGroup:AddLabel(N7("用户", LocalPlayer.DisplayName .. " @" .. LocalPlayer.Name, N5), true)
        UserGroup:AddLabel(N7("用户ID", tostring(LocalPlayer.UserId), Oa), true)
        UserGroup:AddLabel(N7("执行器", N3 .. "  " .. Oe, N5), true)
        UserGroup:AddDivider()
        Label3 = UserGroup:AddLabel(N7("会话", N4(), N_), true)
        UserGroup:AddDivider()
        UserGroup:AddButton({
            Text = "复制用户名",
            Func = function()
                oQ(LocalPlayer.Name, "Copied username")
            end
        })
        UserGroup:AddButton({
            Text = "复制资料链接",
            Func = function()
                oQ("https://www.roblox.com/users/" .. tostring(LocalPlayer.UserId) .. "/profile", "Copied profile link")
            end
        })
        local SessionGroup = o4[1]:AddRightGroupbox("会话", "signal")
        SessionGroup:AddLabel(N7("游戏", oD, Oa), true)
        Label2 = SessionGroup:AddLabel(N7("玩家", "0/0", N5), true)
        NZ = tostring(game.JobId)
        local Oa_1 = #NZ > 18 and string.sub(NZ, 1, 18) .. "..."
        local Od_2 = Oa_1 or NZ
        SessionGroup:AddLabel(N7("Job", Od_2, Ob), true)
        Label = SessionGroup:AddLabel(N7("Ping", "0 毫秒", N_), true)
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
                oQ(NZ, "Copied Job ID")
            end
        })
        N1 = task.spawn(function()
            local NR_1
            local NQ_1
            while true do
                task.wait(1)
                if Library.Unloaded then
                    break
                end
                Label3:SetText(N7("会话", N4(), N_))
                Label2:SetText(N7("玩家", #Players:GetPlayers() .. "/" .. tostring(Players.MaxPlayers), N5))
                NQ_1, NR_1 = pcall(function()
                    return math.floor(game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue())
                end)
                local NQ_2 = NQ_1 and NR_1 .. " ms" or "n/a"
                Label:SetText(N7("Ping", NQ_2, N_))
            end
        end)
        Bs.Track(function()
            if coroutine.status(N1) ~= "dead" then
                pcall(task.cancel, N1)
            end
        end)
        local SocialsGroup = o4[1]:AddRightGroupbox("社交", "link")
    end
    qO()
    local function r3()
        local r8
        local sa
        local sb
        local r9
        local MovementGroup = o4[3]:AddLeftGroupbox("移动", "footprints")
        MovementGroup:AddToggle("WalkSpeedEnabled", { Text = "移速", Default = false })
        MovementGroup:AddSlider("WalkSpeed", { Text = "移速数值", Default = 32, Min = 16, Max = 250, Rounding = 0 })
        MovementGroup:AddToggle("InfJump", { Text = "无限跳", Default = false })
        MovementGroup:AddToggle("NoClip", { Text = "穿墙", Default = false })
        MovementGroup:AddToggle("InstantProximityPrompt", { Text = "立即交互", Default = false })
        local FlyGroup = o4[3]:AddRightGroupbox("飞行", "feather")
        FlyGroup:AddToggle("Fly", { Text = "飞行", Default = false })
        FlyGroup:AddSlider("FlySpeed", { Text = "飞行速度", Default = 60, Min = 10, Max = 400, Rounding = 0 })
        r9 = {}
        r8 = {}
        local r7 = {}
        sb = {}
        sa = {}
        local function sc()
            for k, v in r8 do
                if k.Parent then
                    k.CanCollide = v
                end
            end
            table.clear(r8)
        end
        local function sg()
            for k, v in r9 do
                if k.Parent then
                    k.WalkSpeed = v
                end
            end
            table.clear(r9)
        end
        local function sk()
            for k, v in sa do
                if k.Parent then
                    k.PlatformStand = v
                end
            end
            table.clear(sa)
        end
        local function so(sp)
            if not sp:IsA("ProximityPrompt") then
                return
            end
            if sb[sp] == nil then
                sb[sp] = {
                    HoldDuration = sp.HoldDuration,
                    MaxActivationDistance = sp.MaxActivationDistance,
                    RequiresLineOfSight = sp.RequiresLineOfSight
                }
            end
            sp.HoldDuration = 0
            sp.MaxActivationDistance = 50
            sp.RequiresLineOfSight = false
        end
        local function sr()
            for k, v in sb do
                if k.Parent then
                    k.HoldDuration = v.HoldDuration
                    k.MaxActivationDistance = v.MaxActivationDistance
                    k.RequiresLineOfSight = v.RequiresLineOfSight
                end
            end
            table.clear(sb)
        end
        Toggles.Fly:OnChanged(function()
            if not Toggles.Fly.Value then
                sk()
            end
        end)
        Toggles.WalkSpeedEnabled:OnChanged(function()
            if not Toggles.WalkSpeedEnabled.Value then
                sg()
            end
        end)
        Toggles.NoClip:OnChanged(function()
            if not Toggles.NoClip.Value then
                sc()
            end
        end)
        Toggles.InstantProximityPrompt:OnChanged(function()
            if Toggles.InstantProximityPrompt.Value then
                for i, descendant in Workspace:GetDescendants() do
                    if descendant:IsA("ProximityPrompt") then
                        pcall(so, descendant)
                    end
                end
            else
                sr()
            end
        end)
        table.insert(r7, Workspace.DescendantAdded:Connect(function(sK)
            if Toggles.InstantProximityPrompt.Value then
                so(sK)
            end
        end))
        table.insert(r7, RunService.Stepped:Connect(function()
            if Library.Unloaded then
                return
            end
            local Character = LocalPlayer.Character
            if Toggles.NoClip.Value and Character then
                for i, descendant in Character:GetDescendants() do
                    if descendant:IsA("BasePart") then
                        if r8[descendant] == nil then
                            r8[descendant] = descendant.CanCollide
                        end
                        descendant.CanCollide = false
                    end
                end
            end
        end))
        table.insert(r7, UserInputService.JumpRequest:Connect(function()
            if Library.Unloaded then
                return
            end
            local Character = LocalPlayer.Character
            local Pf = Character and Character:FindFirstChildOfClass("Humanoid")
            if Toggles.InfJump.Value and Pf then
                Pf:ChangeState(Enum.HumanoidStateType.Jumping)
            end
        end))
        table.insert(r7, RunService.RenderStepped:Connect(function(s5)
            if Library.Unloaded then
                return
            end
            local Character = LocalPlayer.Character
            local Pl = Character and Character:FindFirstChildOfClass("Humanoid")
            local Pm = Character
            if Pm then
                Pm = Character:FindFirstChild("HumanoidRootPart")
            end
            local Pk_1 = Pm
            local CurrentCamera = Workspace.CurrentCamera
            if Toggles.WalkSpeedEnabled.Value and Pl then
                if r9[Pl] == nil then
                    r9[Pl] = Pl.WalkSpeed
                end
                Pl.WalkSpeed = Options.WalkSpeed.Value
            end
            if Toggles.Fly.Value and Pk_1 and Pl and CurrentCamera then
                if sa[Pl] == nil then
                    sa[Pl] = Pl.PlatformStand
                end
                Pl.PlatformStand = true
                local Pm_4 = Vector3.zero
                if not UserInputService:GetFocusedTextBox() then
                    if UserInputService:IsKeyDown(Enum.KeyCode.W) then
                        Pm_4 += CurrentCamera.CFrame.LookVector
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.S) then
                        Pm_4 -= CurrentCamera.CFrame.LookVector
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.A) then
                        Pm_4 -= CurrentCamera.CFrame.RightVector
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.D) then
                        Pm_4 += CurrentCamera.CFrame.RightVector
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
                        Pm_4 += Vector3.new(0, 1, 0)
                    end
                    local Ps = if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then 1 else 0
                    if Ps == 1 then
                        Pm_4 -= Vector3.new(0, 1, 0)
                    end
                end
                Pk_1.AssemblyLinearVelocity = Vector3.zero
                if Pm_4.Magnitude > 0 then
                    Pk_1.CFrame = Pk_1.CFrame + Pm_4.Unit * Options.FlySpeed.Value * s5
                end
            end
        end))
        Bs.Track(function()
            for k, v in r7 do
                v:Disconnect()
            end
            sc()
            sg()
            sk()
            sr()
        end)
    end
    r3()
    local function tl()
        local QC, QD, QE, QF, QG, Label, QI, QJ, QK, QL, QM, QN, QO, QP
        QJ = {}
        QC = {}
        QN = nil
        QK = 0
        QO = 0
        QE = false
        QF = os.clock()
        local MenuGroup = o4[4]:AddLeftGroupbox("菜单", "logs")
        MenuGroup:AddToggle("AntiAfk", { Text = "防挂机", Default = true })
        Label = MenuGroup:AddLabel("AFK 触发次数: 0")
        QL = function()
            local CurrentCamera
            CurrentCamera = Workspace.CurrentCamera
            local PE = not CurrentCamera or not A7(VirtualUser.CaptureController) or not A7(VirtualUser.ClickButton2)
            if PE then
                return false
            end
            local PE_1 = pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.new(0, 0), CurrentCamera.CFrame)
            end)
            if not PE_1 then
                return false
            end
            QO += 1
            QF = os.clock()
            pcall(function()
                Label:SetText("AFK 触发次数: " .. QO)
            end)
            return true
        end
        QG = function(tP)
            pcall(function()
                GuiService:SetGameplayPausedNotificationEnabled(not tP)
            end)
            pcall(function()
                local RobloxNetworkPauseNotificati = CoreGui:FindFirstChild("RobloxNetworkPauseNotification")
                if RobloxNetworkPauseNotificati then
                    RobloxNetworkPauseNotificati.Enabled = not tP
                end
            end)
            if not tP then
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
        QD = function(t4)
            local ClassName = t4.ClassName
            if ClassName == "ParticleEmitter" or ClassName == "Trail" or ClassName == "Smoke" or ClassName == "Fire" or ClassName == "Sparkles" or ClassName == "Explosion" or ClassName == "Beam" then
                if QJ[t4] == nil then
                    QJ[t4] = t4.Enabled
                end
                pcall(function()
                    t4.Enabled = false
                end)
            end
        end
        QP = function()
            for k, v in QJ do
                local PT = k
                local PV = v
                if PT.Parent then
                    pcall(function()
                        PT.Enabled = PV
                    end)
                end
            end
            table.clear(QJ)
            if QN then
                pcall(function()
                    settings().Rendering.QualityLevel = QN.Quality
                end)
                Lighting.GlobalShadows = QN.Shadows
                Lighting.FogEnd = QN.Fog
                QN = nil
            end
        end
        MenuGroup:AddToggle("AntiGameplayPause", { Text = "防游戏暂停", Default = true })
        MenuGroup:AddToggle("AutoReconnect", { Text = "被踢后自动重连", Default = false })
        MenuGroup:AddToggle("Disable3D", {
            Text = "禁用 3D 渲染",
            Default = false,
            Callback = function(uj)
                pcall(function()
                    RunService:Set3dRenderingEnabled(not uj)
                end)
            end
        })
        MenuGroup:AddToggle("FpsBoost", {
            Text = "FPS 加速",
            Default = false,
            Callback = function(uo)
                if uo then
                    if not QN then
                        QN = {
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
                    for i, descendant in Workspace:GetDescendants() do
                        pcall(QD, descendant)
                    end
                else
                    QP()
                end
            end
        })
        MenuGroup:AddToggle("HideUiOnStart", { Text = "启动时隐藏 UI", Default = false })
        MenuGroup:AddLabel("菜单按键"):AddKeyPicker("MenuKeybind", { Default = "RightShift", NoUI = true, Text = "菜单按键" })
        Library.ToggleKeybind = Options.MenuKeybind
        QG(true)
        local ScriptGroup = o4[4]:AddLeftGroupbox("脚本", "terminal")
        ScriptGroup:AddButton({
            Text = "卸载脚本",
            Func = function()
                Library:Unload()
            end
        })
        Toggles.AntiGameplayPause:OnChanged(function()
            QG(Toggles.AntiGameplayPause.Value)
        end)
        if Toggles.AntiGameplayPause.Value then
            QG(true)
        end
        table.insert(QC, LocalPlayer.Idled:Connect(function()
            if Toggles.AntiAfk.Value and not Library.Unloaded then
                QL()
            end
        end))
        table.insert(QC, Workspace.DescendantAdded:Connect(function(uH)
            if Toggles.FpsBoost.Value then
                QD(uH)
            end
        end))
        QM = function(uL)
            local Qb = QE or Library.Unloaded
            local Qg = if Qb then 1 else 0
            local Qe = 1464 * Qg + 920 * (1 - Qg)
            local Qf = 132 * Qg + 2985 * (1 - Qg)
            if not ((Qe * 839 + Qf * 1550 + Qe * Qf) % 16777213 == 1626144) then
                Qb = not Toggles.AutoReconnect.Value
            end
            if Qb then
                return
            end
            QE = true
            local Qa = QK
            local Qb_1 = pcall(function()
                if uL then
                    TeleportService:Teleport(game.PlaceId, LocalPlayer)
                else
                    TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
                end
            end)
            if not Qb_1 then
                QE = false
                if not uL and Qa == QK then
                    task.delay(1.5, function()
                        if Qa == QK then
                            QM(true)
                        end
                    end)
                end
            end
        end
        table.insert(QC, TeleportService.TeleportInitFailed:Connect(function(u2)
            local Ql
            if u2 == LocalPlayer and QE then
                QE = false
                Ql = QK
                task.delay(3, function()
                    if Ql == QK then
                        QM(true)
                    end
                end)
            end
        end))
        task.spawn(function()
            local RobloxPromptGui = CoreGui:WaitForChild("RobloxPromptGui", 30)
            local Qq = RobloxPromptGui and RobloxPromptGui:WaitForChild("promptOverlay", 30)
            if Library.Unloaded or not Qq then
                return
            end
            table.insert(QC, Qq.ChildAdded:Connect(function(vh)
                if vh.Name == "ErrorPrompt" then
                    QM(false)
                end
            end))
        end)
        QI = task.spawn(function()
            while not Library.Unloaded do
                if Toggles.AntiGameplayPause.Value then
                    QG(true)
                end
                local Qt = Toggles.AntiAfk.Value and os.clock() - QF >= 60
                if Qt then
                    QL()
                end
                task.wait(1)
            end
        end)
        Bs.Track(function()
            QK += 1
            for k, v in QC do
                v:Disconnect()
            end
            pcall(task.cancel, QI)
            QG(false)
            QP()
            pcall(function()
                RunService:Set3dRenderingEnabled(true)
            end)
        end)
    end
    tl()
    local function vB()
        local RN, RO, RP, RQ
        ThemeManager:SetLibrary(Library)
        ThemeManager:SetFolder("MyScriptHub")
        ThemeManager:SaveDefault("Evil Hello Kitty")
        ThemeManager:ApplyToTab(o4[4])
        SaveManager:SetLibrary(Library)
        SaveManager:IgnoreThemeSettings()
        SaveManager:SetIgnoreIndexes({ "MenuKeybind", "SaveManager_ImportSource" })
        SaveManager:SetFolder("OuroborosHub/ChopTreesForTreasure")
        local RR = SaveManager:BuildConfigSection(o4[4])
        RQ = function(vI, vJ)
            local QT = vI == "Toggle" and Toggles
            local QY = if QT then 1 else 0
            local QW = 1651 * QY + 193 * (1 - QY)
            local QX = 1082 * QY + 503 * (1 - QY)
            if not ((QW * 2823 + QX * 2112 + QW * QX) % 16777213 == 8732339) then
                QT = Options
            end
            local QT_1 = QT[vJ]
            local QS_2 = type(QT_1) == "table" and QT_1.Type == vI
            return QS_2 and QT_1 or nil
        end
        RO = function(vS, vT)
            local Type = vT.Type
            if Type == "Toggle" then
                return { idx = vS, type = "Toggle", value = vT.Value == true }
            elseif Type == "Slider" then
                return { idx = vS, type = "Slider", value = tostring(vT.Value) }
            elseif Type == "Dropdown" then
                return { idx = vS, type = "Dropdown", multi = vT.Multi == true, value = vT.Value }
            elseif Type == "Input" then
                local Q_ = vT.Value or ""
                return { idx = vS, type = "Input", text = tostring(Q_) }
            elseif Type == "ColorPicker" then
                return { idx = vS, type = "ColorPicker", value = vT.Value:ToHex(), transparency = vT.Transparency }
            elseif Type == "KeyPicker" then
                return {
                    idx = vS,
                    type = "KeyPicker",
                    mode = vT.Mode,
                    key = vT.Value,
                    modifiers = vT.Modifiers,
                    toggled = vT.Toggled
                }
            else
                return nil
            end
        end
        RN = function()
            local Q2 = {}
            for i, v in ipairs({ Toggles, Options }) do
                for k, v in pairs(v) do
                    local Q3 = type(v) == "table" and type(v.Type) == "string" and not SaveManager.Ignore[k]
                    if Q3 then
                        local Q3_1 = RO(k, v)
                        if Q3_1 then
                            Q2[#Q2 + 1] = Q3_1
                        end
                    end
                end
            end
            table.sort(Q2, function(v2, v3)
                if v2.type ~= v3.type then
                    return v2.type < v3.type
                end
                return v2.idx < v3.idx
            end)
            return { objects = Q2 }
        end
        RP = function(v5)
            local Rp
            Rp = nil
            local Rq = type(v5) ~= "table" or type(v5.idx) ~= "string" or type(v5.type) ~= "string" or SaveManager.Ignore[v5.idx]
            if Rq then
                return false
            end
            Rp = RQ(v5.type, v5.idx)
            if not Rp then
                return false
            end
            local Rq_1 = pcall(function()
                if v5.type == "Input" then
                    if type(v5.text) ~= "string" then
                        return
                    end
                    Rp:SetValue(v5.text)
                elseif v5.type == "ColorPicker" then
                    Rp:SetValueRGB(Color3.fromHex(v5.value), v5.transparency)
                elseif v5.type == "KeyPicker" then
                    Rp:SetValue({ v5.key, v5.mode, v5.modifiers })
                    if v5.mode == "Toggle" and v5.toggled ~= nil then
                        Rp.Toggled = v5.toggled
                        Rp:Update()
                    end
                else
                    Rp:SetValue(v5.value)
                end
            end)
            return Rq_1
        end
        RR:AddDivider()
        RR:AddInput("SaveManager_ImportSource", { Text = "在此粘贴导出的配置", Finished = true, AllowEmpty = true })
        RR:AddButton("导出配置到剪贴板", function()
            local Rt_1
            local Rs_1
            Rs_1, Rt_1 = pcall(HttpService.JSONEncode, HttpService, RN())
            if Rs_1 then
                local Rs_2 = A7(setclipboard) and setclipboard
                local Ru = Rs_2
                if not Ru then
                    local Rs_3 = A7(toclipboard) and toclipboard
                    local Rv = Rs_3
                    local Rz = if Rv then 1 else 0
                    local Rx = 3144 * Rz + 3616 * (1 - Rz)
                    local Ry = 3128 * Rz + 1674 * (1 - Rz)
                    if not ((Rx * 2340 + Ry * 3606 + Rx * Ry) % 16777213 == 11693747) then
                        Rv = nil
                    end
                    Ru = Rv
                end
                local Rs_4 = Ru
                local Ru_1 = type(Rs_4) == "function" and pcall(Rs_4, Rt_1)
                if Ru_1 then
                    Library:Notify("配置已复制到剪贴板", 6)
                    return
                end
                Library:Notify("你的执行器不支持复制到剪贴板")
                return
            end
            Library:Notify("配置编码失败")
        end)
        RR:AddButton("从剪贴板文本导入配置", function()
            local RC_1
            local RA = Options.SaveManager_ImportSource.Value
            local RA_1
            local RG = if RA then 1 else 0
            local RE = 898 * RG + 2037 * (1 - RG)
            local RF = 232 * RG + 629 * (1 - RG)
            if not ((RE * 1574 + RF * 3070 + RE * RF) % 16777213 == 2334028) then
                RA = ""
            end
            local RB = tostring(RA):match("^%s*(.-)%s*$")
            if RB == "" then
                Library:Notify("请先将导出的配置粘贴到框中")
                return
            end
            if #RB > 262144 then
                Library:Notify("该配置过大")
                return
            end
            RA_1, RC_1 = pcall(HttpService.JSONDecode, HttpService, RB)
            local RB_1 = not RA_1 or type(RC_1) ~= "table" or type(RC_1.objects) ~= "table"
            if RB_1 then
                Library:Notify("这不是有效的导出配置")
                return
            end
            if #RC_1.objects > 2048 then
                Library:Notify("该配置记录过多")
                return
            end
            local RA_2 = 0
            for i, v in ipairs(RC_1.objects) do
                if RP(v) then
                    RA_2 += 1
                end
            end
            if RA_2 == 0 then
                Library:Notify("该配置中没有与本脚本匹配的设置")
                return
            end
            Options.SaveManager_ImportSource:SetValue("")
            local RC_2 = RA_2 == 1 and ""
            local RG_1 = if RC_2 then 1 else 0
            local RE_1 = 1699 * RG_1 + 33 * (1 - RG_1)
            local RF_1 = 588 * RG_1 + 3693 * (1 - RG_1)
            if not ((RE_1 * 2420 + RF_1 * 436 + RE_1 * RF_1) % 16777213 == 5366960) then
                RC_2 = "s"
            end
            Library:Notify(("已导入 %d 项设置%s"):format(RA_2, RC_2), 6)
        end)
        ThemeManager:LoadDefault()
        SaveManager:LoadAutoloadConfig()
        if Options.ChopZones then
            Bs.SetChopZones(Options.ChopZones.Value)
        end
        if Options.TrainArea then
            Bs.SetTrainArea(Options.TrainArea.Value)
        end
        if Options.LootRarities then
            Bs.SetLootRarities(Options.LootRarities.Value)
        end
        if Options.LootRadius then
            Bs.SetLootRadius(Options.LootRadius.Value)
        end
        if Options.SellRarities then
            Bs.SetSellRarities(Options.SellRarities.Value)
        end
        if Options.SellAtCount then
            Bs.SetSellAtCount(Options.SellAtCount.Value)
        end
        if Options.UpgradeIds then
            Bs.SetUpgradeIds(Options.UpgradeIds.Value)
        end
        if Options.CraftIds then
            Bs.SetCraftIds(Options.CraftIds.Value)
        end
        if Options.AuraMode then
            Bs.SetAuraMode(Options.AuraMode.Value)
        end
        if Toggles.AuraKeepBest then
            Bs.SetAuraKeepBest(Toggles.AuraKeepBest.Value)
        end
        if Toggles.LootTeleport then
            Bs.SetLootTeleport(Toggles.LootTeleport.Value)
        end
        if Toggles.AutoLoot then
            Bs.SetAutoLoot(Toggles.AutoLoot.Value)
        end
        if Toggles.AutoSell then
            Bs.SetAutoSell(Toggles.AutoSell.Value)
        end
        if Toggles.AutoBuyChoppers then
            Bs.SetAutoBuyChoppers(Toggles.AutoBuyChoppers.Value)
        end
        if Toggles.AutoEquipChopper then
            Bs.SetAutoEquipChopper(Toggles.AutoEquipChopper.Value)
        end
        if Toggles.AutoBuyUpgrades then
            Bs.SetAutoBuyUpgrades(Toggles.AutoBuyUpgrades.Value)
        end
        if Toggles.AutoCraft then
            Bs.SetAutoCraft(Toggles.AutoCraft.Value)
        end
        if Toggles.AutoEquipArtifact then
            Bs.SetAutoEquipArtifact(Toggles.AutoEquipArtifact.Value)
        end
        if Toggles.AutoRebirth then
            Bs.SetAutoRebirth(Toggles.AutoRebirth.Value)
        end
        if Toggles.AutoRollAura then
            Bs.SetAutoRollAura(Toggles.AutoRollAura.Value)
        end
        if Toggles.AutoTrain then
            Bs.SetAutoTrain(Toggles.AutoTrain.Value)
        end
        if Toggles.AutoChop then
            Bs.SetAutoChop(Toggles.AutoChop.Value)
        end
        if Toggles.HideUiOnStart.Value then
            Library:Toggle(false)
        end
    end
    vB()
end
R4_29()
