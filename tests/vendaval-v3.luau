local Flight = require("../library/templates/vendaval-v3/shared/Flight")
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local CFrame, V = roblox.CFrame, roblox.Vector3
local course = serde.decode("json", fs.readFile(assert(process.args[1]))).scene
local named = {}
for _, object in course.objects do named[object.name] = object end
local gates = {}
for index = 1, 10 do
	local name = string.format("V3Gate%02d", index)
	local part = assert(named[name])
	gates[index] = {{frame = CFrame.new(V.new(table.unpack(part.position))) * CFrame.Angles(0, math.rad(part.rotation[2]), 0),
		width = part.size[1], height = part.size[2], shortcut = false}}
end
local start = V.new(table.unpack(named.V3Start.position))
local old = Flight.begin(CFrame.lookAt(start, gates[1][1].frame.Position))
local neutral = Flight.input(0, 0, false, false)
local touchdown = V.new(table.unpack(named.V3Touchdown.position))
assert(Flight.input(math.huge, 0 / 0, 1, {}).turn == 0)
assert(Flight.input("0.9", 2, true, false).pitch == 1)
local events = {gate = 0, lap = 0, finish = 0, landed = 0, miss = 0}
for _ = 1, math.ceil(Flight.limit / Flight.stepTime) do
	local before = old.position
	local event = Flight.step(old, neutral, gates, nil, touchdown)
	if event then events[event] += 1 end
	assert((old.position - before).Magnitude <= Flight.maxSpeed * Flight.stepTime + 0.0003)
	assert(old.speed <= Flight.maxSpeed and old.energy >= 0 and old.energy <= 100)
	if old.mode == "Idle" then break end
end
assert(events.lap == 1 and events.finish == 1 and events.landed == 1 and events.miss == 0,
	("Circuito: volta %d, chegada %d, pouso %d, perdas %d; etapa %d X=%.1f Y=%.1f Z=%.1f"):format(
		events.lap, events.finish, events.landed, events.miss, old.gate, old.position.X, old.position.Y, old.position.Z))
assert(events.gate == 18 and old.clock > 32 and old.clock < 95)
local gate = gates[1][1]
local forward = gate.frame.LookVector
local right = gate.frame.RightVector
local cross, hit = Flight.crosses(gate.frame.Position + forward * 3, gate.frame.Position - forward * 3, gate)
assert(not cross and not hit, "Portal na direção inversa")
local miss = Flight.begin(CFrame.lookAt(gate.frame.Position - forward * 1 + right * 60, gate.frame.Position + forward * 5 + right * 60))
miss.mode = "Cruise"
miss.speed = 70
local initial = miss.position
assert(Flight.step(miss, neutral, gates) == "miss")
assert(miss.missed and (initial - miss.position).Magnitude < 2, "Recuperação sem teleporte")
local block = Flight.begin(CFrame.lookAt(start, gates[1][1].frame.Position))
block.mode = "Cruise"
block.speed = 88
local function wall(origin, displacement) return origin + displacement.Unit * 0.3, -displacement.Unit end
Flight.step(block, neutral, gates, wall)
assert((block.position - start).Magnitude < 0.32 and block.speed < 80)
assert(Flight.boost(block, 1, 35) and block.energy < 66)
assert(not Flight.boost(block, 1, 80))
print(string.format("Vendaval V3: 2 voltas, 20 passagens, pouso em %.2fs, recuperação contínua e varredura de colisão.", old.clock))
