--!strict
local Flight = require(script.Parent.Flight)
local Course = {}

function Course.markers(scene: Instance): ({{Flight.Gate}}, {BasePart}, BasePart, BasePart)
	local gates, pads = {}, {}
	for index = 1, 10 do
		local suffix = string.format("%02d", index)
		local main = scene:FindFirstChild("V3Gate" .. suffix, true) :: BasePart
		local shortcut = scene:FindFirstChild("V3Short" .. suffix, true) :: BasePart?
		local pad = scene:FindFirstChild("V3Pad" .. suffix, true) :: BasePart?
		if pad then table.insert(pads, pad) end
		local list = {{frame = main.CFrame, width = main.Size.X, height = main.Size.Y, shortcut = false}}
		if shortcut then
			table.insert(list, {frame = shortcut.CFrame, width = shortcut.Size.X, height = shortcut.Size.Y, shortcut = true})
		end
		table.insert(gates, list)
	end
	return gates, pads, scene:FindFirstChild("V3Start", true) :: BasePart, scene:FindFirstChild("V3Return", true) :: BasePart
end

function Course.sweep(scene: Instance): Flight.Sweep
	local cast = RaycastParams.new()
	cast.FilterType = Enum.RaycastFilterType.Include
	cast.FilterDescendantsInstances = {assert(scene:FindFirstChild("Obstáculos de pedra", true))}
	cast.RespectCanCollide = true
	return function(origin, displacement)
		local impact = workspace:Spherecast(origin, Flight.sensorRadius, displacement, cast)
		if not impact then return nil, nil end
		local safe = origin + displacement.Unit * math.max(0, impact.Distance - 0.09) + impact.Normal * 0.04
		return safe, impact.Normal
	end
end

return Course
