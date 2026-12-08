--!strict
local Vector3 = if script then Vector3 else require("@lune/roblox").Vector3
local CFrame = if script then CFrame else require("@lune/roblox").CFrame
local Flight = {}
Flight.stepTime = 1 / 60
Flight.maxSpeed = 155
Flight.laps = 2
Flight.limit = 160
Flight.sensorRadius = 2.6
-- Ranked AFK: seconds without any meaningful input change before the server
-- marks the racer DNF (see Race.server). Solo practice never uses this.
Flight.AFK_SECONDS = 10

export type Input = {turn: number, pitch: number, glide: boolean, brake: boolean, throttle: number}
export type Gate = {frame: CFrame, width: number, height: number, shortcut: boolean}
export type State = {
	position: Vector3, yaw: number, pitch: number, bank: number, speed: number, energy: number,
	gate: number, lap: number, clock: number, modeTime: number, mode: string, boost: number, slow: number,
	ward: number, missed: boolean, collision: number, lastPad: number, manual: boolean, throttle: number,
}
export type Sweep = (Vector3, Vector3) -> (Vector3?, Vector3?)

local function axis(value: any): number
	if type(value) ~= "number" or value ~= value or math.abs(value) == math.huge then return 0 end
	return math.clamp(value, -1, 1)
end

function Flight.input(turn: any, pitch: any, glide: any, brake: any, throttle: any?): Input
	return {turn = axis(turn), pitch = axis(pitch), glide = glide == true, brake = brake == true, throttle = axis(throttle)}
end

-- True when the new input differs meaningfully from the previous one. Holding the
-- stick still (or sending the same neutral packet) is not activity.
function Flight.inputChanged(previous: Input, next: Input): boolean
	return math.abs(next.turn - previous.turn) > 0.05
		or math.abs(next.pitch - previous.pitch) > 0.05
		or math.abs(next.throttle - previous.throttle) > 0.05
		or next.glide ~= previous.glide
		or next.brake ~= previous.brake
end

function Flight.isAfk(lastActive: number, now: number): boolean
	return now - lastActive >= Flight.AFK_SECONDS
end

-- True when any control is meaningfully engaged (holding throttle or the stick
-- counts as activity, even if the value does not change between packets).
function Flight.isActive(input: Input): boolean
	return math.abs(input.turn) > 0.05
		or math.abs(input.pitch) > 0.05
		or math.abs(input.throttle) > 0.05
		or input.glide
		or input.brake
end

function Flight.alpha(rate: number, dt: number): number
	return 1 - math.exp(-rate * dt)
end

function Flight.yawOf(direction: Vector3): number
	return math.atan2(-direction.X, -direction.Z)
end

local function angleDelta(target: number, current: number): number
	return (target - current + math.pi) % (2 * math.pi) - math.pi
end

function Flight.begin(frame: CFrame, manual: boolean?): State
	return {
		position = frame.Position, yaw = Flight.yawOf(frame.LookVector), pitch = 0, bank = 0, speed = 0, energy = 100,
		gate = 1, lap = 1, clock = 0, modeTime = 0, mode = if manual then "Ready" else "Takeoff", boost = 0, slow = 0, ward = 0,
		missed = false, collision = 0, lastPad = -30, manual = manual == true, throttle = 0,
	}
end

function Flight.frame(state: State): CFrame
	return CFrame.new(state.position) * CFrame.Angles(0, state.yaw, 0) *
		CFrame.Angles(state.pitch, 0, 0) * CFrame.Angles(0, 0, state.bank)
end

function Flight.crosses(from: Vector3, to: Vector3, gate: Gate): (boolean, boolean)
	local a = gate.frame:PointToObjectSpace(from)
	local b = gate.frame:PointToObjectSpace(to)
	-- In local space a racer approaches on the positive Z side of the plane.
	if a.Z <= 0 or b.Z > 0 then return false, false end
	local meet = a:Lerp(b, a.Z / (a.Z - b.Z))
	return true, math.abs(meet.X) <= gate.width * 0.5 and math.abs(meet.Y) <= gate.height * 0.5
end

function Flight.boost(state: State, seconds: number, cost: number): boolean
	if state.energy < cost or state.mode == "Landing" or state.mode == "Idle" or state.mode == "Ready" then return false end
	state.energy -= cost
	state.boost = math.max(state.boost, seconds)
	return true
end

function Flight.animation(state: State, input: Input): string
	if state.mode == "Ready" then return "Idle" end
	if state.mode ~= "Cruise" then return state.mode end
	if state.boost > 0 then return "Boost" end
	if state.pitch < -0.22 then return "Dive" end
	if state.bank < -0.18 then return "TurnLeft" end
	if state.bank > 0.18 then return "TurnRight" end
	if input.glide then return "Glide" end
	return "Cruise"
end

function Flight.step(state: State, input: Input, gates: {{Gate}}, sweep: Sweep?, landingPoint: Vector3?): string?
	local dt = Flight.stepTime
	if state.mode == "Idle" then return nil end
	if state.mode == "Ready" then
		if input.throttle <= 0 then return nil end
		state.mode, state.modeTime, state.throttle = "Takeoff", 0, 0.22
	end
	state.throttle = math.clamp(state.throttle + input.throttle * dt * 0.64, if state.manual then 0 else -1, 1)
	state.modeTime += dt
	state.boost = math.max(0, state.boost - dt)
	state.slow = math.max(0, state.slow - dt)
	state.ward = math.max(0, state.ward - dt)
	state.collision = math.max(0, state.collision - dt)
	local landing = state.mode == "Landing"
	if not landing then state.clock += dt end
	if state.mode == "Takeoff" and state.modeTime >= 1.75 then state.mode, state.modeTime = "Cruise", 0 end

	local active = gates[state.gate]
	local main = active[1]
	local forward = main.frame.LookVector
	local p = state.position
	local localZ = main.frame:PointToObjectSpace(p).Z
	-- A missed gate guides a continuous turn to its approach side.
	if state.missed and localZ > 55 then
		state.missed = false
	end
	local goal = if state.missed then main.frame.Position - forward * 83 else main.frame.Position + forward * 12
	local landingOffset = if landingPoint then landingPoint - p else Vector3.new(0, -0.2, 0) + Flight.frame(state).LookVector * 35
	local offset = if landing then landingOffset else goal - p
	local courseYaw = Flight.yawOf(offset)
	local steer = input.turn
	local headingError = angleDelta(courseYaw, state.yaw)
	local autoYaw = math.clamp(headingError * 2.25, -1.63, 1.63)
	local manualYaw = -steer * 1.62
	local authority = math.clamp(math.abs(steer) * 1.45, 0, 1)
	local yawRate = if landing then autoYaw * 0.67 elseif state.manual then manualYaw else autoYaw * (1 - authority) + manualYaw * authority
	state.yaw = (state.yaw + yawRate * dt + math.pi) % (2 * math.pi) - math.pi
	-- The camera uses an independently level horizon. Bank belongs to the mount.
	state.bank += (math.clamp(-yawRate * 0.44, -0.68, 0.68) - state.bank) * Flight.alpha(5.3, dt)

	local groundDistance = math.max(18, Vector3.new(offset.X, 0, offset.Z).Magnitude)
	local coursePitch = math.clamp(math.atan2(offset.Y, groundDistance) * 1.08, -0.47, 0.48)
	local pitchTarget = coursePitch * (1 - math.abs(input.pitch)) + 0.68 * input.pitch
	if state.manual then pitchTarget = 0.59 * input.pitch end
	if state.mode == "Takeoff" then pitchTarget = math.max(0.14, pitchTarget) end
	if landing then pitchTarget = math.max(-0.32, coursePitch) end
	state.pitch += (pitchTarget - state.pitch) * Flight.alpha(4.4, dt)
	local diving = math.max(0, -state.pitch)
	local targetSpeed = 91 + 47 * diving - 32 * math.max(0, state.pitch) - 17 * math.abs(yawRate)
	if state.manual and not landing then
		targetSpeed = 14 + 91 * state.throttle + 22 * diving - 13 * math.max(0, state.pitch) - 9 * math.abs(yawRate)
	elseif not landing then
		targetSpeed += 37 * state.throttle
	end
	if input.glide then targetSpeed -= 9 end
	if input.brake or state.missed then targetSpeed = math.min(targetSpeed, 53) end
	if state.manual and input.brake then targetSpeed = math.min(targetSpeed, 20) end
	if state.boost > 0 then targetSpeed += 50 end
	if state.slow > 0 then targetSpeed *= 0.73 end
	if state.collision > 0 then targetSpeed *= 0.48 end
	if landing then targetSpeed = math.min(49, math.max(0, landingOffset.Magnitude * 1.18 - 3)) * (1 - math.min(1, state.modeTime / 4)) end
	targetSpeed = math.clamp(targetSpeed, 0, Flight.maxSpeed)
	state.speed += (targetSpeed - state.speed) * Flight.alpha(if state.speed < targetSpeed then 1.8 else 2.5, dt)
	state.energy = math.min(100, state.energy + dt * (if input.glide then 19 else 8))

	local displacement = Flight.frame(state).LookVector * state.speed * dt
	local nextPosition = p + displacement
	if sweep and displacement.Magnitude > 0.01 then
		local safePosition, normal = sweep(p, displacement)
		if safePosition and normal then
			local remainder = nextPosition - safePosition
			local slide = remainder - normal * math.min(0, remainder:Dot(normal))
			state.collision = 0.36
			state.speed *= 0.74
			nextPosition = safePosition + slide * 0.2
		end
	end
	state.position = nextPosition
	if landing then
		if state.modeTime >= 3.65 then state.mode = "Idle"; return "landed" end
		return nil
	end
	for _, gate in active do
		local _, hit = Flight.crosses(p, nextPosition, gate)
		if hit then
			state.missed = false
			if gate.shortcut then
				state.energy = math.min(100, state.energy + 20)
				Flight.boost(state, 0.75, 0)
			end
			state.gate += 1
			if state.gate > #gates then
				state.gate = 1
				state.lap += 1
				if state.lap > Flight.laps then
					state.mode, state.modeTime, state.boost = "Landing", 0, 0
					return "finish"
				end
				return "lap"
			end
			return if gate.shortcut then "shortcut" else "gate"
		end
	end
	local crossed = Flight.crosses(p, nextPosition, main)
	if crossed and not state.missed then
		state.missed = true
		return "miss"
	end
	return nil
end

return Flight
