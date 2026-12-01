-- Run against a disposable local place with Roblox Studio's --task RunScript.
local studio = game:GetService("StudioTestService")
assert(studio.EditModeActive, "Abra um place local em modo de edição.")
local rs = game:GetService("ReplicatedStorage")
local shared = assert(rs:FindFirstChild("VendavalShared"))
local Flight = require(shared.Flight)
assert(Flight.cooldown == 7)
local Dragon = require(shared.Dragon)
local checkModel = Instance.new("Folder")
checkModel.Parent = workspace
for _, style in {"serpentino", "colosso", "asa-larga"} do
	local rig = Dragon.create(checkModel, style, style, {
		name = "Faísca", personality = "curioso", primary = "indigo", accent = "ouro",
		slots = {wings = "asas-prisma", skin = "obsidiana", horns = "chifres-coroa", tail = "cauda-meteoro", trail = "rastro-brasa"},
	})
	rig.pose(CFrame.new(0, 20, 0), 1, 0, false)
	assert(rig.root.Parent == rig.model and #rig.model:GetChildren() >= 20, "Modelo incompleto: " .. style)
end
checkModel:Destroy()
print("VENDAVAL_MODELOS_STUDIO_OK")
local server = Instance.new("Script")
server.Name = "VendavalSmokeServer"
server.Source = [[
local studio = game:GetService("StudioTestService")
local context = studio:GetTestArgs()
if context ~= "vendaval-studio-smoke" then return end
local runtime = game:GetService("ReplicatedStorage"):WaitForChild("VendavalRuntime", 15)
if not runtime then studio:EndTest("ERRO: VendavalRuntime ausente"); return end
local report = Instance.new("RemoteEvent")
report.Name = "SmokeReport"
local clients = {}
local finished = false
local function finish(value)
	if finished then return end
	finished = true
	studio:EndTest(value)
end
report.OnServerEvent:Connect(function(player, value)
	if value ~= "OK" then finish(tostring(value)); return end
	clients[player.UserId] = true
	local count = 0
	for _ in clients do count += 1 end
	if count == 2 then finish("VENDAVAL_RANQUEADA_STUDIO_OK") end
end)
report.Parent = runtime
task.delay(76, function() finish("ERRO: prazo da ranqueada excedido") end)
]]
server.Parent = game:GetService("ServerScriptService")

local client = Instance.new("LocalScript")
client.Name = "VendavalSmokeClient"
client.Source = [[
local player = game:GetService("Players").LocalPlayer
local runtime = game:GetService("ReplicatedStorage"):WaitForChild("VendavalRuntime", 15)
local command = runtime:WaitForChild("Command")
local updates = runtime:WaitForChild("Updates")
local report = runtime:WaitForChild("SmokeReport", 15)
local ranked = false
local profileReady = false
local rideOpened = false
local finishSeen = false
local completed = false
local function fail(reason)
	if completed then return end
	completed = true
	report:FireServer("ERRO: " .. reason)
end
updates.OnClientEvent:Connect(function(kind, data)
	if kind == "profile" and not ranked then
		if data.active ~= "serpentino" or not data.dragons["asa-larga"] or not data.owned.brasa then
			fail("perfil inicial incompatível"); return
		end
		profileReady = true
	elseif kind == "ride-start" then
		if data.ranked ~= true or data.gates ~= 8 then fail("largada inválida"); return end
		rideOpened = true
	elseif kind == "ride-end" then
		if not data.time or data.time < 20000 or data.time >= 54000 then fail("tempo de conclusão inválido"); return end
		finishSeen = true
	elseif kind == "result" then
		if not rideOpened or not finishSeen or #data.board ~= 2 or not data.place then
			fail("classificação incompleta"); return
		end
		completed = true
		report:FireServer("OK")
	end
end)
local ui = player:WaitForChild("PlayerGui"):WaitForChild("Dragões do Vendaval", 20)
if not ui or not ui:FindFirstChildWhichIsA("ViewportFrame", true) then fail("estábulo gráfico ausente"); return end
local deadline = os.clock() + 12
repeat
	command:FireServer("sync")
	task.wait(0.5)
until profileReady or completed or os.clock() >= deadline
if not profileReady then fail("perfil indisponível"); return end
task.wait(0.3)
ranked = true
command:FireServer("rank")
]]
client.Parent = game:GetService("StarterPlayer").StarterPlayerScripts

local ok, result = pcall(function()
	return studio:ExecuteMultiplayerTestAsync(2, "vendaval-studio-smoke")
end)
client:Destroy()
server:Destroy()
assert(ok and result == "VENDAVAL_RANQUEADA_STUDIO_OK", tostring(result))
print(result)
