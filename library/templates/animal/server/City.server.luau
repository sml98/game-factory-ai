--!strict
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local Economy = require(script.Parent.Economy)

local isStudio = RunService:IsStudio()
local store = if isStudio then nil else DataStoreService:GetDataStore("AnimalEvolutionCity_v1")
local world = workspace:WaitForChild("FactoryScene")
local profiles: {[Player]: Economy.Profile} = {}
local busy: {[Player]: boolean} = {}
local lastAction: {[Player]: number} = {}

local function wear(name: string, head: BasePart, color: Color3, size: Vector3, offset: CFrame, accessory: boolean)
	local piece = Instance.new("Part")
	piece.Name = name
	piece.Size = size
	piece.Color = color
	piece.Material = if accessory then Enum.Material.Neon else Enum.Material.SmoothPlastic
	piece.Shape = if accessory then Enum.PartType.Cylinder else Enum.PartType.Block
	piece.CanCollide = false
	piece.CanTouch = false
	piece.CanQuery = false
	piece.Massless = true
	piece.CFrame = head.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = head
	weld.Part1 = piece
	weld.Parent = piece
	piece.Parent = head
end

local function equip(player: Player)
	local character = player.Character
	local head = if character then character:FindFirstChild("Head") else nil
	if not head or not head:IsA("BasePart") then return end
	local previous = head:FindFirstChild("CityCosmetic")
	if previous then previous:Destroy() end
	for _, name in {"CityEarLeft", "CityEarRight"} do
		local ear = head:FindFirstChild(name)
		if ear then ear:Destroy() end
	end
	local profile = profiles[player]
	if not profile then return end
	local stage = Economy.stage(profile)
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then humanoid.WalkSpeed = 14 + stage * 2 end
	local earColors = {Color3.fromRGB(222, 157, 105), Color3.fromRGB(242, 178, 124), Color3.fromRGB(242, 204, 139)}
	local height = 0.5 + stage * 0.1
	local earSize = Vector3.new(0.37, height, 0.36)
	wear("CityEarLeft", head, earColors[stage], earSize, CFrame.new(-0.47, 0.58 + height / 2, 0.05) * CFrame.Angles(0, 0, math.rad(15)), false)
	wear("CityEarRight", head, earColors[stage], earSize, CFrame.new(0.47, 0.58 + height / 2, 0.05) * CFrame.Angles(0, 0, math.rad(-15)), false)
	for _, item in Economy.items do
		if item.id == profile.equipped then
			wear("CityCosmetic", head, Color3.fromRGB(table.unpack(item.color)), Vector3.new(0.16, 1.45, 1.45), CFrame.new(0, 0.65, 0) * CFrame.Angles(0, 0, math.pi / 2), true)
			break
		end
	end
end

local function render(player: Player, profile: Economy.Profile)
	profiles[player] = profile
	player:SetAttribute("CityCoins", profile.coins)
	player:SetAttribute("CityXP", profile.xp)
	player:SetAttribute("CityStage", Economy.stage(profile))
	player:SetAttribute("CityEquipped", profile.equipped)
	for _, item in Economy.items do player:SetAttribute("CityOwns_" .. item.id, profile.owned[item.id] == true) end
	equip(player)
end

local function load(player: Player)
	player:SetAttribute("CityStatus", if isStudio then "Sessão local" else "Carregando progresso")
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Head", 5)
		if player.Character == character then equip(player) end
	end)
	local ok, profile = pcall(function()
		local raw = if store then store:GetAsync(tostring(player.UserId)) else nil
		return Economy.read(raw)
	end)
	if player.Parent ~= Players then return end
	if not ok then
		player:SetAttribute("CityStatus", "Progresso indisponível. Reconecte para tentar novamente.")
		warn("City load failed")
		return
	end
	render(player, profile)
	player:SetAttribute("CityStatus", if isStudio then "Sessão local" else "Progresso carregado")
end

local function update(player: Player, change: (Economy.Profile) -> Economy.Profile)
	if busy[player] or not profiles[player] then return end
	local now = os.clock()
	if now - (lastAction[player] or -10) < 2.5 then return end
	lastAction[player] = now
	busy[player] = true
	local ok, result = pcall(function()
		if not store then return change(Economy.read(profiles[player])) end
		return store:UpdateAsync(tostring(player.UserId), function(old)
			return change(Economy.read(old))
		end)
	end)
	busy[player] = nil
	if player.Parent ~= Players then return end
	if not ok then
		player:SetAttribute("CityStatus", "Falha ao salvar. Tente novamente.")
		warn("City update failed")
		return
	end
	render(player, result)
	player:SetAttribute("CityStatus", if isStudio then "Sessão local" else "Progresso salvo")
end

local function findPart(name: string): BasePart?
	local object = world:FindFirstChild(name, true)
	if object and object:IsA("BasePart") then return object end
	warn("City part missing: " .. name)
	return nil
end

local function prompt(name: string, action: string, title: string, handler: (Player) -> ())
	local object = findPart(name)
	if not object then return end
	local control = Instance.new("ProximityPrompt")
	control.ActionText = action
	control.ObjectText = title
	control.RequiresLineOfSight = false
	control.MaxActivationDistance = 10
	control.Parent = object
	control.Triggered:Connect(function(player)
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 and (root.Position - object.Position).Magnitude <= 12 then
			handler(player)
		end
	end)
end

prompt("TrainPad", "Treinar", "+5 moedas · +1 XP", function(player)
	update(player, Economy.train)
end)

for index, item in Economy.items do
	prompt("Style" .. index, "Comprar ou equipar", item.name .. " · " .. item.price .. " moedas", function(player)
		update(player, function(profile) return Economy.selectStyle(profile, item.id) end)
	end)
end

prompt("EvolutionGate", "Visitar", "Jardim · 6 XP", function(player)
	local profile = profiles[player]
	local destination = findPart("GardenArrival")
	if profile and Economy.canVisit(profile) and destination and player.Character then
		player.Character:PivotTo(destination.CFrame * CFrame.new(0, 4, 0))
	end
end)

prompt("GardenExit", "Voltar", "Praça Central", function(player)
	local destination = findPart("Entrada")
	if destination and player.Character then player.Character:PivotTo(destination.CFrame * CFrame.new(0, 4, 0)) end
end)

Players.PlayerAdded:Connect(load)
Players.PlayerRemoving:Connect(function(player)
	profiles[player] = nil
	lastAction[player] = nil
end)
for _, player in Players:GetPlayers() do task.spawn(load, player) end
