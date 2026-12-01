--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local SocialService = game:GetService("SocialService")
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")
local shared = ReplicatedStorage:WaitForChild("VendavalShared")
local Catalog = require(shared.Catalog)
local Dragon = require(shared.Dragon)
local VendorVisuals = require(shared.VendorVisuals)
local Spring = require(shared.Spring)
local runtime = ReplicatedStorage:WaitForChild("VendavalRuntime")
local command = runtime:WaitForChild("Command") :: RemoteEvent
local movement = runtime:WaitForChild("Movement") :: RemoteEvent
local updates = runtime:WaitForChild("Updates") :: RemoteEvent
local player = Players.LocalPlayer
local mounts = workspace:WaitForChild("VendavalMounts")

local ink = Color3.fromRGB(239, 243, 252)
local muted = Color3.fromRGB(176, 191, 222)
local ocean = Color3.fromRGB(20, 30, 51)
local paneColor = Color3.fromRGB(27, 40, 64)
local blue = Color3.fromRGB(65, 92, 153)
local accent = Color3.fromRGB(154, 239, 220)
local gold = Color3.fromRGB(249, 201, 143)

local gui = Instance.new("ScreenGui")
gui.Name = "Dragões do Vendaval"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local function rounded(object: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = object
end

local function frame(parent: Instance, size: UDim2, color: Color3, radius: number): Frame
	local panel = Instance.new("Frame")
	panel.Size = size
	panel.BackgroundColor3 = color
	panel.BorderSizePixel = 0
	panel.Parent = parent
	rounded(panel, radius)
	return panel
end

local function label(parent: Instance, text: string, size: number, color: Color3, bold: boolean?): TextLabel
	local value = Instance.new("TextLabel")
	value.BackgroundTransparency = 1
	value.Size = UDim2.new(1, 0, 0, size + 12)
	value.Text = text
	value.TextColor3 = color
	value.Font = if bold then Enum.Font.GothamBold else Enum.Font.GothamMedium
	value.TextSize = size
	value.TextXAlignment = Enum.TextXAlignment.Left
	value.TextWrapped = true
	value.Parent = parent
	return value
end

local function button(parent: Instance, text: string, callback: () -> (), primary: boolean?): TextButton
	local value = Instance.new("TextButton")
	value.Size = UDim2.new(1, 0, 0, 43)
	value.Text = text
	value.TextColor3 = if primary then ocean else ink
	value.BackgroundColor3 = if primary then accent else blue
	value.BorderSizePixel = 0
	value.Font = Enum.Font.GothamBold
	value.TextSize = 14
	value.TextWrapped = true
	rounded(value, 9)
	value.Parent = parent
	value.Activated:Connect(callback)
	return value
end

local hangar = frame(gui, UDim2.fromScale(0.94, 0.90), ocean, 16)
hangar.AnchorPoint = Vector2.new(0.5, 0.5)
hangar.Position = UDim2.fromScale(0.5, 0.5)
local limit = Instance.new("UISizeConstraint")
limit.MaxSize = Vector2.new(870, 660)
limit.Parent = hangar
local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(77, 106, 157)
stroke.Parent = hangar
local title = label(hangar, "DRAGÕES DO VENDAVAL", 23, ink, true)
title.Position = UDim2.fromOffset(16, 11)
title.Size = UDim2.new(1, -30, 0, 32)
local stats = label(hangar, "Carregando seu estábulo…", 13, muted)
stats.Position = UDim2.fromOffset(16, 44)
stats.Size = UDim2.new(1, -32, 0, 34)

local viewPanel = frame(hangar, UDim2.new(0.42, -14, 1, -130), paneColor, 12)
viewPanel.Position = UDim2.fromOffset(14, 83)
local viewport = Instance.new("ViewportFrame")
viewport.BackgroundTransparency = 1
viewport.Size = UDim2.new(1, 0, 1, -48)
viewport.Ambient = Color3.fromRGB(171, 183, 221)
viewport.LightColor = Color3.fromRGB(244, 226, 211)
viewport.LightDirection = Vector3.new(-0.75, -1, -0.66)
viewport.Parent = viewPanel
local camera = Instance.new("Camera")
camera.FieldOfView = 38
camera.Parent = viewport
viewport.CurrentCamera = camera
local function framePreview()
	local dimension = viewport.AbsoluteSize
	local ratio = if dimension.Y > 0 then math.max(0.35, dimension.X / dimension.Y) else 1
	local half = math.rad(camera.FieldOfView) / 2
	local distance = 13.2 / math.sin(math.min(half, math.atan(math.tan(half) * ratio)))
	local target = Vector3.new(0, 0.2, 0)
	camera.CFrame = CFrame.lookAt(target + Vector3.new(12, 6, -18).Unit * math.clamp(distance, 24, 76), target)
end
framePreview()
viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(framePreview)
local world = Instance.new("WorldModel")
world.Parent = viewport
local dragonTitle = label(viewPanel, "", 17, ink, true)
dragonTitle.AnchorPoint = Vector2.new(0, 1)
dragonTitle.Position = UDim2.new(0, 11, 1, -23)
dragonTitle.Size = UDim2.new(1, -22, 0, 24)
local dragonHint = label(viewPanel, "", 11, accent)
dragonHint.AnchorPoint = Vector2.new(0, 1)
dragonHint.Position = UDim2.new(0, 11, 1, -4)
dragonHint.Size = UDim2.new(1, -22, 0, 19)

local content = Instance.new("ScrollingFrame")
content.Size = UDim2.new(0.58, -24, 1, -130)
content.Position = UDim2.new(0.42, 9, 0, 83)
content.BackgroundTransparency = 1
content.BorderSizePixel = 0
content.ScrollBarThickness = 4
content.ScrollBarImageColor3 = muted
content.ScrollingDirection = Enum.ScrollingDirection.Y
content.AutomaticCanvasSize = Enum.AutomaticSize.Y
content.CanvasSize = UDim2.new()
content.Parent = hangar
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = content
local pad = Instance.new("UIPadding")
pad.PaddingRight = UDim.new(0, 7)
pad.PaddingBottom = UDim.new(0, 8)
pad.Parent = content

local message = label(hangar, "Corra por portais, domine as rotas e personalize sua montaria.", 12, accent)
message.AnchorPoint = Vector2.new(0, 1)
message.Position = UDim2.new(0, 16, 1, -9)
message.Size = UDim2.new(1, -32, 0, 31)

local raceHud = frame(gui, UDim2.new(0.9, 0, 0, 101), ocean, 12)
raceHud.AnchorPoint = Vector2.new(0.5, 0)
raceHud.Position = UDim2.new(0.5, 0, 0, 12)
raceHud.Visible = false
local hudSize = Instance.new("UISizeConstraint")
hudSize.MaxSize = Vector2.new(610, 101)
hudSize.Parent = raceHud
local raceTitle = label(raceHud, "TREINO", 16, accent, true)
raceTitle.Position = UDim2.fromOffset(13, 6)
local timing = label(raceHud, "0,00 s", 19, ink, true)
timing.Position = UDim2.fromOffset(13, 28)
local tip = label(raceHud, "", 12, muted)
tip.Position = UDim2.fromOffset(13, 65)
tip.Size = UDim2.new(1, -25, 0, 27)
local exit = button(gui, "Sair da prova", function() command:FireServer("leave") end)
exit.Visible = false
exit.Size = UDim2.fromOffset(125, 37)
exit.AnchorPoint = Vector2.new(0.5, 1)
exit.Position = UDim2.new(0.5, 0, 1, -15)

local state: any = nil
local queue = {count = 0, busy = false, begins = nil :: number?}
local results: any = nil
local tab = "Corrida"
local selectedSlot = "skill"
local selectedItem: Catalog.Item? = nil
local preview: Dragon.Rig? = nil
local previewChange = 0
local cameraSpring = Spring.new(Vector3.zero)
cameraSpring.Speed = 15
cameraSpring.Damper = 0.96
local looking = Spring.new(Vector3.zero)
looking.Speed = 16
looking.Damper = 1
local race: any = nil
local lastSend = 0
local pressed = {} :: {[string]: boolean}
local requested = false
local queueLabel: TextLabel? = nil
local visibleGate = 0
local portalParts = {} :: {[number]: {BasePart}}
local course = workspace:WaitForChild("FactoryScene")
for _, part in course:GetDescendants() do
	if part:IsA("BasePart") then
		local number = tonumber(string.match(part.Name, "^Gate(%d%d)"))
		if number then
			local group = portalParts[number] or {}
			table.insert(group, part)
			portalParts[number] = group
		end
	end
end
local function highlightGate(index: number)
	if index == visibleGate then return end
	visibleGate = index
	for number, parts in portalParts do
		local opacity = if index == 0 or number == index then 0 elseif number == index + 1 then 0.48 else 1
		for _, part in parts do part.LocalTransparencyModifier = opacity end
	end
end
local order = 0
local paletteTabs = {"skill", "power", "skin", "horns", "wings", "tail", "trail", "kit"}
local slotTitles = {skill = "Habilidades", power = "Poderes", skin = "Escamas", horns = "Chifres", wings = "Asas", tail = "Caudas", trail = "Rastros", kit = "Kits"}

local function timeText(ms: number?): string
	return if ms then string.format("%.2f s", ms / 1000) else "—"
end

local function populate(object: GuiObject)
	order += 1
	object.LayoutOrder = order
end

local function row(): Frame
	local value = Instance.new("Frame")
	value.BackgroundTransparency = 1
	value.Size = UDim2.new(1, 0, 0, 39)
	value.Parent = content
	local items = Instance.new("UIListLayout")
	items.FillDirection = Enum.FillDirection.Horizontal
	items.Padding = UDim.new(0, 5)
	items.SortOrder = Enum.SortOrder.LayoutOrder
	items.HorizontalFlex = Enum.UIFlexAlignment.Fill
	items.Parent = value
	populate(value)
	return value
end

local function small(parent: Instance, text: string, action: () -> (), active: boolean?): TextButton
	local choice = button(parent, text, action, active)
	choice.Size = UDim2.fromOffset(28, 39)
	choice.TextSize = 11
	return choice
end

local function paragraph(copy: string, emphasized: boolean?, height: number?): TextLabel
	local value = label(content, copy, if emphasized then 16 else 13, if emphasized then ink else muted, emphasized)
	value.Size = UDim2.new(1, 0, 0, height or (if emphasized then 32 else 45))
	populate(value)
	return value
end

local function wide(copy: string, action: () -> (), primary: boolean?): TextButton
	local value = button(content, copy, action, primary)
	populate(value)
	return value
end

local function showDragon()
	previewChange += 1
	local version = previewChange
	if preview then preview.model:Destroy(); preview = nil end
	if not state or not state.dragons[state.active] then return end
	local dragon = table.clone(state.dragons[state.active])
	dragon.slots = table.clone(dragon.slots)
	for slot, id in dragon.slots do
		if not state.owned[id] then dragon.slots[slot] = Catalog.defaults[slot] end
	end
	local item = selectedItem
	if item then
		if item.grants then
			for _, id in item.grants do dragon.slots[Catalog.byId[id].slot] = id end
		else dragon.slots[item.slot] = item.id end
	end
	local style = state.active
	preview = Dragon.create(world, "Preview", style, dragon, true)
	task.spawn(function()
		local licensed = VendorVisuals.dragon(world, "PreviewLicensed", style, dragon)
		if not licensed then return end
		if previewChange ~= version then licensed.model:Destroy(); return end
		if preview then preview.model:Destroy() end
		preview = licensed
		licensed.pose(CFrame.identity, os.clock(), 0, false)
	end)
	dragonTitle.Text = dragon.name
	local styleLabel = state.active
	for _, style in Catalog.styles do if style.id == state.active then styleLabel = style.label; break end end
	local temperament = dragon.personality
	for _, personality in Catalog.personalities do if personality.id == dragon.personality then temperament = personality.label; break end end
	dragonHint.Text = if item then "Prévia · " .. item.label else styleLabel .. " · " .. temperament
end

local draw: () -> ()
draw = function()
	for _, child in content:GetChildren() do if child:IsA("GuiObject") then child:Destroy() end end
	order = 0
	queueLabel = nil
	if not state then showDragon(); return end
	local active = state.dragons[state.active]
	stats.Text = ("Fichas %d   ·   Rating %d   ·   Melhor %s"):format(state.tokens, state.rating, timeText(if state.best > 0 then state.best else nil))
	local tabs = row()
	for _, category in {"Corrida", "Estábulo", "Coleção"} do
		small(tabs, category, function()
			tab = category
			selectedItem = nil
			content.CanvasPosition = Vector2.zero
			draw()
		end, tab == category)
	end
	if tab == "Corrida" then
		paragraph("As Ilhas do Vendaval", true)
		paragraph("Verde: rota central. Violeta: corrente alta. Âmbar: rasante com impulso.", false, 43)
		wide("Treinar agora", function() command:FireServer("practice") end)
		wide(if state.queued then "Sair da fila" else "Entrar na ranqueada", function() command:FireServer("rank") end, true)
		queueLabel = paragraph("", false, 34)
		paragraph("Teclado: A/D para virar, W para subir, S para mergulhar, Espaço para o poder. No celular, use os botões de voo.", false, 70)
		if not RunService:IsStudio() then
			wide("Convidar amigos", function()
				local ok, allowed = pcall(function() return SocialService:CanSendGameInviteAsync(player) end)
				if ok and allowed then
					pcall(function() SocialService:PromptGameInvite(player) end)
				else message.Text = "Convites indisponíveis nesta sessão." end
			end)
		end
		if results then
			paragraph(if results.place then ("Resultado · #%d (%+d de rating)"):format(results.place, results.rating) else "Resultado da ranqueada", true)
			for _, entry in results.board or {} do
				paragraph(("%s · %s / %s · %s"):format(if entry.place then "#" .. entry.place else "DNF", entry.pilot, entry.dragon, timeText(entry.time)), false, 39)
			end
		end
	elseif tab == "Estábulo" then
		paragraph("Estilo do dragão", true)
		local styleRow = row()
		for _, style in Catalog.styles do small(styleRow, style.label, function() command:FireServer("style", style.id) end, state.active == style.id) end
		paragraph("Nome", true)
		local input = Instance.new("TextBox")
		input.Size = UDim2.new(1, 0, 0, 40)
		input.BackgroundColor3 = paneColor
		input.TextColor3 = ink
		input.Font = Enum.Font.GothamMedium
		input.TextSize = 15
		input.Text = active.name
		input.ClearTextOnFocus = false
		input.Parent = content
		rounded(input, 8)
		populate(input)
		wide("Salvar nome", function() command:FireServer("name", string.sub(input.Text, 1, 80)) end)
		local presets = row()
		for _, name in {"Faísca", "Trovão", "Nimbo", "Pimenta"} do small(presets, name, function() command:FireServer("name", name) end, active.name == name) end
		paragraph("Personalidade", true)
		local personalities = row()
		for _, option in Catalog.personalities do small(personalities, option.label, function() command:FireServer("personality", option.id) end, active.personality == option.id) end
		for _, field in {"primary", "accent"} do
			paragraph(if field == "primary" then "Cor das escamas" else "Cor das asas e detalhes", true)
			for index = 1, #Catalog.colors, 4 do
				local colors = row()
				for i = index, math.min(index + 3, #Catalog.colors) do
					local tint = Catalog.colors[i]
					small(colors, tint.label, function() command:FireServer(field, tint.id) end, active[field] == tint.id)
				end
			end
		end
	else
		for index = 1, #paletteTabs, 4 do
			local options = row()
			for i = index, math.min(index + 3, #paletteTabs) do
				local slot = paletteTabs[i]
				small(options, slotTitles[slot], function()
					selectedSlot = slot
					selectedItem = nil
					draw()
				end, selectedSlot == slot)
			end
		end
		if selectedItem then
			local item = selectedItem
			paragraph(item.label, true)
			paragraph(item.detail, false, 53)
			if item.slot == "skill" or item.slot == "power" then
				wide("Experimentar no treino", function() command:FireServer("practice", item.id) end)
			end
			if state.owned[item.id] then
				if item.slot ~= "kit" then
					wide(if active.slots[item.slot] == item.id then "Equipado" else "Equipar dragão", function()
						command:FireServer("equip", item.id)
					end, true)
				else paragraph("Todas as peças do kit estão liberadas.", false, 30) end
			else
				if item.cost > 0 then wide(("Liberar por %d fichas"):format(item.cost), function() command:FireServer("unlock", item.id) end, state.tokens >= item.cost) end
				local passId = state.passIds[item.id]
				if passId then
					local cost = paragraph("Consultando preço no Roblox…", false, 29)
					task.spawn(function()
						local ok, info = pcall(function() return MarketplaceService:GetProductInfoAsync(passId, Enum.InfoType.GamePass) end)
						if not cost.Parent or selectedItem ~= item or tab ~= "Coleção" or state.owned[item.id] then return end
						if ok and info.IsForSale and type(info.PriceInRobux) == "number" and info.PriceInRobux > 0 then
							cost.Text = ("Pass permanente · %d Robux"):format(info.PriceInRobux)
							local purchase = wide(("Comprar por %d Robux"):format(info.PriceInRobux), function()
								local prompted = pcall(function() MarketplaceService:PromptGamePassPurchase(player, passId) end)
								if not prompted then message.Text = "A compra está indisponível agora." end
							end)
							purchase.LayoutOrder = cost.LayoutOrder + 1
						else cost.Text = "Venda em Robux indisponível neste momento." end
					end)
				end
			end
			wide("Ver outros itens", function() selectedItem = nil; draw() end)
		else
			paragraph(slotTitles[selectedSlot], true)
			for _, item in Catalog.items do
				if item.slot == selectedSlot then
					wide(item.label .. (if state.owned[item.id] then " · Liberado" else ""), function()
						selectedItem = item
						content.CanvasPosition = Vector2.zero
						draw()
					end)
				end
			end
		end
	end
	showDragon()
end

local inputs = {
	{name = "Left", key = Enum.KeyCode.A, arrow = Enum.KeyCode.Left, pad = Enum.KeyCode.DPadLeft, label = "←", pos = UDim2.fromScale(0.06, 0.53)},
	{name = "Right", key = Enum.KeyCode.D, arrow = Enum.KeyCode.Right, pad = Enum.KeyCode.DPadRight, label = "→", pos = UDim2.fromScale(0.24, 0.53)},
	{name = "Up", key = Enum.KeyCode.W, arrow = Enum.KeyCode.Up, pad = Enum.KeyCode.DPadUp, label = "Subir", pos = UDim2.fromScale(0.76, 0.46)},
	{name = "Down", key = Enum.KeyCode.S, arrow = Enum.KeyCode.Down, pad = Enum.KeyCode.DPadDown, label = "Mergulho", pos = UDim2.fromScale(0.89, 0.59)},
	{name = "Power", key = Enum.KeyCode.Space, arrow = Enum.KeyCode.E, pad = Enum.KeyCode.ButtonX, label = "Poder", pos = UDim2.fromScale(0.89, 0.32)},
}

local function controls(enabled: boolean)
	table.clear(pressed)
	requested = false
	for _, input in inputs do
		local name = "Vendaval" .. input.name
		if enabled then
			ContextActionService:BindAction(name, function(_, phase)
				local begin = phase == Enum.UserInputState.Begin
				pressed[input.name] = begin or phase == Enum.UserInputState.Change
				if input.name == "Power" and begin then requested = true end
				return Enum.ContextActionResult.Sink
			end, true, input.key, input.arrow, input.pad)
			ContextActionService:SetTitle(name, input.label)
			ContextActionService:SetPosition(name, input.pos)
		else ContextActionService:UnbindAction(name) end
	end
	local worldCamera = workspace.CurrentCamera
	if worldCamera then worldCamera.CameraType = if enabled then Enum.CameraType.Scriptable else Enum.CameraType.Custom end
end

updates.OnClientEvent:Connect(function(kind, payload)
	if kind == "profile" then
		state = payload
		if not race then draw() end
	elseif kind == "queue" then queue = payload
	elseif kind == "status" then message.Text = payload
	elseif kind == "ride-start" then
		race = payload
		highlightGate(1)
		hangar.Visible = false
		raceHud.Visible = true
		exit.Visible = true
		raceTitle.Text = if payload.ranked then "CORRIDA RANQUEADA" elseif payload.trial then "TREINO · " .. payload.trial else "TREINO"
		timing.Text = "0,00 s"
		tip.Text = "Atravesse um dos três portais de cada etapa."
		controls(true)
	elseif kind == "telemetry" then
		highlightGate(payload.gate)
		timing.Text = ("%.2f s   ·   Portal %d/%d   ·   %d studs/s"):format(payload.time, payload.gate, if race then race.gates else 8, math.round(payload.speed))
		if payload.lane == "miss" then
			tip.Text = "Portal perdido. Você voltou à entrada."
		elseif payload.lane == "dive" then
			tip.Text = "Rasante perfeito · impulso de velocidade"
		elseif payload.lane == "high" then
			tip.Text = "Corrente de vento · impulso de velocidade"
		elseif payload.cooldown > 0 then tip.Text = ("Poder recarregando · %.1f s"):format(payload.cooldown)
		else tip.Text = "Poder pronto · Espaço ou toque em Poder" end
	elseif kind == "ride-end" then
		race = nil
		highlightGate(0)
		controls(false)
		hangar.Visible = true
		raceHud.Visible = false
		exit.Visible = false
		message.Text = if payload.time then "Prova concluída em " .. timeText(payload.time) else "Prova encerrada."
		tab = "Corrida"
		selectedItem = nil
		draw()
	elseif kind == "result" then
		results = payload
		message.Text = if payload.place then ("Posição #%d. Rating %+d."):format(payload.place, payload.rating) else ("Ranqueada encerrada. Rating %+d."):format(payload.rating)
		draw()
	end
end)

hangar:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	if hangar.AbsoluteSize.X < 570 then
		viewPanel.Size = UDim2.new(1, -28, 0, 159)
		content.Position = UDim2.fromOffset(14, 250)
		content.Size = UDim2.new(1, -28, 1, -296)
	else
		viewPanel.Size = UDim2.new(0.42, -14, 1, -130)
		content.Position = UDim2.new(0.42, 9, 0, 83)
		content.Size = UDim2.new(0.58, -24, 1, -130)
	end
end)

RunService.RenderStepped:Connect(function()
	if race then
		local model = mounts:FindFirstChild(tostring(player.UserId))
		local root = if model and model:IsA("Model") then model.PrimaryPart else nil
		local worldCamera = workspace.CurrentCamera
		if root and worldCamera then
			local position = root.Position
			local look = root.CFrame.LookVector
			local behind = position - look * 29 + Vector3.new(0, 9.5, 0)
			local focus = position + look * 25 + Vector3.new(0, 0.5, 0)
			local teleport = (worldCamera.CFrame.Position - behind).Magnitude > 67
			cameraSpring:SetTarget(behind, teleport)
			looking:SetTarget(focus, teleport)
			worldCamera.CFrame = CFrame.lookAt(cameraSpring.Position, looking.Position)
		end
		local now = os.clock()
		if now >= lastSend + 0.062 then
			lastSend = now
			local x = (if pressed.Right then 1 else 0) - (if pressed.Left then 1 else 0)
			local y = (if pressed.Up then 1 else 0) - (if pressed.Down then 1 else 0)
			movement:FireServer(x, y, requested)
			requested = false
		end
	elseif preview then
		local now = os.clock()
		preview.pose(CFrame.Angles(0, now * 0.50, 0), now, 0, false)
	end
	local text = queueLabel
	if text then
		if state and state.pending then text.Text = "Aguardando a classificação da rodada…"
		elseif queue.begins then text.Text = ("Largada em %d s · %d na fila"):format(math.max(0, math.ceil(queue.begins - workspace:GetServerTimeNow())), queue.count)
		elseif queue.busy then text.Text = ("%d na fila · prova em andamento"):format(queue.count)
		else text.Text = ("%d na fila · são necessários 2 pilotos"):format(queue.count) end
	end
end)

task.spawn(function()
	for _ = 1, 12 do
		if state then break end
		command:FireServer("sync")
		task.wait(1.2)
	end
end)
