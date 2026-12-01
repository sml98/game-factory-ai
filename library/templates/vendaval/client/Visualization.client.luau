--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local shared = ReplicatedStorage:WaitForChild("VendavalShared")
local VendorVisuals = require(shared.VendorVisuals)
local scene = workspace:WaitForChild("FactoryScene")
local mounts = workspace:WaitForChild("VendavalMounts")
local localArt = Instance.new("Folder")
localArt.Name = "VendavalLocalArt"
localArt.Parent = workspace

local function decorate(item: Instance)
	if not item:IsA("BasePart") then return end
	local key = item:GetAttribute("VendavalAsset")
	if type(key) ~= "string" then return end
	local mesh = VendorVisuals.scenery(key, localArt, item)
	if mesh then
		item.LocalTransparencyModifier = 1
		item.Destroying:Connect(function() mesh:Destroy() end)
	end
end

-- Caches the five source meshes, then clones them for scene markers.
task.spawn(function()
	for _, item in scene:GetDescendants() do decorate(item) end
	scene.DescendantAdded:Connect(decorate)
end)

local riding = {} :: {[Model]: {root: BasePart, rig: {model: Model, root: BasePart, pose: (CFrame, number, number, boolean) -> ()}}}
local function mountAdded(item: Instance)
	if not item:IsA("Model") then return end
	local style = item:GetAttribute("VendavalStyle")
	local root = item:WaitForChild("Mount", 4)
	if type(style) ~= "string" or not root or not root:IsA("BasePart") or item.Parent ~= mounts then return end
	local primary = item:GetAttribute("VendavalColor")
	local accent = item:GetAttribute("VendavalAccent")
	local personality = item:GetAttribute("VendavalTemperament")
	local slots: {[string]: string} = {}
	for _, slot in {"skin", "horns", "wings", "tail"} do
		local value = item:GetAttribute("Vendaval_" .. slot)
		if type(value) == "string" then slots[slot] = value end
	end
	local rig = VendorVisuals.dragon(localArt, "Dragon-" .. item.Name, style, {
		primary = if type(primary) == "string" then primary else "indigo",
		accent = if type(accent) == "string" then accent else "ouro",
		personality = if type(personality) == "string" then personality else "sereno",
		slots = slots,
	})
	if not rig then return end
	if item.Parent ~= mounts then rig.model:Destroy(); return end
	riding[item] = {root = root, rig = rig}
	rig.pose(root.CFrame, os.clock(), 0, true)
	for _, child in item:GetChildren() do
		if child:IsA("BasePart") and child ~= root then child.LocalTransparencyModifier = 1 end
	end
end

mounts.ChildAdded:Connect(function(item) task.spawn(mountAdded, item) end)
for _, item in mounts:GetChildren() do task.spawn(mountAdded, item) end
mounts.ChildRemoved:Connect(function(item)
	if not item:IsA("Model") then return end
	local previous = riding[item]
	if previous then
		riding[item] = nil
		previous.rig.model:Destroy()
	end
end)
RunService.RenderStepped:Connect(function()
	local time = os.clock()
	local camera = workspace.CurrentCamera
	for model, entry in riding do
		local frame = entry.root.CFrame
		if not camera or (frame.Position - camera.CFrame.Position).Magnitude <= 260 or model.Name == tostring(Players.LocalPlayer.UserId) then
			entry.rig.pose(frame, time, 0, true)
		else
			entry.rig.root.Position = frame.Position
		end
	end
end)
