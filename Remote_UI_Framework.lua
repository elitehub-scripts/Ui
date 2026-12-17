--!UIFRAMEWORK:v1
-- Remote_UI_Framework.lua
-- Renders UI only. All features and callbacks live in the local script.

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Library = { Version = "1.0.0" }
local UI = {}
UI.__index = UI
local Handle = {}
Handle.__index = Handle

local Themes = {
	Dark = {
		Background = Color3.fromRGB(24, 25, 32), Secondary = Color3.fromRGB(38, 40, 50),
		Primary = Color3.fromRGB(110, 86, 240), Text = Color3.fromRGB(238, 239, 245),
		Muted = Color3.fromRGB(140, 144, 160),
	},
	Light = {
		Background = Color3.fromRGB(244, 245, 249), Secondary = Color3.fromRGB(226, 228, 236),
		Primary = Color3.fromRGB(92, 70, 220), Text = Color3.fromRGB(30, 32, 40),
		Muted = Color3.fromRGB(105, 110, 125),
	},
}

-- Expected types. Invalid values are dropped, so defaults apply.
local SCHEMA = {
	Color = "Color3", TextColor = "Color3", StrokeColor = "Color3",
	Position = "UDim2", Size = "UDim2",
	TextSize = "number", Transparency = "number", CornerRadius = "number",
	Min = "number", Max = "number", Step = "number", Order = "number",
	Callback = "function", OnCallback = "function", OffCallback = "function",
	StateCallback = "function", ChangedCallback = "function",
	Options = "table",
}

local function new(class, props, parent)
	local inst = Instance.new(class)
	for k, v in pairs(props) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function corner(parent, radius)
	return new("UICorner", { CornerRadius = radius or UDim.new(0, 8) }, parent)
end

local function tween(inst, props, animate)
	if animate == false then
		for k, v in pairs(props) do inst[k] = v end
	else
		TweenService:Create(inst, TweenInfo.new(0.15), props):Play()
	end
end

-- Accepts both "Color" and "Button_Color" / "Toggle_Color" styles.
local function normalize(raw)
	local cfg = {}
	for key, value in pairs(raw or {}) do
		local k = tostring(key):gsub("^Button_", ""):gsub("^Toggle_", "")
		k = k:gsub("_", "")
		if SCHEMA[k] and typeof(value) ~= SCHEMA[k] then
			warn(("[UI] '%s' must be a %s; ignored"):format(tostring(key), SCHEMA[k]))
		else
			cfg[k] = (k == "Options") and table.clone(value) or value
		end
	end
	if cfg.Transparency then cfg.Transparency = math.clamp(cfg.Transparency, 0, 1) end
	return cfg
end

local function fontOf(f)
	if typeof(f) == "EnumItem" then return f end
	local ok, font = pcall(function() return Enum.Font[f] end)
	return ok and font or Enum.Font.GothamMedium
end

local function isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
end

---------------------------------------------------------------- core

function UI:_run(fn, ...)
	if not fn then return end
	task.spawn(function(...)
		local ok, err = pcall(fn, ...)
		if not ok then
			warn("[UI] callback error: " .. tostring(err))
			self:Notify({ Title = "Callback error", Text = tostring(err), Duration = 6 })
		end
	end, ...)
end

function UI:_connect(signal, fn)
	local c = signal:Connect(fn)
	table.insert(self.conns, c)
	return c
end

-- One shared drag handler for the window, sliders and floating buttons.
function UI:_startDrag(input, move, done)
	self.drag = { input = input, move = move, done = done }
end

function UI:_text(parent, text, cfg, props)
	local label = new("TextLabel", {
		BackgroundTransparency = 1, Text = tostring(text),
		Font = fontOf(cfg.Font), TextSize = cfg.TextSize or 14,
		TextColor3 = cfg.TextColor or self.theme.Text,
		TextTransparency = cfg.Enabled == false and 0.5 or 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, -20, 1, 0), Position = UDim2.fromOffset(10, 0),
	}, parent)
	for k, v in pairs(props or {}) do label[k] = v end
	return label
end

-- Creates the root object shared by every component.
function UI:_box(comp, class, height, background)
	local cfg = comp.cfg
	local floating = cfg.Position ~= nil
	local parent = self.gui
	if not floating then parent = self:_tab(cfg.Tab).page end

	local props = {
		Name = comp.ID,
		Size = cfg.Size or (floating and UDim2.fromOffset(200, height) or UDim2.new(1, 0, 0, height)),
		Position = cfg.Position or UDim2.new(),
		BackgroundColor3 = background or self.theme.Secondary,
		BackgroundTransparency = cfg.Transparency or 0,
		BorderSizePixel = 0,
		Visible = cfg.Visibility ~= false,
		LayoutOrder = cfg.Order or comp.index,
	}
	if class == "TextButton" then
		props.Text = ""
		props.AutoButtonColor = false
	end
	local root = new(class, props, parent)

	local radius = UDim.new(0, 8)
	if cfg.Shape == "Square" then radius = UDim.new(0, 0)
	elseif cfg.Shape == "Pill" or cfg.Shape == "Circle" then radius = UDim.new(1, 0) end
	if cfg.CornerRadius then radius = UDim.new(0, cfg.CornerRadius) end
	corner(root, radius)
	if cfg.Shape == "Circle" then new("UIAspectRatioConstraint", {}, root) end

	if cfg.Stroke then
		new("UIStroke", {
			Color = cfg.StrokeColor or self.theme.Primary,
			Thickness = type(cfg.Stroke) == "number" and cfg.Stroke or 1.5,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}, root)
	end
	comp.frame = root
	return root
end

---------------------------------------------------------------- components

local Render = {}

function Render.Button(self, comp)
	local cfg = comp.cfg
	local color = cfg.Color or self.theme.Primary
	local root = self:_box(comp, "TextButton", 38, color)
	local outline = cfg.Type == "Outline"
	if outline or cfg.Type == "Ghost" then
		root.BackgroundTransparency = 1
		if outline and not cfg.Stroke then
			new("UIStroke", { Color = cfg.StrokeColor or color, Thickness = 1.5,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, root)
		end
	end
	local base = root.BackgroundTransparency
	self:_text(root, cfg.Text or cfg.Name, cfg, {
		Size = UDim2.new(1, -8, 1, 0), Position = UDim2.fromOffset(4, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = cfg.TextColor or ((outline or cfg.Type == "Ghost") and self.theme.Text or Color3.new(1, 1, 1)),
	})

	local anim = cfg.Animation == false and "None" or cfg.Animation or "Press"
	local scale = new("UIScale", {}, root)
	local function press(down)
		if cfg.Enabled == false then return end
		if anim == "Press" then tween(scale, { Scale = down and 0.96 or 1 })
		elseif anim == "Fade" then tween(root, { BackgroundTransparency = down and math.min(base + 0.35, 1) or base }) end
	end

	local moved = false
	root.InputBegan:Connect(function(input)
		if not isPress(input) then return end
		press(true)
		moved = false
		if cfg.Draggable and cfg.Position and cfg.Enabled ~= false then
			local start, origin = input.Position, root.Position
			self:_startDrag(input, function(pos)
				local d = pos - start
				if d.Magnitude > 8 then moved = true end
				if moved then
					root.Position = origin + UDim2.fromOffset(d.X, d.Y)
					cfg.Position = root.Position
				end
			end)
		end
	end)
	root.InputEnded:Connect(function(input) if isPress(input) then press(false) end end)
	root.Activated:Connect(function()
		if cfg.Enabled ~= false and not moved then self:_run(cfg.Callback) end
	end)
end

function Render.Toggle(self, comp)
	local cfg = comp.cfg
	local root = self:_box(comp, "TextButton", 40)
	self:_text(root, cfg.Text or cfg.Name, cfg, { Size = UDim2.new(1, -70, 1, 0) })
	local onColor = cfg.Color or self.theme.Primary
	local box = cfg.Type == "Checkbox"
	local square = cfg.Shape == "Square"
	local animate = cfg.Animation ~= false and cfg.Animation ~= "None"

	local track = new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(box and 22 or 44, 22), BorderSizePixel = 0,
	}, root)
	corner(track, UDim.new(square and 0 or (box and 0.25 or 1), 0))
	local knob = new("Frame", {
		Size = UDim2.fromOffset(box and 12 or 18, box and 12 or 18),
		AnchorPoint = Vector2.new(0, 0.5), BorderSizePixel = 0,
		BackgroundColor3 = Color3.new(1, 1, 1),
	}, track)
	corner(knob, UDim.new(square and 0 or (box and 0.2 or 1), 0))

	comp.paint = function(anim)
		local on = comp.Value
		tween(track, { BackgroundColor3 = on and onColor or self.theme.Muted }, anim and animate)
		if box then
			knob.Position = UDim2.new(0, 5, 0.5, 0)
			knob.Visible = on
		else
			tween(knob, { Position = UDim2.new(0, on and 24 or 2, 0.5, 0) }, anim and animate)
		end
	end
	comp.paint(false)
	root.Activated:Connect(function()
		if cfg.Enabled ~= false then self:_apply(comp, not comp.Value) end
	end)
end

-- Draggable 0..1 bar, used by sliders and the color picker.
function UI:_bar(comp, parent, position, size, color, onRatio)
	local hit = new("TextButton", { Text = "", AutoButtonColor = false,
		BackgroundTransparency = 1, Position = position, Size = size }, parent)
	local line = new("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(1, 0, 0, 6), BackgroundColor3 = self.theme.Muted, BorderSizePixel = 0 }, hit)
	corner(line, UDim.new(1, 0))
	local fill = new("Frame", { BackgroundColor3 = color, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1) }, line)
	corner(fill, UDim.new(1, 0))
	local function show(r) fill.Size = UDim2.fromScale(r, 1) end
	hit.InputBegan:Connect(function(input)
		if not isPress(input) or comp.cfg.Enabled == false then return end
		local page = parent:FindFirstAncestorWhichIsA("ScrollingFrame")
		if page then page.ScrollingEnabled = false end
		local function move(pos)
			local r = math.clamp((pos.X - line.AbsolutePosition.X) / math.max(line.AbsoluteSize.X, 1), 0, 1)
			show(r)
			onRatio(r)
		end
		move(input.Position)
		self:_startDrag(input, move, function()
			if page then page.ScrollingEnabled = true end
		end)
	end)
	return show
end

function Render.Slider(self, comp)
	local cfg = comp.cfg
	local min, max, step = cfg.Min or 0, cfg.Max or 100, cfg.Step or 1
	if max <= min then max = min + 1 end
	local root = self:_box(comp, "Frame", 52)
	self:_text(root, cfg.Text or cfg.Name, cfg, { Size = UDim2.new(1, -80, 0, 28) })
	local value = self:_text(root, "", cfg, { Size = UDim2.new(0, 60, 0, 28),
		Position = UDim2.new(1, -70, 0, 0), TextXAlignment = Enum.TextXAlignment.Right })
	local show = self:_bar(comp, root, UDim2.fromOffset(10, 28), UDim2.new(1, -20, 0, 20),
		cfg.Color or self.theme.Primary, function(r)
			local v = min + math.floor((max - min) * r / step + 0.5) * step
			self:_apply(comp, v)
		end)
	comp.paint = function()
		show(math.clamp((comp.Value - min) / (max - min), 0, 1))
		value.Text = tostring(math.floor(comp.Value * 1000 + 0.5) / 1000)
	end
	comp.paint()
end

local function header(self, comp, height, rightText)
	local root = self:_box(comp, "Frame", height)
	root.ClipsDescendants = true
	local head = new("TextButton", { Text = "", BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, height) }, root)
	self:_text(head, comp.cfg.Text or comp.cfg.Name, comp.cfg, { Size = UDim2.new(0.5, -10, 1, 0) })
	local right = self:_text(head, rightText, comp.cfg, { Size = UDim2.new(0.5, -10, 1, 0),
		Position = UDim2.fromScale(0.5, 0), TextXAlignment = Enum.TextXAlignment.Right })
	return root, head, right
end

function Render.Dropdown(self, comp)
	local cfg = comp.cfg
	local root, head, right = header(self, comp, 40, "")
	local closed = root.Size
	local options = cfg.Options or {}
	local listHeight = math.min(#options, 4) * 30
	local list = new("ScrollingFrame", { Position = UDim2.fromOffset(6, 40),
		Size = UDim2.new(1, -12, 0, listHeight), BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 3, CanvasSize = UDim2.fromOffset(0, #options * 30) }, root)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, list)
	local function setOpen(open)
		comp.open = open
		root.Size = open and UDim2.new(closed.X.Scale, closed.X.Offset, 0, 46 + listHeight) or closed
		comp.paint()
	end
	comp.paint = function()
		right.Text = tostring(comp.Value == nil and "Select" or comp.Value) .. (comp.open and "  ▲" or "  ▼")
	end
	for i, option in ipairs(options) do
		local item = new("TextButton", { Text = tostring(option), LayoutOrder = i,
			Size = UDim2.new(1, -4, 0, 30), BackgroundTransparency = 1,
			Font = fontOf(cfg.Font), TextSize = cfg.TextSize or 14,
			TextColor3 = cfg.TextColor or self.theme.Text }, list)
		item.Activated:Connect(function()
			if cfg.Enabled == false then return end
			setOpen(false)
			self:_apply(comp, option)
		end)
	end
	head.Activated:Connect(function()
		if cfg.Enabled ~= false then setOpen(not comp.open) end
	end)
	setOpen(false)
end

function Render.ColorPicker(self, comp)
	local root, head, right = header(self, comp, 40, "")
	local closed = root.Size
	local swatch = new("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(36, 20), BorderSizePixel = 0 }, right)
	corner(swatch)
	local hsv = { comp.Value:ToHSV() }
	local shows = {}
	for i, name in ipairs({ "Hue", "Saturation", "Brightness" }) do
		local y = 40 + (i - 1) * 26
		self:_text(root, name, comp.cfg, { Size = UDim2.fromOffset(80, 24),
			Position = UDim2.fromOffset(10, y), TextSize = 12 })
		shows[i] = self:_bar(comp, root, UDim2.fromOffset(95, y), UDim2.new(1, -107, 0, 24),
			self.theme.Primary, function(r)
				hsv[i] = r
				comp.keepHSV = true
				self:_apply(comp, Color3.fromHSV(hsv[1], hsv[2], hsv[3]))
				comp.keepHSV = false
			end)
	end
	comp.paint = function()
		if not comp.keepHSV then hsv = { comp.Value:ToHSV() } end
		swatch.BackgroundColor3 = comp.Value
		for i = 1, 3 do shows[i](hsv[i]) end
	end
	comp.paint()
	head.Activated:Connect(function()
		comp.open = not comp.open
		root.Size = comp.open and UDim2.new(closed.X.Scale, closed.X.Offset, 0, 122) or closed
	end)
	if comp.open then root.Size = UDim2.new(closed.X.Scale, closed.X.Offset, 0, 122) end
end

function Render.Textbox(self, comp)
	local cfg = comp.cfg
	local root = self:_box(comp, "Frame", 40)
	self:_text(root, cfg.Text or cfg.Name, cfg, { Size = UDim2.new(0.45, -10, 1, 0) })
	local box = new("TextBox", { Position = UDim2.new(0.45, 0, 0, 6), Size = UDim2.new(0.55, -8, 1, -12),
		BackgroundColor3 = self.theme.Background, BorderSizePixel = 0, ClearTextOnFocus = false,
		PlaceholderText = cfg.Placeholder or "Type here", Font = fontOf(cfg.Font),
		TextSize = cfg.TextSize or 14, TextColor3 = cfg.TextColor or self.theme.Text,
		TextEditable = cfg.Enabled ~= false, Text = "" }, root)
	corner(box)
	comp.paint = function() box.Text = tostring(comp.Value) end
	comp.paint()
	box.FocusLost:Connect(function(enter)
		if cfg.Enabled == false then return end
		if cfg.Numeric and not tonumber(box.Text) then return comp.paint() end
		comp.enter = enter
		self:_apply(comp, cfg.Numeric and tonumber(box.Text) or box.Text)
	end)
end
Render.Input = function(self, comp) Render.Textbox(self, comp) end

function Render.Keybind(self, comp)
	local root, head, right = header(self, comp, 40, "")
	comp.paint = function()
		right.Text = comp.listening and "Press a key..." or (comp.Value and comp.Value.Name or "None")
	end
	comp.paint()
	head.Activated:Connect(function()
		if comp.cfg.Enabled == false then return end
		comp.listening = true
		comp.paint()
	end)
end

function Render.Label(self, comp)
	local root = self:_box(comp, "Frame", 28)
	root.BackgroundTransparency = comp.cfg.Transparency or 1
	local label = self:_text(root, "", comp.cfg, { TextWrapped = true })
	comp.paint = function() label.Text = tostring(comp.Value) end
	comp.paint()
end

function Render.Section(self, comp)
	local root = self:_box(comp, "Frame", 28)
	root.BackgroundTransparency = 1
	self:_text(root, comp.cfg.Text or comp.cfg.Name, comp.cfg, {
		Font = Enum.Font.GothamBold, TextSize = comp.cfg.TextSize or 15,
		TextColor3 = comp.cfg.Color or self.theme.Primary })
end

function Render.Separator(self, comp)
	local root = self:_box(comp, "Frame", 2, comp.cfg.Color or self.theme.Muted)
	root.BackgroundTransparency = comp.cfg.Transparency or 0.5
end

---------------------------------------------------------------- values

local VALUE_TYPES = {
	Toggle = "boolean", Slider = "number", ColorPicker = "Color3", Keybind = "EnumItem",
}

function UI:_initial(comp)
	local cfg, t = comp.cfg, comp.Type
	local v = cfg.Default
	if v == nil then v = cfg.DefaultState end
	if v == nil then v = cfg.Value end
	if VALUE_TYPES[t] and typeof(v) ~= VALUE_TYPES[t] then v = nil end
	if t == "Toggle" then return v == true end
	if t == "Slider" then return math.clamp(v or cfg.Min or 0, cfg.Min or 0, cfg.Max or 100) end
	if t == "ColorPicker" then return v or self.theme.Primary end
	if t == "Textbox" or t == "Input" then return v == nil and "" or v end
	if t == "Label" then return v or cfg.Text or cfg.Name end
	return v
end

function UI:_apply(comp, value, silent)
	local t, cfg = comp.Type, comp.cfg
	if VALUE_TYPES[t] and typeof(value) ~= VALUE_TYPES[t] and not (t == "Keybind" and value == nil) then
		return warn("[UI] wrong value type for " .. comp.ID)
	end
	if t == "Slider" then value = math.clamp(value, cfg.Min or 0, cfg.Max or 100) end
	local changed = comp.Value ~= value
	comp.Value = value
	if comp.paint then comp.paint(true) end
	if silent or not changed then return end
	if t == "Toggle" then
		self:_run(value and cfg.OnCallback or cfg.OffCallback)
		self:_run(cfg.StateCallback, value)
		self:_run(cfg.Callback, value)
	elseif t == "Keybind" then
		self:_run(cfg.ChangedCallback, value)
	else
		self:_run(cfg.Callback, value, comp.enter)
	end
end

function UI:_render(comp)
	if comp.frame then comp.frame:Destroy() end
	comp.paint = nil
	Render[comp.Type](self, comp)
	self:_filter()
end

---------------------------------------------------------------- public API

function UI:Add(kind, config)
	if self.dead then return end
	if not Render[kind] then return warn("[UI] unknown component type: " .. tostring(kind)) end
	local cfg = normalize(config)
	self.counter += 1
	local id = tostring(cfg.ID or cfg.Name or (kind .. self.counter))
	if self.components[id] then
		warn("[UI] duplicate ID: " .. id)
		self:Notify({ Title = "Duplicate ID", Text = id })
		return nil
	end
	cfg.Name = cfg.Name or id
	local comp = { ID = id, Type = kind, cfg = cfg, index = self.counter }
	comp.Value = self:_initial(comp)
	self.components[id] = comp
	local ok, err = pcall(self._render, self, comp)
	if not ok then
		if comp.frame then comp.frame:Destroy() end
		self.components[id] = nil
		return warn("[UI] could not create " .. id .. ": " .. tostring(err))
	end
	-- A toggle that starts ON runs its ON callbacks once.
	if kind == "Toggle" and comp.Value then
		self:_run(cfg.OnCallback)
		self:_run(cfg.StateCallback, true)
		self:_run(cfg.Callback, true)
	end
	return setmetatable({ ui = self, ID = id }, Handle)
end

for _, kind in ipairs({ "Button", "Toggle", "Slider", "Dropdown", "Textbox", "Input",
	"Label", "Section", "Separator", "Keybind", "ColorPicker" }) do
	UI["Add" .. kind] = function(self, config) return self:Add(kind, config) end
end

function UI:Set(id, props)
	local comp = self.components[id]
	if not comp then return false end
	local patch = normalize(props)
	patch.ID = nil
	for k, v in pairs(patch) do comp.cfg[k] = v end
	local value = patch.Value
	if value == nil then value = patch.Default end
	if value == nil then value = patch.DefaultState end
	if comp.Type == "Label" and value == nil then value = patch.Text end
	self:_render(comp)
	if value ~= nil then self:_apply(comp, value) end
	return true
end

function UI:GetValue(id)
	local comp = self.components[id]
	if comp then return comp.Value end
end

function UI:SetValue(id, value, silent)
	local comp = self.components[id]
	if comp then self:_apply(comp, value, silent) end
end

function UI:Remove(id)
	local comp = self.components[id]
	if not comp then return false end
	if comp.Type == "Toggle" and comp.Value then self:_apply(comp, false) end
	comp.frame:Destroy()
	self.components[id] = nil
	return true
end

function Handle:Set(props) return self.ui:Set(self.ID, props) end
function Handle:Get() return self.ui:GetValue(self.ID) end
function Handle:SetValue(v, silent) self.ui:SetValue(self.ID, v, silent) end
function Handle:Remove() return self.ui:Remove(self.ID) end

---------------------------------------------------------------- tabs, search, theme

function UI:_tab(id)
	id = id or self.order[1] or "Main"
	if not self.tabs[id] then self:AddTab({ ID = id }) end
	return self.tabs[id]
end

function UI:AddTab(config)
	local id = tostring(config.ID or config.Name)
	if self.tabs[id] then return id end
	local page = new("ScrollingFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
		BorderSizePixel = 0, ScrollBarThickness = 4, CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, Visible = false }, self.pages)
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, page)
	new("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingLeft = UDim.new(0, 2),
		PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 2) }, page)
	local button = new("TextButton", { Text = config.Name or id, AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 1, 0), Font = Enum.Font.GothamMedium, TextSize = 13,
		BorderSizePixel = 0, AutoButtonColor = false, LayoutOrder = #self.order }, self.tabBar)
	new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, button)
	corner(button)
	button.Activated:Connect(function() self:SelectTab(id) end)
	self.tabs[id] = { page = page, button = button }
	table.insert(self.order, id)
	self:SelectTab(self.current or id)
	return id
end

function UI:SelectTab(id)
	if not self.tabs[id] then return end
	self.current = id
	for tabId, tab in pairs(self.tabs) do
		local active = tabId == id
		tab.page.Visible = active
		tab.button.BackgroundColor3 = active and self.theme.Primary or self.theme.Secondary
		tab.button.TextColor3 = active and Color3.new(1, 1, 1) or self.theme.Text
	end
end

function UI:RemoveTab(id)
	local tab = self.tabs[id]
	if not tab then return end
	local doomed = {}
	for cid, comp in pairs(self.components) do
		if comp.frame.Parent == tab.page then table.insert(doomed, cid) end
	end
	for _, cid in ipairs(doomed) do self:Remove(cid) end
	tab.page:Destroy()
	tab.button:Destroy()
	self.tabs[id] = nil
	table.remove(self.order, table.find(self.order, id))
	if self.current == id then
		self.current = nil
		if self.order[1] then self:SelectTab(self.order[1]) end
	end
end

function UI:_filter()
	local query = string.lower(self.search.Text)
	for _, comp in pairs(self.components) do
		if comp.frame and not comp.cfg.Position then
			local label = string.lower(tostring(comp.cfg.Text or comp.cfg.Name))
			comp.frame.Visible = comp.cfg.Visibility ~= false
				and (query == "" or string.find(label, query, 1, true) ~= nil)
		end
	end
end

function UI:_paintWindow()
	local t = self.theme
	self.window.BackgroundColor3 = t.Background
	self.title.TextColor3 = t.Text
	for _, b in ipairs({ self.hideButton, self.closeButton, self.opener }) do
		b.BackgroundColor3 = t.Secondary
		b.TextColor3 = t.Text
	end
	self.search.BackgroundColor3 = t.Secondary
	self.search.TextColor3 = t.Text
	self.search.PlaceholderColor3 = t.Muted
	if self.current then self:SelectTab(self.current) end
end

-- UI:SetTheme("Light", { Primary = Color3.new(1, 0, 0) })
function UI:SetTheme(name, overrides)
	self.theme = table.clone(Themes[name] or Themes.Dark)
	for k, v in pairs(overrides or {}) do
		if self.theme[k] and typeof(v) == "Color3" then self.theme[k] = v end
	end
	self:_paintWindow()
	for _, comp in pairs(self.components) do self:_render(comp) end
end

function UI:Notify(data)
	if self.dead then return end
	local card = new("Frame", { Size = UDim2.new(1, 0, 0, 58), BackgroundColor3 = self.theme.Secondary,
		BorderSizePixel = 0 }, self.toasts)
	corner(card)
	self:_text(card, data.Title or "Notice", {}, { Font = Enum.Font.GothamBold,
		Size = UDim2.new(1, -20, 0, 24), Position = UDim2.fromOffset(10, 3) })
	self:_text(card, data.Text or "", { TextSize = 12 }, { TextWrapped = true,
		Size = UDim2.new(1, -20, 0, 28), Position = UDim2.fromOffset(10, 27) })
	task.delay(data.Duration or 3, function() card:Destroy() end)
end

function UI:SetVisible(visible)
	self.window.Visible = visible
	self.opener.Visible = not visible
end

function UI:Destroy()
	if self.dead then return end
	-- Turn active toggles off so their features stop.
	for _, comp in pairs(self.components) do
		if comp.Type == "Toggle" and comp.Value then self:_apply(comp, false) end
	end
	self.dead = true
	for _, c in ipairs(self.conns) do c:Disconnect() end
	table.clear(self.conns)
	table.clear(self.components)
	self.drag = nil
	self.gui:Destroy()
	self:_run(self.onDestroy)
end

---------------------------------------------------------------- construction

local function guiParent()
	if gethui then return gethui() end
	local ok, core = pcall(function()
		local c = game:GetService("CoreGui")
		local probe = Instance.new("Folder")
		probe.Parent = c
		probe:Destroy()
		return c
	end)
	return ok and core or Players.LocalPlayer:WaitForChild("PlayerGui")
end

function Library.new(options)
	options = options or {}
	local self = setmetatable({ components = {}, tabs = {}, order = {}, conns = {}, counter = 0 }, UI)
	self.theme = table.clone(Themes[options.Theme] or Themes.Dark)
	if typeof(options.Primary) == "Color3" then self.theme.Primary = options.Primary end
	if typeof(options.Secondary) == "Color3" then self.theme.Secondary = options.Secondary end

	self.gui = new("ScreenGui", { Name = "ModularUI", ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 100 }, guiParent())

	local camera = workspace.CurrentCamera
	local wanted = typeof(options.Size) == "Vector2" and options.Size or Vector2.new(420, 340)
	local function fitted()
		local vp = camera.ViewportSize
		return math.min(wanted.X, vp.X - 20), math.min(wanted.Y, vp.Y - 60)
	end
	local w, h = fitted()

	self.window = new("Frame", { AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, -h / 2), Size = UDim2.fromOffset(w, h),
		BorderSizePixel = 0, ClipsDescendants = true }, self.gui)
	corner(self.window, UDim.new(0, 12))

	local bar = new("Frame", { Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1,
		Active = true }, self.window)
	self.title = new("TextLabel", { Text = options.Title or "Control panel", BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -90, 1, 0) }, bar)
	local function small(text, x)
		local b = new("TextButton", { Text = text, Position = UDim2.new(1, x, 0, 6),
			Size = UDim2.fromOffset(30, 28), Font = Enum.Font.GothamBold, TextSize = 16,
			BorderSizePixel = 0 }, bar)
		corner(b)
		return b
	end
	self.hideButton = small("–", -72)
	self.closeButton = small("×", -36)

	self.opener = new("TextButton", { Text = "Open UI", Size = UDim2.fromOffset(80, 32),
		Position = UDim2.new(0, 10, 0.5, 0), Visible = false, Font = Enum.Font.GothamBold,
		TextSize = 13, BorderSizePixel = 0 }, self.gui)
	corner(self.opener)

	self.search = new("TextBox", { Position = UDim2.fromOffset(10, 42), Size = UDim2.new(1, -20, 0, 28),
		PlaceholderText = "Search this tab", Text = "", ClearTextOnFocus = false,
		Font = Enum.Font.Gotham, TextSize = 13, BorderSizePixel = 0 }, self.window)
	corner(self.search)

	self.tabBar = new("ScrollingFrame", { Position = UDim2.fromOffset(10, 76), Size = UDim2.new(1, -20, 0, 30),
		BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0, CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X }, self.window)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder }, self.tabBar)

	self.pages = new("Frame", { Position = UDim2.fromOffset(10, 114), Size = UDim2.new(1, -20, 1, -124),
		BackgroundTransparency = 1 }, self.window)

	self.toasts = new("Frame", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -10, 1, -10),
		Size = UDim2.new(0, 240, 1, -20), BackgroundTransparency = 1, ZIndex = 10 }, self.gui)
	new("UIListLayout", { VerticalAlignment = Enum.VerticalAlignment.Bottom,
		Padding = UDim.new(0, 6) }, self.toasts)

	self:_paintWindow()

	bar.InputBegan:Connect(function(input)
		if not isPress(input) then return end
		local start, origin = input.Position, self.window.Position
		self:_startDrag(input, function(pos)
			local d = pos - start
			self.window.Position = origin + UDim2.fromOffset(d.X, d.Y)
		end)
	end)
	self.hideButton.Activated:Connect(function() self:SetVisible(false) end)
	self.opener.Activated:Connect(function() self:SetVisible(true) end)
	self.closeButton.Activated:Connect(function() self:Destroy() end)

	self:_connect(self.search:GetPropertyChangedSignal("Text"), function() self:_filter() end)
	self:_connect(camera:GetPropertyChangedSignal("ViewportSize"), function()
		local nw, nh = fitted()
		self.window.Size = UDim2.fromOffset(nw, nh)
		self.window.Position = UDim2.new(0.5, 0, 0.5, -nh / 2)
	end)
	self:_connect(UIS.InputChanged, function(input)
		local d = self.drag
		if d and (input == d.input or (input.UserInputType == Enum.UserInputType.MouseMovement
			and d.input.UserInputType == Enum.UserInputType.MouseButton1)) then
			d.move(input.Position)
		end
	end)
	self:_connect(UIS.InputEnded, function(input)
		local d = self.drag
		if d and (input == d.input or (input.UserInputType == Enum.UserInputType.MouseButton1
			and d.input.UserInputType == Enum.UserInputType.MouseButton1)) then
			self.drag = nil
			if d.done then d.done() end
		end
	end)
	self:_connect(UIS.InputBegan, function(input, processed)
		if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
		for _, comp in pairs(self.components) do
			if comp.listening then
				comp.listening = false
				local key = input.KeyCode
				if key == Enum.KeyCode.Backspace then key = nil end
				self:_apply(comp, key)
				return
			end
		end
		if processed or UIS:GetFocusedTextBox() then return end
		if input.KeyCode == (options.ToggleKey or Enum.KeyCode.RightShift) then
			self:SetVisible(not self.window.Visible)
		end
		for _, comp in pairs(self.components) do
			if comp.Type == "Keybind" and comp.Value == input.KeyCode and comp.cfg.Enabled ~= false then
				self:_run(comp.cfg.Callback, comp.Value)
			end
		end
	end)

	return self
end

-- Add your own component type: fn(ui, comp) must call ui:_box(comp, ...)
function Library.RegisterComponent(kind, fn)
	Render[kind] = fn
end

return Library
