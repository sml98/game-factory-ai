local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3
local IslandTransit = require("../library/templates/vendaval-v3/shared/IslandTransit")

local scenePath = assert(process.args[1], "Informe o caminho de scene.json")
local raw = serde.decode("json", fs.readFile(scenePath)).scene
local named = {}
for _, obj in raw.objects do
	named[obj.name] = obj
end

-- Build exact race segments matching Course.markers + Flight
local gates = {}
for i = 1, 10 do
	local suffix = string.format("%02d", i)
	local p = assert(named["V3Gate" .. suffix], "Gate ausente: " .. suffix)
	gates[i] = Vector3.new(table.unpack(p.position))
end
local startPos = Vector3.new(table.unpack(assert(named.V3Start).position))
local touchdownPos = Vector3.new(table.unpack(assert(named.V3Touchdown).position))

local segments = {
	{name = "Start->G01", a = startPos, b = gates[1]},
	{name = "G10->Touchdown", a = gates[10], b = touchdownPos},
}
for i = 1, #gates do
	table.insert(segments, {name = string.format("G%02d->G%02d", i, i % #gates + 1), a = gates[i], b = gates[i % #gates + 1]})
end
for _, sIdx in {4, 7} do
	local sObj = assert(named["V3Short" .. string.format("%02d", sIdx)])
	local sPos = Vector3.new(table.unpack(sObj.position))
	table.insert(segments, {name = "Short" .. sIdx .. "In", a = gates[sIdx - 1], b = sPos})
	table.insert(segments, {name = "Short" .. sIdx .. "Out", a = sPos, b = gates[sIdx + 1]})
end

-- 1. Route & envelope clearance (cabin + towers + platforms)
local okClear, minClear, closestSeg = IslandTransit.validateRouteClearance(segments, 15)
assert(okClear, string.format("Folga insuficiente da tirolesa: %.2f studs perto de %s", minClear, closestSeg))

-- Also verify Ilha das Lanternas zones keep >= 110 studs clearance and ZERO rock blocks the dock arrival
for _, zoneName in {"Mirante das Lanternas", "Praça das Lanternas", "Varanda da Torre de Vigia"} do
	local zone = assert(named[zoneName], zoneName .. " ausente")
	local zPos = Vector3.new(table.unpack(zone.position))
	for _, seg in segments do
		local ab = seg.b - seg.a
		local t = math.clamp((zPos - seg.a):Dot(ab) / math.max(1e-4, ab:Dot(ab)), 0, 1)
		local d = (zPos - (seg.a + ab * t)).Magnitude
		assert(d >= 110, string.format("%s muito próximo de %s (%.1f)", zoneName, seg.name, d))
	end
end

local dockCenter = IslandTransit.STATIONS.island.dockPos
local clearRadius = 22
for _, obj in raw.objects do
	if type(obj.name) == "string" and (obj.name:find("^moss%-summit") or obj.name:find("^moss%-ridge") or obj.name:find("^moss%-grove") or obj.name:find("^moss%-watchtower")) then
		local p = Vector3.new(table.unpack(obj.position))
		local s = Vector3.new(table.unpack(obj.size))
		local half = s * 0.5
		local minBox = p - half
		local maxBox = p + half
		local closest = Vector3.new(
			math.clamp(dockCenter.X, minBox.X, maxBox.X),
			math.clamp(dockCenter.Y, minBox.Y, maxBox.Y),
			math.clamp(dockCenter.Z, minBox.Z, maxBox.Z)
		)
		local boxDist = (dockCenter - closest).Magnitude
		assert(boxDist >= clearRadius, string.format("Objeto %s invade raio livre de chegada no cais (%.1f < %d)", obj.name, boxDist, clearRadius))
	end
end

-- 2. Verify lobby and island piers align with IslandTransit coordinates
local lobbyMarker = assert(named["V3TransitLobby"], "V3TransitLobby ausente")
local islandMarker = assert(named["V3TransitIsland"], "V3TransitIsland ausente")
assert((Vector3.new(table.unpack(lobbyMarker.position)) - IslandTransit.STATIONS.lobby.dockPos).Magnitude < 0.05)
assert((Vector3.new(table.unpack(islandMarker.position)) - IslandTransit.STATIONS.island.dockPos).Magnitude < 0.05)

-- 3. Verify cabin CFrame stays above pier decks and moves smoothly
local startCF = IslandTransit.cabinCFrame(0, true)
local midCF = IslandTransit.cabinCFrame(0.5, true)
local endCF = IslandTransit.cabinCFrame(1, true)
assert(startCF.Position.Y - IslandTransit.CABIN_SIZE.Y * 0.5 > 82.0, "Cabine toca o piso do Berçário")
assert(endCF.Position.Y - IslandTransit.CABIN_SIZE.Y * 0.5 > 70.5, "Cabine toca o piso do Cais das Lanternas")
assert((midCF.Position - startCF.Position).Magnitude > 100, "Deslocamento da cabine inválido")

-- 4. Verify safeExitCFrame on both stations
local exitLobby = IslandTransit.safeExitCFrame("lobby", 1)
local exitIsland = IslandTransit.safeExitCFrame("island", 2)
assert(exitLobby.Position.Y > 84.5 and exitIsland.Position.Y > 73.0)

-- 5. Verify boarding rules (works without pet/mount, blocks race, blocks duplicates, blocks dead/far)
local canWalkOn, err0 = IslandTransit.canBoard({inRace = false, riding = false, alive = true, cooldownRemaining = 0, distance = 6})
assert(canWalkOn and err0 == nil, "Embarque sem pet/montaria deveria ser permitido")

local blockedRace = IslandTransit.canBoard({inRace = true, riding = false, alive = true, cooldownRemaining = 0, distance = 2})
assert(not blockedRace, "Embarque deveria bloquear durante corrida")

local blockedDup = IslandTransit.canBoard({inRace = false, riding = true, alive = true, cooldownRemaining = 0, distance = 2})
assert(not blockedDup, "Embarque deveria bloquear passageiro já a bordo")

local blockedCool = IslandTransit.canBoard({inRace = false, riding = false, alive = true, cooldownRemaining = 0.8, distance = 2})
assert(not blockedCool, "Embarque deveria respeitar cooldown contra toque duplicado")

local blockedDead = IslandTransit.canBoard({inRace = false, riding = false, alive = false, cooldownRemaining = 0, distance = 2})
assert(not blockedDead, "Embarque deveria bloquear avatar morto")

local blockedFar = IslandTransit.canBoard({inRace = false, riding = false, alive = true, cooldownRemaining = 0, distance = 35})
assert(not blockedFar, "Embarque deveria bloquear fora de alcance")

print(string.format("IslandTransit OK: folga mínima %.1f studs (%s), embarque e segurança validados.", minClear, closestSeg))
