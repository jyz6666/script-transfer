-- 游戏：+1 Fish Per Click（PlaceId 138831961498372）
-- 原文件：+1 Fish Per Click [138831961498372].lua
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
local BY_NAMESPACE = "138831961498372"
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
local wy_25, RunService, wy_30, wy_42, wy_44, wy_47
local oC
local pj
local og
local o0
local nY
local oI
local pp
local om
local o6
local n3
local connection2
local nL
local ov
local pc
local n9
local oU
local nR
local oB
local pi
local of
local ClaimIndex
local oH
local ol
local n2
local oN
local ou
local pb
local n8
local oT
local oA
local ph
local oe
local oZ
local nW
local Toggles
local pn
local ok
local o4
local n1
local oM
local pt
local nJ
local InfiniteMath
local ot
local n7
local oS
local nP
local oz
local pg
local od
local oY
local nV
local oF
local pm
local oj
local CurrentCamera
local n0
local oL
local PlrData
local oq
local HttpService
local n6
local LocalPlayer
local TeleportToWorld
local Click
local FishData
local oc
local oX
local ToggleBoat
local oE
local pl
local oi
local o2
local n_
local SaveManager
local pr
local MainModule
local op
local o8
local n5
local oQ
local nN
local ox
local VirtualUser
local ob
local Label
local nT
local oD
local pk
local oh
local o1
local nZ
local oJ
local pq
local oo
local o7
local n4
local oP
local nM
local ow
local pd
local oa
local Workspace
local nS
function fns.fn9(gm, gn)
    return string.format('<font color="%s">%s</font>', gn, gm)
end
function fns.fn14(bD, bE)
    local rn = {}
    local ro = {}
    for k, v in bD do
        local rp_1 = type(v) == "table" and v.Pass == nil and v.Name
        if rp_1 then
            rn[#rn + 1] = k
        end
    end
    table.sort(rn, function(bK, bL)
        local rk_1
        local rj_1
        rj_1, rk_1 = tonumber(bK), tonumber(bL)
        if rj_1 and rk_1 then
            return rj_1 < rk_1
        elseif rj_1 then
            return true
        elseif rk_1 then
            return false
        else
            return tostring(bK) < tostring(bL)
        end
    end)
    local rp_2 = {}
    for k, v in rn do
        local Name = bD[v].Name
        local rr_1 = rp_2[Name] or 0
        rp_2[Name] = rr_1 + 1
    end
    local rq_2 = {}
    local rr_2 = {}
    for k, v in rn do
        local rn_1 = bD[v]
        local rs = rn_1.Name
        if rp_2[rs] > 1 then
            rs = rs .. " [" .. tostring(v) .. "]"
        end
        local rt = tostring(v)
        local ru = rn_1.Price or 0
        local rv = tonumber(rn_1[bE]) or 0
        local rn_2 = { Id = rt, Name = rs, Price = ru, Power = rv }
        ro[#ro + 1] = rn_2
        rr_2[#rr_2 + 1] = rs
        rq_2[rs] = rn_2
    end
    return ro, rr_2, rq_2
end
function fns.onInputChanged(i_)
    local UserInputType = i_.UserInputType
    if UserInputType == Enum.UserInputType.MouseMovement or UserInputType == Enum.UserInputType.Gamepad1 then
        n7 = tick()
    end
end
function fns.fn30(bo)
    local data = PlrData.data
    local q6 = data and data.rods
    local q6_1 = type(q6) == "table" and q6[tostring(bo)] ~= nil
    return q6_1
end
function fns.worker()
    local uC_1
    while true do
        task.wait(1)
        if o0.Unloaded then
            break
        end
        local uB = math.floor(os.clock() - ov)
        if uB < 60 then
            uC_1 = uB .. "s"
        elseif uB < 3600 then
            uC_1 = string.format("%dm %ds", uB // 60, uB % 60)
        else
            uC_1 = string.format("%dh %dm", uB // 3600, uB % 3600 // 60)
        end
        Label:SetText(of("会话时长", uC_1, nN))
    end
end
function fns.fn41(dN)
    local sF = dN and dN.Model
    if not sF then
        return nil
    end
    local sF_1 = sF:FindFirstChild("spawn") or sF.PrimaryPart or sF:FindFirstChild("wall")
    local sK = if sF_1 then 1 else 0
    local sI = 1949 * sK + 509 * (1 - sK)
    local sJ = 1859 * sK + 2734 * (1 - sK)
    if not ((sI * 191 + sJ * 786 + sI * sJ) % 16777213 == 5456624) then
        sF_1 = sF:FindFirstChildWhichIsA("BasePart")
    end
    return sF_1
end
function fns.fn50()
    local qu = oN()
    local qv = qu and qu:FindFirstChild("HumanoidRootPart")
    return qv
end
function fns.fn67()
    local ux_1
    local uw_1
    if identifyexecutor then
        ux_1, uw_1 = identifyexecutor()
        local uy = ux_1 ~= ""
        local uz = type(ux_1) == "string" and uy
        if uz then
            local uy_1 = type(uw_1) == "string" and uw_1 ~= "" and ux_1 .. " " .. uw_1
            pr = uy_1 or ux_1
        end
    end
end
function fns.fn73(b7)
    local rQ = tostring(b7):match("%d+")
    local rR = rQ and "World " .. rQ
    local rQ_1 = rR or tostring(b7)
    return rQ_1
end
function fns.fn104(eA)
    local tk = not eA
    local tq = if tk then 1 else 0
    local to = 2961 * tq + 992 * (1 - tq)
    local tp = 532 * tq + 114 * (1 - tq)
    if not ((to * 2969 + tp * 3043 + to * tp) % 16777213 == 11985337) then
        tk = not eA.Parent
    end
    if tk then
        return false
    end
    local tk_1 = oo()
    if tk_1 and (tk_1.Position - eA.Position).Magnitude > 12 then
        nR(eA.CFrame + Vector3.new(0, 4, 0))
        task.wait(0.15)
    end
    local tk_2 = oZ()
    nS(oq, eA)
    local tl_1 = os.clock()
    while true do
        local tm = oZ() <= tk_2 and os.clock() - tl_1 < 2
        if tm then
            local tm_1 = o0.Unloaded or not n3("AutoCollect")
            if tm_1 then
                return false
            end
            task.wait(0.05)
            continue
        end
        break
    end
    return oZ() > tk_2
end
function fns.fn105()
    local data = PlrData.data
    local tN = not data
    local tS = if tN then 1 else 0
    local tQ = 1988 * tS + 2632 * (1 - tS)
    local tR = 3310 * tS + 1856 * (1 - tS)
    if not ((tQ * 269 + tR * 1423 + tQ * tR) % 16777213 == 11825182) then
        tN = not data.stats
    end
    if tN then
        return
    end
    local tN_1 = tonumber(data.stats.rebirths) or 0
    local tN_2 = tonumber(data.stats.lvl) or 0
    local tN_3 = MainModule.GetRebirthReq(tN_1)
    if typeof(tN_3) == "table" then
        local tO_1 = (tonumber(tostring(tN_3)))
        local tS_1 = if tO_1 then 1 else 0
        local tQ_1 = 2895 * tS_1 + 3901 * (1 - tS_1)
        local tR_1 = 621 * tS_1 + 573 * (1 - tS_1)
        if not ((tQ_1 * 2884 + tR_1 * 1474 + tQ_1 * tR_1) % 16777213 == 11062329) then
            tO_1 = 0
        end
        tN_3 = tO_1
    end
    local tO_2 = (tonumber(tN_3))
    local tS_2 = if tO_2 then 1 else 0
    local tQ_2 = 4075 * tS_2 + 1610 * (1 - tS_2)
    local tR_2 = 2149 * tS_2 + 3392 * (1 - tS_2)
    if not ((tQ_2 * 3350 + tR_2 * 2863 + tQ_2 * tR_2) % 16777213 == 11783799) then
        tO_2 = 0
    end
    if tN_2 >= tO_2 then
        nS(ol)
        task.wait(0.4)
    end
end
function fns.fn112(gp, gq, gr)
    return string.format("<b>%s</b> %s %s", gp, ox("-", "#5a6070"), ox(gq, gr))
end
function fns.fn120()
    if ow() then
        local tw = if n3("AutoSell") then 1 else 0
        if tw == 1 then
            ok()
        end
        return
    end
    for k, v in pm() do
        local tr_1 = o0.Unloaded or not n3("AutoCollect")
        if tr_1 then
            return
        end
        if ow() then
            break
        elseif oE(v.World) then
            local tr_2 = pq(v)
            if tr_2 then
                nR(tr_2)
                local tr_3 = os.clock()
                while true do
                    local ts = #oa(v) == 0 and os.clock() - tr_3 < 2
                    if ts then
                        local ts_1 = o0.Unloaded or not n3("AutoCollect")
                        if ts_1 then
                            return
                        end
                        task.wait(0.15)
                        continue
                    end
                    break
                end
            end
            for k, v in oa(v) do
                local tr_4 = o0.Unloaded or not n3("AutoCollect")
                if tr_4 then
                    return
                end
                if ow() then
                    break
                end
                nY(v)
                task.wait(0.1)
            end
        end
    end
    local tr_5 = ow() and n3("AutoSell")
    if tr_5 then
        ok()
    end
end
function fns.worker6()
    while not o0.Unloaded do
        task.wait(0.7)
        if n3("AutoBuyRod") then
            pcall(nT)
        end
    end
end
function fns.onCopyLitecoinAddress()
    nP(pg, "Copied Litecoin address")
end
function fns.fn150()
    if not Toggles.Fly.Value then
        local u2 = oI()
        if u2 then
            u2.PlatformStand = false
        end
    end
end
function fns.fn155(aF)
    for k in aF do
        return true
    end
    return false
end
function fns.fn161(cz)
    local sd = FishData[cz]
    return sd and sd.Rarity or nil
end
function fns.fn162()
    local data = PlrData.data
    local qR = data and data.tripBackpack
    local qR_1 = type(qR) == "table" and qR
    return qR_1 or {}
end
function fns.fn170()
    local ug = nL(oD.AutoBuyUpgradeTarget)
    if not ph(ug) then
        return
    end
    local data2 = PlrData.data
    local uj = data2 and data2.stats
    if type(uj) ~= "table" then
        return
    end
    for k, v in n2 do
        if ug[v] then
            local ui_1 = nZ[v]
            local uk = tonumber(uj[ui_1]) or 0
            local uk_1 = MainModule.GetUpgradePrice(ui_1, uk)
            local ul_1 = uk_1 ~= nil and oP(uk_1)
            if ul_1 then
                nS(n0, ui_1)
                task.wait(0.25)
                local data = PlrData.data
                uj = data and data.stats or uj
            end
        end
    end
end
function fns.fn188(jj, jk)
    local vv_1 = (jj == "Toggle" and Toggles or oD)[jk]
    local vu_2 = type(vv_1) == "table" and vv_1.Type == jj
    return vu_2 and vv_1 or nil
end
function fns.fn197(jr, js)
    local Type = js.Type
    if Type == "Toggle" then
        return { idx = jr, type = "Toggle", value = js.Value == true }
    elseif Type == "Slider" then
        return { idx = jr, type = "Slider", value = tostring(js.Value) }
    elseif Type == "Dropdown" then
        return { idx = jr, type = "Dropdown", multi = js.Multi == true, value = js.Value }
    elseif Type == "Input" then
        local vz = js.Value or ""
        return { idx = jr, type = "Input", text = tostring(vz) }
    elseif Type == "ColorPicker" then
        return { idx = jr, type = "ColorPicker", value = js.Value:ToHex(), transparency = js.Transparency }
    elseif Type == "KeyPicker" then
        return {
            idx = jr,
            type = "KeyPicker",
            mode = js.Mode,
            key = js.Value,
            modifiers = js.Modifiers,
            toggled = js.Toggled
        }
    else
        return nil
    end
end
function fns.onExportConfigToClipboard()
    local v8_1
    local v7_1
    v7_1, v8_1 = pcall(HttpService.JSONEncode, HttpService, oJ())
    if not v7_1 then
        o0:Notify("配置编码失败")
        return
    end
    local v7_2 = setclipboard or toclipboard
    local v7_3 = type(v7_2) ~= "function" or not pcall(v7_2, v8_1)
    if v7_3 then
        o0:Notify("你的执行器不支持复制到剪贴板")
        return
    end
    o0:Notify("配置已复制到剪贴板", 6)
end
function fns.fn260(aI)
    if typeof(aI) == "table" then
        return aI
    end
    local new = InfiniteMath.new
    local qJ = tonumber(aI) or 0
    return new(qJ)
end
function fns.fn284()
    return LocalPlayer.Character
end
function fns.onJumpRequest()
    if o0.Unloaded then
        return
    end
    if Toggles.InfJump and Toggles.InfJump.Value then
        local uU_1 = oI()
        if uU_1 then
            uU_1:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end
end
function fns.onCopyBitcoinAddress()
    nP(pc, "Copied Bitcoin address")
end
function fns.fn313(cE)
    if not n3("AutoSell") then
        return true
    end
    if (oD.AutoSellMode and oD.AutoSellMode.Value or om) ~= oi then
        return true
    end
    local sg_2 = nL(oD.AutoSellRarities)
    if not ph(sg_2) then
        return true
    end
    return cE ~= nil and sg_2[cE] == true
end
function fns.fn322()
    return #pk()
end
function fns.fn323(aB)
    local qA = aB and aB.Value
    if typeof(qA) ~= "table" then
        return {}
    end
    return qA
end
function fns.onStepped()
    if o0.Unloaded then
        return
    end
    if Toggles.NoClip and Toggles.NoClip.Value then
        local uM_1 = oN()
        if uM_1 then
            for i, descendant in uM_1:GetDescendants() do
                local uM_2 = descendant:IsA("BasePart") and descendant.CanCollide
                if uM_2 then
                    descendant.CanCollide = false
                end
            end
        end
    end
end
function fns.fn372()
    pl(Toggles.AntiGameplayPause.Value)
end
function fns.worker4()
    while not o0.Unloaded do
        task.wait(0.5)
        if n3("AutoRebirth") then
            pcall(oU)
        end
    end
end
function fns.worker2()
    while not o0.Unloaded do
        if n3("AutoClick") then
            nS(Click)
        end
        task.wait(0.05)
    end
end
function fns.fn393(cZ)
    oj(cZ)
    n4()
end
function fns.fn402(aS)
    local qO = oN()
    if not qO then
        return
    end
    if qO.PrimaryPart then
        qO:PivotTo(aS)
    else
        local qO_1 = oo()
        if qO_1 then
            qO_1.CFrame = aS
        end
    end
end
function fns.fn419(d8)
    local sZ = d8 and d8.Model
    if not sZ then
        return {}
    end
    local sZ_1 = {}
    for i, child in sZ:GetChildren() do
        local s__1 = child:HasTag("FishPoint") and child:IsA("BasePart") and oB(child)
        if s__1 then
            sZ_1[#sZ_1 + 1] = child
        end
    end
    return sZ_1
end
function fns.fn431()
    n9(ot, oh, "AutoBuyRodMax", nM, og, oL)
end
function fns.onCopyUSDTAddress()
    nP(o1, "Copied USDT address")
end
function fns.onRenderStepped(ia)
    if o0.Unloaded then
        return
    end
    if Toggles.WalkSpeedEnabled and Toggles.WalkSpeedEnabled.Value then
        local uW_1 = oI()
        if uW_1 then
            uW_1.WalkSpeed = oD.WalkSpeed.Value
        end
    end
    if Toggles.Fly and Toggles.Fly.Value then
        local uW_3 = oo()
        local uX = oI()
        if uW_3 and uX then
            uX.PlatformStand = true
            local uX_1 = Vector3.zero
            if pi:IsKeyDown(Enum.KeyCode.W) then
                uX_1 = uX_1 + CurrentCamera.CFrame.LookVector
            end
            if pi:IsKeyDown(Enum.KeyCode.S) then
                uX_1 = uX_1 - CurrentCamera.CFrame.LookVector
            end
            if pi:IsKeyDown(Enum.KeyCode.A) then
                uX_1 = uX_1 - CurrentCamera.CFrame.RightVector
            end
            if pi:IsKeyDown(Enum.KeyCode.D) then
                uX_1 = uX_1 + CurrentCamera.CFrame.RightVector
            end
            if pi:IsKeyDown(Enum.KeyCode.Space) then
                uX_1 = uX_1 + Vector3.new(0, 1, 0)
            end
            local u1 = if pi:IsKeyDown(Enum.KeyCode.LeftControl) then 1 else 0
            if u1 == 1 then
                uX_1 = uX_1 - Vector3.new(0, 1, 0)
            end
            uW_3.Velocity = Vector3.zero
            if uX_1.Magnitude > 0 then
                uW_3.CFrame = uW_3.CFrame + uX_1.Unit * oD.FlySpeed.Value * ia
            end
        end
    end
end
function fns.fn489()
    local data = PlrData.data
    local rd = data and data.stats
    if rd then
        local re = data.stats.rod or ""
        rd = tostring(re)
    end
    return rd
end
function fns.fn497()
    table.clear(oc)
    table.clear(n6)
    local Zones = Workspace:FindFirstChild("Zones")
    if not Zones then
        oc[1] = "World 1 - 1"
        return
    end
    local children = Zones:GetChildren()
    table.sort(children, function(ci, cj)
        return ci.Name < cj.Name
    end)
    for k, v in children do
        local rT_1 = {}
        for i, child in v:GetChildren() do
            local rU_1 = tonumber(child.Name)
            if rU_1 then
                rT_1[#rT_1 + 1] = rU_1
            end
        end
        table.sort(rT_1)
        for k, v2 in rT_1 do
            local rT_2 = n1(v.Name) .. " - " .. tostring(v2)
            oc[#oc + 1] = rT_2
            n6[rT_2] = { World = v.Name, Zone = v2, Model = v:FindFirstChild(tostring(v2)) }
        end
    end
    if #oc == 0 then
        oc[1] = "World 1 - 1"
    end
    local CollectZones = oD.CollectZones
    if CollectZones then
        CollectZones:SetValues(oc)
    end
end
function fns.fn501(cQ)
    return pn(nV(cQ.Name))
end
function fns.onCopyJoinScript_JobID()
    local gJ = string.format('game:GetService("TeleportService"):TeleportToPlaceInstance(%d, "%s", game:GetService("Players").LocalPlayer)', game.PlaceId, oS)
    nP(gJ, "Copied join script to clipboard")
end
function fns.onUnload()
    o0:Unload()
end
function fns.antiAfkLoop()
    while not o0.Unloaded do
        task.wait(2)
        if Toggles.AntiAfk.Value then
            local vq = tick() - n7
            local vr = tick() - n_
            if vq >= 300 and vr >= 60 then
                pcall(nJ)
            else
                if vq < 300 and vr >= 300 then
                    pcall(nJ)
                end
            end
        end
    end
end
function fns.antiGameplayPauseLoop()
    while not o0.Unloaded do
        task.wait(1)
        if Toggles.AntiGameplayPause.Value then
            pl(true)
        end
    end
end
function fns.fn543()
    local sq = n8
    local sv = if sq then 1 else 0
    local st = 3363 * sv + 1276 * (1 - sv)
    local su = 654 * sv + 1564 * (1 - sv)
    if not ((st * 262 + su * 3684 + st * su) % 16777213 == 5489844) then
        sq = oZ() <= 0
    end
    if sq then
        return
    end
    n8 = true
    o7()
    pcall(function()
        n5:FireServer("all")
    end)
    local sq_1 = os.clock()
    while true do
        local sr = oZ() > 0 and os.clock() - sq_1 < 3
        if sr then
            if o0.Unloaded then
                break
            end
            task.wait(0.1)
            continue
        end
        break
    end
    n8 = false
end
function fns.fn562(ab, ac)
    if setclipboard then
        setclipboard(ab)
    elseif toclipboard then
        toclipboard(ab)
    end
    o0:Notify(ac)
end
function fns.fn588()
    pb:Disconnect()
    connection2:Disconnect()
    pl(false)
    print("Unloaded!")
end
function fns.fn596(aL)
    local data = PlrData.data
    local qL_1 = data and data.stats and data.stats.cash or 0
    return o2(qL_1) >= o2(aL)
end
local function fn626()
    local qr = oN()
    local qs = qr and qr:FindFirstChildOfClass("Humanoid")
    return qs
end
local function fn631()
    local data = PlrData.data
    local qY = data and data.stats and data.stats.slots
    local qY_1 = (tonumber(qY))
    local q1 = if qY_1 then 1 else 0
    local q_ = 964 * q1 + 1749 * (1 - q1)
    local q0 = 2930 * q1 + 149 * (1 - q1)
    if not ((q_ * 1069 + q0 * 3087 + q_ * q0) % 16777213 == 12899946) then
        qY_1 = 3
    end
    return qY_1
end
local function worker5()
    while not o0.Unloaded do
        task.wait(0.7)
        if n3("AutoBuyBoat") then
            pcall(op)
        end
    end
end
local function worker9()
    while not o0.Unloaded do
        task.wait(0.5)
        if n3("AutoSell") then
            pcall(ok)
        end
    end
end
local function fn670()
    if not workspace.CurrentCamera then
        return
    end
    VirtualUser:Button2Down(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
    task.wait(0.1)
    VirtualUser:Button2Up(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
    n_ = tick()
end
local function onInputBegan()
    n7 = tick()
end
local function fn707(dE)
    if pp() == dE then
        return true
    elseif not o8(dE) then
        return false
    else
        nS(TeleportToWorld, dE)
        local sC = os.clock()
        while true do
            local sD = pp() ~= dE and os.clock() - sC < 8
            if sD then
                if o0.Unloaded then
                    return false
                end
                task.wait(0.2)
                continue
            end
            break
        end
        return pp() == dE
    end
end
local function onCopySolanaAddress()
    nP(oX, "Copied Solana address")
end
local function onImportConfigFromClipboardTex()
    local wg_1
    local we = oD.SaveManager_ImportSource.Value or ""
    local we_1
    local wf = tostring(we):match("^%s*(.-)%s*$")
    if wf == "" then
        o0:Notify("请先将导出的配置粘贴到框中")
        return
    end
    we_1, wg_1 = pcall(HttpService.JSONDecode, HttpService, wf)
    local wf_1 = not we_1
    local wk = if wf_1 then 1 else 0
    local wi = 344 * wk + 2326 * (1 - wk)
    local wj = 473 * wk + 3941 * (1 - wk)
    if not ((wi * 2350 + wj * 2901 + wi * wj) % 16777213 == 2343285) then
        wf_1 = type(wg_1) ~= "table"
    end
    if not wf_1 then
        wf_1 = type(wg_1.objects) ~= "table"
    end
    if wf_1 then
        o0:Notify("这不是有效的导出配置")
        return
    end
    local we_2 = 0
    for k, v in wg_1.objects do
        if pt(v) then
            we_2 += 1
        end
    end
    if we_2 == 0 then
        o0:Notify("该配置中没有与本脚本匹配的设置")
        return
    end
    oD.SaveManager_ImportSource:SetValue("")
    local wg_2 = we_2 == 1 and "" or "s"
    o0:Notify(("已导入 %d 项设置%s"):format(we_2, wg_2), 6)
end
local function fn737(dx)
    local data = PlrData.data
    local sA = data and data.worlds
    local sA_1 = type(sA) == "table" and sA[dx] ~= nil
    return sA_1
end
local function fn740()
    local data = PlrData.data
    local t7_1 = data and data.index
    if type(t7_1) ~= "table" then
        return
    end
    for k, v in t7_1 do
        if v == 0 then
            nS(ClaimIndex, k)
            task.wait(0.15)
        end
    end
end
local function fn741()
    return oZ() >= oQ()
end
local function fn782()
    if not Toggles.WalkSpeedEnabled.Value then
        local u7 = oI()
        if u7 then
            u7.WalkSpeed = 16
        end
    end
end
local function fn809(dS)
    local sL = nW(dS)
    if sL then
        return sL.CFrame + Vector3.new(0, 4, 0)
    end
    local sL_1 = Workspace:FindFirstChild("Zones") and Workspace.Zones:FindFirstChild(dS.World)
    if not sL_1 then
        return nil
    end
    local sL_2 = {}
    for i, child in sL_1:GetChildren() do
        local sM_1 = tonumber(child.Name)
        local sN_1 = child:FindFirstChild("spawn") or child.PrimaryPart
        if sM_1 and sN_1 then
            sL_2[#sL_2 + 1] = { n = sM_1, pos = sN_1.Position }
        end
    end
    if #sL_2 == 0 then
        return nil
    end
    table.sort(sL_2, function(d3, d4)
        return d3.n < d4.n
    end)
    local sM_2 = sL_2[1]
    local sN_3 = Vector3.new(0, 0, -117.213)
    if #sL_2 >= 2 then
        sN_3 = (sL_2[2].pos - sL_2[1].pos) / (sL_2[2].n - sL_2[1].n)
    end
    return CFrame.new(sM_2.pos + sN_3 * (dS.Zone - sM_2.n) + Vector3.new(0, 4, 0))
end
local function fn810()
    nS(ToggleBoat, true)
end
local function fn829()
    local s7 = nL(oD.CollectZones)
    local s8 = {}
    if ph(s7) then
        for k in s7 do
            local s7_1 = n6[k]
            if s7_1 then
                s8[#s8 + 1] = s7_1
            end
        end
    end
    if #s8 == 0 then
        local data = PlrData.data
        local ta = data and data.world
        local tj = if ta then 1 else 0
        local th = 4028 * tj + 3791 * (1 - tj)
        local ti = 3668 * tj + 1163 * (1 - tj)
        if not ((th * 2036 + ti * 3116 + th * ti) % 16777213 == 850774) then
            ta = "world1"
        end
        local s9_1 = data
        local tb = ta
        if s9_1 then
            s9_1 = data.zone
        end
        local s9_2 = s9_1 or 1
        local s7_4 = n1(tb) .. " - " .. tostring(s9_2)
        local s9_3 = n6[s7_4] or n6[oc[1]]
        s8[1] = s9_3
    end
    return s8
end
local function fn831(aw)
    local qx = Toggles[aw]
    return qx ~= nil and qx.Value == true
end
local function worker3()
    while not o0.Unloaded do
        if n3("AutoCollect") then
            pcall(oH)
        end
        task.wait(0.2)
    end
end
local function fn871()
    local sj = oo()
    if not sj then
        return false
    end
    return (sj.Position - od.Position).Magnitude < 100
end
local function fn884()
    local vF = {}
    for k, v in { Toggles, oD } do
        for k, v in v do
            local vG = type(v) == "table" and type(v.Type) == "string" and not SaveManager.Ignore[k]
            if vG then
                local vG_1 = oY(k, v)
                if vG_1 then
                    vF[#vF + 1] = vG_1
                end
            end
        end
    end
    table.sort(vF, function(jE, jF)
        if jE.type ~= jF.type then
            return jE.type < jF.type
        end
        return jE.idx < jF.idx
    end)
    return { objects = vF }
end
local function fn888(bh)
    local data = PlrData.data
    local q3 = data and data.boats
    local q3_1 = type(q3) == "table" and q3[tostring(bh)] ~= nil
    return q3_1
end
local function fn943()
    n9(oF, oz, "AutoBuyBoatMax", oe, ob, o4)
end
local function fn983()
    local data = PlrData.data
    local q9 = data and data.stats
    if q9 then
        local ra = data.stats.boat or ""
        q9 = tostring(ra)
    end
    return q9
end
local function fn994()
    local data = PlrData.data
    return data and data.world or "world1"
end
local function worker8()
    while not o0.Unloaded do
        task.wait(0.7)
        if n3("AutoBuyUpgrades") then
            pcall(oC)
        end
    end
end
local function worker7()
    while not o0.Unloaded do
        task.wait(1)
        if n3("AutoClaimIndex") then
            pcall(pd)
        end
    end
end
local function fn1038()
    o0.ScreenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")
end
local function onCopyEthereumAddress()
    nP(o6, "Copied Ethereum address")
end
local function fn1051(fg, fh, fi, fj, fk, fl)
    local tW_1 = fh[oD[fi] and oD[fi].Value] or fg[#fg]
    local tX_1 = tonumber(tW_1.Id) or 0
    local tY
    local tX_2 = nil
    for k, v in fg do
        local tZ = tonumber(v.Id) or 0
        if tZ <= tX_1 then
            if fj(v.Id) then
                if not tY or v.Power > tY.Power then
                    tY = v
                end
            elseif oP(v.Price) then
                if not tX_2 or v.Power > tX_2.Power then
                    tX_2 = v
                end
            end
        end
    end
    if tX_2 then
        nS(fk, tX_2.Id)
        task.wait(0.25)
        return
    end
    local tW_3 = tY and fl() ~= tY.Id
    if tW_3 then
        nS(fk, tY.Id)
        task.wait(0.25)
    end
end
MainModule = nil
local nI
nJ = nil
nL = nil
nM = nil
nN = nil
TeleportToWorld = nil
nP = nil
nR = nil
nS = nil
nT = nil
ToggleBoat = nil
nV = nil
nW = nil
ClaimIndex = nil
nY = nil
nZ = nil
n_ = nil
n0 = nil
n1 = nil
n2 = nil
n3 = nil
n4 = nil
n5 = nil
n6 = nil
n7 = nil
n8 = nil
n9 = nil
oa = nil
ob = nil
oc = nil
od = nil
oe = nil
of = nil
og = nil
oh = nil
oi = nil
oj = nil
ok = nil
ol = nil
om = nil
oo = nil
op = nil
oq = nil
ot = nil
ou = nil
ov = nil
ow = nil
local nK, ReturnTo
ox = nil
Click = nil
oz = nil
oA = nil
oB = nil
oC = nil
oD = nil
oE = nil
oF = nil
Toggles = nil
oH = nil
oI = nil
oJ = nil
SaveManager = nil
oL = nil
oM = nil
oN = nil
connection2 = nil
oP = nil
oQ = nil
LocalPlayer = nil
oS = nil
oT = nil
oU = nil
Workspace = nil
Label = nil
oX = nil
oY = nil
oZ = nil
o0 = nil
o1 = nil
o2 = nil
CurrentCamera = nil
o4 = nil
o6 = nil
o7 = nil
o8 = nil
HttpService = nil
InfiniteMath = nil
pb = nil
pc = nil
pd = nil
VirtualUser = nil
FishData = nil
pg = nil
ph = nil
pi = nil
pj = nil
local o_, o5
pk = nil
pl = nil
pm = nil
pn = nil
pp = nil
pq = nil
pr = nil
PlrData = nil
pt = nil
local po
po = nil
wy_25, wy_42, RunService, pi, VirtualUser, HttpService, o5, o_, Workspace, LocalPlayer = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
if ((not o_) and (o_ or Workspace) or (Workspace or not LocalPlayer) and (wy_42 or not o_)) and (wy_42 and (Workspace or RunService) and (not wy_42 or 39 or not wy_42)) and (not o_ or o_ or Workspace and o_ or (wy_42 or RunService) and (LocalPlayer and wy_42) or (not Workspace and RunService or not wy_42 and o_) and (not Workspace or not Workspace or (o_ or not LocalPlayer))) or not (((not o_) and (o_ or Workspace) or (Workspace or not LocalPlayer) and (wy_42 or not o_)) and (wy_42 and (Workspace or RunService) and (not wy_42 or 39 or not wy_42)) and (not o_ or o_ or Workspace and o_ or (wy_42 or RunService) and (LocalPlayer and wy_42) or (not Workspace and RunService or not wy_42 and o_) and (not Workspace or not Workspace or (o_ or not LocalPlayer)))) then
    wy_25 = game:GetService("Players")
else
    o5 = game:GetService("Players")
end
wy_42 = game:GetService("ReplicatedStorage")
RunService = game:GetService("RunService")
pi = game:GetService("UserInputService")
VirtualUser = game:GetService("VirtualUser")
HttpService = game:GetService("HttpService")
if ((not RunService and RunService and false or 7) and ((not RunService or RunService) and false or (not RunService and 7 or RunService and 7)) or ((not RunService or false) and false or (RunService or not RunService)) and ((RunService or 7) and 7 or (RunService or 7) and (not RunService or RunService))) and not ((not RunService and RunService and false or 7) and ((not RunService or RunService) and false or (not RunService and 7 or RunService and 7)) or ((not RunService or false) and false or (RunService or not RunService)) and ((RunService or 7) and 7 or (RunService or 7) and (not RunService or RunService))) then
    o_ = game:GetService("GuiService")
    o5 = game:GetService("CoreGui")
else
    o5 = game:GetService("GuiService")
    o_ = game:GetService("CoreGui")
end
Workspace = game:GetService("Workspace")
LocalPlayer = wy_25.LocalPlayer
if getgenv then
    getgenv().gethui = function()
        return LocalPlayer:WaitForChild("PlayerGui")
    end
end
if setthreadidentity then
    setthreadidentity(8)
end
Click, oq, ol, og, ob, n5, n0, ClaimIndex, ToggleBoat, ReturnTo, TeleportToWorld, MainModule, PlrData, wy_47, FishData, InfiniteMath, o0, SaveManager, Toggles, oD, oA, ou, om, oi, wy_30, n2, nZ = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
local wy_32 = "+1 Fish Per Click"
local wy_12 = wy_42:WaitForChild("Events")
local wy_10 = wy_42:WaitForChild("Modules")
if (not o0 or o0) and (not og or wy_47) and ((not Click or not o0) and (Click or ol)) and not ((not o0 or o0) and (not og or wy_47) and ((not Click or not o0) and (Click or ol))) then
    ol = Click:WaitForChild("Click")
    wy_12 = Click:WaitForChild("CatchFish")
    og = Click:WaitForChild("Rebirth")
    oq = Click:WaitForChild("EquipRod")
else
    Click = wy_12:WaitForChild("Click")
    oq = wy_12:WaitForChild("CatchFish")
    ol = wy_12:WaitForChild("Rebirth")
    og = wy_12:WaitForChild("EquipRod")
end
if ("https://rscripts.net/@Ouroboros" or (not wy_30 or not wy_47)) and (not wy_47 or not wy_30 or (not wy_30 or not wy_47)) or (wy_47 or false) and (wy_30 or false) and (false and (false and wy_47)) or not (("https://rscripts.net/@Ouroboros" or (not wy_30 or not wy_47)) and (not wy_47 or not wy_30 or (not wy_30 or not wy_47)) or (wy_47 or false) and (wy_30 or false) and (false and (false and wy_47))) then
    ob = wy_12:WaitForChild("EquipBoat")
    n5 = wy_12:WaitForChild("Sell")
    n0 = wy_12:WaitForChild("UpgradeStat")
    ClaimIndex = wy_12:WaitForChild("ClaimIndex")
else
    n0 = ClaimIndex:WaitForChild("EquipBoat")
    wy_12 = ClaimIndex:WaitForChild("Sell")
    ob = ClaimIndex:WaitForChild("UpgradeStat")
    n5 = ClaimIndex:WaitForChild("ClaimIndex")
end
ToggleBoat = wy_12:WaitForChild("ToggleBoat")
ReturnTo = wy_12:WaitForChild("ReturnTo")
TeleportToWorld = wy_12:WaitForChild("TeleportToWorld")
MainModule = require(wy_42:WaitForChild("MainModule"))
PlrData = require(wy_10:WaitForChild("PlrData"))
wy_47 = require(wy_10:WaitForChild("BoatData"))
local wy_14 = require(wy_10:WaitForChild("RodData"))
FishData = require(wy_10:WaitForChild("FishData"))
InfiniteMath = require(wy_10:WaitForChild("InfiniteMath"))
o0 = __BY_Library
pcall(fn1038)
local ThemeManager = __BY_ThemeManager
SaveManager = __BY_SaveManager
Toggles = o0.Toggles
oD = o0.Options
ou = "https://rscripts.net/@Ouroboros"
om = "All"
oi = "Filtered"
local wy_17 = {
    "Common",
    "Uncommon",
    "Rare",
    "Epic",
    "Legendary",
    "Artifact",
    "Secret",
    "Cosmic",
    "Stellar",
    "Mythical",
    "Ascended"
}
if ((og or wy_30 or wy_30 and wy_30) and ((not ThemeManager or wy_30) and (ThemeManager and wy_30)) and (ThemeManager and ThemeManager and (ThemeManager or not wy_30) and ((wy_30 or ThemeManager) and (not wy_30 or wy_30))) or (ThemeManager or wy_30) and (ThemeManager or og) and ((wy_30 or not og) and (og or og)) and (not wy_30 and ThemeManager or (ThemeManager or ThemeManager) or wy_30 and og and (wy_30 or not ThemeManager))) and not ((og or wy_30 or wy_30 and wy_30) and ((not ThemeManager or wy_30) and (ThemeManager and wy_30)) and (ThemeManager and ThemeManager and (ThemeManager or not wy_30) and ((wy_30 or ThemeManager) and (not wy_30 or wy_30))) or (ThemeManager or wy_30) and (ThemeManager or og) and ((wy_30 or not og) and (og or og)) and (not wy_30 and ThemeManager or (ThemeManager or ThemeManager) or wy_30 and og and (wy_30 or not ThemeManager))) then
    og = {
        { Id = "boatSpeed", Name = "Boat Speed" },
        { Id = "slots", Name = "Backpack" },
        { Id = "critRate", Name = "Critical Chance" }
    }
else
    wy_30 = {
        { Id = "slots", Name = "Backpack" },
        { Id = "boatSpeed", Name = "Boat Speed" },
        { Id = "critRate", Name = "Critical Chance" }
    }
end
n2 = {}
nZ = {}
for k, v in wy_30 do
    n2[#n2 + 1] = v.Name
    nZ[v.Name] = v.Id
end
oF, oz, ot, oh, nP, pj, oN, oI, oo, n3, nL, ph, o2, oP, oj, nS, pk, oZ, oQ, ow, oe, nM, o4, oL = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
nP = fns.fn562
pj = fn765
wy_42 = fn755
oN = fns.fn284
oI = fn626
oo = fns.fn50
n3 = fn831
nL = fns.fn323
ph = fns.fn155
o2 = fns.fn260
oP = fns.fn596
oj = fns.fn402
nS = function(aY, ...)
    local aZ
    aZ = { ... }
    pcall(function()
        aY:FireServer(table.unpack(aZ))
    end)
end
pk = fns.fn162
oZ = fns.fn322
oQ = fn631
ow = fn741
oe = fn888
nM = fns.fn30
o4 = fn983
oL = fns.fn489
wy_10 = fns.fn14
oF, wy_44, oz = wy_10(wy_47, "Click")
ot, wy_12, oh = wy_10(wy_14, "Mult")
if #wy_44 == 0 then
    wy_44[1] = "Dinghy"
end
if #wy_12 == 0 then
    wy_12[1] = "Fishing Pole"
end
oc, n6, n1, nI = nil, nil, nil, nil
wy_25 = 0
repeat
    wy_10 = (vector.create((wy_25 * 5 + 3) % 11 + 1, (wy_25 * 11 + 7) % 13 + 1, (wy_25 * 10 + 2) % 17 + 1))
    local xX = vector.floor(wy_10) + vector.ceil(wy_10 * -1)
    if vector.dot(xX, xX) == 0 then
        oc = {}
        n6 = {}
        n1 = fns.fn73
        nI = fns.fn497
    else
        n6 = {}
        nI = {}
        oc = fns.fn73
        n1 = fns.fn497
    end
    wy_25 = (wy_25 + 0) % 4
until (wy_25 * 1 + 0) % 4 == 0
if not Workspace:GetAttribute("ZonesLoaded") then
    wy_25 = os.clock()
    while true do
        wy_10 = not Workspace:GetAttribute("ZonesLoaded") and os.clock() - wy_25 < 10
        if wy_10 then
            task.wait(0.1)
            continue
        end
        break
    end
end
od, n8, wy_30, wy_14, nV, pn, oB, n4, nR, po, o7, ok, pp, o8, oE, nW, pq, oa, pm, nY, oH, oU, n9, op, nT, pd, oC = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
nI()
nV = fns.fn161
pn = fns.fn313
oB = fns.fn501
od = CFrame.new(190.139, 19.291, -106.412)
n8 = false
n4 = fn810
nR = fns.fn393
po = fn871
o7 = function()
    local sl
    sl = nil
    if po() then
        return true
    end
    sl = false
    local connection = ReturnTo.OnClientEvent:Connect(function()
        sl = true
    end)
    nS(ReturnTo, "lobby")
    local sn = os.clock()
    while true do
        local so = not sl and os.clock() - sn < 6
        if so then
            if o0.Unloaded then
                break
            end
            task.wait(0.05)
            continue
        end
        break
    end
    connection:Disconnect()
    task.wait(1)
    local sm_1 = sl or po()
    return sm_1
end
ok = fns.fn543
pp = fn994
o8 = fn737
oE = fn707
nW = fns.fn41
pq = fn809
oa = fns.fn419
pm = fn829
nY = fns.fn104
oH = fns.fn120
oU = fns.fn105
if (not pp and pn or not wy_14 and not wy_14 or pn and pn and (pp and pp) or (not n4 and pp and (not n9 and nT) or (n9 or wy_14) and (wy_14 and pn))) and ((n4 or not pp) and (pn or not n4) and ((n9 or not nT) and (wy_14 and not pn)) or (pp and not nT or (n9 or pn) or (pn or not n9 or not nT and pp))) or not ((not pp and pn or not wy_14 and not wy_14 or pn and pn and (pp and pp) or (not n4 and pp and (not n9 and nT) or (n9 or wy_14) and (wy_14 and pn))) and ((n4 or not pp) and (pn or not n4) and ((n9 or not nT) and (wy_14 and not pn)) or (pp and not nT or (n9 or pn) or (pn or not n9 or not nT and pp)))) then
    n9 = fn1051
    op = fn943
    nT = fns.fn431
    pd = fn740
else
    op = fn1051
    pd = fn943
    n9 = fns.fn431
    nT = fn740
end
oC = fns.fn170
if (oa and oa or (not oa or not oa)) and ((not oa or oE) and (oE and oa)) or not ((oa and oa or (not oa or not oa)) and ((not oa or oE) and (oE and oa))) then
    wy_30 = o0:CreateWindow({
        Title = "Ouroboros 中心",
        Footer = { { Text = oA, Copyable = true }, "|", wy_32 },
        Icon = 78539693571783,
        NotifySide = "Right",
        ShowCustomCursor = false,
        CornerRadius = 0
    })
else
    wy_32 = oA:CreateWindow({
        Footer = { "|", { Text = o0, Copyable = true }, wy_30 },
        CornerRadius = 0,
        ShowCustomCursor = false,
        Title = "Ouroboros 中心",
        Icon = 78539693571783,
        NotifySide = "Right"
    })
end
wy_14 = {
    Info = wy_30:AddTab("信息", "info"),
    Main = wy_30:AddTab("主页", "fish"),
    Player = wy_30:AddTab("玩家", "person-standing"),
    Settings = wy_30:AddTab("设置", "settings")
}
for k, v in { wy_14.Main, wy_14.Player, wy_14.Settings } do
    wy_42(v)
end
nN, pr, Label, oS, ox, of = nil, nil, nil, nil, nil, nil
ox = fns.fn9
of = fns.fn112
local wy_19 = "#7fd47f"
local wy_34 = "#6ec1ff"
nN = "#e8a34d"
wy_47 = "#8b93a3"
pr = "Unknown"
pcall(fns.fn67)
wy_25 = wy_14.Info:AddLeftGroupbox("账号", "circle-user")
wy_25:AddLabel(of("用户", LocalPlayer.Name, wy_19), true)
wy_25:AddLabel(of("状态", "免密钥", wy_19), true)
wy_25:AddLabel(of("执行器", pr, wy_19), true)
local GameInfoGroup = wy_14.Info:AddLeftGroupbox("游戏信息", "gamepad-2")
GameInfoGroup:AddLabel(ox(wy_32 .. " [" .. tostring(game.PlaceId) .. "]", wy_34), true)
GameInfoGroup:AddLabel(of("地点 ID", tostring(game.PlaceId), wy_34), true)
Label = GameInfoGroup:AddLabel(of("会话时长", "0s", nN), true)
oS = tostring(game.JobId)
wy_30 = #oS > 18
if wy_30 then
    wy_25 = 6
    repeat
        if wy_25 * 96779221 + 10 + 2 <= wy_25 * 96779221 + 10 + 2 + 1 then
            wy_30 = string.sub(oS, 1, 18) .. "..."
        else
            oS = string.sub(wy_30, 1, 18) .. "..."
        end
        wy_25 = (wy_25 + 3) % 8
    until (wy_25 * 5 + 7) % 8 == 4
end
wy_25 = wy_30 or oS
ov, pg, pc, o6, o1, oX, oT, oM = nil, nil, nil, nil, nil, nil, nil, nil
local wy_11 = wy_25
GameInfoGroup:AddLabel(of("服务器", wy_11, wy_47), true)
GameInfoGroup:AddButton({ Text = "复制加入脚本（Job ID）", Func = fns.onCopyJoinScript_JobID })
ov = os.clock()
task.spawn(fns.worker)
wy_30 = wy_14.Info:AddRightGroupbox("脚本", "package")
wy_30:AddLabel(ox("本中心包含", wy_47), true)
wy_30:AddLabel(ox(wy_32, wy_34), true)
wy_42 = wy_14.Info:AddRightGroupbox("功能", "list")
wy_42:AddLabel(ox("自动刷", wy_34), true)
wy_42:AddLabel(ox("自动收集", nN), true)
wy_42:AddLabel(ox("自动商店", wy_19), true)
wy_42:AddLabel(ox("自动出售", wy_47), true)
pg = "LSZPqKSsD1x6QXea2H8JS17nXMLnmtew3w"
pc = "bc1qwc9exvcn3ykjqnsa0t9gakuccr494ljjuuqj99"
o6 = "0xaE95A405D007a6F858E5d35714111B075fEFb40a"
o1 = "0xaE95A405D007a6F858E5d35714111B075fEFb40a"
oX = "Hq5jPHKDKjyHhccc6UULcbYTK6aKBBbTDmHNRXGKBKGp"
local wy_43 = "#345d9d"
local wy_26 = "#f7931a"
local wy_40 = "#627eea"
local wy_9 = "#26a17b"
local wy_23 = "#14f195"
local wy_38 = "#0070ba"
local wy_6 = "#008cff"
local FaqGroup = wy_14.Info:AddRightGroupbox("FAQ", "circle-help")
local FishingGroup = wy_14.Main:AddLeftGroupbox("钓鱼", "fish")
FishingGroup:AddToggle("AutoClick", { Text = "自动点击", Default = false })
FishingGroup:AddToggle("AutoCollect", { Text = "自动收集", Default = false })
FishingGroup:AddDropdown("CollectZones", {
    Text = "区域",
    Values = oc,
    Default = { oc[1] },
    Multi = true,
    SelectAllButtons = true,
    Expandable = true,
    MaxVisibleDropdownItems = 24
})
wy_25 = Workspace:FindFirstChild("Zones")
if wy_25 then
    wy_25.ChildAdded:Connect(function()
        task.defer(nI)
    end)
    for i, child in wy_25:GetChildren() do
        child.ChildAdded:Connect(function()
            task.defer(nI)
        end)
    end
end
nI()
CurrentCamera, n7, n_, pb, connection2, pl, nJ, nK, oY, oJ, pt = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
FishingGroup:AddToggle("AutoRebirth", { Text = "自动重生", Default = false })
FishingGroup:AddToggle("AutoClaimIndex", { Text = "自动领取图鉴", Default = false })
wy_32 = wy_14.Main:AddLeftGroupbox("商店", "shopping-cart")
wy_32:AddToggle("AutoBuyBoat", { Text = "自动购买船", Default = false })
wy_32:AddDropdown("AutoBuyBoatMax", { Text = "最大船", Values = wy_44, Default = wy_44[#wy_44] })
wy_32:AddToggle("AutoBuyRod", { Text = "自动购买鱼竿", Default = false })
wy_32:AddDropdown("AutoBuyRodMax", { Text = "最大鱼竿", Values = wy_12, Default = wy_12[#wy_12] })
wy_32:AddToggle("AutoBuyUpgrades", { Text = "自动购买升级", Default = false })
wy_32:AddDropdown("AutoBuyUpgradeTarget", { Text = "升级", Values = n2, Default = n2, Multi = true, SelectAllButtons = true })
wy_47 = wy_14.Main:AddRightGroupbox("出售中", "tag")
wy_47:AddToggle("AutoSell", { Text = "自动出售", Default = false })
wy_47:AddDropdown("AutoSellMode", { Text = "出售模式", Values = { om, oi }, Default = om })
wy_47:AddDropdown("AutoSellRarities", {
    Text = "稀有度",
    Values = wy_17,
    Default = { "Common", "Uncommon", "Rare" },
    Multi = true,
    SelectAllButtons = true,
    Expandable = true
})
task.spawn(fns.worker2)
task.spawn(worker3)
task.spawn(fns.worker4)
task.spawn(worker5)
task.spawn(fns.worker6)
task.spawn(worker7)
task.spawn(worker8)
task.spawn(worker9)
wy_30 = wy_14.Player:AddLeftGroupbox("移动", "footprints")
wy_30:AddToggle("WalkSpeedEnabled", { Text = "移速", Default = false })
wy_30:AddSlider("WalkSpeed", { Text = "移速数值", Default = 32, Min = 16, Max = 250, Rounding = 0 })
wy_30:AddToggle("InfJump", { Text = "无限跳", Default = false })
wy_30:AddToggle("NoClip", { Text = "穿墙", Default = false })
wy_30:AddToggle("AntiGameplayPause", { Text = "防游戏暂停", Default = true })
wy_42 = wy_14.Player:AddRightGroupbox("飞行", "feather")
wy_42:AddToggle("Fly", { Text = "飞行", Default = false })
wy_42:AddSlider("FlySpeed", { Text = "飞行速度", Default = 60, Min = 10, Max = 400, Rounding = 0 })
RunService.Stepped:Connect(fns.onStepped)
pi.JumpRequest:Connect(fns.onJumpRequest)
CurrentCamera = workspace.CurrentCamera
RunService.RenderStepped:Connect(fns.onRenderStepped)
Toggles.Fly:OnChanged(fns.fn150)
Toggles.WalkSpeedEnabled:OnChanged(fn782)
pl = function(iy)
    pcall(function()
        o5:SetGameplayPausedNotificationEnabled(not iy)
    end)
    pcall(function()
        local RobloxNetworkPauseNotificati = o_:FindFirstChild("RobloxNetworkPauseNotification")
        if RobloxNetworkPauseNotificati then
            RobloxNetworkPauseNotificati.Enabled = not iy
        end
    end)
    if not iy then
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
Toggles.AntiGameplayPause:OnChanged(fns.fn372)
task.spawn(fns.antiGameplayPauseLoop)
wy_10 = wy_14.Settings:AddLeftGroupbox("菜单", "menu")
if wy_32 and not nK or (oY or oY) or not oY and not nK and (wy_32 or not wy_32) or not (wy_32 and not nK or (oY or oY) or not oY and not nK and (wy_32 or not wy_32)) then
    wy_10:AddLabel("菜单按键"):AddKeyPicker("MenuKeybind", { Default = "RightShift", NoUI = true, Text = "菜单按键" })
    o0.ToggleKeybind = oD.MenuKeybind
    n7 = tick()
    n_ = tick()
    pcall(function()
        for k, v in getconnections(LocalPlayer.Idled) do
            local vk = v
            pcall(function()
                vk:Disable()
            end)
        end
    end)
    nJ = fn670
    pb = pi.InputBegan:Connect(onInputBegan)
    connection2 = pi.InputChanged:Connect(fns.onInputChanged)
else
    connection2:AddLabel("菜单按键"):AddKeyPicker("MenuKeybind", { NoUI = true, Text = "菜单按键", Default = "RightShift" })
    wy_10.ToggleKeybind = n_.MenuKeybind
    o0 = tick()
    oD = tick()
    pcall(function()
        for k, v in getconnections(LocalPlayer.Idled) do
            local vk = v
            pcall(function()
                vk:Disable()
            end)
        end
    end)
    n7 = fn670
    pi = nJ.InputBegan:Connect(onInputBegan)
    pb = nJ.InputChanged:Connect(fns.onInputChanged)
end
wy_10:AddToggle("AntiAfk", { Text = "防挂机", Default = true })
wy_10:AddButton("卸载", fns.onUnload)
task.spawn(fns.antiAfkLoop)
o0:OnUnload(fns.fn588)
ThemeManager:SetLibrary(o0)
ThemeManager:SetFolder("OuroborosHub")
ThemeManager:SaveDefault("Linoria")
ThemeManager:ApplyToTab(wy_14.Settings)
ThemeManager:LoadDefault()
SaveManager:SetLibrary(o0)
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({ "MenuKeybind", "SaveManager_ImportSource" })
SaveManager:SetFolder("OuroborosHub/Plus1FishPerClick")
wy_25 = SaveManager:BuildConfigSection(wy_14.Settings)
nK = fns.fn188
oY = fns.fn197
oJ = fn884
pt = function(jH)
    local v1
    v1 = nil
    local v2 = type(jH) ~= "table" or type(jH.idx) ~= "string" or type(jH.type) ~= "string" or SaveManager.Ignore[jH.idx]
    if v2 then
        return false
    end
    v1 = nK(jH.type, jH.idx)
    if not v1 then
        return false
    end
    local v2_1 = pcall(function()
        if jH.type == "Input" then
            if type(jH.text) ~= "string" then
                return
            end
            v1:SetValue(jH.text)
        elseif jH.type == "ColorPicker" then
            v1:SetValueRGB(Color3.fromHex(jH.value), jH.transparency)
        elseif jH.type == "KeyPicker" then
            v1:SetValue({ jH.key, jH.mode, jH.modifiers })
            if jH.mode == "Toggle" and jH.toggled ~= nil then
                v1.Toggled = jH.toggled
                v1:Update()
            end
        else
            v1:SetValue(jH.value)
        end
    end)
    return v2_1
end
if (n7 or pb) and (n7 and wy_42) and (not oJ or not wy_42 or not n7 and not n7) and not ((n7 or pb) and (n7 and wy_42) and (not oJ or not wy_42 or not n7 and not n7)) then
    SaveManager:AddDivider()
    SaveManager:AddInput("SaveManager_ImportSource", { Text = "在此粘贴导出的配置", AllowEmpty = true, Finished = true })
    SaveManager:AddButton("导出配置到剪贴板", fns.onExportConfigToClipboard)
    SaveManager:AddButton("从剪贴板文本导入配置", onImportConfigFromClipboardTex)
    wy_25:LoadAutoloadConfig()
else
    wy_25:AddDivider()
    wy_25:AddInput("SaveManager_ImportSource", { Text = "在此粘贴导出的配置", Finished = true, AllowEmpty = true })
    wy_25:AddButton("导出配置到剪贴板", fns.onExportConfigToClipboard)
    wy_25:AddButton("从剪贴板文本导入配置", onImportConfigFromClipboardTex)
    SaveManager:LoadAutoloadConfig()
end
