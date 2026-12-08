--!strict
-- Vendaval V3 profile validation (pure: no Instances, no DataStore, safe under Lune).
-- Mirrors the V1 pattern (library/templates/vendaval/server/Profile.luau: version 1,
-- counters clamped to 0..1_000_000) and the animal template Economy.read.
--
-- Migration note: profiles saved before this change have NO version field. read()
-- accepts version == nil (legacy) and stamps version = 1 on save. A version that is
-- present but different from 1 is rejected (assert), so a future format is never
-- silently overwritten with a fresh profile.
local Profile = {}

Profile.VERSION = 1
Profile.MAX_TOKENS = 1000000
Profile.MAX_RATING = 5000
Profile.MIN_RATING = 100
Profile.MAX_RECEIPTS = 200
Profile.SPECIES = { fire = true, ice = true, storm = true }
Profile.TEMPERAMENTS = { Sereno = true, Ousado = true, Curioso = true }
Profile.EGG_STAGES = { egg = true, baby = true, juvenile = true }
Profile.WING_LEVELS = 4

export type EggProgress = { owned: boolean, progress: number, stage: string }
export type Look = { name: string, temperament: string, saddle: string, skin: string? }
export type Data = {
	version: number,
	active: string, looks: { [string]: Look }, owned: { [string]: boolean }, tokens: number,
	rating: number, wins: number, best: number, outfit: string?,
	eggs: { [string]: EggProgress }?, activePet: string?, wings: string?,
	wingLevel: number?, wingPalette: string?, receipts: { [string]: number }?,
}

local function counter(value: any, low: number, high: number, fallback: number): number
	if type(value) ~= "number" or value ~= value then
		return fallback
	end
	return math.clamp(math.floor(value), low, high)
end

local function member(value: any, allowed: { [string]: boolean }, fallback: string): string
	if type(value) == "string" and allowed[value] then
		return value
	end
	return fallback
end

local function cleanName(value: any, fallback: string): string
	if type(value) == "string" and #value >= 1 and #value <= 80 then
		return value
	end
	return fallback
end

function Profile.new(): Data
	local looks = {}
	for species, fallback in { fire = "Ignivar", ice = "Nevárion", storm = "Vorak" } do
		looks[species] = { name = fallback, temperament = "Sereno", saddle = "couro", skin = "original" }
	end
	return {
		version = Profile.VERSION,
		active = "fire", looks = looks, owned = { couro = true }, tokens = 0, rating = 1000, wins = 0, best = 0,
		eggs = {}, activePet = nil, wings = "none", wingLevel = 1, wingPalette = "default", receipts = {},
	}
end

-- Normalizes receipts into { receiptId -> grantedAt (unix seconds) }.
-- Legacy shapes: { [id] = true } (boolean) and { id, id, ... } (array) both migrate
-- to timestamp 0, so they are pruned first and never re-granted while present.
local function cleanReceipts(raw: any): { [string]: number }
	local receipts: { [string]: number } = {}
	if type(raw) ~= "table" then
		return receipts
	end
	for key, value in raw do
		if type(key) == "string" and key ~= "" then
			receipts[key] = if type(value) == "number" then counter(value, 0, 4102444800, 0) else 0
		elseif type(key) == "number" and type(value) == "string" and value ~= "" then
			receipts[value] = 0
		end
	end
	return receipts
end

function Profile.pruneReceipts(profile: Data)
	local receipts = profile.receipts or {}
	local ids = {}
	for id in receipts do
		table.insert(ids, id)
	end
	if #ids <= Profile.MAX_RECEIPTS then
		profile.receipts = receipts
		return
	end
	table.sort(ids, function(a, b) return (receipts[a] or 0) > (receipts[b] or 0) end)
	local kept: { [string]: number } = {}
	for i = 1, Profile.MAX_RECEIPTS do
		kept[ids[i]] = receipts[ids[i]]
	end
	profile.receipts = kept
end

function Profile.hasReceipt(profile: Data, receiptId: string): boolean
	local receipts = profile.receipts
	return receipts ~= nil and receipts[receiptId] ~= nil
end

function Profile.addReceipt(profile: Data, receiptId: string, grantedAt: number)
	profile.receipts = profile.receipts or {}
	profile.receipts[receiptId] = counter(grantedAt, 0, 4102444800, 0)
	Profile.pruneReceipts(profile)
end

function Profile.read(raw: any): Data
	assert(raw == nil or (type(raw) == "table" and (raw.version == nil or raw.version == Profile.VERSION)),
		"Perfil do Vendaval V3 incompatível")
	local profile = Profile.new()
	if raw == nil then
		return profile
	end
	profile.active = member(raw.active, Profile.SPECIES, "fire")
	profile.tokens = counter(raw.tokens, 0, Profile.MAX_TOKENS, 0)
	profile.rating = counter(raw.rating, Profile.MIN_RATING, Profile.MAX_RATING, 1000)
	profile.wins = counter(raw.wins, 0, Profile.MAX_TOKENS, 0)
	profile.best = counter(raw.best, 0, 54000, 0)
	if type(raw.owned) == "table" then
		for key, value in raw.owned do
			if type(key) == "string" and value == true then
				profile.owned[key] = true
			end
		end
	end
	if type(raw.looks) == "table" then
		for species, look in profile.looks do
			local entry = raw.looks[species]
			if type(entry) == "table" then
				look.name = cleanName(entry.name, look.name)
				look.temperament = member(entry.temperament, Profile.TEMPERAMENTS, look.temperament)
				if type(entry.saddle) == "string" and #entry.saddle <= 40 then
					look.saddle = entry.saddle
				end
				if type(entry.skin) == "string" and #entry.skin <= 40 then
					look.skin = entry.skin
				end
			end
		end
	end
	if type(raw.outfit) == "string" and #raw.outfit <= 40 then
		profile.outfit = raw.outfit
	end
	if type(raw.eggs) == "table" then
		local eggs: { [string]: EggProgress } = {}
		for key, entry in raw.eggs do
			if type(key) == "string" and type(entry) == "table" and entry.owned == true then
				eggs[key] = {
					owned = true,
					progress = counter(entry.progress, 0, 100, 0),
					stage = member(entry.stage, Profile.EGG_STAGES, "egg"),
				}
			end
		end
		profile.eggs = eggs
	end
	if type(raw.activePet) == "string" and Profile.SPECIES[raw.activePet] then
		profile.activePet = raw.activePet
	end
	if type(raw.wings) == "string" and #raw.wings <= 40 then
		profile.wings = raw.wings
	end
	profile.wingLevel = counter(raw.wingLevel, 1, Profile.WING_LEVELS, 1)
	if type(raw.wingPalette) == "string" and #raw.wingPalette <= 40 then
		profile.wingPalette = raw.wingPalette
	end
	profile.receipts = cleanReceipts(raw.receipts)
	Profile.pruneReceipts(profile)
	return profile
end

-- Re-validates a live profile before save (same rules as read, keeps the shape).
function Profile.sanitize(profile: Data): Data
	return Profile.read(profile)
end

return Profile
