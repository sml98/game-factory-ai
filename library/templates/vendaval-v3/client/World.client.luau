--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AssetService = game:GetService("AssetService")
local RunService = game:GetService("RunService")
local world = workspace:WaitForChild("FactoryScene")
local shared = ReplicatedStorage:WaitForChild("VendavalV3Shared")
local sources = require(shared.Art.Scenery)
local collection = require(shared.Collection)
local Models = require(shared.Models)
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

local function pointLight(marker: BasePart, name: string)
	local light = Instance.new("PointLight")
	light.Color = if name:find("V3Pad") then Color3.fromRGB(255, 162, 67) else Color3.fromRGB(130, 218, 203)
	light.Range = 22
	light.Brightness = 1
	light.Parent = marker
end

local marked = {}
for _, marker in world:GetDescendants() do
	if not marker:IsA("BasePart") then continue end
	local key = marker:GetAttribute("VendavalAsset")
	if type(key) == "string" then
		local ok, part = pcall(scenery, key)
		if ok and part then
			local clone = part:Clone()
			clone.Size = marker.Size
			clone.CFrame = marker.CFrame
			clone.Color = marker.Color:Lerp(Color3.fromRGB(237, 239, 244), if string.sub(key, 1, 9) == "conclave-" then 0.45 else 0.61)
			clone.Parent = area
			marker.LocalTransparencyModifier = 1
		elseif not ok and templates[key] ~= false then
			warn("Cenário V3: " .. tostring(part))
			templates[key] = false
		end
	elseif marker.Name:find("^V3Pad") then
		pointLight(marker, marker.Name)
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
		fire.Heat, fire.Size = 5, 1.6
		fire.Parent = marker
		pointLight(marker, "V3Pad")
	elseif marker.Name:find("^V3Show") then
		table.insert(marked, marker)
	end
end

-- Load display rigs one at a time. Race clients reuse the local mesh and texture sources.
task.spawn(function()
	local displays = {}
	for _, marker in marked do
		local key = string.lower(string.sub(marker.Name, 7))
		local result = Models.create(area, key)
		if result then
			local frame = marker.CFrame * CFrame.Angles(0, math.pi, 0)
			result.pose(frame, "Idle", 0.08)
			table.insert(displays, {model = result, frame = frame})
			local name = Instance.new("BillboardGui")
			name.Size = UDim2.fromOffset(140, 26)
			name.StudsOffset = Vector3.new(0, 9, 0)
			name.MaxDistance = 65
			name.Parent = marker
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.Text = collection.dragons[key].name
			label.Font = Enum.Font.Garamond
			label.TextSize = 22
			label.TextColor3 = collection.dragons[key].color
			label.TextStrokeTransparency = 0.35
			label.Parent = name
		end
	end
	RunService.RenderStepped:Connect(function(dt)
		local camera = workspace.CurrentCamera
		if not camera then return end
		for _, show in displays do
			if (camera.CFrame.Position - show.frame.Position).Magnitude < 95 then show.model.pose(show.frame, "Idle", dt) end
		end
	end)
end)
