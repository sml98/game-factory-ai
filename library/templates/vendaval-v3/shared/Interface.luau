--!strict
local Gui = {}
local ink = Color3.fromRGB(21, 26, 38)
local parchment = Color3.fromRGB(247, 224, 184)
local brass = Color3.fromRGB(176, 141, 83)
local chalk = Color3.fromRGB(207, 213, 219)

local function corner(item: Instance, radius: number)
	local shape = Instance.new("UICorner")
	shape.CornerRadius = UDim.new(0, radius)
	shape.Parent = item
end

function Gui.panel(parent: Instance, size: UDim2, point: UDim2, radius: number?): Frame
	local panel = Instance.new("Frame")
	panel.BackgroundColor3 = ink
	panel.BackgroundTransparency = 0.10
	panel.BorderSizePixel = 0
	panel.Position, panel.Size = point, size
	panel.Parent = parent
	corner(panel, radius or 13)
	local outline = Instance.new("UIStroke")
	outline.Color, outline.Thickness, outline.Transparency = brass, 1.2, 0.18
	outline.Parent = panel
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(Color3.fromRGB(226, 239, 255), Color3.fromRGB(101, 117, 151))
	gradient.Rotation = 104
	gradient.Parent = panel
	return panel
end

function Gui.text(parent: Instance, value: string, size: UDim2, pos: UDim2, pointSize: number, formal: boolean?): TextLabel
	local label = Instance.new("TextLabel")
	label.Size, label.Position = size, pos
	label.BackgroundTransparency = 1
	label.Font = if formal then Enum.Font.Garamond else Enum.Font.GothamMedium
	label.TextSize = pointSize
	label.Text = value
	label.TextColor3 = if formal then parchment else chalk
	label.Parent = parent
	return label
end

function Gui.button(parent: Instance, value: string, size: UDim2, at: UDim2, action: () -> ()): TextButton
	local button = Instance.new("TextButton")
	button.Size, button.Position = size, at
	local baseColor = Color3.fromRGB(49, 56, 71)
	local hoverColor = Color3.fromRGB(67, 77, 98)
	button.BackgroundColor3 = baseColor
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Text = value
	button.TextSize = 14
	button.TextColor3 = parchment
	button.Font = Enum.Font.GothamMedium
	button.Parent = parent
	corner(button, 8)
	local border = Instance.new("UIStroke")
	border.Color, border.Thickness = brass, 0.8
	border.Parent = button
	button.MouseEnter:Connect(function()
		if button.BackgroundColor3 == baseColor then button.BackgroundColor3 = hoverColor end
	end)
	button.MouseLeave:Connect(function()
		if button.BackgroundColor3 == hoverColor then button.BackgroundColor3 = baseColor end
	end)
	button.Activated:Connect(action)
	return button
end

function Gui.bar(parent: Instance, pos: UDim2, color: Color3): Frame
	local backing = Instance.new("Frame")
	backing.Position = pos
	backing.Size = UDim2.new(1, -34, 0, 7)
	backing.BorderSizePixel = 0
	backing.BackgroundColor3 = Color3.fromRGB(59, 64, 74)
	backing.Parent = parent
	corner(backing, 6)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = color
	fill.Parent = backing
	corner(fill, 6)
	return fill
end

local function line(parent: Instance, a: Vector2, b: Vector2, color: Color3)
	local center = (a + b) / 2
	local delta = b - a
	local edge = Instance.new("Frame")
	edge.BackgroundColor3 = color
	edge.BorderSizePixel = 0
	edge.AnchorPoint = Vector2.new(0.5, 0.5)
	edge.Position = UDim2.fromOffset(center.X, center.Y)
	edge.Size = UDim2.fromOffset(delta.Magnitude, 1.4)
	edge.Rotation = math.deg(math.atan2(delta.Y, delta.X))
	edge.Parent = parent
end

local function dot(parent: Instance, size: number, color: Color3): Frame
	local point = Instance.new("Frame")
	point.AnchorPoint = Vector2.new(0.5, 0.5)
	point.Size = UDim2.fromOffset(size, size)
	point.BackgroundColor3 = color
	point.BorderSizePixel = 0
	point.Parent = parent
	corner(point, size)
	return point
end

local function mapAt(position: Vector3): Vector2
	return Vector2.new((position.X + 340) / 7.5 + 16, (position.Z + 785) / 7.5 + 18)
end

function Gui.hud(parent: Instance, gates: {any}, symbols: any, skillAction: (number) -> (), boostAction: () -> ())
	local layer = Instance.new("Frame")
	layer.Name = "RaceHUD"
	layer.Size = UDim2.fromScale(1, 1)
	layer.BackgroundTransparency = 1
	layer.Visible = false
	layer.Parent = parent
	local standings = Gui.panel(layer, UDim2.fromOffset(287, 64), UDim2.new(0.5, -143, 0, 13))
	local rank = Gui.text(standings, "1 / 1", UDim2.fromOffset(72, 42), UDim2.fromOffset(5, 9), 25, true)
	local time = Gui.text(standings, "0:00.00", UDim2.fromOffset(106, 44), UDim2.fromOffset(90, 9), 25, true)
	local lap = Gui.text(standings, "Volta 1 / 2", UDim2.fromOffset(83, 40), UDim2.fromOffset(201, 11), 13)
	local stats = Gui.panel(layer, UDim2.fromOffset(240, 84), UDim2.new(0, 20, 1, -106))
	local speed = Gui.text(stats, "", UDim2.new(1, -27, 0, 21), UDim2.fromOffset(13, 3), 15)
	speed.TextXAlignment = Enum.TextXAlignment.Left
	local air = Gui.bar(stats, UDim2.fromOffset(17, 27), Color3.fromRGB(228, 173, 95))
	local charge = Gui.text(stats, "", UDim2.new(1, -27, 0, 21), UDim2.fromOffset(13, 38), 13)
	charge.TextXAlignment = Enum.TextXAlignment.Left
	local stamina = Gui.bar(stats, UDim2.fromOffset(17, 63), Color3.fromRGB(121, 185, 191))
	local map = Gui.panel(layer, UDim2.fromOffset(126, 158), UDim2.new(1, -146, 0, 25))
	local pretty = {}
	for i, gate in gates do pretty[i] = mapAt(gate[1].frame.Position) end
	for i, at in pretty do
		line(map, at, pretty[i % #pretty + 1], brass)
		dot(map, 3, parchment).Position = UDim2.fromOffset(at.X, at.Y)
	end
	local mapRacer = dot(map, 7, Color3.fromRGB(102, 235, 194))
	local target = dot(map, 6, Color3.fromRGB(241, 172, 85))
	local powers = Gui.panel(layer, UDim2.fromOffset(284, 89), UDim2.new(0.5, -142, 1, -109))
	powers.AnchorPoint = Vector2.new(0.5, 1)
	local powersScale = Instance.new("UIScale")
	powersScale.Parent = powers
	local slots = {}
	for i = 1, 3 do
		local b = Gui.button(powers, "", UDim2.fromOffset(54, 54), UDim2.fromOffset(11 + (i - 1) * 62, 9), function() skillAction(i) end)
		corner(b, 40)
		local art = Instance.new("ImageLabel")
		art.Size = UDim2.fromOffset(37, 37)
		art.Position = UDim2.new(0.5, -18, 0.5, -18)
		art.BackgroundTransparency = 1
		art.Parent = b
		local count = Gui.text(b, "", UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), 18, true)
		count.TextStrokeTransparency = 0.12
		local ring = {}
		for wedge = 1, 16 do
			local segment = dot(b, 3, Color3.fromRGB(242, 216, 155))
			local angle = (wedge - 1) / 16 * math.pi * 2
			segment.Position = UDim2.fromOffset(27 + 24 * math.sin(angle), 27 - 24 * math.cos(angle))
			ring[wedge] = segment
		end
		local caption = Gui.text(powers, tostring(i), UDim2.fromOffset(55, 18), UDim2.fromOffset(10 + (i - 1) * 62, 65), 12)
		slots[i] = {art = art, count = count, ring = ring, caption = caption}
	end
	local boost = Gui.button(powers, "Boost", UDim2.fromOffset(66, 45), UDim2.fromOffset(205, 15), boostAction)
	local burst = symbols.icon("golden_wings")
	if burst then
		local art = Instance.new("ImageLabel")
		art.ImageContent = burst
		art.BackgroundTransparency = 1
		art.Size = UDim2.fromOffset(20, 20)
		art.Position = UDim2.fromOffset(22, -11)
		art.Parent = boost
	end
	local boostHint = Gui.text(powers, "Espaço", UDim2.fromOffset(65, 18), UDim2.fromOffset(205, 65), 11)
	local signal = Gui.text(layer, "", UDim2.new(0.78, 0, 0, 58), UDim2.new(0.11, 0, 0.17, 0), 27, true)
	signal.TextStrokeTransparency = 0.35
	local loadout = {}
	local function setup(powersInfo: {any})
		loadout = powersInfo
		for i, power in powersInfo do
			local place = slots[i]
			local icon = symbols.icon(power.icon)
			if icon then place.art.ImageContent = icon end
			place.count.Text = ""
			place.caption.Text = tostring(i)
		end
	end
	local function showProgress(state: any, position: number, field: number, ready: {number}, now: number)
		local seconds = math.max(0, state.clock)
		time.Text = string.format("%d:%05.2f", math.floor(seconds / 60), seconds % 60)
		lap.Text = string.format("Volta %d / 2", math.min(state.lap, 2))
		rank.Text = string.format("%d / %d", position, field)
		speed.Text = string.format("%03d studs/s", math.round(state.speed))
		charge.Text = string.format("Energia  %d%%", math.round(state.energy))
		air.Size = UDim2.fromScale(math.clamp(state.speed / 155, 0, 1), 1)
		stamina.Size = UDim2.fromScale(state.energy / 100, 1)
		local own = mapAt(state.position)
		mapRacer.Position = UDim2.fromOffset(own.X, own.Y)
		mapRacer.Visible = own.X >= 3 and own.X <= 123 and own.Y >= 3 and own.Y <= 155
		local gateAt = pretty[state.gate]
		target.Position = UDim2.fromOffset(gateAt.X, gateAt.Y)
		for i, slot in slots do
			local secondsLeft = math.max(0, (ready[i] or 0) - now)
			slot.count.Text = if secondsLeft > 0 then tostring(math.ceil(secondsLeft)) else ""
			slot.art.ImageTransparency = if secondsLeft > 0 then 0.58 else 0
			for j, segment in slot.ring do
				segment.Visible = secondsLeft == 0 or j / #slot.ring <= 1 - secondsLeft / (loadout[i] and loadout[i].cooldown or 1)
			end
		end
	end
	local function layout(view: Vector2, touch: boolean)
		local compact = view.X < 800 or touch
		stats.Position = if compact then UDim2.new(0, 16, 0, 103) else UDim2.new(0, 20, 1, -106)
		stats.Size = UDim2.fromOffset(if compact then 145 else 240, 84)
		powers.AnchorPoint = Vector2.new(if compact then 1 else 0.5, 1)
		powers.Position = if compact then UDim2.new(1, -16, 1, -16) else UDim2.new(0.5, 0, 1, -20)
		powersScale.Scale = if view.X < 455 then 0.72 else 1
		boostHint.Visible = not touch
		map.Position = if compact then UDim2.new(1, -136, 0, 98) else UDim2.new(1, -146, 0, 25)
		map.Visible = view.X >= 450
	end
	return {layer = layer, setup = setup, progress = showProgress, signal = signal, layout = layout}
end

return Gui
