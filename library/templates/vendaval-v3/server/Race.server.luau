--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local DataStoreService = game:GetService("DataStoreService")
local shared = ReplicatedStorage:WaitForChild("VendavalV3Shared")
local Flight = require(shared.Flight)
local Collection = require(shared.Collection)
local Course = require(shared.Course)
local Stream = require(shared.RacerStreamRules)
local RaceFlow = require(shared.RaceFlowRules)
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

type Look = {name: string, temperament: string, saddle: string}
type Profile = {active: string, looks: {[string]: Look}, owned: {[string]: boolean}, tokens: number, rating: number, wins: number, best: number}
type Racer = {
	player: Player, slot: number, species: string, look: Look, state: Flight.State, input: Flight.Input,
	lastMove: number, ready: number, abilityTimes: {number}, result: number?, resolved: boolean, seq: number,
	root: BasePart, humanoid: Humanoid, anchored: boolean, orientation: boolean, joined: number,
}
type Match = {id: number, began: number, ranked: boolean, racers: {Racer}, dnfAt: number?, returning: number?}
local storage = if RunService:IsStudio() then nil else DataStoreService:GetDataStore("VendavalConclave1")
local profiles: {[Player]: Profile} = {}
local waiting: {Player} = {}
local riders: {[Player]: Racer} = {}
local matches: {Match} = {}
local lastCommand: {[Player]: number} = {}
local serial = 0
local queueAt: number? = nil

local stations = {
	Stable = {"Conselheira Miriel", "Escolher dragão"}, Workshop = {"Seleiro Dorian", "Personalizar"},
	Practice = {"Instrutora Freya", "Treinar"}, Race = {"Arauto Aldren", "Inscrever-se"},
	Ranking = {"Mestre do Conclave", "Ver classificação"}, Credits = {"Cronista Elara", "Ver créditos"},
}
for key, info in stations do
	local marker = scene:FindFirstChild("V3" .. key, true) :: BasePart
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "V3Station_" .. key
	prompt.ActionText, prompt.ObjectText = info[2], info[1]
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0.15
	prompt.Parent = marker
	prompt.Triggered:Connect(function(player)
		if not riders[player] then events:FireClient(player, "station", key) end
	end)
	task.spawn(function()
		local description = Instance.new("HumanoidDescription")
		description.HeadColor, description.LeftArmColor, description.RightArmColor = Color3.fromRGB(171, 129, 101), Color3.fromRGB(171, 129, 101), Color3.fromRGB(171, 129, 101)
		description.TorsoColor, description.LeftLegColor, description.RightLegColor = Color3.fromRGB(67, 66, 89), Color3.fromRGB(49, 45, 57), Color3.fromRGB(49, 45, 57)
		local ok, figure = pcall(function() return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15) end)
		description:Destroy()
		if not ok then return end
		figure.Name = info[1]
		for _, node in figure:GetDescendants() do
			if node:IsA("BasePart") then node.CanCollide = false; node.CanQuery = false; node.CanTouch = false end
		end
		local human = figure:FindFirstChildOfClass("Humanoid")
		if human then human.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end
		if figure.PrimaryPart then figure.PrimaryPart.Anchored = true end
		figure:PivotTo(marker.CFrame * CFrame.new(3.6, 0.15, -1) * CFrame.Angles(0, math.pi, 0))
		figure.Parent = workspace
	end)
end

local function newProfile(): Profile
	local looks = {}
	for key, info in Collection.dragons do looks[key] = {name = info.name, temperament = "Sereno", saddle = "couro"} end
	return {active = "fire", looks = looks, owned = {couro = true}, tokens = 0, rating = 1000, wins = 0, best = 0}
end

local function load(player: Player)
	local profile = newProfile()
	if storage then
		local ok, data = pcall(function() return storage:GetAsync(tostring(player.UserId)) end)
		if not ok then
			events:FireClient(player, "notice", "Progresso temporariamente indisponível.")
			return
		end
		if type(data) == "table" and type(data.looks) == "table" and type(data.tokens) == "number" then profile = data end
	end
	if player.Parent == Players then profiles[player] = profile; events:FireClient(player, "profile", profile) end
end

local function save(player: Player)
	local profile = profiles[player]
	if storage and profile then
		local ok, message = pcall(function()
			storage:SetAsync(tostring(player.UserId), profile)
		end)
		if not ok then warn("Vendaval V3: falha ao salvar perfil", message) end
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
	local match: Match = {id = serial, began = time + 4, ranked = ranked, racers = {}, dnfAt = nil, returning = nil}
	for i, player in group do
		local profile = profiles[player]
		local character = player.Character
		local human = character and character:FindFirstChildWhichIsA("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not profile or riders[player] or not human or human.Health <= 0 or not root or not root:IsA("BasePart") then continue end
		local mark = start.Position + Vector3.new((i - (#group + 1) / 2) * 7, -(i % 2) * 0.7, 0)
		local facing = CFrame.lookAt(mark, gates[1][1].frame.Position)
		local species = profile.active
		local racer: Racer = {
			player = player, slot = i, state = Flight.begin(facing), species = species, look = table.clone(profile.looks[species]),
			input = Flight.input(0, 0, false, false), lastMove = 0, ready = match.began, joined = time,
			abilityTimes = {0, 0, 0}, result = nil, resolved = false, seq = 0, root = root,
			humanoid = human, anchored = root.Anchored, orientation = human.AutoRotate,
		}
		root.Anchored = true
		human.AutoRotate = false
		table.insert(match.racers, racer)
		riders[player] = racer
	end
	if #match.racers == 0 then return end
	if #match.racers == 1 then match.ranked = false end
	table.insert(matches, match)
	local roster = {}
	for _, r in match.racers do
		table.insert(roster, {slot = r.slot, userId = r.player.UserId, species = r.species, look = r.look, frame = Flight.frame(r.state)})
	end
	for _, r in match.racers do
		events:FireClient(r.player, "start", {id = match.id, start = match.began, slot = r.slot, roster = roster, ranked = match.ranked})
	end
end

local function returnRacer(racer: Racer)
	local player = racer.player
	if riders[player] ~= racer then return end
	riders[player] = nil
	if racer.root:IsDescendantOf(workspace) and player.Character == racer.root.Parent then
		player.Character:PivotTo(destination.CFrame + Vector3.new((racer.slot - 1) * 2.7, 4, 0))
		racer.root.Anchored = racer.anchored
		racer.humanoid.AutoRotate = racer.orientation
	end
	if player.Parent == Players then events:FireClient(player, "lobby") end
end

local function results(match: Match, time: number)
	match.returning = time + 8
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

local function affect(source: Racer, target: Racer, strength: number)
	if target.state.ward > 0 then return false end
	target.state.slow = math.min(1.6, math.max(target.state.slow, strength))
	events:FireClient(target.player, "hit", source.species)
	return true
end

local function castPower(player: Player, index: any)
	local racer = riders[player]
	if not racer or racer.resolved or type(index) ~= "number" or index % 1 ~= 0 then return end
	local power = Collection.loadout[racer.species][index]
	local now = workspace:GetServerTimeNow()
	local match = matchFor(player)
	if not match or not power or now < racer.ready or now < racer.abilityTimes[index] or racer.state.energy < power.energy then return end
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

command.OnServerEvent:Connect(function(player, phase, data)
	local profile = profiles[player]
	if phase == "profile" then if profile then events:FireClient(player, "profile", profile) end; return end
	if not profile then return end
	local now = os.clock()
	if now - (lastCommand[player] or -1) < 0.075 then return end
	lastCommand[player] = now
	if phase == "power" then castPower(player, data); return end
	if phase == "boost" then
		local racer = riders[player]
		if racer and not racer.resolved and racer.state.boost <= 0 and racer.state.mode == "Cruise" then Flight.boost(racer.state, 0.92, 32) end
		return
	end
	if phase == "return" then
		local racer = riders[player]
		local match = matchFor(player)
		if racer and match and match.returning then returnRacer(racer) end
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

inputs.OnServerEvent:Connect(function(player, matchId, seq, x, y, glide, brake)
	local racer = riders[player]
	local match = if racer then matchFor(player) else nil
	if not racer or not match or matchId ~= match.id or type(seq) ~= "number" or seq ~= seq or seq % 1 ~= 0 or
		seq <= racer.seq or seq > racer.seq + 4096 then return end
	local now = os.clock()
	if now - racer.lastMove < 1 / 42 then return end
	racer.seq, racer.lastMove = seq, now
	racer.input = Flight.input(x, y, glide, brake)
end)

Players.PlayerAdded:Connect(load)
for _, player in Players:GetPlayers() do task.spawn(load, player) end
Players.PlayerRemoving:Connect(function(player)
	local pending = table.find(waiting, player)
	if pending then table.remove(waiting, pending) end
	local racer = riders[player]
	if racer then racer.resolved = true; riders[player] = nil end
	lastCommand[player] = nil
	save(player)
	profiles[player] = nil
end)

local accumulated, broadcast = 0, 0
RunService.Heartbeat:Connect(function(delta)
	local now = workspace:GetServerTimeNow()
	if #waiting < 2 then queueAt = nil end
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
				for _, racer in match.racers do returnRacer(racer) end
				table.remove(matches, i)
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
		end
		local nextAction = RaceFlow.raceEndStep(allDone, anyDone, now, match.dnfAt, false)
		if nextAction == "dnf" then match.dnfAt = now + 24 end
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
