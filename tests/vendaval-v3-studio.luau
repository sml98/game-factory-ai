-- Run through Studio's RunScript task against a disposable place copy.
local studio = game:GetService("StudioTestService")
assert(studio.EditModeActive)
local server = Instance.new("Script")
server.Name = "V3SmokeServer"
server.Source = [[
local studio = game:GetService("StudioTestService")
if studio:GetTestArgs() ~= "vendaval-v3-smoke" then return end
local rs = game:GetService("ReplicatedStorage")
local remote = Instance.new("RemoteEvent")
remote.Name = "V3Smoke"
local outcomes = {}
remote.OnServerEvent:Connect(function(player, result)
	print("V3_CLIENT_REPORT", player.Name, result)
	if result ~= "OK" then studio:EndTest(result); return end
	outcomes[player] = true
	local count = 0
	for _ in outcomes do count += 1 end
	if count == 2 then studio:EndTest("V3_STUDIO_RACE_OK") end
end)
remote.Parent = rs
task.delay(215, function() studio:EndTest("V3_STUDIO_TIMEOUT") end)
]]
server.Parent = game:GetService("ServerScriptService")

local client = Instance.new("LocalScript")
client.Name = "V3SmokeClient"
client.Source = [[
local rs = game:GetService("ReplicatedStorage")
local player = game:GetService("Players").LocalPlayer
local runtime = assert(rs:WaitForChild("VendavalV3", 24))
local report = assert(rs:WaitForChild("V3Smoke", 24))
local command = runtime:WaitForChild("Command")
local events = runtime:WaitForChild("Events")
local inputs = runtime:WaitForChild("Inputs")
local telemetry = runtime:WaitForChild("Telemetry")
local moves, course, finished, powers = 0, 0, false, 0
local function fail(reason) report:FireServer("ERRO: " .. reason) end
local profile
local practicing = false
local practiceSample
telemetry.OnClientEvent:Connect(function(id, state) if practicing == id then practiceSample = state end end)
events.OnClientEvent:Connect(function(action, data)
	if action == "profile" then profile = data end
	if action == "start" then
		if data.manual then
			practicing, practiceSample = data.id, nil
			task.spawn(function()
				task.wait(math.max(0, data.start + 0.85 - workspace:GetServerTimeNow()))
				if not practiceSample or practiceSample.mode ~= "Ready" or practiceSample.speed > 0.05 then fail("treino partiu sem comando"); return end
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				local start = data.roster[1].frame.Position
				if not root or not root.Anchored or (root.Position - start).Magnitude > 8 or root.Position.Y <= start.Y then
					fail("piloto não está na sela de largada"); return
				end
				-- Reserve a sequence range above the UI's neutral packets for this server-side input exercise.
				for seq = 1024, 1068 do
					inputs:FireServer(data.id, seq, 0, 0, false, false, 1)
					task.wait(0.045)
				end
				if practiceSample.speed < 40 or (practiceSample.position - start).Magnitude < 15 then
					fail("treino não acelera " .. practiceSample.mode .. " " .. practiceSample.speed); return
				end
				local fast = practiceSample.speed
				for seq = 1069, 1118 do
					inputs:FireServer(data.id, seq, 0, 0, false, false, -1)
					task.wait(0.045)
				end
				if practiceSample.speed > fast * 0.6 then fail("treino não desacelera"); return end
				print("V3_CLIENT_PRACTICE_OK", fast, practiceSample.speed)
				command:FireServer("return")
			end)
			return
		end
		if not data.ranked or #data.roster ~= 2 then fail("grade ranqueada inválida"); return end
		task.spawn(function()
			local riders = assert(workspace:WaitForChild("V3Riders", 18))
			local model = riders:WaitForChild("V3Mount_" .. data.slot, 36)
			if not model then fail("montaria real ausente na corrida"); return end
			local part = model:FindFirstChildWhichIsA("MeshPart", true)
			if not part or not part:FindFirstChildOfClass("SurfaceAppearance") then fail("malha PBR de corrida ausente"); return end
			local transform = {}
			for _, child in part:GetDescendants() do if child:IsA("Bone") then transform[child] = child.Transform end end
			task.wait(0.8)
			for bone, before in transform do if bone.Transform ~= before then moves += 1 end end
			if moves < 3 then fail("ossos da montaria não se movem"); return end
			print("V3_CLIENT_SKIN_OK", #part:GetDescendants(), moves)
			task.wait(math.max(0.55, data.start + 1.15 - workspace:GetServerTimeNow()))
			command:FireServer("power", 1)
		end)
	elseif action == "power" then
		powers += 1
	elseif action == "course" then
		if data == "gate" or data == "shortcut" or data == "lap" or data == "finish" then course += 1 end
	elseif action == "result" then
		if #data.board ~= 2 or not data.time or data.time <= 32 or data.time > 135 or course ~= 20 or moves < 3 or powers == 0 then
			fail("resultado inválido " .. tostring(data.time) .. " " .. course .. " " .. moves .. " " .. powers); return
		end
		local gui = player.PlayerGui:FindFirstChild("VendavalV3Interface")
		task.wait()
		if not gui or not gui:FindFirstChild("V3Results") then fail("tela de resultados ausente"); return end
		finished = true
		command:FireServer("return")
	elseif action == "lobby" and finished then
		if not profile or profile.tokens < 1 then fail("recompensa não chegou ao perfil"); return end
		print("V3_CLIENT_RETURN_OK", course, powers, profile.tokens)
		report:FireServer("OK")
	elseif action == "lobby" and practicing then
		practicing = false
		task.wait(0.3)
		command:FireServer("rank")
	end
end)
local gui = player.PlayerGui:WaitForChild("VendavalV3Interface", 32)
if not gui or not gui:WaitForChild("RaceHUD", 24) then fail("HUD não carregou"); return end
assert(player.Character or player.CharacterAdded:Wait())
command:FireServer("profile")
local deadline = os.clock() + 12
repeat task.wait(0.2) until profile or os.clock() >= deadline
if not profile then fail("perfil não carregou"); return end
local art = workspace:WaitForChild("V3ClientWorld", 24)
if not art then fail("arte do santuário ausente"); return end
local before = {}
for _, species in {"fire", "ice", "storm"} do
	local dragon = art:WaitForChild("V3Dragon_" .. species, 75)
	if not dragon then fail("modelo do estábulo ausente " .. species); return end
	local mesh = dragon:FindFirstChildWhichIsA("MeshPart", true)
	if not mesh or not mesh:FindFirstChildWhichIsA("Bone", true) or not mesh:FindFirstChildOfClass("SurfaceAppearance") then
		fail("rig ou mapas ausentes " .. species); return
	end
	before[species] = {}
	for _, bone in mesh:GetDescendants() do if bone:IsA("Bone") then before[species][bone] = bone.Transform end end
end
task.wait(2.1)
for species, bones in before do
	local changes = 0
	for bone, initial in bones do if bone.Transform ~= initial then changes += 1 end end
	if changes < 2 then fail("dragão de exposição sem animação " .. species); return end
end
print("V3_CLIENT_STABLE_OK")
local function confirmCommand(kind, value, check)
	local expires = os.clock() + 12
	repeat
		command:FireServer(kind, value)
		for _ = 1, 7 do
			task.wait(0.15)
			if check() then return true end
		end
	until os.clock() >= expires
	return false
end
local selection = if player.UserId % 2 == 0 then "storm" else "ice"
if not confirmCommand("species", selection, function() return profile.active == selection end) then fail("a espécie não foi selecionada"); return end
if not confirmCommand("skin", "crepusculo", function() return profile.looks[selection].skin == "crepusculo" end) then fail("skin inicial não equipou"); return end
if not confirmCommand("outfit", "ember", function() return player.Character:FindFirstChild("ConclavePilotScarf") ~= nil end) then
	fail("lenço não foi aplicado ao avatar"); return
end
task.wait(0.35)
command:FireServer("practice")
]]
client.Parent = game:GetService("StarterPlayer").StarterPlayerScripts
local ok, result = pcall(function() return studio:ExecuteMultiplayerTestAsync(2, "vendaval-v3-smoke") end)
client:Destroy()
server:Destroy()
print("V3_STUDIO_RESULT", ok, result)
assert(ok and result == "V3_STUDIO_RACE_OK", tostring(result))
