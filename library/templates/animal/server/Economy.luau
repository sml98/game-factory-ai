--!strict
local Economy = {}

export type Profile = { version: number, coins: number, xp: number, owned: {[string]: boolean}, equipped: string }
Economy.items = {
	{ id = "solar", name = "Coroa Solar", price = 20, color = {255, 200, 95} },
	{ id = "mint", name = "Tiara Menta", price = 35, color = {87, 224, 190} },
	{ id = "orbit", name = "Halo Órbita", price = 55, color = {209, 141, 255} },
}

local function counter(n: any): number
	if type(n) == "number" and n == n then
		return math.clamp(math.floor(n), 0, 1000000)
	end
	return 0
end

function Economy.read(raw: any): Profile
	assert(raw == nil or (type(raw) == "table" and raw.version == 1), "Perfil incompatível")
	local profile: Profile = { version = 1, coins = 0, xp = 0, owned = {}, equipped = "" }
	if raw == nil then return profile end
	profile.coins = counter(raw.coins)
	profile.xp = counter(raw.xp)
	for _, item in Economy.items do
		if type(raw.owned) == "table" and raw.owned[item.id] == true then
			profile.owned[item.id] = true
			if raw.equipped == item.id then profile.equipped = item.id end
		end
	end
	return profile
end

function Economy.train(profile: Profile): Profile
	profile.coins = counter(profile.coins + 5)
	profile.xp = counter(profile.xp + 1)
	return profile
end

function Economy.selectStyle(profile: Profile, id: string): Profile
	for _, item in Economy.items do
		if item.id == id then
			if not profile.owned[id] then
				if profile.coins < item.price then return profile end
				profile.coins -= item.price
				profile.owned[id] = true
			end
			profile.equipped = id
			break
		end
	end
	return profile
end

function Economy.stage(profile: Profile): number
	if profile.xp >= 6 then return 3 end
	if profile.xp >= 3 then return 2 end
	return 1
end

function Economy.canVisit(profile: Profile): boolean
	return Economy.stage(profile) == 3
end

return Economy
