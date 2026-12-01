--!strict
local Catalog = if script then require(game:GetService("ReplicatedStorage").VendavalShared.Catalog) else require("../shared/Catalog")

local Profile = {}
export type Dragon = {name: string, personality: string, primary: string, accent: string, slots: {[string]: string}}
export type Data = {version: number, active: string, dragons: {[string]: Dragon}, owned: {[string]: boolean}, tokens: number, rating: number, ranked: number, wins: number, best: number}
export type Result = {id: number, rating: number, time: number?}

local function numberIn(value: any, low: number, high: number, fallback: number): number
	if type(value) ~= "number" or value ~= value then return fallback end
	return math.clamp(math.floor(value), low, high)
end

local function member(value: any, options: {{id: string, label: string}}, fallback: string): string
	for _, item in options do if item.id == value then return item.id end end
	return fallback
end

function Profile.read(raw: any): Data
	assert(raw == nil or (type(raw) == "table" and raw.version == 1), "Perfil do Vendaval incompatível")
	local profile: Data = {
		version = 1, active = "serpentino", dragons = {}, owned = {}, tokens = 0, rating = 1000, ranked = 0, wins = 0, best = 0,
	}
	for index, style in Catalog.styles do
		profile.dragons[style.id] = {
			name = Catalog.presetNames[index], personality = Catalog.personalities[index].id,
			primary = Catalog.colors[index].id, accent = "ouro", slots = table.clone(Catalog.defaults),
		}
	end
	if raw == nil then return profile end
	profile.active = member(raw.active, Catalog.styles, profile.active)
	profile.tokens = numberIn(raw.tokens, 0, 1000000, 0)
	profile.rating = numberIn(raw.rating, 100, 5000, 1000)
	profile.ranked = numberIn(raw.ranked, 0, 1000000, 0)
	profile.wins = numberIn(raw.wins, 0, profile.ranked, 0)
	profile.best = numberIn(raw.best, 0, 54000, 0)
	for _, item in Catalog.items do
		if item.cost ~= 0 and type(raw.owned) == "table" and raw.owned[item.id] == true then profile.owned[item.id] = true end
	end
	if type(raw.dragons) == "table" then
		for style, dragon in profile.dragons do
			local entry = raw.dragons[style]
			if type(entry) == "table" then
				if type(entry.name) == "string" and #entry.name <= 80 then dragon.name = entry.name end
				dragon.personality = member(entry.personality, Catalog.personalities, dragon.personality)
				if type(entry.primary) == "string" and Catalog.palette[entry.primary] then dragon.primary = entry.primary end
				if type(entry.accent) == "string" and Catalog.palette[entry.accent] then dragon.accent = entry.accent end
				if type(entry.slots) == "table" then
					for slot in dragon.slots do
						local choice = if type(entry.slots[slot]) == "string" then Catalog.byId[entry.slots[slot]] else nil
						if choice and choice.slot == slot then dragon.slots[slot] = choice.id end
					end
				end
			end
		end
	end
	return profile
end

function Profile.has(profile: Data, market: {[string]: boolean}, item: Catalog.Item): boolean
	if item.grants then
		for _, id in item.grants do if not Profile.has(profile, market, Catalog.byId[id]) then return false end end
		return true
	end
	return item.cost == 0 or profile.owned[item.id] == true or market[item.id] == true
end

function Profile.unlock(profile: Data, market: {[string]: boolean}, item: Catalog.Item): boolean
	if item.cost <= 0 or profile.tokens < item.cost or Profile.has(profile, market, item) then return false end
	profile.tokens -= item.cost
	if item.grants then
		for _, id in item.grants do profile.owned[id] = true end
	else
		profile.owned[item.id] = true
	end
	return true
end

function Profile.usable(profile: Data, market: {[string]: boolean}, slot: string): string
	local id = profile.dragons[profile.active].slots[slot]
	local item = Catalog.byId[id]
	return if item and Profile.has(profile, market, item) then id else Catalog.defaults[slot]
end

function Profile.rank(results: {Result}, current: Result): number
	if #results < 2 then return 0 end
	local finishers = 0
	for _, result in results do if result.time then finishers += 1 end end
	if finishers == 0 then return 0 end
	local adjustment = 0
	for _, rival in results do
		if rival.id ~= current.id then
			local actual = 0.5
			local timeA, timeB = current.time, rival.time
			if timeA and timeB then
				if timeA < timeB then actual = 1 elseif timeA > timeB then actual = 0 end
			elseif timeA then actual = 1 elseif timeB then actual = 0 end
			local expected = 1 / (1 + 10 ^ ((rival.rating - current.rating) / 400))
			adjustment += actual - expected
		end
	end
	return math.round(32 * adjustment / (#results - 1))
end

function Profile.record(profile: Data, ms: number?, ranked: boolean, points: number, won: boolean, shortcut: boolean)
	if ms and (profile.best == 0 or ms < profile.best) then profile.best = ms end
	if not ranked then return end
	profile.ranked += 1
	profile.rating = math.clamp(profile.rating + points, 100, 5000)
	if ms then
		profile.tokens = math.min(1000000, profile.tokens + (if won then 30 else 22))
		if won then profile.wins += 1 end
		if shortcut then profile.owned["rastro-nevoa"] = true end
	end
	if profile.rating >= 1100 then profile.owned.tempestade = true end
end

return Profile
