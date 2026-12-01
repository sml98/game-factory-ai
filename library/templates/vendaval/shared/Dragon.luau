--!strict
local Catalog = require(script.Parent.Catalog)

local Dragon = {}
type Shape = {piece: BasePart, offset: CFrame, wing: number, tail: number, head: boolean}
type Appearance = {name: string, personality: string, primary: string, accent: string, slots: {[string]: string}}
export type Rig = {model: Model, root: BasePart, pose: (CFrame, number, number, boolean) -> ()}

local function rgb(id: string): Color3
	local values = Catalog.palette[id] or Catalog.palette.indigo
	return Color3.fromRGB(values[1], values[2], values[3])
end

function Dragon.create(parent: Instance, id: string, style: string, appearance: Appearance, clientPreview: boolean?): Rig
	local bodyColor = rgb(appearance.primary)
	local accent = rgb(appearance.accent)
	local skin = appearance.slots.skin
	if skin == "obsidiana" then bodyColor = bodyColor:Lerp(Color3.fromRGB(24, 21, 35), 0.64) end
	if skin == "tempestade" then accent = accent:Lerp(Color3.fromRGB(164, 212, 255), 0.38) end
	local length = if style == "serpentino" then 1.27 else 1
	local breadth = if style == "colosso" then 1.28 else 1
	local wingspan = if style == "asa-larga" then 1.36 else 1
	if appearance.slots.wings == "asas-prisma" then wingspan *= 1.15 end
	local dark = bodyColor:Lerp(Color3.fromRGB(18, 16, 38), 0.4)
	local shapes: {Shape} = {}
	local model = Instance.new("Model")
	model.Name = id
	model:SetAttribute("VendavalStyle", style)
	model:SetAttribute("VendavalColor", appearance.primary)
	model:SetAttribute("VendavalAccent", appearance.accent)
	model:SetAttribute("VendavalTemperament", appearance.personality)
	for _, slot in {"skin", "horns", "wings", "tail"} do
		model:SetAttribute("Vendaval_" .. slot, appearance.slots[slot])
	end

	local function mesh(name: string, size: Vector3, offset: CFrame, color: Color3, kind: string?, wing: number?, tail: number?, head: boolean?): BasePart
		local piece: BasePart
		if kind == "wedge" then piece = Instance.new("WedgePart")
		else
			local brick = Instance.new("Part")
			if kind == "ball" then brick.Shape = Enum.PartType.Ball end
			piece = brick
		end
		piece.Name = name
		piece.Anchored = true
		piece.CanCollide = false
		piece.CanTouch = false
		piece.CanQuery = false
		piece.Color = color
		piece.Size = size
		piece.Material = if kind == "light" then Enum.Material.Neon else Enum.Material.SmoothPlastic
		piece.CFrame = offset
		piece.Parent = model
		table.insert(shapes, {piece = piece, offset = offset, wing = wing or 0, tail = tail or 0, head = head == true})
		return piece
	end

	local root = mesh("Mount", Vector3.new(1, 1, 1), CFrame.identity, dark)
	root.Transparency = 1
	model.PrimaryPart = root
	mesh("Chest", Vector3.new(4.3 * breadth, 3.1, 5.6 * length), CFrame.new(0, 0, 0.1), bodyColor, "ball")
	mesh("Belly", Vector3.new(3.5 * breadth, 2.3, 4.3 * length), CFrame.new(0, -0.77, -0.4), dark, "ball")
	mesh("Neck", Vector3.new(2.8 * breadth, 2.6, 3.9), CFrame.new(0, 0.75, -2.45 * length) * CFrame.Angles(math.rad(20), 0, 0), bodyColor, "ball", nil, nil, true)
	mesh("Head", Vector3.new(3.05 * breadth, 2.45, 3.5), CFrame.new(0, 1.72, -4.2 * length), bodyColor, "ball", nil, nil, true)
	mesh("Jaw", Vector3.new(2.45 * breadth, 1.26, 2.5), CFrame.new(0, 1.15, -5.1 * length), dark, "ball", nil, nil, true)

	for _, sign in {-1, 1} do
		local side = if sign < 0 then "L" else "R"
		local horn = appearance.slots.horns == "chifres-coroa"
		mesh(side .. "Horn", Vector3.new(0.62, if horn then 2.7 else 1.8, 0.7),
			CFrame.new(0.92 * sign * breadth, if horn then 3.25 else 2.86, -3.8 * length) * CFrame.Angles(math.rad(20), 0, -sign * math.rad(25)), accent, "wedge", nil, nil, true)
		if horn then
			mesh(side .. "Crown", Vector3.new(0.44, 1.6, 0.55),
				CFrame.new(1.53 * sign * breadth, 2.94, -3.9 * length) * CFrame.Angles(0, 0, -sign * math.rad(31)), accent, "wedge", nil, nil, true)
		end
		mesh(side .. "Eye", Vector3.new(0.34, 0.35, 0.76), CFrame.new(1.36 * sign * breadth, 1.86, -4.62 * length), Color3.fromRGB(249, 234, 179), "light", nil, nil, true)
		mesh(side .. "Foreleg", Vector3.new(1.25, 1.25, 3.1), CFrame.new(1.75 * sign * breadth, -0.94, -1.55) * CFrame.Angles(-0.25, 0.3 * sign, 0), dark, "ball")
		mesh(side .. "Hindleg", Vector3.new(1.55, 1.55, 3.2), CFrame.new(1.74 * sign * breadth, -0.96, 1.65) * CFrame.Angles(0.42, -0.25 * sign, 0), bodyColor, "ball")
		mesh(side .. "Arm", Vector3.new(5.9 * wingspan, 0.57, 1.1), CFrame.new(4.16 * sign * wingspan, 0.66, -0.63) * CFrame.Angles(0, 0.15 * sign, 0), dark, "ball", sign)
		local wing = mesh(side .. "Membrane", Vector3.new(6.6 * wingspan, 0.27, 4.3), CFrame.new(5.4 * sign * wingspan, 0.62, 0.55) * CFrame.Angles(0, (if sign < 0 then 0 else math.pi) + 0.23 * sign, 0), accent, "wedge", sign)
		if appearance.slots.wings == "asas-prisma" then
			wing.Material = Enum.Material.Glass
			wing.Transparency = 0.19
		end
		mesh(side .. "Wingtip", Vector3.new(4.7 * wingspan, 0.34, 1.8), CFrame.new(7.7 * sign * wingspan, 0.57, 0.93) * CFrame.Angles(0, (if sign < 0 then math.pi else 0) - 0.31 * sign, 0), bodyColor, "wedge", sign)
	end
	for i = 1, 5 do
		local taper = 1.88 - i * 0.25
		mesh("Tail" .. i, Vector3.new(taper, taper, 2.1 * length), CFrame.new(0, 0.28 - i * 0.17, (1.96 + i * 0.96) * length), bodyColor, "ball", nil, i)
	end
	if appearance.slots.tail == "cauda-meteoro" then
		mesh("TailCrest", Vector3.new(1.42, 1.92, 1.35), CFrame.new(0, 0, 7.4 * length) * CFrame.Angles(-0.2, 0, 0), accent, "wedge", nil, 5)
	end
	for i = 1, 5 do
		local kind = if skin == "aurora" or skin == "tempestade" then "light" else "wedge"
		local h = if skin == "obsidiana" then 1.44 else 0.92
		mesh("Scale" .. i, Vector3.new(0.69, h, 0.9), CFrame.new(0, 1.44, (-1.88 + i * 0.79) * length), accent, kind)
	end

	if not clientPreview then
		local first = Instance.new("Attachment")
		first.Position = Vector3.new(-0.4, 0, 2.8)
		first.Parent = root
		local second = Instance.new("Attachment")
		second.Position = Vector3.new(0.4, 0, 2.8)
		second.Parent = root
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = first, second
		trail.Lifetime = if appearance.slots.trail == "rastro-natural" then 0.18 else 0.58
		trail.Color = ColorSequence.new(if appearance.slots.trail == "rastro-brasa" then Color3.fromRGB(255, 111, 42)
			elseif appearance.slots.trail == "rastro-nevoa" then Color3.fromRGB(166, 229, 246) else accent)
		trail.LightEmission = 0.7
		trail.Transparency = NumberSequence.new(0.26, 1)
		trail.FaceCamera = true
		trail.Parent = root
		local tag = Instance.new("BillboardGui")
		tag.Adornee = root
		tag.Size = UDim2.fromOffset(164, 26)
		tag.StudsOffset = Vector3.new(0, 6, 0)
		tag.MaxDistance = 85
		tag.Parent = root
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = appearance.name
		label.Font = Enum.Font.GothamBold
		label.TextSize = 15
		label.TextColor3 = Color3.fromRGB(242, 245, 255)
		label.TextStrokeTransparency = 0.25
		label.Parent = tag
	end
	model.Parent = parent

	local function pose(frame: CFrame, time: number, bank: number, flying: boolean)
		local pace = if appearance.personality == "ousado" then 6.4 elseif appearance.personality == "sereno" then 3.7 else 4.8
		local flap = math.sin(time * pace) * (if flying then 0.31 else 0.12)
		local nod = if appearance.personality == "curioso" then math.sin(time * 2.1) * 0.16 else 0
		local motion = frame * CFrame.Angles(0, 0, bank)
		for _, shape in shapes do
			local offset = shape.offset
			if shape.wing ~= 0 then offset = CFrame.Angles(0, 0, flap * shape.wing) * offset end
			if shape.tail > 0 then offset *= CFrame.new(math.sin(time * 4 - shape.tail * 0.6) * 0.19 * shape.tail, 0, 0) end
			if shape.head then offset = CFrame.Angles(nod * 0.3, nod, 0) * offset end
			shape.piece.CFrame = motion * offset
		end
	end
	return {model = model, root = root, pose = pose}
end

return Dragon
