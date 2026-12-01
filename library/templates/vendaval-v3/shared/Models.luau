--!strict
local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local HttpService = game:GetService("HttpService")
local Collection = require(script.Parent.Collection)
local sources = script.Parent:WaitForChild("Art")
local Models = {}

type BoneData = {name: string, parent: number, rest: {number}, absolute: {number}}
type SurfaceData = {size: number, color: string, normal: string?, roughness: string?}
type Clip = {duration: number, frames: {{number}}}
type PartData = {anchor: {number}, material: string, geometry: {{number}}, faces: {number}}
type ModelData = {parts: {PartData}, bones: {BoneData}, animations: {[string]: Clip}}
type PartTemplate = {part: MeshPart, offset: Vector3, bones: {Bone}}
type Template = {parts: {PartTemplate}, clips: {[string]: Clip}, maps: {EditableImage}, signature: string}
type ActivePart = {part: MeshPart, offset: Vector3, bones: {Bone}}
export type Dragon = {model: Model, pose: (CFrame, string, number) -> ()}
local templates: {[string]: Template} = {}
local failed: {[string]: string} = {}
local generating: {[string]: BindableEvent} = {}
local iconCache: {[string]: Content} = {}
local icons = require(sources.Icons)
local saddleGeometry: MeshPart? = nil

local function decompress(encoded: string): buffer
	return EncodingService:DecompressBuffer(EncodingService:Base64Decode(buffer.fromstring(encoded)), Enum.CompressionAlgorithm.Zstd)
end

local function frame(row: {number}, i: number?): CFrame
	local a = i or 1
	return CFrame.new(row[a], row[a + 1], row[a + 2], row[a + 3], row[a + 4], row[a + 5], row[a + 6])
end

local function makeStatic(object: EditableImage | EditableMesh): Content
	local ok, status, content = pcall(function()
		return AssetService:CreateDataModelContentAsync(Content.fromObject(object))
	end)
	object:Destroy()
	assert(ok and status == Enum.CreateContentResult.Success, "Conversão para conteúdo da sessão falhou: " .. tostring(status))
	return content
end

local function pixels(encoded: string, width: number): EditableImage
	local size = Vector2.new(width, width)
	local image = assert(AssetService:CreateEditableImage({Size = size}), "Memória de textura indisponível")
	image:WritePixelsBuffer(Vector2.zero, size, decompress(encoded))
	return image
end

function Models.icon(id: string): Content?
	if not icons[id] then return nil end
	local existing = iconCache[id]
	if existing then return existing end
	local ok, icon = pcall(function() return makeStatic(pixels(icons[id], 96)) end)
	if not ok then warn("Ícone do Vendaval V3 indisponível", id); return nil end
	iconCache[id] = icon
	return icon
end

local function newMesh(partData: PartData, bones: {BoneData}, parents: {Instance}, storage: {EditableMesh}): PartTemplate
	local offset = Vector3.new(table.unpack(partData.anchor))
	local editable = assert(AssetService:CreateEditableMesh(), "Memória de malha indisponível")
	table.insert(storage, editable)
	local ids, live = {}, {}
	for i, bone in bones do
		local entry = {Name = bone.name, CFrame = frame(bone.absolute) - offset, Virtual = false}
		if bone.parent > 0 then entry.ParentId = ids[bone.parent] end
		ids[i] = editable:AddBone(entry)
	end
	local vid, nid, uv = {}, {}, {}
	for i, row in partData.geometry do
		vid[i] = editable:AddVertex(Vector3.new(row[1], row[2], row[3]))
		nid[i] = editable:AddNormal(Vector3.new(row[4], row[5], row[6]))
		uv[i] = editable:AddUV(Vector2.new(row[7], row[8]))
		local used, weights, total = {}, {}, 0
		for j = 9, 12 do
			local weight = row[j + 4]
			if weight > 0 and ids[row[j]] then
				table.insert(used, ids[row[j]])
				table.insert(weights, weight)
				total += weight
			end
		end
		if total > 0 then
			for j, value in weights do weights[j] = value / total end
			editable:SetVertexBones(vid[i], used)
			editable:SetVertexBoneWeights(vid[i], weights)
		end
		if i % 4200 == 0 then task.wait() end
	end
	for i = 1, #partData.faces, 3 do
		local a, b, c = partData.faces[i], partData.faces[i + 1], partData.faces[i + 2]
		if a == b or b == c or a == c then continue end
		local triangle = editable:AddTriangle(vid[a], vid[b], vid[c])
		editable:SetFaceNormals(triangle, {nid[a], nid[b], nid[c]})
		editable:SetFaceUVs(triangle, {uv[a], uv[b], uv[c]})
		if i % 12000 == 1 then task.wait() end
	end
	local content = makeStatic(editable)
	table.remove(storage)
	local mesh = AssetService:CreateMeshPartAsync(content, {CollisionFidelity = Enum.CollisionFidelity.Box})
	table.insert(parents, mesh)
	mesh.Name = "SkinnedMesh"
	mesh.Material = Enum.Material.Slate
	mesh.DoubleSided = true
	mesh.Anchored = true
	mesh.CanCollide = false
	mesh.CanQuery = false
	mesh.CanTouch = false
	for i, bone in bones do
		local limb = Instance.new("Bone")
		limb.Name = bone.name
		limb.CFrame = if bone.parent > 0 then frame(bone.rest) else frame(bone.rest) - offset
		limb.Parent = if bone.parent > 0 then live[bone.parent] else mesh
		live[i] = limb
	end
	return {part = mesh, bones = live, offset = offset}
end

local function template(species: string): (Template?, string?)
	if generating[species] then generating[species].Event:Wait() end
	if templates[species] then return templates[species], nil end
	if failed[species] then return nil, failed[species] end
	local mutex = Instance.new("BindableEvent")
	generating[species] = mutex
	local parts, meshes, parents, maps = {}, {}, {}, {}
	local ok, result = pcall(function(): Template
		local data = require(assert(sources:FindFirstChild(species)))
		local geometry: ModelData = HttpService:JSONDecode(buffer.tostring(decompress(data.geometry)))
		local surfaces = {}
		for id, material in data.materials :: {[string]: SurfaceData} do
			local content = {}
			for field, encoded in {ColorMap = material.color, NormalMap = material.normal, RoughnessMap = material.roughness} do
				local image = pixels(encoded, material.size)
				table.insert(maps, image)
				content[field] = Content.fromObject(image)
			end
			local appearance = AssetService:CreateSurfaceAppearanceAsync(content)
			table.insert(parents, appearance)
			surfaces[id] = appearance
		end
		for _, partData in geometry.parts do
			local part = newMesh(partData, geometry.bones, parents, meshes)
			local appearance = surfaces[partData.material]:Clone()
			appearance.Parent = part.part
			for _, bone in part.bones do bone:SetAttribute("V3Bone", true) end
			table.insert(parts, part)
		end
		for _, surface in surfaces do surface:Destroy() end
		return {parts = parts, clips = geometry.animations, maps = maps, signature = string.format("%d bones", #geometry.bones)}
	end)
	if ok then
		templates[species] = result
	else
		for _, parent in parents do parent:Destroy() end
		for _, mesh in meshes do mesh:Destroy() end
		for _, image in maps do image:Destroy() end
		failed[species] = tostring(result)
		warn("Montaria V3 indisponível: " .. species .. " · " .. tostring(result))
	end
	generating[species] = nil
	mutex:Fire()
	task.defer(function() mutex:Destroy() end)
	return templates[species], failed[species]
end

local states = {
	Idle = {"idle", 0.56, true}, Walk = {"walk", 0.92, true},
	Takeoff = {"takeoff", 1.05, false}, Cruise = {"fly", 1, true}, Glide = {"glide", 0.7, true},
	TurnLeft = {"left", 1.1, true}, TurnRight = {"right", 1.1, true}, Dive = {"glide", 1, true},
	Boost = {"boost", 1.35, true}, Landing = {"idle", 0.8, false},
}

local function saddleFor(parent: Model, colorName: string?): MeshPart?
	if not saddleGeometry then
		local mesh = AssetService:CreateEditableMesh()
		if not mesh then return nil end
		local rows = {}
		for i = 0, 9 do
			local angle = i * math.pi * 0.2
			local x, z = math.cos(angle), math.sin(angle)
			rows[i + 1] = {
				mesh:AddVertex(Vector3.new(x * 1.43, -0.29 + math.abs(x) * 0.07, z * 1.09)),
				mesh:AddVertex(Vector3.new(x * 1.03, 0.21 + 0.32 * (math.abs(z) ^ 3), z * 1.04)),
			}
		end
		local seat = mesh:AddVertex(Vector3.new(0, 0.28, 0))
		local trim = mesh:AddColor(Color3.fromRGB(203, 159, 108), 1)
		local hide = mesh:AddColor(Color3.fromRGB(216, 207, 185), 1)
		for i, row in rows do
			local nextRow = rows[i % #rows + 1]
			for j, face in {{row[1], nextRow[1], row[2]}, {row[2], nextRow[1], nextRow[2]}, {row[2], nextRow[2], seat}} do
				local color = if j < 3 then trim else hide
				local id = mesh:AddTriangle(table.unpack(face))
				mesh:SetFaceColors(id, {color, color, color})
			end
		end
		local ok, art = pcall(function()
			return AssetService:CreateMeshPartAsync(makeStatic(mesh), {CollisionFidelity = Enum.CollisionFidelity.Box})
		end)
		if not ok then mesh:Destroy(); return nil end
		saddleGeometry = art
		art.Name = "ConclaveSaddle"
		art.Anchored = true
		art.CanCollide, art.CanTouch, art.CanQuery = false, false, false
		art.DoubleSided = true
		art.Material = Enum.Material.Fabric
	end
	if not saddleGeometry then return nil end
	local saddle = saddleGeometry:Clone()
	saddle.Color = Collection.saddles[1].color
	for _, item in Collection.saddles do if item.key == colorName then saddle.Color = item.color end end
	saddle.Parent = parent
	return saddle
end

function Models.create(parent: Instance, species: string, saddle: string?, temperament: string?): (Dragon?, string?)
	local cache, problem = template(species)
	if not cache then return nil, problem end
	if not parent:IsDescendantOf(game) then return nil, "Cena fechada" end
	local model = Instance.new("Model")
	model.Name = "V3Dragon_" .. species
	model:SetAttribute("V3Rig", cache.signature)
	model:SetAttribute("V3Saddle", saddle or "couro")
	local active: {ActivePart} = {}
	for _, source in cache.parts do
		local mesh = source.part:Clone()
		mesh.Parent = model
		local byName = {}
		for _, desc in mesh:GetDescendants() do if desc:IsA("Bone") then byName[desc.Name] = desc end end
		local bones = {}
		for index, bone in source.bones do bones[index] = byName[bone.Name] end
		table.insert(active, {part = mesh, offset = source.offset, bones = bones})
	end
	local seat = saddleFor(model, saddle)
	local seatOffset = if species == "fire" then Vector3.new(0, 2.72, 0.35)
		elseif species == "ice" then Vector3.new(0, 1.58, 0.35) else Vector3.new(0, 1.46, 0.51)
	model.Parent = parent
	local previous = ""
	local elapsed, sampledTime = 0, 0
	local speed = if temperament == "Ousado" then 1.13 elseif temperament == "Curioso" then 1.04 else 0.92
	local function pose(world: CFrame, state: string, dt: number)
		local selected = states[state] or states.Cruise
		if state ~= previous then elapsed, previous = 0, state end
		elapsed += dt * speed * selected[2]
		sampledTime += dt
		for _, mesh in active do mesh.part.CFrame = world * CFrame.new(mesh.offset) end
		if seat then seat.CFrame = world * CFrame.new(seatOffset) end
		if sampledTime < 1 / 32 then return end
		local blend = 1 - math.exp(-sampledTime * 14)
		sampledTime = 0
		local clip = cache.clips[selected[1]]
		local hold = not clip and (state == "Idle" or state == "Walk" or state == "Landing")
		clip = clip or cache.clips.fly
		local ratio = if hold then 0.29 + math.sin(elapsed * 2.1) * 0.045
			elseif selected[3] then (elapsed % clip.duration) / clip.duration else math.min(1, elapsed / clip.duration)
		local position = ratio * (#clip.frames - 1) + 1
		local i = math.floor(position)
		local A, B = clip.frames[i], clip.frames[math.min(i + 1, #clip.frames)]
		for _, mesh in active do
			for index, bone in mesh.bones do
				local k = (index - 1) * 7 + 1
				local nextFrame = frame(A, k):Lerp(frame(B, k), position - i)
				bone.Transform = bone.Transform:Lerp(nextFrame, blend)
			end
		end
	end
	return {model = model, pose = pose}, nil
end

return Models
