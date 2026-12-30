-- 游戏：+1 DMG FPS（PlaceId 100753254401525）
-- 原文件：+1 DMG FPS [100753254401525].lua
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
local BY_NAMESPACE = "100753254401525"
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

local xh
local xZ
local wZ
local xG
local x4
local w4
local xM
local xt
local ya
local xa
local xS
local wS
local xz
local xg
local xY
local xF
local connection
local x3
local w3
local xL
local xs
local w9
local xR
local wR
local xy
local xf
local xX
local xl
local x2
local w2
local x8
local w8
local wQ
local xx
local xe
local xW
local wW
local xD
local CoreGui
local x1
local xJ
local x7
local w7
local xP
local xw
local State
local wV
local xC
local xj
local x0
local w0
local xI
local xp
local x6
local w6
local xO
local xv
local yc
local xU
local wU
local xB
local RunService
local w_
local xH
local xo
local x5
local w5
local yb
local xb
local xT
local LocalPlayer
local xA
local function fn30(lA)
    if lA then
        xR(x2, w5)
    else
        xO(x2)
        State.RewardStatus = "Idle"
    end
end
local function fn44()
    if yb.bound then
        return
    end
    local CC = pcall(function()
        RunService:BindToRenderStep("OuroborosDmgFps_Orbit", Enum.RenderPriority.Camera.Value - 1, function(ev)
            if yb.active then
                yb.Step(math.clamp(ev, 0, 0.1))
            end
        end)
    end)
    yb.bound = CC
end
local function fn45()
    wS.Release()
    wS.target = nil
    wS.Unbind()
end
local function fn62()
    if xG.ready then
        return xG
    end
    local Network = x7:FindFirstChild("Network")
    local Bn = Network and Network:FindFirstChild("Remotes")
    if Bn then
        xG.remotes = xt(Bn)
    else
        xz("ReplicatedStorage.Network.Remotes")
    end
    x0()
    xA()
    xf()
    xa()
    if not x3:FindFirstChild("PrivateEnemies") then
        xz("workspace.PrivateEnemies")
    end
    local Buddy = x3:FindFirstChild("Buddy")
    local Bn_1 = Buddy and Buddy:FindFirstChild("TriggerZone")
    if not Bn_1 then
        xz("buddy store trigger")
    end
    if not w9(getconnections) then
        xz("getconnections")
    end
    xG.ready = true
    return xG
end
local function fn66()
    if wS.bound then
        return
    end
    local CY = pcall(function()
        RunService:BindToRenderStep("OuroborosDmgFps_Aim", Enum.RenderPriority.Camera.Value + 1, function()
            local target = wS.target
            local CurrentCamera = x3.CurrentCamera
            local CN = not CurrentCamera or not target
            local CR = if CN then 1 else 0
            local CP = 3889 * CR + 1868 * (1 - CR)
            local CQ = 376 * CR + 1676 * (1 - CR)
            if not ((CP * 155 + CQ * 3021 + CP * CQ) % 16777213 == 3200955) then
                CN = not target.Parent
            end
            if CN then
                return
            end
            local CN_1 = target:FindFirstChild("Head") or target.PrimaryPart
            if CN_1 then
                CurrentCamera.CFrame = CFrame.new(CurrentCamera.CFrame.Position, CN_1.Position)
            end
        end)
    end)
    wS.bound = CY
end
local function fn100()
    local GR_1
    local GM = wR()
    if not GM then
        State.BuddyStatus = "No capsules found"
        return
    end
    if not w9(getconnections) then
        State.BuddyStatus = "Executor lacks getconnections"
        return
    end
    if xX() < GM.price then
        State.BuddyStatus = string.format("Need %s medals", xw(GM.price))
        return
    end
    local GN = w6()
    if not GN then
        State.BuddyStatus = "Buddy store not found"
        return
    end
    local GO = xJ()
    local GO_1
    local GP = not GO or GO.Health <= 0
    local GP_1
    if GP then
        State.BuddyStatus = "Waiting for respawn"
        return
    end
    if not xy.Acquire("Buddies") then
        State.BuddyStatus = "Waiting for " .. tostring(xy.holder)
        return
    end
    wS.Release()
    GP_1, GO_1 = xp(GM.id)
    local GQ = not GP_1 or not GP_1.Visible
    local GQ_1
    if GQ then
        State.BuddyStatus = "Opening buddy store"
        xl(GN, 4)
    end
    GQ_1, GR_1 = nil, nil
    local GN_1 = os.clock() + 6
    while true do
        local GS = os.clock() < GN_1 and wW() and not wV.stopped
        if GS then
            GP_1, GO_1 = xp(GM.id)
            if GP_1 and GP_1.Visible and GO_1 then
                local PurchaseButtons = GO_1:FindFirstChild("PurchaseButtons")
                local GT_1 = PurchaseButtons and PurchaseButtons:FindFirstChild("CashButton")
                GQ_1 = GT_1
                local GS_3 = GQ_1 and GQ_1:FindFirstChild("Button")
                GR_1 = GS_3
                if GQ_1 and GQ_1.Visible and GR_1 then
                    break
                end
                task.wait(0.4)
                continue
            end
            task.wait(0.4)
            continue
        end
        break
    end
    if not GO_1 then
        State.BuddyStatus = "Capsule card unavailable"
        xT(GP_1)
        xy.Release("Buddies")
        return
    end
    local GN_2 = not GR_1
    local GX = if GN_2 then 1 else 0
    local GV = 179 * GX + 666 * (1 - GX)
    local GW = 233 * GX + 1721 * (1 - GX)
    if not ((GV * 1327 + GW * 1947 + GV * GW) % 16777213 == 732891) then
        GN_2 = not GQ_1
    end
    local GX_1 = if GN_2 then 1 else 0
    local GV_1 = 1482 * GX_1 + 1955 * (1 - GX_1)
    local GW_1 = 1906 * GX_1 + 1913 * (1 - GX_1)
    if not ((GV_1 * 887 + GW_1 * 3605 + GV_1 * GW_1) % 16777213 == 11010356) then
        GN_2 = not GQ_1.Visible
    end
    if GN_2 then
        State.BuddyStatus = "Capsule not purchasable right now"
        xT(GP_1)
        xy.Release("Buddies")
        return
    end
    local GN_3 = xX()
    local GX_2 = if xo(GR_1) then 1 else 0
    local GV_2 = 526 * GX_2 + 2627 * (1 - GX_2)
    local GW_2 = 1133 * GX_2 + 1486 * (1 - GX_2)
    if not ((GV_2 * 9 + GW_2 * 1399 + GV_2 * GW_2) % 16777213 == 2185759) then
        State.BuddyStatus = "Purchase click failed"
        xT(GP_1)
        xy.Release("Buddies")
        return
    end
    State.BuddyStatus = "Opening " .. GM.name
    local GO_2 = os.clock() + 8
    while true do
        local GQ_2 = os.clock() < GO_2 and wW() and not wV.stopped
        if GQ_2 then
            if xX() < GN_3 then
                break
            end
            task.wait(0.4)
            continue
        end
        break
    end
    if xX() < GN_3 then
        State.BuddyStatus = "Bought " .. GM.name
    else
        State.BuddyStatus = "Capsule purchase did not settle"
    end
    xT(GP_1)
    xy.Release("Buddies")
end
local function fn138(dF)
    if xy.holder == dF then
        xy.holder = nil
    end
end
local function fn148(kU)
    if kU then
        xR(wQ, x5)
    else
        xO(wQ)
        State.AllyStatus = "Idle"
    end
end
local function fn152()
    local yZ = wZ()
    local y_ = yZ and yZ:FindFirstChildOfClass("Humanoid")
    return y_ or nil
end
local function fn186()
    if not wS.firing then
        return
    end
    wS.firing = false
    wS.lastPress = nil
    xZ(false)
    wS.point = nil
end
local function fn211(dd, de)
    if not dd or not dd.Parent then
        return false
    end
    local Position = dd.Position
    local BN = de
    local BR = if BN then 1 else 0
    local BP = 74 * BR + 828 * (1 - BR)
    local BQ = 1042 * BR + 1621 * (1 - BR)
    if not ((BP * 2436 + BQ * 1402 + BP * BQ) % 16777213 == 1718256) then
        BN = 4
    end
    return x1(Position + Vector3.new(0, BN, 0), 0.5)
end
local function fn224(ji)
    w0.booth = tostring(ji)
end
local function fn247()
    return not xC.Unloaded
end
local function fn249(iB)
    if iB then
        xR(w7, xW)
    else
        xO(w7)
        xy.Release("Guns")
        State.GunStatus = "Idle"
    end
end
local function fn292()
    local Ge = {}
    for i, v in ipairs(xG.eggs) do
        table.insert(Ge, string.format("%s  (%s medals)", v.name, xw(v.price)))
    end
    return Ge
end
local function fn301()
    connection:Disconnect()
end
local function fn379()
    local y7 = tonumber(xj("Medals")) or 0
    return y7
end
local function fn389()
    local yW = wZ()
    local yX = yW and yW:FindFirstChild("HumanoidRootPart")
    return yX or nil
end
local function fn390()
    local target = yb.target
    if target and target.Parent then
        local Ck_1 = target.PrimaryPart or target:FindFirstChild("HumanoidRootPart")
        if Ck_1 then
            return Ck_1.Position, true
        end
        return yb.point, false
    end
    return yb.point, false
end
local function fn395(kM)
    wV.egg = tostring(kM)
end
local function fn447(Y)
    return type(Y) == "function"
end
local function fn582()
    local FB = { xF }
    for i, v in ipairs(xG.booths) do
        table.insert(FB, string.format("%s  (%s)", v.name, v.id))
    end
    return FB
end
local function fn621()
    yb.Stop()
end
local function fn625()
    if not yb.bound then
        return
    end
    yb.bound = false
    pcall(function()
        RunService:UnbindFromRenderStep("OuroborosDmgFps_Orbit")
    end)
end
local function fn652(bG)
    if not bG then
        return nil
    end
    xP(bG)
    local z2 = xG.stages[bG.index + 1]
    if z2 then
        xP(z2)
    end
    local z3 = bG.medalPad or bG.anchor
    local z4 = z2
    if z4 then
        z4 = z2.medalPad
    end
    local z3_1 = z4 or nil
    bG.pads = {}
    if z3_1 then
        table.insert(bG.pads, z3_1)
    end
    if bG.medalPad then
        table.insert(bG.pads, bG.medalPad)
    end
    if z3 and z3_1 then
        bG.centre = z3.Position:Lerp(z3_1.Position, 0.5)
    elseif z3 then
        bG.centre = z3.Position
    else
        bG.centre = bG.basePos
    end
    return bG
end
local function fn664(ah)
    local yS = tonumber(ah) or 0
    ah = yS
    local yS_1 = 1
    local yT = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }
    while ah >= 1000 and yS_1 < 12 do
        ah = ah / 1000
        yS_1 += 1
    end
    if yS_1 == 1 then
        return string.format("%d", ah)
    end
    return string.format("%.2f%s", ah, yT[yS_1])
end
local function fn688(dJ)
    dJ = (dJ - 1) % #wU + 1
    yb.profile = dJ
    yb.radius = wU[dJ].radius
    yb.height = wU[dJ].height
end
local function onOnClientEvent(lh)
    if type(lh) == "table" then
        xY.state = lh
    end
end
local function fn743()
    local egg = wV.egg
    for i, v in ipairs(xG.eggs) do
        local Gn = egg and string.find(egg, v.name, 1, true)
        if Gn then
            return v
        end
    end
    return xG.eggs[1]
end
local function fn757()
    if not wS.bound then
        return
    end
    wS.bound = false
    pcall(function()
        RunService:UnbindFromRenderStep("OuroborosDmgFps_Aim")
    end)
end
local function fn769()
    local FJ = xH("OwnedBooths")
    local booth = w0.booth
    if booth and booth ~= xF then
        for i, v in ipairs(xG.booths) do
            if string.find(booth, v.id, 1, true) then
                return v
            end
        end
    end
    for i, v in ipairs(xG.booths) do
        if not v.premium or FJ[v.id] then
            return v
        end
    end
    return xG.booths[1]
end
local function fn775(aQ)
    local remotes = xG.remotes
    if not remotes then
        return nil
    end
    local zl = remotes:FindFirstChild(aQ)
    local zk_1 = zl and xt(zl)
    return zk_1 or nil
end
local function fn790(aG)
    for i, v in ipairs(xG.missing) do
        if v == aG then
            return
        end
    end
    table.insert(xG.missing, aG)
end
local function fn794(kE)
    if kE then
        xR(wV, xD)
    else
        xO(wV)
        xT(nil)
        xy.Release("Buddies")
        State.BuddyStatus = "Idle"
    end
end
local function fn796()
    if not xS("EquipBestAlliesRequest") then
        State.AllyStatus = "Remote unavailable"
        return
    end
    if w2("EquipBestAlliesRequest") then
        local G_ = xj("AllyDps") or 0
        State.AllyStatus = string.format("Equipped best - %s DPS", xw(G_))
    else
        State.AllyStatus = "Request failed"
    end
end
local function fn835()
    return CoreGui
end
local function fn865(gN)
    gN.stopped = true
    local Eh = gN.generation or 0
    gN.generation = Eh + 1
end
local function fn874(br)
    local zR_1
    local zQ_1
    local zP = not br or not br.folder
    local zP_3
    local zW = if zP then 1 else 0
    local zU = 986 * zW + 3845 * (1 - zW)
    local zV = 2418 * zW + 3396 * (1 - zW)
    if not ((zU * 3717 + zV * 3938 + zU * zV) % 16777213 == 15571194) then
        zP = not br.folder.Parent
    end
    if zP then
        return br
    end
    if br.medalPad and br.medalPad.Parent and br.anchor and br.anchor.Parent then
        return br
    end
    local zP_2 = br.scanAt and os.clock() - br.scanAt < 2
    if zP_2 then
        return br
    end
    br.scanAt = os.clock()
    zQ_1, zP_3, zR_1 = nil, nil, nil
    for i, descendant in ipairs(br.folder:GetDescendants()) do
        if descendant:IsA("BasePart") then
            local zS = descendant:GetAttribute("MedalAmount") and not string.find(descendant.Parent.Name, "Premium")
            if zS then
                zQ_1 = descendant
                local zS_1 = tonumber(descendant:GetAttribute("MedalAmount")) or 0
                zP_3 = zS_1
            elseif not zR_1 then
                zR_1 = descendant
            end
        end
    end
    br.medalPad = zQ_1
    br.medalAmount = zP_3
    local zP_4 = zQ_1 or zR_1
    br.anchor = zP_4
    local zP_5 = br.basePos or xv(br.folder)
    br.basePos = zP_5
    local zP_6 = br.folder:FindFirstChild(br.folder.Name .. "Zone")
    local zQ_2 = zP_6 and zP_6:IsA("BasePart")
    local zP_7 = zQ_2 and zP_6 or nil
    br.zone = zP_7
    return br
end
local function fn899()
    local Fa = xH("OwnedGuns")
    local Fb = xX()
    for i, v in ipairs(xG.pads) do
        local Fc = not Fa[v.gunId]
        if Fc ~= false then
            Fc = v.price > 0
        end
        if Fc then
            Fc = v.price <= Fb
        end
        if Fc then
            local Fc_1 = xg[v.gunId]
            local Fd = not Fc_1 or Fb > Fc_1.balance or os.clock() - Fc_1.at > 120
            if Fd then
                return v
            end
        end
    end
    return nil
end
local function fn918()
    local EL_3
    local EH = xx(xG.stages[xh.stage])
    if not EH then
        State.FarmStatus = "Stage unavailable"
        return
    end
    local EI = xJ()
    local EJ = yc()
    local EK = not EJ or not EI or EI.Health <= 0
    local EK_4
    if EK then
        wS.Release()
        yb.Stop()
        xh.anchored = nil
        State.FarmStatus = "Waiting for respawn"
        return
    end
    if not xy.Acquire("Farm") then
        wS.Release()
        yb.Stop()
        State.FarmStatus = "Waiting for " .. tostring(xy.holder)
        return
    end
    wS.Bind()
    local EI_1 = xB(EH.id)
    if #EI_1 == 0 then
        wS.Release()
        wS.target = nil
        xh.current = nil
        xh.anchored = nil
        local EK_1 = EH.centre or EH.basePos
        local EL_1 = EK_1
        yb.SetBounds(EH.zone)
        xh.damageModel = nil
        if xh.engaged then
            xh.engaged = false
            yb.Stop()
            xU(EH)
        else
            if EK_1 then
                EK_1 = (EJ.Position - EL_1).Magnitude > 40
            end
            if EK_1 then
                State.FarmStatus = "Travelling to stage " .. tostring(EH.index)
                local EK_2 = EL_1 + Vector3.new(0, yb.height, 0)
                if (EJ.Position - EK_2).Magnitude > 320 then
                    yb.Stop()
                    x1(EK_2, 0.8)
                else
                    yb.Hover(EK_2)
                end
            else
                local Hover = yb.Hover
                local EM_1 = EL_1 and EL_1 + Vector3.new(0, yb.height, 0)
                local EL_2 = EM_1 or EJ.Position
                Hover(EL_2)
                State.FarmStatus = "Waiting for enemies"
            end
        end
        xy.Release("Farm")
        return
    end
    EL_3, EK_4 = nil, nil
    local current = xh.current
    for i, v in ipairs(EI_1) do
        if current and v.model == current then
            EL_3 = v
            EK_4 = (v.model.PrimaryPart.Position - EJ.Position).Magnitude
            break
        end
    end
    if not EL_3 then
        for i, v in ipairs(EI_1) do
            local Magnitude = (v.model.PrimaryPart.Position - EJ.Position).Magnitude
            if not EK_4 or Magnitude < EK_4 then
                EL_3, EK_4 = v, Magnitude
            end
        end
    end
    xh.current = EL_3.model
    xh.engaged = true
    wS.target = EL_3.model
    yb.SetBounds(EH.zone)
    local EI_3 = os.clock()
    if xh.damageModel ~= EL_3.model then
        xh.damageModel = EL_3.model
        xh.damageHealth = EL_3.humanoid.Health
        xh.damageAt = EI_3
    else
        local Health = EL_3.humanoid.Health
        local EM_4 = xh.damageHealth
        local E5 = if EM_4 then 1 else 0
        local E3 = 3585 * E5 + 2641 * (1 - E5)
        local E4 = 2490 * E5 + 635 * (1 - E5)
        if not ((E3 * 2825 + E4 * 3029 + E3 * E4) % 16777213 == 9819272) then
            EM_4 = math.huge
        end
        if Health < EM_4 - 0.001 then
            xh.damageHealth = EL_3.humanoid.Health
            xh.damageAt = EI_3
        else
            if EI_3 - (xh.damageAt or EI_3) > 3 then
                xh.damageAt = EI_3
                yb.NextProfile()
            end
        end
    end
    if xh.anchored ~= EL_3.model and EK_4 > 320 then
        xh.anchored = EL_3.model
        x1(EL_3.model.PrimaryPart.Position + Vector3.new(0, yb.height, yb.radius), 0.4)
    end
    yb.Follow(EL_3.model)
    wS.Hold()
    State.FarmStatus = string.format("Stage %d - %s %s HP", EH.index, tostring(EL_3.model.Name), xw(EL_3.humanoid.Health))
    xy.Release("Farm")
end
local function fn921()
    wS.Stop()
end
local function fn935()
    gethui = x4
end
local function fn946()
    local Main = x3:FindFirstChild("Main")
    local AP = Main and Main:FindFirstChild("Lobby")
    if not AP then
        xz("workspace.Main.Lobby")
        return
    end
    for i, child in ipairs(AP:GetChildren()) do
        local attr = child:GetAttribute("BoothId")
        if attr then
            local StandZone = child:FindFirstChild("StandZone")
            local AQ = StandZone and StandZone:IsA("BasePart")
            if AQ then
                local insert = table.insert
                local booths = xG.booths
                local AS = tostring(attr)
                local AT = child:GetAttribute("DisplayName") or attr
                local AU = tostring(AT)
                local AV = tonumber(child:GetAttribute("GainMultiplier")) or 1
                insert(booths, {
                    id = AS,
                    name = AU,
                    gain = AV,
                    premium = child:GetAttribute("IsPremium") == true,
                    stand = StandZone
                })
            end
        end
    end
    table.sort(xG.booths, function(co, cp)
        return co.gain > cp.gain
    end)
    if #xG.booths == 0 then
        xz("AFK shooting booths")
    end
end
local function fn953()
    local F2 = w8()
    if not F2 then
        State.TrainStatus = "No booth found"
        return
    end
    local F3 = xJ()
    local F4 = yc()
    if not F4 or not F3 or F3.Health <= 0 then
        State.TrainStatus = "Waiting for respawn"
        return
    end
    if not xy.Acquire("Training") then
        State.TrainStatus = "Waiting for " .. tostring(xy.holder)
        return
    end
    wS.Release()
    if (F4.Position - F2.stand.Position).Magnitude > 10 then
        xl(F2.stand, 4)
    end
    if xj("AFKTraining") == true then
        local format = string.format
        local name = F2.name
        local F5_1 = (xj("Damage"))
        local F9 = if F5_1 then 1 else 0
        local F7 = 2832 * F9 + 535 * (1 - F9)
        local F8 = 846 * F9 + 2805 * (1 - F9)
        if not ((F7 * 1144 + F8 * 487 + F7 * F8) % 16777213 == 6047682) then
            F5_1 = 0
        end
        State.TrainStatus = format("%s - damage %s", name, xw(F5_1))
    else
        State.TrainStatus = "Entering " .. F2.name
    end
    xy.Release("Training")
end
local function fn959()
    local Buddy = x3:FindFirstChild("Buddy")
    local GD = Buddy and Buddy:FindFirstChild("TriggerZone")
    if not GD then
        return nil
    elseif GD:IsA("BasePart") then
        return GD
    else
        local GD_1 = GD.PrimaryPart or GD:FindFirstChildWhichIsA("BasePart")
        return GD_1
    end
end
local function fn978()
    local Hg_6
    local He = {}
    w2("FreeRewardState")
    local state = xY.state
    local Hf_1
    if type(state) == "table" then
        local Hg_1 = (tonumber(state.PlaytimeSeconds))
        local Hn = if Hg_1 then 1 else 0
        local Hl = 3641 * Hn + 3597 * (1 - Hn)
        local Hm = 1124 * Hn + 1343 * (1 - Hn)
        if not ((Hl * 179 + Hm * 205 + Hl * Hm) % 16777213 == 4974643) then
            Hg_1 = 0
        end
        local Hh_1 = Hg_1
        local Hg_2 = tonumber(state.RequiredPlaytimeSeconds) or 0
        if Hg_2 > 0 and state.Claimed ~= true then
            if state.InGroup == true and Hh_1 >= Hg_2 then
                if w2("ClaimFreeReward") then
                    local insert = table.insert
                    local Hj = state.RewardDisplayName or "free reward"
                    insert(He, tostring(Hj))
                end
            elseif state.InGroup ~= true then
                State.RewardStatus = "Free reward needs group membership"
            else
                State.RewardStatus = string.format("Free reward in %ds", math.max(0, Hg_2 - Hh_1))
            end
        end
    end
    Hf_1, Hg_6 = xs("GetReturnTrainingState")
    local Hh_2 = Hf_1 and type(Hg_6) == "table"
    if Hh_2 then
        if Hg_6.ChargeReady == true then
            if w2("ClaimReturnTraining") then
                table.insert(He, "training vault")
            end
        else
            local Hf_2 = Hg_6.BoostActive ~= true
            if Hf_2 then
                local Hh_3 = tonumber(Hg_6.BoostSecondsRemaining) or 0
                Hf_2 = Hh_3 == 0
            end
            if Hf_2 then
                local Hh_4 = tonumber(Hg_6.VaultDamage) or 0
                Hf_2 = Hh_4 > 0
            end
            if Hf_2 then
                if w2("ActivateReturnTrainingBoost") then
                    table.insert(He, "training boost")
                end
            end
        end
    end
    if #He > 0 then
        State.RewardStatus = "Claimed " .. table.concat(He, ", ")
    elseif State.RewardStatus == "Idle" then
        State.RewardStatus = "Nothing ready"
    end
end
local function fn998()
    local Stages = x3:FindFirstChild("Stages")
    if not Stages then
        xz("workspace.Stages")
        return
    end
    for i, child in ipairs(Stages:GetChildren()) do
        if child:IsA("Folder") then
            for i, child in ipairs(child:GetChildren()) do
                local Aa_1 = tonumber(string.match(child.Name, "^Stage(%d+)$"))
                if Aa_1 then
                    local Ab = { index = Aa_1, id = xL(Aa_1), folder = child, basePos = xv(child) }
                    xP(Ab)
                    xG.stages[Aa_1] = Ab
                end
            end
        end
    end
    for k in pairs(xG.stages) do
        xx(xG.stages[k])
    end
    if not next(xG.stages) then
        xz("stage folders")
    end
end
local function fn1003()
    local Main = x3:FindFirstChild("Main")
    local Av = Main and Main:FindFirstChild("Lobby")
    local Au_1 = Av
    if Av then
        Av = Au_1:FindFirstChild("WinShopPlatform")
    end
    local Au_2 = Av
    if not Au_2 then
        xz("WinShopPlatform")
        return
    end
    for i, child in ipairs(Au_2:GetChildren()) do
        if child:IsA("Model") then
            for i, descendant in ipairs(child:GetDescendants()) do
                local Au_3 = descendant:IsA("BasePart") and descendant:GetAttribute("GunId")
                local Av_1 = Au_3 or nil
                if Av_1 then
                    local insert = table.insert
                    local pads = xG.pads
                    local Ax = tonumber(descendant:GetAttribute("PriceMedals")) or 0
                    insert(pads, { gunId = Av_1, price = Ax, part = descendant })
                end
            end
        end
    end
    table.sort(xG.pads, function(cb, cc)
        return cb.price > cc.price
    end)
    if #xG.pads == 0 then
        xz("gun pads")
    end
end
local function fn1009(gZ)
    local Et = xX()
    local Eu_1 = gZ.pad and gZ.pad.Parent and { gZ.pad }
    if not Eu_1 then
        Eu_1 = gZ.pads or {}
    end
    local Ev_2 = Eu_1
    for i, v in ipairs(Ev_2) do
        if v.Parent then
            State.FarmStatus = "Claiming win pad"
            ya(v)
            local Eu_2 = os.clock() + 2
            while os.clock() < Eu_2 do
                if xX() > Et then
                    gZ.pad = v
                    State.FarmStatus = string.format("Claimed %s medals", xw(xX() - Et))
                    return true
                end
                task.wait(0.2)
            end
        end
    end
    gZ.pad = nil
    return false
end
local function fn1015()
    if #xG.pads == 0 then
        State.GunStatus = "No gun pads found"
        return
    end
    local Ft = xJ()
    if not Ft or Ft.Health <= 0 then
        State.GunStatus = "Waiting for respawn"
        return
    end
    local Ft_1 = w4()
    if not Ft_1 then
        local Fu_1 = xb()
        local Fv = Fu_1 and xj("EquippedGunId") ~= Fu_1.gunId
        if Fv then
            local Fz = if not xy.Acquire("Guns") then 1 else 0
            if Fz == 1 then
                State.GunStatus = "Waiting for " .. tostring(xy.holder)
                return
            end
            wS.Release()
            State.GunStatus = "Equipping " .. Fu_1.gunId
            ya(Fu_1.part)
            xy.Release("Guns")
            return
        end
        State.GunStatus = string.format("Owned best - %s medals", xw(xX()))
        return
    end
    if not xy.Acquire("Guns") then
        State.GunStatus = "Waiting for " .. tostring(xy.holder)
        return
    end
    wS.Release()
    State.GunStatus = string.format("Buying %s for %s medals", Ft_1.gunId, xw(Ft_1.price))
    ya(Ft_1.part)
    task.wait(1)
    xy.Release("Guns")
    if xH("OwnedGuns")[Ft_1.gunId] then
        xg[Ft_1.gunId] = nil
        State.GunStatus = "Bought " .. Ft_1.gunId
        return
    end
    xg[Ft_1.gunId] = { at = os.clock(), balance = xX() }
    State.GunStatus = string.format("%s refused at %s medals, waiting for more", Ft_1.gunId, xw(xX()))
end
local function fn1020(eN)
    yb.target = nil
    yb.point = eN
    yb.active = true
    yb.Bind()
end
local function fn1027(aL)
    local zh_1
    local zg_1
    if not aL then
        return nil
    end
    zg_1, zh_1 = pcall(require, aL)
    local zi = zg_1 and type(zh_1) == "table"
    if zi then
        return zh_1
    end
    return nil
end
local function fn1038(bf)
    return string.format("Stage%02d", bf)
end
local function fn1056(jy)
    local PlayerGui = LocalPlayer:FindFirstChild("PlayerGui")
    local Gw = PlayerGui and PlayerGui:FindFirstChild("Menu")
    local Gv_1 = Gw
    if Gw then
        Gw = Gv_1:FindFirstChild("Canva")
    end
    local Gv_2 = Gw
    if Gw then
        Gw = Gv_2:FindFirstChild("Army")
    end
    local Gv_3 = Gw
    if Gw then
        Gw = Gv_3:FindFirstChild("Main")
    end
    local Gx = Gw
    if Gw then
        Gw = Gx:FindFirstChild("Items")
    end
    local Gx_1 = Gw
    if Gw then
        Gw = Gx_1:FindFirstChild("Card_" .. jy)
    end
    return Gv_3, Gw
end
local function fn1106()
    local Fl = xH("OwnedGuns")
    for i, v in ipairs(xG.pads) do
        if Fl[v.gunId] then
            return v
        end
    end
    return nil
end
local function fn1114(c7, c8)
    local BI = yc()
    local BJ = not BI or typeof(c7) ~= "Vector3"
    if BJ then
        return false
    end
    BI.CFrame = CFrame.new(c7)
    local wait = task.wait
    local BJ_1 = c8 or 0.35
    wait(BJ_1)
    return true
end
local function fn1121()
    yb.SetProfile(yb.profile + 1)
end
local function fn1130(dN)
    local B7_1 = dN and dN.Parent and dN
    local Cc = if B7_1 then 1 else 0
    local Ca = 1286 * Cc + 3235 * (1 - Cc)
    local Cb = 3328 * Cc + 3022 * (1 - Cc)
    if not ((Ca * 2692 + Cb * 2942 + Ca * Cb) % 16777213 == 755483) then
        B7_1 = nil
    end
    yb.bounds = B7_1
end
local function fn1136(jb)
    if jb then
        xR(w0, xe)
    else
        xO(w0)
        xy.Release("Training")
        State.TrainStatus = "Idle"
    end
end
local function fn1142(gP)
    local PrivateEnemies = x3:FindFirstChild("PrivateEnemies")
    local Ek = {}
    if not PrivateEnemies then
        return Ek
    end
    for i, child in ipairs(PrivateEnemies:GetChildren()) do
        local Ej_1 = child:IsA("Model") and child:GetAttribute("StageId") == gP and child.PrimaryPart
        if Ej_1 then
            local Humanoid = child:FindFirstChildWhichIsA("Humanoid")
            if Humanoid and Humanoid.Health > 0 then
                table.insert(Ek, { model = child, humanoid = Humanoid })
            end
        end
    end
    return Ek
end
local function fn1164(dC)
    if xy.holder == nil or xy.holder == dC then
        xy.holder = dC
        return true
    end
    return false
end
local function fn1215()
    local G8 = if not xS("RebirthRequest") then 1 else 0
    if G8 == 1 then
        State.RebirthStatus = "Remote unavailable"
        return
    end
    local G2 = tonumber(xj("Level")) or 0
    local G2_1 = tonumber(xj("RebirthRequirement")) or 0
    if G2_1 > 0 and G2 < G2_1 then
        State.RebirthStatus = string.format("Level %s / %s", xw(G2), xw(G2_1))
        return
    end
    w2("RebirthRequest")
    State.RebirthStatus = string.format("Requested at level %s", xw(G2))
    task.wait(2)
end
local function fn1218(k8)
    if k8 then
        xR(x6, x8)
    else
        xO(x6)
        State.RebirthStatus = "Idle"
    end
end
local function fn1241()
    local Shared = x7:FindFirstChild("Shared")
    local A6 = Shared and Shared:FindFirstChild("Config")
    local A5_1 = A6
    if A6 then
        A6 = A5_1:FindFirstChild("EggConfig")
    end
    xG.eggConfig = w_(A6)
    local A6_1 = A5_1 and A5_1:FindFirstChild("StageBalance")
    xG.stageBalance = w_(A6_1)
    if not xG.stageBalance then
        xz("StageBalance config")
    end
    local A5_2 = not xG.eggConfig or type(xG.eggConfig.Definitions) ~= "table"
    if A5_2 then
        xz("EggConfig definitions")
        return
    end
    for k, v in pairs(xG.eggConfig.Definitions) do
        local A5_3 = type(v) == "table" and type(v.Id) == "string"
        if A5_3 then
            local insert = table.insert
            local eggs = xG.eggs
            local Id = v.Id
            local A8 = v.DisplayName or v.Id
            local A9 = tostring(A8)
            local Ba = tonumber(v.CoinPrice) or 0
            local Bb = tonumber(v.LayoutOrder) or 0
            insert(eggs, { id = Id, name = A9, price = Ba, order = Bb })
        end
    end
    table.sort(xG.eggs, function(cF, cG)
        return cF.order < cG.order
    end)
end
local function fn1242(V)
    local yN = typeof(cloneref) == "function" and typeof(V) == "Instance"
    if yN then
        return cloneref(V)
    end
    return V
end
local function fn1263(hG)
    if hG then
        xR(xh, xI)
    else
        xO(xh)
        xh.current = nil
        xh.engaged = false
        xh.anchored = nil
        xh.damageModel = nil
        wS.Stop()
        yb.Stop()
        xy.Release("Farm")
        State.FarmStatus = "Idle"
    end
end
local function fn1275(cY)
    local By = {}
    local ProgressionState = LocalPlayer:FindFirstChild("ProgressionState")
    local BA = ProgressionState and ProgressionState:FindFirstChild(cY)
    if not BA then
        return By
    end
    for i, child in ipairs(BA:GetChildren()) do
        local Bz_2 = child:IsA("BoolValue") and child.Value
        if Bz_2 then
            By[child.Name] = true
        end
    end
    return By
end
local function fn1287()
    local D3 = os.clock()
    if wS.firing and D3 - (wS.lastPress or 0) < 0.6 then
        return
    end
    if wS.firing then
        xZ(false)
    end
    wS.point = w3()
    local D9 = if xZ(true) then 1 else 0
    if D9 == 1 then
        wS.firing = true
        wS.lastPress = D3
    end
end
local function fn1302(di)
    local BS = yc()
    if not BS or not di or not di.Parent then
        return false
    end
    if w9(firetouchinterest) then
        pcall(firetouchinterest, BS, di, 0)
        task.wait(0.06)
        pcall(firetouchinterest, BS, di, 1)
    end
    return xl(di, 4)
end
local function fn1325(eE)
    if yb.target ~= eE then
        yb.target = eE
        yb.SetProfile(1)
        local CF = yc()
        local CG = eE
        if CG then
            local CH_1 = eE.PrimaryPart or eE:FindFirstChild("HumanoidRootPart")
            CG = CH_1
        end
        local CH_2 = CG
        if CF and CH_2 then
            local CG_2 = CF.Position - CH_2.Position
            yb.angle = math.atan2(CG_2.Z, CG_2.X)
        end
    end
    yb.point = nil
    yb.active = true
    yb.Bind()
end
local function fn1425()
    xO(xh)
    xO(w7)
    xO(w0)
    xO(wV)
    xO(wQ)
    xO(x6)
    xO(x2)
    wS.Stop()
    xy.holder = nil
end
local function fn1439(hP)
    local E7 = tonumber(string.match(tostring(hP), "(%d+)"))
    if E7 and E7 >= 1 and E7 <= xM then
        xh.stage = E7
        local E8_1 = xG.stages[E7]
        if E8_1 then
            xx(E8_1)
        end
    end
end
local function fn1452()
    return LocalPlayer.Character
end
wQ = nil
wR = nil
wS = nil
LocalPlayer = nil
wU = nil
wV = nil
wW = nil
wZ = nil
w_ = nil
w0 = nil
w2 = nil
w3 = nil
w4 = nil
w5 = nil
w6 = nil
w7 = nil
w8 = nil
w9 = nil
xa = nil
xb = nil
xe = nil
xf = nil
xg = nil
xh = nil
xj = nil
CoreGui = nil
xl = nil
connection = nil
xo = nil
xp = nil
xs = nil
xt = nil
xv = nil
xw = nil
xx = nil
xy = nil
xz = nil
xA = nil
xB = nil
local Players, wX, wY, Lighting, TeleportService, xd, xi, xn, GuiService, xr, HttpService
xC = nil
xD = nil
xF = nil
xG = nil
xH = nil
xI = nil
xJ = nil
xL = nil
xM = nil
xO = nil
xP = nil
xR = nil
xS = nil
xT = nil
xU = nil
State = nil
xW = nil
xX = nil
xY = nil
xZ = nil
RunService = nil
x0 = nil
x1 = nil
x2 = nil
x3 = nil
x4 = nil
x5 = nil
x6 = nil
x7 = nil
x8 = nil
ya = nil
yb = nil
yc = nil
local VirtualInputManager, VirtualUser, xN, UserInputService
local yp = if not game:IsLoaded() then 1 else 0
if yp == 1 then
    game.Loaded:Wait()
end
Players, RunService, UserInputService, VirtualUser, VirtualInputManager, HttpService, GuiService, CoreGui, TeleportService, Lighting, wX, LocalPlayer, x4 = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
RunService = game:GetService("RunService")
UserInputService = game:GetService("UserInputService")
VirtualUser = game:GetService("VirtualUser")
VirtualInputManager = game:GetService("VirtualInputManager")
HttpService = game:GetService("HttpService")
GuiService = game:GetService("GuiService")
CoreGui = game:GetService("CoreGui")
TeleportService = game:GetService("TeleportService")
Lighting = game:GetService("Lighting")
wX = game:GetService("Workspace")
LocalPlayer = Players.LocalPlayer
local x9 = "OuroborosDmgFps"
x4 = fn835
if getgenv then
    getgenv().gethui = x4
end
xC, x7, x3, State, xM, xF, xG, xy, wU, yb, wS, xh, w7, w0, wV, wQ, x6, x2, xg, xY, wY, xt, w9, wW, xw, wZ, yc, xJ, xj, xX, xz, w_, xS, w2, xs, xL, xv, xP, xx, x0, xA, xf, xa, xH, x1, xl, ya, xo, xi, xn, xd, w3, xZ, xR, xO, xB, xU, xI, w4, xb, xW, xN, w8, xe, xr, wR, xp, w6, xT, xD, x5, x8 = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
pcall(fn935)
local function yd(u)
    local yC
    local yD
    local yB
    yB = nil
    yC = nil
    yD = nil
    local yE = u ~= ""
    local yF = type(u) == "string" and yE
    assert(yF, "A namespace is required")
    assert(type(getgenv) == "function", "getgenv is unavailable")
    yC = getgenv()
    assert(type(yC) == "table", "getgenv did not return a table")
    local yE_1 = yC[u]
    if yE_1 ~= nil then
        local yF_1 = type(yE_1) == "table" and type(yE_1.Unload) == "function"
        assert(yF_1, "Namespace is occupied")
        yE_1.Unload()
        assert(yC[u] == nil, "Previous instance did not release its namespace")
    end
    yD = {}
    yB = { State = {}, Unloaded = false }
    yB.Track = function(A)
        assert(type(A) == "function", "Cleanup must be callable")
        if yB.Unloaded then
            A()
        else
            table.insert(yD, A)
        end
        return A
    end
    yB.Unload = function()
        local yu_1
        local yt_1
        if yB.Unloaded then
            return
        end
        yB.Unloaded = true
        local yr = {}
        local yy = #yD
        local yx = -1
        while yy >= 1 do
            local yz = yy
            local ys_1 = table.remove(yD, yz)
            yt_1, yu_1 = pcall(ys_1)
            if not yt_1 then
                table.insert(yr, tostring(yu_1))
            end
            yy += yx
        end
        table.clear(yB.State)
        if #yr > 0 then
            error("Cleanup incomplete: " .. table.concat(yr, "; "), 0)
        end
        if yC[u] == yB then
            yC[u] = nil
        end
    end
    yC[u] = yB
    return yB
end
wY = function(N, O)
    local yL = type(N) == "table" and type(N.Track) == "function"
    assert(yL, "FeatureAPI required")
    local yL_1 = type(O) == "table" and type(O.OnUnload) == "function"
    assert(yL_1, "UI library required")
    assert(type(O.Unload) == "function", "UI unload required")
    N.Track(function()
        if not O.Unloaded then
            O:Unload()
        end
    end)
    O:OnUnload(function()
        N.Unload()
    end)
end
xC = yd(x9)
if (not x3 or x3 or (x3 or false) or (false or xi or (false or not x3)) or (not x3 and false or x3 and xR) and (xi and xR or xR and xR)) and ((xR and x3 or (xR or xM)) and (xR or (x3 or xR)) and ((xR or xM) and (xM or x3) or not x3 and x3 and (x3 and xi))) or not ((not x3 or x3 or (x3 or false) or (false or xi or (false or not x3)) or (not x3 and false or x3 and xR) and (xi and xR or xR and xR)) and ((xR and x3 or (xR or xM)) and (xR or (x3 or xR)) and ((xR or xM) and (xM or x3) or not x3 and x3 and (x3 and xi)))) then
    xt = fn1242
    w9 = fn447
    wW = fn247
    x7 = xt(ReplicatedStorage)
    x3 = xt(wX)
else
    wX = fn1242
    x7 = fn447
    w9 = fn247
    wX(wW)
    xt = wX(x3)
end
State = xC.State
State.FarmStatus = "Idle"
State.GunStatus = "Idle"
State.TrainStatus = "Idle"
State.BuddyStatus = "Idle"
State.AllyStatus = "Idle"
State.RebirthStatus = "Idle"
State.RewardStatus = "Idle"
xM = 30
xF = "Best Unlocked"
xw = fn664
wZ = fn1452
yc = fn389
xJ = fn152
xj = function(aw)
    local y5_1
    local y4_1
    y4_1, y5_1 = pcall(function()
        return LocalPlayer:GetAttribute(aw)
    end)
    if y4_1 then
        return y5_1
    end
    return nil
end
xX = fn379
xG = {
    ready = false,
    remotes = nil,
    stageBalance = nil,
    eggConfig = nil,
    pads = {},
    booths = {},
    stages = {},
    eggs = {},
    missing = {}
}
xz = fn790
w_ = fn1027
xS = fn775
w2 = function(aX, ...)
    local zr
    local zq
    zq = nil
    zr = nil
    zr = xS(aX)
    local zs = not zr or not zr:IsA("RemoteEvent")
    if zs then
        return false
    end
    zq = table.pack(...)
    local zs_1 = pcall(function()
        zr:FireServer(table.unpack(zq, 1, zq.n))
    end)
    return zs_1
end
xs = function(a5, ...)
    local zu
    local zv
    zu = nil
    zv = nil
    local zx_1
    zv = xS(a5)
    local zw = not zv or not zv:IsA("RemoteFunction")
    local zw_1
    if zw then
        return false, nil
    end
    zu = table.pack(...)
    zw_1, zx_1 = pcall(function()
        return zv:InvokeServer(table.unpack(zu, 1, zu.n))
    end)
    if zw_1 then
        return true, zx_1
    end
    return false, nil
end
xL = fn1038
xv = function(bh)
    local zA_1
    for i, child in ipairs(bh:GetChildren()) do
        local zI = child
        local zz = zI:IsA("Model") and string.find(zI.Name, "Base", 1, true)
        local zz_1
        if zz then
            zz_1, zA_1 = pcall(function()
                return zI:GetPivot().Position
            end)
            if zz_1 and zA_1 then
                return zA_1
            end
        end
    end
    for i, child in ipairs(bh:GetChildren()) do
        if child:IsA("BasePart") then
            return child.Position
        end
    end
    return nil
end
xP = fn874
xx = fn652
x0 = fn998
xA = fn1003
xf = fn946
xa = fn1241
fn62()
xH = fn1275
x1 = fn1114
xl = fn211
ya = fn1302
xo = function(dq)
    local BW_1
    local BV = not dq or not dq.Parent or not w9(getconnections)
    local BV_1
    if BV then
        return false
    end
    BV_1, BW_1 = pcall(getconnections, dq.Activated)
    local BX = not BV_1 or type(BW_1) ~= "table" or #BW_1 == 0
    if BX then
        return false
    end
    local BV_2 = false
    for i, v in ipairs(BW_1) do
        local B3 = v
        if pcall(function()
            B3:Fire(Enum.UserInputType.MouseButton1, 1)
        end) then
            BV_2 = true
        end
    end
    return BV_2
end
xy = { holder = nil }
xy.Acquire = fn1164
xy.Release = fn138
wU = { { radius = 18, height = 13 }, { radius = 14, height = 6 }, { radius = 10, height = 2 } }
yb = {
    active = false,
    bound = false,
    target = nil,
    point = nil,
    angle = 0,
    profile = 1,
    radius = wU[1].radius,
    height = wU[1].height,
    spin = 1.4,
    travel = 240,
    bounds = nil
}
yb.SetProfile = fn688
yb.NextProfile = fn1121
yb.SetBounds = fn1130
xi = function(dR)
    local Cd
    Cd = nil
    local bounds = yb.bounds
    if not bounds or not bounds.Parent then
        return dR
    end
    Cd = 2.5
    local Cf_1 = bounds.CFrame:PointToObjectSpace(dR)
    local Cg = bounds.Size * 0.5
    local function Ch(dZ, d_)
        d_ = math.max(d_ - Cd, 0)
        return math.clamp(dZ, -d_, d_)
    end
    return bounds.CFrame:PointToWorldSpace(Vector3.new(Ch(Cf_1.X, Cg.X), Ch(Cf_1.Y, Cg.Y), Ch(Cf_1.Z, Cg.Z)))
end
xn = fn390
yb.Step = function(d7)
    local Cr
    local Cp
    local Cq
    Cp = nil
    Cq = nil
    Cr = nil
    local Ct_1
    local Cs = xy.holder and xy.holder ~= "Farm"
    local Cs_1
    if Cs then
        return
    end
    Cp = yc()
    if not Cp then
        return
    end
    Ct_1, Cs_1 = xn()
    if not Ct_1 then
        return
    end
    local Cu = Ct_1
    if Cs_1 then
        yb.angle = (yb.angle + yb.spin * d7) % (math.pi * 2)
        Cu = Ct_1 + Vector3.new(math.cos(yb.angle) * yb.radius, yb.height, math.sin(yb.angle) * yb.radius)
    end
    local Cu_1 = xi(Cu)
    local Position = Cp.Position
    local Cv = Cu_1 - Position
    local Magnitude = Cv.Magnitude
    Cr = Cu_1
    if Magnitude > 0.05 then
        Cr = Position + Cv.Unit * math.min(Magnitude, yb.travel * d7)
    end
    Cq = Vector3.new(Ct_1.X, Cr.Y, Ct_1.Z)
    if (Cq - Cr).Magnitude < 0.1 then
        Cq = Cr + Cp.CFrame.LookVector
    end
    pcall(function()
        Cp.AssemblyLinearVelocity = Vector3.zero
        Cp.AssemblyAngularVelocity = Vector3.zero
        Cp.CFrame = CFrame.lookAt(Cr, Cq)
    end)
end
yb.Bind = fn44
yb.Unbind = fn625
yb.Follow = fn1325
yb.Hover = fn1020
yb.Stop = function()
    yb.active = false
    yb.target = nil
    yb.point = nil
    yb.Unbind()
    local CJ = xJ()
    if CJ then
        pcall(function()
            CJ:ChangeState(Enum.HumanoidStateType.GettingUp)
        end)
    end
end
xC.Track(fn621)
wS = { firing = false, target = nil, bound = false }
wS.Bind = fn66
wS.Unbind = fn757
xd = function()
    local Dc
    local De
    local Dd
    Dc = nil
    Dd = nil
    De = nil
    local Dg_1
    local Df_1
    Dc = {}
    Df_1, Dg_1 = pcall(function()
        return x4():GetChildren()
    end)
    if not Df_1 then
        return Dc
    end
    local CurrentCamera = x3.CurrentCamera
    local Df_3 = CurrentCamera and CurrentCamera.ViewportSize
    local Dl = if Df_3 then 1 else 0
    local Dj = 246 * Dl + 1971 * (1 - Dl)
    local Dk = 988 * Dl + 2997 * (1 - Dl)
    if not ((Dj * 1463 + Dk * 1156 + Dj * Dk) % 16777213 == 1745074) then
        Df_3 = Vector2.new(1920, 1080)
    end
    local Dh_1 = Df_3
    De = Dh_1.X * Dh_1.Y * 0.7
    Dd = function(ft, fu)
        for i, child in ipairs(ft:GetChildren()) do
            local C0 = child:IsA("GuiObject") and child.Visible
            if C0 then
                if child.AbsoluteSize.X > 40 and child.AbsoluteSize.Y > 40 and child.AbsoluteSize.X * child.AbsoluteSize.Y < De then
                    table.insert(Dc, { position = child.AbsolutePosition, size = child.AbsoluteSize })
                elseif fu > 0 then
                    Dd(child, fu - 1)
                end
            end
        end
    end
    for i, v in ipairs(Dg_1) do
        local Df_4 = v:IsA("ScreenGui") and v.Enabled and v.Name ~= "RobloxGui"
        if Df_4 then
            Dd(v, 2)
        end
    end
    return Dc
end
w3 = function()
    local Dt
    local Dy_1
    local Dx_3
    local CurrentCamera = x3.CurrentCamera
    if not CurrentCamera then
        return nil
    end
    local ViewportSize = CurrentCamera.ViewportSize
    local Du_1 = {
        Vector2.new(ViewportSize.X * 0.5, ViewportSize.Y * 0.5),
        Vector2.new(ViewportSize.X * 0.06, ViewportSize.Y * 0.5),
        Vector2.new(ViewportSize.X * 0.94, ViewportSize.Y * 0.5),
        Vector2.new(ViewportSize.X * 0.5, ViewportSize.Y * 0.94),
        Vector2.new(ViewportSize.X * 0.5, ViewportSize.Y * 0.06)
    }
    local DD = 0
    while DD <= 4 do
        local Dw_1 = 0.5 + DD * 0.08
        table.insert(Du_1, Vector2.new(ViewportSize.X * Dw_1, ViewportSize.Y * 0.5))
        table.insert(Du_1, Vector2.new(ViewportSize.X * (1 - Dw_1), ViewportSize.Y * 0.5))
        table.insert(Du_1, Vector2.new(ViewportSize.X * 0.5, ViewportSize.Y * Dw_1))
        DD += 1
    end
    local Dw_2 = xd()
    local PlayerGui = LocalPlayer:FindFirstChild("PlayerGui")
    Dt = 0
    pcall(function()
        Dt = GuiService:GetGuiInset().Y
    end)
    for i, v in ipairs(Du_1) do
        local DL = v
        local Dv_1 = false
        for i, v in ipairs(Dw_2) do
            if DL.X >= v.position.X - 8 and DL.X <= v.position.X + v.size.X + 8 and DL.Y >= v.position.Y - 8 and DL.Y <= v.position.Y + v.size.Y + 8 then
                Dv_1 = true
                break
            end
        end
        local Dx_2 = not Dv_1
        if Dx_2 ~= false then
            Dx_2 = PlayerGui
        end
        if Dx_2 then
            Dx_3, Dy_1 = pcall(function()
                return PlayerGui:GetGuiObjectsAtPosition(DL.X, DL.Y - Dt)
            end)
            local Dz = Dx_3 and type(Dy_1) == "table"
            if Dz then
                for i, v in ipairs(Dy_1) do
                    local Dx_4 = v:IsA("GuiButton") or v.Active
                    if Dx_4 then
                        Dv_1 = true
                        break
                    end
                end
            end
        end
        if not Dv_1 then
            return DL
        end
    end
    return Du_1[1]
end
xZ = function(ga)
    local DY
    local DZ = wS.point or w3()
    DY = DZ
    if not DY then
        return false
    end
    return (pcall(function()
        VirtualInputManager:SendMouseButtonEvent(DY.X, DY.Y, 0, ga, game, 0)
    end))
end
wS.Hold = fn1287
wS.Release = fn186
wS.Stop = fn45
xC.Track(fn921)
xh = { interval = 0.2, stage = 1 }
w7 = { interval = 3 }
w0 = { interval = 1, booth = xF }
wV = { interval = 6, egg = nil }
wQ = { interval = 15 }
x6 = { interval = 5 }
x2 = { interval = 20 }
xR = function(gA, gB)
    local generation
    local Ef = gA.generation or 0
    gA.generation = Ef + 1
    gA.stopped = false
    generation = gA.generation
    task.spawn(function()
        local Ec_1
        while true do
            local Eb = wW() and not gA.stopped and gA.generation == generation
            local Eb_1
            if Eb then
                Eb_1, Ec_1 = pcall(gB)
                if not Eb_1 then
                    warn("[Ouroboros] loop error: " .. tostring(Ec_1))
                end
                local Eb_2 = not wW() or gA.stopped or gA.generation ~= generation
                if Eb_2 then
                    break
                end
                task.wait(gA.interval)
                continue
            end
            break
        end
    end)
end
xO = fn865
xB = fn1142
xU = fn1009
xI = fn918
xh.SetEnabled = fn1263
xh.SetStage = fn1439
xg = {}
w4 = fn899
xb = fn1106
xW = fn1015
w7.SetEnabled = fn249
xN = fn582
w8 = fn769
xe = fn953
w0.SetEnabled = fn1136
w0.SetBooth = fn224
xr = fn292
wR = fn743
xp = fn1056
w6 = fn959
xT = function(jT)
    if jT then
        local Top = jT:FindFirstChild("Top")
        local GH_1 = Top and Top:FindFirstChild("Exit")
        local GG_2 = GH_1
        if GH_1 then
            GH_1 = GG_2:FindFirstChild("Button")
        end
        local GG_3 = GH_1
        if GH_1 then
            GH_1 = xo(GG_3)
        end
        if GH_1 then
            task.wait(0.4)
        end
    end
    local PlayerGui = LocalPlayer:FindFirstChild("PlayerGui")
    local GH_2 = PlayerGui and PlayerGui:FindFirstChild("Menu")
    local GF = GH_2
    if GF and GF.Enabled then
        pcall(function()
            GF.Enabled = false
        end)
    end
end
if ((not xf or x8) and (not x2 or xC) or (xC and not x2 or x8 and x8)) and not ((not xf or x8) and (not x2 or xC) or (xC and not x2 or x8 and x8)) then
    x5 = fn100
    xD.SetEnabled = fn794
    xD.SetEgg = fn395
    wV = fn796
else
    xD = fn100
    wV.SetEnabled = fn794
    wV.SetEgg = fn395
    x5 = fn796
end
wQ.SetEnabled = fn148
x8 = fn1215
x6.SetEnabled = fn1218
xY = { state = nil }
local yj = xS("FreeRewardState")
local yi = yj and yj:IsA("RemoteEvent")
if yi then
    connection = nil
    yd = 5
    repeat
        if (yd * 1 + 0) % 2 + 1 <= 1 then
            local ye_2 = {
                "vvlq",
                "bsw",
                "vwgdsors",
                "udgumpxlencw",
                "mjzziilmboiq",
                "pstgns",
                "wlc",
                "fpshq",
                "cjrpxxu",
                "mhhe"
            }
            if ye_2[(yd * 67 + 80) % 10 + 1] <= ye_2[(yd * 67 + 80) % 10 + 1] then
                xC.Track(fn301)
            else
                xC.Track(fn301)
            end
            yd = (yd + 7) % 8
        else
            if (not yd or connection) and (not yd or not yd) and (not connection and not yd and (not connection and not connection)) and (not connection and connection and (not yd or not connection) and ((not connection or not yd) and (not connection or connection))) or ((yd or not yd) and (not connection and not yd) or (not yd or not yd or not yd and not yd) or (not connection and yd or (connection or not connection)) and (yd and not yd and (not yd and not connection))) or not ((not yd or connection) and (not yd or not yd) and (not connection and not yd and (not connection and not connection)) and (not connection and connection and (not yd or not connection) and ((not connection or not yd) and (not connection or connection))) or ((yd or not yd) and (not connection and not yd) or (not yd or not yd or not yd and not yd) or (not connection and yd or (connection or not connection)) and (yd and not yd and (not yd and not connection)))) then
                connection = yj.OnClientEvent:Connect(onOnClientEvent)
            else
                yj = connection.OnClientEvent:Connect(onOnClientEvent)
            end
            yd = (yd + 3) % 8
        end
    until (yd * 5 + 3) % 8 == 6
end
w5 = nil
w5 = fn978
x2.SetEnabled = fn30
xC.Track(fn1425)
local function yf()
    local Mj
    local Mk
    Mj = nil
    Mk = nil
    local Options, SaveManager, Mm, Mn, Library, Toggles, Mr, ThemeManager, Mt
    Mn = "https://rscripts.net/@Ouroboros"
    Mr = "https://ouroboros-hub-rbx.web.app/"
    Mm = "+1 DMG FPS"
    Library = __BY_Library
    ThemeManager = __BY_ThemeManager
    SaveManager = __BY_SaveManager
    Toggles = Library.Toggles
    Options = Library.Options
    wY(xC, Library)
    Mk = function(l2, l3)
        local Hp = w9(setclipboard) and setclipboard
        local Hq = Hp
        if not Hq then
            local Hp_1 = w9(toclipboard) and toclipboard
            Hq = Hp_1 or nil
        end
        local Hp_2 = Hq
        if not Hp_2 then
            Library:Notify("剪贴板不可用")
            return
        end
        local Hq_1 = pcall(Hp_2, l2)
        if Hq_1 then
            Library:Notify(l3)
        else
            Library:Notify("复制失败")
        end
    end
    local Window = Library:CreateWindow({
        Title = "Ouroboros",
        Font = Enum.Font.BuilderSans,
        Footer = { { Text = Mj, Copyable = true }, "|", Mm, "|", "v0.4" },
        Icon = 78539693571783,
        NotifySide = "Right",
        ShowCustomCursor = false,
        CornerRadius = 0,
        SidebarCompacted = true,
        TabSwipeFrom = "bottom",
        Animations = { TabSwitch = true }
    })
    Window:SetGlow(false)
    Mt = {
        Info = Window:AddTab("信息", "info"),
        Main = Window:AddTab("主页", "gamepad-2"),
        Player = Window:AddTab("玩家", "person-standing"),
        Settings = Window:AddTab("设置", "settings")
    }
    local function Mv_1()
        local HR
        HR = nil
        local Label2, Label7, Label5, Label11, Label6, Label4, Label, Label8, Label3, Label9, Label10
        local HS = {}
        local HZ = 1
        local HX = xM
        while HZ <= HX do
            local H_ = HZ
            local HT_1 = xG.stages[H_]
            local H3 = if HT_1 then 1 else 0
            local H1 = 720 * H3 + 2332 * (1 - H3)
            local H2 = 840 * H3 + 1531 * (1 - H3)
            if not ((H1 * 1277 + H2 * 3816 + H1 * H2) % 16777213 == 4729680) then
                local HU_1 = xG.stageBalance and xG.stageBalance[xL(H_)]
                HT_1 = HU_1
            end
            if HT_1 then
                local HU_2 = nil
                if xG.stageBalance then
                    local HT_2 = xG.stageBalance[xL(H_)]
                    local HV_1 = type(HT_2) == "table" and tonumber(HT_2.RequiredPower)
                    HU_2 = HV_1 or nil
                end
                if HU_2 then
                    table.insert(HS, string.format("Stage %d  (power %s)", H_, xw(HU_2)))
                else
                    table.insert(HS, "Stage " .. tostring(H_))
                end
            end
            HZ += 1
        end
        if #HS == 0 then
            table.insert(HS, "Stage 1")
        end
        local HT_4 = xN()
        local HU_3 = xr()
        if #HU_3 == 0 then
            table.insert(HU_3, "Basic Capsule")
        end
        local CombatGroup = Mt.Main:AddLeftGroupbox("战斗", "swords")
        Label11 = CombatGroup:AddLabel(State.FarmStatus, true)
        CombatGroup:AddToggle("AutoFarmStage", {
            Text = "自动刷关卡",
            Default = false,
            Tooltip = "战斗  敌人的  已选关卡和收集  关卡奖牌垫之后每个清除.",
            Callback = function(mJ)
                xh.SetEnabled(mJ)
            end
        })
        CombatGroup:AddDropdown("FarmStage", {
            Text = "关卡",
            Values = HS,
            Default = HS[1],
            Multi = false,
            AllowNull = false,
            Tooltip = "哪个关卡  刷战斗. 更高关卡需要远更多伤害.",
            Callback = function(mN)
                xh.SetStage(mN)
            end
        })
        Label10 = CombatGroup:AddLabel(State.TrainStatus, true)
        CombatGroup:AddToggle("AutoTrain", {
            Text = "自动训练",
            Default = false,
            Tooltip = "站立在  AFK 射击摊位所以伤害保留攀升.",
            Callback = function(mQ)
                w0.SetEnabled(mQ)
            end
        })
        CombatGroup:AddDropdown("TrainBooth", {
            Text = "训练摊位",
            Values = HT_4,
            Default = HT_4[1],
            Multi = false,
            AllowNull = false,
            Tooltip = "最佳已解锁拾取  最强摊位你实际上拥有.",
            Callback = function(mU)
                w0.SetBooth(mU)
            end
        })
        local ShopAndBuddiesGroup = Mt.Main:AddRightGroupbox("商店和伙伴", "shopping-bag")
        Label9 = ShopAndBuddiesGroup:AddLabel(State.GunStatus, true)
        ShopAndBuddiesGroup:AddToggle("AutoBuyGun", {
            Text = "自动购买最佳买得起枪",
            Default = false,
            Tooltip = "行走  武器垫, 购买  最多昂贵枪你的奖牌覆盖, 则保留它已装备.",
            Callback = function(mY)
                w7.SetEnabled(mY)
            end
        })
        ShopAndBuddiesGroup:AddDivider()
        Label8 = ShopAndBuddiesGroup:AddLabel(State.BuddyStatus, true)
        ShopAndBuddiesGroup:AddToggle("AutoBuyBuddy", {
            Text = "自动购买伙伴",
            Default = false,
            Tooltip = "打开  伙伴胶囊商店和购买  已选胶囊每当奖牌允许.",
            Callback = function(m2)
                wV.SetEnabled(m2)
            end
        })
        ShopAndBuddiesGroup:AddDropdown("BuddyEgg", {
            Text = "胶囊",
            Values = HU_3,
            Default = HU_3[1],
            Multi = false,
            AllowNull = false,
            Tooltip = "哪个伙伴胶囊  自动买家花费奖牌开启.",
            Callback = function(m6)
                wV.SetEgg(m6)
            end
        })
        Label7 = ShopAndBuddiesGroup:AddLabel(State.AllyStatus, true)
        ShopAndBuddiesGroup:AddToggle("AutoEquipBestBuddy", {
            Text = "自动装备最佳伙伴",
            Default = false,
            Tooltip = "询问  服务器到填充你的伙伴槽位与  最强伙伴你拥有.",
            Callback = function(m9)
                wQ.SetEnabled(m9)
            end
        })
        local ProgressionGroup = Mt.Main:AddLeftGroupbox("进度", "trending-up")
        Label6 = ProgressionGroup:AddLabel(State.RebirthStatus, true)
        ProgressionGroup:AddToggle("AutoRebirth", {
            Text = "自动重生",
            Default = false,
            Tooltip = "重生作为很快作为你的等级满足  要求.",
            Callback = function(nf)
                x6.SetEnabled(nf)
            end
        })
        Label5 = ProgressionGroup:AddLabel(State.RewardStatus, true)
        ProgressionGroup:AddToggle("AutoClaimRewards", {
            Text = "自动领取奖励",
            Default = false,
            Tooltip = "领取  免费游玩时长奖励和  返回训练金库一次他们是就绪.",
            Callback = function(nk)
                x2.SetEnabled(nk)
            end
        })
        local StatsGroup = Mt.Main:AddRightGroupbox("属性", "activity")
        Label4 = StatsGroup:AddLabel("伤害: 0", true)
        Label3 = StatsGroup:AddLabel("奖牌: 0", true)
        Label2 = StatsGroup:AddLabel("等级: 0", true)
        Label = StatsGroup:AddLabel("枪: 无", true)
        HR = task.spawn(function()
            while true do
                task.wait(0.4)
                if Library.Unloaded then
                    break
                end
                pcall(function()
                    Label11:SetText(State.FarmStatus)
                    Label10:SetText(State.TrainStatus)
                    Label9:SetText(State.GunStatus)
                    Label8:SetText(State.BuddyStatus)
                    Label7:SetText(State.AllyStatus)
                    Label6:SetText(State.RebirthStatus)
                    Label5:SetText(State.RewardStatus)
                    local Hw = xj("Damage") or 0
                    Label4:SetText("伤害: " .. xw(Hw))
                    Label3:SetText("奖牌: " .. xw(xX()))
                    local format = string.format
                    local Hx = xj("Level") or 0
                    local Hy = xw(Hx)
                    local Hz = (xj("RebirthRequirement"))
                    local HD = if Hz then 1 else 0
                    local HB = 812 * HD + 2571 * (1 - HD)
                    local HC = 633 * HD + 1396 * (1 - HD)
                    if not ((HB * 1795 + HC * 985 + HB * HC) % 16777213 == 2595041) then
                        Hz = 0
                    end
                    Label2:SetText(format("等级: %s  (重生在 %s)", Hy, xw(Hz)))
                    local Hw_2 = xj("EquippedGunId") or "none"
                    Label:SetText("枪: " .. tostring(Hw_2))
                end)
            end
        end)
        xC.Track(function()
            if coroutine.status(HR) ~= "dead" then
                task.cancel(HR)
            end
        end)
    end
    Mv_1()
    local function Mu_1()
        local Iv
        local Im
        local Ip
        local Io
        Im = nil
        Io = nil
        Ip = nil
        Iv = nil
        local Ij, Ik, Label, In, Iq, Ir, Is, Label2, Label3
        Ip = function(nW)
            return (tostring(nW):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"):gsub("'", "&apos;"))
        end
        Io = function(nY, nZ)
            return string.format('<font color="%s">%s</font>', nZ, Ip(nY))
        end
        Is = function(n1, n2, n3)
            return string.format("<b>%s</b> %s %s", n1, Io("-", "#5a6070"), Io(n2, n3))
        end
        Iq = "#7fd47f"
        local Iw = "#6ec1ff"
        local Ix = "#8b93a3"
        Ik = "#e8a34d"
        local missing = xG.missing
        local Iz = #missing == 0 and "ready"
        local IA = Iz or "limited: " .. table.concat(missing, ", ")
        In = "Unknown"
        pcall(function()
            local H5_1
            local H4_1
            if w9(identifyexecutor) then
                H5_1, H4_1 = identifyexecutor()
                local H6 = H5_1 ~= ""
                local H7 = type(H5_1) == "string" and H6
                if H7 then
                    local H6_1 = type(H4_1) == "string" and H4_1 ~= "" and H5_1 .. " " .. H4_1
                    In = H6_1 or H5_1
                end
            end
        end)
        Iv = os.clock()
        Ir = function()
            local Ic = math.floor(os.clock() - Iv)
            if Ic < 60 then
                return Ic .. "s"
            elseif Ic < 3600 then
                return string.format("%dm %ds", Ic // 60, Ic % 60)
            else
                return string.format("%dh %dm", Ic // 3600, Ic % 3600 // 60)
            end
        end
        local UserGroup = Mt.Info:AddLeftGroupbox("用户", "circle-user")
        UserGroup:AddPlayerInfo("InfoUserCard", { Player = LocalPlayer, Title = "用户", HeaderIcon = "user", Collapsible = false })
        UserGroup:AddLabel(Is("用户", LocalPlayer.DisplayName .. " @" .. LocalPlayer.Name, Iq), true)
        UserGroup:AddLabel(Is("用户ID", tostring(LocalPlayer.UserId), Iw), true)
        UserGroup:AddLabel(Is("执行器", In .. "  " .. IA, Iq), true)
        UserGroup:AddDivider()
        Label3 = UserGroup:AddLabel(Is("会话", Ir(), Ik), true)
        UserGroup:AddDivider()
        UserGroup:AddButton({
            Text = "复制用户名",
            Func = function()
                Mk(LocalPlayer.Name, "Copied username")
            end
        })
        UserGroup:AddButton({
            Text = "复制资料链接",
            Func = function()
                Mk("https://www.roblox.com/users/" .. tostring(LocalPlayer.UserId) .. "/profile", "Copied profile link")
            end
        })
        local SessionGroup = Mt.Info:AddRightGroupbox("会话", "signal")
        SessionGroup:AddLabel(Is("游戏", Mm, Iw), true)
        Label2 = SessionGroup:AddLabel(Is("玩家", "0/0", Iq), true)
        Ij = tostring(game.JobId)
        local Iw_1 = #Ij > 18 and string.sub(Ij, 1, 18) .. "..."
        local Iz_2 = Iw_1 or Ij
        SessionGroup:AddLabel(Is("Job", Iz_2, Ix), true)
        Label = SessionGroup:AddLabel(Is("Ping", "0 毫秒", Ik), true)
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
                Mk(Ij, "Copied Job ID")
            end
        })
        Im = task.spawn(function()
            local If_1
            local Ie_1
            while true do
                task.wait(1)
                if Library.Unloaded then
                    break
                end
                Label3:SetText(Is("会话", Ir(), Ik))
                Label2:SetText(Is("玩家", #Players:GetPlayers() .. "/" .. tostring(Players.MaxPlayers), Iq))
                Ie_1, If_1 = pcall(function()
                    return math.floor(game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue())
                end)
                local Ie_2 = Ie_1 and If_1 .. " ms" or "n/a"
                Label:SetText(Is("Ping", Ie_2, Ik))
            end
        end)
        xC.Track(function()
            if coroutine.status(Im) ~= "dead" then
                task.cancel(Im)
            end
        end)
    end
    Mu_1()
    local function Mu_2()
        local pi
        local pl
        local pj
        local pk
        local MovementGroup = Mt.Player:AddLeftGroupbox("移动", "footprints")
        MovementGroup:AddToggle("WalkSpeedEnabled", { Text = "移速", Default = false })
        MovementGroup:AddSlider("WalkSpeed", { Text = "移速数值", Default = 32, Min = 16, Max = 250, Rounding = 0 })
        MovementGroup:AddToggle("InfJump", { Text = "无限跳", Default = false })
        MovementGroup:AddToggle("NoClip", { Text = "穿墙", Default = false })
        MovementGroup:AddToggle("InstantProximityPrompt", { Text = "立即交互", Default = false })
        local FlyGroup = Mt.Player:AddRightGroupbox("飞行", "feather")
        FlyGroup:AddToggle("Fly", { Text = "飞行", Default = false })
        FlyGroup:AddSlider("FlySpeed", { Text = "飞行速度", Default = 60, Min = 10, Max = 400, Rounding = 0 })
        pi = {}
        pj = {}
        pk = {}
        pl = {}
        local ph = {}
        local function pm()
            for k, v in pi do
                if k.Parent then
                    k.CanCollide = v
                end
            end
            table.clear(pi)
        end
        local function pq()
            for k, v in pj do
                if k.Parent then
                    k.WalkSpeed = v
                end
            end
            table.clear(pj)
        end
        local function pu()
            for k, v in pk do
                if k.Parent then
                    k.PlatformStand = v
                end
            end
            table.clear(pk)
        end
        local function py(pz)
            if not pz:IsA("ProximityPrompt") then
                return
            end
            if pl[pz] == nil then
                pl[pz] = {
                    HoldDuration = pz.HoldDuration,
                    MaxActivationDistance = pz.MaxActivationDistance,
                    RequiresLineOfSight = pz.RequiresLineOfSight
                }
            end
            pz.HoldDuration = 0
            pz.MaxActivationDistance = 50
            pz.RequiresLineOfSight = false
        end
        local function pB()
            for k, v in pl do
                if k.Parent then
                    k.HoldDuration = v.HoldDuration
                    k.MaxActivationDistance = v.MaxActivationDistance
                    k.RequiresLineOfSight = v.RequiresLineOfSight
                end
            end
            table.clear(pl)
        end
        Toggles.Fly:OnChanged(function()
            if not Toggles.Fly.Value then
                pu()
            end
        end)
        Toggles.WalkSpeedEnabled:OnChanged(function()
            if not Toggles.WalkSpeedEnabled.Value then
                pq()
            end
        end)
        Toggles.NoClip:OnChanged(function()
            if not Toggles.NoClip.Value then
                pm()
            end
        end)
        Toggles.InstantProximityPrompt:OnChanged(function()
            if Toggles.InstantProximityPrompt.Value then
                for i, descendant in ipairs(wX:GetDescendants()) do
                    if descendant:IsA("ProximityPrompt") then
                        pcall(py, descendant)
                    end
                end
            else
                pB()
            end
        end)
        table.insert(ph, wX.DescendantAdded:Connect(function(pU)
            local Je = Toggles.InstantProximityPrompt.Value and pU:IsA("ProximityPrompt")
            if Je then
                py(pU)
            end
        end))
        table.insert(ph, RunService.Stepped:Connect(function()
            if Library.Unloaded then
                return
            end
            local Character = LocalPlayer.Character
            if Toggles.NoClip.Value and Character then
                for i, descendant in ipairs(Character:GetDescendants()) do
                    if descendant:IsA("BasePart") then
                        if pi[descendant] == nil then
                            pi[descendant] = descendant.CanCollide
                        end
                        descendant.CanCollide = false
                    end
                end
            end
        end))
        table.insert(ph, UserInputService.JumpRequest:Connect(function()
            if Library.Unloaded then
                return
            end
            local Character = LocalPlayer.Character
            local Jz = Character and Character:FindFirstChildOfClass("Humanoid")
            if Toggles.InfJump.Value and Jz then
                Jz:ChangeState(Enum.HumanoidStateType.Jumping)
            end
        end))
        table.insert(ph, RunService.RenderStepped:Connect(function(qg)
            if Library.Unloaded then
                return
            end
            local Character = LocalPlayer.Character
            local JC = Character and Character:FindFirstChildOfClass("Humanoid")
            local JD = Character
            if JD then
                JD = Character:FindFirstChild("HumanoidRootPart")
            end
            local JB_1 = JD
            local CurrentCamera = wX.CurrentCamera
            if Toggles.WalkSpeedEnabled.Value and JC then
                if pj[JC] == nil then
                    pj[JC] = JC.WalkSpeed
                end
                JC.WalkSpeed = Options.WalkSpeed.Value
            end
            if Toggles.Fly.Value and JB_1 and JC and CurrentCamera then
                if pk[JC] == nil then
                    pk[JC] = JC.PlatformStand
                end
                JC.PlatformStand = true
                local JD_4 = Vector3.zero
                if not UserInputService:GetFocusedTextBox() then
                    if UserInputService:IsKeyDown(Enum.KeyCode.W) then
                        JD_4 += CurrentCamera.CFrame.LookVector
                    end
                    local JJ = if UserInputService:IsKeyDown(Enum.KeyCode.S) then 1 else 0
                    if JJ == 1 then
                        JD_4 -= CurrentCamera.CFrame.LookVector
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.A) then
                        JD_4 -= CurrentCamera.CFrame.RightVector
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.D) then
                        JD_4 += CurrentCamera.CFrame.RightVector
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
                        JD_4 += Vector3.new(0, 1, 0)
                    end
                    local JJ_1 = if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then 1 else 0
                    if JJ_1 == 1 then
                        JD_4 -= Vector3.new(0, 1, 0)
                    end
                end
                JB_1.AssemblyLinearVelocity = Vector3.zero
                if JD_4.Magnitude > 0 then
                    JB_1.CFrame = JB_1.CFrame + JD_4.Unit * Options.FlySpeed.Value * qg
                end
            end
        end))
        xC.Track(function()
            for k, v in ph do
                v:Disconnect()
            end
            pm()
            pq()
            pu()
            pB()
        end)
    end
    Mu_2()
    local function Mu_3()
        local KW, KX, KY, KZ, K_, K0, K1, K2, K3, K4, K5, K6, K7, Label
        KW = {}
        K3 = {}
        K0 = nil
        KY = 0
        K5 = false
        K1 = 0
        K6 = os.clock()
        local MenuGroup = Mt.Settings:AddLeftGroupbox("菜单", "logs")
        MenuGroup:AddToggle("AntiAfk", { Text = "防挂机", Default = true })
        Label = MenuGroup:AddLabel("AFK 触发次数: 0")
        KZ = function()
            local CurrentCamera
            CurrentCamera = wX.CurrentCamera
            local JS = not CurrentCamera or not w9(VirtualUser.CaptureController) or not w9(VirtualUser.ClickButton2)
            if JS then
                return false
            end
            local JS_1 = pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.new(0, 0), CurrentCamera.CFrame)
            end)
            if not JS_1 then
                return false
            end
            K1 += 1
            K6 = os.clock()
            pcall(function()
                Label:SetText("AFK 触发次数: " .. K1)
            end)
            return true
        end
        K7 = function(q_)
            pcall(function()
                GuiService:SetGameplayPausedNotificationEnabled(not q_)
            end)
            pcall(function()
                local RobloxNetworkPauseNotificati = CoreGui:FindFirstChild("RobloxNetworkPauseNotification")
                if RobloxNetworkPauseNotificati then
                    RobloxNetworkPauseNotificati.Enabled = not q_
                end
            end)
            if not q_ then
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
        K4 = function(rf)
            if rf.ClassName == "ParticleEmitter" or rf.ClassName == "Trail" or rf.ClassName == "Smoke" or rf.ClassName == "Fire" or rf.ClassName == "Sparkles" or rf.ClassName == "Explosion" or rf.ClassName == "Beam" then
                if KW[rf] == nil then
                    KW[rf] = rf.Enabled
                end
                pcall(function()
                    rf.Enabled = false
                end)
            end
        end
        K2 = function()
            for k, v in KW do
                local J9 = k
                local Kb = v
                if J9.Parent then
                    pcall(function()
                        J9.Enabled = Kb
                    end)
                end
            end
            table.clear(KW)
            if K0 then
                pcall(function()
                    settings().Rendering.QualityLevel = K0.Quality
                end)
                Lighting.GlobalShadows = K0.Shadows
                Lighting.FogEnd = K0.Fog
                K0 = nil
            end
        end
        MenuGroup:AddToggle("AntiGameplayPause", { Text = "防游戏暂停", Default = true })
        MenuGroup:AddToggle("AutoReconnect", { Text = "被踢后自动重连", Default = false })
        MenuGroup:AddToggle("Disable3D", {
            Text = "禁用 3D 渲染",
            Default = false,
            Callback = function(ru)
                pcall(function()
                    RunService:Set3dRenderingEnabled(not ru)
                end)
            end
        })
        MenuGroup:AddToggle("FpsBoost", {
            Text = "FPS 加速",
            Default = false,
            Callback = function(rz)
                if rz then
                    if not K0 then
                        K0 = {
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
                    for i, descendant in ipairs(wX:GetDescendants()) do
                        pcall(K4, descendant)
                    end
                else
                    K2()
                end
            end
        })
        MenuGroup:AddToggle("HideUiOnStart", { Text = "启动时隐藏 UI", Default = false })
        MenuGroup:AddLabel("菜单按键"):AddKeyPicker("MenuKeybind", { Default = "RightShift", NoUI = true, Text = "菜单按键" })
        Library.ToggleKeybind = Options.MenuKeybind
        K7(true)
        local ScriptGroup = Mt.Settings:AddLeftGroupbox("脚本", "terminal")
        ScriptGroup:AddButton({
            Text = "卸载脚本",
            Func = function()
                Library:Unload()
            end
        })
        Toggles.AntiGameplayPause:OnChanged(function()
            K7(Toggles.AntiGameplayPause.Value)
        end)
        if Toggles.AntiGameplayPause.Value then
            K7(true)
        end
        table.insert(K3, LocalPlayer.Idled:Connect(function()
            if Toggles.AntiAfk.Value and not Library.Unloaded then
                KZ()
            end
        end))
        table.insert(K3, wX.DescendantAdded:Connect(function(rS)
            if Toggles.FpsBoost.Value then
                K4(rS)
            end
        end))
        K_ = function(rW)
            if K5 or Library.Unloaded or not Toggles.AutoReconnect.Value then
                return
            end
            K5 = true
            local Ku = KY
            local Kv_1 = pcall(function()
                if rW then
                    TeleportService:Teleport(game.PlaceId, LocalPlayer)
                else
                    TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
                end
            end)
            if not Kv_1 then
                K5 = false
                if not rW and Ku == KY then
                    task.delay(1.5, function()
                        if Ku == KY then
                            K_(true)
                        end
                    end)
                end
            end
        end
        table.insert(K3, TeleportService.TeleportInitFailed:Connect(function(sd)
            local Kz
            if sd == LocalPlayer and K5 then
                K5 = false
                Kz = KY
                task.delay(3, function()
                    if Kz == KY then
                        K_(true)
                    end
                end)
            end
        end))
        task.spawn(function()
            local RobloxPromptGui = CoreGui:WaitForChild("RobloxPromptGui", 30)
            local KH = RobloxPromptGui and RobloxPromptGui:WaitForChild("promptOverlay", 30)
            if Library.Unloaded or not KH then
                return
            end
            table.insert(K3, KH.ChildAdded:Connect(function(ss)
                if ss.Name == "ErrorPrompt" then
                    K_(false)
                end
            end))
        end)
        KX = task.spawn(function()
            while not Library.Unloaded do
                if Toggles.AntiGameplayPause.Value then
                    K7(true)
                end
                local KN = Toggles.AntiAfk.Value and os.clock() - K6 >= 60
                if KN then
                    KZ()
                end
                task.wait(1)
            end
        end)
        xC.Track(function()
            KY += 1
            for k, v in K3 do
                v:Disconnect()
            end
            pcall(task.cancel, KX)
            K7(false)
            K2()
            pcall(function()
                RunService:Set3dRenderingEnabled(true)
            end)
        end)
    end
    Mu_3()
    local function Mu_4()
        local Mc, Md, Me, Mf
        ThemeManager:SetLibrary(Library)
        ThemeManager:SetFolder("OuroborosHub")
        ThemeManager:SaveDefault("Evil Hello Kitty")
        ThemeManager:ApplyToTab(Mt.Settings)
        SaveManager:SetLibrary(Library)
        SaveManager:IgnoreThemeSettings()
        SaveManager:SetIgnoreIndexes({ "MenuKeybind", "SaveManager_ImportSource" })
        SaveManager:SetFolder("OuroborosHub/DmgFps")
        local Mg = SaveManager:BuildConfigSection(Mt.Settings)
        Mc = function(sT, sU)
            local Lc = sT == "Toggle" and Toggles
            local Lk = if Lc then 1 else 0
            local Li = 1244 * Lk + 2555 * (1 - Lk)
            local Lj = 2466 * Lk + 930 * (1 - Lk)
            if not ((Li * 153 + Lj * 2321 + Li * Lj) % 16777213 == 8981622) then
                Lc = Options
            end
            local Lc_1 = Lc[sU]
            local Lb_2 = type(Lc_1) == "table" and Lc_1.Type == sT
            local Lb_3 = Lb_2 and Lc_1
            local Lk_1 = if Lb_3 then 1 else 0
            local Li_1 = 2673 * Lk_1 + 3948 * (1 - Lk_1)
            local Lj_1 = 2626 * Lk_1 + 296 * (1 - Lk_1)
            if not ((Li_1 * 324 + Lj_1 * 1417 + Li_1 * Lj_1) % 16777213 == 11606392) then
                Lb_3 = nil
            end
            return Lb_3
        end
        Me = function(s2, s3)
            local Type = s3.Type
            if Type == "Toggle" then
                return { idx = s2, type = "Toggle", value = s3.Value == true }
            elseif Type == "Slider" then
                return { idx = s2, type = "Slider", value = tostring(s3.Value) }
            elseif Type == "Dropdown" then
                return { idx = s2, type = "Dropdown", multi = s3.Multi == true, value = s3.Value }
            elseif Type == "Input" then
                local Lm = s3.Value or ""
                return { idx = s2, type = "Input", text = tostring(Lm) }
            elseif Type == "ColorPicker" then
                return { idx = s2, type = "ColorPicker", value = s3.Value:ToHex(), transparency = s3.Transparency }
            elseif Type == "KeyPicker" then
                return {
                    idx = s2,
                    type = "KeyPicker",
                    mode = s3.Mode,
                    key = s3.Value,
                    modifiers = s3.Modifiers,
                    toggled = s3.Toggled
                }
            else
                return nil
            end
        end
        Md = function()
            local Ls = {}
            for i, v in ipairs({ Toggles, Options }) do
                for k, v in pairs(v) do
                    local Lt = type(v) == "table" and type(v.Type) == "string" and not SaveManager.Ignore[k]
                    if Lt then
                        local Lt_1 = Me(k, v)
                        if Lt_1 then
                            Ls[#Ls + 1] = Lt_1
                        end
                    end
                end
            end
            table.sort(Ls, function(td, te)
                if td.type ~= te.type then
                    return td.type < te.type
                end
                return td.idx < te.idx
            end)
            return { objects = Ls }
        end
        Mf = function(tg)
            local LM
            LM = nil
            local LN = type(tg) ~= "table" or type(tg.idx) ~= "string" or type(tg.type) ~= "string" or SaveManager.Ignore[tg.idx]
            if LN then
                return false
            end
            LM = Mc(tg.type, tg.idx)
            if not LM then
                return false
            end
            local LN_1 = pcall(function()
                if tg.type == "Input" then
                    if type(tg.text) ~= "string" then
                        return
                    end
                    LM:SetValue(tg.text)
                elseif tg.type == "ColorPicker" then
                    LM:SetValueRGB(Color3.fromHex(tg.value), tg.transparency)
                elseif tg.type == "KeyPicker" then
                    LM:SetValue({ tg.key, tg.mode, tg.modifiers })
                    if tg.mode == "Toggle" and tg.toggled ~= nil then
                        LM.Toggled = tg.toggled
                        LM:Update()
                    end
                else
                    LM:SetValue(tg.value)
                end
            end)
            return LN_1
        end
        Mg:AddDivider()
        Mg:AddInput("SaveManager_ImportSource", { Text = "在此粘贴导出的配置", Finished = true, AllowEmpty = true })
        Mg:AddButton("导出配置到剪贴板", function()
            local LT_1
            local LS_1
            LS_1, LT_1 = pcall(HttpService.JSONEncode, HttpService, Md())
            if LS_1 then
                local LS_2 = w9(setclipboard) and setclipboard
                local LU = LS_2
                if not LU then
                    local LS_3 = w9(toclipboard) and toclipboard
                    LU = LS_3 or nil
                end
                local LS_4 = LU
                local LU_1 = type(LS_4) == "function" and pcall(LS_4, LT_1)
                if LU_1 then
                    Library:Notify("配置已复制到剪贴板", 6)
                    return
                end
                Library:Notify("你的执行器不支持复制到剪贴板")
                return
            end
            Library:Notify("配置编码失败")
        end)
        Mg:AddButton("从剪贴板文本导入配置", function()
            local L1_1
            local L_ = Options.SaveManager_ImportSource.Value or ""
            local L__1
            local L0 = tostring(L_):match("^%s*(.-)%s*$")
            if L0 == "" then
                Library:Notify("请先将导出的配置粘贴到框中")
                return
            end
            if #L0 > 262144 then
                Library:Notify("该配置过大")
                return
            end
            L__1, L1_1 = pcall(HttpService.JSONDecode, HttpService, L0)
            local L0_1 = not L__1 or type(L1_1) ~= "table" or type(L1_1.objects) ~= "table"
            if L0_1 then
                Library:Notify("这不是有效的导出配置")
                return
            end
            if #L1_1.objects > 2048 then
                Library:Notify("该配置记录过多")
                return
            end
            local L__2 = 0
            for i, v in ipairs(L1_1.objects) do
                if Mf(v) then
                    L__2 += 1
                end
            end
            if L__2 == 0 then
                Library:Notify("该配置中没有与本脚本匹配的设置")
                return
            end
            Options.SaveManager_ImportSource:SetValue("")
            local L1_2 = L__2 == 1 and ""
            local L5 = if L1_2 then 1 else 0
            local L3 = 1830 * L5 + 751 * (1 - L5)
            local L4 = 2060 * L5 + 2670 * (1 - L5)
            if not ((L3 * 955 + L4 * 2446 + L3 * L4) % 16777213 == 10556210) then
                L1_2 = "s"
            end
            Library:Notify(("已导入 %d 项设置%s"):format(L__2, L1_2), 6)
        end)
        ThemeManager:LoadDefault()
        SaveManager:LoadAutoloadConfig()
        if Options.FarmStage then
            xh.SetStage(Options.FarmStage.Value)
        end
        if Options.TrainBooth then
            w0.SetBooth(Options.TrainBooth.Value)
        end
        if Options.BuddyEgg then
            wV.SetEgg(Options.BuddyEgg.Value)
        end
        if Toggles.AutoFarmStage then
            xh.SetEnabled(Toggles.AutoFarmStage.Value)
        end
        if Toggles.AutoTrain then
            w0.SetEnabled(Toggles.AutoTrain.Value)
        end
        if Toggles.AutoBuyGun then
            w7.SetEnabled(Toggles.AutoBuyGun.Value)
        end
        if Toggles.AutoBuyBuddy then
            wV.SetEnabled(Toggles.AutoBuyBuddy.Value)
        end
        if Toggles.AutoEquipBestBuddy then
            wQ.SetEnabled(Toggles.AutoEquipBestBuddy.Value)
        end
        if Toggles.AutoRebirth then
            x6.SetEnabled(Toggles.AutoRebirth.Value)
        end
        if Toggles.AutoClaimRewards then
            x2.SetEnabled(Toggles.AutoClaimRewards.Value)
        end
        if Toggles.HideUiOnStart.Value then
            Library:Toggle(false)
        end
    end
    Mu_4()
end
yf()
