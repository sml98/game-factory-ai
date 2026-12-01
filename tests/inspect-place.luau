local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local filename, template, sceneFilename = table.unpack(process.args)
local objects = serde.decode("json", fs.readFile(sceneFilename)).scene.objects
local model = roblox.deserializePlace(fs.readFile(filename))
local world = model:GetService("Workspace"):FindFirstChild("FactoryScene")
assert(world and world:IsA("Folder"), "FactoryScene ausente")
assert(#world:GetDescendants() == #objects, "Quantidade de objetos divergente")
local byId = {}
for _, object in objects do byId[object.id] = object end
local instances = {}
local function verify(object)
	if instances[object.id] then return instances[object.id] end
	local parent = if object.parentId then verify(byId[object.parentId]) else world
	local item = parent:FindFirstChild(object.name)
	assert(item and item.ClassName == object.type, "Classe divergente: " .. object.name)
	if item:IsA("BasePart") then
		local vec = roblox.Vector3
		local frame = roblox.CFrame
		local x, y, z = table.unpack(object.rotation)
		local expected = frame.new(vec.new(table.unpack(object.position))) * frame.Angles(math.rad(x), math.rad(y), math.rad(z))
		local actual = {item.CFrame:GetComponents()}
		for i, component in {expected:GetComponents()} do
			assert(math.abs(actual[i] - component) < 0.001, "Transformação divergente: " .. object.name)
		end
		assert((item.Size - vec.new(table.unpack(object.size))).Magnitude < 0.001, "Dimensões divergentes")
		assert(item.Material.Name == object.material, "Material divergente")
		assert(item.Anchored == object.anchored and item.CanCollide == object.canCollide, "Física divergente")
		assert(math.abs(item.Transparency - object.transparency) < 0.001, "Transparência divergente")
		assert(item:GetAttribute("VendavalAsset") == object.asset, "Modelo decorativo divergente: " .. object.name)
		local color = item.Color
		for index, channel in {color.R, color.G, color.B} do
			local offset = 2 * index
			assert(math.abs(channel * 255 - tonumber(string.sub(object.color, offset, offset + 1), 16)) <= 1, "Cor divergente: " .. object.name)
		end
	end
	instances[object.id] = item
	return item
end
for _, object in objects do verify(object) end
local server = model:GetService("ServerScriptService")
if template == "animal" then
	assert(server:FindFirstChild("Economy"):IsA("ModuleScript"))
	assert(server:FindFirstChild("City"):IsA("Script"))
	assert(model:GetService("StarterPlayer").StarterPlayerScripts:FindFirstChild("CityHud"):IsA("LocalScript"))
	assert(world:FindFirstChild("TrainPad", true):IsA("Part"))
	assert(world:FindFirstChild("Entrada", true):IsA("SpawnLocation"))
elseif template == "vendaval" then
	assert(server:FindFirstChild("Vendaval"):IsA("Script"))
	assert(server:FindFirstChild("Profile"):IsA("ModuleScript"))
	assert(server:FindFirstChild("CommerceConfig"):IsA("ModuleScript"))
	assert(model:GetService("StarterPlayer").StarterPlayerScripts:FindFirstChild("Hangar"):IsA("LocalScript"))
	local shared = model:GetService("ReplicatedStorage"):FindFirstChild("VendavalShared")
	for _, name in {"Catalog", "Dragon", "Flight"} do assert(shared:FindFirstChild(name):IsA("ModuleScript")) end
	assert(world:FindFirstChild("VendavalLobby", true):IsA("SpawnLocation"))
	for index = 1, 8 do
		for _, route in {"Main", "High", "Dive"} do
			assert(world:FindFirstChild(string.format("Gate%02d", index) .. route, true):IsA("Part"))
		end
	end
elseif template == "vendaval-v3" then
	local shared = model:GetService("ReplicatedStorage"):FindFirstChild("VendavalV3Shared")
	assert(shared and shared:FindFirstChild("Flight") and shared:FindFirstChild("Models"))
	assert(server:FindFirstChild("Race"):IsA("Script"))
	local art = shared:FindFirstChild("Art")
	for _, species in {"fire", "ice", "storm", "Icons"} do assert(art:FindFirstChild(species):IsA("ModuleScript")) end
	assert(world:FindFirstChild("V3Spawn", true):IsA("SpawnLocation"))
	assert(world:FindFirstChild("Obstáculos de pedra", true):IsA("Folder"))
else
	assert(server:FindFirstChild("Welcome"):IsA("Script"))
end
print("DataModel desserializado e verificado: " .. tostring(#objects) .. " objetos")
