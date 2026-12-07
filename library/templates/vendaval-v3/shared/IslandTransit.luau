--!strict
local Vector3 = if script then Vector3 else require("@lune/roblox").Vector3
local CFrame = if script then CFrame else require("@lune/roblox").CFrame

local IslandTransit = {}

export type StationInfo = {
	key: string,
	label: string,
	promptAction: string,
	dockPos: Vector3,
	towerTop: Vector3,
	exitPos: Vector3,
	exitLook: Vector3,
}

export type Segment = {
	name: string,
	a: Vector3,
	b: Vector3,
}

export type BoardCheck = {
	inRace: boolean,
	riding: boolean,
	alive: boolean,
	cooldownRemaining: number,
	distance: number,
}

IslandTransit.TRAVEL_SECONDS = 12.0
IslandTransit.SUMMON_SECONDS = 3.2
IslandTransit.BOARD_RADIUS = 22
IslandTransit.BOARD_COOLDOWN = 1.5
IslandTransit.HANGER_DROP = 10.6
IslandTransit.SAG_DEPTH = 2.4
IslandTransit.CABIN_SIZE = Vector3.new(8, 7, 10)
IslandTransit.MIN_CLEARANCE = 110

IslandTransit.STATIONS = {
	lobby = {
		key = "lobby",
		label = "Cais do Berçário",
		promptAction = "Embarcar no trenó (Ilha das Lanternas)",
		dockPos = Vector3.new(222, 82.8, 178),
		towerTop = Vector3.new(222, 97.5, 178),
		exitPos = Vector3.new(220, 85.2, 178),
		exitLook = Vector3.new(190, 85.2, 188),
	},
	island = {
		key = "island",
		label = "Cais das Lanternas",
		promptAction = "Voltar no trenó (Santuário)",
		dockPos = Vector3.new(455, 71.3, -60),
		towerTop = Vector3.new(455, 86.0, -60),
		exitPos = Vector3.new(455, 73.7, -64),
		exitLook = Vector3.new(474, 73.7, -96),
	},
} :: {[string]: StationInfo}

IslandTransit.SEAT_OFFSETS = {
	Vector3.new(-2.1, -0.75, -1.5),
	Vector3.new(2.1, -0.75, -1.5),
	Vector3.new(-2.1, -0.75, 1.5),
	Vector3.new(2.1, -0.75, 1.5),
}

function IslandTransit.opposite(stationKey: string): string
	return if stationKey == "lobby" then "island" else "lobby"
end

function IslandTransit.cablePoint(alpha: number): Vector3
	local t = math.clamp(alpha, 0, 1)
	local s = t * t * (3 - 2 * t)
	local a = IslandTransit.STATIONS.lobby.towerTop
	local b = IslandTransit.STATIONS.island.towerTop
	return a:Lerp(b, s) + Vector3.new(0, -IslandTransit.SAG_DEPTH * math.sin(math.pi * s), 0)
end

function IslandTransit.cabinCFrame(alpha: number, towardIsland: boolean): CFrame
	local p = IslandTransit.cablePoint(alpha) - Vector3.new(0, IslandTransit.HANGER_DROP, 0)
	local a = IslandTransit.STATIONS.lobby.towerTop
	local b = IslandTransit.STATIONS.island.towerTop
	local dirXZ = if towardIsland then (b - a) else (a - b)
	local flat = Vector3.new(dirXZ.X, 0, dirXZ.Z)
	if flat.Magnitude < 0.01 then flat = Vector3.zAxis else flat = flat.Unit end
	return CFrame.lookAt(p, p + flat)
end

function IslandTransit.canBoard(ctx: BoardCheck): (boolean, string?)
	if ctx.inRace then
		return false, "Saia da corrida para embarcar no trenó."
	end
	if ctx.riding then
		return false, "Você já está a bordo do trenó."
	end
	if not ctx.alive then
		return false, "Personagem indisponível."
	end
	if ctx.cooldownRemaining > 0 then
		return false, "Aguarde um instante antes de embarcar novamente."
	end
	if ctx.distance > IslandTransit.BOARD_RADIUS then
		return false, "Aproxime-se do cais para embarcar."
	end
	return true, nil
end

function IslandTransit.safeExitCFrame(stationKey: string, slot: number?): CFrame
	local st = IslandTransit.STATIONS[stationKey] or IslandTransit.STATIONS.lobby
	local idx = ((slot or 1) - 1) % 4
	local col = (idx % 2) - 0.5
	local row = math.floor(idx / 2) - 0.5
	local lateral = Vector3.new(col * 3.0, 0, row * 3.0)
	local pos = st.exitPos + lateral
	return CFrame.lookAt(pos, st.exitLook + lateral)
end

local function seg2DCross(p1: Vector3, p2: Vector3, p3: Vector3, p4: Vector3): boolean
	local function ccw(a: Vector3, b: Vector3, c: Vector3): boolean
		return (c.Z - a.Z) * (b.X - a.X) > (b.Z - a.Z) * (c.X - a.X)
	end
	return (ccw(p1, p3, p4) ~= ccw(p2, p3, p4)) and (ccw(p1, p2, p3) ~= ccw(p1, p2, p4))
end

local function distPointToSeg(p: Vector3, a: Vector3, b: Vector3): number
	local ab = b - a
	local t = math.clamp((p - a):Dot(ab) / math.max(1e-4, ab:Dot(ab)), 0, 1)
	return (p - (a + ab * t)).Magnitude
end

function IslandTransit.validateRouteClearance(segments: {Segment}, envelopeRadius: number?): (boolean, number, string)
	local radius = envelopeRadius or 14
	local lobby = IslandTransit.STATIONS.lobby
	local island = IslandTransit.STATIONS.island
	for _, seg in segments do
		if seg2DCross(lobby.dockPos, island.dockPos, seg.a, seg.b) then
			return false, 0, seg.name
		end
	end
	local checkPoints = {lobby.dockPos, lobby.towerTop, island.dockPos, island.towerTop}
	for i = 0, 20 do
		table.insert(checkPoints, IslandTransit.cabinCFrame(i / 20, true).Position)
	end
	local minClear = math.huge
	local closestName = ""
	for _, pt in checkPoints do
		for _, seg in segments do
			local d = distPointToSeg(pt, seg.a, seg.b) - radius
			if d < minClear then
				minClear = d
				closestName = seg.name
			end
		end
	end
	return minClear >= IslandTransit.MIN_CLEARANCE, minClear, closestName
end

return IslandTransit
