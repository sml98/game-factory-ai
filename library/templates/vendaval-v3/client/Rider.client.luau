--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInput = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local player = Players.LocalPlayer
local shared = ReplicatedStorage:WaitForChild("VendavalV3Shared")
local runtime = ReplicatedStorage:WaitForChild("VendavalV3")
local command = runtime:WaitForChild("Command") :: RemoteEvent
local events = runtime:WaitForChild("Events") :: RemoteEvent
local inputs = runtime:WaitForChild("Inputs") :: UnreliableRemoteEvent
local poses = runtime:WaitForChild("Poses") :: UnreliableRemoteEvent
local telemetry = runtime:WaitForChild("Telemetry") :: UnreliableRemoteEvent
local Flight = require(shared.Flight)
local Course = require(shared.Course)
local Stream = require(shared.RacerStreamRules)
local Models = require(shared.Models)
local Boost = require(shared.BoostRules)
local Air = require(shared.AirFxRules)
local Spring = require(shared.Spring)
local Collection = require(shared.Collection)
local Gui = require(shared:WaitForChild("Interface"))
local Audio = require(shared.Audio)
local world = workspace:WaitForChild("FactoryScene")
local gates = Course.markers(world)
local sweep = Course.sweep(world)
local touchdown = (world:FindFirstChild("V3Touchdown", true) :: BasePart).Position
local cameraCollision = RaycastParams.new()
cameraCollision.FilterType = Enum.RaycastFilterType.Include
cameraCollision.FilterDescendantsInstances = {assert(world:FindFirstChild("Obstáculos de pedra", true))}
cameraCollision.RespectCanCollide = true

local screen = Instance.new("ScreenGui")
screen.Name = "VendavalV3Interface"
screen.ResetOnSpawn = false
screen.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
screen.Parent = player:WaitForChild("PlayerGui")
local scene = Instance.new("Folder")
scene.Name = "V3Riders"
scene.Parent = workspace
local match: any = nil
local mounts: {[number]: Models.Dragon} = {}
local wakes: {[number]: {Trail}} = {}
local streams = {}
local cooldown = {0, 0, 0}
local serverRank, field, sequence = 1, 1, 0
local lastSent, stepLag = 0, 0
local predicted: Flight.State? = nil
local authoritative: Flight.State? = nil
local renderOffset = Vector3.zero
local latestInput = Flight.input(0, 0, false, false)
local mode = "Idle"
local profile: any
local queued = false
local bootedAt = -100
local wasBoosting = false
local wind: Sound?
local music: Sound? = Audio.loop("music", 0.22)
local takeoffHeard = false
local flapAt = 0
local hold: InputObject?
local holdStart = Vector2.zero
local touchDirection = Vector2.zero
local lookHold: InputObject?
local lookLast = Vector2.zero
local lookOrbit = Vector2.zero
local gamepad = Vector2.zero
local glideTouch, brakeTouch = false, false
local cameraSpring = Spring.new(Vector3.zero)
cameraSpring.Speed, cameraSpring.Damper = 7.5, 1
local focusSpring = Spring.new(Vector3.zero)
focusSpring.Speed, focusSpring.Damper = 8.2, 1

local function send(kind: string, value: any?)
	command:FireServer(kind, value)
end
local hud = Gui.hud(screen, gates, Models, function(i) send("power", i) end, function() send("boost") end)
local touchPanel = Instance.new("Frame")
touchPanel.Size = UDim2.fromOffset(151, 41)
touchPanel.Position = UDim2.new(1, -170, 1, -155)
touchPanel.BackgroundTransparency = 1
touchPanel.Visible = UserInput.TouchEnabled
touchPanel.Parent = hud.layer
local glideButton: TextButton
local brakeButton: TextButton
glideButton = Gui.button(touchPanel, "Planar", UDim2.fromOffset(71, 40), UDim2.fromOffset(0, 0), function()
	glideTouch = not glideTouch
	glideButton.Text = if glideTouch then "Planando" else "Planar"
end)
brakeButton = Gui.button(touchPanel, "Frear", UDim2.fromOffset(71, 40), UDim2.fromOffset(79, 0), function()
	brakeTouch = not brakeTouch
	brakeButton.Text = if brakeTouch then "Freando" else "Frear"
end)
local lobby = Gui.panel(screen, UDim2.fromOffset(350, 88), UDim2.new(0, 18, 1, -119))
local title = Gui.text(lobby, "Santuário das Correntes", UDim2.new(1, -22, 0, 34), UDim2.fromOffset(11, 5), 27, true)
title.TextXAlignment = Enum.TextXAlignment.Left
local queueButton: TextButton
local card: Frame?
local previewDragon: Models.Dragon?
local previewClock = 0
local previewAt = CFrame.identity
local previewEpoch = 0
local previewLookKey = ""
local viewport: ViewportFrame?
local lobbyNotice = Gui.text(screen, "", UDim2.new(0.74, 0, 0, 34), UDim2.new(0.13, 0, 0.15, 0), 16)
local function note(message: string)
	lobbyNotice.Text = message
	task.delay(3.2, function()
		if lobbyNotice.Text == message then lobbyNotice.Text = "" end
	end)
end

local function closeCard()
	previewEpoch += 1
	if card then card:Destroy() end
	card, previewDragon, viewport = nil, nil, nil
end

local function showMount()
	local host = viewport
	if not host then return end
	local active = if profile then profile.active else "fire"
	local look = profile and profile.looks[active]
	local key = active .. (if look then look.saddle .. look.temperament else "")
	if previewLookKey == key and previewDragon then return end
	previewLookKey = key
	previewEpoch += 1
	local epoch = previewEpoch
	if previewDragon then previewDragon.model:Destroy(); previewDragon = nil end
	local old = host:FindFirstChildOfClass("WorldModel")
	if old then old:Destroy() end
	local arena = Instance.new("WorldModel")
	arena.Parent = host
	task.spawn(function()
		local model, reason = Models.create(arena, active, look and look.saddle, look and look.temperament)
		if epoch ~= previewEpoch then if model then model.model:Destroy() end; return end
		if model then
			previewDragon = model
			model.pose(previewAt, "Idle", 0.05)
		else
			note("Montaria indisponível neste cliente.")
			if reason then warn(reason) end
		end
	end)
end

local function showSection(section: string)
	closeCard()
	local panel = Gui.panel(screen, UDim2.fromOffset(566, 439), UDim2.new(0.5, -283, 0.5, -215))
	card = panel
	local scale = Instance.new("UIScale")
	local camera = workspace.CurrentCamera
	if camera then scale.Scale = math.min(1, (camera.ViewportSize.X - 22) / 566, (camera.ViewportSize.Y - 34) / 439) end
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	scale.Parent = panel
	Gui.button(panel, "✕", UDim2.fromOffset(36, 34), UDim2.fromOffset(516, 13), closeCard)
	if section == "Ranking" or section == "Credits" then
		Gui.text(panel, if section == "Ranking" then "Galeria dos campeões" else "Créditos do Conclave", UDim2.new(1, -80, 0, 78), UDim2.fromOffset(34, 11), 35, true)
		local report = if section == "Ranking" and profile then
			string.format("Seu rating  %d\nVitórias  %d\nFichas  %d\nMelhor tempo  %s", profile.rating, profile.wins, profile.tokens,
				if profile.best > 0 then string.format("%.2f s", profile.best) else "—")
			else "European Dragon · Regina Cachoa (Nonexistent 101) · CC BY 4.0\nCinderwing, Void Dragon e ícones · Waku Worldwide · CC BY 4.0\nCastle Kit e Nature Kit · Kenney · CC0\nSkyRally e NevermoreEngine · código MIT"
		local body = Gui.text(panel, report, UDim2.new(1, -60, 0, 241), UDim2.fromOffset(30, 104), 17)
		body.TextWrapped = true
		return
	end
	if section == "Race" or section == "Practice" then
		Gui.text(panel, if section == "Race" then "Regata do Conclave" else "Pátio de instrução", UDim2.new(1, -86, 0, 75), UDim2.fromOffset(31, 24), 36, true)
		local details = Gui.text(panel, "Duas voltas pelas ilhas do santuário.\nA/D vira • W/S inclina • Shift plana • Espaço usa boost.\nNo celular, deslize na metade esquerda para guiar.", UDim2.new(1, -59, 0, 150), UDim2.fromOffset(30, 107), 16)
		details.TextWrapped = true
		Gui.button(panel, if section == "Race" then "Entrar na fila ranqueada" else "Começar treino", UDim2.fromOffset(274, 53), UDim2.new(0.5, -137, 0, 286),
			function()
				closeCard()
				send(if section == "Race" then "rank" else "practice")
			end)
		return
	end
	Gui.text(panel, if section == "Workshop" then "Oficina do seleiro" else "Montarias do Conclave", UDim2.new(1, -80, 0, 51), UDim2.fromOffset(27, 9), 33, true)
	for i, species in Collection.order do
		local info = Collection.dragons[species]
		local button = Gui.button(panel, info.name, UDim2.fromOffset(138, 36), UDim2.fromOffset(62 + 152 * (i - 1), 64), function() send("species", species) end)
		button.TextColor3 = info.color
	end
	local targetViewport = Instance.new("ViewportFrame")
	targetViewport.Name = "DragonPreview"
	targetViewport.Size = UDim2.new(1, -42, 0, 226)
	targetViewport.Position = UDim2.fromOffset(21, 104)
	targetViewport.BackgroundColor3 = Color3.fromRGB(20, 29, 44)
	targetViewport.BackgroundTransparency = 0.12
	targetViewport.Ambient = Color3.fromRGB(151, 148, 153)
	targetViewport.LightColor = Color3.fromRGB(246, 222, 197)
	targetViewport.LightDirection = Vector3.new(-1, -1, -0.8)
	targetViewport.Parent = panel
	local stageCam = Instance.new("Camera")
	stageCam.FieldOfView = 38
	stageCam.CFrame = CFrame.lookAt(Vector3.new(19, 10, -28), Vector3.new(0, 0, 0))
	stageCam.Parent = targetViewport
	targetViewport.CurrentCamera = stageCam
	viewport = targetViewport
	local subtitle = Gui.text(panel, "", UDim2.new(1, -45, 0, 26), UDim2.fromOffset(22, 326), 15)
	subtitle.Name = "MountDetails"
	local name = Instance.new("TextBox")
	name.Name = "MountName"
	name.Size = UDim2.fromOffset(152, 35)
	name.Position = UDim2.fromOffset(26, 361)
	name.BackgroundColor3 = Color3.fromRGB(32, 41, 57)
	name.TextColor3 = Color3.fromRGB(228, 219, 204)
	name.Font = Enum.Font.GothamMedium
	name.TextSize = 15
	name.ClearTextOnFocus = false
	name.Parent = panel
	name.FocusLost:Connect(function(enter) if enter then send("name", name.Text) end end)
	for i, temperament in Collection.temperaments do
		Gui.button(panel, temperament, UDim2.fromOffset(107, 35), UDim2.fromOffset(191 + 115 * (i - 1), 361), function() send("temperament", temperament) end)
	end
	for i, item in Collection.saddles do
		Gui.button(panel, item.label .. (if item.cost > 0 then " · " .. item.cost else ""), UDim2.fromOffset(166, 28),
			UDim2.fromOffset(26 + 173 * (i - 1), 404), function() send("saddle", item.key) end)
	end
	if profile then
		local look = profile.looks[profile.active]
		name.Text = look.name
		subtitle.Text = Collection.dragons[profile.active].title .. "   •   " .. look.temperament .. "   •   " .. profile.tokens .. " fichas"
	end
	showMount()
end

Gui.button(lobby, "Montarias", UDim2.fromOffset(104, 34), UDim2.fromOffset(10, 44), function() showSection("Stable") end)
Gui.button(lobby, "Treinar", UDim2.fromOffset(91, 34), UDim2.fromOffset(121, 44), function() showSection("Practice") end)
queueButton = Gui.button(lobby, "Ranqueada", UDim2.fromOffset(122, 34), UDim2.fromOffset(219, 44),
	function() if queued then send("rank") else showSection("Race") end end)

local gateDraw = {}
for gateIndex, group in gates do
	for routeIndex, gate in group do
		local mark = Instance.new("Part")
		mark.Anchored = true
		mark.CanCollide, mark.CanQuery, mark.CanTouch = false, false, false
		mark.Transparency = 1
		mark.Name = "GateFX"
		mark.Size = Vector3.one
		mark.CFrame = gate.frame
		mark.Parent = scene
		local class = if routeIndex == 1 then Color3.fromRGB(223, 174, 91) else Color3.fromRGB(99, 239, 205)
		local beams = {}
		local border = {}
		for i = 1, 12 do
			local angle = (i - 1) / 12 * math.pi * 2
			local point = Instance.new("Attachment")
			point.Position = Vector3.new(math.sin(angle) * gate.width * 0.55, math.cos(angle) * gate.height * 0.60, 0)
			point.Parent = mark
			border[i] = point
		end
		for i, point in border do
			local beam = Instance.new("Beam")
			beam.Attachment0, beam.Attachment1 = point, border[i % #border + 1]
			beam.Color = ColorSequence.new(class, Color3.fromRGB(254, 233, 190))
			beam.FaceCamera = true
			beam.LightEmission = 0.68
			beam.Width0, beam.Width1 = 0.74, 0.74
			beam.Enabled = false
			beam.Parent = mark
			beams[i] = beam
		end
		table.insert(gateDraw, {index = gateIndex, beams = beams})
	end
end

local function displayGate(index: number?)
	for _, ring in gateDraw do
		local nextGate = if index then index % #gates + 1 else nil
		for _, beam in ring.beams do
			beam.Enabled = ring.index == index or ring.index == nextGate
			beam.Transparency = NumberSequence.new(if ring.index == index then 0.1 else 0.68)
		end
	end
end

local function powerFX(data: any)
	local element = Collection.dragons[data.species]
	if not element then return end
	local color = element.color
	local effect = Instance.new("Part")
	effect.Name = "V3Ability_" .. data.kind
	effect.Anchored = true
	effect.CanCollide, effect.CanQuery, effect.CanTouch = false, false, false
	effect.Material = Enum.Material.Neon
	effect.Color = color
	effect.Shape = Enum.PartType.Ball
	effect.Size = Vector3.new(1.4, 1.4, 1.4)
	effect.Position = data.from
	effect.Transparency = 0.2
	effect.Parent = scene
	local light = Instance.new("PointLight")
	light.Color, light.Brightness, light.Range = color, 2.4, 22
	light.Parent = effect
	local duration = if data.kind == "shot" then math.max(0.08, (data.to - data.from).Magnitude / 285) else 0.52
	if data.kind == "shot" then
		local left, right = Instance.new("Attachment"), Instance.new("Attachment")
		left.Position, right.Position = Vector3.new(0, 0.6, 0), Vector3.new(0, -0.6, 0)
		left.Parent, right.Parent = effect, effect
		local trail = Instance.new("Trail")
		trail.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
		trail.Attachment0, trail.Attachment1 = left, right
		trail.Lifetime, trail.LightEmission = 0.22, 1
		trail.Parent = effect
		TweenService:Create(effect, TweenInfo.new(duration, Enum.EasingStyle.Linear), {Position = data.to}):Play()
	else
		local radius = if data.kind == "aura" then 30 elseif data.kind == "ward" then 12 else 8
		TweenService:Create(effect, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(radius, radius * (if data.kind == "aura" then 0.34 else 1), radius), Transparency = 1,
		}):Play()
	end
	Debris:AddItem(effect, duration + 0.3)
end

local function resetCamera()
	local camera = workspace.CurrentCamera
	if not camera then return end
	camera.CameraType = Enum.CameraType.Custom
	camera.FieldOfView = 70
	local human = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if human then camera.CameraSubject = human end
end

local function clearRace()
	for _, actor in mounts do actor.model:Destroy() end
	table.clear(mounts)
	table.clear(wakes)
	table.clear(streams)
	match, predicted, authoritative = nil, nil, nil
	hud.layer.Visible = false
	displayGate(nil)
	lobby.Visible = true
	if wind then wind:Destroy(); wind = nil end
	if music then music.Volume = 0.22 end
	resetCamera()
end

local function wake(model: Model, color: Color3): {Trail}
	local attachmentPart = model:FindFirstChild("ConclaveSaddle") or model:FindFirstChildWhichIsA("MeshPart", true)
	if not attachmentPart or not attachmentPart:IsA("BasePart") then return {} end
	local trails = {}
	for _, sign in {-1, 1} do
		local a, b = Instance.new("Attachment"), Instance.new("Attachment")
		a.Position, b.Position = Vector3.new(2.8 * sign, -0.45, 0.8), Vector3.new(2.98 * sign, -0.51, 0.86)
		a.Parent, b.Parent = attachmentPart, attachmentPart
		local trail = Instance.new("Trail")
		trail.Color = ColorSequence.new(color, Color3.fromRGB(220, 239, 255))
		trail.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.42), NumberSequenceKeypoint.new(1, 1)})
		trail.Attachment0, trail.Attachment1 = a, b
		trail.MinLength = 0.12
		trail.Lifetime = 0.26
		trail.LightEmission = 0.5
		trail.Enabled = false
		trail.Parent = attachmentPart
		table.insert(trails, trail)
	end
	return trails
end

events.OnClientEvent:Connect(function(action, data)
	if action == "profile" then
		profile = data
		if card and viewport then
			local look = data.looks[data.active]
			local subtitle = card:FindFirstChild("MountDetails") :: TextLabel?
			local name = card:FindFirstChild("MountName") :: TextBox?
			if subtitle then subtitle.Text = Collection.dragons[data.active].title .. "   •   " .. look.temperament .. "   •   " .. data.tokens .. " fichas" end
			if name and not name:IsFocused() then name.Text = look.name end
			showMount()
		end
	elseif action == "queue" then
		queued = data
		queueButton.Text = if queued then "Sair da fila" else "Ranqueada"
		if queued then note("Inscrição confirmada. Aguardando outro piloto.") end
	elseif action == "station" then
		showSection(data)
	elseif action == "notice" then
		note(data)
	elseif action == "start" then
		clearRace()
		closeCard()
		match = data
		queued = false
		queueButton.Text = "Ranqueada"
		lobby.Visible = false
		hud.layer.Visible = true
		serverRank, field, sequence = 1, #data.roster, 0
		bootedAt, wasBoosting, lastSent, stepLag = -100, false, 0, 0
		takeoffHeard, flapAt = false, 0
		glideTouch, brakeTouch = false, false
		glideButton.Text, brakeButton.Text = "Planar", "Frear"
		wind = Audio.loop("wind", 0)
		if music then music.Volume = 0.10 end
		lookOrbit = Vector2.zero
		cooldown = {0, 0, 0}
		renderOffset = Vector3.zero
		for _, racer in data.roster do
			if data.slot == racer.slot then
				predicted = Flight.begin(racer.frame)
				hud.setup(Collection.loadout[racer.species])
				local cam = workspace.CurrentCamera
				if cam then
					cam.CameraType = Enum.CameraType.Scriptable
					cameraSpring.Position = racer.frame.Position - racer.frame.LookVector * 25 + Vector3.new(0, 8, 0)
					focusSpring.Position = racer.frame.Position + racer.frame.LookVector * 11
				end
			else
				streams[racer.slot] = Stream.newTrack(Stream.SOURCE_PLAYER, nil, 235)
			end
			task.spawn(function()
				local actor = Models.create(scene, racer.species, racer.look.saddle, racer.look.temperament)
				if not actor then
					if racer.slot == data.slot and match == data then note("O modelo com rig não carregou neste cliente.") end
					return
				end
				if match ~= data then actor.model:Destroy(); return end
				actor.model.Name = "V3Mount_" .. racer.slot
				actor.pose(racer.frame, "Idle", 0.07)
				mounts[racer.slot] = actor
				wakes[racer.slot] = wake(actor.model, Collection.dragons[racer.species].color)
			end)
		end
		displayGate(1)
	elseif action == "power" then
		if match and data.slot == match.slot then cooldown[data.index] = data.untilAt end
		powerFX(data)
		Audio.pulse(data.species, if match and data.slot == match.slot then 0.36 else 0.18, if data.species == "storm" then 1.35 else 1)
	elseif action == "hit" then
		note("Impacto de " .. Collection.dragons[data].title)
	elseif action == "course" then
		if data == "miss" then note("Portal perdido. Vire e atravesse pelo lado de entrada.") end
		if data == "pad" or data == "shortcut" then note(if data == "pad" then "Corrente de impulso" else "Atalho validado") end
		if data == "gate" or data == "lap" or data == "shortcut" then Audio.pulse("checkpoint", 0.32, if data == "lap" then 1.35 else 1) end
		if data == "finish" then hud.signal.Text = "Linha de chegada" end
		if data == "landed" then Audio.pulse("landing", 0.4) end
	elseif action == "result" then
		Audio.pulse("victory", 0.42)
		hud.layer.Visible = false
		closeCard()
		local panel = Gui.panel(screen, UDim2.fromOffset(342, 245), UDim2.fromScale(0.5, 0.5))
		panel.Name = "V3Results"
		panel.AnchorPoint = Vector2.new(0.5, 0.5)
		card = panel
		Gui.text(panel, if data.time then "Classificação final" else "Corrida encerrada", UDim2.new(1, 0, 0, 50), UDim2.fromOffset(0, 13), 29, true)
		local rows = {}
		for _, row in data.board do
			table.insert(rows, string.format("%dº  %s  ·  %s", row.place, row.name, if row.time then string.format("%.2f s", row.time) else "DNF"))
		end
		Gui.text(panel, table.concat(rows, "\n"), UDim2.new(1, -30, 0, 96), UDim2.fromOffset(15, 60), 15)
		local gain = Gui.text(panel, "+" .. data.tokens .. " fichas", UDim2.new(1, 0, 0, 28), UDim2.fromOffset(0, 156), 20, true)
		gain.TextColor3 = Color3.fromRGB(231, 184, 103)
		Gui.button(panel, "Voltar ao santuário", UDim2.fromOffset(214, 38), UDim2.fromOffset(64, 195), function() send("return") end)
	elseif action == "lobby" then
		closeCard()
		clearRace()
	end
end)

poses.OnClientEvent:Connect(function(id, packet)
	if not match or match.id ~= id then return end
	local source, stamp, ids, frames = Stream.decode(packet)
	if not source then return end
	local now = workspace:GetServerTimeNow()
	for i, slot in ids do
		local track = streams[slot]
		if track then Stream.push(track, stamp, frames[i], now) end
	end
end)

telemetry.OnClientEvent:Connect(function(id, state: Flight.State, _, rank: number, size: number, animation: string)
	if not match or match.id ~= id then return end
	if authoritative and state.clock < authoritative.clock then return end
	if not authoritative or state.gate ~= authoritative.gate then displayGate(state.gate) end
	authoritative, serverRank, field, mode = state, rank, size, animation
	if predicted then
		local prior = predicted.position + renderOffset
		local nextState = table.clone(state)
		local ahead = if state.clock > 0 then math.clamp(predicted.clock - state.clock, 0, 0.12) else 0
		for _ = 1, math.floor(ahead / Flight.stepTime) do Flight.step(nextState, latestInput, gates, sweep, touchdown) end
		predicted = nextState
		renderOffset = prior - nextState.position
		if renderOffset.Magnitude > 48 then renderOffset = renderOffset.Unit * 48 end
	else
		predicted = table.clone(state)
	end
end)

local keys = {[Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.ButtonX] = 1, [Enum.KeyCode.ButtonY] = 2, [Enum.KeyCode.ButtonB] = 3}
UserInput.InputBegan:Connect(function(input, handled)
	if handled or not match then return end
	if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then send("boost") end
	local key = keys[input.KeyCode]
	if key then send("power", key) end
end)
UserInput.InputChanged:Connect(function(input, handled)
	if not match then return end
	if input.KeyCode == Enum.KeyCode.Thumbstick1 then gamepad = Vector2.new(input.Position.X, input.Position.Y) end
	if input.UserInputType == Enum.UserInputType.MouseMovement and UserInput:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) and not handled then
		lookOrbit += Vector2.new(input.Delta.X, input.Delta.Y) * 0.003
	end
end)
UserInput.TouchStarted:Connect(function(input, handled)
	if not match or handled then return end
	local camera = workspace.CurrentCamera
	if not camera then return end
	if input.Position.X < camera.ViewportSize.X * 0.55 and not hold then
		hold, holdStart = input, Vector2.new(input.Position.X, input.Position.Y)
	elseif not lookHold then
		lookHold, lookLast = input, Vector2.new(input.Position.X, input.Position.Y)
	end
end)
UserInput.TouchMoved:Connect(function(input)
	local at = Vector2.new(input.Position.X, input.Position.Y)
	if input == hold then touchDirection = (at - holdStart) / 65 end
	if input == lookHold then lookOrbit += (at - lookLast) * 0.003; lookLast = at end
end)
UserInput.TouchEnded:Connect(function(input)
	if input == hold then hold, touchDirection = nil, Vector2.zero end
	if input == lookHold then lookHold = nil end
end)

local function key(keyCode: Enum.KeyCode): number
	return if UserInput:IsKeyDown(keyCode) and not UserInput:GetFocusedTextBox() then 1 else 0
end

local lastLayout = Vector2.zero
RunService:BindToRenderStep("VendavalV3FlightView", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if previewDragon then
		previewClock += dt
		previewAt = CFrame.Angles(0, previewClock * 0.39, 0)
		previewDragon.pose(previewAt, "Idle", dt)
	end
	local active, camera = match, workspace.CurrentCamera
	if not active or not camera or not predicted then return end
	local now = workspace:GetServerTimeNow()
	local timeToStart = active.start - now
	local state = predicted
	if timeToStart > 0 then
		hud.signal.Text = tostring(math.ceil(timeToStart))
	elseif state.clock < 1.1 then
		hud.signal.Text = "VOEM"
	elseif state.mode ~= "Landing" then
		hud.signal.Text = ""
	end
	local turn = key(Enum.KeyCode.D) - key(Enum.KeyCode.A) + touchDirection.X + gamepad.X
	local pitch = key(Enum.KeyCode.W) - key(Enum.KeyCode.S) - touchDirection.Y + gamepad.Y
	local glide = glideTouch or key(Enum.KeyCode.LeftShift) > 0 or UserInput:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonL1)
	local brake = brakeTouch or key(Enum.KeyCode.LeftControl) > 0
	latestInput = Flight.input(turn, pitch, glide, brake)
	if timeToStart <= 0 then
		if not takeoffHeard then
			takeoffHeard = true
			Audio.pulse("launch", 0.34)
			Audio.pulse("roar", 0.32)
		end
		lastSent += dt
		if lastSent >= 1 / 30 then
			lastSent %= 1 / 30
			sequence += 1
			inputs:FireServer(active.id, sequence, turn, pitch, glide, brake)
		end
		stepLag = math.min(stepLag + dt, 0.10)
		while stepLag >= Flight.stepTime do
			stepLag -= Flight.stepTime
			Flight.step(state, latestInput, gates, sweep, touchdown)
		end
	end
	renderOffset *= 1 - Flight.alpha(6, dt)
	local visualFrame = Flight.frame(state) + renderOffset
	local actor = mounts[active.slot]
	if actor then actor.pose(visualFrame, if timeToStart > 0 then "Idle" elseif authoritative then mode else Flight.animation(state, latestInput), dt) end
	for slot, track in streams do
		local frame = Stream.sample(track, now - 0.115)
		local other = mounts[slot]
		if frame and other then other.pose(frame, if timeToStart > 0 then "Idle" else "Cruise", dt) end
	end
	lookOrbit *= 1 - Flight.alpha(if lookHold or UserInput:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then 0.2 else 2.2, dt)
	local yaw = state.yaw + math.clamp(lookOrbit.X, -0.8, 0.8)
	local follow = CFrame.Angles(0, yaw, 0).LookVector
	local height = 8.5 + math.clamp(lookOrbit.Y * 9, -5, 6)
	local focus = visualFrame.Position + follow * 8 + Vector3.new(0, 2, 0)
	local cameraTarget = visualFrame.Position - follow * (24 + state.speed * 0.041) + Vector3.new(0, height, 0)
	local cameraLine = cameraTarget - focus
	local barrier = workspace:Spherecast(focus, 0.85, cameraLine, cameraCollision)
	cameraSpring.Target = if barrier then focus + cameraLine.Unit * math.max(2.5, barrier.Distance - 0.6) else cameraTarget
	focusSpring.Target = focus
	camera.CFrame = CFrame.lookAt(cameraSpring.Position, focusSpring.Position, Vector3.yAxis)
	camera.Focus = CFrame.new(focus)
	local boosting = state.boost > 0
	if boosting and not wasBoosting then bootedAt = now end
	wasBoosting = boosting
	local fieldOfView = 68 + Boost.speedFrac(state.speed) * 8 + Boost.fovKick(now - bootedAt)
	camera.FieldOfView += (fieldOfView - camera.FieldOfView) * Flight.alpha(6, dt)
	if wind then
		wind.Volume += (math.clamp((state.speed - 30) / 155, 0, 0.6) * 0.52 - wind.Volume) * Flight.alpha(3, dt)
		wind.PlaybackSpeed = 0.86 + math.min(0.42, state.speed / 390)
	end
	if timeToStart <= 0 and mode ~= "Glide" and mode ~= "Landing" and now >= flapAt then
		Audio.pulse("wings", 0.22, if boosting then 1.2 else 0.93)
		flapAt = now + (if boosting then 0.58 else 0.86)
	end
	local windRate = Boost.windRate(Boost.speedFrac(state.speed), boosting)
	local vortex = Air.vortexRate(state.speed, math.abs(state.bank), math.abs(state.bank) > 0.46, false, 1)
	for _, trail in wakes[active.slot] or {} do
		trail.Enabled = boosting or windRate > 0 or vortex > 6
		trail.Lifetime = if boosting then 0.34 else 0.21
	end
	if lastLayout ~= camera.ViewportSize then
		lastLayout = camera.ViewportSize
		hud.layout(lastLayout, UserInput.TouchEnabled)
	end
	hud.progress(authoritative or state, serverRank, field, cooldown, now)
end)

send("profile")
