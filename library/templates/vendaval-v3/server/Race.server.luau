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
