--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AssetService = game:GetService("AssetService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local world = workspace:WaitForChild("FactoryScene")
local shared = ReplicatedStorage:WaitForChild("VendavalV3Shared")
local sources = require(shared.Art.Scenery)
local collection = require(shared.Collection)
local Models = require(shared.Models)
local WingsArt = require(shared.WingsArt)
local Audio = require(shared.Audio)
local area = Instance.new("Folder")
area.Name = "V3ClientWorld"
area.Parent = workspace
local templates = {}

local function scenery(key: string): MeshPart?
	if templates[key] ~= nil then return templates[key] or nil end
	local source = sources[key]
	local editable = AssetService:CreateEditableMesh()
	if not source or not editable then templates[key] = false; return nil end
	local vertices, colors = {}, {}
	for i = 1, #source.positions, 3 do
		vertices[(i + 2) / 3] = editable:AddVertex(Vector3.new(source.positions[i], source.positions[i + 1], source.positions[i + 2]))
	end
	for i, tint in source.palette do colors[i] = editable:AddColor(Color3.fromRGB(table.unpack(tint)), 1) end
	for _, face in source.triangles do
		local color = colors[face[4] + 1]
		local triangle = editable:AddTriangle(vertices[face[1] + 1], vertices[face[2] + 1], vertices[face[3] + 1])
		editable:SetFaceColors(triangle, {color, color, color})
	end
	local result, content = AssetService:CreateDataModelContentAsync(Content.fromObject(editable))
	editable:Destroy()
	assert(result == Enum.CreateContentResult.Success, "Falha no conteúdo do cenário")
	local part = AssetService:CreateMeshPartAsync(content, {CollisionFidelity = Enum.CollisionFidelity.Box})
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Material = Enum.Material.Slate
	part.DoubleSided = true
	templates[key] = part
	return part
end

local function pointLight(marker: Instance, color: Color3, range: number?, brightness: number?)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range or 24
	light.Brightness = brightness or 1.85
	light.Parent = marker
	return light
end

local siteNames = {
	Stable = "Baia dos Dragões",
	Workshop = "Oficina do Seleiro",
	Practice = "Pátio de Voo",
	Race = "Portal da Regata",
	Ranking = "Galeria dos Campeões",
	Powers = "Salão dos Elementos",
	Hearth = "Varanda das Lanternas",
	Credits = "Jardim dos Cronistas",
	Nursery = "Berçário de Ovos",
	Wings = "Vitrine de Asas",
}

local function propPart(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, transparency: number?)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cf
	part.Color = color
	part.Material = material
	part.Transparency = transparency or 0
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part.Parent = area
	return part
end

local function decorateLantern(marker: BasePart)
	local cf, sz = marker.CFrame, marker.Size
	local iron = Color3.fromRGB(36, 40, 50)
	propPart("LanternBase", Vector3.new(sz.X * 1.28, 0.24, sz.Z * 1.28), cf * CFrame.new(0, -sz.Y * 0.5 - 0.1, 0), iron, Enum.Material.Metal)
	propPart("LanternCap", Vector3.new(sz.X * 1.34, 0.28, sz.Z * 1.34), cf * CFrame.new(0, sz.Y * 0.5 + 0.12, 0), iron, Enum.Material.Metal)
	propPart("LanternFinial", Vector3.new(sz.X * 0.65, 0.34, sz.Z * 0.65), cf * CFrame.new(0, sz.Y * 0.5 + 0.38, 0), Color3.fromRGB(196, 152, 86), Enum.Material.Metal)
	for _, sx in {-1, 1} do
		for _, szSign in {-1, 1} do
			propPart("LanternStrut", Vector3.new(0.14, sz.Y + 0.16, 0.14),
				cf * CFrame.new(sx * sz.X * 0.5, 0, szSign * sz.Z * 0.5), iron, Enum.Material.Metal)
		end
	end
end

local function decorateBanner(marker: BasePart)
	local cf, sz = marker.CFrame, marker.Size
	local gold = Color3.fromRGB(204, 160, 88)
	local wood = Color3.fromRGB(78, 52, 38)
	local width = math.max(sz.X, sz.Z)
	local depth = math.min(sz.X, sz.Z)
	local alongZ = sz.Z > sz.X
	local rodSize = if alongZ then Vector3.new(0.34, 0.34, width + 1.1) else Vector3.new(width + 1.1, 0.34, 0.34)
	local trimSize = if alongZ then Vector3.new(depth + 0.12, 0.36, width + 0.12) else Vector3.new(width + 0.12, 0.36, depth + 0.12)
	propPart("BannerRod", rodSize, cf * CFrame.new(0, sz.Y * 0.5 + 0.15, 0), wood, Enum.Material.Wood)
	propPart("BannerTrimTop", trimSize, cf * CFrame.new(0, sz.Y * 0.5 - 0.22, 0), gold, Enum.Material.Metal)
	propPart("BannerTrimBot", trimSize, cf * CFrame.new(0, -sz.Y * 0.5 + 0.22, 0), gold, Enum.Material.Metal)
	local topY = cf.Position.Y + sz.Y * 0.5 + 0.45
	local groundY = 82.0
	local mastH = math.max(4, topY - groundY)
	local offsetBack = if alongZ then Vector3.new(0.28, 0, 0) else Vector3.new(0, 0, -0.28)
	local mastPos = Vector3.new(cf.Position.X, groundY + mastH * 0.5, cf.Position.Z) + offsetBack
	propPart("BannerMast", Vector3.new(0.45, mastH, 0.45), CFrame.new(mastPos), wood, Enum.Material.Wood)
	propPart("BannerPlinth", Vector3.new(1.5, 0.9, 1.5), CFrame.new(mastPos.X, groundY + 0.45, mastPos.Z), Color3.fromRGB(64, 68, 82), Enum.Material.Slate)
	propPart("BannerFinial", Vector3.new(0.65, 0.7, 0.65), CFrame.new(mastPos.X, topY + 0.2, mastPos.Z), gold, Enum.Material.Metal)
end

local fountainCrystal: BasePart? = nil
local fountainCrystalBase = CFrame.identity
local function decorateFountain(marker: BasePart)
	local cf, sz = marker.CFrame, marker.Size
	local gold = Color3.fromRGB(196, 154, 86)
	local stoneColor = Color3.fromRGB(72, 78, 96)
	propPart("FountainTier", Vector3.new(sz.X * 0.62, 1.4, sz.Z * 0.62), cf * CFrame.new(0, sz.Y * 0.5 + 0.7, 0), stoneColor, Enum.Material.Slate)
	propPart("FountainRim", Vector3.new(sz.X + 2.8, 0.55, sz.Z + 2.8), cf * CFrame.new(0, sz.Y * 0.5 - 0.15, 0), gold, Enum.Material.Metal)
	local water = propPart("FountainPool", Vector3.new(sz.X + 2.0, 0.42, sz.Z + 2.0), cf * CFrame.new(0, sz.Y * 0.5 + 0.12, 0), Color3.fromRGB(96, 206, 238), Enum.Material.Neon, 0.35)
	pointLight(water, Color3.fromRGB(115, 220, 255), 34, 2.2)
	local crystal = propPart("FountainCrystal", Vector3.new(2.2, 3.6, 2.2), cf * CFrame.new(0, sz.Y * 0.5 + 4.4, 0) * CFrame.Angles(0.25, 0.5, 0.25), Color3.fromRGB(118, 228, 255), Enum.Material.Neon, 0.12)
	fountainCrystal = crystal
	fountainCrystalBase = crystal.CFrame
	local mist = Instance.new("ParticleEmitter")
	mist.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	mist.Color = ColorSequence.new(Color3.fromRGB(156, 236, 255), Color3.fromRGB(255, 224, 168))
	mist.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0.1)})
	mist.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1)})
	mist.Lifetime = NumberRange.new(1.0, 1.8)
	mist.Speed = NumberRange.new(2.5, 6)
	mist.SpreadAngle = Vector2.new(40, 40)
	mist.Rate = 22
	mist.Parent = water
end

local function decorateDais(marker: BasePart, speciesKey: string)
	local cf, sz = marker.CFrame, marker.Size
	local color = if speciesKey == "Fire" then Color3.fromRGB(246, 128, 62)
		elseif speciesKey == "Ice" then Color3.fromRGB(96, 224, 246)
		else Color3.fromRGB(178, 134, 255)
	for _, sign in {-1, 1} do
		propPart("DaisRuneEW", Vector3.new(sz.X + 0.4, 0.24, 0.45), cf * CFrame.new(0, sz.Y * 0.5 + 0.06, sign * sz.Z * 0.48), color, Enum.Material.Neon)
		propPart("DaisRuneNS", Vector3.new(0.45, 0.24, sz.Z + 0.4), cf * CFrame.new(sign * sz.X * 0.48, sz.Y * 0.5 + 0.06, 0), color, Enum.Material.Neon)
	end
end

local function decorateDragonBackdrop(frame: CFrame, speciesKey: string)
	local accent = collection.dragons[speciesKey].color
	local rawBack = frame * CFrame.new(0, 0, 10.6)
	local daisTop = 82.8
	local grounded = CFrame.new(rawBack.Position.X, daisTop + 5.5, rawBack.Position.Z) * rawBack.Rotation
	propPart("DragonCrestPlinth", Vector3.new(12.2, 1.0, 2.4), CFrame.new(rawBack.Position.X, daisTop + 0.5, rawBack.Position.Z) * rawBack.Rotation, Color3.fromRGB(48, 52, 66), Enum.Material.Slate)
	propPart("DragonCrest", Vector3.new(10.8, 10.5, 1.3), grounded, Color3.fromRGB(42, 46, 60), Enum.Material.Slate)
	propPart("DragonCrestTrim", Vector3.new(11.6, 0.8, 1.7), grounded * CFrame.new(0, 5.2, 0), Color3.fromRGB(196, 154, 86), Enum.Material.Metal)
	local gem = propPart("DragonCrestRune", Vector3.new(3.6, 3.6, 1.55), grounded * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, 0, math.pi * 0.25), accent, Enum.Material.Glass, 0.18)
	pointLight(gem, accent, 22, 1.1)
end

local function decoratePowersHall(marker: BasePart)
	local base = marker.CFrame * CFrame.new(11, -1.6, 0)
	local defs = {
		{offset = Vector3.new(0, 0, -6.5), color = Color3.fromRGB(224, 106, 56)},
		{offset = Vector3.new(1.5, 0.4, 0), color = Color3.fromRGB(86, 198, 226)},
		{offset = Vector3.new(0, 0, 6.5), color = Color3.fromRGB(154, 118, 228)},
	}
	for _, def in defs do
		local pedestal = base * CFrame.new(def.offset)
		propPart("ElementPedestal", Vector3.new(2.8, 2.2, 2.8), pedestal, Color3.fromRGB(58, 62, 78), Enum.Material.Slate)
		propPart("ElementTrim", Vector3.new(3.1, 0.35, 3.1), pedestal * CFrame.new(0, 1.05, 0), Color3.fromRGB(196, 154, 86), Enum.Material.Metal)
		local crystal = propPart("ElementObelisk", Vector3.new(1.4, 4.8, 1.4), pedestal * CFrame.new(0, 3.6, 0) * CFrame.Angles(0, 0.78, 0), def.color, Enum.Material.Glass, 0.14)
		pointLight(crystal, def.color, 18, 1.15)
	end
end

local function decorateBridge(marker: BasePart)
	local cf, sz = marker.CFrame, marker.Size
	local wood = Color3.fromRGB(96, 66, 48)
	local darkWood = Color3.fromRGB(72, 48, 35)
	local gold = Color3.fromRGB(196, 154, 86)
	local length, width = sz.Z, sz.X
	local planks = math.max(8, math.floor(length / 2.2))
	for i = 0, planks do
		local z = -length * 0.48 + (i / planks) * length * 0.96
		propPart("BridgePlank", Vector3.new(width - 1.1, 0.14, 1.35), cf * CFrame.new(0, -0.04, z), if i % 2 == 0 then wood else darkWood, Enum.Material.Wood)
	end
	local posts = math.max(3, math.floor(length / 10))
	for i = 0, posts do
		local z = -length * 0.46 + (i / posts) * length * 0.92
		for _, side in {-1, 1} do
			local x = side * (width * 0.5 - 0.35)
			propPart("BridgePost", Vector3.new(0.75, 4.4, 0.75), cf * CFrame.new(x, 2.0, z), darkWood, Enum.Material.Wood)
			propPart("BridgeCap", Vector3.new(0.95, 0.35, 0.95), cf * CFrame.new(x, 4.3, z), gold, Enum.Material.Metal)
			if i % 2 == 1 then
				local lantern = propPart("BridgeLantern", Vector3.new(0.7, 0.9, 0.7), cf * CFrame.new(x - side * 0.55, 3.8, z), Color3.fromRGB(255, 188, 108), Enum.Material.Neon)
				pointLight(lantern, Color3.fromRGB(255, 178, 96), 20, 1.3)
			end
		end
	end
end

local function decorateEggNest(marker: BasePart, speciesKey: string)
	local lower = string.lower(speciesKey)
	local eggDef = collection.eggs[1]
	for _, e in collection.eggs do
		if e.species == lower then eggDef = e; break end
	end
	local pos = Vector3.new(marker.Position.X, 82.0, marker.Position.Z)
	local cf = CFrame.new(pos)
	propPart("NestStone", Vector3.new(6.8, 0.9, 6.8), cf * CFrame.new(0, 0.45, 0), Color3.fromRGB(64, 68, 82), Enum.Material.Slate)
	propPart("NestRim", Vector3.new(5.6, 0.7, 5.6), cf * CFrame.new(0, 0.95, 0), Color3.fromRGB(88, 62, 42), Enum.Material.Wood)
	local ember = propPart("NestEmber", Vector3.new(4.2, 0.45, 4.2), cf * CFrame.new(0, 1.15, 0), eggDef.accent, Enum.Material.Glass, 0.25)
	pointLight(ember, eggDef.color, 20, 1.4)
	local egg = propPart("DragonEgg", Vector3.new(2.3, 3.1, 2.3), cf * CFrame.new(0, 2.65, 0) * CFrame.Angles(0.08, 0.4, -0.06), eggDef.color, Enum.Material.SmoothPlastic)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = egg
	local band = propPart("EggBand", Vector3.new(2.36, 0.45, 2.36), cf * CFrame.new(0, 2.55, 0) * CFrame.Angles(0.08, 0.4, -0.06), eggDef.accent, Enum.Material.Neon, 0.15)
	local bandMesh = Instance.new("SpecialMesh")
	bandMesh.MeshType = Enum.MeshType.Sphere
	bandMesh.Parent = band
	local tag = Instance.new("BillboardGui")
	tag.Size, tag.StudsOffset, tag.MaxDistance = UDim2.fromOffset(150, 28), Vector3.new(0, 4.2, 0), 32
	tag.AlwaysOnTop = false
	tag.Parent = egg
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(20, 24, 36)
	label.BackgroundTransparency = 0.2
	label.Font = Enum.Font.Garamond
	label.TextSize = 15
	label.TextColor3 = eggDef.accent
	label.Text = eggDef.label
	label.Parent = tag
	Instance.new("UICorner", label).CornerRadius = UDim.new(0, 6)
end

local wingDisplays: {{rig: WingsArt.WingsRig, baseCF: CFrame, phase: number}} = {}
local function decorateWingDisplay(marker: BasePart, index: number)
	local def = collection.wings[index + 1]
	if not def then return end
	local pos = Vector3.new(marker.Position.X, 82.0, marker.Position.Z)
	local cf = CFrame.new(pos)
	propPart("WingBase", Vector3.new(4.8, 1.0, 4.8), cf * CFrame.new(0, 0.5, 0), Color3.fromRGB(54, 58, 72), Enum.Material.Slate)
	propPart("WingTrim", Vector3.new(5.1, 0.25, 5.1), cf * CFrame.new(0, 1.0, 0), def.trim, Enum.Material.Metal)
	propPart("WingStandPost", Vector3.new(0.48, 4.4, 0.48), cf * CFrame.new(0, 3.2, 0), Color3.fromRGB(36, 40, 52), Enum.Material.Metal)
	local glow = propPart("WingGem", Vector3.new(0.6, 0.75, 0.36), cf * CFrame.new(0, 5.5, 0), def.trim, Enum.Material.Neon, 0.15)
	pointLight(glow, def.primary, 16, 1.2)
	local baseCF = cf * CFrame.new(0, 5.2, 0.12) * CFrame.Angles(0, math.pi, 0)
	local wingRig = WingsArt.create(area, def.key, "default", nil, 1.05)
	if wingRig then
		wingRig.pose("glide", index * 1.4, 0.25, baseCF)
		table.insert(wingDisplays, {rig = wingRig, baseCF = baseCF, phase = index * 1.4})
	end
	local tag = Instance.new("BillboardGui")
	tag.Size, tag.StudsOffset, tag.MaxDistance = UDim2.fromOffset(172, 34), Vector3.new(0, 3.3, 0), 32
	tag.AlwaysOnTop = false
	tag.Parent = glow
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(20, 24, 36)
	label.BackgroundTransparency = 0.2
	label.Font = Enum.Font.Garamond
	label.TextSize = 14
	label.TextColor3 = Color3.fromRGB(247, 224, 184)
	local archLabel = if def.arch == "feathered" then "Penas" else "Dracônica"
	label.Text = string.format("%s (%s) · %s", def.label, archLabel, if def.cost > 0 then (def.cost .. "f") else "Grátis")
	label.Parent = tag
	Instance.new("UICorner", label).CornerRadius = UDim.new(0, 6)
end

local function decorateRankingHall(marker: BasePart)
	local base = marker.CFrame * CFrame.new(11, -1.2, 0)
	local tiers = {
		{z = -4.5, h = 2.6, trophy = Color3.fromRGB(202, 208, 224)},
		{z = 0, h = 4.0, trophy = Color3.fromRGB(244, 198, 88)},
		{z = 4.5, h = 1.9, trophy = Color3.fromRGB(186, 122, 74)},
	}
	for _, t in tiers do
		local p = base * CFrame.new(0, t.h * 0.5, t.z)
		propPart("PodiumBlock", Vector3.new(3.4, t.h, 3.4), p, Color3.fromRGB(66, 70, 88), Enum.Material.Slate)
		propPart("PodiumTrim", Vector3.new(3.6, 0.3, 3.6), p * CFrame.new(0, t.h * 0.5, 0), Color3.fromRGB(196, 154, 86), Enum.Material.Metal)
		local orb = propPart("PodiumTrophy", Vector3.new(1.3, 1.6, 1.3), p * CFrame.new(0, t.h * 0.5 + 1.0, 0), t.trophy, Enum.Material.Neon, 0.08)
		pointLight(orb, t.trophy, 16, 1.4)
	end
end

local function decorateWorkshop(marker: BasePart)
	local base = marker.CFrame * CFrame.new(10, -1.2, 0)
	propPart("ForgeHearth", Vector3.new(4.2, 2.6, 4.2), base * CFrame.new(1.2, 0.6, -4.5), Color3.fromRGB(62, 58, 66), Enum.Material.Slate)
	local embers = propPart("ForgeEmbers", Vector3.new(2.6, 0.6, 2.6), base * CFrame.new(1.2, 2.0, -4.5), Color3.fromRGB(255, 134, 48), Enum.Material.Neon)
	pointLight(embers, Color3.fromRGB(255, 146, 62), 24, 2.2)
	propPart("AnvilBase", Vector3.new(1.6, 1.4, 2.4), base * CFrame.new(0, 0.1, 2.5), Color3.fromRGB(48, 52, 62), Enum.Material.Metal)
	propPart("Workbench", Vector3.new(2.2, 1.8, 5.2), base * CFrame.new(2.2, 0.2, 5.5), Color3.fromRGB(108, 74, 52), Enum.Material.Wood)
end

local function decoratePergola(deck: BasePart)
	local cf, sz = deck.CFrame, deck.Size
	local wood = Color3.fromRGB(88, 58, 44)
	for _, sx in {-1, 1} do
		for _, szSign in {-1, 1} do
			propPart("PergolaPost", Vector3.new(1.1, 8.8, 1.1), cf * CFrame.new(sx * (sz.X * 0.44), 4.6, szSign * (sz.Z * 0.42)), wood, Enum.Material.Wood)
		end
	end
	for _, zOff in {-sz.Z * 0.42, 0, sz.Z * 0.42} do
		propPart("PergolaBeam", Vector3.new(sz.X * 0.94, 0.8, 1.0), cf * CFrame.new(0, 9.2, zOff), wood, Enum.Material.Wood)
		local lantern = propPart("PergolaLantern", Vector3.new(1.1, 1.3, 1.1), cf * CFrame.new(0, 8.0, zOff), Color3.fromRGB(255, 186, 102), Enum.Material.Neon)
		pointLight(lantern, Color3.fromRGB(255, 176, 94), 28, 1.9)
	end
end

local function decorateGarden(marker: BasePart)
	local cf = marker.CFrame * CFrame.new(-6, -1.2, 8)
	propPart("GardenPondRim", Vector3.new(10.8, 0.6, 8.8), cf, Color3.fromRGB(76, 88, 86), Enum.Material.Slate)
	local pond = propPart("GardenPond", Vector3.new(9.4, 0.4, 7.4), cf * CFrame.new(0, 0.22, 0), Color3.fromRGB(104, 218, 206), Enum.Material.Neon, 0.32)
	pointLight(pond, Color3.fromRGB(122, 232, 214), 24, 1.6)
	local fireflies = Instance.new("ParticleEmitter")
	fireflies.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	fireflies.Color = ColorSequence.new(Color3.fromRGB(255, 224, 134), Color3.fromRGB(142, 244, 212))
	fireflies.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.05)})
	fireflies.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1)})
	fireflies.Lifetime = NumberRange.new(2.2, 3.8)
	fireflies.Speed = NumberRange.new(0.8, 2.2)
	fireflies.SpreadAngle = Vector2.new(180, 45)
	fireflies.Rate = 12
	fireflies.Parent = pond
end

local function worldSign(marker: Instance, title: string, offsetY: number?, maxDist: number?)
	local sign = Instance.new("BillboardGui")
	sign.Size, sign.StudsOffset, sign.MaxDistance = UDim2.fromOffset(184, 30), Vector3.new(0, offsetY or 11.5, 0), maxDist or 48
	sign.AlwaysOnTop = false
	sign.Parent = marker
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(20, 24, 36)
	label.BackgroundTransparency = 0.16
	label.TextColor3 = Color3.fromRGB(247, 224, 184)
	label.Text = title
	label.TextSize, label.Font = 15, Enum.Font.Garamond
	label.Parent = sign
	Instance.new("UICorner", label).CornerRadius = UDim.new(0, 8)
	local stroke = Instance.new("UIStroke")
	stroke.Color, stroke.Thickness = Color3.fromRGB(176, 141, 83), 1.1
	stroke.Parent = label
end

local function decorateTransitPier(marker: BasePart, groundY: number, title: string)
	local base = Vector3.new(marker.Position.X, groundY, marker.Position.Z)
	local wood = Color3.fromRGB(92, 62, 44)
	local iron = Color3.fromRGB(40, 44, 56)
	local amber = Color3.fromRGB(255, 192, 108)
	local dx = if marker.Name == "V3TransitIsland" then 10.5 else 5.5
	local dz = if marker.Name == "V3TransitIsland" then 9.5 else 6.8
	for _, offset in {Vector3.new(-dx, 0, -dz), Vector3.new(-dx, 0, dz), Vector3.new(dx, 0, -dz), Vector3.new(dx, 0, dz)} do
		local p = CFrame.new(base + offset)
		propPart("PierPost", Vector3.new(0.85, 5.4, 0.85), p * CFrame.new(0, 2.7, 0), wood, Enum.Material.Wood)
		propPart("PierCap", Vector3.new(1.15, 0.35, 1.15), p * CFrame.new(0, 5.5, 0), iron, Enum.Material.Metal)
		local lamp = propPart("PierLantern", Vector3.new(0.85, 1.0, 0.85), p * CFrame.new(0, 4.7, 0), amber, Enum.Material.Neon)
		pointLight(lamp, amber, 26, 1.8)
	end
	worldSign(marker, title, 12.0, 52)
end

local function decorateLanternPlaza(marker: BasePart)
	local wood = Color3.fromRGB(92, 62, 44)
	local stoneCol = Color3.fromRGB(64, 70, 88)
	local amber = Color3.fromRGB(255, 190, 102)
	local teal = Color3.fromRGB(112, 232, 212)

	-- Lagoa dos Cristais: brilho aquático + vaga-lumes + cristais laterais
	local lagoonCenter = Vector3.new(marker.Position.X, 70.1, marker.Position.Z)
	local mistPad = propPart("LagoonMistPad", Vector3.new(18, 0.2, 12), CFrame.new(lagoonCenter), teal, Enum.Material.Neon, 0.72)
	pointLight(mistPad, teal, 32, 1.6)
	local fireflies = Instance.new("ParticleEmitter")
	fireflies.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	fireflies.Color = ColorSequence.new(amber, teal)
	fireflies.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0.08)})
	fireflies.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1)})
	fireflies.Lifetime = NumberRange.new(2.2, 3.8)
	fireflies.Speed = NumberRange.new(0.8, 2.2)
	fireflies.SpreadAngle = Vector2.new(180, 45)
	fireflies.Rate = 20
	fireflies.Parent = mistPad

	for _, sideZ in {-3.0, 3.0} do
		propPart("LagoonBridgeRail", Vector3.new(26, 0.35, 0.35), CFrame.new(lagoonCenter + Vector3.new(0, 1.9, sideZ)), wood, Enum.Material.Wood)
	end

	-- Fogueira acolhedora na Praça Oeste (cercada pelos bancos)
	local fireCenter = Vector3.new(440, 70.7, -94)
	for n = 0, 5 do
		local ang = n * math.pi / 3
		propPart("CampfireStone", Vector3.new(1.1, 0.7, 1.1), CFrame.new(fireCenter + Vector3.new(math.cos(ang) * 1.9, 0.35, math.sin(ang) * 1.9)), stoneCol, Enum.Material.Slate)
	end
	local ember = propPart("CampfireCore", Vector3.new(2.0, 0.55, 2.0), CFrame.new(fireCenter + Vector3.new(0, 0.35, 0)), Color3.fromRGB(255, 148, 66), Enum.Material.Neon)
	local fire = Instance.new("Fire")
	fire.Color, fire.SecondaryColor = Color3.fromRGB(255, 184, 96), Color3.fromRGB(224, 96, 48)
	fire.Heat, fire.Size = 6, 3.2
	fire.Parent = ember
	pointLight(ember, amber, 30, 2.2)
	worldSign(marker, "Praça das Lanternas · Lagoa", 10.5, 56)
end

local function decorateLanternIsland(marker: BasePart)
	local wood = Color3.fromRGB(92, 62, 44)
	local stoneCol = Color3.fromRGB(64, 70, 88)
	local amber = Color3.fromRGB(255, 190, 102)
	local teal = Color3.fromRGB(112, 232, 212)

	-- Pérgola aberta de madeira no Mirante das Lanternas (altura 10.5 studs para não obstruir câmera)
	local center = Vector3.new(marker.Position.X, 73.9, marker.Position.Z)
	for _, px in {-11, 11} do
		for _, pz in {-11, 11} do
			propPart("OverlookPillar", Vector3.new(0.85, 10.5, 0.85), CFrame.new(center + Vector3.new(px, 5.25, pz)), wood, Enum.Material.Wood)
		end
	end
	for _, pz in {-11, 0, 11} do
		propPart("OverlookBeam", Vector3.new(24, 0.7, 0.8), CFrame.new(center + Vector3.new(0, 10.4, pz)), wood, Enum.Material.Wood)
		local pLamp = propPart("PergolaLantern", Vector3.new(0.95, 1.15, 0.95), CFrame.new(center + Vector3.new(0, 9.2, pz)), amber, Enum.Material.Neon)
		pointLight(pLamp, amber, 28, 1.8)
	end

	-- Conjuntos de cristais e arbustos decorativos nas bordas da praça e do mirante
	local crystalClusters = {
		{pos = Vector3.new(500, 73.9, -108), col = teal, scale = 1.15},
		{pos = Vector3.new(526, 73.9, -78), col = amber, scale = 1.05},
		{pos = Vector3.new(456, 70.7, -86), col = teal, scale = 1.0},
		{pos = Vector3.new(480, 70.7, -84), col = amber, scale = 1.1},
	}
	for _, cl in crystalClusters do
		local cf = CFrame.new(cl.pos)
		propPart("CrystalBase", Vector3.new(3.2 * cl.scale, 0.9, 3.2 * cl.scale), cf * CFrame.new(0, 0.45, 0), stoneCol, Enum.Material.Slate)
		for k = -1, 1 do
			local c = propPart("LanternCrystal", Vector3.new(0.9 * cl.scale, (2.6 + math.abs(k) * 0.9) * cl.scale, 0.9 * cl.scale),
				cf * CFrame.new(k * 0.75, 1.8 * cl.scale, (k % 2) * 0.45) * CFrame.Angles(0.18 * k, k * 0.6, -0.14 * k),
				cl.col, Enum.Material.Glass, 0.14)
			if k == 0 then pointLight(c, cl.col, 24, 1.6) end
		end
		propPart("IslandShrub", Vector3.new(2.2, 1.2, 2.2), cf * CFrame.new(1.9, 0.6, -1.2), Color3.fromRGB(62, 108, 86), Enum.Material.Grass)
	end

	worldSign(marker, "Ilha das Lanternas · Mirante", 11.5, 62)

	-- Controladores locais da Ilha das Lanternas (Gêiser Térmico + Luneta Panorâmica)
	task.spawn(function()
		local activities = workspace:WaitForChild("V3LanternActivities", 10)
		if not activities then return end
		local Players = game:GetService("Players")
		local RunService = game:GetService("RunService")
		local lp = Players.LocalPlayer

		-- Impulso no cliente (dono de rede do próprio HumanoidRootPart) para o Gêiser de Vento
		local geyser = activities:FindFirstChild("V3WindGeyser") or activities:WaitForChild("V3WindGeyser", 8)
		if geyser and geyser:IsA("BasePart") then
			local lastGeyser = 0
			geyser.Touched:Connect(function(hit)
				local char = lp.Character
				if not char or hit.Parent ~= char then return end
				if lp:GetAttribute("V3InRace") == true or lp:GetAttribute("V3InTransit") == true then return end
				local now = os.clock()
				if now - lastGeyser < 1.4 then return end
				local root = char:FindFirstChild("HumanoidRootPart")
				local hum = char:FindFirstChildOfClass("Humanoid")
				if not root or not root:IsA("BasePart") or not hum or hum.Health <= 0 then return end
				lastGeyser = now
				hum:ChangeState(Enum.HumanoidStateType.Jumping)
				root.AssemblyLinearVelocity = Vector3.new(-8, 62, -18)
			end)
		end

		local scope = activities:WaitForChild("V3LanternTelescope", 10)
		local prompt = scope and scope:WaitForChild("V3TelescopePrompt", 10)
		if not prompt or not prompt:IsA("ProximityPrompt") then return end
		local observing = false
		local camConn: RBXScriptConnection? = nil
		local function stopObserve()
			if not observing then return end
			observing = false
			prompt.ActionText = "Observar Circuito"
			if camConn then camConn:Disconnect(); camConn = nil end
			local cam = workspace.CurrentCamera
			local hum = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
			if cam then
				cam.CameraType = Enum.CameraType.Custom
				if hum then cam.CameraSubject = hum end
			end
		end
		prompt.Triggered:Connect(function(triggerPlayer)
			if triggerPlayer ~= lp then return end
			if observing then stopObserve(); return end
			if lp:GetAttribute("V3InRace") == true or lp:GetAttribute("V3InTransit") == true then return end
			local cam = workspace.CurrentCamera
			if not cam then return end
			observing = true
			prompt.ActionText = "Sair da Luneta"
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = CFrame.lookAt(Vector3.new(395, 118, -210), Vector3.new(265, 86, -420))
			camConn = RunService.RenderStepped:Connect(function()
				local char = lp.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if not observing or lp:GetAttribute("V3InRace") == true or lp:GetAttribute("V3InTransit") == true
					or not hum or hum.Health <= 0 or hum.MoveDirection.Magnitude > 0.1 or hum.Jump then
					stopObserve()
				end
			end)
		end)
	end)
end

local function decorateRouteBeacon(marker: BasePart)
	local cf = marker.CFrame
	local col = marker.Color
	local isTunnel = marker.Name:find("G06") ~= nil
	if isTunnel then
		propPart("TunnelBracket", Vector3.new(1.2, 1.2, 5.5), cf * CFrame.new(0, 0, -2.5), Color3.fromRGB(54, 58, 72), Enum.Material.Slate)
		propPart("TunnelLanternCap", Vector3.new(2.2, 0.4, 2.2), cf * CFrame.new(0, 1.4, 0.8), Color3.fromRGB(196, 154, 86), Enum.Material.Metal)
	else
		propPart("RouteBeaconMount", Vector3.new(2.6, 4.2, 2.6), cf * CFrame.new(0, -2.1, 0), Color3.fromRGB(54, 58, 72), Enum.Material.Slate)
		propPart("RouteBeaconCollar", Vector3.new(3.0, 0.45, 3.0), cf * CFrame.new(0, -0.1, 0), Color3.fromRGB(196, 154, 86), Enum.Material.Metal)
	end
	local glow = propPart("RouteBeaconFlame", Vector3.new(2.2, 3.2, 2.2), if isTunnel then cf * CFrame.new(0, 0, 0.8) else cf * CFrame.new(0, 1.5, 0), col, Enum.Material.Neon, 0.1)
	local l = Instance.new("PointLight")
	l.Color = col
	l.Range = 60
	l.Brightness = 3.0
	l.Parent = glow
	local embers = Instance.new("ParticleEmitter")
	embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	embers.Color = ColorSequence.new(col, Color3.fromRGB(255, 240, 200))
	embers.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0.15)})
	embers.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1)})
	embers.Lifetime = NumberRange.new(0.8, 1.5)
	embers.Speed = NumberRange.new(2, 5)
	embers.Rate = 14
	embers.Parent = glow
end

local marked = {}
local architecture = {}
for _, marker in world:GetDescendants() do
	if not marker:IsA("BasePart") then continue end
	local key = marker:GetAttribute("VendavalAsset")
	if type(key) == "string" then
		table.insert(architecture, {marker = marker, key = key})
		if marker.Name:find("-roof$") then
			pointLight(marker, Color3.fromRGB(255, 194, 118), 55, 1.8)
		end
	elseif marker.Name:find("^V3Pad") then
		pointLight(marker, Color3.fromRGB(255, 162, 67), 24, 1.8)
		local left, right = Instance.new("Attachment"), Instance.new("Attachment")
		left.Position, right.Position = Vector3.new(-14, -7, 0), Vector3.new(14, -7, 0)
		left.Parent, right.Parent = marker, marker
		local markerBeam = Instance.new("Beam")
		markerBeam.Width0, markerBeam.Width1 = 3, 3
		markerBeam.Color = ColorSequence.new(Color3.fromRGB(249, 154, 68), Color3.fromRGB(255, 220, 138))
		markerBeam.Attachment0, markerBeam.Attachment1 = left, right
		markerBeam.FaceCamera = true
		markerBeam.LightEmission = 0.8
		markerBeam.Parent = marker
	elseif marker.Name:find("^V3Brazier") then
		local fire = Instance.new("Fire")
		fire.Color = Color3.fromRGB(255, 180, 93)
		fire.SecondaryColor = Color3.fromRGB(216, 112, 57)
		fire.Heat, fire.Size = 5, 1.8
		fire.Parent = marker
		pointLight(marker, Color3.fromRGB(255, 168, 86), 28, 2.0)
	elseif marker.Name == "V3LanternOverlook" then
		decorateLanternIsland(marker)
	elseif marker.Name == "V3LanternPlaza" then
		decorateLanternPlaza(marker)
	elseif marker.Name:find("^V3Lantern") then
		pointLight(marker, marker.Color, 24, 1.8)
		decorateLantern(marker)
	elseif marker.Name:find("^Estandarte") then
		decorateBanner(marker)
	elseif marker.Name == "Fonte das correntes" then
		decorateFountain(marker)
	elseif marker.Name == "Deck da varanda" then
		decoratePergola(marker)
	elseif marker.Name:match("^Nicho (Fire|Ice|Storm)$") then
		decorateDais(marker, string.sub(marker.Name, 7))
	elseif marker.Name:find("^V3Mist") then
		local spray = Instance.new("ParticleEmitter")
		spray.Texture = "rbxasset://textures/particles/smoke_main.dds"
		spray.Color = ColorSequence.new(Color3.fromRGB(168, 212, 232))
		spray.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.88), NumberSequenceKeypoint.new(0.3, 0.57), NumberSequenceKeypoint.new(1, 1)})
		spray.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 13)})
		spray.EmissionDirection = Enum.NormalId.Top
		spray.Rate, spray.Lifetime, spray.Speed = 8, NumberRange.new(1.2, 2.5), NumberRange.new(2, 5)
		spray.SpreadAngle = Vector2.new(35, 35)
		spray.Parent = marker
	elseif marker.Name:find("^V3Bridge_") then
		decorateBridge(marker)
	elseif marker.Name:match("^V3EggNest(Fire|Ice|Storm)$") then
		decorateEggNest(marker, string.sub(marker.Name, 10))
	elseif marker.Name:match("^V3WingDisplay%d+$") then
		decorateWingDisplay(marker, tonumber(string.sub(marker.Name, 14)) or 1)
	elseif marker.Name == "V3TransitLobby" then
		decorateTransitPier(marker, 82.0, "Cais do Berçário · Tirolesa")
	elseif marker.Name == "V3TransitIsland" then
		decorateTransitPier(marker, 70.5, "Cais das Lanternas · Retorno")
	elseif marker.Name:find("^V3RouteBeacon_") then
		decorateRouteBeacon(marker)
	elseif marker.Name:find("^V3Show") then
		table.insert(marked, marker)
	elseif siteNames[string.sub(marker.Name, 3)] then
		local siteKey = string.sub(marker.Name, 3)
		if siteKey == "Powers" then decoratePowersHall(marker)
		elseif siteKey == "Ranking" then decorateRankingHall(marker)
		elseif siteKey == "Workshop" then decorateWorkshop(marker)
		elseif siteKey == "Credits" then decorateGarden(marker)
		end
		local signY = if siteKey == "Stable" then 16.5 else 12.2
		local sign = Instance.new("BillboardGui")
		sign.Size, sign.StudsOffset, sign.MaxDistance = UDim2.fromOffset(172, 30), Vector3.new(0, signY, 0), 44
		sign.AlwaysOnTop = false
		sign.Parent = marker
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundColor3 = Color3.fromRGB(20, 24, 36)
		label.BackgroundTransparency = 0.16
		label.TextColor3 = Color3.fromRGB(247, 224, 184)
		label.Text = siteNames[siteKey]
		label.TextSize, label.Font = 16, Enum.Font.Garamond
		label.Parent = sign
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = label
		local stroke = Instance.new("UIStroke")
		stroke.Color, stroke.Thickness = Color3.fromRGB(176, 141, 83), 1.1
		stroke.Parent = label
	end
end

local function showArchitecture()
	for _, object in architecture do
		local marker, key = object.marker, object.key
		local ok, part = pcall(scenery, key)
		if ok and part then
			local clone = part:Clone()
			clone.Size = marker.Size
			clone.CFrame = marker.CFrame
			local targetColor = if key == "conclave-island" then Color3.fromRGB(168, 174, 198) else Color3.fromRGB(194, 198, 214)
			clone.Color = marker.Color:Lerp(targetColor, if key == "conclave-island" then 0.35 elseif string.sub(key, 1, 9) == "conclave-" then 0.42 else 0.56)
			clone.Parent = area
			marker.LocalTransparencyModifier = 1
		elseif not ok and templates[key] ~= false then
			warn("Cenário V3: " .. tostring(part))
			templates[key] = false
		end
	end
end

local function breath(species: string)
	local source = Instance.new("Part")
	source.Name = "V3Breath_" .. species
	source.Size = Vector3.one
	source.Transparency = 1
	source.Anchored = true
	source.CanCollide, source.CanTouch, source.CanQuery = false, false, false
	source.Parent = area
	local particles = Instance.new("ParticleEmitter")
	particles.Texture = if species == "fire" then "rbxasset://textures/particles/fire_main.dds" else "rbxasset://textures/particles/sparkles_main.dds"
	particles.Color = ColorSequence.new(if species == "fire" then Color3.fromRGB(255, 219, 109) else collection.dragons[species].color,
		if species == "fire" then Color3.fromRGB(234, 61, 21) else Color3.fromRGB(222, 252, 255))
	particles.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(0.4, 2.3), NumberSequenceKeypoint.new(1, 0.35)})
	particles.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.14), NumberSequenceKeypoint.new(0.65, 0.34), NumberSequenceKeypoint.new(1, 1)})
	particles.Lifetime = NumberRange.new(0.32, 0.67)
	particles.Speed = NumberRange.new(11, 25)
	particles.SpreadAngle = Vector2.new(9, 13)
	particles.EmissionDirection = Enum.NormalId.Front
	particles.LightEmission = 0.83
	particles.Rate, particles.Enabled = 78, false
	particles.Parent = source
	local glow = Instance.new("PointLight")
	glow.Color, glow.Range, glow.Brightness, glow.Enabled = collection.dragons[species].color, 11, 1.7, false
	glow.Parent = source
	return source, particles, glow
end

local elementLabels = {fire = "Ignivar · Fogo", ice = "Nevárion · Gelo", storm = "Vorak · Relâmpago"}

-- 3D Skinned & Textured Dragon Companion Pets (reusing PBR rigs from Models.createPet; never block fallbacks)
local activePets: {[Player]: {rig: Models.Dragon, cf: CFrame, lastYaw: number, bank: number, key: string, species: string, stage: string}} = {}
local petEpochs: {[Player]: number} = {}

local function clearPet(player: Player)
	local existing = activePets[player]
	if existing then
		existing.rig.model:Destroy()
		activePets[player] = nil
	end
end

local function refreshPet(player: Player)
	local epoch = (petEpochs[player] or 0) + 1
	petEpochs[player] = epoch
	local species = player:GetAttribute("V3PetSpecies")
	local stage = player:GetAttribute("V3PetStage")
	if type(species) ~= "string" or not collection.dragons[species] or type(stage) ~= "string" then
		clearPet(player)
		return
	end
	local key = species .. ":" .. stage
	if activePets[player] and activePets[player].key == key then return end
	clearPet(player)
	task.spawn(function()
		local rig, reason = Models.createPet(area, species, stage)
		if petEpochs[player] ~= epoch or not player.Parent then
			if rig then rig.model:Destroy() end
			return
		end
		if not rig then
			warn("Pet 3D V3 indisponível: " .. species .. " (" .. tostring(stage) .. ") · " .. tostring(reason))
			area:SetAttribute("V3PetLoadError", species .. ":" .. tostring(reason))
			return
		end
		rig.model.Name = "V3Pet_" .. player.Name
		local info = collection.dragons[species]
		local fxHost = rig.model:FindFirstChildWhichIsA("MeshPart")
		if fxHost then
			local glow = Instance.new("PointLight")
			glow.Color, glow.Range, glow.Brightness = info.color, 9, 1.05
			glow.Parent = fxHost
			local fx = Instance.new("ParticleEmitter")
			fx.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			fx.Color = ColorSequence.new(info.color, Color3.fromRGB(255, 242, 204))
			fx.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0)})
			fx.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1)})
			fx.Lifetime = NumberRange.new(0.45, 0.85)
			fx.Speed = NumberRange.new(0.5, 1.4)
			fx.Rate = 6
			fx.Parent = fxHost
		end
		activePets[player] = {
			rig = rig, cf = CFrame.identity, lastYaw = 0, bank = 0,
			key = key, species = species, stage = stage,
		}
	end)
end

local function watchPlayerPet(player: Player)
	player:GetAttributeChangedSignal("V3PetSpecies"):Connect(function() refreshPet(player) end)
	player:GetAttributeChangedSignal("V3PetStage"):Connect(function() refreshPet(player) end)
	refreshPet(player)
end
Players.PlayerAdded:Connect(watchPlayerPet)
Players.PlayerRemoving:Connect(function(player)
	petEpochs[player] = (petEpochs[player] or 0) + 1
	clearPet(player)
end)
for _, p in Players:GetPlayers() do watchPlayerPet(p) end

-- Shared 3D articulated wings rendered locally for every player (replicated via player attributes)
local playerWings: {[Player]: {rig: WingsArt.WingsRig, key: string, char: Model, phase: number}} = {}
local wingEpochs: {[Player]: number} = {}

local function clearPlayerWings(player: Player)
	local cur = playerWings[player]
	if cur then
		cur.rig.destroy()
		playerWings[player] = nil
	end
end

local function refreshPlayerWings(player: Player)
	local epoch = (wingEpochs[player] or 0) + 1
	wingEpochs[player] = epoch
	local styleKey = player:GetAttribute("V3Wings")
	local paletteKey = player:GetAttribute("V3WingPalette")
	local char = player.Character
	local inRace = player:GetAttribute("V3InRace") == true
	if inRace or type(styleKey) ~= "string" or styleKey == "" or styleKey == "none" or not char then
		clearPlayerWings(player)
		return
	end
	local pal = if type(paletteKey) == "string" and paletteKey ~= "" then paletteKey else "default"
	local key = styleKey .. ":" .. pal
	local cur = playerWings[player]
	if cur and cur.key == key and cur.char == char and cur.rig.model.Parent then return end
	clearPlayerWings(player)
	task.spawn(function()
		local torso = char:FindFirstChild("UpperTorso") or char:WaitForChild("UpperTorso", 6)
		if wingEpochs[player] ~= epoch or player.Character ~= char or not torso or not torso:IsA("BasePart") then return end
		local rig = WingsArt.create(char, styleKey, pal, torso, 1.0)
		if wingEpochs[player] ~= epoch or player.Character ~= char then
			if rig then rig.destroy() end
			return
		end
		if rig then
			playerWings[player] = {rig = rig, key = key, char = char, phase = 0}
		end
	end)
end

local function watchPlayerWings(player: Player)
	player:GetAttributeChangedSignal("V3Wings"):Connect(function() refreshPlayerWings(player) end)
	player:GetAttributeChangedSignal("V3WingPalette"):Connect(function() refreshPlayerWings(player) end)
	player:GetAttributeChangedSignal("V3InRace"):Connect(function() refreshPlayerWings(player) end)
	player.CharacterAdded:Connect(function() task.defer(refreshPlayerWings, player) end)
	player.CharacterRemoving:Connect(function() clearPlayerWings(player) end)
	refreshPlayerWings(player)
end
Players.PlayerAdded:Connect(watchPlayerWings)
Players.PlayerRemoving:Connect(function(player)
	wingEpochs[player] = (wingEpochs[player] or 0) + 1
	clearPlayerWings(player)
end)
for _, p in Players:GetPlayers() do watchPlayerWings(p) end

-- Keep one display rig per species. Race clients reuse its local mesh and texture sources.
task.spawn(function()
	local displays = {}
	table.sort(marked, function(a, b) return a.Name < b.Name end)
	for i, marker in marked do
		local key = string.lower(string.sub(marker.Name, 7))
		local frame = marker.CFrame * CFrame.Angles(0, math.pi, 0)
		decorateDragonBackdrop(frame, key)
		local result = Models.create(area, key, nil, nil, nil, true)
		if result then
			result.pose(frame, "ShowIdle", 0.08)
			local muzzle, plume, glow = breath(key)
			table.insert(displays, {model = result, frame = frame, marker = marker, species = key, phase = i * 4.2,
				muzzle = muzzle, plume = plume, glow = glow, heard = -math.huge})
			local name = Instance.new("BillboardGui")
			name.Size = UDim2.fromOffset(170, 28)
			name.StudsOffset = Vector3.new(0, 11.5, 0)
			name.MaxDistance = 42
			name.AlwaysOnTop = false
			name.Parent = marker
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundColor3 = Color3.fromRGB(20, 24, 36)
			label.BackgroundTransparency = 0.25
			label.Text = elementLabels[key] or collection.dragons[key].name
			label.Font = Enum.Font.Garamond
			label.TextSize = 18
			label.TextColor3 = collection.dragons[key].color
			label.TextStrokeTransparency = 0.35
			label.Parent = name
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 6)
			corner.Parent = label
		end
	end
	RunService.RenderStepped:Connect(function(dt)
		local now = workspace:GetServerTimeNow()
		if fountainCrystal then
			fountainCrystal.CFrame = fountainCrystalBase * CFrame.new(0, math.sin(now * 2.1) * 0.45, 0) * CFrame.Angles(0, now * 0.7, 0)
		end
		for _, w in wingDisplays do
			w.rig.pose("glide", now * 1.4 + w.phase, 0.25, w.baseCF)
		end
		for owner, w in playerWings do
			local inRace = owner:GetAttribute("V3InRace") == true
			local animRaw = owner:GetAttribute("V3WingAnim")
			local anim = if type(animRaw) == "string" and animRaw ~= "" then animRaw else "rest"
			local spdRaw = owner:GetAttribute("V3WingSpeed")
			local spd = if type(spdRaw) == "number" then math.clamp(spdRaw, 0, 1) else 0
			local rate = if anim == "climb" then 9.2 elseif anim == "land" then 5.5 elseif anim == "dive" then 7.0 elseif anim == "glide" then 3.2 else 1.5
			w.phase += dt * rate
			w.rig.pose(anim, w.phase, spd)
			w.rig.setWind(if anim == "rest" or inRace then 0 else (0.35 + spd * 0.65))
			w.rig.setVisible(not inRace)
		end
		for owner, pet in activePets do
			local hrp = owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
			local inRace = owner:GetAttribute("V3InRace") == true
			local showPet = not inRace and hrp ~= nil and hrp:IsA("BasePart")
			if showPet and hrp and hrp:IsA("BasePart") then
				local vel = hrp.AssemblyLinearVelocity
				local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
				local yaw = math.atan2(-hrp.CFrame.LookVector.X, -hrp.CFrame.LookVector.Z)
				if pet.cf == CFrame.identity then pet.lastYaw = yaw end
				local dYaw = (yaw - pet.lastYaw + math.pi) % (2 * math.pi) - math.pi
				pet.lastYaw = yaw
				local targetBank = math.clamp(-dYaw * 7.5, -0.45, 0.45)
				pet.bank += (targetBank - pet.bank) * (1 - math.exp(-dt * 7))
				local hoverY = 2.15 + math.sin(now * 3.1) * 0.32
				local backFollow = if speed > 22 then 2.4 else 1.85
				local targetPos = (hrp.CFrame * CFrame.new(2.65, hoverY, backFollow)).Position
				local flatDir = Vector3.new(hrp.CFrame.LookVector.X, math.clamp(vel.Y * 0.015, -0.35, 0.35), hrp.CFrame.LookVector.Z)
				if flatDir.Magnitude < 0.05 then flatDir = Vector3.zAxis end
				local targetCF = CFrame.lookAt(targetPos, targetPos + flatDir.Unit) * CFrame.Angles(0, 0, pet.bank)
				pet.cf = if pet.cf == CFrame.identity then targetCF else pet.cf:Lerp(targetCF, 1 - math.exp(-dt * 8.0))
				local wingAnim = owner:GetAttribute("V3WingAnim")
				local petAnim = if wingAnim == "dive" then "Dive" elseif speed > 10 or wingAnim == "climb" or wingAnim == "glide" then "Cruise" else "Glide"
				pet.rig.pose(pet.cf, petAnim, dt)
				for _, part in pet.rig.model:GetDescendants() do if part:IsA("BasePart") then part.LocalTransparencyModifier = 0 end end
			else
				for _, part in pet.rig.model:GetDescendants() do if part:IsA("BasePart") then part.LocalTransparencyModifier = 1 end end
			end
		end
		local camera = workspace.CurrentCamera
		if not camera then return end
		local player = Players.LocalPlayer
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local observer = if root and root:IsA("BasePart") then root.Position else camera.CFrame.Position
		for _, show in displays do
			local distance = (observer - show.frame.Position).Magnitude
			local greeting = show.marker:GetAttribute("V3Greeting")
			local greetingAge = if type(greeting) == "number" then now - greeting else math.huge
			local reacting = greetingAge >= 0 and greetingAge < 2.65
			local turn = (now + show.phase) % 19
			local state = if reacting then "ShowGreeting" elseif turn < 3 then "ShowRest"
				elseif turn < 6 then "ShowInspect" elseif turn >= 12 and turn < 15 then "ShowWings"
				elseif distance < 13 and turn > 17 then "ShowInspect" else "ShowIdle"
			local plumeOn = false
			if distance < 120 then
				show.model.pose(show.frame, state, dt)
				local mouth = show.model.mouth()
				if mouth and reacting and greetingAge >= 0.5 and greetingAge <= 1.75 then
					show.muzzle.CFrame = mouth
					plumeOn = true
					if show.heard ~= greeting then
						show.heard = greeting
						Audio.pulse(show.species, math.clamp(0.34 - distance / 160, 0, 0.34))
					end
				end
			end
			show.plume.Enabled, show.glow.Enabled = plumeOn, plumeOn
		end
	end)
	task.defer(showArchitecture)
end)
