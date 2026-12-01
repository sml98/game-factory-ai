--!strict
local Flight = {}

export type Route = {x: number, y: number, w: number, h: number, style: string}
export type Gate = {z: number, routes: {Route}}
export type State = {
	x: number, y: number, z: number, vx: number, vy: number, speed: number,
	nextGate: number, elapsed: number, readyAt: number, boost: number,
	misses: number, diveRoutes: number, finished: boolean,
}
export type Input = {x: number, y: number, power: boolean}
export type Loadout = {skill: string, power: string}

Flight.cooldown = 7
Flight.duration = 54

local function axis(value: any): number
	if type(value) ~= "number" or value ~= value then return 0 end
	return math.clamp(value, -1, 1)
end

function Flight.input(x: any, y: any, power: any): Input
	return {x = axis(x), y = axis(y), power = power == true}
end

function Flight.begin(x: number, y: number, z: number): State
	return {
		x = x, y = y, z = z, vx = 0, vy = 0, speed = 52,
		nextGate = 1, elapsed = 0, readyAt = 0, boost = 0, misses = 0, diveRoutes = 0, finished = false,
	}
end

function Flight.step(state: State, raw: Input, gates: {Gate}, loadout: Loadout, delta: number): string?
	if state.finished then return nil end
	local dt = math.clamp(delta, 0, 0.12)
	if dt == 0 then return nil end
	local input = Flight.input(raw.x, raw.y, raw.power)
	state.elapsed += dt
	if input.power and state.elapsed >= state.readyAt then
		state.readyAt = state.elapsed + Flight.cooldown
		if loadout.power == "nuvem" then
			local destination = gates[state.nextGate].routes[1].x
			local steer = if math.abs(input.x) > 0.15 then input.x else destination - state.x
			state.x = math.clamp(state.x + (if steer < 0 then -19 else 19), -125, 125)
		elseif loadout.power == "vendaval" then
			state.y = math.min(145, state.y + 22)
			state.speed = math.max(32, state.speed - 9)
		else
			state.speed = math.min(90, state.speed + 22)
			state.boost = 1.1
		end
	end

	local dive = math.max(0, -input.y)
	local climb = math.max(0, input.y)
	local diveGain = if loadout.skill == "rasante" then 20 else 16
	local climbSpeed = if loadout.skill == "corrente" and state.y > 50 then 22 else 18
	local turnGain = if loadout.skill == "firme" then 1.22 else 1
	local turn = if state.boost > 0 then 0.58 else 1
	state.vx += (input.x * 31 * turn * turnGain - state.vx) * math.min(1, 6 * dt)
	state.vy += (climb * climbSpeed - dive * 20 - state.vy) * math.min(1, 5 * dt)
	state.speed = math.clamp(state.speed + dt * (diveGain * dive - 15 * climb - (state.speed - 52) * 0.65), 30, 90)
	state.boost = math.max(0, state.boost - dt)

	local xBefore, yBefore, zBefore = state.x, state.y, state.z
	state.x = math.clamp(state.x + state.vx * dt, -125, 125)
	state.y = math.clamp(state.y + state.vy * dt, 7, 145)
	state.z -= state.speed * dt
	local gate = gates[state.nextGate]
	if state.z > gate.z then return nil end

	local fraction = if zBefore == state.z then 1 else math.clamp((zBefore - gate.z) / (zBefore - state.z), 0, 1)
	local crossX = xBefore + (state.x - xBefore) * fraction
	local crossY = yBefore + (state.y - yBefore) * fraction
	for _, route in gate.routes do
		if math.abs(crossX - route.x) <= route.w / 2 and math.abs(crossY - route.y) <= route.h / 2 then
			state.nextGate += 1
			if route.style == "dive" then
				state.speed = math.min(90, state.speed + 15)
				state.diveRoutes += 1
			elseif route.style == "high" then
				state.speed = math.min(90, state.speed + 8)
			end
			if state.nextGate > #gates then state.finished = true end
			return route.style
		end
	end
	local center = gate.routes[1]
	state.x, state.y, state.z = center.x, center.y, gate.z + 46
	state.vx, state.vy, state.speed = 0, 0, 40
	state.misses += 1
	return "miss"
end

return Flight
