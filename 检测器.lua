-- ============================================================
-- 白羽脚本检测器 v1.0
-- 用途：在 Delta 注入器里运行，自动检测目标脚本能不能用、有哪些问题
-- 用法：改下面 CONFIG 的目标链接或本地路径，在 Delta 编辑器执行本文件
-- 原理：静态扫描源码 -> pcall 运行抓报错 -> GUI 前后差分数分区/开关
--       -> 逐个模拟点击开关看是否报错 -> 出四档结论报告并复制到剪贴板
-- 注意：自动刷等真效果检测器只能验开关通不通，效果仍需人工看一眼
-- ============================================================

local CONFIG = {
	-- 目标脚本：填 raw 链接（二选一，优先链接）
	TargetUrl = "https://raw.githubusercontent.com/jyz6666/script-transfer/main/文件名.lua",
	-- 目标脚本：本地路径（TargetUrl 留空时用这个，Delta 沙箱内路径）
	TargetPath = "",
	-- 目标脚本名字（报告里显示，留空自动从链接取）
	TargetName = "",
	-- 是否自动逐个试开关（关掉则只做静态+启动+UI 检测）
	AutoTestToggles = true,
	-- 最多试多少个开关（防开关太多测太久）
	MaxToggles = 60,
	-- 每个开关点击后等多久看报错（秒）
	ToggleWait = 0.35,
	-- 试完是否把开关点回原状态
	RestoreToggles = true,
	-- 脚本执行后等多久再数 UI（秒，UI 加载慢就调大）
	UiWait = 3,
}

-- ================= 工具函数 =================

local Players = game:GetService("Players")
local LogService = game:GetService("LogService")
local LocalPlayer = Players.LocalPlayer

local reportLines = {}
local problems = {}
local logs = {}

local function addLine(s)
	table.insert(reportLines, s)
	print("[检测器] " .. s)
end

local function addProblem(s)
	table.insert(problems, s)
end

-- 数一段文本里某个模式出现几次
local function countPattern(text, pattern)
	local n = 0
	for _ in string.gmatch(text, pattern) do
		n = n + 1
	end
	return n
end

-- 取 UI 父级：优先 gethui，其次 CoreGui，最后 PlayerGui（Delta 兼容）
local function getGuiParent()
	if type(gethui) == "function" then
		local ok, gui = pcall(gethui)
		if ok and gui then return gui, "gethui" end
	end
	local ok, core = pcall(function() return game:GetService("CoreGui") end)
	if ok and core then return core, "CoreGui" end
	local pg = LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
	return pg, "PlayerGui"
end

-- 快照当前所有 GUI 实例（用于执行后差分，找出脚本新建的 UI）
local function snapshotGui()
	local set = {}
	local roots = {}
	local parent = getGuiParent()
	if parent then table.insert(roots, parent) end
	local pg = LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
	if pg and pg ~= parent then table.insert(roots, pg) end
	for _, root in ipairs(roots) do
		local ok, desc = pcall(function() return root:GetDescendants() end)
		if ok then
			for _, inst in ipairs(desc) do
				set[inst] = true
			end
		end
	end
	return set
end

-- ================= 1. 拉取目标源码 =================

local function fetchSource()
	if CONFIG.TargetUrl and CONFIG.TargetUrl ~= "" then
		local ok, src = pcall(function() return game:HttpGet(CONFIG.TargetUrl) end)
		if ok and src and #src > 0 then return src, "链接" end
		return nil, "链接拉取失败: " .. tostring(src)
	end
	if CONFIG.TargetPath and CONFIG.TargetPath ~= "" then
		if type(readfile) ~= "function" then
			return nil, "当前注入器不支持 readfile"
		end
		local ok, src = pcall(readfile, CONFIG.TargetPath)
		if ok and src and #src > 0 then return src, "本地文件" end
		return nil, "本地文件读取失败: " .. tostring(src)
	end
	return nil, "CONFIG 里没填 TargetUrl 也没填 TargetPath"
end

local targetName = CONFIG.TargetName
if targetName == "" then
	targetName = string.match(CONFIG.TargetUrl or "", "([^/]+)$") or CONFIG.TargetPath or "未知脚本"
end

addLine("===== 脚本检测报告: " .. targetName .. " =====")
addLine("游戏 PlaceId: " .. tostring(game.PlaceId))

local source, fetchInfo = fetchSource()
if not source then
	addProblem("无法测: " .. tostring(fetchInfo))
	addLine("结论: 无法测（" .. tostring(fetchInfo) .. "）")
	if type(setclipboard) == "function" then
		pcall(setclipboard, table.concat(reportLines, "\n"))
	end
	return
end
addLine("源码来源: " .. fetchInfo .. "，大小 " .. #source .. " 字节")

-- ================= 2. 静态扫描 =================

local static = {}
static.toggles = countPattern(source, "AddToggle") + countPattern(source, ":Toggle%(")
	+ countPattern(source, "CreateToggle")
static.sliders = countPattern(source, "AddSlider") + countPattern(source, ":Slider%(")
static.dropdowns = countPattern(source, "AddDropdown") + countPattern(source, ":Dropdown%(")
static.buttons = countPattern(source, "AddButton") + countPattern(source, ":Button%(")
static.tabs = countPattern(source, "AddTab") + countPattern(source, ":Tab%(")
	+ countPattern(source, "CreateTab")
static.sections = countPattern(source, "AddSection") + countPattern(source, ":Section%(")
static.remoteLoad = countPattern(source, "loadstring[^%n]-HttpGet")
	+ countPattern(source, "HttpGet[^%n]-loadstring")
static.discord = countPattern(source, "discord%.gg") + countPattern(source, "discord%.com/invite")
static.webhook = countPattern(source, "discord%.com/api/webhooks")
static.queueTeleport = countPattern(source, "queue_on_teleport")
static.clipboard = countPattern(source, "setclipboard")
static.fireServer = countPattern(source, "FireServer") + countPattern(source, "InvokeServer")

-- 混淆长行
local longLines = 0
for line in string.gmatch(source, "[^\n]+") do
	if #line > 5000 then longLines = longLines + 1 end
end
static.longLines = longLines

addLine(string.format(
	"静态清单: 分区约%d 组约%d 开关约%d 滑杆约%d 下拉约%d 按钮约%d",
	static.tabs, static.sections, static.toggles, static.sliders,
	static.dropdowns, static.buttons))
addLine(string.format(
	"静态夹带: 远程加载%d Discord链接%d webhook%d 自动重执行%d 复制剪贴板%d 混淆长行%d",
	static.remoteLoad, static.discord, static.webhook,
	static.queueTeleport, static.clipboard, static.longLines))

if static.discord > 0 then addProblem("含 Discord 推广链接 " .. static.discord .. " 处（应删）") end
if static.webhook > 0 then addProblem("含 webhook " .. static.webhook .. " 处（应删/禁用）") end
if static.queueTeleport > 0 then addProblem("含自动重执行 queue_on_teleport " .. static.queueTeleport .. " 处（应删）") end
if static.longLines > 0 then addProblem("含混淆长行 " .. static.longLines .. " 处，代码不可审计") end
if static.toggles == 0 and static.buttons == 0 then
	addProblem("静态扫描没找到开关/按钮，可能是纯远程 loader 或混淆脚本")
end

-- ================= 3. 运行目标脚本并抓报错 =================

local beforeSet = snapshotGui()

-- hook print/warn 记录脚本日志（运行完恢复）
local oldPrint, oldWarn = print, warn
print = function(...)
	local parts = {}
	for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
	table.insert(logs, "[print] " .. table.concat(parts, " "))
	return oldPrint(...)
end
warn = function(...)
	local parts = {}
	for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
	table.insert(logs, "[warn] " .. table.concat(parts, " "))
	return oldWarn(...)
end

-- 监听控制台报错（脚本内部 task.spawn 里的异步报错靠这个抓）
local runtimeErrors = {}
local logConn = nil
pcall(function()
	logConn = LogService.MessageOut:Connect(function(msg, msgType)
		if msgType == Enum.MessageType.MessageError then
			-- 过滤游戏自身的老报错噪音，只留检测期间新出现的
			table.insert(runtimeErrors, msg)
		end
	end)
end)

local chunk, compileErr = loadstring(source)
local runOk, runErr = false, nil
if not chunk then
	runErr = "编译失败: " .. tostring(compileErr)
else
	runOk, runErr = pcall(chunk)
end

task.wait(CONFIG.UiWait)

print, warn = oldPrint, oldWarn

if not runOk then
	addProblem("启动报错: " .. tostring(runErr))
	addLine("启动: 失败 - " .. tostring(runErr))
else
	addLine("启动: 成功（无同步报错）")
end
if #runtimeErrors > 0 then
	addLine("控制台报错 " .. #runtimeErrors .. " 条（前3条）:")
	for i = 1, math.min(3, #runtimeErrors) do
		addLine("  " .. string.sub(runtimeErrors[i], 1, 160))
	end
end

-- ================= 4. GUI 差分：数窗口/分区/开关/空分区 =================

local afterSet = snapshotGui()
local newInsts = {}
for inst in pairs(afterSet) do
	if not beforeSet[inst] then table.insert(newInsts, inst) end
end

local guiStats = { windows = 0, labels = 0, buttons = 0, emptyTabs = 0, texts = {} }
local clickCandidates = {}

-- 导航/关闭类按钮不算开关，试开关时跳过
local function isNavButton(text)
	if text == "" then return false end
	local nav = { "x", "X", "-", "—", "功能", "设置", "信息", "玩家", "主页",
		"菜单", "关闭", "确定", "取消", "Settings", "Main", "Home", "Info" }
	for _, w in ipairs(nav) do
		if text == w then return true end
	end
	return false
end

for _, inst in ipairs(newInsts) do
	local okClass, className = pcall(function() return inst.ClassName end)
	if okClass then
		if className == "ScreenGui" then
			guiStats.windows = guiStats.windows + 1
		elseif className == "TextLabel" then
			guiStats.labels = guiStats.labels + 1
			local okText, text = pcall(function() return inst.Text end)
			if okText and text and text ~= "" then
				if string.find(text, "This tab is Empty") or string.find(text, "此分区为空")
					or string.find(text, "分区为空") then
					guiStats.emptyTabs = guiStats.emptyTabs + 1
				end
			end
		elseif className == "TextButton" or className == "ImageButton" then
			guiStats.buttons = guiStats.buttons + 1
			local text = ""
			pcall(function() text = inst.Text or "" end)
			local visible = false
			pcall(function() visible = inst.Visible and inst.AbsoluteSize.X > 0 end)
			if visible and not isNavButton(text) then
				table.insert(clickCandidates, { inst = inst, text = text })
			end
		end
	end
end

addLine(string.format("UI 实测: 新窗口%d 文本%d 按钮%d 空分区%d",
	guiStats.windows, guiStats.labels, guiStats.buttons, guiStats.emptyTabs))

if runOk and guiStats.windows == 0 then
	addProblem("脚本运行了但没有 UI 窗口出现（无 UI）")
end
if guiStats.emptyTabs > 0 then
	addProblem("有 " .. guiStats.emptyTabs .. " 个空分区（This tab is Empty，适配层分区映射丢失）")
end
-- 开关对照：UI 按钮数远少于静态开关数说明开关丢失
if static.toggles > 0 and guiStats.buttons < static.toggles * 0.5 then
	addProblem(string.format("开关丢失: 代码约%d个开关，UI只找到%d个按钮",
		static.toggles, guiStats.buttons))
end

-- ================= 5. 自动试开关 =================

local function clickInst(inst)
	-- 优先 firesignal 直接触发点击信号（Delta 支持）
	if type(firesignal) == "function" then
		local ok = pcall(function() firesignal(inst.MouseButton1Click) end)
		if ok then return true, "firesignal" end
	end
	-- 退路：VirtualInputManager 按坐标模拟点击
	local ok, err = pcall(function()
		local vim = game:GetService("VirtualInputManager")
		local pos = inst.AbsolutePosition
		local size = inst.AbsoluteSize
		local x = pos.X + size.X / 2
		local y = pos.Y + size.Y / 2
		vim:SendMouseButtonEvent(x, y, 0, true, game, 0)
		task.wait(0.05)
		vim:SendMouseButtonEvent(x, y, 0, false, game, 0)
	end)
	return ok, err
end

local toggleTested, toggleOk = 0, 0
local toggleFails = {}

if CONFIG.AutoTestToggles and runOk and #clickCandidates > 0 then
	addLine("开始自动试开关，共 " .. math.min(#clickCandidates, CONFIG.MaxToggles) .. " 个候选按钮...")
	for i, cand in ipairs(clickCandidates) do
		if i > CONFIG.MaxToggles then break end
		local errBefore = #runtimeErrors
		local clicked = clickInst(cand.inst)
		task.wait(CONFIG.ToggleWait)
		toggleTested = toggleTested + 1
		if clicked and #runtimeErrors == errBefore then
			toggleOk = toggleOk + 1
		else
			local name = cand.text ~= "" and cand.text or ("按钮#" .. i)
			table.insert(toggleFails, name)
		end
		-- 点回去恢复原状态（开关类第二次点击=关闭）
		if CONFIG.RestoreToggles and clicked then
			clickInst(cand.inst)
			task.wait(0.1)
		end
	end
	addLine(string.format("试开关结果: 试了%d个，正常%d个，异常%d个",
		toggleTested, toggleOk, #toggleFails))
	if #toggleFails > 0 then
		addProblem("点击异常的按钮: " .. table.concat(toggleFails, "、"))
	end
elseif CONFIG.AutoTestToggles then
	addLine("试开关: 跳过（脚本未成功启动或 UI 无可点按钮）")
end

if logConn then pcall(function() logConn:Disconnect() end) end

-- ================= 6. 结论 =================

local verdict
if not runOk then
	verdict = "不能用"
elseif guiStats.windows == 0 then
	verdict = "不能用"
elseif guiStats.emptyTabs > 0 and toggleOk == 0 then
	verdict = "不能用"
elseif #problems == 0 and toggleTested > 0 and toggleOk == toggleTested then
	verdict = "能用"
elseif toggleOk > 0 then
	verdict = "部分能用"
else
	verdict = "部分能用"
end

addLine("----- 问题清单 -----")
if #problems == 0 then
	addLine("（无自动检测到的问题）")
else
	for i, p in ipairs(problems) do
		addLine(i .. ". " .. p)
	end
end
addLine("需人工确认: 背景是否太花看不清字、自动类功能真效果（数值/动作变化）")
addLine(string.format("结论: %s（开关静态约%d，实测按钮%d，试开关正常%d/%d）",
	verdict, static.toggles, guiStats.buttons, toggleOk, toggleTested))

-- ================= 7. 报告弹窗 + 复制剪贴板 =================

local fullReport = table.concat(reportLines, "\n")
if type(setclipboard) == "function" then
	local ok = pcall(setclipboard, fullReport)
	addLine(ok and "报告已复制到剪贴板" or "复制剪贴板失败")
end

-- 简单报告窗口（可滚动文本框 + 关闭按钮）
pcall(function()
	local parent = getGuiParent()
	if not parent then return end
	local gui = Instance.new("ScreenGui")
	gui.Name = "BaiyuDetectorReport"
	gui.ResetOnSpawn = false
	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(0.85, 0, 0.7, 0)
	frame.Position = UDim2.new(0.075, 0, 0.15, 0)
	frame.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
	frame.Parent = gui
	local box = Instance.new("TextBox")
	box.Size = UDim2.new(1, -10, 1, -50)
	box.Position = UDim2.new(0, 5, 0, 5)
	box.BackgroundTransparency = 1
	box.TextColor3 = Color3.fromRGB(240, 240, 240)
	box.TextSize = 13
	box.Font = Enum.Font.Code
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.TextYAlignment = Enum.TextYAlignment.Top
	box.MultiLine = true
	box.ClearTextOnFocus = false
	box.TextEditable = false
	box.Text = fullReport
	box.Parent = frame
	local close = Instance.new("TextButton")
	close.Size = UDim2.new(0, 90, 0, 36)
	close.Position = UDim2.new(1, -95, 1, -42)
	close.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
	close.TextColor3 = Color3.fromRGB(255, 255, 255)
	close.Text = "关闭报告"
	close.Parent = frame
	close.MouseButton1Click:Connect(function() gui:Destroy() end)
	gui.Parent = parent
end)

return verdict
