--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local TextService = game:GetService("TextService")
local RunService = game:GetService("RunService")

local shared = ReplicatedStorage:WaitForChild("VendavalShared")
local Catalog = require(shared.Catalog)
local Flight = require(shared.Flight)
local Dragon = require(shared.Dragon)
local Profile = require(script.Parent.Profile)
local Saves = require(script.Parent.Saves)
local commerce = require(script.Parent.CommerceConfig)

local scene = workspace:WaitForChild("FactoryScene")
local function marker(name: string): BasePart
	local found = scene:FindFirstChild(name, true)
	assert(found and found:IsA("BasePart"), "Peça obrigatória ausente: " .. name)
	return found
end

local lobby = marker("VendavalLobby")
local start = marker("VendavalStart")
local gates: {Flight.Gate} = {}
for index = 1, 8 do
	local gateName = string.format("Gate%02d", index)
	local routes: {Flight.Route} = {}
	local z = marker(gateName .. "Main").Position.Z
	for _, routeName in {"Main", "High", "Dive"} do
		local part = marker(gateName .. routeName)
		table.insert(routes, {x = part.Position.X, y = part.Position.Y, w = part.Size.X, h = part.Size.Y, style = string.lower(routeName)})
	end
	table.insert(gates, {z = z, routes = routes})
end

local runtime = Instance.new("Folder")
runtime.Name = "VendavalRuntime"
local command = Instance.new("RemoteEvent")
command.Name = "Command"
command.Parent = runtime
local movement = Instance.new("RemoteEvent")
movement.Name = "Movement"
movement.Parent = runtime
local updates = Instance.new("RemoteEvent")
updates.Name = "Updates"
updates.Parent = runtime
runtime.Parent = ReplicatedStorage
local mounts = Instance.new("Folder")
mounts.Name = "VendavalMounts"
mounts.Parent = workspace

type Session = {
	player: Player, profile: Profile.Data?, market: {[string]: boolean}, names: {[string]: string}, passIds: {[string]: number},
	leaving: boolean, saving: boolean, pendingSave: boolean, pendingRank: boolean, queued: number?,
	lastCommand: number, lastName: number, locked: boolean, saveIssue: boolean,
	loadIssue: string?,
}
type Run = {
	session: Session, rig: Dragon.Rig, state: Flight.State, loadout: Flight.Loadout,
	input: Flight.Input, powerPending: boolean, packetAt: number, started: number, notifiedAt: number,
	character: Model, root: BasePart, humanoid: Humanoid, wasAnchored: boolean, autoRotate: boolean,
	lastNotice: string?, entry: Entry?,
}
type Entry = {session: Session, result: Profile.Result, dragonName: string, shortcut: boolean, done: boolean, place: number?}
type Match = {entries: {Entry}, deadline: number}
local sessions: {[Player]: Session} = {}
local runs: {[Player]: Run} = {}
local activeMatch: Match? = nil
local startsAt: number? = nil
local inStudio = RunService:IsStudio()
local shuttingDown = false
local byPass: {[number]: Catalog.Item} = {}
if not inStudio and commerce.universeId > 0 and game.GameId == commerce.universeId then
	for id, passId in commerce.passes do
		local item = Catalog.byId[id]
		if item and item.cost > 0 and passId > 0 and passId % 1 == 0 then
			assert(not byPass[passId], "IDs de passes Vendaval devem ser distintos")
			byPass[passId] = item
		end
	end
end

local function send(session: Session, kind: string, payload: any)
	if not session.leaving and session.player.Parent == Players then updates:FireClient(session.player, kind, payload) end
end

local function status(session: Session, copy: string)
	send(session, "status", copy)
end

local function snapshot(session: Session)
	local profile = session.profile
	if not profile then return end
	local names = {}
	local dragons = {}
	for style, dragon in profile.dragons do
		names[style] = session.names[style] or "Dragão"
		dragons[style] = { name = names[style], primary = dragon.primary, accent = dragon.accent, personality = dragon.personality, slots = dragon.slots }
	end
	local owned = {}
	for _, item in Catalog.items do owned[item.id] = Profile.has(profile, session.market, item) end
	send(session, "profile", {
		active = profile.active, dragons = dragons, owned = owned, passIds = session.passIds,
		tokens = profile.tokens, rating = profile.rating, wins = profile.wins, ranked = profile.ranked, best = profile.best,
		queued = session.queued ~= nil, pending = session.pendingRank,
	})
end

local function requestSave(session: Session)
	if not session.profile then
		if session.leaving then sessions[session.player] = nil end
		return
	end
	session.pendingSave = true
	if session.saving then return end
	session.saving = true
	task.spawn(function()
		repeat
			session.pendingSave = false
			local releasing = session.leaving and not session.pendingRank
			local saved = Saves.write(session.player.UserId, session.profile :: Profile.Data, releasing)
			if releasing then
				if not saved then warn("Vendaval: falha ao fechar perfil") end
				sessions[session.player] = nil
				break
			end
			if not saved and not session.saveIssue then
				session.saveIssue = true
				status(session, "Salvamento indisponível. O servidor tentará novamente.")
			elseif saved then session.saveIssue = false end
		until not session.pendingSave
		session.saving = false
	end)
end

local function safeName(player: Player, original: string): string?
	for _, candidate in Catalog.presetNames do if original == candidate then return original end end
	local length = utf8.len(original)
	if not length or length == 0 or length > 20 or #original > 80 or string.find(original, "%c") then return nil end
	local ok, result = pcall(function()
		return TextService:FilterStringAsync(original, player.UserId):GetNonChatStringForBroadcastAsync()
	end)
	if not ok or type(result) ~= "string" or #result > 80 or string.match(result, "^%s*#*%s*$") then return nil end
	return result
end

local function passOwnership(session: Session, passId: number, item: Catalog.Item)
	local ok, owned = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(session.player.UserId, passId)
	end)
	if not ok or session.leaving then return end
	if owned then
		if item.grants then
			for _, id in item.grants do session.market[id] = true end
		else
			session.market[item.id] = true
		end
	end
	snapshot(session)
end

local function load(player: Player)
	if sessions[player] then return end
	local session: Session = {
		player = player, profile = nil, market = {}, names = {}, passIds = {},
		leaving = false, saving = false, pendingSave = false, pendingRank = false,
		lastCommand = -100, lastName = -100, locked = false, saveIssue = false,
	}
	sessions[player] = session
	local profile, failure = Saves.load(player.UserId)
	if not profile then
		session.loadIssue = failure or "Não foi possível carregar o perfil."
		status(session, session.loadIssue)
		return
	end
	session.profile = profile
	if player.Parent ~= Players or session.leaving then
		session.leaving = true
		requestSave(session)
		return
	end
	for i, style in Catalog.styles do session.names[style.id] = Catalog.presetNames[i] end
	for passId, item in byPass do session.passIds[item.id] = passId end
	snapshot(session)
	for passId, item in byPass do task.spawn(passOwnership, session, passId, item) end
	for style, dragon in profile.dragons do
		local raw = dragon.name
		if raw ~= session.names[style] then
			task.spawn(function()
				local filtered = safeName(player, raw)
				if filtered and dragon.name == raw and not session.leaving then
					session.names[style] = filtered
					snapshot(session)
				end
			end)
		end
	end
end

local function returnRider(run: Run)
	run.rig.model:Destroy()
	if run.character == run.session.player.Character and run.root.Parent then
		run.root.Anchored = run.wasAnchored
		run.humanoid.AutoRotate = run.autoRotate
		run.humanoid.Sit = false
		if not run.session.leaving and run.humanoid.Health > 0 then
			run.character:PivotTo(CFrame.new(lobby.Position + Vector3.new(0, 4, 0)))
		end
	end
end

local function endRun(run: Run, completed: boolean)
	runs[run.session.player] = nil
	local duration = if completed then math.clamp(math.round((workspace:GetServerTimeNow() - run.started) * 1000), 1, 54000) else nil
	if run.entry then
		run.entry.result.time = duration
		run.entry.done = true
		run.entry.shortcut = run.state.diveRoutes > 0
	else
		local profile = run.session.profile
		if profile then
			Profile.record(profile, duration, false, 0, false, false)
			if duration then requestSave(run.session) end
		end
	end
	send(run.session, "ride-end", {time = duration, ranked = run.entry ~= nil})
	returnRider(run)
	snapshot(run.session)
end

local function beginRun(session: Session, x: number, entry: Entry?, trial: Catalog.Item?): boolean
	if not session.profile or session.leaving or runs[session.player] then return false end
	local character = session.player.Character
	local rider = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not character or not rider or not rider:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then return false end
	local profile = session.profile
	local dragon = profile.dragons[profile.active]
	local appearance = table.clone(dragon)
	appearance.name = session.names[profile.active] or "Dragão"
	appearance.slots = {}
	for slot in Catalog.defaults do appearance.slots[slot] = Profile.usable(profile, session.market, slot) end
	local rig = Dragon.create(mounts, tostring(session.player.UserId), profile.active, appearance)
	local now = workspace:GetServerTimeNow()
	local position = start.Position + Vector3.new(x, 0, 0)
	local frame = CFrame.new(position)
	rig.pose(frame, 0, 0, false)
	local run: Run = {
		session = session, rig = rig, state = Flight.begin(position.X, position.Y, position.Z),
		loadout = {skill = appearance.slots.skill, power = appearance.slots.power}, input = {x = 0, y = 0, power = false},
		powerPending = false, packetAt = 0, started = now, notifiedAt = 0, lastNotice = nil,
		character = character, root = rider, humanoid = humanoid, wasAnchored = rider.Anchored, autoRotate = humanoid.AutoRotate, entry = entry,
	}
	if not entry and trial then
		if trial.slot == "skill" then run.loadout.skill = trial.id end
		if trial.slot == "power" then run.loadout.power = trial.id end
	end
	runs[session.player] = run
	rider.Anchored = true
	humanoid.AutoRotate = false
	humanoid.Sit = true
	character:PivotTo(frame * CFrame.new(0, 2.9, 0.2))
	send(session, "ride-start", {ranked = entry ~= nil, gates = #gates, length = Flight.duration, trial = if trial then trial.label else nil})
	return true
end

local function queuedSessions(): {Session}
	local queue = {}
	for _, session in sessions do
		if session.queued and not session.leaving and not session.locked and not session.pendingRank and not runs[session.player] then table.insert(queue, session) end
	end
	table.sort(queue, function(a, b) return (a.queued or 0) < (b.queued or 0) end)
	return queue
end

local function beginMatch(queue: {Session}, now: number)
	local ready = {}
	for _, session in queue do
		local character = session.player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if humanoid and humanoid.Health > 0 and character and character:FindFirstChild("HumanoidRootPart") then table.insert(ready, session) end
		if #ready == 8 then break end
	end
	if #ready < 2 then return end
	local match: Match = {entries = {}, deadline = now + Flight.duration}
	for index, session in ready do
		local profile = session.profile
		if profile then
			local entry: Entry = {
				session = session, result = {id = session.player.UserId, rating = profile.rating},
				dragonName = session.names[profile.active] or "Dragão", done = false, shortcut = false,
			}
			if beginRun(session, (index - (#ready + 1) / 2) * 4, entry) then
				session.queued = nil
				session.pendingRank = true
				table.insert(match.entries, entry)
				snapshot(session)
			end
		end
	end
	if #match.entries >= 2 then activeMatch = match
	else
		for _, entry in match.entries do
			local run = runs[entry.session.player]
			entry.session.pendingRank = false
			if run then endRun(run, false) end
		end
	end
end

local function finishMatch(match: Match)
	for _, entry in match.entries do
		local run = runs[entry.session.player]
		if run then endRun(run, false) end
	end
	local results = {}
	for _, entry in match.entries do table.insert(results, entry.result) end
	table.sort(match.entries, function(a, b)
		if a.result.time == b.result.time then return a.result.id < b.result.id end
		return (a.result.time or math.huge) < (b.result.time or math.huge)
	end)
	local board = {}
	for index, entry in match.entries do
		local time = entry.result.time
		if time then
			local last = match.entries[index - 1]
			entry.place = if last and last.result.time == time then last.place else index
		end
		table.insert(board, {pilot = entry.session.player.DisplayName, dragon = entry.dragonName, time = time, place = entry.place})
	end
	for _, entry in match.entries do
		local session = entry.session
		local profile = session.profile
		session.pendingRank = false
		if profile then
			local score = Profile.rank(results, entry.result)
			Profile.record(profile, entry.result.time, true, score, entry.place == 1, entry.shortcut)
			requestSave(session)
			send(session, "result", {board = board, rating = score, place = entry.place, time = entry.result.time})
			snapshot(session)
		end
	end
	activeMatch = nil
end

local function wrapStatus()
	local count = #queuedSessions()
	for _, session in sessions do
		if session.profile and not runs[session.player] then
			send(session, "queue", {count = count, begins = startsAt, busy = activeMatch ~= nil})
		end
	end
end

movement.OnServerEvent:Connect(function(player: Player, x: any, y: any, power: any)
	local run = runs[player]
	if not run then return end
	local now = os.clock()
	if now - run.packetAt < 0.026 then return end
	run.packetAt = now
	run.input = Flight.input(x, y, false)
	if power == true then run.powerPending = true end
end)

command.OnServerEvent:Connect(function(player: Player, action: any, value: any)
	local session = sessions[player]
	local profile = if session then session.profile else nil
	if not session or type(action) ~= "string" or #action > 25 then return end
	local now = os.clock()
	if action == "sync" then
		if now - session.lastCommand >= 0.2 then
			session.lastCommand = now
			if session.loadIssue then status(session, session.loadIssue) else snapshot(session) end
		end
		return
	end
	if not profile then return end
	if now - session.lastCommand < 0.22 or session.locked then return end
	session.lastCommand = now
	if action == "leave" then
		local run = runs[player]
		if run then endRun(run, false) end
		return
	end
	if runs[player] or session.pendingRank then return end
	if action == "rank" then
		session.queued = if session.queued then nil else workspace:GetServerTimeNow()
		snapshot(session)
		return
	elseif action == "practice" then
		session.queued = nil
		local trial = if type(value) == "string" and #value <= 40 then Catalog.byId[value] else nil
		if trial and trial.slot ~= "skill" and trial.slot ~= "power" then trial = nil end
		if not beginRun(session, 0, nil, trial) then status(session, "Aguarde seu avatar carregar.") end
		snapshot(session)
		return
	end

	if type(value) ~= "string" or #value > 80 then return end
	local dragon = profile.dragons[profile.active]
	local changed = false
	if action == "style" and profile.dragons[value] then
		profile.active = value
		changed = true
	elseif action == "personality" then
		for _, personality in Catalog.personalities do
			if personality.id == value then dragon.personality = value; changed = true; break end
		end
	elseif action == "primary" and Catalog.palette[value] then dragon.primary = value; changed = true
	elseif action == "accent" and Catalog.palette[value] then dragon.accent = value; changed = true
	elseif action == "name" and now - session.lastName >= 2 then
		session.lastName = now
		session.locked = true
		local style = profile.active
		local clean = safeName(player, string.match(value, "^%s*(.-)%s*$") or "")
		session.locked = false
		if session.leaving then return end
		if clean then
			dragon.name = clean
			session.names[style] = clean
			changed = true
			status(session, "Nome salvo.")
		else status(session, "Nome indisponível. Experimente outro ou use um nome sugerido.") end
	elseif action == "unlock" or action == "equip" then
		local item = Catalog.byId[value]
		if not item then return end
		if action == "unlock" then
			changed = Profile.unlock(profile, session.market, item)
			status(session, if changed then "Item liberado." else "Item indisponível ou fichas insuficientes.")
		elseif item.slot ~= "kit" and Profile.has(profile, session.market, item) then
			dragon.slots[item.slot] = item.id
			changed = true
		end
	end
	if changed then
		snapshot(session)
		requestSave(session)
	end
end)

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
	local session = sessions[player]
	local item = byPass[passId]
	if session and item and purchased then task.spawn(passOwnership, session, passId, item) end
end)

Players.PlayerAdded:Connect(load)
Players.PlayerRemoving:Connect(function(player)
	local session = sessions[player]
	if not session then return end
	session.leaving = true
	session.queued = nil
	local run = runs[player]
	if run then endRun(run, false) end
	requestSave(session)
end)
for _, player in Players:GetPlayers() do task.spawn(load, player) end

local asFrame = 1 / 24
local accumulated = 0
local broadcastAt = 0
RunService.Heartbeat:Connect(function(delta)
	if shuttingDown then return end
	accumulated += math.min(delta, 0.16)
	local now = workspace:GetServerTimeNow()
	while accumulated >= asFrame do
		accumulated -= asFrame
		for player, run in runs do
			if now - run.started >= Flight.duration or run.character ~= player.Character or not run.root.Parent or run.humanoid.Health <= 0 then
				endRun(run, false)
			else
				if os.clock() - run.packetAt > 0.5 then run.input.x, run.input.y = 0, 0 end
				local applied = run.input
				applied.power = run.powerPending
				run.powerPending = false
				local route = Flight.step(run.state, applied, gates, run.loadout, asFrame)
				if route then run.lastNotice = route end
				local s = run.state
				if s.finished then endRun(run, true)
				else
					local center = Vector3.new(s.x, s.y, s.z)
					local frame = CFrame.lookAt(center, center + Vector3.new(s.vx * 0.38, s.vy * 0.42, -s.speed))
					run.rig.pose(frame, s.elapsed, -s.vx * 0.007, true)
					run.character:PivotTo(frame * CFrame.new(0, 2.9, 0.2))
					if now >= run.notifiedAt then
						run.notifiedAt = now + 0.14
						send(run.session, "telemetry", {speed = s.speed, time = now - run.started, gate = s.nextGate, cooldown = math.max(0, s.readyAt - s.elapsed), lane = run.lastNotice})
						run.lastNotice = nil
					end
				end
			end
		end
	end
	if now < broadcastAt then return end
	broadcastAt = now + 0.5
	local match = activeMatch
	if match then
		local allDone = true
		for _, entry in match.entries do if not entry.done then allDone = false; break end end
		if allDone or now >= match.deadline then finishMatch(match) end
	else
		local queue = queuedSessions()
		if #queue < 2 then startsAt = nil
		elseif not startsAt then startsAt = now + 6
		elseif now >= startsAt then
			beginMatch(queue, now)
			startsAt = nil
		end
	end
	wrapStatus()
end)

task.spawn(function()
	while not shuttingDown do
		task.wait(27)
		for _, session in sessions do if not session.leaving then requestSave(session) end end
	end
end)

game:BindToClose(function()
	shuttingDown = true
	local match = activeMatch
	if match then finishMatch(match) end
	for _, session in sessions do
		session.leaving = true
		requestSave(session)
	end
	local expires = os.clock() + 22
	while next(sessions) and os.clock() < expires do task.wait(0.2) end
end)
