--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInput = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local StarterGui = game:GetService("StarterGui")
local ProximityPromptService = game:GetService("ProximityPromptService")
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
local WingsArt = require(shared.WingsArt)
local Boost = require(shared.BoostRules)
local Air = require(shared.AirFxRules)
local Spring = require(shared.Spring)
local Collection = require(shared.Collection)
local RaceFlow = require(shared.RaceFlowRules)
local Gui = require(shared:WaitForChild("Interface"))
local Audio = require(shared.Audio)
local world = workspace:WaitForChild("FactoryScene")
local gates = Course.markers(world)
local sweep = Course.sweep(world)
local touchdown = (world:FindFirstChild("V3Touchdown", true) :: BasePart).Position
local cameraCollision = RaycastParams.new()
cameraCollision.FilterType = Enum.RaycastFilterType.Include
cameraCollision.FilterDescendantsInstances = {world}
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
local rosterBySlot: {[number]: any} = {}
local windEmitter: ParticleEmitter? = nil
local lastBoundaryHint = -100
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
local touchDirection = Vector2.zero
local lookHold: InputObject?
local lookLast = Vector2.zero
local lookOrbit = Vector2.zero
local gamepad = Vector2.zero
local glideTouch, brakeTouch = false, false
local accelerateTouch: InputObject?
local decelerateTouch: InputObject?
local driverRoot: BasePart?
local driverSpecies = "fire"
local previousPlayerList: boolean?
local playerControls: any
task.defer(function()
	local playerScripts = player:WaitForChild("PlayerScripts")
	playerControls = require(playerScripts:WaitForChild("PlayerModule")):GetControls()
	if match then playerControls:Disable() end
end)
local cameraSpring = Spring.new(Vector3.zero)
cameraSpring.Speed, cameraSpring.Damper = 7.5, 1
local focusSpring = Spring.new(Vector3.zero)
focusSpring.Speed, focusSpring.Damper = 8.2, 1

local function send(kind: string, value: any?)
	command:FireServer(kind, value)
end
local hud = Gui.hud(screen, gates, Models, function(i) send("power", i) end, function() send("boost") end)
local touchPanel = Instance.new("Frame")
touchPanel.Size = UDim2.fromOffset(218, 83)
touchPanel.AnchorPoint = Vector2.new(1, 1)
touchPanel.Position = UDim2.new(1, -16, 1, -105)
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
local slow = Gui.button(touchPanel, "Desacelerar", UDim2.fromOffset(102, 38), UDim2.fromOffset(0, 44), function() end)
local accelerate = Gui.button(touchPanel, "Acelerar", UDim2.fromOffset(102, 38), UDim2.fromOffset(112, 44), function() end)
local stick = Gui.panel(hud.layer, UDim2.fromOffset(106, 106), UDim2.new(0, 17, 1, -17), 60)
stick.AnchorPoint = Vector2.new(0, 1)
stick.Active = true
stick.Visible = UserInput.TouchEnabled
local stickKnob = Gui.panel(stick, UDim2.fromOffset(41, 41), UDim2.fromScale(0.5, 0.5), 26)
stickKnob.AnchorPoint = Vector2.new(0.5, 0.5)
local stickCaption = Gui.text(stick, "VIRAR • SUBIR", UDim2.new(1, 0, 0, 19), UDim2.fromOffset(0, 6), 10)
stickCaption.TextTransparency = 0.16
local leavePractice = Gui.button(hud.layer, "Sair do treino", UDim2.fromOffset(112, 31), UDim2.new(0.5, -56, 0, 78), function() send("return") end)
leavePractice.Visible = false

-- Responsive collapsible top-right Conclave navigation bar (keeps bottom-left free for mobile thumbstick)
local lobby = Instance.new("Frame")
lobby.Name = "ConclaveDock"
lobby.AnchorPoint = Vector2.new(1, 0)
lobby.Position = UDim2.new(1, -12, 0, 8)
lobby.Size = UDim2.fromOffset(660, 84)
lobby.BackgroundTransparency = 1
lobby.Parent = screen
local lobbyScale = Instance.new("UIScale")
lobbyScale.Parent = lobby

local tokenBadge = Gui.panel(lobby, UDim2.fromOffset(106, 32), UDim2.new(1, -206, 0, 0), 10)
local tokenLabel = Gui.text(tokenBadge, "0 fichas", UDim2.fromScale(1, 1), UDim2.new(), 13, true)
tokenLabel.TextColor3 = Color3.fromRGB(244, 198, 88)

local navOpen = not UserInput.TouchEnabled
local navDrawer = Gui.panel(lobby, UDim2.fromOffset(620, 42), UDim2.new(1, 0, 0, 38), 11)
navDrawer.AnchorPoint = Vector2.new(1, 0)
navDrawer.Visible = navOpen

local navToggle: TextButton
navToggle = Gui.button(lobby, if navOpen then "Fechar" else "Menu", UDim2.fromOffset(92, 32), UDim2.new(1, 0, 0, 0), function()
	navOpen = not navOpen
	navDrawer.Visible = navOpen
	navToggle.Text = if navOpen then "Fechar" else "Menu"
end)
navToggle.AnchorPoint = Vector2.new(1, 0)

local queueButton: TextButton
local navButtons: {TextButton} = {}
local card: Frame?
local currentSection: string?
local previewDragon: Models.Dragon?
local previewWing: WingsArt.WingsRig?
local previewClock = 0
local previewAt = CFrame.identity
local previewEpoch = 0
local previewLookKey = ""
local viewport: ViewportFrame?
local againButton: TextButton?
local hubButton: TextButton?

-- Custom sleek bottom-center ProximityPrompt pill (never covers player, NPCs, or dragons)
local activePrompt: ProximityPrompt? = nil
local promptHoldStart: number? = nil
local promptPill = Gui.panel(screen, UDim2.fromOffset(252, 42), UDim2.new(0.5, 0, 1, -18), 12)
promptPill.AnchorPoint = Vector2.new(0.5, 1)
promptPill.Visible = false
local promptKeyBadge = Gui.panel(promptPill, UDim2.fromOffset(30, 26), UDim2.fromOffset(8, 8), 7)
local promptKeyText = Gui.text(promptKeyBadge, "E", UDim2.fromScale(1, 1), UDim2.new(), 14, true)
promptKeyText.TextColor3 = Color3.fromRGB(244, 198, 88)
local promptInfoText = Gui.text(promptPill, "", UDim2.new(1, -48, 1, -4), UDim2.fromOffset(44, 0), 13)
promptInfoText.TextXAlignment = Enum.TextXAlignment.Left
promptInfoText.TextTruncate = Enum.TextTruncate.AtEnd
local promptBar = Gui.bar(promptPill, UDim2.new(0, 8, 1, -5), Color3.fromRGB(244, 198, 88))
promptBar.Parent.Size = UDim2.new(1, -16, 0, 3)
local promptClick = Instance.new("TextButton")
promptClick.BackgroundTransparency = 1
promptClick.Size = UDim2.fromScale(1, 1)
promptClick.Text = ""
promptClick.Parent = promptPill
promptClick.InputBegan:Connect(function(input)
	if activePrompt and (input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1) then
		activePrompt:InputHoldBegin()
	end
end)
promptClick.InputEnded:Connect(function(input)
	if activePrompt and (input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1) then
		activePrompt:InputHoldEnd()
	end
end)
ProximityPromptService.PromptShown:Connect(function(prompt)
	if match then return end
	activePrompt = prompt
	promptHoldStart = nil
	promptBar.Size = UDim2.fromScale(0, 1)
	promptKeyText.Text = if UserInput.TouchEnabled then "★" else prompt.KeyboardKeyCode.Name
	promptInfoText.Text = if prompt.ObjectText ~= "" then (prompt.ObjectText .. " · " .. prompt.ActionText) else prompt.ActionText
	promptPill.Visible = true
end)
ProximityPromptService.PromptHidden:Connect(function(prompt)
	if activePrompt == prompt then
		activePrompt, promptHoldStart = nil, nil
		promptPill.Visible = false
	end
end)
ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt)
	if activePrompt == prompt then promptHoldStart = os.clock() end
end)
ProximityPromptService.PromptButtonHoldEnded:Connect(function(prompt)
	if activePrompt == prompt then promptHoldStart = nil; promptBar.Size = UDim2.fromScale(0, 1) end
end)

local wingFlyBtn = Gui.button(screen, "Decolar", UDim2.fromOffset(96, 34), UDim2.new(1, -16, 1, -20), function() end)
wingFlyBtn.AnchorPoint = Vector2.new(1, 1)
wingFlyBtn.Visible = false

local wingAirPanel = Instance.new("Frame")
wingAirPanel.Name = "WingFlightControls"
wingAirPanel.BackgroundTransparency = 1
wingAirPanel.Size = UDim2.fromOffset(210, 40)
wingAirPanel.AnchorPoint = Vector2.new(1, 1)
wingAirPanel.Position = UDim2.new(1, -16, 1, -60)
wingAirPanel.Visible = false
wingAirPanel.Parent = screen
local wingDownBtn = Gui.button(wingAirPanel, "Descer", UDim2.fromOffset(96, 36), UDim2.fromOffset(0, 2), function() end)
local wingUpBtn = Gui.button(wingAirPanel, "Subir", UDim2.fromOffset(96, 36), UDim2.fromOffset(106, 2), function() end)

local lobbyNotice = Gui.text(screen, "", UDim2.new(0.74, 0, 0, 34), UDim2.new(0.13, 0, 0.14, 0), 16)
local function note(message: string)
	lobbyNotice.Text = message
	task.delay(3.2, function()
		if lobbyNotice.Text == message then lobbyNotice.Text = "" end
	end)
end

local function closeCard()
	previewEpoch += 1
	currentSection = nil
	if previewWing then previewWing.destroy(); previewWing = nil end
	if card then card:Destroy() end
	card, previewDragon, viewport = nil, nil, nil
	againButton, hubButton = nil, nil
end

local function showMount()
	local host = viewport
	if not host then return end
	local active = if profile then profile.active else "fire"
	local look = profile and profile.looks[active]
	local panel = card
	if panel then
		for _, child in panel:GetChildren() do
			if not child:IsA("TextButton") then continue end
			local skinChoice = child:GetAttribute("V3SkinChoice")
			local speciesChoice = child:GetAttribute("V3SpeciesChoice")
			local saddleChoice = child:GetAttribute("V3SaddleChoice")
			if skinChoice then
				child.BackgroundColor3 = if skinChoice == (look and look.skin or "original") then Color3.fromRGB(72, 69, 90) else Color3.fromRGB(49, 56, 71)
			elseif speciesChoice then
				child.BackgroundColor3 = if speciesChoice == active then Color3.fromRGB(72, 69, 90) else Color3.fromRGB(49, 56, 71)
			elseif saddleChoice then
				child.BackgroundColor3 = if saddleChoice == (look and look.saddle or "couro") then Color3.fromRGB(72, 69, 90) else Color3.fromRGB(49, 56, 71)
			end
		end
	end
	local key = active .. (if look then look.saddle .. look.temperament .. (look.skin or "original") else "")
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
		local model, reason = Models.create(arena, active, look and look.saddle, look and look.temperament, look and look.skin)
		if epoch ~= previewEpoch then if model then model.model:Destroy() end; return end
		if model then
			previewDragon = model
			previewClock, previewAt = 0, CFrame.identity
			model.pose(previewAt, "ShowIdle", 0.05)
		else
			note("Montaria indisponível neste cliente.")
			if reason then warn(reason) end
		end
	end)
end

local function showSection(section: string, selected: string?)
	closeCard()
	currentSection = section
	local panel = Gui.panel(screen, UDim2.fromOffset(566, 439), UDim2.new(0.5, -283, 0.5, -215))
	card = panel
	local scale = Instance.new("UIScale")
	local available = screen.AbsoluteSize
	scale.Scale = math.clamp(math.min((available.X - 20) / 566, (available.Y - 18) / 439), 0.45, 1)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	scale.Parent = panel
	Gui.button(panel, "X", UDim2.fromOffset(36, 34), UDim2.fromOffset(516, 13), closeCard)
	if section == "Hearth" then
		Gui.text(panel, "Varanda das lanternas", UDim2.new(1, -80, 0, 65), UDim2.fromOffset(25, 24), 35, true)
		local details = Gui.text(panel, "“Chegue mais perto da lareira. Há lugar na varanda para todo viajante.”\n\nUse o chat do Roblox para conversar. Quem tem voz disponível pode conversar por proximidade.", UDim2.new(1, -70, 0, 194), UDim2.fromOffset(35, 96), 21)
		details.TextWrapped = true
		return
	end
	if section == "Outfit" then
		Gui.text(panel, "Vestiário do piloto", UDim2.new(1, -80, 0, 62), UDim2.fromOffset(28, 23), 35, true)
		Gui.text(panel, "Escolha um lenço para o seu avatar dentro do santuário e nas corridas.",
			UDim2.new(1, -50, 0, 45), UDim2.fromOffset(25, 94), 16).TextWrapped = true
		for i, outfit in Collection.outfits do
			local option = Gui.button(panel, outfit.label, UDim2.fromOffset(300, 52), UDim2.new(0.5, -150, 0, 149 + (i - 1) * 65), function()
				send("outfit", outfit.key)
				closeCard()
			end)
			option.TextColor3 = outfit.color:Lerp(Color3.fromRGB(246, 224, 184), 0.32)
		end
		Gui.button(panel, "Voltar à oficina", UDim2.fromOffset(160, 37), UDim2.new(0.5, -80, 1, -67),
			function() showSection("Workshop") end)
		return
	end
	if section == "Nursery" then
		Gui.text(panel, "Berçário de ovos", UDim2.new(1, -80, 0, 50), UDim2.fromOffset(25, 12), 32, true)
		Gui.text(panel, "Adote ovos de dragão, cuide deles no berçário ou corra para chocá-los e ganhar um pet exclusivo.",
			UDim2.new(1, -50, 0, 34), UDim2.fromOffset(25, 62), 14).TextWrapped = true
		local eggsState = if profile and profile.eggs then profile.eggs else {}
		local activePet = if profile then profile.activePet else nil
		for i, eggDef in Collection.eggs do
			local row = Gui.panel(panel, UDim2.new(1, -44, 0, 102), UDim2.fromOffset(22, 104 + (i - 1) * 108))
			local orb = Instance.new("Frame")
			orb.Size, orb.Position = UDim2.fromOffset(44, 56), UDim2.fromOffset(16, 22)
			orb.BackgroundColor3, orb.BorderSizePixel = eggDef.color, 0
			orb.Parent = row
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.5, 0)
			corner.Parent = orb
			local entry = eggsState[eggDef.key]
			local stage = if entry then entry.stage else "unowned"
			local prog = if entry then entry.progress else 0
			local statusText = if stage == "unowned" then (if eggDef.cost > 0 then ("Custo: " .. eggDef.cost .. " fichas") else "Gratuito no Conclave")
				elseif stage == "egg" then ("Ovo em incubação · " .. prog .. "%")
				elseif stage == "baby" then ("Filhote · Evolução " .. prog .. "%")
				else "Forma Jovem · Completo"
			local heading = Gui.text(row, eggDef.label, UDim2.new(1, -240, 0, 28), UDim2.fromOffset(74, 12), 20, true)
			heading.TextXAlignment, heading.TextColor3 = Enum.TextXAlignment.Left, eggDef.accent
			local sub = Gui.text(row, statusText, UDim2.new(1, -240, 0, 22), UDim2.fromOffset(74, 42), 14)
			sub.TextXAlignment = Enum.TextXAlignment.Left
			local fill = Gui.bar(row, UDim2.fromOffset(74, 74), eggDef.color)
			fill.Parent.Size = UDim2.new(1, -245, 0, 8)
			fill.Size = UDim2.fromScale(if stage == "juvenile" then 1 elseif stage == "unowned" then 0 else prog / 100, 1)
			if stage == "unowned" then
				Gui.button(row, if eggDef.cost > 0 then ("Comprar · " .. eggDef.cost) else "Adotar", UDim2.fromOffset(136, 36),
					UDim2.new(1, -150, 0.5, -18), function() send("buy_egg", eggDef.key) end)
			elseif stage == "egg" then
				Gui.button(row, "Cuidar (+34%)", UDim2.fromOffset(136, 36),
					UDim2.new(1, -150, 0.5, -18), function() send("nurture_egg", eggDef.key) end)
			else
				local equipped = activePet == eggDef.species
				if stage == "baby" then
					Gui.button(row, "Cuidar (+34%)", UDim2.fromOffset(136, 32),
						UDim2.new(1, -150, 0, 14), function() send("nurture_egg", eggDef.key) end)
				end
				local eqBtn = Gui.button(row, if equipped then "Pet equipado" else "Equipar pet", UDim2.fromOffset(136, 32),
					UDim2.new(1, -150, 0, if stage == "baby" then 54 else 35), function() send("equip_pet", eggDef.species) end)
				if equipped then eqBtn.BackgroundColor3 = Color3.fromRGB(72, 69, 90) end
			end
		end
		return
	end
	if section == "Wings" then
		panel.Size = UDim2.fromOffset(588, 464)
		Gui.text(panel, "Vitrine de asas", UDim2.new(1, -80, 0, 44), UDim2.fromOffset(24, 10), 30, true)
		local owned = if profile then profile.owned else {}
		local currentWings = if profile then (profile.wings or "none") else "none"
		local currentPal = if profile then (profile.wingPalette or "default") else "default"
		local currentLvl = math.clamp(if profile and profile.wingLevel then profile.wingLevel else 1, 1, #Collection.wingUpgrades)
		local upgradeCfg = Collection.wingUpgrades[currentLvl]
		local nextUpgrade = Collection.wingUpgrades[currentLvl + 1]
		local previewKey = if selected and selected ~= "none" then selected elseif currentWings ~= "none" then currentWings else "ember_wings"

		local previewFrame = Instance.new("ViewportFrame")
		previewFrame.Name = "WingsPreview"
		previewFrame.Size = UDim2.fromOffset(204, 198)
		previewFrame.Position = UDim2.fromOffset(20, 60)
		previewFrame.BackgroundColor3 = Color3.fromRGB(18, 25, 40)
		previewFrame.BackgroundTransparency = 0.1
		previewFrame.Ambient = Color3.fromRGB(165, 168, 185)
		previewFrame.LightColor = Color3.fromRGB(248, 226, 198)
		previewFrame.LightDirection = Vector3.new(-1, -1, -0.8)
		previewFrame.Parent = panel
		local wCam = Instance.new("Camera")
		wCam.FieldOfView = 36
		wCam.CFrame = CFrame.lookAt(Vector3.new(0, 1.4, -7.8), Vector3.new(0, -0.2, 0.4))
		wCam.Parent = previewFrame
		previewFrame.CurrentCamera = wCam
		local wWorld = Instance.new("WorldModel")
		wWorld.Parent = previewFrame
		local wingRig = WingsArt.create(wWorld, previewKey, currentPal, nil, 0.92)
		if wingRig then
			previewWing = wingRig
			previewClock = 0
			wingRig.pose("glide", 0, 0.35, CFrame.identity)
		end

		local selDef = Collection.wings[2]
		for _, w in Collection.wings do if w.key == previewKey then selDef = w; break end end
		local archTag = if selDef.arch == "feathered" then "Asa de Penas Sobrepostas" else "Asa Dracônica com Membrana"
		local previewMeta = Gui.text(panel, selDef.label .. " · " .. archTag, UDim2.fromOffset(204, 34), UDim2.fromOffset(20, 260), 12)
		previewMeta.TextWrapped = true
		previewMeta.TextColor3 = selDef.trim

		local list = Instance.new("ScrollingFrame")
		list.Size = UDim2.fromOffset(334, 232)
		list.Position = UDim2.fromOffset(234, 60)
		list.BackgroundTransparency = 1
		list.BorderSizePixel = 0
		list.ScrollBarThickness = 4
		list.CanvasSize = UDim2.fromOffset(0, #Collection.wings * 52)
		list.Parent = panel
		for i, w in Collection.wings do
			local row = Gui.panel(list, UDim2.new(1, -10, 0, 48), UDim2.fromOffset(2, (i - 1) * 52), 9)
			local swatch = Instance.new("Frame")
			swatch.Size, swatch.Position = UDim2.fromOffset(26, 26), UDim2.fromOffset(10, 11)
			swatch.BackgroundColor3, swatch.BorderSizePixel = w.primary, 0
			swatch.Parent = row
			Instance.new("UICorner", swatch).CornerRadius = UDim.new(0, 6)
			local archTxt = if w.arch == "feathered" then "Penas" elseif w.arch == "draconic" then "Dracônica" else "Nenhuma"
			local nameLbl = Gui.text(row, w.label, UDim2.new(1, -142, 0, 22), UDim2.fromOffset(44, 5), 14, true)
			nameLbl.TextXAlignment, nameLbl.TextColor3 = Enum.TextXAlignment.Left, w.trim
			local isOwned = w.cost == 0 or owned["wing:" .. w.key] == true or (w.passKey ~= nil and owned["pass:" .. w.passKey] == true)
			local isEquipped = currentWings == w.key
			local subLbl = Gui.text(row, archTxt .. " · " .. (if isEquipped then "Em uso" elseif isOwned then "Sua" else (w.cost .. "f")),
				UDim2.new(1, -142, 0, 16), UDim2.fromOffset(44, 26), 11)
			subLbl.TextXAlignment = Enum.TextXAlignment.Left
			local btn = Gui.button(row, if isEquipped then "Em uso" elseif isOwned then "Equipar" else ("Comprar " .. w.cost .. "f"),
				UDim2.fromOffset(92, 30), UDim2.new(1, -100, 0.5, -15), function()
					send("wings", w.key)
				end)
			btn.TextSize = 12
			if isEquipped then btn.BackgroundColor3 = Color3.fromRGB(72, 69, 90) end
		end

		Gui.text(panel, "Paletas de cores:", UDim2.fromOffset(120, 24), UDim2.fromOffset(20, 304), 13, true).TextXAlignment = Enum.TextXAlignment.Left
		for i, pal in Collection.wingPalettes do
			local isOwned = pal.cost == 0 or owned["palette:" .. pal.key] == true or owned["pass:all_palettes"] == true
			local isEq = currentPal == pal.key
			local label = pal.label .. (if isEq then " ✓" elseif isOwned then "" else (" " .. pal.cost .. "f"))
			local pBtn = Gui.button(panel, label, UDim2.fromOffset(82, 28), UDim2.fromOffset(142 + (i - 1) * 86, 302), function()
				send("wing_palette", pal.key)
			end)
			pBtn.TextSize = 11
			if pal.trim then pBtn.TextColor3 = pal.trim end
			if isEq then pBtn.BackgroundColor3 = Color3.fromRGB(72, 69, 90) end
		end

		local upgBox = Gui.panel(panel, UDim2.fromOffset(274, 114), UDim2.fromOffset(20, 338), 10)
		Gui.text(upgBox, "Voo no Santuário · " .. upgradeCfg.label, UDim2.new(1, -16, 0, 22), UDim2.fromOffset(10, 8), 14, true).TextXAlignment = Enum.TextXAlignment.Left
		local statTxt = string.format("Vel: %d · Subida: %d · Queda: %.2f (não afeta ranqueada)", upgradeCfg.speed, upgradeCfg.climb, upgradeCfg.glideSink)
		local statLbl = Gui.text(upgBox, statTxt, UDim2.new(1, -18, 0, 28), UDim2.fromOffset(10, 32), 11)
		statLbl.TextXAlignment, statLbl.TextWrapped = Enum.TextXAlignment.Left, true
		if nextUpgrade then
			local gainLbl = Gui.text(upgBox, "Próximo (" .. nextUpgrade.cost .. "f): " .. nextUpgrade.gain, UDim2.new(1, -116, 0, 30), UDim2.fromOffset(10, 68), 11)
			gainLbl.TextXAlignment, gainLbl.TextWrapped, gainLbl.TextColor3 = Enum.TextXAlignment.Left, true, Color3.fromRGB(168, 228, 198)
			Gui.button(upgBox, "Evoluir " .. nextUpgrade.cost .. "f", UDim2.fromOffset(96, 32), UDim2.fromOffset(168, 70), function()
				send("wing_upgrade")
			end).TextSize = 12
		else
			Gui.text(upgBox, "Nível máximo no santuário alcançado.", UDim2.new(1, -20, 0, 26), UDim2.fromOffset(10, 74), 12).TextColor3 = Color3.fromRGB(244, 198, 88)
		end

		local rbxBox = Gui.panel(panel, UDim2.fromOffset(264, 114), UDim2.fromOffset(304, 338), 10)
		Gui.text(rbxBox, "Robux · Ofertas em Espera (ID=0)", UDim2.new(1, -16, 0, 22), UDim2.fromOffset(10, 8), 13, true).TextXAlignment = Enum.TextXAlignment.Left
		Gui.text(rbxBox, "Passes e produtos desativados até configurar IDs reais.", UDim2.new(1, -16, 0, 26), UDim2.fromOffset(10, 30), 11).TextWrapped = true
		Gui.button(rbxBox, "Passe Alvorecer (Off)", UDim2.fromOffset(118, 30), UDim2.fromOffset(10, 70), function() send("buy_pass", "celestial_wings") end).TextSize = 11
		Gui.button(rbxBox, "+60 Fichas (Off)", UDim2.fromOffset(118, 30), UDim2.fromOffset(136, 70), function() send("buy_product", "tokens_60") end).TextSize = 11
		Gui.text(panel, "PC: F decola/pousa • Espaço sobe • Shift desce | Mobile: Decolar/Subir/Descer", UDim2.fromOffset(548, 16), UDim2.fromOffset(20, 446), 10)
		return
	end
	if section == "Powers" then
		local species = selected or (profile and profile.active) or "fire"
		Gui.text(panel, "Salão dos elementos", UDim2.new(1, -80, 0, 50), UDim2.fromOffset(27, 10), 33, true)
		for i, id in Collection.order do
			local info = Collection.dragons[id]
			local tab = Gui.button(panel, info.name, UDim2.fromOffset(146, 36), UDim2.fromOffset(49 + 160 * (i - 1), 66),
				function() showSection("Powers", id) end)
			tab.TextColor3 = info.color
			if id == species then tab.BackgroundColor3 = Color3.fromRGB(65, 64, 83) end
		end
		for i, power in Collection.loadout[species] do
			local row = Gui.panel(panel, UDim2.new(1, -44, 0, 96), UDim2.fromOffset(22, 112 + (i - 1) * 103))
			local icon = Instance.new("ImageLabel")
			icon.BackgroundTransparency = 1
			icon.Size, icon.Position = UDim2.fromOffset(57, 57), UDim2.fromOffset(16, 18)
			local image = Models.icon(power.icon)
			if image then icon.ImageContent = image end
			icon.Parent = row
			local name = Gui.text(row, power.label, UDim2.new(1, -95, 0, 28), UDim2.fromOffset(84, 8), 22, true)
			name.TextXAlignment = Enum.TextXAlignment.Left
			local detail = Gui.text(row, Collection.powerDetails[power.key], UDim2.new(1, -99, 0, 30), UDim2.fromOffset(84, 35), 15)
			detail.TextXAlignment, detail.TextWrapped = Enum.TextXAlignment.Left, true
			local cost = Gui.text(row, ("%d energia    •    %d s de recarga"):format(power.energy, power.cooldown),
				UDim2.new(1, -95, 0, 21), UDim2.fromOffset(84, 68), 13)
			cost.TextXAlignment, cost.TextColor3 = Enum.TextXAlignment.Left, Collection.dragons[species].color
		end
		return
	end
	if section == "Ranking" or section == "Credits" then
		Gui.text(panel, if section == "Ranking" then "Galeria dos campeões" else "Créditos do Conclave", UDim2.new(1, -80, 0, 78), UDim2.fromOffset(34, 11), 35, true)
		local report: string
		if section == "Ranking" and profile then
			local lines = {
				string.format("Seu rating: %d   •   Vitórias: %d   •   Fichas: %d", profile.rating, profile.wins, profile.tokens),
				string.format("Melhor tempo: %s", if profile.best > 0 then string.format("%.2f s", profile.best) else "—"),
				"",
				"Pilotos no santuário:",
			}
			for _, member in Players:GetPlayers() do
				table.insert(lines, "  • " .. member.DisplayName)
			end
			report = table.concat(lines, "\n")
		else
			report = "European Dragon · Regina Cachoa (Nonexistent 101) · CC BY 4.0\nCinderwing, Void Dragon e ícones · Waku Worldwide · CC BY 4.0\nCastle Kit e Nature Kit · Kenney · CC0\nSkyRally e NevermoreEngine · código MIT"
		end
		local body = Gui.text(panel, report, UDim2.new(1, -60, 0, 241), UDim2.fromOffset(30, 104), 17)
		body.TextWrapped = true
		return
	end
	if section == "Race" or section == "Practice" then
		Gui.text(panel, if section == "Race" then "Regata do Conclave" else "Pátio de instrução", UDim2.new(1, -86, 0, 75), UDim2.fromOffset(31, 24), 36, true)
		local details = Gui.text(panel, if section == "Practice" then
			"Comece parado e acelere quando quiser.\nA/D vira • W/S sobe e mergulha • R/F ajusta a velocidade.\nNo celular, use o manche e segure Acelerar ou Desacelerar.\nDeslize à direita para olhar ao redor."
			else "Duas voltas pelas ilhas do santuário.\nA/D vira • W/S inclina • R/F ajusta a velocidade.\nShift plana • Espaço usa boost.\nNo celular, use o manche e os botões na tela.",
			UDim2.new(1, -59, 0, 150), UDim2.fromOffset(30, 107), 18)
		details.TextWrapped = true
		Gui.button(panel, if section == "Race" then "Entrar na fila ranqueada" else "Começar treino", UDim2.fromOffset(274, 53), UDim2.new(0.5, -137, 0, 286),
			function()
				closeCard()
				send(if section == "Race" then "rank" else "practice")
			end)
		return
	end
	Gui.text(panel, if section == "Workshop" then "Oficina do seleiro" else "Montarias do Conclave", UDim2.new(1, -80, 0, 51), UDim2.fromOffset(27, 9), 33, true)
	Gui.button(panel, if section == "Workshop" then "Coleção" else "Aparência", UDim2.fromOffset(93, 31), UDim2.fromOffset(13, 20),
		function() showSection(if section == "Workshop" then "Stable" else "Workshop") end)
	if section == "Workshop" then
		Gui.button(panel, "Traje", UDim2.fromOffset(67, 31), UDim2.fromOffset(437, 20), function() showSection("Outfit") end)
	end
	for i, species in Collection.order do
		local info = Collection.dragons[species]
		local button = Gui.button(panel, info.name, UDim2.fromOffset(138, 36), UDim2.fromOffset(62 + 152 * (i - 1), 64), function() send("species", species) end)
		button.TextColor3 = info.color
		button:SetAttribute("V3SpeciesChoice", species)
		if profile and profile.active == species then button.BackgroundColor3 = Color3.fromRGB(72, 69, 90) end
	end
	local targetViewport = Instance.new("ViewportFrame")
	targetViewport.Name = "DragonPreview"
	targetViewport.Size = UDim2.new(1, -42, 0, 185)
	targetViewport.Position = UDim2.fromOffset(21, 104)
	targetViewport.BackgroundColor3 = Color3.fromRGB(20, 29, 44)
	targetViewport.BackgroundTransparency = 0.12
	targetViewport.Ambient = Color3.fromRGB(151, 148, 153)
	targetViewport.LightColor = Color3.fromRGB(246, 222, 197)
	targetViewport.LightDirection = Vector3.new(-1, -1, -0.8)
	targetViewport.Parent = panel
	local stageCam = Instance.new("Camera")
	stageCam.FieldOfView = 38
	stageCam.CFrame = CFrame.lookAt(Vector3.new(25, 12, -34), Vector3.new(0, 2, 0))
	stageCam.Parent = targetViewport
	targetViewport.CurrentCamera = stageCam
	viewport = targetViewport
	local subtitle = Gui.text(panel, "", UDim2.new(1, -45, 0, 26), UDim2.fromOffset(22, 289), 15)
	subtitle.Name = "MountDetails"
	local name = Instance.new("TextBox")
	name.Name = "MountName"
	name.Size = UDim2.fromOffset(152, 35)
	name.Position = UDim2.fromOffset(26, 319)
	name.BackgroundColor3 = Color3.fromRGB(32, 41, 57)
	name.TextColor3 = Color3.fromRGB(228, 219, 204)
	name.Font = Enum.Font.GothamMedium
	name.TextSize = 15
	name.ClearTextOnFocus = false
	name.Parent = panel
	name.FocusLost:Connect(function(enter) if enter then send("name", name.Text) end end)
	for i, temperament in Collection.temperaments do
		Gui.button(panel, temperament, UDim2.fromOffset(107, 35), UDim2.fromOffset(191 + 115 * (i - 1), 319), function() send("temperament", temperament) end)
	end
	for i, item in Collection.saddles do
		local choice = Gui.button(panel, item.label .. (if item.cost > 0 then " · " .. item.cost else ""), UDim2.fromOffset(166, 28),
			UDim2.fromOffset(26 + 173 * (i - 1), 363), function() send("saddle", item.key) end)
		choice:SetAttribute("V3SaddleChoice", item.key)
		if profile and profile.looks[profile.active].saddle == item.key then choice.BackgroundColor3 = Color3.fromRGB(72, 69, 90) end
	end
	for i, item in Collection.skins do
		local choice = Gui.button(panel, item.label .. (if item.cost > 0 then " · " .. item.cost else ""), UDim2.fromOffset(166, 30),
			UDim2.fromOffset(26 + 173 * (i - 1), 400), function() send("skin", item.key) end)
		choice.TextColor3 = item.color
		choice:SetAttribute("V3SkinChoice", item.key)
	end
	if profile then
		local look = profile.looks[profile.active]
		name.Text = look.name
		subtitle.Text = Collection.dragons[profile.active].title .. "   •   " .. look.temperament .. "   •   " .. profile.tokens .. " fichas"
	end
	showMount()
end

local navSpecs = {
	{label = "Dragões", action = function() showSection("Stable") end},
	{label = "Treinar", action = function() showSection("Practice") end},
	{label = "Ranqueada", isQueue = true, action = function() if queued then send("rank") else showSection("Race") end end},
	{label = "Oficina", action = function() showSection("Workshop") end},
	{label = "Poderes", action = function() showSection("Powers") end},
	{label = "Ovos", action = function() showSection("Nursery") end},
	{label = "Asas", action = function() showSection("Wings") end},
}
for _, spec in navSpecs do
	local btn = Gui.button(navDrawer, spec.label, UDim2.fromOffset(82, 30), UDim2.fromOffset(6, 6), spec.action)
	btn.TextSize = 13
	table.insert(navButtons, btn)
	if spec.isQueue then queueButton = btn end
end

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

local function elementalStyle(species: string): (Color3, Color3, string)
	if species == "fire" then
		return Color3.fromRGB(255, 198, 86), Color3.fromRGB(224, 58, 22), "rbxasset://textures/particles/fire_main.dds"
	elseif species == "ice" then
		return Color3.fromRGB(212, 248, 255), Color3.fromRGB(84, 196, 232), "rbxasset://textures/particles/sparkles_main.dds"
	end
	return Color3.fromRGB(214, 198, 255), Color3.fromRGB(116, 152, 255), "rbxasset://textures/particles/sparkles_main.dds"
end

local function powerFX(data: any)
	local element = Collection.dragons[data.species]
	if not element then return end
	local color = element.color
	local primary, secondary, tex = elementalStyle(data.species)
	local caster = mounts[data.slot]
	local mouthFrame = if caster then caster.mouth() else nil
	local origin: Vector3 = if data.kind == "shot" and mouthFrame then mouthFrame.Position else data.from

	local effect = Instance.new("Part")
	effect.Name = "V3Ability_" .. data.kind
	effect.Anchored = true
	effect.CanCollide, effect.CanQuery, effect.CanTouch = false, false, false
	effect.Material = if data.kind == "ward" then Enum.Material.ForceField else Enum.Material.Neon
	effect.Color = primary
	effect.Shape = Enum.PartType.Ball
	effect.Size = if data.kind == "ward" then Vector3.new(13, 10, 14) else Vector3.new(1.8, 1.8, 1.8)
	effect.Position = origin
	effect.Transparency = if data.kind == "ward" then 0.52 else 0.18
	effect.Parent = scene

	local light = Instance.new("PointLight")
	light.Color, light.Brightness, light.Range = color, 2.8, 26
	light.Parent = effect

	local particles = Instance.new("ParticleEmitter")
	particles.Texture = tex
	particles.Color = ColorSequence.new(primary, secondary)
	particles.LightEmission = 0.85
	particles.Parent = effect

	if data.kind == "shot" then
		local duration = math.max(0.08, (data.to - origin).Magnitude / 285)
		particles.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 1.8), NumberSequenceKeypoint.new(1, 0.2)})
		particles.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1)})
		particles.Lifetime = NumberRange.new(0.22, 0.42)
		particles.Speed = NumberRange.new(3, 9)
		particles.SpreadAngle = Vector2.new(180, 180)
		particles.Rate = 75
		local left, right = Instance.new("Attachment"), Instance.new("Attachment")
		left.Position, right.Position = Vector3.new(0, 0.9, 0), Vector3.new(0, -0.9, 0)
		left.Parent, right.Parent = effect, effect
		local trail = Instance.new("Trail")
		trail.Color = ColorSequence.new(primary, secondary)
		trail.Attachment0, trail.Attachment1 = left, right
		trail.Lifetime, trail.LightEmission, trail.MinLength = 0.3, 1, 0.15
		trail.Parent = effect
		local flightTween = TweenService:Create(effect, TweenInfo.new(duration, Enum.EasingStyle.Linear), {Position = data.to})
		flightTween.Completed:Connect(function()
			particles.Rate = 0
			particles.Speed = NumberRange.new(14, 30)
			particles:Emit(24)
			TweenService:Create(effect, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = Vector3.new(7, 7, 7), Transparency = 1,
			}):Play()
		end)
		flightTween:Play()
		Debris:AddItem(effect, duration + 0.55)
	elseif data.kind == "ward" then
		local duration = if data.species == "ice" then 2.35 else 2.1
		particles.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0.1)})
		particles.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1)})
		particles.Lifetime = NumberRange.new(0.35, 0.65)
		particles.Speed = NumberRange.new(2, 6)
		particles.SpreadAngle = Vector2.new(180, 180)
		particles.Rate = 28
		local followConn: RBXScriptConnection?
		followConn = RunService.Heartbeat:Connect(function()
			local currentMount = mounts[data.slot]
			if not effect.Parent or not currentMount or not currentMount.model.Parent then
				if followConn then followConn:Disconnect() end
				return
			end
			effect.CFrame = currentMount.model:GetPivot()
		end)
		task.delay(math.max(0.2, duration - 0.35), function()
			particles.Rate = 0
			if effect.Parent then
				TweenService:Create(effect, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Transparency = 1}):Play()
			end
		end)
		Debris:AddItem(effect, duration + 0.1)
	elseif data.kind == "aura" then
		local duration = 0.62
		particles.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 2.2), NumberSequenceKeypoint.new(1, 0.4)})
		particles.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1)})
		particles.Lifetime = NumberRange.new(0.35, 0.65)
		particles.Speed = NumberRange.new(24, 48)
		particles.SpreadAngle = Vector2.new(180, 180)
		particles.Rate = 0
		particles:Emit(36)
		TweenService:Create(effect, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(34, 11, 34), Transparency = 1,
		}):Play()
		Debris:AddItem(effect, duration + 0.35)
	else
		local duration = 0.55
		particles.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 1.8), NumberSequenceKeypoint.new(1, 0.25)})
		particles.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.12), NumberSequenceKeypoint.new(1, 1)})
		particles.Lifetime = NumberRange.new(0.25, 0.5)
		particles.Speed = NumberRange.new(16, 32)
		particles.SpreadAngle = Vector2.new(180, 180)
		particles.Rate = 0
		particles:Emit(30)
		TweenService:Create(effect, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(11, 11, 11), Transparency = 1,
		}):Play()
		Debris:AddItem(effect, duration + 0.35)
	end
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
	table.clear(rosterBySlot)
	table.clear(streams)
	windEmitter = nil
	match, predicted, authoritative = nil, nil, nil
	driverRoot, hold, lookHold, accelerateTouch, decelerateTouch = nil, nil, nil, nil, nil
	touchDirection, gamepad = Vector2.zero, Vector2.zero
	stickKnob.Position = UDim2.fromScale(0.5, 0.5)
	if playerControls then playerControls:Enable() end
	if previousPlayerList ~= nil then
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, previousPlayerList)
		previousPlayerList = nil
	end
	hud.layer.Visible = false
	displayGate(nil)
	lobby.Visible = true
	wingFlyBtn.Visible = profile ~= nil and profile.wings ~= nil and profile.wings ~= "none"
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
		tokenLabel.Text = string.format("%d fichas", data.tokens or 0)
		wingFlyBtn.Visible = not match and data.wings ~= nil and data.wings ~= "none"
		if card and viewport then
			local look = data.looks[data.active]
			local subtitle = card:FindFirstChild("MountDetails") :: TextLabel?
			local name = card:FindFirstChild("MountName") :: TextBox?
			if subtitle then subtitle.Text = Collection.dragons[data.active].title .. "   •   " .. look.temperament .. "   •   " .. data.tokens .. " fichas" end
			if name and not name:IsFocused() then name.Text = look.name end
			showMount()
		elseif card and (currentSection == "Nursery" or currentSection == "Wings") then
			showSection(currentSection)
		end
	elseif action == "queue" then
		queued = data
		queueButton.Text = if queued then "Sair" else "Ranqueada"
		if queued then note("Inscrição confirmada. Aguardando outro piloto.") end
	elseif action == "queue_solo" then
		-- Solo in the ranked queue for 30 s: offer solo practice. Only shows
		-- when no menu card is open; the server re-offers every 30 s.
		if queued and not currentSection then
			closeCard()
			local panel = Gui.panel(screen, UDim2.fromOffset(342, 150), UDim2.fromScale(0.5, 0.5))
			panel.Name = "V3QueueSolo"
			panel.AnchorPoint = Vector2.new(0.5, 0.5)
			card = panel
			Gui.text(panel, "Ninguém entrou há 30 s.", UDim2.new(1, 0, 0, 50), UDim2.fromOffset(0, 13), 20, true)
			Gui.text(panel, "Treine sozinho ou continue na fila.", UDim2.new(1, 0, 0, 28), UDim2.fromOffset(0, 55), 15, true)
			Gui.button(panel, "Treinar agora", UDim2.fromOffset(158, 38), UDim2.fromOffset(8, 95), function() send("practice") end)
			Gui.button(panel, "Continuar esperando", UDim2.fromOffset(158, 38), UDim2.fromOffset(176, 95), function() closeCard() end)
		end
	elseif action == "station" then
		showSection(data)
	elseif action == "notice" then
		note(data)
	elseif action == "start" then
		clearRace()
		closeCard()
		match = data
		if playerControls then playerControls:Disable() end
		previousPlayerList = StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.PlayerList)
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
		queued = false
		queueButton.Text = "Ranqueada"
		lobby.Visible = false
		wingFlyBtn.Visible = false
		wingAirPanel.Visible = false
		promptPill.Visible = false
		hud.layer.Visible = true
		leavePractice.Visible = data.manual == true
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
			rosterBySlot[racer.slot] = racer
			if data.slot == racer.slot then
				predicted = Flight.begin(racer.frame, data.manual)
				driverSpecies = racer.species
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				driverRoot = if root and root:IsA("BasePart") then root else nil
				hud.setup(Collection.loadout[racer.species])
				local cam = workspace.CurrentCamera
				if cam then
					cam.CameraType = Enum.CameraType.Scriptable
					cameraSpring.Position = racer.frame.Position - racer.frame.LookVector * 29 + Vector3.new(0, 11.4, 0)
					focusSpring.Position = racer.frame.Position + Vector3.new(0, 4.2, 0)
				end
			else
				streams[racer.slot] = Stream.newTrack(Stream.SOURCE_PLAYER, nil, 235)
			end
			task.spawn(function()
				local actor = Models.create(scene, racer.species, racer.look.saddle, racer.look.temperament, racer.look.skin)
				if not actor then
					if racer.slot == data.slot and match == data then note("O modelo com rig não carregou neste cliente.") end
					return
				end
				if match ~= data then actor.model:Destroy(); return end
				actor.model.Name = "V3Mount_" .. racer.slot
				actor.pose(racer.frame, "Idle", 0.07)
				mounts[racer.slot] = actor
				wakes[racer.slot] = wake(actor.model, Collection.dragons[racer.species].color)
				if racer.slot == data.slot then
					local anchor = actor.model:FindFirstChild("ConclaveSaddle") or actor.model:FindFirstChildWhichIsA("MeshPart", true)
					if anchor and anchor:IsA("BasePart") then
						local streak = Instance.new("ParticleEmitter")
						streak.Texture = "rbxasset://textures/particles/sparkles_main.dds"
						streak.Color = ColorSequence.new(Color3.fromRGB(235, 245, 255))
						streak.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1)})
						streak.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0.05)})
						streak.Lifetime = NumberRange.new(0.22, 0.38)
						streak.Speed = NumberRange.new(18, 34)
						streak.EmissionDirection = Enum.NormalId.Back
						streak.SpreadAngle = Vector2.new(14, 14)
						streak.Rate = 28
						streak.Enabled = false
						streak.Parent = anchor
						windEmitter = streak
					end
				end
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
		againButton = Gui.button(panel, "Correr de novo", UDim2.fromOffset(158, 38), UDim2.fromOffset(8, 195), function() send("vote", "again") end)
		hubButton = Gui.button(panel, "Voltar ao santuário", UDim2.fromOffset(158, 38), UDim2.fromOffset(176, 195), function() send("vote", "hub") end)
	elseif action == "vote" then
		-- Live vote tally on the result card (solo shows the idle labels).
		if againButton then againButton.Text = RaceFlow.voteLabel("Correr de novo", "De novo", data.again, data.humans) end
		if hubButton then hubButton.Text = RaceFlow.voteLabel("Voltar ao santuário", "Santuário", data.hub, data.humans) end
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

local wingFlying = false
local wingVel: LinearVelocity? = nil
local wingAlign: AlignOrientation? = nil
local wingAttach: Attachment? = nil
local wingUpHold: InputObject? = nil
local wingDownHold: InputObject? = nil
local flyPitch, flyBank, flyLastYaw = 0, 0, 0
local lastWingNetAt = 0
local lastWingNetAnim = ""

local function sendWingState(anim: string, spd: number, force: boolean?)
	local now = os.clock()
	if not force and anim == lastWingNetAnim and now - lastWingNetAt < 0.14 then return end
	lastWingNetAt, lastWingNetAnim = now, anim
	send("wing_state", {anim = anim, speed = spd})
end

local function stopWingFlight()
	local wasFlying = wingFlying
	wingFlying = false
	wingUpHold, wingDownHold = nil, nil
	wingFlyBtn.Text = "Decolar"
	wingAirPanel.Visible = false
	if wingVel then wingVel:Destroy(); wingVel = nil end
	if wingAlign then wingAlign:Destroy(); wingAlign = nil end
	if wingAttach then wingAttach:Destroy(); wingAttach = nil end
	local human = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if human and human:GetState() == Enum.HumanoidStateType.Physics then
		human:ChangeState(Enum.HumanoidStateType.Freefall)
	end
	if wasFlying then
		sendWingState("rest", 0, true)
	end
end

local function toggleWingFlight()
	if match or player:GetAttribute("V3InTransit") == true or not profile or not profile.wings or profile.wings == "none" then
		stopWingFlight()
		return
	end
	if wingFlying then
		stopWingFlight()
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local human = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not human or human.Health <= 0 then return end
	if human.SeatPart then human.Sit = false end
	wingFlying = true
	flyPitch, flyBank = math.rad(-22), 0
	flyLastYaw = math.atan2(-root.CFrame.LookVector.X, -root.CFrame.LookVector.Z)
	wingFlyBtn.Text = "Pousar"
	wingAirPanel.Visible = true
	local att = Instance.new("Attachment")
	att.Name = "ConclaveWingFlightAtt"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.MaxForce = 65000
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VectorVelocity = Vector3.new(0, 18, 0)
	lv.Parent = root
	local ao = Instance.new("AlignOrientation")
	ao.Attachment0 = att
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.MaxTorque = 48000
	ao.Responsiveness = 14
	ao.CFrame = root.CFrame
	ao.Parent = root
	wingAttach, wingVel, wingAlign = att, lv, ao
	human:ChangeState(Enum.HumanoidStateType.Physics)
	sendWingState("climb", 0.5, true)
end

wingFlyBtn.Activated:Connect(toggleWingFlight)
wingUpBtn.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then wingUpHold = input end
end)
wingDownBtn.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then wingDownHold = input end
end)
player.CharacterRemoving:Connect(stopWingFlight)
player.CharacterAdded:Connect(function(character)
	stopWingFlight()
	local h = character:WaitForChild("Humanoid", 8)
	if h and h:IsA("Humanoid") then h.Died:Connect(stopWingFlight) end
end)
if player.Character then
	local h = player.Character:FindFirstChildOfClass("Humanoid")
	if h then h.Died:Connect(stopWingFlight) end
end

local keys = {[Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.ButtonX] = 1, [Enum.KeyCode.ButtonY] = 2, [Enum.KeyCode.ButtonB] = 3}
UserInput.InputBegan:Connect(function(input, handled)
	if handled then return end
	if not match then
		if input.KeyCode == Enum.KeyCode.F and not UserInput:GetFocusedTextBox() and profile and profile.wings and profile.wings ~= "none" then
			toggleWingFlight()
		end
		return
	end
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
local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
end
accelerate.InputBegan:Connect(function(input) if match and isPress(input) then accelerateTouch = input end end)
slow.InputBegan:Connect(function(input) if match and isPress(input) then decelerateTouch = input end end)
local function updateStick(at: Vector2)
	local size = stick.AbsoluteSize
	local center = stick.AbsolutePosition + size * 0.5
	local raw = (at - center) / (size.X * 0.36)
	local travel = math.min(1, raw.Magnitude)
	touchDirection = if travel > 0.14 then raw.Unit * ((travel - 0.14) / 0.86) else Vector2.zero
	local shown = touchDirection * (size.X * 0.30)
	stickKnob.Position = UDim2.new(0.5, shown.X, 0.5, shown.Y)
end
stick.InputBegan:Connect(function(input)
	if not match or hold or input.UserInputType ~= Enum.UserInputType.Touch then return end
	hold = input
	updateStick(Vector2.new(input.Position.X, input.Position.Y))
end)
UserInput.TouchStarted:Connect(function(input, handled)
	if not match or handled then return end
	local camera = workspace.CurrentCamera
	if not camera then return end
	if input.Position.X > camera.ViewportSize.X * 0.48 and not lookHold then
		lookHold, lookLast = input, Vector2.new(input.Position.X, input.Position.Y)
	end
end)
UserInput.TouchMoved:Connect(function(input)
	local at = Vector2.new(input.Position.X, input.Position.Y)
	if input == hold then updateStick(at) end
	if input == lookHold then lookOrbit += (at - lookLast) * 0.003; lookLast = at end
end)
UserInput.InputEnded:Connect(function(input)
	if input == hold then
		hold, touchDirection = nil, Vector2.zero
		stickKnob.Position = UDim2.fromScale(0.5, 0.5)
	end
	if input == lookHold then lookHold = nil end
	if input == accelerateTouch then accelerateTouch = nil end
	if input == decelerateTouch then decelerateTouch = nil end
	if input == wingUpHold then wingUpHold = nil end
	if input == wingDownHold then wingDownHold = nil end
end)
UserInput.WindowFocusReleased:Connect(function()
	hold, lookHold, accelerateTouch, decelerateTouch, wingUpHold, wingDownHold = nil, nil, nil, nil, nil, nil
	touchDirection, gamepad = Vector2.zero, Vector2.zero
	stickKnob.Position = UDim2.fromScale(0.5, 0.5)
end)

local function key(keyCode: Enum.KeyCode): number
	return if UserInput:IsKeyDown(keyCode) and not UserInput:GetFocusedTextBox() then 1 else 0
end

local lastLayout = Vector2.zero
local lastLobbyLayout = Vector2.zero
RunService:BindToRenderStep("VendavalV3FlightView", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local available = screen.AbsoluteSize
	if available ~= lastLobbyLayout and available.X > 0 then
		lastLobbyLayout = available
		local compact = UserInput.TouchEnabled or available.X < 760
		lobbyScale.Scale = if compact then math.clamp((available.X - 18) / 360, 0.78, 1) else math.clamp((available.X - 30) / 720, 0.75, 1)
		if compact then
			local cols = 2
			local rows = math.ceil(#navButtons / cols)
			navDrawer.Size = UDim2.fromOffset(224, rows * 38 + 10)
			for idx, btn in navButtons do
				local c = (idx - 1) % cols
				local r = math.floor((idx - 1) / cols)
				btn.Size = UDim2.fromOffset(102, 32)
				btn.Position = UDim2.fromOffset(8 + c * 106, 6 + r * 38)
			end
		else
			local w = #navButtons * 84 + 10
			navDrawer.Size = UDim2.fromOffset(w, 42)
			for idx, btn in navButtons do
				btn.Size = UDim2.fromOffset(78, 30)
				btn.Position = UDim2.fromOffset(7 + (idx - 1) * 84, 6)
			end
		end
		promptPill.Position = UDim2.new(0.5, 0, 1, if UserInput.TouchEnabled then -74 else -18)
		wingFlyBtn.Position = UDim2.new(1, -16, 1, if UserInput.TouchEnabled then -122 else -20)
		wingAirPanel.Position = UDim2.new(1, -16, 1, if UserInput.TouchEnabled then -162 else -60)
	end
	if promptHoldStart and activePrompt and activePrompt.HoldDuration > 0 then
		local frac = math.clamp((os.clock() - promptHoldStart) / activePrompt.HoldDuration, 0, 1)
		promptBar.Size = UDim2.fromScale(frac, 1)
	end
	-- Free personal wing-flight controller in Sanctuary (replicated to all clients via V3WingAnim/V3WingSpeed)
	if not match then
		local char = player.Character
		if wingFlying then
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local human = char and char:FindFirstChildOfClass("Humanoid")
			local cam = workspace.CurrentCamera
			if not root or not root:IsA("BasePart") or not human or human.Health <= 0 or not wingVel or not wingAlign or not cam then
				stopWingFlight()
			else
				local lvl = math.clamp(if profile and profile.wingLevel then profile.wingLevel else 1, 1, #Collection.wingUpgrades)
				local tune = Collection.wingUpgrades[lvl]
				local flatLook = Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z)
				if flatLook.Magnitude < 0.05 then flatLook = Vector3.zAxis else flatLook = flatLook.Unit end
				local moveDir = human.MoveDirection
				local upKey = wingUpHold ~= nil or (UserInput:IsKeyDown(Enum.KeyCode.Space) and not UserInput:GetFocusedTextBox())
				local downKey = wingDownHold ~= nil or ((UserInput:IsKeyDown(Enum.KeyCode.LeftShift) or UserInput:IsKeyDown(Enum.KeyCode.LeftControl)) and not UserInput:GetFocusedTextBox())
				local vertInput = (if upKey then 1 else 0) - (if downKey then 1 else 0)
				local horizSpeed = if vertInput < 0 then tune.dive else tune.speed
				local vertVel = if vertInput > 0 then tune.climb elseif vertInput < 0 then -tune.dive * 0.68 else -tune.glideSink
				local vel = moveDir * horizSpeed + Vector3.new(0, vertVel, 0)
				local away = root.Position - Vector3.new(0, 82, 188)
				if away.Magnitude > 480 then vel += -away.Unit * 28 end
				wingVel.VectorVelocity = wingVel.VectorVelocity:Lerp(vel, 1 - math.exp(-dt * 9))
				local faceDir = if moveDir.Magnitude > 0.1 then moveDir.Unit else flatLook
				local targetYaw = math.atan2(-faceDir.X, -faceDir.Z)
				local dYaw = (targetYaw - flyLastYaw + math.pi) % (2 * math.pi) - math.pi
				flyLastYaw = targetYaw
				local targetBank = math.clamp(-dYaw / math.max(dt, 1 / 60) * 0.28, -0.46, 0.46)
				flyBank += (targetBank - flyBank) * (1 - math.exp(-dt * 8))
				local targetPitch = if vertInput > 0 then math.rad(-24)
					elseif vertInput < 0 then math.rad(-68)
					elseif moveDir.Magnitude > 0.1 then math.rad(-48)
					else math.rad(-14)
				flyPitch += (targetPitch - flyPitch) * (1 - math.exp(-dt * 7))
				wingAlign.CFrame = CFrame.lookAt(Vector3.zero, faceDir) * CFrame.Angles(flyPitch, 0, flyBank)
				local animName = if vertInput > 0 then "climb"
					elseif vertInput < 0 then "dive"
					elseif moveDir.Magnitude > 0.1 then "glide"
					else "climb"
				local speedFrac = math.clamp(wingVel.VectorVelocity.Magnitude / tune.dive, 0, 1)
				sendWingState(animName, speedFrac, false)
				if vertInput < 0 then
					local floorHit = workspace:Raycast(root.Position, Vector3.new(0, -3.6, 0), cameraCollision)
					if floorHit then
						sendWingState("land", 0.2, true)
						stopWingFlight()
					end
				end
			end
		elseif profile and profile.wings and profile.wings ~= "none" and lastWingNetAnim ~= "rest" then
			sendWingState("rest", 0, true)
		end
	elseif wingFlying then
		stopWingFlight()
	end
	if previewWing then
		previewClock += dt
		local pCF = CFrame.Angles(0, previewClock * 0.65, 0)
		previewWing.pose("glide", previewClock * 2.2, 0.35, pCF)
	end
	if previewDragon then
		previewClock += dt
		previewAt = CFrame.Angles(0, previewClock * 0.39, 0)
		previewDragon.pose(previewAt, "ShowIdle", dt)
	end
	local active, camera = match, workspace.CurrentCamera
	if not active or not camera or not predicted then return end
	if camera.CameraType ~= Enum.CameraType.Scriptable then camera.CameraType = Enum.CameraType.Scriptable end
	local now = workspace:GetServerTimeNow()
	local timeToStart = active.start - now
	local state = predicted
	if timeToStart > 0 then
		hud.signal.Text = tostring(math.ceil(timeToStart))
	elseif state.mode == "Ready" then
		hud.signal.Text = if UserInput.TouchEnabled then "Segure Acelerar para decolar" else "Segure R ou RT para decolar"
	elseif state.clock < 1.1 then
		hud.signal.Text = "VOEM"
	elseif state.mode ~= "Landing" then
		hud.signal.Text = ""
	end
	if state.manual and state.position.Magnitude > 1100 and now - lastBoundaryHint > 6 then
		lastBoundaryHint = now
		note("Você se afastou do circuito — vire para retornar aos portais")
	end
	local turn = key(Enum.KeyCode.D) - key(Enum.KeyCode.A) + touchDirection.X + gamepad.X
	local pitch = key(Enum.KeyCode.W) - key(Enum.KeyCode.S) - touchDirection.Y + gamepad.Y
	local glide = glideTouch or key(Enum.KeyCode.LeftShift) > 0 or UserInput:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonL1)
	local brake = brakeTouch or key(Enum.KeyCode.LeftControl) > 0
	local throttle = math.max(if accelerateTouch then 1 else 0, key(Enum.KeyCode.R),
		if UserInput:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonR2) then 1 else 0)
		- math.max(if decelerateTouch then 1 else 0, key(Enum.KeyCode.F),
			if UserInput:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonL2) then 1 else 0)
	latestInput = Flight.input(turn, pitch, glide, brake, throttle)
	if timeToStart <= 0 then
		if not takeoffHeard and state.mode ~= "Ready" then
			takeoffHeard = true
			Audio.pulse("launch", 0.34)
			Audio.pulse("roar", 0.32)
		end
		lastSent += dt
		if lastSent >= 1 / 30 then
			lastSent %= 1 / 30
			sequence += 1
			inputs:FireServer(active.id, sequence, turn, pitch, glide, brake, throttle)
		end
		stepLag = math.min(stepLag + dt, 0.10)
		while stepLag >= Flight.stepTime do
			stepLag -= Flight.stepTime
			Flight.step(state, latestInput, gates, sweep, touchdown)
		end
	end
	renderOffset *= 1 - Flight.alpha(6, dt)
	local visualFrame = Flight.frame(state) + renderOffset
	local airborne = state.mode ~= "Ready" and state.mode ~= "Idle"
	local actor = mounts[active.slot]
	local animState = if timeToStart > 0 then "Idle" elseif authoritative then mode else Flight.animation(state, latestInput)
	if actor then actor.pose(visualFrame, animState, dt) end
	local root = driverRoot
	if root and root.Anchored and root.Parent == player.Character then
		local seatCF = if actor then actor.saddle() else Collection.riderFrame(driverSpecies, visualFrame, airborne)
		root.CFrame = seatCF * CFrame.new(0, 1.45, 0.05)
	end
	for slot, track in streams do
		local frame = Stream.sample(track, now - 0.115)
		local other = mounts[slot]
		local info = rosterBySlot[slot]
		if frame and other then
			local anim = "Idle"
			if timeToStart <= 0 then
				if frame.LookVector.Y < -0.22 then anim = "Dive"
				elseif frame.RightVector.Y > 0.18 then anim = "TurnLeft"
				elseif frame.RightVector.Y < -0.18 then anim = "TurnRight"
				else anim = "Cruise" end
			end
			other.pose(frame, anim, dt)
			if info then
				local rivalPlayer = Players:GetPlayerByUserId(info.userId)
				local rivalRoot = rivalPlayer and rivalPlayer.Character and rivalPlayer.Character:FindFirstChild("HumanoidRootPart")
				if rivalRoot and rivalRoot:IsA("BasePart") and rivalRoot.Anchored then
					rivalRoot.CFrame = other.saddle() * CFrame.new(0, 1.45, 0.05)
				end
			end
		end
	end
	lookOrbit *= 1 - Flight.alpha(if lookHold or UserInput:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then 0.2 else 2.2, dt)
	local yaw = state.yaw + math.clamp(lookOrbit.X, -0.8, 0.8)
	local follow = CFrame.Angles(0, yaw, 0).LookVector
	local height = 11.4 + math.clamp(lookOrbit.Y * 9, -5, 8)
	local focus = visualFrame.Position + follow * 6 + Vector3.new(0, 4.2, 0)
	local cameraTarget = visualFrame.Position - follow * (29 + state.speed * 0.044) + Vector3.new(0, height, 0)
	local cameraLine = cameraTarget - focus
	local barrier = workspace:Spherecast(focus, 0.85, cameraLine, cameraCollision)
	if barrier then
		local clamped = focus + cameraLine.Unit * math.max(2.5, barrier.Distance - 0.6)
		cameraSpring.Target = clamped
		if (cameraSpring.Position - focus).Magnitude > (clamped - focus).Magnitude then
			cameraSpring.Position = clamped
		end
	else
		cameraSpring.Target = cameraTarget
	end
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
	if timeToStart <= 0 and state.mode ~= "Ready" and mode ~= "Glide" and mode ~= "Landing" and now >= flapAt then
		Audio.pulse("wings", 0.22, if boosting then 1.2 else 0.93)
		flapAt = now + (if boosting then 0.58 else 0.86)
	end
	local windRate = Boost.windRate(Boost.speedFrac(state.speed), boosting)
	local vortex = Air.vortexRate(state.speed, math.abs(state.bank), math.abs(state.bank) > 0.46, false, 1)
	for _, trail in wakes[active.slot] or {} do
		trail.Enabled = boosting or windRate > 0 or vortex > 6
		trail.Lifetime = if boosting then 0.34 else 0.21
	end
	if windEmitter then
		windEmitter.Enabled = airborne and (boosting or state.speed > 95)
	end
	if lastLayout ~= camera.ViewportSize then
		lastLayout = camera.ViewportSize
		hud.layout(lastLayout, UserInput.TouchEnabled)
		local tight = lastLayout.X < 455
		stick.Size = UDim2.fromOffset(if tight then 76 else 106, if tight then 76 else 106)
		stickCaption.Visible = not tight
		touchPanel.Position = UDim2.new(1, -16, 1, if tight then -86 else -105)
	end
	hud.progress(authoritative or state, serverRank, field, cooldown, now)
end)

send("profile")
