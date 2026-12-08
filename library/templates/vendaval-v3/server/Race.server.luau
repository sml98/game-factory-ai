--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local MarketplaceService = game:GetService("MarketplaceService")
local shared = ReplicatedStorage:WaitForChild("VendavalV3Shared")
local Flight = require(shared.Flight)
local Collection = require(shared.Collection)
local Course = require(shared.Course)
local Stream = require(shared.RacerStreamRules)
local RaceFlow = require(shared.RaceFlowRules)
local IslandTransit = require(shared.IslandTransit)
local Commerce = require(script.Parent.CommerceConfig)
local ProfileStore = require(script.Parent.ProfileStore)
local scene = workspace:WaitForChild("FactoryScene")
local gates, pads, start, destination = Course.markers(scene)
local touchdown = (scene:FindFirstChild("V3Touchdown", true) :: BasePart).Position
local sweep = Course.sweep(scene)

local runtime = Instance.new("Folder")
runtime.Name = "VendavalV3"
local command = Instance.new("RemoteEvent")
command.Name = "Command"
command.Parent = runtime
local events = Instance.new("RemoteEvent")
events.Name = "Events"
events.Parent = runtime
local inputs = Instance.new("UnreliableRemoteEvent")
inputs.Name = "Inputs"
inputs.Parent = runtime
local poses = Instance.new("UnreliableRemoteEvent")
poses.Name = "Poses"
poses.Parent = runtime
local telemetry = Instance.new("UnreliableRemoteEvent")
telemetry.Name = "Telemetry"
telemetry.Parent = runtime
runtime.Parent = ReplicatedStorage

type EggProgress = {owned: boolean, progress: number, stage: string}
type Look = {name: string, temperament: string, saddle: string, skin: string?}
type Profile = {
	active: string, looks: {[string]: Look}, owned: {[string]: boolean}, tokens: number,
	rating: number, wins: number, best: number, outfit: string?,
	eggs: {[string]: EggProgress}?, activePet: string?, wings: string?,
	wingLevel: number?, wingPalette: string?, receipts: {[string]: number}?,
}
type Racer = {
	player: Player, slot: number, species: string, look: Look, state: Flight.State, input: Flight.Input,
	lastMove: number, lastActive: number, ready: number, abilityTimes: {number}, result: number?, resolved: boolean, seq: number,
	root: BasePart, humanoid: Humanoid, anchored: boolean, orientation: boolean, seated: boolean, joined: number,
}
type Match = {id: number, began: number, ranked: boolean, racers: {Racer}, dnfAt: number?, returning: number?, votes: {[Player]: RaceFlow.Choice}}
-- ProfileStore owns the DataStore lease (V1 Saves pattern): load claims the row,
-- write persists under the lease, grantReceipt is atomic. Commerce stays disabled
-- until real product IDs are configured (CommerceConfig.enabled == false).
local store = ProfileStore.new()
local profiles: {[Player]: Profile} = {}
local waiting: {Player} = {}
local riders: {[Player]: Racer} = {}
local matches: {Match} = {}
local lastCommand: {[Player]: number} = {}
local lastNurture: {[Player]: number} = {}
local releaseTransitIfNeeded: ((Player) -> ())? = nil
local serial = 0
local queueAt: number? = nil
local soloQueueAt: number? = nil

local npcRay = RaycastParams.new()
npcRay.FilterType = Enum.RaycastFilterType.Include
npcRay.FilterDescendantsInstances = {scene}
npcRay.RespectCanCollide = true

local stations = {
	Stable = {"Conselheira Miriel", "Escolher dragão"}, Workshop = {"Seleiro Dorian", "Personalizar"},
	Practice = {"Instrutora Freya", "Treinar"}, Race = {"Arauto Aldren", "Inscrever-se"},
	Ranking = {"Mestre do Conclave", "Ver classificação"}, Credits = {"Cronista Elara", "Ver créditos"},
	Powers = {"Guardião Kael", "Conhecer poderes"}, Hearth = {"Anfitriã Lívia", "Conversar"},
	Nursery = {"Cuidadora Lyra", "Berçário de Ovos"}, Wings = {"Artesão Vaelen", "Vitrine de Asas"},
}
for key, info in stations do
	local marker = scene:FindFirstChild("V3" .. key, true)
	if not marker or not marker:IsA("BasePart") then continue end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "V3Station_" .. key
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.ActionText, prompt.ObjectText = info[2], info[1]
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0.15
	prompt.Parent = marker
	prompt.Triggered:Connect(function(player)
		if not riders[player] then events:FireClient(player, "station", key) end
	end)
	task.spawn(function()
		local description = Instance.new("HumanoidDescription")
		description.HeadColor, description.LeftArmColor, description.RightArmColor = Color3.fromRGB(171, 129, 101), Color3.fromRGB(171, 129, 101), Color3.fromRGB(171, 129, 101)
		description.TorsoColor, description.LeftLegColor, description.RightLegColor = marker.Color, Color3.fromRGB(49, 45, 57), Color3.fromRGB(49, 45, 57)
		local ok, figure = pcall(function() return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15) end)
		description:Destroy()
		if not ok then return end
		figure.Name = info[1]
		for _, node in figure:GetDescendants() do
			if node:IsA("BasePart") then node.CanCollide = false; node.CanQuery = false; node.CanTouch = false end
		end
		local human = figure:FindFirstChildOfClass("Humanoid")
		if human then human.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end
		local baseXZ = (marker.CFrame * CFrame.new(3.6, 0, -1)).Position
		local hit = workspace:Raycast(Vector3.new(baseXZ.X, marker.Position.Y + 10, baseXZ.Z), Vector3.new(0, -32, 0), npcRay)
		local groundY = if hit then hit.Position.Y else 82.0
		local rootH = if figure.PrimaryPart then figure.PrimaryPart.Size.Y * 0.5 else 1.0
		local footOffset = if human then human.HipHeight + rootH else 3.0
		local targetCF = CFrame.new(baseXZ.X, groundY + footOffset, baseXZ.Z) * (marker.CFrame.Rotation * CFrame.Angles(0, math.pi, 0))
		if figure.PrimaryPart then figure.PrimaryPart.Anchored = true end
		figure:PivotTo(targetCF)
		local torso = figure:FindFirstChild("UpperTorso")
		local head = figure:FindFirstChild("Head")
		local function dress(parentPart: Instance?, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material)
			if not parentPart or not parentPart:IsA("BasePart") then return end
			local p = Instance.new("Part")
			p.Name = name
			p.Size = size
			p.CFrame = parentPart.CFrame * offset
			p.Color = color
			p.Material = material
			p.Massless = true
			p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
			p.Parent = figure
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1, w.Parent = parentPart, p, p
		end
		local accent = marker.Color
		local leather = Color3.fromRGB(64, 43, 35)
		local gold = Color3.fromRGB(196, 155, 86)
		dress(torso, "ConclaveTunic", Vector3.new(2.14, 1.85, 1.18), CFrame.new(0, -0.1, 0), accent:Lerp(Color3.fromRGB(42, 46, 60), 0.35), Enum.Material.Fabric)
		dress(torso, "ConclaveBelt", Vector3.new(2.22, 0.32, 1.26), CFrame.new(0, -0.78, 0), leather, Enum.Material.Leather)
		dress(torso, "ConclaveBuckle", Vector3.new(0.45, 0.36, 0.12), CFrame.new(0, -0.78, -0.62), gold, Enum.Material.Metal)
		dress(torso, "ConclavePauldronL", Vector3.new(0.85, 0.55, 1.05), CFrame.new(-1.18, 0.45, 0) * CFrame.Angles(0, 0, 0.18), gold, Enum.Material.Metal)
		dress(torso, "ConclavePauldronR", Vector3.new(0.85, 0.55, 1.05), CFrame.new(1.18, 0.45, 0) * CFrame.Angles(0, 0, -0.18), gold, Enum.Material.Metal)
		dress(torso, "ConclaveCape", Vector3.new(1.85, 2.75, 0.14), CFrame.new(0, -0.82, 0.68) * CFrame.Angles(0.10, 0, 0), accent:Lerp(Color3.fromRGB(32, 28, 42), 0.45), Enum.Material.Fabric)
		dress(head, "ConclaveHood", Vector3.new(1.36, 0.92, 1.36), CFrame.new(0, 0.34, 0.06), accent:Lerp(Color3.fromRGB(42, 46, 60), 0.42), Enum.Material.Fabric)
		if head and head:IsA("BasePart") then
			local tag = Instance.new("BillboardGui")
			tag.Size = UDim2.fromOffset(170, 34)
			tag.StudsOffset = Vector3.new(0, 2.2, 0)
			tag.MaxDistance = 22
			tag.AlwaysOnTop = false
			tag.Parent = head
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.Garamond
			label.TextSize = 18
			label.TextColor3 = Color3.fromRGB(247, 224, 184)
			label.TextStrokeTransparency = 0.25
			label.Text = info[1]
			label.Parent = tag
		end
		figure.Parent = workspace
	end)
end

for _, species in Collection.order do
	local suffix = string.upper(string.sub(species, 1, 1)) .. string.sub(species, 2)
	local marker = scene:FindFirstChild("V3Show" .. suffix, true)
	if not marker or not marker:IsA("BasePart") then continue end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.ObjectText, prompt.ActionText = Collection.dragons[species].name, "Cumprimentar"
	prompt.MaxActivationDistance, prompt.RequiresLineOfSight = 16, false
	prompt.Parent = marker
	prompt.Triggered:Connect(function(player)
		if riders[player] then return end
		local now = workspace:GetServerTimeNow()
		local last = marker:GetAttribute("V3Greeting")
		if type(last) == "number" and now - last < 5 then return end
		marker:SetAttribute("V3Greeting", now)
	end)
end

for _, eggDef in Collection.eggs do
	local suffix = string.upper(string.sub(eggDef.species, 1, 1)) .. string.sub(eggDef.species, 2)
	local marker = scene:FindFirstChild("V3EggNest" .. suffix, true)
	if not marker or not marker:IsA("BasePart") then continue end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.ObjectText, prompt.ActionText = eggDef.label, "Inspecionar ninho"
	prompt.MaxActivationDistance, prompt.RequiresLineOfSight = 10, false
	prompt.Parent = marker
	prompt.Triggered:Connect(function(player)
		if not riders[player] then events:FireClient(player, "station", "Nursery") end
	end)
end

for i = 1, 4 do
	local marker = scene:FindFirstChild("V3WingDisplay" .. i, true)
	local wingDef = Collection.wings[i + 1]
	if not marker or not marker:IsA("BasePart") or not wingDef then continue end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.ObjectText, prompt.ActionText = wingDef.label, "Ver na vitrine"
	prompt.MaxActivationDistance, prompt.RequiresLineOfSight = 10, false
	prompt.Parent = marker
	prompt.Triggered:Connect(function(player)
		if not riders[player] then events:FireClient(player, "station", "Wings") end
	end)
end

for _, marker in scene:GetDescendants() do
	if not marker:IsA("BasePart") or not marker.Name:match("^V3Seat ") then continue end
	local seat = Instance.new("Seat")
	seat.Name = "Banco da varanda"
	seat.Size, seat.CFrame, seat.Color, seat.Material = marker.Size, marker.CFrame, marker.Color, marker.Material
	seat.Anchored = true
	seat.Parent = marker
end

local function syncPlayerAttributes(player: Player)
	local profile = profiles[player]
	if not profile then return end
	local eggs = profile.eggs
	local petSpecies = profile.activePet
	local stage: string? = nil
	if petSpecies and eggs then
		for _, eggDef in Collection.eggs do
			if eggDef.species == petSpecies and eggs[eggDef.key] and eggs[eggDef.key].stage ~= "egg" then
				stage = eggs[eggDef.key].stage
				break
			end
		end
	end
	player:SetAttribute("V3PetSpecies", if stage then petSpecies else nil)
	player:SetAttribute("V3PetStage", stage)
	player:SetAttribute("V3Wings", profile.wings or "none")
	player:SetAttribute("V3WingPalette", profile.wingPalette or "default")
	player:SetAttribute("V3WingLevel", math.clamp(profile.wingLevel or 1, 1, #Collection.wingUpgrades))
	if not player:GetAttribute("V3WingAnim") then player:SetAttribute("V3WingAnim", "rest") end
	if player:GetAttribute("V3WingSpeed") == nil then player:SetAttribute("V3WingSpeed", 0) end
end

local function outfitAvatar(player: Player, character: Model)
	local profile = profiles[player]
	if not profile then return end
	local neck = character:FindFirstChild("Head") or character:WaitForChild("Head", 8)
	if player.Character ~= character or not neck or not neck:IsA("BasePart") then return end
	local old = character:FindFirstChild("ConclavePilotScarf")
	if old then old:Destroy() end
	local color
	for _, outfit in Collection.outfits do
		if outfit.key == profile.outfit and outfit.key ~= "original" then color = outfit.color; break end
	end
	if not color then return end
	local costume = Instance.new("Model")
	costume.Name = "ConclavePilotScarf"
	local scale = math.max(0.65, neck.Size.X * 0.5)
	local collar = neck.CFrame * CFrame.new(0, -neck.Size.Y * 0.54, 0)
	for _, panel in {
		{Vector3.new(1.38, 0.22, 1.08), CFrame.Angles(0, 0, 0.09), color},
		{Vector3.new(1.28, 0.18, 1.02), CFrame.new(0, -0.15, 0), color:Lerp(Color3.new(), 0.22)},
		{Vector3.new(0.27, 0.6, 0.12), CFrame.new(0.33, -0.32, -0.51) * CFrame.Angles(0, 0.13, -0.26), color},
	} do
		local fabric = Instance.new("Part")
		fabric.Size, fabric.CFrame, fabric.Color = panel[1] * scale, collar * panel[2], panel[3]
		fabric.Material = Enum.Material.Fabric
		fabric.Massless = true
		fabric.CanCollide, fabric.CanTouch, fabric.CanQuery = false, false, false
		fabric.Parent = costume
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1, weld.Parent = neck, fabric, fabric
	end
	costume.Parent = character
end

local function load(player: Player)
	-- ProfileStore.load retries with backoff and validates the row (version + clamps).
	-- On failure it returns nil and the player keeps no profile: never hand out a
	-- fresh profile over stored progress, and never overwrite a future version.
	local profile, err = store:load(player.UserId)
	if not profile then
		warn("Vendaval V3: falha ao carregar perfil", player.UserId, err)
		events:FireClient(player, "notice", "Progresso temporariamente indisponível.")
		return
	end
	if player.Parent == Players then
		if Commerce.enabled then
			for passKey, passCfg in Commerce.passes do
				if passCfg.id > 0 and not profile.owned["pass:" .. passKey] then
					local ownedOk, owns = pcall(function() return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passCfg.id) end)
					if ownedOk and owns then
						profile.owned["pass:" .. passKey] = true
					end
				end
			end
		end
		profiles[player] = profile
		syncPlayerAttributes(player)
		events:FireClient(player, "profile", profile)
		player.CharacterAdded:Connect(function(character)
			player:SetAttribute("V3WingAnim", "rest")
			player:SetAttribute("V3WingSpeed", 0)
			outfitAvatar(player, character)
		end)
		if player.Character then
			task.spawn(outfitAvatar, player, player.Character)
		end
	end
end

local function save(player: Player)
	local profile = profiles[player]
	if profile then
		if not store:write(player.UserId, profile, false) then
			warn("Vendaval V3: falha ao salvar perfil", player.UserId)
		end
	end
end

local function matchFor(player: Player): Match?
	for _, match in matches do
		for _, racer in match.racers do if racer.player == player then return match end end
	end
	return nil
end

local function join(group: {Player}, ranked: boolean)
	serial += 1
	local time = workspace:GetServerTimeNow()
	local match: Match = {id = serial, began = time + 4, ranked = ranked, racers = {}, dnfAt = nil, returning = nil, votes = {}}
	for i, player in group do
		local profile = profiles[player]
		local character = player.Character
		local human = character and character:FindFirstChildWhichIsA("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not profile or riders[player] or not human or human.Health <= 0 or not root or not root:IsA("BasePart") then continue end
		if releaseTransitIfNeeded then releaseTransitIfNeeded(player) end
		if human.SeatPart then
			human.Sit = false
			local seatWeld = human.SeatPart and human.SeatPart:FindFirstChild("SeatWeld")
			if seatWeld then seatWeld:Destroy() end
		end
		local mark = start.Position + Vector3.new((i - (#group + 1) / 2) * 9, if ranked then -(i % 2) * 0.7 else 0, 0)
		local gate = gates[1][1].frame.Position
		local facing = CFrame.lookAt(mark, Vector3.new(gate.X, mark.Y, gate.Z))
		local species = profile.active
		local racer: Racer = {
			player = player, slot = i, state = Flight.begin(facing, not ranked), species = species, look = table.clone(profile.looks[species]),
			input = Flight.input(0, 0, false, false), lastMove = 0, lastActive = os.clock(), ready = match.began, joined = time,
			abilityTimes = {0, 0, 0}, result = nil, resolved = false, seq = 0, root = root,
			humanoid = human, anchored = root.Anchored, orientation = human.AutoRotate, seated = human.Sit,
		}
		root.Anchored = true
		human.AutoRotate = false
		human.Sit = true
		root.CFrame = Collection.riderFrame(species, facing)
		table.insert(match.racers, racer)
		riders[player] = racer
		player:SetAttribute("V3InRace", true)
		player:SetAttribute("V3WingAnim", "rest")
		player:SetAttribute("V3WingSpeed", 0)
	end
	if #match.racers == 0 then return end
	if #match.racers == 1 then match.ranked = false end
	table.insert(matches, match)
	local roster = {}
	for _, r in match.racers do
		table.insert(roster, {slot = r.slot, userId = r.player.UserId, species = r.species, look = r.look, frame = Flight.frame(r.state)})
	end
	for _, r in match.racers do
		events:FireClient(r.player, "start", {id = match.id, start = match.began, slot = r.slot, roster = roster, ranked = match.ranked, manual = r.state.manual})
	end
end

local function returnRacer(racer: Racer)
	local player = racer.player
	if riders[player] ~= racer then return end
	riders[player] = nil
	player:SetAttribute("V3InRace", false)
	if racer.root:IsDescendantOf(workspace) and player.Character == racer.root.Parent then
		player.Character:PivotTo(destination.CFrame + Vector3.new((racer.slot - 1) * 2.7, 4, 0))
		racer.humanoid.Sit = racer.seated
		racer.root.Anchored = racer.anchored
		racer.humanoid.AutoRotate = racer.orientation
	end
	if player.Parent == Players then events:FireClient(player, "lobby") end
end

local function results(match: Match, time: number)
	match.returning = time + 8
	match.votes = {}
	local ordered = table.clone(match.racers)
	table.sort(ordered, function(a, b)
		if a.result == b.result then return a.slot < b.slot end
		return (a.result or math.huge) < (b.result or math.huge)
	end)
	local board = {}
	for rank, racer in ordered do
		table.insert(board, {name = racer.player.DisplayName, time = racer.result, place = rank})
	end
	for rank, racer in ordered do
		local profile = profiles[racer.player]
		if profile and racer.player.Parent == Players then
			local reward = if racer.result then (if match.ranked then math.max(9, 34 - rank * 4) else 6) else 0
			profile.tokens += reward
			if racer.result and (profile.best == 0 or racer.result < profile.best) then profile.best = racer.result end
			if racer.result and profile.eggs then
				for _, eggDef in Collection.eggs do
					local entry = profile.eggs[eggDef.key]
					if entry and entry.owned and entry.stage ~= "juvenile" then
						entry.progress += 50
						if entry.progress >= 100 then
							if entry.stage == "egg" then
								entry.stage, entry.progress = "baby", 0
								profile.activePet = profile.activePet or eggDef.species
								events:FireClient(racer.player, "notice", "Seu " .. eggDef.label .. " chocou durante a corrida!")
							elseif entry.stage == "baby" then
								entry.stage, entry.progress = "juvenile", 100
							end
						end
					end
				end
				syncPlayerAttributes(racer.player)
			end
			if match.ranked then
				profile.rating = math.clamp(profile.rating + (#ordered + 1 - 2 * rank) * 8, 100, 5000)
				if rank == 1 and racer.result then profile.wins += 1 end
			end
			events:FireClient(racer.player, "result", {board = board, place = rank, tokens = reward, time = racer.result})
			events:FireClient(racer.player, "profile", profile)
			task.spawn(save, racer.player)
		end
	end
end

-- Returns every racer of a finished match to the sanctuary and drops the match.
local function finishReturn(match: Match)
	for _, racer in match.racers do
		if riders[racer.player] == racer then
			returnRacer(racer)
		end
	end
	local index = table.find(matches, match)
	if index then
		table.remove(matches, index)
	end
end

-- Starts a new match with the same group right away (rematch vote). The old
-- riders are released without teleporting: join() re-seats whoever still qualifies
-- (profile, living character); anyone who fails to join stays standing at the
-- start line with their avatar state restored instead of stuck anchored.
local function rematch(match: Match)
	local group = {}
	for _, racer in match.racers do
		local player = racer.player
		if player.Parent == Players and profiles[player] and player.Character then
			table.insert(group, player)
		end
	end
	local index = table.find(matches, match)
	if index then
		table.remove(matches, index)
	end
	for _, racer in match.racers do
		if riders[racer.player] == racer then
			riders[racer.player] = nil
			racer.player:SetAttribute("V3InRace", false)
			if racer.root:IsDescendantOf(workspace) and racer.player.Character == racer.root.Parent then
				racer.root.Anchored = racer.anchored
				racer.humanoid.AutoRotate = racer.orientation
				racer.humanoid.Sit = racer.seated
			end
		end
	end
	if #group > 0 then
		join(group, match.ranked)
	end
end

local function affect(source: Racer, target: Racer, strength: number)
	if target.state.ward > 0 then return false end
	target.state.slow = math.min(1.6, math.max(target.state.slow, strength))
	events:FireClient(target.player, "hit", source.species)
	return true
end

local function castPower(player: Player, index: any)
	local racer = riders[player]
	if not racer or racer.resolved or type(index) ~= "number" or index % 1 ~= 0 then return end
	racer.lastActive = os.clock()
	local power = Collection.loadout[racer.species][index]
	local now = workspace:GetServerTimeNow()
	local match = matchFor(player)
	if not match or not power or now < racer.ready or racer.state.mode == "Ready" or now < racer.abilityTimes[index] or racer.state.energy < power.energy then return end
	racer.abilityTimes[index] = now + power.cooldown
	local state = racer.state
	local cf = Flight.frame(state)
	if power.kind == "boost" then
		Flight.boost(state, power.strength, power.energy)
	else
		state.energy -= power.energy
		if power.kind == "ward" then state.ward = power.strength end
	end
	local direction = cf.LookVector
	local impact = cf.Position + direction * 130
	local target: Racer? = nil
	local forwardDistance = 130
	for _, rival in match.racers do
		if rival == racer or rival.resolved then continue end
		local delta = rival.state.position - cf.Position
		if power.kind == "aura" and delta.Magnitude < 28 then affect(racer, rival, power.strength) end
		if power.kind == "shot" then
			local along = delta:Dot(direction)
			if along > 0 and along < forwardDistance and (delta - direction * along).Magnitude < 13 then
				target, forwardDistance, impact = rival, along, rival.state.position
			end
		end
	end
	if power.kind == "shot" then
		local block = sweep(cf.Position, direction * forwardDistance)
		if block then impact, target = block, nil end
	end
	for _, r in match.racers do
		if r.player.Parent == Players then
			events:FireClient(r.player, "power", {slot = racer.slot, kind = power.kind, species = racer.species, from = cf.Position, to = impact,
				untilAt = racer.abilityTimes[index], index = index})
		end
	end
	if target then
		local victim = target
		task.delay(forwardDistance / 285, function()
			if riders[player] == racer and riders[victim.player] == victim and not victim.resolved then affect(racer, victim, power.strength) end
		end)
	end
end

local lastWingState: {[Player]: number} = {}
local validWingAnims = {rest = true, climb = true, glide = true, dive = true, land = true}

command.OnServerEvent:Connect(function(player, phase, data)
	local profile = profiles[player]
	if phase == "profile" then if profile then events:FireClient(player, "profile", profile) end; return end
	if not profile then return end
	local now = os.clock()
	if phase == "wing_state" then
		if riders[player] or type(data) ~= "table" then return end
		if now - (lastWingState[player] or -1) < 0.085 then return end
		lastWingState[player] = now
		local anim = if type(data.anim) == "string" and validWingAnims[data.anim] then data.anim else "rest"
		local spd = if type(data.speed) == "number" and data.speed == data.speed then math.clamp(data.speed, 0, 1) else 0
		player:SetAttribute("V3WingAnim", anim)
		player:SetAttribute("V3WingSpeed", spd)
		return
	end
	if now - (lastCommand[player] or -1) < 0.075 then return end
	lastCommand[player] = now
	if phase == "power" then castPower(player, data); return end
	if phase == "boost" then
		local racer = riders[player]
		if racer and not racer.resolved and racer.state.boost <= 0 and racer.state.mode == "Cruise" then
			racer.lastActive = os.clock()
			Flight.boost(racer.state, 0.92, 32)
		end
		return
	end
	if phase == "return" then
		local racer = riders[player]
		local match = matchFor(player)
		if racer and match then
			if match.returning then
				returnRacer(racer)
			elseif racer.state.manual then
				local index = table.find(matches, match)
				if index then table.remove(matches, index) end
				returnRacer(racer)
			end
		end
		return
	end
	if phase == "vote" then
		-- Rematch vote after results (RaceFlowRules.canVote/tally/decide). Only a
		-- racer who finished (or went DNF) may vote, while the result card is up.
		-- Solo: one vote decides at once. Group: unanimity acts immediately;
		-- otherwise the return timer decides by majority (see Heartbeat).
		local racer = riders[player]
		local match = matchFor(player)
		if racer and match and racer.resolved and match.returning then
			local choice = if data == "again" or data == "hub" then data else nil
			if choice and RaceFlow.canVote(choice, true, nil) then
				match.votes[player] = choice
				local present = {}
				for _, r in match.racers do
					if r.player.Parent == Players then
						table.insert(present, r.player)
					end
				end
				local again, hub = RaceFlow.tally(match.votes, present)
				for _, r in match.racers do
					if r.player.Parent == Players then
						events:FireClient(r.player, "vote", { again = again, hub = hub, humans = #present })
					end
				end
				local decision = RaceFlow.decide(again, hub, #present, false)
				if decision == "again" then
					rematch(match)
				elseif decision == "hub" then
					finishReturn(match)
				end
			end
		end
		return
	end
	if riders[player] then return end
	if phase == "practice" then
		local old = table.find(waiting, player)
		if old then table.remove(waiting, old) end
		join({player}, false)
	elseif phase == "rank" then
		local found = table.find(waiting, player)
		if found then
			table.remove(waiting, found)
			events:FireClient(player, "queue", false)
		else
			table.insert(waiting, player)
			events:FireClient(player, "queue", true)
		end
		if #waiting >= 2 and not queueAt then queueAt = workspace:GetServerTimeNow() + 2.5 end
	elseif phase == "species" and type(data) == "string" and Collection.dragons[data] then
		profile.active = data
	elseif phase == "temperament" and type(data) == "string" and table.find(Collection.temperaments, data) then
		profile.looks[profile.active].temperament = data
	elseif phase == "saddle" then
		for _, item in Collection.saddles do
			if item.key ~= data then continue end
			if not profile.owned[data] and profile.tokens >= item.cost then profile.tokens -= item.cost; profile.owned[data] = true end
			if profile.owned[data] then profile.looks[profile.active].saddle = data end
			if not profile.owned[data] then events:FireClient(player, "notice", "Fichas insuficientes para esta sela.") end
			break
		end
	elseif phase == "skin" then
		for _, item in Collection.skins do
			if item.key ~= data then continue end
			local key = "skin:" .. item.key
			if not profile.owned[key] and profile.tokens >= item.cost then
				profile.tokens -= item.cost
				profile.owned[key] = true
			end
			if profile.owned[key] then profile.looks[profile.active].skin = item.key
			else events:FireClient(player, "notice", "Fichas insuficientes para esta skin.") end
			break
		end
	elseif phase == "outfit" then
		for _, outfit in Collection.outfits do
			if outfit.key ~= data then continue end
			profile.outfit = outfit.key
			if player.Character then task.spawn(outfitAvatar, player, player.Character) end
			break
		end
	elseif phase == "buy_egg" then
		profile.eggs = profile.eggs or {}
		for _, eggDef in Collection.eggs do
			if eggDef.key ~= data then continue end
			local entry = profile.eggs[eggDef.key]
			if entry and entry.owned then break end
			if profile.tokens < eggDef.cost then
				events:FireClient(player, "notice", "Fichas insuficientes para este ovo.")
				break
			end
			profile.tokens -= eggDef.cost
			profile.eggs[eggDef.key] = {owned = true, progress = 0, stage = "egg"}
			events:FireClient(player, "notice", eggDef.label .. " adotado! Cuide dele no berçário.")
			break
		end
	elseif phase == "nurture_egg" then
		profile.eggs = profile.eggs or {}
		local lastN = lastNurture[player] or -10
		if now - lastN < 2.2 then
			events:FireClient(player, "notice", "Aguarde um instante antes de cuidar novamente.")
		else
			for _, eggDef in Collection.eggs do
				if eggDef.key ~= data then continue end
				local entry = profile.eggs[eggDef.key]
				if not entry or not entry.owned then break end
				lastNurture[player] = now
				if entry.stage == "juvenile" then
					events:FireClient(player, "notice", eggDef.petName .. " já atingiu a forma jovem!")
					break
				end
				entry.progress = math.min(100, entry.progress + 34)
				if entry.progress >= 100 then
					if entry.stage == "egg" then
						entry.stage, entry.progress = "baby", 0
						profile.activePet = eggDef.species
						events:FireClient(player, "notice", "Seu ovo chocou! " .. eggDef.petName .. " equipado!")
					elseif entry.stage == "baby" then
						entry.stage, entry.progress = "juvenile", 100
						events:FireClient(player, "notice", eggDef.petName .. " cresceu para a forma jovem!")
					end
					syncPlayerAttributes(player)
				else
					events:FireClient(player, "notice", eggDef.label .. " cuidado (" .. entry.progress .. "%).")
				end
				break
			end
		end
	elseif phase == "equip_pet" then
		profile.eggs = profile.eggs or {}
		if data == "none" then
			profile.activePet = nil
			syncPlayerAttributes(player)
		else
			for _, eggDef in Collection.eggs do
				if eggDef.species == data and profile.eggs[eggDef.key] and profile.eggs[eggDef.key].stage ~= "egg" then
					profile.activePet = if profile.activePet == eggDef.species then nil else eggDef.species
					syncPlayerAttributes(player)
					break
				end
			end
		end
	elseif phase == "wings" then
		for _, wingDef in Collection.wings do
			if wingDef.key ~= data then continue end
			local ownKey = "wing:" .. wingDef.key
			local passUnlocked = wingDef.passKey ~= nil and profile.owned["pass:" .. wingDef.passKey] == true
			if wingDef.key == "none" or wingDef.cost == 0 or passUnlocked then
				profile.owned[ownKey] = true
			elseif not profile.owned[ownKey] and profile.tokens >= wingDef.cost then
				profile.tokens -= wingDef.cost
				profile.owned[ownKey] = true
			end
			if profile.owned[ownKey] then
				profile.wings = wingDef.key
				syncPlayerAttributes(player)
				events:FireClient(player, "notice", if wingDef.key == "none" then "Asas guardadas." else wingDef.label .. " equipadas! Use Decolar ou F para voar.")
			else
				events:FireClient(player, "notice", "Fichas insuficientes para estas asas.")
			end
			break
		end
	elseif phase == "wing_palette" then
		for _, pal in Collection.wingPalettes do
			if pal.key ~= data then continue end
			local ownKey = "palette:" .. pal.key
			local passAll = profile.owned["pass:all_palettes"] == true
			if pal.cost == 0 or passAll then
				profile.owned[ownKey] = true
			elseif not profile.owned[ownKey] and profile.tokens >= pal.cost then
				profile.tokens -= pal.cost
				profile.owned[ownKey] = true
			end
			if profile.owned[ownKey] then
				profile.wingPalette = pal.key
				syncPlayerAttributes(player)
				events:FireClient(player, "notice", "Paleta " .. pal.label .. " aplicada às suas asas.")
			else
				events:FireClient(player, "notice", "Fichas insuficientes para esta paleta.")
			end
			break
		end
	elseif phase == "wing_upgrade" then
		local cur = math.clamp(profile.wingLevel or 1, 1, #Collection.wingUpgrades)
		local nextCfg = Collection.wingUpgrades[cur + 1]
		if not nextCfg then
			events:FireClient(player, "notice", "Suas asas já estão no nível máximo do santuário!")
		elseif profile.tokens < nextCfg.cost then
			events:FireClient(player, "notice", "Fichas insuficientes para evoluir (" .. nextCfg.cost .. " necessárias).")
		else
			profile.tokens -= nextCfg.cost
			profile.wingLevel = nextCfg.level
			syncPlayerAttributes(player)
			events:FireClient(player, "notice", "Asas evoluídas para " .. nextCfg.label .. "!")
		end
	elseif phase == "buy_pass" then
		local cfg = if type(data) == "string" then Commerce.passes[data] else nil
		if not Commerce.enabled or not cfg or cfg.id <= 0 then
			events:FireClient(player, "notice", "Passe de Robux desativado até configurar ID real na publicação.")
		else
			MarketplaceService:PromptGamePassPurchase(player, cfg.id)
		end
	elseif phase == "buy_product" then
		local cfg = if type(data) == "string" then Commerce.products[data] else nil
		if not Commerce.enabled or not cfg or cfg.id <= 0 then
			events:FireClient(player, "notice", "Produto de Robux desativado até configurar ID real na publicação.")
		else
			MarketplaceService:PromptProductPurchase(player, cfg.id)
		end
	elseif phase == "name" and type(data) == "string" and #data >= 2 and #data <= 36 then
		if RunService:IsStudio() then
			events:FireClient(player, "notice", "O nome livre usa o filtro do Roblox em servidor publicado.")
		else
			local selection = profile.active
			local ok, filtered = pcall(function()
				return TextService:FilterStringAsync(data, player.UserId):GetNonChatStringForBroadcastAsync()
			end)
			if ok and filtered ~= "" then profile.looks[selection].name = filtered end
		end
	end
	events:FireClient(player, "profile", profile)
end)

inputs.OnServerEvent:Connect(function(player, matchId, seq, x, y, glide, brake, throttle)
	local racer = riders[player]
	local match = if racer then matchFor(player) else nil
	if not racer or not match or matchId ~= match.id or type(seq) ~= "number" or seq ~= seq or seq % 1 ~= 0 or
		seq <= racer.seq or seq > racer.seq + 4096 then return end
	local now = os.clock()
	if now - racer.lastMove < 1 / 42 then return end
	racer.seq, racer.lastMove = seq, now
	local newInput = Flight.input(x, y, glide, brake, throttle)
	-- Activity is a changed input OR any control held engaged. Neutral packets
	-- alone never refresh lastActive, so an idle ranked racer goes AFK (below).
	if Flight.inputChanged(racer.input, newInput) or Flight.isActive(newInput) then
		racer.lastActive = now
	end
	racer.input = newInput
end)

Players.PlayerAdded:Connect(load)
for _, player in Players:GetPlayers() do task.spawn(load, player) end
Players.PlayerRemoving:Connect(function(player)
	local pending = table.find(waiting, player)
	if pending then table.remove(waiting, pending) end
	local racer = riders[player]
	if racer then racer.resolved = true; riders[player] = nil end
	if releaseTransitIfNeeded then releaseTransitIfNeeded(player) end
	lastCommand[player] = nil
	lastNurture[player] = nil
	lastWingState[player] = nil
	local leavingProfile = profiles[player]
	if leavingProfile then
		if not store:write(player.UserId, leavingProfile, true) then
			warn("Vendaval V3: falha ao salvar perfil na saída", player.UserId)
		end
	end
	profiles[player] = nil
end)

-- Servidor só ativa ProcessReceipt e compra de passes quando Commerce.enabled == true e houver IDs reais > 0.
-- O recibo e as fichas são persistidos juntos, atomicamente, por ProfileStore.grantReceipt
-- (um único UpdateAsync). PurchaseGranted só é devolvido DEPOIS da persistência durável
-- confirmada; qualquer falha devolve NotProcessedYet e o Roblox reentrega a compra,
-- sem double-grant: a segunda entrega encontra o recibo já marcado e é "duplicate".
local hasActiveProducts = false
for _, p in Commerce.products do if p.id > 0 then hasActiveProducts = true end end
if Commerce.enabled and hasActiveProducts then
	MarketplaceService.ProcessReceipt = function(info)
		local player = Players:GetPlayerByUserId(info.PlayerId)
		if not player or not profiles[player] then return Enum.ProductPurchaseDecision.NotProcessedYet end
		local outcome, granted, updated = store:grantReceipt(player.UserId, tostring(info.PurchaseId), info.ProductId, Commerce.products)
		if outcome == "granted" or outcome == "duplicate" then
			if updated then
				profiles[player] = updated
				syncPlayerAttributes(player)
				events:FireClient(player, "profile", updated)
			end
			if outcome == "granted" then
				events:FireClient(player, "notice", "+" .. granted .. " fichas recebidas!")
			end
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		warn("Vendaval V3: recibo não processado", info.PurchaseId, outcome)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
end
if Commerce.enabled then
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		local profile = profiles[player]
		if not purchased or not profile then return end
		for passKey, cfg in Commerce.passes do
			if cfg.id > 0 and cfg.id == passId and not profile.owned["pass:" .. passKey] then
				profile.owned["pass:" .. passKey] = true
				events:FireClient(player, "profile", profile)
				events:FireClient(player, "notice", cfg.label .. " desbloqueado permanentemente!")
				task.spawn(save, player)
				break
			end
		end
	end)
end

-- Ilha das Lanternas: trenó suspenso motorizado autoritativo no servidor (Terraço do Berçário <-> Cais das Lanternas).
local stepTransit: ((number) -> ())? = nil
do
	local transitFolder = Instance.new("Folder")
	transitFolder.Name = "V3LanternTransit"
	transitFolder.Parent = workspace

	local function addTransitPart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, collide: boolean?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = material
		p.Anchored = true
		p.CanCollide = collide == true
		p.CanQuery = collide == true
		p.CanTouch = false
		p.Parent = parent
		return p
	end

	local wood = Color3.fromRGB(98, 66, 46)
	local iron = Color3.fromRGB(46, 52, 66)
	local brass = Color3.fromRGB(204, 162, 88)
	local ember = Color3.fromRGB(255, 192, 108)

	local function buildStationTower(stationKey: string, st: IslandTransit.StationInfo)
		local model = Instance.new("Model")
		model.Name = "Tower_" .. stationKey
		local other = IslandTransit.STATIONS[IslandTransit.opposite(stationKey)]
		local flat = Vector3.new(other.towerTop.X - st.towerTop.X, 0, other.towerTop.Z - st.towerTop.Z).Unit
		local faceCF = CFrame.lookAt(st.dockPos, st.dockPos + flat)
		local height = math.max(12, st.towerTop.Y - st.dockPos.Y + 2.2)
		local baseY = st.dockPos.Y - 0.8
		for _, sx in {-4.2, 4.2} do
			addTransitPart(model, "Post", Vector3.new(1.1, height, 1.1),
				CFrame.new(st.dockPos.X, baseY + height * 0.5, st.dockPos.Z) * faceCF.Rotation * CFrame.new(sx, 0, 0), wood, Enum.Material.Wood, false)
		end
		addTransitPart(model, "Beam", Vector3.new(10.2, 1.1, 1.4), CFrame.new(st.towerTop + Vector3.new(0, 0.9, 0)) * faceCF.Rotation, iron, Enum.Material.Metal, false)
		local lamp = addTransitPart(model, "TowerLamp", Vector3.new(1.3, 1.4, 1.3), CFrame.new(st.towerTop + Vector3.new(0, 2.1, 0)) * faceCF.Rotation, ember, Enum.Material.Neon, false)
		local pl = Instance.new("PointLight")
		pl.Color, pl.Range, pl.Brightness = ember, 28, 1.8
		pl.Parent = lamp
		model.Parent = transitFolder
	end

	buildStationTower("lobby", IslandTransit.STATIONS.lobby)
	buildStationTower("island", IslandTransit.STATIONS.island)

	-- Twin suspension cables spanning lobby <-> island towers
	local lTop = IslandTransit.STATIONS.lobby.towerTop
	local iTop = IslandTransit.STATIONS.island.towerTop
	local cableRight = (iTop - lTop):Cross(Vector3.yAxis).Unit
	local cableAnchorA = addTransitPart(transitFolder, "CableAnchorA", Vector3.one, CFrame.new(lTop), iron, Enum.Material.Metal, false)
	local cableAnchorB = addTransitPart(transitFolder, "CableAnchorB", Vector3.one, CFrame.new(iTop), iron, Enum.Material.Metal, false)
	cableAnchorA.Transparency, cableAnchorB.Transparency = 1, 1
	for _, off in {-1.2, 1.2} do
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Position, a1.Position = cableRight * off, cableRight * off
		a0.Parent, a1.Parent = cableAnchorA, cableAnchorB
		local cable = Instance.new("Beam")
		cable.Attachment0, cable.Attachment1 = a0, a1
		cable.Color = ColorSequence.new(Color3.fromRGB(68, 74, 88), brass)
		cable.Width0, cable.Width1 = 0.24, 0.24
		cable.CurveSize0, cable.CurveSize1 = -1.6, -1.6
		cable.FaceCamera = true
		cable.Parent = transitFolder
	end

	-- Motorized suspended cabin
	local cabinModel = Instance.new("Model")
	cabinModel.Name = "V3TransitCabin"
	local cabinParts: {{part: Part, offset: CFrame}} = {}
	local function addCabinPart(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material, collide: boolean?): Part
		local p = addTransitPart(cabinModel, name, size, CFrame.new(offset.Position), color, material, collide)
		table.insert(cabinParts, {part = p, offset = offset})
		return p
	end
	addCabinPart("CabinDeck", Vector3.new(7.6, 0.7, 9.6), CFrame.new(0, -3.15, 0), wood, Enum.Material.Wood, false)
	addCabinPart("CabinKeel", Vector3.new(6.8, 0.45, 8.8), CFrame.new(0, -3.65, 0), iron, Enum.Material.Metal, false)
	addCabinPart("BenchL", Vector3.new(1.5, 0.85, 6.2), CFrame.new(-2.3, -2.35, 0), Color3.fromRGB(118, 78, 54), Enum.Material.Wood, false)
	addCabinPart("BenchR", Vector3.new(1.5, 0.85, 6.2), CFrame.new(2.3, -2.35, 0), Color3.fromRGB(118, 78, 54), Enum.Material.Wood, false)
	for _, sx in {-3.65, 3.65} do
		addCabinPart("SideGunwale", Vector3.new(0.35, 1.0, 9.4), CFrame.new(sx, -2.35, 0), wood, Enum.Material.Wood, false)
		addCabinPart("SideRail", Vector3.new(0.24, 0.24, 9.4), CFrame.new(sx, -1.45, 0), brass, Enum.Material.Metal, false)
	end
	for _, sz in {-4.65, 4.65} do
		addCabinPart("EndRail", Vector3.new(7.4, 0.24, 0.24), CFrame.new(0, -1.45, sz), brass, Enum.Material.Metal, false)
	end
	for _, sx in {-3.6, 3.6} do
		for _, sz in {-4.5, 4.5} do
			addCabinPart("CornerPost", Vector3.new(0.42, 1.8, 0.42), CFrame.new(sx, -2.1, sz), wood, Enum.Material.Wood, false)
			local cLamp = addCabinPart("CabinLantern", Vector3.new(0.65, 0.8, 0.65), CFrame.new(sx, -0.75, sz), ember, Enum.Material.Neon, false)
			local cl = Instance.new("PointLight")
			cl.Color, cl.Range, cl.Brightness = ember, 22, 1.5
			cl.Parent = cLamp
		end
	end
	for _, sx in {-3.6, 3.6} do
		addCabinPart("SideHanger", Vector3.new(0.3, IslandTransit.HANGER_DROP + 1.8, 0.3), CFrame.new(sx, (IslandTransit.HANGER_DROP - 1.8) * 0.5, 0), iron, Enum.Material.Metal, false)
	end
	addCabinPart("Crossbar", Vector3.new(7.6, 0.38, 0.45), CFrame.new(0, IslandTransit.HANGER_DROP - 0.35, 0), iron, Enum.Material.Metal, false)
	addCabinPart("Pulley", Vector3.new(3.0, 0.9, 1.8), CFrame.new(0, IslandTransit.HANGER_DROP, 0), brass, Enum.Material.Metal, false)
	cabinModel.Parent = transitFolder

	local function poseCabin(cf: CFrame)
		for _, entry in cabinParts do
			entry.part.CFrame = cf * entry.offset
		end
	end

	type TransitRider = {slot: number, origin: string, dest: string, conns: {RBXScriptConnection}}
	local transitRiders: {[Player]: TransitRider} = {}
	local lastTransitTap: {[Player]: number} = {}
	local transitState = {
		mode = "docked",
		at = "lobby",
		from = "lobby",
		to = "island",
		startedAt = 0,
		waitingPlayer = nil :: Player?,
	}

	local function countRiders(): number
		local n = 0
		for _ in transitRiders do n += 1 end
		return n
	end

	local function releaseRider(player: Player, targetStation: string?)
		local r = transitRiders[player]
		if not r then return end
		transitRiders[player] = nil
		for _, c in r.conns do c:Disconnect() end
		if player.Parent == Players then
			player:SetAttribute("V3InTransit", false)
		end
		local char = player.Character
		local human = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if human then
			human.Sit = false
			human.AutoRotate = true
		end
		if root and root:IsA("BasePart") then
			root.Anchored = false
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
		if char and human and human.Health > 0 and root and root:IsA("BasePart") then
			char:PivotTo(IslandTransit.safeExitCFrame(targetStation or r.origin, r.slot))
		end
	end

	releaseTransitIfNeeded = function(player: Player)
		if transitState.waitingPlayer == player then transitState.waitingPlayer = nil end
		releaseRider(player, nil)
	end

	local function currentCabinCF(now: number): CFrame
		if transitState.mode == "docked" then
			local atIsland = transitState.at == "island"
			return IslandTransit.cabinCFrame(if atIsland then 1 else 0, not atIsland)
		end
		local dur = if transitState.mode == "summoning" then IslandTransit.SUMMON_SECONDS else IslandTransit.TRAVEL_SECONDS
		local frac = math.clamp((now - transitState.startedAt) / dur, 0, 1)
		local towardIsland = transitState.to == "island"
		local alpha = if towardIsland then frac else 1 - frac
		return IslandTransit.cabinCFrame(alpha, towardIsland)
	end

	local function seatRider(player: Player, origin: string, dest: string)
		local char = player.Character
		local human = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not char or not human or human.Health <= 0 or not root or not root:IsA("BasePart") then return end
		if human.SeatPart then
			human.Sit = false
			local sw = human.SeatPart:FindFirstChild("SeatWeld")
			if sw then sw:Destroy() end
		end
		local used: {[number]: boolean} = {}
		for _, tr in transitRiders do used[tr.slot] = true end
		local slot = 1
		while used[slot] do slot += 1 end
		local conns = {}
		table.insert(conns, human.Died:Connect(function() releaseRider(player, origin) end))
		table.insert(conns, player.CharacterRemoving:Connect(function() releaseRider(player, origin) end))
		transitRiders[player] = {slot = slot, origin = origin, dest = dest, conns = conns}
		player:SetAttribute("V3InTransit", true)
		root.Anchored = true
		human.AutoRotate = false
		human.Sit = true
		local offset = IslandTransit.SEAT_OFFSETS[((slot - 1) % #IslandTransit.SEAT_OFFSETS) + 1]
		root.CFrame = currentCabinCF(workspace:GetServerTimeNow()) * CFrame.new(offset + Vector3.new(0, 1.35, 0))
	end

	local function tryBoard(player: Player, stationKey: string)
		local nowClock = os.clock()
		local tapAge = nowClock - (lastTransitTap[player] or -10)
		if tapAge < 0.45 then return end -- ignora toques duplicados imediatos
		local st = IslandTransit.STATIONS[stationKey]
		if not st then return end
		local char = player.Character
		local human = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local alive = human ~= nil and human.Health > 0 and root ~= nil and root:IsA("BasePart")
		local dist = if alive and root and root:IsA("BasePart") then (root.Position - st.dockPos).Magnitude else math.huge
		local ok, reason = IslandTransit.canBoard({
			inRace = riders[player] ~= nil,
			riding = transitRiders[player] ~= nil,
			alive = alive,
			cooldownRemaining = math.max(0, IslandTransit.BOARD_COOLDOWN - tapAge),
			distance = dist,
		})
		lastTransitTap[player] = lastTransitTap[player]
		if not ok then
			if reason then events:FireClient(player, "notice", reason) end
			return
		end
		lastTransitTap[player] = nowClock
		local now = workspace:GetServerTimeNow()
		if transitState.mode == "traveling" then
			events:FireClient(player, "notice", "Trenó em travessia no momento. Aguarde no cais.")
			return
		end
		if transitState.mode == "summoning" then
			transitState.waitingPlayer = player
			events:FireClient(player, "notice", "O trenó já está chegando ao cais.")
			return
		end
		if transitState.at ~= stationKey then
			transitState.mode = "summoning"
			transitState.from = transitState.at
			transitState.to = stationKey
			transitState.startedAt = now
			transitState.waitingPlayer = player
			events:FireClient(player, "notice", "Chamando o trenó das lanternas...")
			return
		end
		local dest = IslandTransit.opposite(stationKey)
		seatRider(player, stationKey, dest)
		transitState.mode = "traveling"
		transitState.from = stationKey
		transitState.to = dest
		transitState.startedAt = now
		transitState.waitingPlayer = nil
	end

	for stationKey, st in IslandTransit.STATIONS do
		local markerName = if stationKey == "lobby" then "V3TransitLobby" else "V3TransitIsland"
		local marker = scene:FindFirstChild(markerName, true)
		if marker and marker:IsA("BasePart") then
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "V3TransitPrompt_" .. stationKey
			prompt.Style = Enum.ProximityPromptStyle.Custom
			prompt.ObjectText = st.label
			prompt.ActionText = st.promptAction
			prompt.MaxActivationDistance = 14
			prompt.HoldDuration = 0
			prompt.RequiresLineOfSight = false
			prompt.Parent = marker
			prompt.Triggered:Connect(function(player)
				tryBoard(player, stationKey)
			end)
		end
	end

	poseCabin(currentCabinCF(0))
	stepTransit = function(now: number)
		if transitState.mode == "summoning" and now - transitState.startedAt >= IslandTransit.SUMMON_SECONDS then
			transitState.mode = "docked"
			transitState.at = transitState.to
			local caller = transitState.waitingPlayer
			transitState.waitingPlayer = nil
			if caller and caller.Parent == Players then
				lastTransitTap[caller] = -10
				tryBoard(caller, transitState.at)
			end
		elseif transitState.mode == "traveling" and now - transitState.startedAt >= IslandTransit.TRAVEL_SECONDS then
			local arrivedAt = transitState.to
			local list = {}
			for p in transitRiders do table.insert(list, p) end
			for _, p in list do releaseRider(p, arrivedAt) end
			transitState.mode = "docked"
			transitState.at = arrivedAt
		end
		local cf = currentCabinCF(now)
		poseCabin(cf)
		if countRiders() > 0 then
			for p, tr in transitRiders do
				local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				local human = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
				if root and root:IsA("BasePart") and human and human.Health > 0 then
					local offset = IslandTransit.SEAT_OFFSETS[((tr.slot - 1) % #IslandTransit.SEAT_OFFSETS) + 1]
					root.CFrame = cf * CFrame.new(offset + Vector3.new(0, 1.35, 0))
				else
					releaseRider(p, tr.origin)
				end
			end
		end
	end
end

do
	local activitiesFolder = Instance.new("Folder")
	activitiesFolder.Name = "V3LanternActivities"
	activitiesFolder:SetAttribute("FestivalActive", false)
	activitiesFolder:SetAttribute("LitCount", 0)
	activitiesFolder.Parent = workspace

	local stoneCol = Color3.fromRGB(64, 70, 88)
	local woodCol = Color3.fromRGB(92, 62, 44)
	local brassCol = Color3.fromRGB(204, 162, 92)
	local unlitCol = Color3.fromRGB(76, 136, 146)
	local litCol = Color3.fromRGB(255, 198, 96)
	local tealCol = Color3.fromRGB(94, 232, 214)

	local function actPart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, collide: boolean?, trans: number?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = material
		p.Anchored = true
		p.CanCollide = if collide == nil then true else collide
		p.Transparency = trans or 0
		p.Parent = parent
		return p
	end

	local function makeTouchPrompt(parent: Instance, name: string, objectText: string, actionText: string, maxDist: number?): ProximityPrompt
		local pr = Instance.new("ProximityPrompt")
		pr.Name = name
		pr.Style = Enum.ProximityPromptStyle.Custom
		pr.ObjectText = objectText
		pr.ActionText = actionText
		pr.MaxActivationDistance = maxDist or 11
		pr.HoldDuration = 0
		pr.RequiresLineOfSight = false
		pr.Parent = parent
		return pr
	end

	-- 1. Desafio "Acenda as 7 Lanternas da Ilha" + Festival das Lanternas
	local lanternPositions = {
		Vector3.new(445, 70.5, -56),
		Vector3.new(468, 71.35, -90.4),
		Vector3.new(432, 70.7, -94),
		Vector3.new(468, 70.7, -111),
		Vector3.new(514, 73.9, -77),
		Vector3.new(527, 73.9, -81),
		Vector3.new(461, 84.8, -141),
	}
	local festivalBeacon = actPart(activitiesFolder, "V3FestivalBeacon", Vector3.new(2.4, 96, 2.4), CFrame.new(468, 118, -93), litCol, Enum.Material.Neon, false, 1)
	local skyLanterns = Instance.new("ParticleEmitter")
	skyLanterns.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	skyLanterns.Color = ColorSequence.new(litCol, tealCol)
	skyLanterns.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(0.7, 1.9), NumberSequenceKeypoint.new(1, 0.2)})
	skyLanterns.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1)})
	skyLanterns.Lifetime = NumberRange.new(4.0, 6.5)
	skyLanterns.Speed = NumberRange.new(8, 15)
	skyLanterns.EmissionDirection = Enum.NormalId.Top
	skyLanterns.SpreadAngle = Vector2.new(48, 48)
	skyLanterns.Rate = 28
	skyLanterns.Enabled = false
	skyLanterns.Parent = festivalBeacon

	type LanternEntry = {orb: Part, light: PointLight, spark: ParticleEmitter, prompt: ProximityPrompt, lit: boolean}
	local islandLanterns: {LanternEntry} = {}
	local festivalGeneration = 0

	local function refreshLanternPrompts(count: number)
		activitiesFolder:SetAttribute("LitCount", count)
		for idx, item in islandLanterns do
			item.prompt.Enabled = not item.lit
			item.prompt.ObjectText = string.format("Lanterna %d/7", idx)
			item.prompt.ActionText = string.format("Acender Lanterna (%d/7)", count)
		end
	end

	local function resetFestival(expectedGen: number)
		task.delay(28, function()
			if festivalGeneration ~= expectedGen then return end
			festivalBeacon.Transparency = 1
			skyLanterns.Enabled = false
			activitiesFolder:SetAttribute("FestivalActive", false)
			for _, item in islandLanterns do
				item.lit = false
				item.orb.Color = unlitCol
				item.orb.Material = Enum.Material.Glass
				item.light.Color = tealCol
				item.light.Range = 16
				item.light.Brightness = 0.7
				item.spark.Enabled = false
			end
			refreshLanternPrompts(0)
		end)
	end

	for idx, pos in lanternPositions do
		local cf = CFrame.new(pos)
		actPart(activitiesFolder, "IslandLanternBase_" .. idx, Vector3.new(2.2, 0.8, 2.2), cf * CFrame.new(0, 0.4, 0), stoneCol, Enum.Material.Slate, true)
		actPart(activitiesFolder, "IslandLanternPost_" .. idx, Vector3.new(0.65, 3.6, 0.65), cf * CFrame.new(0, 2.5, 0), woodCol, Enum.Material.Wood, true)
		actPart(activitiesFolder, "IslandLanternCollar_" .. idx, Vector3.new(1.5, 0.35, 1.5), cf * CFrame.new(0, 4.35, 0), brassCol, Enum.Material.Metal, false)
		local orb = actPart(activitiesFolder, "V3IslandLantern_" .. idx, Vector3.new(1.3, 1.5, 1.3), cf * CFrame.new(0, 5.25, 0), unlitCol, Enum.Material.Glass, false, 0.08)
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = tealCol, 16, 0.7
		light.Parent = orb
		local spark = Instance.new("ParticleEmitter")
		spark.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		spark.Color = ColorSequence.new(litCol, Color3.fromRGB(255, 244, 196))
		spark.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0.05)})
		spark.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1)})
		spark.Lifetime = NumberRange.new(1.0, 2.0)
		spark.Speed = NumberRange.new(2.5, 5.0)
		spark.Rate = 12
		spark.Enabled = false
		spark.Parent = orb
		local pr = makeTouchPrompt(orb, "V3LanternPrompt_" .. idx, string.format("Lanterna %d/7", idx), "Acender Lanterna (0/7)", 12)
		local entry: LanternEntry = {orb = orb, light = light, spark = spark, prompt = pr, lit = false}
		table.insert(islandLanterns, entry)

		pr.Triggered:Connect(function(player)
			if entry.lit or riders[player] ~= nil then return end
			entry.lit = true
			entry.orb.Color = litCol
			entry.orb.Material = Enum.Material.Neon
			entry.orb.Transparency = 0.02
			entry.light.Color = litCol
			entry.light.Range = 36
			entry.light.Brightness = 2.6
			entry.spark.Enabled = true
			local litCount = 0
			for _, it in islandLanterns do if it.lit then litCount += 1 end end
			refreshLanternPrompts(litCount)
			if litCount < #islandLanterns then
				events:FireClient(player, "notice", string.format("Lanterna acesa! (%d/%d)", litCount, #islandLanterns))
				return
			end
			festivalGeneration += 1
			local gen = festivalGeneration
			festivalBeacon.Transparency = 0.42
			skyLanterns.Enabled = true
			activitiesFolder:SetAttribute("FestivalActive", true)
			events:FireClient(player, "notice", "Todas as 7 Lanternas acesas! Festival das Lanternas ativado!")
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local oldAura = root:FindFirstChild("V3FestivalAura")
				if oldAura then oldAura:Destroy() end
				local aura = Instance.new("ParticleEmitter")
				aura.Name = "V3FestivalAura"
				aura.Texture = "rbxasset://textures/particles/sparkles_main.dds"
				aura.Color = ColorSequence.new(litCol, tealCol)
				aura.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0.1)})
				aura.Lifetime = NumberRange.new(0.9, 1.6)
				aura.Speed = NumberRange.new(1.5, 3.5)
				aura.Rate = 18
				aura.Parent = root
				task.delay(45, function()
					if aura.Parent then aura:Destroy() end
				end)
			end
			resetFestival(gen)
		end)
	end

	-- 2. Sino dos Dragões (Mirante das Lanternas)
	local bellPos = Vector3.new(514, 73.9, -108)
	actPart(activitiesFolder, "BellPillarL", Vector3.new(0.8, 6.2, 0.8), CFrame.new(bellPos + Vector3.new(-2.2, 3.1, 0)), woodCol, Enum.Material.Wood, true)
	actPart(activitiesFolder, "BellPillarR", Vector3.new(0.8, 6.2, 0.8), CFrame.new(bellPos + Vector3.new(2.2, 3.1, 0)), woodCol, Enum.Material.Wood, true)
	actPart(activitiesFolder, "BellBeam", Vector3.new(5.8, 0.8, 1.0), CFrame.new(bellPos + Vector3.new(0, 6.3, 0)), woodCol, Enum.Material.Wood, true)
	local bell = actPart(activitiesFolder, "V3DragonBell", Vector3.new(1.8, 2.2, 1.8), CFrame.new(bellPos + Vector3.new(0, 4.7, 0)), brassCol, Enum.Material.Metal, false)
	local bellLight = Instance.new("PointLight")
	bellLight.Color, bellLight.Range, bellLight.Brightness = litCol, 22, 1.0
	bellLight.Parent = bell
	local bellWave = Instance.new("ParticleEmitter")
	bellWave.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	bellWave.Color = ColorSequence.new(litCol, Color3.fromRGB(255, 240, 200))
	bellWave.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 2.4)})
	bellWave.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1)})
	bellWave.Lifetime = NumberRange.new(0.8, 1.4)
	bellWave.Speed = NumberRange.new(8, 14)
	bellWave.SpreadAngle = Vector2.new(180, 35)
	bellWave.Rate = 0
	bellWave.Parent = bell
	local lastBell = 0
	local bellPrompt = makeTouchPrompt(bell, "V3BellPrompt", "Sino dos Dragões", "Tocar Sino dos Dragões", 12)
	bellPrompt.Triggered:Connect(function(player)
		local now = os.clock()
		if now - lastBell < 3.0 or riders[player] ~= nil then return end
		lastBell = now
		bellWave:Emit(36)
		bellLight.Range, bellLight.Brightness = 46, 3.2
		events:FireClient(player, "notice", "O Sino dos Dragões ecoou pela Ilha das Lanternas!")
		task.delay(1.8, function()
			bellLight.Range, bellLight.Brightness = 22, 1.0
		end)
	end)

	-- 3. Corrente Térmica / Gêiser de Vento (impulso até a Varanda da Torre de Vigia)
	local geyserBase = Vector3.new(482, 70.7, -110)
	actPart(activitiesFolder, "GeyserPad", Vector3.new(6.2, 0.45, 6.2), CFrame.new(geyserBase + Vector3.new(0, 0.22, 0)), stoneCol, Enum.Material.Slate, true)
	local geyserPad = actPart(activitiesFolder, "V3WindGeyser", Vector3.new(4.6, 0.3, 4.6), CFrame.new(geyserBase + Vector3.new(0, 0.45, 0)), tealCol, Enum.Material.Neon, false, 0.15)
	local geyserLight = Instance.new("PointLight")
	geyserLight.Color, geyserLight.Range, geyserLight.Brightness = tealCol, 28, 2.0
	geyserLight.Parent = geyserPad
	local geyserWind = Instance.new("ParticleEmitter")
	geyserWind.Texture = "rbxasset://textures/particles/smoke_main.dds"
	geyserWind.Color = ColorSequence.new(tealCol, Color3.fromRGB(220, 250, 255))
	geyserWind.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0.3)})
	geyserWind.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1)})
	geyserWind.Lifetime = NumberRange.new(0.8, 1.4)
	geyserWind.Speed = NumberRange.new(18, 26)
	geyserWind.EmissionDirection = Enum.NormalId.Top
	geyserWind.SpreadAngle = Vector2.new(14, 14)
	geyserWind.Rate = 24
	geyserWind.Parent = geyserPad
	local geyserCooldown: {[Player]: number} = {}
	geyserPad.Touched:Connect(function(hit)
		local char = hit.Parent
		local player = if char then Players:GetPlayerFromCharacter(char) else nil
		if not player or riders[player] ~= nil or player:GetAttribute("V3InTransit") == true then return end
		local now = os.clock()
		if now - (geyserCooldown[player] or 0) < 1.4 then return end
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local human = char and char:FindFirstChildOfClass("Humanoid")
		if not root or not root:IsA("BasePart") or not human or human.Health <= 0 then return end
		geyserCooldown[player] = now
		root.AssemblyLinearVelocity = Vector3.new(-8, 62, -18)
		events:FireClient(player, "notice", "Corrente térmica! Rumo à Varanda da Torre.")
	end)

	-- 4. Bancos sociais (Praça da Fogueira + Mirante Panorâmico)
	local firePos = Vector3.new(440, 70.7, -94)
	for i, seatPos in {
		Vector3.new(440, 71.1, -99),
		Vector3.new(440, 71.1, -89),
		Vector3.new(435, 71.1, -94),
		Vector3.new(445, 71.1, -94),
	} do
		local seat = Instance.new("Seat")
		seat.Name = "V3PlazaSeat_" .. i
		seat.Size = Vector3.new(3.8, 0.7, 1.8)
		seat.CFrame = CFrame.lookAt(seatPos, Vector3.new(firePos.X, seatPos.Y, firePos.Z))
		seat.Color, seat.Material, seat.Anchored = woodCol, Enum.Material.Wood, true
		seat.Parent = activitiesFolder
	end
	for i, seatPos in {
		Vector3.new(528, 74.3, -86),
		Vector3.new(528, 74.3, -93),
		Vector3.new(528, 74.3, -100),
	} do
		local seat = Instance.new("Seat")
		seat.Name = "V3OverlookSeat_" .. i
		seat.Size = Vector3.new(3.8, 0.7, 1.8)
		seat.CFrame = CFrame.lookAt(seatPos, Vector3.new(580, seatPos.Y, seatPos.Z))
		seat.Color, seat.Material, seat.Anchored = woodCol, Enum.Material.Wood, true
		seat.Parent = activitiesFolder
	end

	-- 5. Luneta Panorâmica (ponto âncora + prompt para o cliente alternar câmera de observação)
	local scopePos = Vector3.new(529, 73.9, -104)
	actPart(activitiesFolder, "TelescopeStand", Vector3.new(0.65, 3.6, 0.65), CFrame.new(scopePos + Vector3.new(0, 1.8, 0)), woodCol, Enum.Material.Wood, true)
	local scope = actPart(activitiesFolder, "V3LanternTelescope", Vector3.new(0.75, 0.75, 2.8), CFrame.lookAt(scopePos + Vector3.new(0, 3.8, 0), Vector3.new(265, 86, -420)), brassCol, Enum.Material.Metal, false)
	makeTouchPrompt(scope, "V3TelescopePrompt", "Luneta Panorâmica", "Observar Circuito", 10)
end

local accumulated, broadcast = 0, 0
RunService.Heartbeat:Connect(function(delta)
	local now = workspace:GetServerTimeNow()
	if stepTransit then stepTransit(now) end
	if #waiting < 2 then queueAt = nil end
	-- Solo in the ranked queue: every 30 s offer solo practice instead of waiting
	-- forever. No bots in this phase; the player can keep waiting if they prefer.
	if #waiting == 1 and not queueAt then
		if not soloQueueAt then soloQueueAt = now + 30 end
		if now >= soloQueueAt then
			events:FireClient(waiting[1], "queue_solo", { waited = 30 })
			soloQueueAt = now + 30
		end
	else
		soloQueueAt = nil
	end
	if queueAt and now >= queueAt then
		local group = {}
		while #waiting > 0 and #group < 8 do table.insert(group, table.remove(waiting, 1)) end
		queueAt = if #waiting >= 2 then now + 3 else nil
		join(group, true)
	end
	accumulated = math.min(accumulated + delta, 0.25)
	broadcast += delta
	local steps = math.floor(accumulated / Flight.stepTime)
	accumulated -= steps * Flight.stepTime
	for i = #matches, 1, -1 do
		local match = matches[i]
		if match.returning then
			if now >= match.returning then
				-- Vote window expired: majority wins (again only with more than
				-- half), otherwise everyone returns to the sanctuary.
				local present = {}
				for _, r in match.racers do
					if r.player.Parent == Players then
						table.insert(present, r.player)
					end
				end
				local again, hub = RaceFlow.tally(match.votes or {}, present)
				if RaceFlow.decide(again, hub, #present, true) == "again" then
					rematch(match)
				else
					finishReturn(match)
				end
			end
			continue
		end
		local anyDone, allDone = false, true
		for _, racer in match.racers do
			local state = racer.state
			if racer.humanoid.Health <= 0 then racer.resolved = true end
			if now >= match.began and (not racer.resolved or state.mode == "Landing") then
				if os.clock() - racer.lastMove > 0.35 then racer.input = Flight.input(0, 0, false, false) end
				for _ = 1, steps do
					local previous = state.position
					local change = Flight.step(state, racer.input, gates, sweep, touchdown)
					if change == "finish" then racer.result, racer.resolved = state.clock, true end
					if change and racer.player.Parent == Players then events:FireClient(racer.player, "course", change) end
					if state.mode ~= "Landing" and state.clock - state.lastPad > 3 then
						for _, pad in pads do
							local _, hit = Flight.crosses(previous, state.position, {frame = pad.CFrame, width = pad.Size.X, height = pad.Size.Y, shortcut = false})
							if hit then
								state.lastPad = state.clock
								Flight.boost(state, 1.12, 0)
								events:FireClient(racer.player, "course", "pad")
							end
						end
					end
				end
				if state.clock > Flight.limit then racer.resolved = true end
			end
			anyDone = anyDone or racer.result ~= nil
			allDone = allDone and racer.resolved and (state.mode ~= "Landing" or racer.player.Parent ~= Players)
			-- AFK (ranked only, never solo practice): no meaningful input for
			-- Flight.AFK_SECONDS after the start marks the racer DNF instead of
			-- letting the auto-steer fly the course alone and earn tokens.
			if match.ranked and not racer.resolved and now >= match.began and state.mode ~= "Landing"
				and Flight.isAfk(racer.lastActive, os.clock()) then
				racer.resolved = true
				racer.result = nil
				if racer.player.Parent == Players then
					events:FireClient(racer.player, "notice", "Sem comandos por 10 s: marcado como DNF.")
					events:FireClient(racer.player, "course", "afk")
				end
			end
		end
		local nextAction = RaceFlow.raceEndStep(allDone, anyDone, now, match.dnfAt, false)
		if nextAction == "dnf" then match.dnfAt = now + RaceFlow.DNF_SECONDS end
		if nextAction == "return" or nextAction == "timeout" then results(match, now); continue end
		if broadcast >= 1 / 24 then
			local ids, cfs, board = {}, {}, {}
			for _, racer in match.racers do
				table.insert(ids, racer.slot)
				table.insert(cfs, Flight.frame(racer.state))
				local state = racer.state
				local main = gates[state.gate][1]
				table.insert(board, {slot = racer.slot, progress = state.lap * 20 + state.gate, distance = (state.position - main.frame.Position).Magnitude, time = racer.result})
			end
			table.sort(board, function(a, b)
				if a.time and b.time then return a.time < b.time end
				if a.progress == b.progress then return a.distance < b.distance end
				return a.progress > b.progress
			end)
			local packet = Stream.encode(Stream.SOURCE_PLAYER, now, ids, cfs)
			for _, racer in match.racers do
				if racer.player.Parent ~= Players then continue end
				local rank = 1
				for iRank, row in board do if row.slot == racer.slot then rank = iRank; break end end
				poses:FireClient(racer.player, match.id, packet)
				local driver = racer.state
				telemetry:FireClient(racer.player, match.id, driver, racer.seq, rank, #board, Flight.animation(driver, racer.input))
			end
		end
	end
	if broadcast >= 1 / 24 then broadcast %= 1 / 24 end
end)
