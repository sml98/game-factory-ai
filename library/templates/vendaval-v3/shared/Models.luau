--!strict
local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local HttpService = game:GetService("HttpService")
local UserInput = game:GetService("UserInputService")
local Collection = require(script.Parent.Collection)
local sources = script.Parent:WaitForChild("Art")
local Models = {}

type BoneData = {name: string, parent: number, rest: {number}, absolute: {number}}
type SurfaceData = {size: number, color: string, normal: string?, roughness: string?}
type Clip = {duration: number, frames: {{number}}}
type PartData = {anchor: {number}, material: string, geometry: {{number}}, faces: {number}}
type ModelData = {parts: {PartData}, bones: {BoneData}, animations: {[string]: Clip}}
type PartTemplate = {part: MeshPart, offset: Vector3, bones: {Bone}}
type Template = {parts: {PartTemplate}, clips: {[string]: Clip}, maps: {EditableImage}, signature: string, bones: {BoneData}}
type ActivePart = {part: MeshPart, offset: Vector3, bones: {Bone}}
export type Dragon = {model: Model, pose: (CFrame, string, number) -> (), mouth: () -> CFrame?, saddle: () -> CFrame}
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

local function pixels(encoded: string, width: number, limit: number?): EditableImage
	local data = decompress(encoded)
	local target = math.min(width, limit or width)
	if target < width then
		local sample = width / target
		local small = buffer.create(target * target * 4)
		for y = 0, target - 1 do
			local row = math.floor((y + 0.5) * sample) * width
			for x = 0, target - 1 do
				local index = row + math.floor((x + 0.5) * sample)
				buffer.writeu32(small, (y * target + x) * 4, buffer.readu32(data, index * 4))
			end
		end
		data = small
	end
	local size = Vector2.new(target, target)
	local image = assert(AssetService:CreateEditableImage({Size = size}), "Memória de textura indisponível")
	image:WritePixelsBuffer(Vector2.zero, size, data)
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
				local image = pixels(encoded, material.size, if UserInput.TouchEnabled then 256 else nil)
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
		return {parts = parts, clips = geometry.animations, maps = maps, signature = string.format("%d bones", #geometry.bones), bones = geometry.bones}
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
	ShowIdle = {"idle", 0.72, true}, ShowRest = {"glide", 0.6, true},
	ShowInspect = {"idle", 0.83, true}, ShowWings = {"fly", 0.8, true},
	ShowGreeting = {"roar", 1.05, false},
}

local heads = {fire = "DEF-neck.004_012", ice = "Head", storm = "Head"}
local spineNames = {fire = "DEF-Spine.004_06", ice = "Body", storm = "Spine1"}
local spineTargets = {fire = 2.4, ice = 1.0, storm = 1.2}
local spineBackOffsets = {fire = Vector3.new(0, 1.15, 0.25), ice = Vector3.new(0, 1.05, 0.1), storm = Vector3.new(0, 1.25, -0.95)}
local neckRefs = {fire = "DEF-neck.004_012", ice = "Neck", storm = "Neck2"}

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

local petScales = {
	baby = {fire = 0.20, ice = 0.25, storm = 0.15},
	juvenile = {fire = 0.30, ice = 0.36, storm = 0.23},
}

local function createDragonRig(
	parent: Instance, species: string, saddle: string?, temperament: string?, skin: string?,
	exhibition: boolean?, petStage: string?
): (Dragon?, string?)
	local cache, problem = template(species)
	if not cache then return nil, problem end
	if not parent:IsDescendantOf(game) then return nil, "Cena fechada" end
	local isPet = petStage ~= nil
	local scale = if isPet then ((petScales[petStage :: string] or petScales.baby)[species] or 0.22) else 1
	local model = Instance.new("Model")
	model.Name = if isPet then ("V3PetRig_" .. species) else ("V3Dragon_" .. species)
	model:SetAttribute("V3Rig", cache.signature)
	model:SetAttribute("V3Saddle", saddle or "couro")
	model:SetAttribute("V3Skin", skin or "original")
	if petStage then model:SetAttribute("V3PetStage", petStage) end
	local tint = Color3.new(1, 1, 1)
	if not isPet then
		for _, style in Collection.skins do if style.key == skin then tint = style.color; break end end
	end
	local active: {ActivePart} = {}
	for _, source in cache.parts do
		local mesh = source.part:Clone()
		if scale ~= 1 then mesh.Size = source.part.Size * scale end
		local surface = mesh:FindFirstChildOfClass("SurfaceAppearance")
		if surface and tint ~= Color3.new(1, 1, 1) then surface.Color = tint end
		mesh.Parent = model
		local byName = {}
		for _, desc in mesh:GetDescendants() do
			if desc:IsA("Bone") then
				if scale ~= 1 then desc.CFrame = CFrame.new(desc.CFrame.Position * scale) * desc.CFrame.Rotation end
				byName[desc.Name] = desc
			end
		end
		local bones = {}
		for index, bone in source.bones do bones[index] = byName[bone.Name] end
		table.insert(active, {part = mesh, offset = source.offset * scale, bones = bones})
	end
	local seat = if exhibition or isPet then nil else saddleFor(model, saddle)
	local seatOffset = Collection.seatOffsets[species] * scale
	local headIndex: number?
	local saddleIndex: number?
	local teethTopIndex: number?
	local teethBotIndex: number?
	local jawIndex: number?
	local neckRefIndex: number?
	local tailIndices: {[number]: boolean} = {}
	local folds: {[number]: {axis: Vector3, direction: number}} = {}
	for i, bone in cache.bones do
		if bone.name == heads[species] then headIndex = i end
		if bone.name == spineNames[species] then saddleIndex = i end
		if bone.name == neckRefs[species] then neckRefIndex = i end
		if bone.name == "DEF-Teeth_Top_013" then teethTopIndex = i end
		if bone.name == "DEF-Teeth_Bottom_016" then teethBotIndex = i end
		if bone.name == "Jaw" then jawIndex = i end
		if string.find(string.lower(bone.name), "tail") then tailIndices[i] = true end
		if exhibition and (bone.name:match("^Wing[LR]1$") or bone.name:match("^DEF%-Wing_Base%.[LR]_")) then
			local rest = frame(bone.absolute)
			folds[i] = {axis = rest:VectorToObjectSpace(Vector3.zAxis), direction = math.sign(rest.Position.X)}
		end
	end
	local defaultSpineLocal = (if saddleIndex then frame(cache.bones[saddleIndex].absolute).Position else Vector3.zero) * scale
	local lastBaseWorld = CFrame.identity
	local lastMeshWorld: CFrame? = nil
	local lastSaddleCF = CFrame.new(seatOffset)
	local function getBone(idx: number?): Bone?
		return if idx and active[1] then active[1].bones[idx] else nil
	end
	local function mouth(): CFrame?
		local forward = lastBaseWorld.LookVector
		if species == "fire" then
			local topB, botB, neckB = getBone(teethTopIndex), getBone(teethBotIndex), getBone(neckRefIndex)
			if topB and botB then
				local mid = (topB.TransformedWorldCFrame.Position + botB.TransformedWorldCFrame.Position) * 0.5
				local ref = if neckB then (mid - neckB.TransformedWorldCFrame.Position) else forward
				local dir = if ref.Magnitude > 0.1 then ref.Unit else forward
				dir = Vector3.new(dir.X, math.clamp(dir.Y, -0.05, 0.25), dir.Z)
				if dir.Magnitude < 0.08 then dir = forward end
				dir = (dir.Unit + forward * 0.65).Unit
				local pos = mid + dir * (0.45 * scale)
				return CFrame.lookAt(pos, pos + dir * 3.0)
			end
		elseif species == "storm" then
			local headB, jawB, neckB = getBone(headIndex), getBone(jawIndex), getBone(neckRefIndex)
			if headB and jawB then
				local hPos, jPos = headB.TransformedWorldCFrame.Position, jawB.TransformedWorldCFrame.Position
				local mid = (hPos + jPos) * 0.5
				local ref = if neckB then (hPos - neckB.TransformedWorldCFrame.Position) else forward
				local dir = if ref.Magnitude > 0.1 then ((ref.Unit + forward * 0.5).Unit) else forward
				local pos = mid + dir * (1.45 * scale)
				return CFrame.lookAt(pos, pos + dir * 4.0)
			end
		elseif species == "ice" then
			local headB, neckB = getBone(headIndex), getBone(neckRefIndex)
			if headB then
				local hPos = headB.TransformedWorldCFrame.Position
				local ref = if neckB then (hPos - neckB.TransformedWorldCFrame.Position) else forward
				local dir = if ref.Magnitude > 0.1 then ref.Unit else forward
				local pos = hPos + dir * (2.55 * scale) - Vector3.new(0, 0.22 * scale, 0)
				return CFrame.lookAt(pos, pos + dir * 3.0)
			end
		end
		return nil
	end
	local function saddleCFrame(): CFrame
		return lastSaddleCF
	end
	model.Parent = parent
	local previous = ""
	local elapsed, sampledTime, settle, lift, airBlend = 0, 0, 0, 0, 0
	local speed = if isPet then (if petStage == "baby" then 1.55 else 1.18)
		elseif temperament == "Ousado" then 1.13 elseif temperament == "Curioso" then 1.04 else 0.92
	local function pose(world: CFrame, state: string, dt: number)
		local selected = states[state] or states.Cruise
		if state ~= previous then elapsed, previous = 0, state end
		elapsed += dt * speed * selected[2]
		sampledTime += dt
		local airborne = state == "Takeoff" or state == "Cruise" or state == "Glide" or state == "TurnLeft" or state == "TurnRight" or state == "Dive" or state == "Boost"
		settle += ((if state == "ShowRest" then 1 else 0) - settle) * (1 - math.exp(-dt * 4))
		lift += ((if state == "ShowWings" then math.sin(math.min(1, elapsed / 2.5) * math.pi) * 1.15 else 0) - lift)
			* (1 - math.exp(-dt * 5))
		airBlend += ((if airborne then 1 else 0) - airBlend) * (1 - math.exp(-dt * 5.5))
		local baseWorld = world * CFrame.new(0, (lift - (if species == "fire" then 0.45 else 1.2) * settle) * scale, 0)
			* CFrame.Angles(-0.10 * settle, 0, 0)
		lastBaseWorld = baseWorld
		local saddleBone = getBone(saddleIndex)
		local meshWorld: CFrame
		if not exhibition and saddleBone then
			local pivotOffset = if lastMeshWorld then lastMeshWorld:PointToObjectSpace(saddleBone.TransformedWorldCFrame.Position) else defaultSpineLocal
			local spinRot = if species == "fire" then CFrame.Angles(-0.78 * airBlend, 0, 0) else CFrame.identity
			local targetY = (spineTargets[species] or 1.4) * scale
			meshWorld = baseWorld * CFrame.new(0, targetY, 0) * spinRot * CFrame.new(-pivotOffset)
			local backOff = (spineBackOffsets[species] or Vector3.new(0, 1.1, 0)) * scale
			lastSaddleCF = baseWorld * CFrame.new(0, targetY, 0) * CFrame.new(backOff)
		else
			meshWorld = if species == "fire"
				then baseWorld * CFrame.new(0, 0.55 * airBlend * scale, -0.35 * airBlend * scale) * CFrame.Angles(-0.62 * airBlend, 0, 0)
				else baseWorld
			local rawAir = Collection.flightSeatOffsets[species]
			local airSeat = if rawAir then rawAir * scale else seatOffset
			lastSaddleCF = baseWorld * CFrame.new(seatOffset:Lerp(airSeat, airBlend))
		end
		lastMeshWorld = meshWorld
		for _, mesh in active do mesh.part.CFrame = meshWorld * CFrame.new(mesh.offset) end
		if seat then seat.CFrame = lastSaddleCF end
		if sampledTime < 1 / 32 then return end
		local blend = 1 - math.exp(-sampledTime * 14)
		sampledTime = 0
		local clip = cache.clips[selected[1]]
		local calm = state == "Idle" or state == "Walk" or state == "Landing" or state == "ShowIdle" or state == "ShowRest" or state == "ShowInspect"
		local hold = not clip and calm
		clip = clip or (if calm or state == "ShowGreeting" then cache.clips.idle or cache.clips.glide else nil) or cache.clips.fly
		local ratio = if hold then 0.29 + math.sin(elapsed * 2.4) * 0.15
			elseif selected[3] then (elapsed % clip.duration) / clip.duration else math.min(1, elapsed / clip.duration)
		local position = ratio * (#clip.frames - 1) + 1
		local i = math.floor(position)
		local A, B = clip.frames[i], clip.frames[math.min(i + 1, #clip.frames)]
		for _, mesh in active do
			for index, bone in mesh.bones do
				local k = (index - 1) * 7 + 1
				local rawNext = frame(A, k):Lerp(frame(B, k), position - i)
				local nextFrame = if scale ~= 1 then CFrame.new(rawNext.Position * scale) * rawNext.Rotation else rawNext
				local fold = folds[index]
				if fold then nextFrame *= CFrame.fromAxisAngle(fold.axis, fold.direction * settle * 0.49) end
				if index == headIndex then
					if isPet then
						local lookUp = if petStage == "baby" then 0.18 else 0.06
						nextFrame *= CFrame.Angles(lookUp + math.sin(elapsed * 2.2) * 0.08, math.sin(elapsed * 1.4) * 0.14, 0)
					elseif state == "ShowInspect" then
						nextFrame *= CFrame.Angles(math.sin(elapsed * 4) * 0.14, math.sin(elapsed * 2.5) * 0.28, 0)
					elseif state == "ShowGreeting" then
						nextFrame *= CFrame.Angles(-math.sin(math.min(1, elapsed / 2.6) * math.pi) * 0.25, 0, 0)
					end
				elseif isPet and petStage == "baby" and tailIndices[index] then
					nextFrame *= CFrame.Angles(0.06, math.sin(elapsed * 3.8 + index * 0.35) * 0.08, 0)
				end
				bone.Transform = bone.Transform:Lerp(nextFrame, blend)
			end
		end
	end
	return {model = model, pose = pose, mouth = mouth, saddle = saddleCFrame}, nil
end

function Models.create(parent: Instance, species: string, saddle: string?, temperament: string?, skin: string?, exhibition: boolean?): (Dragon?, string?)
	return createDragonRig(parent, species, saddle, temperament, skin, exhibition, nil)
end

function Models.createPet(parent: Instance, species: string, stage: string?): (Dragon?, string?)
	return createDragonRig(parent, species, nil, nil, nil, false, if stage == "juvenile" then "juvenile" else "baby")
end

return Models
