--!strict
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local Profile = require(script.Parent.Profile)

local Saves = {}
local storage = if RunService:IsStudio() then nil else DataStoreService:GetDataStore("VendavalPlayer_v1")
local leaseDuration = 115
local owner = HttpService:GenerateGUID(false)
local active: {[number]: boolean} = {}

function Saves.load(userId: number): (Profile.Data?, string?)
	if not storage then return Profile.read(nil), nil end
	local current = os.time()
	local ok, row = pcall(function()
		return storage:UpdateAsync(tostring(userId), function(stored)
			if stored and stored.owner and stored.owner ~= owner and (stored.untilAt or 0) > current then return nil end
			local profile = Profile.read(if stored then stored.profile else nil)
			return {owner = owner, untilAt = current + leaseDuration, profile = profile}
		end)
	end)
	if not ok or not row or row.owner ~= owner then return nil, "O progresso está indisponível. Tente entrar novamente." end
	active[userId] = true
	return Profile.read(row.profile), nil
end

function Saves.write(userId: number, data: Profile.Data, release: boolean): boolean
	if not storage then return true end
	if not active[userId] then return false end
	local captured = Profile.read(data)
	local ok, row = pcall(function()
		return storage:UpdateAsync(tostring(userId), function(stored)
			if not stored or stored.owner ~= owner then return nil end
			return {
				owner = if release then nil else owner,
				untilAt = if release then 0 else os.time() + leaseDuration,
				profile = captured,
			}
		end)
	end)
	if release or (ok and not row) then active[userId] = nil end
	return ok and row ~= nil
end

return Saves
