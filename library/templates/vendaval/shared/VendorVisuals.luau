--!strict
local AssetService = game:GetService("AssetService")
local Catalog = require(script.Parent.Catalog)
local data = require(script.Parent.AssetMeshes)

type MeshData = {
	positions: {number}, triangles: {{number}}, palette: {{number}},
	roles: {string}?, frames: {{number}}?, duration: number?,
}
export type Appearance = {personality: string, primary: string, accent: string, slots: {[string]: string}}
type Visual = {model: Model, root: BasePart, pose: (CFrame, number, number, boolean) -> ()}

local VendorVisuals = {}
local sceneryCache: {[string]: {mesh: EditableMesh, part: MeshPart}} = {}
local unavailable: {[string]: boolean} = {}

local function color(id: string): Color3
	local c = Catalog.palette[id] or Catalog.palette.indigo
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function point(frame: {number}, index: number): Vector3
	local offset = (index - 1) * 3
	return Vector3.new(frame[offset + 1], frame[offset + 2], frame[offset + 3])
end

local function centerOf(frame: {Vector3}): Vector3
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, v in frame do lo, hi = lo:Min(v), hi:Max(v) end
	return (lo + hi) / 2
end

local function construct(meshData: MeshData, positions: {Vector3}, palette: {Color3}): (EditableMesh?, MeshPart?, {number}?)
	local mesh: EditableMesh? = nil
	local ok, part, indices = pcall(function()
		mesh = AssetService:CreateEditableMesh()
		local active = assert(mesh, "Orçamento de malha indisponível")
		local vertices = table.create(#positions)
		for i, v in positions do vertices[i] = active:AddVertex(v) end
		local colors = {}
		for i, tint in palette do colors[i] = active:AddColor(tint, 1) end
		for _, face in meshData.triangles do
			local colorId = colors[face[4] + 1]
			local faceId = active:AddTriangle(vertices[face[1] + 1], vertices[face[2] + 1], vertices[face[3] + 1])
			active:SetFaceColors(faceId, {colorId, colorId, colorId})
		end
		local result = AssetService:CreateMeshPartAsync(Content.fromObject(active), {
			CollisionFidelity = Enum.CollisionFidelity.Box,
			RenderFidelity = Enum.RenderFidelity.Automatic,
		})
		result.Anchored = true
		result.CanCollide = false
		result.CanTouch = false
		result.CanQuery = false
		result.DoubleSided = true
		result.Material = Enum.Material.SmoothPlastic
		return result, vertices
	end)
	if not ok then
		if mesh then mesh:Destroy() end
		warn("Vendaval não conseguiu exibir uma malha: " .. tostring(part))
		return nil, nil, nil
	end
	return mesh, part, indices
end

function VendorVisuals.scenery(asset: string, parent: Instance, marker: BasePart): MeshPart?
	if unavailable[asset] then return nil end
	local source = data.scenery[asset] :: MeshData?
	if not source then return nil end
	local entry = sceneryCache[asset]
	if not entry then
		local positions = {}
		local palette = {}
		for i = 1, #source.positions / 3 do positions[i] = point(source.positions, i) end
		for i, tint in source.palette do palette[i] = Color3.fromRGB(table.unpack(tint)) end
		local mesh, part = construct(source, positions, palette)
		if not mesh or not part then unavailable[asset] = true; return nil end
		entry = {mesh = mesh, part = part}
		sceneryCache[asset] = entry
	end
	local group = entry.part:Clone()
	group.Name = marker.Name .. "Mesh"
	group.CFrame = marker.CFrame
	group.Size = marker.Size
	group.Color = marker.Color
	group.Transparency = marker.Transparency
	group.Parent = parent
	return group
end

function VendorVisuals.dragon(parent: Instance, id: string, style: string, look: Appearance): Visual?
	if unavailable.dragon then return nil end
	local origin = if style == "serpentino" then "dragon" else "dragon-evolved"
	local source = data.dragons[origin] :: MeshData
	local roles = source.roles or {}
	local ownershipRoles = {}
	for _, triangle in source.triangles do
		if roles[triangle[4] + 1] == "horn" then
			for i = 1, 3 do ownershipRoles[triangle[i] + 1] = "horn" end
		end
	end
	local wide = if style == "colosso" then 1.19 elseif style == "asa-larga" then 1.12 else 1
	local taller = if style == "asa-larga" then 0.81 elseif style == "colosso" then 1.08 else 0.95
	local longer = if style == "serpentino" then 1.16 else 1
	local membrane = look.slots.wings == "asas-prisma"
	local comet = look.slots.tail == "cauda-meteoro"
	local crown = look.slots.horns == "chifres-coroa"
	local frames = {}
	for _, shape in source.frames or {source.positions} do
		local transformed = {}
		for i = 1, #shape / 3 do
			local p = point(shape, i)
			local x = p.X * wide
			local y = p.Y * taller
			local z = p.Z * longer
			if membrane or style == "asa-larga" then
				x += math.sign(x) * math.max(0, math.abs(x) - 2.5) * (if membrane then 0.26 else 0.14)
			end
			if comet then z += math.max(0, z - 3) * 0.26 end
			if crown and z < -2 and ownershipRoles[i] == "horn" then
				y += math.max(0, y - 0.7) * 0.31
			end
			transformed[i] = Vector3.new(x, y, z)
		end
		table.insert(frames, transformed)
	end
	local center = centerOf(frames[1])
	for _, frame in frames do
		for index, vert in frame do frame[index] = vert - center end
	end
	local primary, accent = color(look.primary), color(look.accent)
	if look.slots.skin == "obsidiana" then primary = primary:Lerp(Color3.fromRGB(37, 29, 48), 0.65) end
	if look.slots.skin == "aurora" then accent = accent:Lerp(Color3.fromRGB(176, 124, 245), 0.5) end
	if look.slots.skin == "tempestade" then accent = accent:Lerp(Color3.fromRGB(164, 212, 255), 0.5) end
	local palette = {}
	for index, sourceColor in source.palette do
		local role = roles[index]
		palette[index] = if role == "body" then primary
			elseif role == "contrast" then accent:Lerp(primary, 0.14)
			elseif role == "horn" then Color3.fromRGB(table.unpack(sourceColor)):Lerp(accent, if crown then 0.47 else 0.16)
			else Color3.fromRGB(table.unpack(sourceColor))
	end
	local editable, part, vertices = construct(source, frames[1], palette)
	if not editable or not part or not vertices then
		unavailable.dragon = true
		return nil
	end
	local model = Instance.new("Model")
	model.Name = id
	part.Name = "QuaterniusDragon"
	part.Parent = model
	model.PrimaryPart = part
	model.Destroying:Connect(function() editable:Destroy() end)
	model.Parent = parent
	local duration = source.duration or 1
	local currentFrame = 0
	local lastAt = -100
	local changes = {}
	for index in frames[1] do
		for _, frame in frames do
			if (frame[index] - frames[1][index]).Magnitude > 0.005 then
				table.insert(changes, index)
				break
			end
		end
	end
	local temperament = if look.personality == "ousado" then 1.25 elseif look.personality == "sereno" then 0.73 else 0.95
	local function pose(cframe: CFrame, time: number, bank: number, flying: boolean)
		part.CFrame = cframe * CFrame.Angles(0, 0, bank) * CFrame.new(center)
		local progression = time * temperament * (if flying then 1.14 else 0.67) / duration
		local frameIndex = math.floor((progression % 1) * #frames) + 1
		if frameIndex == currentFrame or time - lastAt < 1 / 13 then return end
		currentFrame, lastAt = frameIndex, time
		for _, index in changes do editable:SetPosition(vertices[index], frames[frameIndex][index]) end
	end
	return {model = model, root = part, pose = pose}
end

return VendorVisuals
