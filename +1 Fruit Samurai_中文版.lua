-- 游戏：+1 Fruit Samurai（PlaceId 121143259662420）
-- 原文件：+1 Fruit Samurai [121143259662420].lua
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
local BY_NAMESPACE = "121143259662420"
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
local x4_1, x4_5, x4_7, x4_12, x4_14, x4_16, x4_18, x4_21, x4_24, x4_31, x4_33, x4_35, x4_36, x4_38, x4_39, ScriptsGroup, x4_47, x4_49, x4_51
local oy
local pf
local oX
local oE
local pl
local oi
local o2
local VirtualUser
local oK
local CoreGui
local connection3
local o8
local pQ
local oQ
local px
local connection5
local oW
local pD
local BossQTEEvent
local pk
local oh
local o1
local pJ
local oJ
local oo
local o7
local connection
local oP
local GuiService
local pd
local pV
local oV
local pC
local oC
local pj
local og
local o0
local pI
local oI
local Label
local o6
local pO
local pv
local ov
local pc
local pU
local pB
local GetDataFunc
local pi
local of
local o_
local pH
local UEquipEvent
local Workspace
local om
local o5
local UserInputService
local oN
local pu
local ou
local pb
local oT
local pA
local connection4
local ph
local oe
local oZ
local HttpService
local CurrentCamera2
local pn
local ol
local o4
local pM
local oM
local pt
local ot
local pa
local pS
local oS
local pz
local RebirthModule
local PlayerGui
local pF
local connection2
local oj
local o3
local pL
local ps
local oq
local o9
local pR
local URebirthEvent
local py
function fns.fn2()
    local rB = pv("WinStage") or oq[1]
    local rC = tostring(rB)
    local rB_1 = tonumber(string.match(rC, "Stage (%d+)"))
    return rB_1 or 1
end
function fns.fn6()
    local q0_1
    local q__1
    if typeof(gethui) == "function" then
        q__1, q0_1 = pcall(gethui)
        if q__1 and q0_1 then
            return q0_1
        end
        return CoreGui
    end
    return CoreGui
end
function fns.fn9()
    return pk.Character
end
function fns.fn19(ef)
    local tR = typeof(mousemoveabs) == "function" and typeof(mouse1click) == "function"
    if tR then
        pcall(mousemoveabs, ef.X, ef.Y)
        pcall(mouse1click)
        return true
    end
    return px(ef, ef + Vector2.new(24, 0))
end
function fns.worker2()
    while not pt.Unloaded do
        if pV("AutoGetWin") then
            local wv = pR()
            if not wv then
                pcall(pI)
            end
            local ww = not pk:GetAttribute("IsDash") and not py and not wv and os.clock() - oy >= 0.75
            if ww then
                pcall(pu)
            end
            task.wait(0.2)
        else
            task.wait(0.25)
        end
    end
end
function fns.fn62()
    local LocalFruits = Workspace:FindFirstChild("LocalFruits")
    if not LocalFruits then
        return nil
    end
    local uB
    local uC
    for i, child in ipairs(LocalFruits:GetChildren()) do
        local uA_1 = child:IsA("Model") and child:GetAttribute("IsBoss") and not child:GetAttribute("Sliced")
        if uA_1 then
            uB = uB or child
            local uA_3 = child:FindFirstChild("TargetHighlight") or child:GetAttribute("InSlowMo")
            local uM = if uA_3 then 1 else 0
            local uK = 1145 * uM + 3730 * (1 - uM)
            local uL = 1168 * uM + 2420 * (1 - uM)
            if not ((uK * 2218 + uL * 2327 + uK * uL) % 16777213 == 6594906) then
                uA_3 = child:FindFirstChildWhichIsA("Highlight")
            end
            if uA_3 then
                uC = child
                break
            end
        end
    end
    return uC or uB
end
function fns.fn72(T, U)
    if setclipboard then
        setclipboard(T)
    elseif toclipboard then
        toclipboard(T)
    end
    pt:Notify(U)
end
function fns.fn106(aa, ab)
    return string.format('<font color="%s">%s</font>', ab, aa)
end
function fns.onCharacterAdded()
    py = false
end
function fns.onCopySolanaAddress()
    oI(oT, "Copied Solana address")
end
function fns.fn209(c0)
    local sQ = pJ()
    if #sQ == 0 then
        return nil
    end
    for i, v in ipairs(sQ) do
        if v:GetAttribute("IsBoss") then
            return v
        end
    end
    if c0 then
        for i, v in ipairs(sQ) do
            local sR = (v:GetAttribute("IsTrophy"))
            if sR then
                local sS = pb(v) or 1
                sR = sS == c0
            end
            if sR then
                return v
            end
        end
        for i, v in ipairs(sQ) do
            if not v:GetAttribute("IsTrophy") then
                return v
            end
        end
    end
    for i, v in ipairs(sQ) do
        if not v:GetAttribute("IsTrophy") then
            return v
        end
    end
    return sQ[1]
end
function fns.fn215()
    local leaderstats = pk:FindFirstChild("leaderstats")
    local rw = leaderstats and leaderstats:FindFirstChild("Damage")
    if rw then
        local rw_1 = tonumber(rw.Value) or 1
        return rw_1
    end
    return 1
end
function fns.fn217()
    local vT_1
    local vS_1
    if identifyexecutor then
        vT_1, vS_1 = identifyexecutor()
        local vU = vT_1 ~= ""
        local vV = type(vT_1) == "string" and vU
        if vV then
            local vU_1 = type(vS_1) == "string" and vS_1 ~= "" and vT_1 .. " " .. vS_1
            local vS_2 = vU_1
            local vZ = if vS_2 then 1 else 0
            local vX = 1571 * vZ + 2021 * (1 - vZ)
            local vY = 24 * vZ + 2330 * (1 - vZ)
            if not ((vX * 1848 + vY * 3921 + vX * vY) % 16777213 == 3035016) then
                vS_2 = vT_1
            end
            oN = vS_2
        end
    end
end
function fns.onStepped()
    if pt.Unloaded then
        return
    end
    if o_.NoClip and o_.NoClip.Value then
        local Character = pk.Character
        if Character then
            for i, descendant in ipairs(Character:GetDescendants()) do
                local v2_2 = descendant:IsA("BasePart") and descendant.CanCollide
                if v2_2 then
                    descendant.CanCollide = false
                end
            end
        end
    end
end
function fns.fn234()
    local BossQTEGui = PlayerGui:FindFirstChild("BossQTEGui")
    if BossQTEGui and BossQTEGui.Enabled then
        return BossQTEGui
    end
    return nil
end
function fns.worker3()
    while not pt.Unloaded do
        if pV("AutoTrain2x") then
            pcall(pn)
            task.wait(0.08)
        else
            task.wait(0.25)
        end
    end
end
function fns.fn270()
    local sG = {}
    local LocalFruits = Workspace:FindFirstChild("LocalFruits")
    if not LocalFruits then
        return sG
    end
    for i, child in ipairs(LocalFruits:GetChildren()) do
        local sH_1 = child:IsA("Model") and not child:GetAttribute("Sliced")
        if sH_1 then
            local sH_2 = child:FindFirstChild("TargetHighlight") or child:GetAttribute("IsChoiceTarget")
            if not sH_2 then
                local sI = child:GetAttribute("IsBoss") and child:FindFirstChildWhichIsA("Highlight")
                sH_2 = sI
            end
            if sH_2 then
                sG[#sG + 1] = child
            end
        end
    end
    return sG
end
function fns.fn275()
    if not o_.WalkSpeedEnabled.Value then
        local wo = o1()
        if wo then
            wo.WalkSpeed = 16
        end
    end
end
function fns.fn323()
    connection:Disconnect()
    connection2:Disconnect()
    connection3:Disconnect()
    connection4:Disconnect()
    connection5:Disconnect()
    pH(false)
    print("Unloaded!")
end
function fns.onJumpRequest()
    if pt.Unloaded then
        return
    end
    if o_.InfJump and o_.InfJump.Value then
        local wa_1 = o1()
        if wa_1 then
            wa_1:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end
end
function fns.fn357()
    local q6 = pQ()
    if syn and syn.protect_gui then
        syn.protect_gui(pt.ScreenGui)
    elseif protect_gui then
        protect_gui(pt.ScreenGui)
    end
    pt.ScreenGui.Parent = q6
end
function fns.antiAfkLoop()
    while not pt.Unloaded do
        task.wait(2)
        if o_.AntiAfk.Value then
            local w1 = tick() - pl
            local w2 = tick() - pi
            if w1 >= 300 and w2 >= 60 then
                pcall(oZ)
            else
                if w1 < 300 and w2 >= 300 then
                    pcall(oZ)
                end
            end
        end
    end
end
function fns.fn376(cz)
    local sx
    if not cz then
        return nil
    end
    local sr = cz:GetAttribute("FruitName") or cz.Name
    local ss = tostring(sr)
    local sw = 8
    local sv = -1
    while true do
        if not (false and sw <= 1 or true and sw >= 1) then
            return nil
        end
        sx = sw
        if string.find(ss, "Stage" .. sx, 1, true) then
            break
        end
        sw += sv
    end
    return sx
end
function fns.fn382()
    local rm = pc()
    local rn = rm and rm:FindFirstChildOfClass("Humanoid")
    return rn
end
function fns.fn400()
    if not pk:GetAttribute("IsDash") then
        oy = os.clock()
    end
end
function fns.worker4()
    while not pt.Unloaded do
        if pV("AutoOpenChest") then
            pcall(o7)
            task.wait(1.25)
        else
            task.wait(0.35)
        end
    end
end
function fns.fn423()
    pC("Trail", "TrailBuy")
end
function fns.antiGameplayPauseLoop()
    while not pt.Unloaded do
        task.wait(1)
        if o_.AntiGameplayPause.Value then
            pH(true)
        end
    end
end
function fns.fn433()
    local r3 = oQ()
    local r4 = oK()
    local r5 = not r4
    local r6 = not r3
    local sa = if r6 then 1 else 0
    local r8 = 3605 * sa + 927 * (1 - sa)
    local r9 = 3348 * sa + 1803 * (1 - sa)
    if not ((r8 * 1143 + r9 * 2454 + r8 * r9) % 16777213 == 7628834) then
        r6 = r5
    end
    if r6 then
        return false
    end
    r4.AssemblyLinearVelocity = Vector3.zero
    r4.AssemblyAngularVelocity = Vector3.zero
    r4.CFrame = CFrame.new(r3.Position + Vector3.new(0, 3, 0), r3.Position + Vector3.new(0, 3, -10))
    return true
end
function fns.fn434()
    local vA_1
    local vB_1
    vA_1, vB_1 = pcall(function()
        return GetDataFunc:InvokeServer("Weapon")
    end)
    local vC = not vA_1 or type(vB_1) ~= "table" or type(vB_1.Catalog) ~= "table"
    if vC then
        return
    end
    local vD = vB_1.DataInv and vB_1.DataInv.Inventory or {}
    local vC_2 = vB_1.DataInv and vB_1.DataInv.Equipped
    local vD_1 = nil
    for k, v in pairs(vB_1.Catalog) do
        local vB_2 = type(v) == "table" and type(v.ItemName) == "string" and vD[v.ItemName]
        if vB_2 then
            local vB_3 = tonumber(v.DamagePer) or 0
            local vB_4 = tonumber(v.Order) or 0
            local vF = not vD_1
            if not vF then
                local vB_5 = tonumber(vD_1.DamagePer) or 0
                vF = vB_3 > vB_5
            end
            if not vF then
                local vB_6 = (tonumber(vD_1.DamagePer))
                local vR = if vB_6 then 1 else 0
                local vP = 3966 * vR + 211 * (1 - vR)
                local vQ = 1601 * vR + 2888 * (1 - vR)
                if not ((vP * 2501 + vQ * 3290 + vP * vQ) % 16777213 == 4758609) then
                    vB_6 = 0
                end
                local vH = vB_3 == vB_6
                if vH then
                    local vB_7 = tonumber(vD_1.Order) or 0
                    vH = vB_4 > vB_7
                end
                vF = vH
            end
            if vF then
                vD_1 = v
            end
        end
    end
    if not vD_1 or vD_1.ItemName == vC_2 then
        return
    end
    UEquipEvent:FireServer("Weapon", vD_1, "Normal")
end
function fns.fn435(j1, j2)
    local Type = j2.Type
    if Type == "Toggle" then
        return { idx = j1, type = "Toggle", value = j2.Value == true }
    elseif Type == "Slider" then
        return { idx = j1, type = "Slider", value = tostring(j2.Value) }
    elseif Type == "Dropdown" then
        return { idx = j1, type = "Dropdown", multi = j2.Multi == true, value = j2.Value }
    elseif Type == "Input" then
        local xg = j2.Value or ""
        return { idx = j1, type = "Input", text = tostring(xg) }
    elseif Type == "ColorPicker" then
        return { idx = j1, type = "ColorPicker", value = j2.Value:ToHex(), transparency = j2.Transparency }
    elseif Type == "KeyPicker" then
        return {
            idx = j1,
            type = "KeyPicker",
            mode = j2.Mode,
            key = j2.Value,
            modifiers = j2.Modifiers,
            toggled = j2.Toggled
        }
    else
        return nil
    end
end
function fns.fn440()
    local Maps = Workspace:FindFirstChild("Maps")
    local rF = Maps and Maps:FindFirstChild("Stairs")
    local rE_1 = rF
    if rF then
        rF = rE_1:FindFirstChild("ChargeZoneTrigger")
    end
    return rF
end
function fns.fn464()
    local CurrentCamera = Workspace.CurrentCamera
    if not CurrentCamera then
        return
    end
    VirtualUser:Button2Down(Vector2.new(0, 0), CurrentCamera.CFrame)
    task.wait(0.1)
    VirtualUser:Button2Up(Vector2.new(0, 0), CurrentCamera.CFrame)
    pi = tick()
end
function fns.fn480()
    local uR = pR()
    if not uR then
        return false
    end
    local uR_1 = pz()
    if uR_1 == 0 then
        ol()
        return true
    elseif os.clock() - oe < 0.12 then
        return true
    else
        oe = os.clock()
        local CurrentCamera = Workspace.CurrentCamera
        local uS = CurrentCamera and Vector2.new(CurrentCamera.ViewportSize.X * 0.5, CurrentCamera.ViewportSize.Y * 0.5)
        local uR_3 = uS or Vector2.new(400, 300)
        local uR_4 = o9()
        if typeof(uR_4) == "function" then
            pcall(uR_4, oE(), uR_3)
        else
            om()
        end
        if pz() == 0 then
            ol()
        end
        return true
    end
end
function fns.onCopyJoinScript_JobID()
    local hf = string.format('game:GetService("TeleportService"):TeleportToPlaceInstance(%d, "%s", game:GetService("Players").LocalPlayer)', game.PlaceId, oh)
    oI(hf, "Copied join script to clipboard")
end
function fns.fn488()
    if os.clock() - pU < 0.35 then
        return false
    end
    pU = os.clock()
    local us = ot()
    if typeof(us) == "function" then
        return pcall(us)
    end
    return pcall(function()
        BossQTEEvent:FireServer("ClaimWin")
    end)
end
function fns.fn508()
    if pR() then
        return
    end
    local CurrentCamera = Workspace.CurrentCamera
    if CurrentCamera and CurrentCamera.CameraType ~= Enum.CameraType.Custom then
        CurrentCamera.CameraType = Enum.CameraType.Custom
        CurrentCamera.FieldOfView = 70
    end
    local uu_1 = oK()
    local uv_1 = uu_1 and uu_1.Anchored and not pk:GetAttribute("IsDash")
    if uv_1 then
        uu_1.Anchored = false
    end
    py = false
end
function fns.fn511()
    local r__1
    local rZ_1
    rZ_1, r__1 = pcall(function()
        return game:GetService("VirtualInputManager")
    end)
    if rZ_1 then
        return r__1
    end
    return nil
end
function fns.onInputBegan()
    pl = tick()
end
function fns.onInputChanged(jx)
    local UserInputType = jx.UserInputType
    local wU = UserInputType == Enum.UserInputType.MouseMovement
    local wY = if wU then 1 else 0
    local wW = 3603 * wY + 1920 * (1 - wY)
    local wX = 593 * wY + 2972 * (1 - wY)
    if not ((wW * 2353 + wX * 2548 + wW * wX) % 16777213 == 12125402) then
        wU = UserInputType == Enum.UserInputType.Gamepad1
    end
    if wU then
        pl = tick()
    end
end
function fns.onImportConfigFromClipboardTex()
    local xS_1
    local xQ = oV.SaveManager_ImportSource.Value or ""
    local xQ_1
    local xR = tostring(xQ):match("^%s*(.-)%s*$")
    if xR == "" then
        pt:Notify("请先将导出的配置粘贴到框中")
        return
    end
    xQ_1, xS_1 = pcall(HttpService.JSONDecode, HttpService, xR)
    local xR_1 = not xQ_1 or type(xS_1) ~= "table" or type(xS_1.objects) ~= "table"
    if xR_1 then
        pt:Notify("这不是有效的导出配置")
        return
    end
    local xQ_2 = 0
    for i, v in ipairs(xS_1.objects) do
        if oC(v) then
            xQ_2 += 1
        end
    end
    if xQ_2 == 0 then
        pt:Notify("该配置中没有与本脚本匹配的设置")
        return
    end
    oV.SaveManager_ImportSource:SetValue("")
    local xS_2 = xQ_2 == 1 and "" or "s"
    pt:Notify(("已导入 %d 项设置%s"):format(xQ_2, xS_2), 6)
end
function fns.worker6()
    while not pt.Unloaded do
        if pV("AutoBuyAura") then
            pcall(pM)
        end
        if pV("AutoBuyTrail") then
            pcall(pF)
        end
        if pV("AutoEquipBestWeapon") then
            pcall(o3)
        end
        task.wait(1)
    end
end
function fns.fn580()
    pC("Aura", "AuraBuy")
end
function fns.fn584(jU, jV)
    local w9_1 = (jU == "Toggle" and o_ or oV)[jV]
    local w8_2 = type(w9_1) == "table" and w9_1.Type == jU
    local w8_3 = w8_2 and w9_1
    local xe = if w8_3 then 1 else 0
    local xc = 3827 * xe + 1807 * (1 - xe)
    local xd = 3376 * xe + 3367 * (1 - xe)
    if not ((xc * 3518 + xd * 1055 + xc * xd) % 16777213 == 13167805) then
        w8_3 = nil
    end
    return w8_3
end
function fns.onRenderStepped(h6)
    if pt.Unloaded then
        return
    end
    if o_.WalkSpeedEnabled and o_.WalkSpeedEnabled.Value then
        local wf_1 = o1()
        if wf_1 then
            wf_1.WalkSpeed = oV.WalkSpeed.Value
        end
    end
    if o_.Fly and o_.Fly.Value then
        local wf_3 = oK()
        local wg = o1()
        if wf_3 and wg then
            wg.PlatformStand = true
            local wg_1 = Vector3.zero
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then
                wg_1 = wg_1 + CurrentCamera2.CFrame.LookVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then
                wg_1 = wg_1 - CurrentCamera2.CFrame.LookVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then
                wg_1 = wg_1 - CurrentCamera2.CFrame.RightVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then
                wg_1 = wg_1 + CurrentCamera2.CFrame.RightVector
            end
            if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
                wg_1 = wg_1 + Vector3.new(0, 1, 0)
            end
            local wl = if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then 1 else 0
            if wl == 1 then
                wg_1 = wg_1 - Vector3.new(0, 1, 0)
            end
            wf_3.Velocity = Vector3.zero
            if wg_1.Magnitude > 0 then
                wf_3.CFrame = wf_3.CFrame + wg_1.Unit * oV.FlySpeed.Value * h6
            end
        end
    end
end
function fns.fn687()
    local uN = oX()
    local CurrentCamera = Workspace.CurrentCamera
    if not CurrentCamera then
        return false
    end
    local uP
    if uN then
        uP = oj(uN:GetPivot().Position)
    end
    if not uP then
        local ViewportSize = CurrentCamera.ViewportSize
        uP = Vector2.new(ViewportSize.X * 0.5, ViewportSize.Y * 0.45)
    end
    px(uP - Vector2.new(80, 20), uP + Vector2.new(80, 20))
    return true
end
function fns.fn718()
    local leaderstats = pk:FindFirstChild("leaderstats")
    local rz = leaderstats and leaderstats:FindFirstChild("Level")
    if rz then
        local rz_1 = tonumber(rz.Value) or 1
        return rz_1
    end
    return 1
end
function fns.fn775()
    if not filtergc or not getupvalues then
        return false
    end
    if not pj then
        pj = filtergc("function", { Constants = { "Air_Charge" }, IgnoreExecutor = true }, true)
    end
    if not pf then
        pf = filtergc("function", { Constants = { "Dash_Start" }, IgnoreExecutor = true }, true)
    end
    local rW_1 = filtergc("function", { Constants = { "GamepadPromptGui" }, IgnoreExecutor = true }, true)
    if rW_1 then
        local rX = getupvalues(rW_1)
        pd = rX[10]
        o6 = rX[9]
    end
    return pd ~= nil
end
function fns.onCopyEthereumAddress()
    oI(o0, "Copied Ethereum address")
end
function fns.fn799()
    local QTE_Icon = PlayerGui:FindFirstChild("QTE_Icon")
    if not QTE_Icon then
        return false
    end
    local tx = false
    for i, descendant in ipairs(QTE_Icon:GetDescendants()) do
        local tw_1 = descendant:IsA("ImageButton") or descendant:IsA("TextButton")
        if tw_1 then
            if descendant.Visible and descendant.AbsoluteSize.X > 0 then
                ou(descendant.MouseButton1Down)
                ou(descendant.Activated)
                local AbsolutePosition = descendant.AbsolutePosition
                local AbsoluteSize = descendant.AbsoluteSize
                local tz = GuiService:GetGuiInset()
                screenClick(Vector2.new(AbsolutePosition.X + AbsoluteSize.X * 0.5, AbsolutePosition.Y + AbsoluteSize.Y * 0.5 + tz.Y))
                tx = true
            end
        end
    end
    return tx
end
function fns.fn823()
    local t2 = not filtergc or not getupvalues or not getconstants
    local t2_2
    if t2 then
        return nil
    end
    local t2_1 = filtergc("function", { Constants = { "MISS!" }, IgnoreExecutor = true }, true)
    if not t2_1 then
        return nil
    end
    local t3 = getupvalues(t2_1)
    local t3_1
    for k, v in pairs(t3) do
        if typeof(v) == "function" then
            t2_2, t3_1 = pcall(getconstants, v)
            local t4 = t2_2 and type(t3_1) == "table"
            if t4 then
                for k, v2 in pairs(t3_1) do
                    if v2 == "Damage" then
                        return v
                    end
                end
            end
        end
    end
    return nil
end
function fns.worker()
    local v0_1
    while true do
        task.wait(1)
        if pt.Unloaded then
            break
        end
        local v_ = math.floor(os.clock() - pA)
        if v_ < 60 then
            v0_1 = v_ .. "s"
        elseif v_ < 3600 then
            v0_1 = string.format("%dm %ds", v_ // 60, v_ % 60)
        else
            v0_1 = string.format("%dh %dm", v_ // 3600, v_ % 3600 // 60)
        end
        Label:SetText(pO("会话时长", v0_1, ph))
    end
end
function fns.fn918()
    local leaderstats = pk:FindFirstChild("leaderstats")
    local tU = leaderstats and leaderstats:FindFirstChild("Damage")
    local tT_1 = tU
    if tU then
        tU = tonumber(tT_1.Value)
    end
    return tU or 1
end
local function fn952()
    local sj = py or pk:GetAttribute("IsDash")
    if sj then
        return false
    end
    local sj_1 = o1()
    if not sj_1 or sj_1.Health <= 0 then
        return false
    end
    py = true
    ps()
    task.wait(0.15)
    if not o8(1.25) then
        py = false
        return false
    end
    o2()
    local sj_2 = false
    local sk_1 = typeof(pj) == "function" and typeof(pf) == "function"
    if sk_1 then
        local sk_2 = pcall(pj)
        if sk_2 then
            sj_2 = true
            local ChargeUI = PlayerGui:FindFirstChild("ChargeUI")
            local sl_1 = ChargeUI and ChargeUI:FindFirstChild("ChargeBarBack") and ChargeUI.ChargeBarBack:FindFirstChild("Txt_Percent")
            local sl_2 = os.clock()
            while true do
                local sm = os.clock() - sl_2 < 1.55 and not pt.Unloaded
                if sm then
                    if not _G.IsInZone then
                        ps()
                    end
                    local sm_1 = sl_1 and sl_1.Text == "100%" and os.clock() - sl_2 >= 1.45
                    if sm_1 then
                        break
                    end
                    task.wait(0.03)
                    continue
                end
                break
            end
            pcall(pf)
        end
    end
    if not sj_2 then
        local ChargeUI = PlayerGui:FindFirstChild("ChargeUI")
        local sk_5 = ChargeUI and ChargeUI:FindFirstChild("ChargeButton")
        oi(Enum.KeyCode.LeftShift, true)
        if sk_5 then
            ou(sk_5.MouseButton1Down)
        end
        local sk_6 = os.clock()
        while true do
            local sl_3 = os.clock() - sk_6 < 1.55 and not pt.Unloaded
            if sl_3 then
                if not _G.IsInZone then
                    ps()
                end
                task.wait(0.03)
                continue
            end
            break
        end
        oi(Enum.KeyCode.LeftShift, false)
        if sk_5 then
            ou(sk_5.MouseButton1Up)
        end
    end
    py = false
    return true
end
local function onCopyLitecoinAddress()
    oI(pa, "Copied Litecoin address")
end
local function fn963(d_)
    local tK_1
    local tJ_1
    local CurrentCamera = Workspace.CurrentCamera
    if not CurrentCamera then
        return nil
    end
    tK_1, tJ_1 = CurrentCamera:WorldToViewportPoint(d_)
    if not tJ_1 or tK_1.Z <= 0 then
        return nil
    end
    return Vector2.new(tK_1.X, tK_1.Y)
end
local function fn967()
    local rp = pc()
    local rq = rp and rp:FindFirstChild("HumanoidRootPart")
    return rq
end
local function fn982(ad, ae, af)
    return string.format("<b>%s</b> %s %s", ad, og("-", "#5a6070"), og(ae, af))
end
local function fn989(bY)
    local sb = os.clock()
    local sc = bY
    local si = if sc then 1 else 0
    local sg = 4024 * si + 952 * (1 - si)
    local sh = 1663 * si + 3088 * (1 - si)
    if not ((sg * 1648 + sh * 3631 + sg * sh) % 16777213 == 2584604) then
        sc = 1.25
    end
    local sd = sb + sc
    while true do
        local sb_1 = os.clock() < sd and not pt.Unloaded
        if sb_1 then
            local ChargeUI = PlayerGui:FindFirstChild("ChargeUI")
            local sc_1 = ChargeUI and ChargeUI:FindFirstChild("ChargeButton")
            if _G.IsInZone or sc_1 and sc_1.Visible then
                return true
            end
            ps()
            task.wait(0.05)
            continue
        end
        break
    end
    local ChargeUI = PlayerGui:FindFirstChild("ChargeUI")
    local sc_3 = ChargeUI and ChargeUI:FindFirstChild("ChargeButton")
    local sc_4 = _G.IsInZone == true
    if not sc_4 then
        sc_4 = (sc_3 and sc_3.Visible) == true
    end
    return sc_4
end
local function onExportConfigToClipboard()
    local xK_1
    local xJ_1
    xJ_1, xK_1 = pcall(HttpService.JSONEncode, HttpService, pD())
    if not xJ_1 then
        pt:Notify("配置编码失败")
        return
    end
    local xJ_2 = setclipboard
    local xP = if xJ_2 then 1 else 0
    local xN = 1478 * xP + 801 * (1 - xP)
    local xO = 2351 * xP + 3082 * (1 - xP)
    if not ((xN * 2893 + xO * 1607 + xN * xO) % 16777213 == 11528689) then
        xJ_2 = toclipboard
    end
    local xL = xJ_2
    local xJ_3 = type(xL) ~= "function" or not pcall(xL, xK_1)
    if xJ_3 then
        pt:Notify("你的执行器不支持复制到剪贴板")
        return
    end
    pt:Notify("配置已复制到剪贴板", 6)
end
local function fn1023()
    local uU = pk:GetAttribute("Rebirth") or 0
    local uU_1 = RebirthModule.GetRequiredLevel(uU)
    if type(uU_1) ~= "number" then
        return
    end
    local uZ = if pB() >= uU_1 then 1 else 0
    if uZ == 1 then
        URebirthEvent:FireServer("Level")
    end
end
local function worker5()
    while not pt.Unloaded do
        if pV("AutoRebirth") then
            pcall(oo)
        end
        task.wait(0.35)
    end
end
local function fn1054()
    pH(o_.AntiGameplayPause.Value)
end
local function fn1063(cE)
    o2()
    local sz = filtergc and filtergc("function", { Constants = { "GamepadPromptGui" }, IgnoreExecutor = true }, true)
    if not sz or not getupvalues then
        return nil, nil, nil, nil, nil
    end
    local sz_2 = getupvalues(sz)
    local sA_1 = sz_2[1]
    local sB = sz_2[2]
    local sC = sz_2[9]
    local sD = sz_2[10]
    local sE = sz_2[7]
    local sz_3 = type(sA_1) == "table" and sA_1.model == cE
    if sz_3 then
        return sA_1, sB, sC, sD, sE
    end
    return { model = cE, fruitName = cE.Name }, sB, sC, sD, sE
end
local function fn1072()
    local Win = pk:FindFirstChild("Win")
    local rt = Win and tonumber(Win.Value)
    return rt or 0
end
local function fn1122()
    local xm = {}
    for i, v in ipairs({ o_, oV }) do
        for k, v in pairs(v) do
            local xn = type(v) == "table" and type(v.Type) == "string" and not o4.Ignore[k]
            if xn then
                local xn_1 = pS(k, v)
                if xn_1 then
                    xm[#xm + 1] = xn_1
                end
            end
        end
    end
    table.sort(xm, function(ke, kf)
        if ke.type ~= kf.type then
            return ke.type < kf.type
        end
        return ke.idx < kf.idx
    end)
    return { objects = xm }
end
local function fn1151(aA)
    if pt.Unloaded then
        return false
    end
    local rd = o_[aA]
    return rd ~= nil and rd.Value == true
end
local function fn1177()
    if not filtergc then
        return nil
    end
    return filtergc("function", { Constants = { "ClaimWin" }, IgnoreExecutor = true }, true)
end
local function fn1179()
    local t0_1
    local tZ = pR()
    local tZ_1
    if not tZ then
        return nil, nil
    end
    local Txt_Health = tZ:FindFirstChild("Txt_Health", true)
    if not Txt_Health then
        return nil, nil
    end
    tZ_1, t0_1 = tostring(Txt_Health.Text):match("(%d+)%s*/%s*(%d+)")
    return tonumber(tZ_1), tonumber(t0_1)
end
local function fn1184(aG)
    local rg = oV[aG]
    local rg_1 = rg and rg.Value
    local rl = if rg_1 then 1 else 0
    local rj = 845 * rl + 3031 * (1 - rl)
    local rk = 291 * rl + 1297 * (1 - rl)
    if not ((rj * 3371 + rk * 1826 + rj * rk) % 16777213 == 3625756) then
        rg_1 = nil
    end
    return rg_1
end
local function fn1188()
    if not o_.Fly.Value then
        local wm = o1()
        if wm then
            wm.PlatformStand = false
        end
    end
end
local function onUnload()
    pt:Unload()
end
local function onCopyUSDTAddress()
    oI(oW, "Copied USDT address")
end
local function fn1205()
    local vm = (pv("ChestRarity"))
    local vr = if vm then 1 else 0
    local vp = 2803 * vr + 3707 * (1 - vr)
    local vq = 3880 * vr + 2521 * (1 - vr)
    if not ((vp * 2340 + vq * 1949 + vp * vq) % 16777213 == 8219567) then
        vm = of[1]
    end
    local vn = tostring(vm)
    return vn
end
local function onCopyBitcoinAddress()
    oI(o5, "Copied Bitcoin address")
end
local function fn1243()
    pcall(pL)
end
oe = nil
of = nil
og = nil
oh = nil
oi = nil
oj = nil
ol = nil
om = nil
Label = nil
oo = nil
connection3 = nil
oq = nil
ot = nil
ou = nil
ov = nil
oy = nil
RebirthModule = nil
connection4 = nil
GetDataFunc = nil
oC = nil
BossQTEEvent = nil
oE = nil
CurrentCamera2 = nil
UEquipEvent = nil
oI = nil
oJ = nil
oK = nil
oM = nil
oN = nil
oP = nil
oQ = nil
URebirthEvent = nil
oS = nil
oT = nil
oV = nil
oW = nil
oX = nil
oZ = nil
o_ = nil
o0 = nil
o1 = nil
o2 = nil
o3 = nil
local ow, ox, oF, UBuyChestEvent, oO, BuyItemEvent, oY
o4 = nil
o5 = nil
o6 = nil
o7 = nil
o8 = nil
o9 = nil
pa = nil
pb = nil
pc = nil
pd = nil
pf = nil
PlayerGui = nil
ph = nil
pi = nil
pj = nil
pk = nil
pl = nil
connection2 = nil
pn = nil
Workspace = nil
CoreGui = nil
ps = nil
pt = nil
pu = nil
pv = nil
GuiService = nil
px = nil
py = nil
pz = nil
pA = nil
pB = nil
pC = nil
pD = nil
pF = nil
HttpService = nil
pH = nil
pI = nil
pJ = nil
VirtualUser = nil
pL = nil
pM = nil
UserInputService = nil
pO = nil
connection = nil
pQ = nil
pR = nil
local pe, pp, pq, pE
pS = nil
pU = nil
pV = nil
connection5 = nil
local pT
UserInputService, VirtualUser, HttpService, GuiService, CoreGui, Workspace, pk, PlayerGui = nil, nil, nil, nil, nil, nil, nil, nil
local x4_3 = game:GetService("Players")
local x4_23 = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
UserInputService = game:GetService("UserInputService")
VirtualUser = game:GetService("VirtualUser")
HttpService = game:GetService("HttpService")
GuiService = game:GetService("GuiService")
CoreGui = game:GetService("CoreGui")
Workspace = game:GetService("Workspace")
pk = x4_3.LocalPlayer
PlayerGui = pk:WaitForChild("PlayerGui")
if setthreadidentity then
    setthreadidentity(8)
end
x4_38, BuyItemEvent, URebirthEvent, UBuyChestEvent, UEquipEvent, BossQTEEvent, GetDataFunc, RebirthModule, oq = nil, nil, nil, nil, nil, nil, nil, nil, nil
local x4_44 = "+1 Fruit Samurai"
local x4_26 = x4_23:WaitForChild("RemoteGUI")
local x4_41 = x4_23:WaitForChild("Functions")
if ((not UBuyChestEvent or not x4_38) and (x4_38 and x4_38) and ((not BossQTEEvent or not BossQTEEvent) and (BossQTEEvent or not BossQTEEvent)) and ((x4_38 or not UBuyChestEvent) and (BossQTEEvent and x4_38) and (x4_38 and x4_38 or x4_38 and not UBuyChestEvent)) or (not x4_38 or UBuyChestEvent or (not BossQTEEvent or not UBuyChestEvent) or (UBuyChestEvent or not UBuyChestEvent or UBuyChestEvent and not UBuyChestEvent)) and ((BossQTEEvent or not BossQTEEvent or not UBuyChestEvent and UBuyChestEvent) and (not BossQTEEvent and UBuyChestEvent or (not BossQTEEvent or not UBuyChestEvent)))) and not ((not UBuyChestEvent or not x4_38) and (x4_38 and x4_38) and ((not BossQTEEvent or not BossQTEEvent) and (BossQTEEvent or not BossQTEEvent)) and ((x4_38 or not UBuyChestEvent) and (BossQTEEvent and x4_38) and (x4_38 and x4_38 or x4_38 and not UBuyChestEvent)) or (not x4_38 or UBuyChestEvent or (not BossQTEEvent or not UBuyChestEvent) or (UBuyChestEvent or not UBuyChestEvent or UBuyChestEvent and not UBuyChestEvent)) and ((BossQTEEvent or not BossQTEEvent or not UBuyChestEvent and UBuyChestEvent) and (not BossQTEEvent and UBuyChestEvent or (not BossQTEEvent or not UBuyChestEvent)))) then
    x4_23 = x4_38:WaitForChild("Modules")
else
    x4_38 = x4_23:WaitForChild("Modules")
end
BuyItemEvent = x4_26:WaitForChild("BuyItemEvent")
URebirthEvent = x4_26:WaitForChild("URebirthEvent")
UBuyChestEvent = x4_26:WaitForChild("UBuyChestEvent")
UEquipEvent = x4_26:WaitForChild("UEquipEvent")
BossQTEEvent = x4_23:WaitForChild("BossQTEEvent")
GetDataFunc = x4_41:WaitForChild("GetDataFunc")
RebirthModule = require(x4_38:WaitForChild("RebirthModule"))
local x4_9 = { 0, 100, 200, 300, 400, 500, 600, 700 }
oq = {}
x4_3 = 8
local x4_40 = 1
local x4_22 = x4_3
while x4_40 <= x4_22 do
    local x4_25 = x4_40
    oq[x4_25] = string.format("Stage %d (%d Wins)", x4_25, x4_9[x4_25])
    x4_40 += 1
end
of, pT, x4_41, pt, x4_35, o4, o_, oV, oS, oM, x4_21, x4_36, ph, x4_18, pa, o5, o0, oW, oT, oP, oJ, x4_51, x4_16, x4_33, x4_49, x4_14, x4_31, x4_47, pj, pf, pd, o6, py, oy, oe, pU, x4_38, x4_1, pQ, oI, ov, og, pO, pV, pv, pc, o1, oK, ow, pB, pe, oQ, ou, pE, o2, ox, oi, ps, o8, pu, pb, oO, pJ, oY, pL, pn, oj, px, oE, pR, pz, o9, ot, ol, pI, oX, om, pp, oo, pC, pM, pF, pq, o7, o3, x4_12 = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
x4_26 = 178
repeat
    x4_9 = (x4_26 * 11 + 19) % 35 + 1
    if x4_9 <= 18 then
        if x4_9 <= 9 then
            if x4_9 <= 5 then
                if x4_9 <= 3 then
                    if x4_9 <= 2 then
                        if x4_9 <= 1 then
                            local y6 = bit32.rrotate(bit32.bxor(bit32.lrotate(x4_26, 27), string.byte(tostring(pJ))), 22)
                            if bit32.bxor(bit32.bxor(bit32.bxor(bit32.bxor(bit32.band(y6, 1477197349), 3333280070), (bit32.bxor(bit32.band(y6, 2817769946), 846142070))), 3333280070), 846142070) == y6 then
                                pj = nil
                                pf = nil
                            else
                                pf = nil
                                pj = nil
                            end
                            x4_26 = (x4_26 + 51) % 280
                        else
                            local zF = bit32.rrotate(bit32.bxor(bit32.lrotate(x4_26, 13), string.byte(tostring(o7))), 31)
                            if bit32.bxor(bit32.bxor(bit32.bxor(bit32.bxor(bit32.band(zF, 106642257), 29381044), (bit32.bxor(bit32.band(zF, 4188325038), 1326391342))), 29381044), 1326391342) == zF then
                                pd = nil
                                o6 = nil
                                o2 = fns.fn775
                                pcall(o2)
                                ox = fns.fn511
                            else
                                ox = nil
                                pd = nil
                                o6 = fns.fn775
                                pcall(o6)
                                o2 = fns.fn511
                            end
                            x4_26 = (x4_26 + 191) % 280
                        end
                    else
                        local yO = bit32.rrotate(bit32.bxor(bit32.lrotate(x4_26, 30), string.byte(tostring(om))), 11)
                        if bit32.bxor(bit32.lrotate(bit32.bxor(yO, 1806398285), 18), 3442847405) ~= bit32.lrotate(yO, 18) then
                            oK = function(bL, bM)
                                local r1
                                r1 = nil
                                r1 = ox()
                                if not r1 then
                                    return false
                                end
                                return pcall(function()
                                    r1:SendKeyEvent(bM, bL, false, game)
                                end)
                            end
                        else
                            oi = function(bL, bM)
                                local r1
                                r1 = nil
                                r1 = ox()
                                if not r1 then
                                    return false
                                end
                                return pcall(function()
                                    r1:SendKeyEvent(bM, bL, false, game)
                                end)
                            end
                        end
                        x4_26 = (x4_26 + 191) % 280
                    end
                elseif x4_9 <= 4 then
                    if (x4_26 * 2 + 9) * 16 % 3 == ((x4_26 * 2 + 9) * 16 + 6) % 3 then
                        ps = fns.fn433
                        o8 = fn989
                    else
                        o8 = fns.fn433
                        ps = fn989
                    end
                    x4_26 = (x4_26 + 226) % 280
                else
                    x4_5 = (vector.create((x4_26 * 2 + 4) % 11 + 1, (x4_26 * 11 + 9) % 13 + 1, (x4_26 * 12 + 1) % 17 + 1))
                    local zc = vector.floor(x4_5) + vector.ceil(x4_5 * -1)
                    if vector.dot(zc, zc) == 3 then
                        oO = false
                        pb = fn952
                        pu = fns.fn376
                        py = fn1063
                    else
                        py = false
                        pu = fn952
                        pb = fns.fn376
                        oO = fn1063
                    end
                    x4_26 = (x4_26 + 86) % 280
                end
            elseif x4_9 <= 7 then
                if x4_9 <= 6 then
                    x4_5 = (vector.create((x4_26 * 2 + 8) % 11 + 1, (x4_26 * 9 + 7) % 13 + 1, (x4_26 * 6 + 12) % 17 + 1))
                    x4_39 = (vector.create((x4_26 * 5 + 7) % 11 + 1, (x4_26 * 10 + 2) % 13 + 1, (x4_26 * 14 + 13) % 17 + 1))
                    local zu = vector.dot(x4_5, x4_39)
                    if zu * zu <= vector.dot(x4_5, x4_5) * vector.dot(x4_39, x4_39) then
                        pJ = fns.fn270
                        oY = fns.fn209
                        pL = function()
                            local td
                            local tj_2
                            local ti_2
                            local th_3
                            local tg_4
                            if not pk:GetAttribute("IsDash") then
                                return false
                            elseif not pV("AutoGetWin") then
                                return false
                            else
                                local te = pe()
                                local tf = oY(te)
                                if not tf then
                                    return false
                                end
                                local te_2 = oK()
                                if not te_2 then
                                    return false
                                end
                                th_3, ti_2, tg_4, tj_2, td = oO(tf)
                                if typeof(td) == "RBXScriptConnection" then
                                    pcall(function()
                                        td:Disconnect()
                                    end)
                                end
                                if typeof(tg_4) == "function" then
                                    pcall(tg_4)
                                end
                                for i, v in ipairs(pJ()) do
                                    if v ~= tf then
                                        v:SetAttribute("IsChoiceTarget", nil)
                                        v:SetAttribute("IsStruggling", nil)
                                        v:SetAttribute("Sliced", true)
                                        local TargetHighlight = v:FindFirstChild("TargetHighlight")
                                        if TargetHighlight then
                                            TargetHighlight:Destroy()
                                        end
                                    end
                                end
                                local TargetHighlight = tf:FindFirstChild("TargetHighlight")
                                if TargetHighlight then
                                    TargetHighlight:Destroy()
                                end
                                tf:SetAttribute("IsChoiceTarget", nil)
                                tf:SetAttribute("IsStruggling", nil)
                                if typeof(tj_2) ~= "function" then
                                    o2()
                                    tj_2 = pd
                                end
                                if typeof(tj_2) ~= "function" then
                                    local tg_5 = worldToScreen(tf:GetPivot().Position)
                                    if tg_5 then
                                        screenClick(tg_5)
                                        return true
                                    end
                                    return false
                                end
                                local tg_6 = tf:GetPivot().Position.Y
                                if tf:GetAttribute("IsBoss") then
                                    tg_6 = te_2.Position.Y
                                end
                                local tk_6 = th_3
                                local th_4 = type(tk_6) ~= "table" or tk_6.model ~= tf
                                if th_4 then
                                    tk_6 = { model = tf, fruitName = tf.Name }
                                end
                                local tf_2 = tonumber(ti_2) or 0
                                return pcall(tj_2, te_2, tk_6, tf_2 + 1, tg_6)
                            end
                        end
                    else
                        pL = fns.fn270
                        pJ = fns.fn209
                        oY = function()
                            local td
                            local tj_1
                            local ti_1
                            local th_1
                            local tg_1
                            if not pk:GetAttribute("IsDash") then
                                return false
                            elseif not pV("AutoGetWin") then
                                return false
                            else
                                local te = pe()
                                local tf = oY(te)
                                if not tf then
                                    return false
                                end
                                local te_1 = oK()
                                if not te_1 then
                                    return false
                                end
                                th_1, ti_1, tg_1, tj_1, td = oO(tf)
                                if typeof(td) == "RBXScriptConnection" then
                                    pcall(function()
                                        td:Disconnect()
                                    end)
                                end
                                if typeof(tg_1) == "function" then
                                    pcall(tg_1)
                                end
                                for i, v in ipairs(pJ()) do
                                    if v ~= tf then
                                        v:SetAttribute("IsChoiceTarget", nil)
                                        v:SetAttribute("IsStruggling", nil)
                                        v:SetAttribute("Sliced", true)
                                        local TargetHighlight = v:FindFirstChild("TargetHighlight")
                                        if TargetHighlight then
                                            TargetHighlight:Destroy()
                                        end
                                    end
                                end
                                local TargetHighlight = tf:FindFirstChild("TargetHighlight")
                                if TargetHighlight then
                                    TargetHighlight:Destroy()
                                end
                                tf:SetAttribute("IsChoiceTarget", nil)
                                tf:SetAttribute("IsStruggling", nil)
                                if typeof(tj_1) ~= "function" then
                                    o2()
                                    tj_1 = pd
                                end
                                if typeof(tj_1) ~= "function" then
                                    local tg_2 = worldToScreen(tf:GetPivot().Position)
                                    if tg_2 then
                                        screenClick(tg_2)
                                        return true
                                    end
                                    return false
                                end
                                local tg_3 = tf:GetPivot().Position.Y
                                if tf:GetAttribute("IsBoss") then
                                    tg_3 = te_1.Position.Y
                                end
                                local tk_3 = th_1
                                local th_2 = type(tk_3) ~= "table" or tk_3.model ~= tf
                                if th_2 then
                                    tk_3 = { model = tf, fruitName = tf.Name }
                                end
                                local tf_1 = tonumber(ti_1) or 0
                                return pcall(tj_1, te_1, tk_3, tf_1 + 1, tg_3)
                            end
                        end
                    end
                    x4_26 = (x4_26 + 16) % 280
                else
                    local zi = bit32.rrotate(bit32.bxor(bit32.lrotate(x4_26, 19), string.byte(tostring(ph))), 9)
                    if bit32.bxor(bit32.lrotate(bit32.bxor(zi, 3453316017), 10), 1437517623) == bit32.lrotate(zi, 10) then
                    else
                        ot = fn1243
                    end
                    x4_26 = (x4_26 + 191) % 280
                end
            elseif x4_9 <= 8 then
                x4_5 = { "ftdl", "ctbgn", "rhpzygyv", "otmzbd", "zil", "uuoatiptc", "bad", "mqopuef" }
                local zl = x4_26
                x4_39 = x4_5[zl % 8 + 1]
                if x4_39:len() <= x4_39:reverse():rep(zl % 3 + 2):len() then
                    pn = fns.fn799
                    oy = 0
                    pk:GetAttributeChangedSignal("IsDash"):Connect(fns.fn400)
                    oj = fn963
                else
                    pk = fns.fn799
                    oj = 0
                    oy:GetAttributeChangedSignal("IsDash"):Connect(fns.fn400)
                    pn = fn963
                end
                x4_26 = (x4_26 + 51) % 280
            else
                x4_5 = {
                    "oiss",
                    "ooyjjd",
                    "iwekm",
                    "ljz",
                    "rwkivnzj",
                    "demh",
                    "aguvr",
                    "rsemk",
                    "qpadhdhqvfd",
                    "kze",
                    "shrgyqzru",
                    "fowuqggsjf"
                }
                local yK = x4_26
                x4_39 = x4_5[yK % 12 + 1]
                if x4_39:len() >= x4_39:reverse():rep(yK % 3 + 2):len() then
                    oE = function(d6, d7)
                        local tM
                        tM = nil
                        local tN = typeof(mousemoveabs) == "function" and typeof(mouse1press) == "function" and typeof(mouse1release) == "function"
                        local tN_2
                        if tN then
                            pcall(mousemoveabs, d6.X, d6.Y)
                            pcall(mouse1press)
                            task.wait(0.03)
                            pcall(mousemoveabs, d7.X, d7.Y)
                            task.wait(0.03)
                            pcall(mouse1release)
                            return true
                        end
                        tN_2, tM = pcall(function()
                            return game:GetService("VirtualInputManager")
                        end)
                        if not tN_2 or not tM then
                            return false
                        end
                        return pcall(function()
                            tM:SendMouseMoveEvent(d6.X, d6.Y, game)
                            tM:SendMouseButtonEvent(d6.X, d6.Y, 0, true, game, 0)
                            task.wait(0.03)
                            tM:SendMouseMoveEvent(d7.X, d7.Y, game)
                            task.wait(0.03)
                            tM:SendMouseButtonEvent(d7.X, d7.Y, 0, false, game, 0)
                        end)
                    end
                    px = fns.fn19
                else
                    px = function(d6, d7)
                        local tM
                        tM = nil
                        local tN = typeof(mousemoveabs) == "function" and typeof(mouse1press) == "function" and typeof(mouse1release) == "function"
                        local tN_1
                        if tN then
                            pcall(mousemoveabs, d6.X, d6.Y)
                            pcall(mouse1press)
                            task.wait(0.03)
                            pcall(mousemoveabs, d7.X, d7.Y)
                            task.wait(0.03)
                            pcall(mouse1release)
                            return true
                        end
                        tN_1, tM = pcall(function()
                            return game:GetService("VirtualInputManager")
                        end)
                        if not tN_1 or not tM then
                            return false
                        end
                        return pcall(function()
                            tM:SendMouseMoveEvent(d6.X, d6.Y, game)
                            tM:SendMouseButtonEvent(d6.X, d6.Y, 0, true, game, 0)
                            task.wait(0.03)
                            tM:SendMouseMoveEvent(d7.X, d7.Y, game)
                            task.wait(0.03)
                            tM:SendMouseButtonEvent(d7.X, d7.Y, 0, false, game, 0)
                        end)
                    end
                    oE = fns.fn918
                end
                x4_26 = (x4_26 + 121) % 280
            end
        elseif x4_9 <= 14 then
            if x4_9 <= 12 then
                if x4_9 <= 11 then
                    if x4_9 <= 10 then
                        local zk = bit32.rrotate(bit32.bxor(bit32.lrotate(x4_26, 25), string.byte(tostring(pC))), 22)
                        if bit32.bxor(bit32.lrotate(bit32.bxor(zk, 3950587881), 26), 2813191359) == bit32.lrotate(zk, 26) then
                            oe = 0
                            pU = 0
                            pR = fns.fn234
                        else
                            pR = 0
                            oe = 0
                            pU = fns.fn234
                        end
                        x4_26 = (x4_26 + 156) % 280
                    else
                        local zD = bit32.rrotate(bit32.bxor(bit32.lrotate(x4_26, 11), string.byte(tostring(pc))), 4)
                        if bit32.bxor(bit32.bxor(bit32.bxor(bit32.bxor(bit32.band(zD, 2603035885), 4195249969), (bit32.bxor(bit32.band(zD, 1691931410), 1876268971))), 4195249969), 1876268971) == zD then
                            pz = fn1179
                            o9 = fns.fn823
                            ot = fn1177
                            ol = fns.fn488
                            pI = fns.fn508
                        else
                            ot = fn1179
                            ol = fns.fn823
                            pz = fn1177
                            pI = fns.fn488
                            o9 = fns.fn508
                        end
                        x4_26 = (x4_26 + 86) % 280
                    end
                else
                    local zo = bit32.rrotate(bit32.bxor(bit32.lrotate(x4_26, 26), string.byte(tostring(oo))), 8)
                    if bit32.bxor(bit32.bxor(bit32.bxor(bit32.bxor(bit32.band(zo, 2602751691), 383436408), (bit32.bxor(bit32.band(zo, 1692215604), 1645262481))), 383436408), 1645262481) ~= zo then
                        pC = fns.fn62
                        oo = fns.fn687
                        om = fns.fn480
                        oX = fn1023
                        pp = function(fH, fI)
                            local u3_4
                            local u2_4
                            u2_4, u3_4 = pcall(function()
                                return GetDataFunc:InvokeServer(fH)
                            end)
                            local u4 = not u2_4 or type(u3_4) ~= "table"
                            local u9 = if u4 then 1 else 0
                            local u7 = 1282 * u9 + 3888 * (1 - u9)
                            local u8 = 3726 * u9 + 1924 * (1 - u9)
                            if not ((u7 * 3653 + u8 * 3181 + u7 * u8) % 16777213 == 4535071) then
                                u4 = type(u3_4.Catalog) ~= "table"
                            end
                            if u4 then
                                return
                            end
                            local u2_5 = u3_4.DataInv and u3_4.DataInv.Inventory
                            local u4_3 = {}
                            local u5 = u2_5
                            local u9_2 = if u5 then 1 else 0
                            local u7_2 = 3705 * u9_2 + 1616 * (1 - u9_2)
                            local u8_2 = 1922 * u9_2 + 1858 * (1 - u9_2)
                            if not ((u7_2 * 2786 + u8_2 * 831 + u7_2 * u8_2) % 16777213 == 2263109) then
                                u5 = u4_3
                            end
                            local u2_6 = u5
                            local u4_4 = ow()
                            local u5_3 = {}
                            for k, v in pairs(u3_4.Catalog) do
                                local u3_5 = type(v) == "table" and type(v.ItemName) == "string"
                                if u3_5 then
                                    u5_3[#u5_3 + 1] = v
                                end
                            end
                            table.sort(u5_3, function(fX, fY)
                                local u_ = tonumber(fX.Price) or 0
                                local u0 = tonumber(fY.Price) or 0
                                return u_ < u0
                            end)
                            for i, v in ipairs(u5_3) do
                                if not u2_6[v.ItemName] then
                                    local u3_6 = tonumber(v.Price) or 0
                                    if u4_4 >= u3_6 then
                                        BuyItemEvent:FireServer(fI, v)
                                        return
                                    end
                                    return
                                end
                            end
                        end
                    else
                        oX = fns.fn62
                        om = fns.fn687
                        pp = fns.fn480
                        oo = fn1023
                        pC = function(fH, fI)
                            local u3_1
                            local u2_1
                            u2_1, u3_1 = pcall(function()
                                return GetDataFunc:InvokeServer(fH)
                            end)
                            local u4 = not u2_1 or type(u3_1) ~= "table"
                            local u9 = if u4 then 1 else 0
                            local u7 = 1282 * u9 + 3888 * (1 - u9)
                            local u8 = 3726 * u9 + 1924 * (1 - u9)
                            if not ((u7 * 3653 + u8 * 3181 + u7 * u8) % 16777213 == 4535071) then
                                u4 = type(u3_1.Catalog) ~= "table"
                            end
                            if u4 then
                                return
                            end
                            local u2_2 = u3_1.DataInv and u3_1.DataInv.Inventory
                            local u4_1 = {}
                            local u5 = u2_2
                            local u9_1 = if u5 then 1 else 0
                            local u7_1 = 3705 * u9_1 + 1616 * (1 - u9_1)
                            local u8_1 = 1922 * u9_1 + 1858 * (1 - u9_1)
                            if not ((u7_1 * 2786 + u8_1 * 831 + u7_1 * u8_1) % 16777213 == 2263109) then
                                u5 = u4_1
                            end
                            local u2_3 = u5
                            local u4_2 = ow()
                            local u5_1 = {}
                            for k, v in pairs(u3_1.Catalog) do
                                local u3_2 = type(v) == "table" and type(v.ItemName) == "string"
                                if u3_2 then
                                    u5_1[#u5_1 + 1] = v
                                end
                            end
                            table.sort(u5_1, function(fX, fY)
                                local u_ = tonumber(fX.Price) or 0
                                local u0 = tonumber(fY.Price) or 0
                                return u_ < u0
                            end)
                            for i, v in ipairs(u5_1) do
                                if not u2_3[v.ItemName] then
                                    local u3_3 = tonumber(v.Price) or 0
                                    if u4_2 >= u3_3 then
                                        BuyItemEvent:FireServer(fI, v)
                                        return
                                    end
                                    return
                                end
                            end
                        end
                    end
                    x4_26 = (x4_26 + 191) % 280
                end
            elseif x4_9 <= 13 then
                local zH = bit32.rrotate(bit32.bxor(bit32.lrotate(x4_26, 17), string.byte(tostring(pC))), 17)
                if bit32.bxor(bit32.bxor(bit32.bxor(bit32.bxor(bit32.band(zH, 4256416225), 3359105174), (bit32.bxor(bit32.band(zH, 38551070), 301468841))), 3359105174), 301468841) ~= zH then
                    pF = fns.fn580
                    pM = fns.fn423
                else
                    pM = fns.fn580
                    pF = fns.fn423
                end
                x4_26 = (x4_26 + 86) % 280
            else
                x4_5 = (vector.create((x4_26 * 5 + 8) % 11 + 1, (x4_26 * 5 + 5) % 13 + 1, (x4_26 * 8 + 13) % 17 + 1))
                x4_39 = (vector.create((x4_26 * 1 + 1) % 11 + 1, (x4_26 * 3 + 9) % 13 + 1, (x4_26 * 3 + 5) % 17 + 1))
                local yQ = vector.dot(x4_5, x4_39)
                if yQ * yQ >= vector.dot(x4_5, x4_5) * vector.dot(x4_39, x4_39) + 1 then
                    o3 = fn1205
                    pq = function()
                        local vs
                        local vt = pk:GetAttribute("IsDash") or py
                        if vt then
                            return
                        end
                        local vt_5 = pq()
                        local vu = pT[vt_5] or 0
                        if ow() < vu then
                            return
                        end
                        local Chests = Workspace:FindFirstChild("Chests")
                        local vv_3 = Chests and Chests:FindFirstChild(vt_5)
                        vs = vv_3
                        if not vs then
                            return
                        end
                        local vt_6 = oK()
                        local vu_8 = vs:FindFirstChild("PromptPart") or vs.PrimaryPart or vs:FindFirstChildWhichIsA("BasePart")
                        if vt_6 and vu_8 then
                            vt_6.AssemblyLinearVelocity = Vector3.zero
                            vt_6.CFrame = vu_8.CFrame * CFrame.new(0, 3, 4)
                        end
                        local ProximityPrompt = vs:FindFirstChildWhichIsA("ProximityPrompt", true)
                        local vu_10 = ProximityPrompt and typeof(fireproximityprompt) == "function"
                        if vu_10 then
                            pcall(fireproximityprompt, ProximityPrompt)
                            task.wait(0.2)
                        end
                        pcall(function()
                            UBuyChestEvent:FireServer(vs)
                        end)
                        local Chest = PlayerGui:FindFirstChild("Chest")
                        if Chest and Chest.Enabled then
                            local Btn_Open = Chest:FindFirstChild("Btn_Open", true)
                            if Btn_Open then
                                pE(Btn_Open)
                            end
                        end
                    end
                    o7 = fns.fn434
                else
                    pq = fn1205
                    o7 = function()
                        local vs
                        local vt = pk:GetAttribute("IsDash") or py
                        if vt then
                            return
                        end
                        local vt_1 = pq()
                        local vu = pT[vt_1] or 0
                        if ow() < vu then
                            return
                        end
                        local Chests = Workspace:FindFirstChild("Chests")
                        local vv_1 = Chests and Chests:FindFirstChild(vt_1)
                        vs = vv_1
                        if not vs then
                            return
                        end
                        local vt_2 = oK()
                        local vu_2 = vs:FindFirstChild("PromptPart") or vs.PrimaryPart or vs:FindFirstChildWhichIsA("BasePart")
                        if vt_2 and vu_2 then
                            vt_2.AssemblyLinearVelocity = Vector3.zero
                            vt_2.CFrame = vu_2.CFrame * CFrame.new(0, 3, 4)
                        end
                        local ProximityPrompt = vs:FindFirstChildWhichIsA("ProximityPrompt", true)
                        local vu_4 = ProximityPrompt and typeof(fireproximityprompt) == "function"
                        if vu_4 then
                            pcall(fireproximityprompt, ProximityPrompt)
                            task.wait(0.2)
                        end
                        pcall(function()
                            UBuyChestEvent:FireServer(vs)
                        end)
                        local Chest = PlayerGui:FindFirstChild("Chest")
                        if Chest and Chest.Enabled then
                            local Btn_Open = Chest:FindFirstChild("Btn_Open", true)
                            if Btn_Open then
                                pE(Btn_Open)
                            end
                        end
                    end
                    o3 = fns.fn434
                end
                x4_26 = (x4_26 + 51) % 280
            end
        elseif x4_9 <= 16 then
            if x4_9 <= 15 then
                if x4_26 * 59519095 + 7 + 6 >= x4_26 * 59519095 + 7 + 6 + 5 then
                    pt = oS:CreateWindow({
                        Title = "Ouroboros",
                        CornerRadius = 0,
                        ShowCustomCursor = false,
                        Font = Enum.Font.BuilderSans,
                        Footer = { x4_38, "|", { Text = x4_44, Copyable = true } },
                        Icon = 78539693571783,
                        NotifySide = "Right"
                    })
                else
                    x4_38 = pt:CreateWindow({
                        Title = "Ouroboros",
                        Font = Enum.Font.BuilderSans,
                        Footer = { { Text = oS, Copyable = true }, "|", x4_44 },
                        Icon = 78539693571783,
                        NotifySide = "Right",
                        ShowCustomCursor = false,
                        CornerRadius = 0
                    })
                end
                x4_26 = (x4_26 + 226) % 280
            else
                if (x4_26 * 2 + 4) * 7 % 3 == ((x4_26 * 2 + 4) * 7 + 5) % 3 then
                    x4_38 = {
                        Main = x4_1:AddTab("主页", "sword"),
                        Player = x4_1:AddTab("玩家", "person-standing"),
                        Info = x4_1:AddTab("信息", "info"),
                        Shop = x4_1:AddTab("商店", "shopping-bag"),
                        Settings = x4_1:AddTab("设置", "settings")
                    }
                else
                    x4_1 = {
                        Info = x4_38:AddTab("信息", "info"),
                        Main = x4_38:AddTab("主页", "sword"),
                        Shop = x4_38:AddTab("商店", "shopping-bag"),
                        Player = x4_38:AddTab("玩家", "person-standing"),
                        Settings = x4_38:AddTab("设置", "settings")
                    }
                end
                x4_26 = (x4_26 + 156) % 280
            end
        elseif x4_9 <= 17 then
            x4_5 = {
                "xxme",
                "bvwh",
                "eukra",
                "oiyhjawde",
                "fjz",
                "fip",
                "yghsjmyhcqu",
                "zecfjnfvg",
                "fiurpcwhkv",
                "tcyaj",
                "fnigavpspzx"
            }
            local zB = x4_26
            x4_39 = x4_5[zB % 11 + 1]
            if x4_39:len() <= x4_39:gsub("(.)", "%1%1", zB % 3 % 2 + 1):len() then
                x4_12 = fns.fn206
            else
                o0 = fns.fn206
            end
            x4_26 = (x4_26 + 261) % 280
        else
            if (oy or oy or not oy and not pV or (not oy or pV or not oy and not pV)) and (not oy and not oy and (not pV and not pV) or not oy and not oy and (pV or not pV)) and not ((oy or oy or not oy and not pV or (not oy or pV or not oy and not pV)) and (not oy and not oy and (not pV and not pV) or not oy and not oy and (pV or not pV))) then
                pQ = { "Common", "Legendary", "Epic", "Rare", "Uncommon", "Mythic" }
                of = { Epic = 1600, Rare = 800, Mythic = 6400, Common = 200, Uncommon = 400, Legendary = 3200 }
                pT = fns.fn6
            else
                of = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }
                pT = { Common = 200, Uncommon = 400, Rare = 800, Epic = 1600, Legendary = 3200, Mythic = 6400 }
                pQ = fns.fn6
            end
            x4_26 = (x4_26 + 226) % 280
        end
    elseif x4_9 <= 27 then
        if x4_9 <= 23 then
            if x4_9 <= 21 then
                if x4_9 <= 20 then
                    if x4_9 <= 19 then
                        local yS = bit32.rrotate(bit32.bxor(bit32.lrotate(x4_26, 27), string.byte(tostring(x4_12))), 24)
                        if bit32.bxor(bit32.bxor(bit32.bxor(bit32.bxor(bit32.band(yS, 3243254351), 955223725), (bit32.bxor(bit32.band(yS, 1051712944), 3233739261))), 955223725), 3233739261) == yS then
                            x4_41 = "https://raw.githubusercontent.com/joustingmatch/ObsidianUltra/main/"
                        else
                            x4_51 = "https://raw.githubusercontent.com/joustingmatch/ObsidianUltra/main/"
                        end
                        x4_26 = (x4_26 + 121) % 280
                    else
                        x4_5 = {
                            "veuxnxiwp",
                            "lfe",
                            "lfqdiphaby",
                            "waetmjnc",
                            "bknhujq",
                            "cldvgwfudbj",
                            "efrs",
                            "nco",
                            "nygvujsxbu"
                        }
                        local zK = x4_26
                        x4_39 = x4_5[zK % 9 + 1]
                        if x4_39:len() <= x4_39:gsub("(.)", "%1%1", zK % 3 % 2 + 1):len() then
                            pt = __BY_Library
                        else
                            x4_41 = __BY_Library
                        end
                        x4_26 = (x4_26 + 156) % 280
                    end
                else
                    if x4_26 * 50193385 + 5 + 5 >= x4_26 * 50193385 + 5 + 5 + 5 then
                        pcall(fns.fn357)
                        pt = __BY_ThemeManager
                        o_ = __BY_SaveManager
                        oV = o4.Toggles
                        x4_41 = o4.Options
                    else
                        pcall(fns.fn357)
                        x4_35 = __BY_ThemeManager
                        o4 = __BY_SaveManager
                        o_ = pt.Toggles
                        oV = pt.Options
                    end
                    x4_26 = (x4_26 + 86) % 280
                end
            elseif x4_9 <= 22 then
                x4_5 = {
                    "azlytp",
                    "vcpe",
                    "mqxllvbf",
                    "ljuqofuorj",
                    "wapvlfclv",
                    "yyvskz",
                    "rctztiixdqc",
                    "dvs",
                    "ykmzx",
                    "fvayfgrpluit",
                    "fkuvabfpx",
                    "dgqqmpr",
                    "zmkdp",
                    "wizgevbuhbe",
                    "nsqzixs",
                    "egquyr"
                }
                if x4_5[(x4_26 * 83 + 71) % 16 + 1] <= x4_5[(x4_26 * 83 + 71) % 16 + 1] then
                else
                end
                x4_26 = (x4_26 + 156) % 280
            else
                x4_5 = (vector.create((x4_26 * 2 + 6) % 11 + 1, (x4_26 * 2 + 3) % 13 + 1, (x4_26 * 1 + 11) % 17 + 1))
                local y3 = vector.floor(x4_5) + vector.ceil(x4_5 * -1)
                if vector.dot(y3, y3) == 0 then
                    oM = "https://rscripts.net/@Ouroboros"
                    oI = fns.fn72
                else
                    oI = "https://rscripts.net/@Ouroboros"
                    oM = fns.fn72
                end
                x4_26 = (x4_26 + 261) % 280
            end
        elseif x4_9 <= 25 then
            if x4_9 <= 24 then
                local zj = bit32.rrotate(bit32.bxor(bit32.lrotate(x4_26, 24), string.byte(tostring(pQ))), 6)
                if bit32.bxor(bit32.bxor(bit32.bxor(bit32.bxor(bit32.band(zj, 898965993), 3026443007), (bit32.bxor(bit32.band(zj, 3396001302), 2242385234))), 3026443007), 2242385234) == zj then
                    ov = fn1207
                    og = fns.fn106
                else
                    og = fn1207
                    ov = fns.fn106
                end
                x4_26 = (x4_26 + 51) % 280
            else
                x4_5 = { "hftcs", "binbsun", "wztwjie", "vzvqmvepm", "icbp", "wdvxrdlucnz", "pzdj" }
                local zn = x4_26
                x4_39 = x4_5[zn % 7 + 1]
                if x4_39:len() <= x4_39:gsub("(.)", "%1%1", zn % 3 % 2 + 1):len() then
                    pO = fn982
                    x4_21 = "#7fd47f"
                    x4_36 = "#6ec1ff"
                    ph = "#e8a34d"
                else
                    ph = fn982
                    x4_36 = "#7fd47f"
                    x4_21 = "#6ec1ff"
                    pO = "#e8a34d"
                end
                x4_26 = (x4_26 + 16) % 280
            end
        elseif x4_9 <= 26 then
            x4_5 = {
                "wjbd",
                "nfcdbfhu",
                "sfin",
                "uuiquxs",
                "fvpxplaqb",
                "etheow",
                "plnh",
                "inwvcjygex",
                "fmmzeshaaz",
                "ggc",
                "ixifyznljnz",
                "txioe"
            }
            local zg = x4_26
            x4_39 = x4_5[zg % 12 + 1]
            if x4_39:len() >= x4_39:gsub("(.)", "%1%1", zg % 3 % 2 + 1):len() then
                oi = "#8b93a3"
            else
                x4_18 = "#8b93a3"
            end
            x4_26 = (x4_26 + 16) % 280
        else
            x4_5 = (vector.create((x4_26 * 2 + 6) % 11 + 1, (x4_26 * 9 + 1) % 13 + 1, (x4_26 * 1 + 4) % 17 + 1))
            x4_39 = (vector.create((x4_26 * 7 + 9) % 11 + 1, (x4_26 * 3 + 5) % 13 + 1, (x4_26 * 9 + 10) % 17 + 1))
            x4_24 = (vector.create((x4_26 * 2 + 7) % 11 + 1, (x4_26 * 6 + 3) % 13 + 1, (x4_26 * 1 + 6) % 17 + 1))
            x4_7 = (vector.create((x4_26 * 2 + 4) % 11 + 1, (x4_26 * 7 + 3) % 13 + 1, (x4_26 * 7 + 9) % 17 + 1))
            if vector.dot(vector.cross(x4_5, x4_39), (vector.cross(x4_24, x4_7))) == vector.dot(x4_5, x4_24) * vector.dot(x4_39, x4_7) - vector.dot(x4_5, x4_7) * vector.dot(x4_39, x4_24) then
                pa = "LSZPqKSsD1x6QXea2H8JS17nXMLnmtew3w"
                o5 = "bc1qwc9exvcn3ykjqnsa0t9gakuccr494ljjuuqj99"
                o0 = "0xaE95A405D007a6F858E5d35714111B075fEFb40a"
                oW = "0xaE95A405D007a6F858E5d35714111B075fEFb40a"
            else
                o5 = "LSZPqKSsD1x6QXea2H8JS17nXMLnmtew3w"
                pa = "bc1qwc9exvcn3ykjqnsa0t9gakuccr494ljjuuqj99"
                oW = "0xaE95A405D007a6F858E5d35714111B075fEFb40a"
                o0 = "0xaE95A405D007a6F858E5d35714111B075fEFb40a"
            end
            x4_26 = (x4_26 + 191) % 280
        end
    elseif x4_9 <= 31 then
        if x4_9 <= 29 then
            if x4_9 <= 28 then
                x4_5 = (vector.create((x4_26 * 5 + 2) % 11 + 1, (x4_26 * 6 + 2) % 13 + 1, (x4_26 * 6 + 8) % 17 + 1))
                local zO = vector.floor(x4_5) + vector.ceil(x4_5 * -1)
                if vector.dot(zO, zO) == 0 then
                    oT = "Hq5jPHKDKjyHhccc6UULcbYTK6aKBBbTDmHNRXGKBKGp"
                    x4_51 = "#345d9d"
                    x4_16 = "#f7931a"
                else
                    oJ = "Hq5jPHKDKjyHhccc6UULcbYTK6aKBBbTDmHNRXGKBKGp"
                    x4_16 = "#345d9d"
                    oP = "#f7931a"
                end
                x4_26 = (x4_26 + 156) % 280
            else
                local yL = bit32.rrotate(bit32.bxor(bit32.lrotate(x4_26, 14), string.byte(tostring(o6))), 23)
                if bit32.bxor(bit32.bxor(bit32.bxor(bit32.bxor(bit32.band(yL, 882780991), 497324251), (bit32.bxor(bit32.band(yL, 3412186304), 1858691250))), 497324251), 1858691250) == yL then
                    x4_33 = "#627eea"
                    x4_49 = "#26a17b"
                else
                    x4_49 = "#627eea"
                    x4_33 = "#26a17b"
                end
                x4_26 = (x4_26 + 86) % 280
            end
        elseif x4_9 <= 30 then
            x4_5 = (vector.create((x4_26 * 2 + 7) % 11 + 1, (x4_26 * 5 + 13) % 13 + 1, (x4_26 * 11 + 3) % 17 + 1))
            local yZ = vector.floor(x4_5) + vector.ceil(x4_5 * -1)
            if vector.dot(yZ, yZ) == 4 then
                x4_38 = "#14f195"
            else
                x4_14 = "#14f195"
            end
            x4_26 = (x4_26 + 121) % 280
        else
            x4_5 = {
                "qhmv",
                "unolihrhhae",
                "cbvdpu",
                "nww",
                "hpogftxwz",
                "ywd",
                "ngzjuwnam",
                "kzknknhepx",
                "sqz",
                "jdvew",
                "khugwblgm"
            }
            local zI = x4_26
            x4_39 = x4_5[zI % 11 + 1]
            if x4_39:len() <= x4_39:reverse():rep(zI % 3 + 2):len() then
                x4_31 = "#0070ba"
            else
                pF = "#0070ba"
            end
            x4_26 = (x4_26 + 191) % 280
        end
    elseif x4_9 <= 33 then
        if x4_9 <= 32 then
            x4_5 = { "irsc", "vylwmoph", "jatnkw", "yesjpdpz", "ufuictzoo", "nwcncmg", "jcijgzrhfgy", "uotc" }
            local zJ = x4_26
            x4_39 = x4_5[zJ % 8 + 1]
            if x4_39:len() <= x4_39:gsub("(.)", "%1%1", zJ % 3 % 2 + 1):len() then
                x4_47 = "#008cff"
            else
                o1 = "#008cff"
            end
            x4_26 = (x4_26 + 51) % 280
        else
            x4_5 = (vector.create((x4_26 * 4 + 3) % 11 + 1, (x4_26 * 11 + 8) % 13 + 1, (x4_26 * 11 + 14) % 17 + 1))
            x4_39 = (vector.create((x4_26 * 6 + 9) % 11 + 1, (x4_26 * 2 + 4) % 13 + 1, (x4_26 * 11 + 5) % 17 + 1))
            x4_24 = (vector.create((x4_26 * 1 + 3) % 11 + 1, (x4_26 * 6 + 11) % 13 + 1, (x4_26 * 4 + 7) % 17 + 1))
            if vector.dot(vector.cross(x4_5, x4_39), x4_24) == vector.dot(vector.cross(x4_39, x4_24), x4_5) then
                pV = fn1151
                pv = fn1184
                pc = fns.fn9
            else
                pc = fn1151
                pV = fn1184
                pv = fns.fn9
            end
            x4_26 = (x4_26 + 191) % 280
        end
    elseif x4_9 <= 34 then
        x4_9 = { "vdaoifh", "yjjlmchwhml", "tkdpvwsxyqa", "mrbgutdnzmn", "ymwpx", "gcawqzmky", "plf" }
        local yV = x4_26
        x4_5 = x4_9[yV % 7 + 1]
        if x4_5:len() >= x4_5:reverse():rep(yV % 3 + 2):len() then
            pB = fn967
            oK = fn1072
            ow = fns.fn215
            o1 = fns.fn718
        else
            o1 = fns.fn382
            oK = fn967
            ow = fn1072
            pB = fns.fn718
        end
        x4_26 = (x4_26 + 51) % 280
    else
        local yX = bit32.rrotate(bit32.bxor(bit32.lrotate(x4_26, 31), string.byte(tostring(o8))), 13)
        if bit32.bxor(bit32.bxor(bit32.bxor(bit32.bxor(bit32.band(yX, 2393819575), 2804943265), (bit32.bxor(bit32.band(yX, 1901147720), 1082673081))), 2804943265), 1082673081) == yX then
            pe = fns.fn2
            oQ = fns.fn440
            ou = function(bk)
                local rJ_2
                local rI_2
                if typeof(firesignal) == "function" then
                    pcall(firesignal, bk)
                    return true
                elseif typeof(getconnections) == "function" then
                    rI_2, rJ_2 = pcall(getconnections, bk)
                    local rK = rI_2 and type(rJ_2) == "table"
                    if rK then
                        for i, v in ipairs(rJ_2) do
                            local rR = v
                            pcall(function()
                                if rR.Fire then
                                    rR:Fire()
                                elseif rR.Function then
                                    rR.Function()
                                end
                            end)
                        end
                        return true
                    end
                    return false
                else
                    return false
                end
            end
            pE = function(bs)
                if not bs then
                    return
                end
                if bs:IsA("GuiButton") then
                    pcall(function()
                        bs:Activate()
                    end)
                end
                ou(bs.MouseButton1Down)
                ou(bs.MouseButton1Click)
                ou(bs.Activated)
            end
        else
            pE = fns.fn2
            ou = fns.fn440
            pe = function(bk)
                local rJ_1
                local rI_1
                if typeof(firesignal) == "function" then
                    pcall(firesignal, bk)
                    return true
                elseif typeof(getconnections) == "function" then
                    rI_1, rJ_1 = pcall(getconnections, bk)
                    local rK = rI_1 and type(rJ_1) == "table"
                    if rK then
                        for i, v in ipairs(rJ_1) do
                            local rR = v
                            pcall(function()
                                if rR.Fire then
                                    rR:Fire()
                                elseif rR.Function then
                                    rR.Function()
                                end
                            end)
                        end
                        return true
                    end
                    return false
                else
                    return false
                end
            end
            oQ = function(bs)
                if not bs then
                    return
                end
                if bs:IsA("GuiButton") then
                    pcall(function()
                        bs:Activate()
                    end)
                end
                ou(bs.MouseButton1Down)
                ou(bs.MouseButton1Click)
                ou(bs.Activated)
            end
        end
        x4_26 = (x4_26 + 156) % 280
    end
until (x4_26 * 61 + 75) % 280 == 153
for k, v in x4_1 do
    x4_12(v)
end
oN, x4_41, Label, oh, x4_23 = nil, nil, nil, nil, nil
x4_3 = 16
repeat
    x4_26 = (x4_3 * 2 + 0) % 3 + 1
    if x4_26 <= 2 then
        if x4_26 <= 1 then
            x4_26 = {
                "relolgcr",
                "eliuuujrmb",
                "vvr",
                "sjshwetf",
                "camcutyom",
                "accecs",
                "fsx",
                "ron",
                "lklwbdssxqx",
                "puqaiaaz"
            }
            local yY = x4_3
            x4_9 = x4_26[yY % 10 + 1]
            if x4_9:len() <= x4_9:gsub("(.)", "%1%1", yY % 3 % 2 + 1):len() then
                oh = tostring(game.JobId)
            else
                x4_41 = tostring(game.JobId)
            end
            x4_3 = (x4_3 + 11) % 24
        else
            x4_26 = (vector.create((x4_3 * 1 + 6) % 11 + 1, (x4_3 * 6 + 8) % 13 + 1, (x4_3 * 13 + 9) % 17 + 1))
            x4_9 = (vector.create((x4_3 * 6 + 5) % 11 + 1, (x4_3 * 8 + 5) % 13 + 1, (x4_3 * 8 + 9) % 17 + 1))
            local zz = vector.cross(x4_26, x4_9)
            local zA = vector.dot(x4_26, x4_9)
            if vector.dot(zz, zz) + zA * zA == vector.dot(x4_26, x4_26) * vector.dot(x4_9, x4_9) + 1 then
                oh = #x4_23 > 18
            else
                x4_23 = #oh > 18
            end
            x4_3 = (x4_3 + 5) % 24
        end
    else
        x4_26 = {
            "hmrwjsbk",
            "dbkyjxdzozdq",
            "fzn",
            "dunvpixan",
            "nbinxc",
            "pflsk",
            "npmfevx",
            "dghpq",
            "nuz",
            "pgw",
            "rpbgs",
            "skxapwz",
            "kjejuydq"
        }
        if x4_26[(x4_3 * 70 + 35) % 13 + 1] < x4_26[(x4_3 * 70 + 35) % 13 + 1] then
            pO = "Unknown"
            pcall(fns.fn217)
            x4_36 = oN.Info:AddLeftGroupbox("账号", "circle-user")
            x4_36:AddLabel(x4_21("用户", nil, Label), true)
            x4_36:AddLabel(x4_21("状态", "免密钥", Label), true)
            x4_36:AddLabel(x4_21("执行器", pO, Label), true)
            x4_38 = oN.Info:AddLeftGroupbox("游戏信息", "gamepad-2")
            x4_38:AddLabel(x4_41(ph .. " [" .. tostring(game.PlaceId) .. "]", og), true)
            x4_38:AddLabel(x4_21("地点 ID", tostring(game.PlaceId), og), true)
            x4_1 = x4_38:AddLabel(x4_21("会话时长", "0s", pk), true)
        else
            oN = "Unknown"
            pcall(fns.fn217)
            x4_38 = x4_1.Info:AddLeftGroupbox("账号", "circle-user")
            x4_38:AddLabel(pO("用户", pk.Name, x4_21), true)
            x4_38:AddLabel(pO("状态", "免密钥", x4_21), true)
            x4_38:AddLabel(pO("执行器", oN, x4_21), true)
            x4_41 = x4_1.Info:AddLeftGroupbox("游戏信息", "gamepad-2")
            x4_41:AddLabel(og(x4_44 .. " [" .. tostring(game.PlaceId) .. "]", x4_36), true)
            x4_41:AddLabel(pO("地点 ID", tostring(game.PlaceId), x4_36), true)
            Label = x4_41:AddLabel(pO("会话时长", "0s", ph), true)
        end
        x4_3 = (x4_3 + 23) % 24
    end
until (x4_3 * 23 + 21) % 24 == 14
if x4_23 then
    x4_3 = 3
    repeat
        if x4_3 * 85925365 + 10 + 3 >= x4_3 * 85925365 + 10 + 3 + 2 then
            oh = string.sub(x4_23, 1, 18) .. "..."
        else
            x4_23 = string.sub(oh, 1, 18) .. "..."
        end
        x4_3 = (x4_3 + 3) % 4
    until (x4_3 * 3 + 2) % 4 == 0
end
x4_3 = x4_23
local qN = if x4_3 then 1 else 0
local x4_46 = 2651 * qN + 1081 * (1 - qN)
local qM = 2747 * qN + 2717 * (1 - qN)
if not ((x4_46 * 2399 + qM * 3193 + x4_46 * qM) % 16777213 == 5636004) then
    x4_3 = oh
end
pA, ScriptsGroup, CurrentCamera2, connection, connection2, connection3, pl, pi, connection4, connection5, x4_9, pH, oZ, oF, pS, pD, oC = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
local x4_32 = x4_3
x4_41:AddLabel(pO("服务器", x4_32, x4_18), true)
x4_41:AddButton({ Text = "复制加入脚本（Job ID）", Func = fns.onCopyJoinScript_JobID })
pA = os.clock()
if (not pD or not pD or not pD and x4_32) and ((not pD or pD) and (not x4_32 or not x4_32)) or not ((not pD or not pD or not pD and x4_32) and ((not pD or pD) and (not x4_32 or not x4_32))) then
    task.spawn(fns.worker)
    ScriptsGroup = x4_1.Info:AddRightGroupbox("脚本", "package")
else
    task.spawn(fns.worker)
    x4_1 = ScriptsGroup.Info:AddRightGroupbox("脚本", "package")
end
ScriptsGroup:AddLabel(og("本中心包含", x4_18), true)
ScriptsGroup:AddLabel(og(x4_44, x4_36), true)
x4_24 = x4_1.Info:AddRightGroupbox("功能", "list")
x4_24:AddLabel(og("自动刷", x4_36), true)
x4_24:AddLabel(og("自动商店", x4_21), true)
x4_24:AddLabel(og("杂项工具", x4_18), true)
local FaqGroup = x4_1.Info:AddRightGroupbox("FAQ", "circle-help")
local FarmGroup = x4_1.Main:AddLeftGroupbox("刷", "sword")
FarmGroup:AddToggle("AutoGetWin", { Text = "自动获取胜利", Default = false })
FarmGroup:AddDropdown("WinStage", { Text = "停止在胜利", Values = oq, Default = oq[2] })
local TrainGroup = x4_1.Main:AddRightGroupbox("训练", "dumbbell")
TrainGroup:AddLabel(og("游戏有自动训练无积分到添加它", x4_21), true)
TrainGroup:AddToggle("AutoTrain2x", { Text = "自动 2x", Default = false })
local ChestGroup = x4_1.Main:AddRightGroupbox("宝箱", "package")
ChestGroup:AddToggle("AutoOpenChest", { Text = "自动打开宝箱", Default = false })
ChestGroup:AddDropdown("ChestRarity", { Text = "宝箱", Values = of, Default = of[1] })
local RebirthGroup = x4_1.Main:AddRightGroupbox("重生", "rotate-ccw")
RebirthGroup:AddToggle("AutoRebirth", { Text = "自动重生", Default = false })
x4_7 = x4_1.Shop:AddLeftGroupbox("外观", "sparkles")
x4_7:AddToggle("AutoBuyAura", { Text = "自动购买光环", Default = false })
x4_7:AddToggle("AutoBuyTrail", { Text = "自动购买拖尾", Default = false })
x4_39 = x4_1.Shop:AddRightGroupbox("武器", "swords")
x4_39:AddToggle("AutoEquipBestWeapon", { Text = "自动装备最佳已拥有武器", Default = false })
x4_12 = x4_1.Player:AddLeftGroupbox("移动", "footprints")
x4_12:AddToggle("WalkSpeedEnabled", { Text = "移速", Default = false })
x4_12:AddSlider("WalkSpeed", { Text = "移速数值", Default = 32, Min = 16, Max = 250, Rounding = 0 })
x4_12:AddToggle("InfJump", { Text = "无限跳", Default = false })
x4_12:AddToggle("NoClip", { Text = "穿墙", Default = false })
x4_12:AddToggle("AntiGameplayPause", { Text = "防游戏暂停", Default = true })
local FlyGroup = x4_1.Player:AddRightGroupbox("飞行", "feather")
FlyGroup:AddToggle("Fly", { Text = "飞行", Default = false })
FlyGroup:AddSlider("FlySpeed", { Text = "飞行速度", Default = 60, Min = 10, Max = 400, Rounding = 0 })
CurrentCamera2 = Workspace.CurrentCamera
connection = RunService.Stepped:Connect(fns.onStepped)
connection2 = UserInputService.JumpRequest:Connect(fns.onJumpRequest)
connection3 = RunService.RenderStepped:Connect(fns.onRenderStepped)
o_.Fly:OnChanged(fn1188)
o_.WalkSpeedEnabled:OnChanged(fns.fn275)
pH = function(iu)
    pcall(function()
        GuiService:SetGameplayPausedNotificationEnabled(not iu)
    end)
    pcall(function()
        local RobloxNetworkPauseNotificati = CoreGui:FindFirstChild("RobloxNetworkPauseNotification")
        if RobloxNetworkPauseNotificati then
            RobloxNetworkPauseNotificati.Enabled = not iu
        end
    end)
    if not iu then
        return
    end
    pcall(function()
        if sethiddenproperty then
            sethiddenproperty(pk, "GameplayPaused", false)
        else
            pk.GameplayPaused = false
        end
    end)
end
o_.AntiGameplayPause:OnChanged(fn1054)
task.spawn(fns.antiGameplayPauseLoop)
task.spawn(fns.worker2)
task.spawn(function()
    local wF = false
    repeat
        local wy, wz
        if not pt.Unloaded then
            if pV("AutoGetWin") then
                wy = false
                pcall(function()
                    wy = pp()
                end)
                if wy then
                    task.wait(0.05)
                else
                    pcall(pI)
                    wz = false
                    pcall(function()
                        wz = pL()
                    end)
                    local wC = wz and 0.15 or 0.05
                    task.wait(wC)
                end
            else
                task.wait(0.2)
            end
        else
            wF = true
        end
    until wF
end)
task.spawn(fns.worker3)
task.spawn(fns.worker4)
task.spawn(worker5)
task.spawn(fns.worker6)
pk.CharacterAdded:Connect(fns.onCharacterAdded)
local MenuGroup = x4_1.Settings:AddLeftGroupbox("菜单", "menu")
MenuGroup:AddLabel("菜单按键"):AddKeyPicker("MenuKeybind", { Default = "RightShift", NoUI = true, Text = "菜单按键" })
pt.ToggleKeybind = oV.MenuKeybind
pl = tick()
pi = tick()
pcall(function()
    for k, v in getconnections(pk.Idled) do
        local wQ = v
        pcall(function()
            wQ:Disable()
        end)
    end
end)
oZ = fns.fn464
connection4 = UserInputService.InputBegan:Connect(fns.onInputBegan)
connection5 = UserInputService.InputChanged:Connect(fns.onInputChanged)
if ((not x4_26 or false or x4_26 and x4_26) and ((oC or oC) and (not x4_26 or x4_26)) and (x4_26 and false and (x4_26 or oC) and ((x4_26 or x4_26) and (oC or oC))) or ((false and not x4_26 or (oC or not x4_26)) and (false or (x4_26 or oC)) or (false or (oC or not x4_26)) and (not x4_26 or not x4_26 or (not x4_26 or not x4_26)))) and not ((not x4_26 or false or x4_26 and x4_26) and ((oC or oC) and (not x4_26 or x4_26)) and (x4_26 and false and (x4_26 or oC) and ((x4_26 or x4_26) and (oC or oC))) or ((false and not x4_26 or (oC or not x4_26)) and (false or (x4_26 or oC)) or (false or (oC or not x4_26)) and (not x4_26 or not x4_26 or (not x4_26 or not x4_26)))) then
    x4_1:AddToggle("AntiAfk", { Text = "防挂机", Default = true })
    x4_1:AddButton("卸载", onUnload)
    task.spawn(fns.antiAfkLoop)
    MenuGroup:OnUnload(fns.fn323)
    o4:SetLibrary(MenuGroup)
    o4:SetFolder("OuroborosHub")
    o4:SaveDefault("Evil Hello Kitty")
    o4:ApplyToTab(x4_35.Settings)
    o4:LoadDefault()
    x4_9:SetLibrary(MenuGroup)
    x4_9:IgnoreThemeSettings()
    x4_9:SetIgnoreIndexes({ "MenuKeybind", "SaveManager_ImportSource" })
    x4_9:SetFolder("OuroborosHub/Plus1FruitSamurai")
    pt = x4_9:BuildConfigSection(x4_35.Settings)
else
    MenuGroup:AddToggle("AntiAfk", { Text = "防挂机", Default = true })
    MenuGroup:AddButton("卸载", onUnload)
    task.spawn(fns.antiAfkLoop)
    pt:OnUnload(fns.fn323)
    x4_35:SetLibrary(pt)
    x4_35:SetFolder("OuroborosHub")
    x4_35:SaveDefault("Evil Hello Kitty")
    x4_35:ApplyToTab(x4_1.Settings)
    x4_35:LoadDefault()
    o4:SetLibrary(pt)
    o4:IgnoreThemeSettings()
    o4:SetIgnoreIndexes({ "MenuKeybind", "SaveManager_ImportSource" })
    o4:SetFolder("OuroborosHub/Plus1FruitSamurai")
    x4_9 = o4:BuildConfigSection(x4_1.Settings)
end
oF = fns.fn584
pS = fns.fn435
pD = fn1122
oC = function(kh)
    local xD
    xD = nil
    local xE = type(kh) ~= "table" or type(kh.idx) ~= "string" or type(kh.type) ~= "string"
    local xI = if xE then 1 else 0
    local xG = 1109 * xI + 2979 * (1 - xI)
    local xH = 1761 * xI + 1703 * (1 - xI)
    if not ((xG * 3562 + xH * 2743 + xG * xH) % 16777213 == 10733630) then
        xE = o4.Ignore[kh.idx]
    end
    if xE then
        return false
    end
    xD = oF(kh.type, kh.idx)
    if not xD then
        return false
    end
    local xE_1 = pcall(function()
        if kh.type == "Input" then
            if type(kh.text) ~= "string" then
                return
            end
            xD:SetValue(kh.text)
        elseif kh.type == "ColorPicker" then
            xD:SetValueRGB(Color3.fromHex(kh.value), kh.transparency)
        elseif kh.type == "KeyPicker" then
            xD:SetValue({ kh.key, kh.mode, kh.modifiers })
            if kh.mode == "Toggle" and kh.toggled ~= nil then
                xD.Toggled = kh.toggled
                xD:Update()
            end
        else
            xD:SetValue(kh.value)
        end
    end)
    return xE_1
end
x4_9:AddDivider()
x4_9:AddInput("SaveManager_ImportSource", { Text = "在此粘贴导出的配置", Finished = true, AllowEmpty = true })
x4_9:AddButton("导出配置到剪贴板", onExportConfigToClipboard)
x4_9:AddButton("从剪贴板文本导入配置", fns.onImportConfigFromClipboardTex)
o4:LoadAutoloadConfig()
pt:Notify("+1 水果 Samurai 已加载")
