local Flight = require("../library/templates/vendaval/shared/Flight")
local Catalog = require("../library/templates/vendaval/shared/Catalog")
local Profile = require("../library/templates/vendaval/server/Profile")
local config = require("../library/templates/vendaval/server/CommerceConfig")
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local indexed = {}
local file = assert(process.args[1], "Informe a cena publicada no build")
for _, part in serde.decode("json", fs.readFile(file)).scene.objects do indexed[part.name] = part end

local gates = {}
for index = 1, 8 do
	local name = string.format("Gate%02d", index)
	local routes = {}
	for _, type in {"Main", "High", "Dive"} do
		local p = indexed[name .. type]
		table.insert(routes, {x = p.position[1], y = p.position[2], w = p.size[1], h = p.size[2], style = string.lower(type)})
	end
	gates[index] = {z = indexed[name .. "Main"].position[3], routes = routes}
end

local start = indexed.VendavalStart.position
local dt = 1/24
local loadout = {skill = "rasante", power = "brasa"}
local function finish(style)
	local race = Flight.begin(table.unpack(start))
	for _ = 1, math.floor(Flight.duration / dt) do
		local gate = gates[race.nextGate]
		local target = gate.routes[style or 1]
		local x = (target.x - race.x) * 0.09
		local y = (target.y - race.y) * 0.08
		Flight.step(race, Flight.input(x, y, race.nextGate >= 3), gates, loadout, dt)
		if race.finished then break end
	end
	assert(race.finished, "Rota jogável precisa terminar no limite: " .. tostring(style))
	assert(race.nextGate == #gates + 1 and race.elapsed < Flight.duration)
	return race
end
local main = finish(1)
local upper = finish(2)
local lower = finish(3)
assert(lower.diveRoutes > 0 and main.misses == 0 and upper.misses < 3)
local bad = Flight.begin(115, 130, gates[1].z + 1)
local outcome = Flight.step(bad, Flight.input(0, 0, false), gates, loadout, dt)
assert(outcome == "miss" and bad.nextGate == 1 and bad.z > gates[1].z)
local power = Flight.begin(table.unpack(start))
Flight.step(power, Flight.input(1000, 0 / 0, true), gates, {skill = "firme", power = "nuvem"}, dt)
assert(power.x <= start[1] + 22 and power.readyAt >= Flight.cooldown)
local before = power.x
Flight.step(power, Flight.input(1, 0, true), gates, {skill = "firme", power = "nuvem"}, dt)
assert(power.x - before < 4, "Recarga precisa impedir novo deslocamento")
assert(Flight.input(0 / 0, {}, 1).x == 0 and Flight.input(0, false, 1).power == false)
local climb = Flight.begin(table.unpack(start))
Flight.step(climb, Flight.input(0, 0, true), gates, {skill = "corrente", power = "vendaval"}, dt)
assert(climb.y >= start[2] + 20 and climb.speed < 52)
local burst = Flight.begin(table.unpack(start))
Flight.step(burst, Flight.input(0, 0, true), gates, loadout, dt)
assert(burst.speed > 70 and burst.boost > 0)

local profile = Profile.read(nil)
assert(#Catalog.styles == 3 and profile.active == "serpentino")
assert(profile.dragons.serpentino.personality ~= profile.dragons.colosso.personality)
assert(Profile.usable(profile, {}, "power") == "brasa")
assert(not Profile.unlock(profile, {}, Catalog.byId.nuvem))
profile.tokens = 100
assert(Profile.unlock(profile, {}, Catalog.byId.nuvem) and profile.tokens == 15)
assert(not Profile.unlock(profile, {}, Catalog.byId.nuvem) and profile.tokens == 15)
profile.dragons.serpentino.slots.power = "nuvem"
profile.dragons.colosso.name = "Atlas"
assert(Profile.read(profile).dragons.colosso.name == "Atlas")
local bought = Profile.read(nil)
bought.dragons.serpentino.slots.power = "nuvem"
assert(Profile.usable(bought, {}, "power") == "brasa")
assert(Profile.usable(bought, {nuvem = true}, "power") == Profile.usable(profile, {}, "power"))
local a = {id = 1, rating = 1000, time = 29000}
local b = {id = 2, rating = 1000, time = 31000}
local dnf = {id = 3, rating = 1000}
local ordered = {a, b, dnf}
assert(Profile.rank(ordered, a) == 16 and Profile.rank(ordered, b) == 0 and Profile.rank(ordered, dnf) == -16)
assert(Profile.rank({a}, a) == 0)
assert(Profile.rank({dnf, {id = 4, rating = 1300}}, dnf) == 0)
Profile.record(profile, a.time, false, 15, true, true)
assert(profile.ranked == 0 and profile.tokens == 15)
Profile.record(profile, b.time, true, 16, true, true)
assert(profile.owned["rastro-nevoa"] and profile.ranked == 1 and profile.wins == 1 and profile.tokens == 45)
assert(profile.best == 29000 and profile.rating == 1016)
assert(config.universeId == 0 or config.universeId > 0, "Universe ID inválido")
print(string.format("Vendaval: 8 portais nas três rotas (%.1f/%.1f/%.1fs), recarga, posse equivalente, rating e recompensas verificados.", main.elapsed, upper.elapsed, lower.elapsed))
