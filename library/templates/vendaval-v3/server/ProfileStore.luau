--!strict
-- Vendaval V3 profile store: lease + atomic receipts on top of DataStore.
-- Ports the V1 pattern (library/templates/vendaval/server/Saves.luau: UpdateAsync with
-- owner + leaseDuration = 115) to V3, and validates every profile with shared/Profile.
--
-- Rules:
-- * load() claims a lease (owner GUID + untilAt). Another live server never takes
--   over a leased row; a stale lease (server crashed) is reclaimed after 115 s.
-- * Profiles saved before versioning (no `version` field, raw profile as the row)
--   migrate on first load: they are validated, stamped version = 1 and re-wrapped.
--   A row whose version is present but != 1 is never overwritten (load fails with
--   "incompatível" instead of silently resetting progress).
-- * grantReceipt() persists the receipt mark AND the token grant inside a single
--   UpdateAsync transform, so a crash between grant and save can never double-grant.
--   PurchaseGranted is only returned by the caller after this succeeds.
-- * All DataStore calls retry with backoff (default 0.5 s, 1 s, 2 s).
--
-- Dual-environment: under Lune the Roblox services are nil and a fake datastore can
-- be injected via ProfileStore.new(fake, owner, delays); in Roblox it uses the real
-- DataStoreService unless running in Studio (no persistence, like V1 Saves).
local Profile = if script then require(game:GetService("ReplicatedStorage"):WaitForChild("VendavalV3Shared").Profile)
	else require("../shared/Profile")
local Receipts = if script then require(game:GetService("ReplicatedStorage"):WaitForChild("VendavalV3Shared").Receipts)
	else require("../shared/Receipts")

local DataStoreService = if script then game:GetService("DataStoreService") else nil
local HttpService = if script then game:GetService("HttpService") else nil
local RunService = if script then game:GetService("RunService") else nil

local ProfileStore = {}
ProfileStore.LEASE_SECONDS = 115
ProfileStore.DATASTORE_NAME = "VendavalConclave1"

export type Store = {
	datastore: any,
	owner: string,
	retryDelays: { number },
	active: { [number]: boolean },
	load: (self: Store, userId: number) -> (Profile.Data?, string?),
	write: (self: Store, userId: number, profile: Profile.Data, release: boolean?) -> boolean,
	grantReceipt: (
		self: Store,
		userId: number,
		receiptId: string,
		productId: number,
		products: { [string]: Receipts.Product }
	) -> (string, number, Profile.Data?),
}

local function sleep(seconds: number)
	if seconds > 0 then
		task.wait(seconds)
	end
end

local function wrapRow(store: Store, profile: Profile.Data, release: boolean): { [string]: any }
	return {
		owner = if release then nil else store.owner,
		untilAt = if release then 0 else os.time() + ProfileStore.LEASE_SECONDS,
		profile = Profile.sanitize(profile),
	}
end

-- Reads a stored row into a validated profile. Returns nil when the row must not
-- be taken over (live lease of another server, corrupt/future version, unknown shape).
local function rowProfile(store: Store, stored: any): Profile.Data?
	if type(stored) ~= "table" then
		return nil
	end
	if stored.owner ~= nil then
		if stored.owner ~= store.owner and (stored.untilAt or 0) > os.time() then
			return nil
		end
		local ok, profile = pcall(Profile.read, stored.profile)
		if not ok then
			return nil
		end
		return profile
	end
	if type(stored.looks) == "table" then
		-- Legacy row: the profile itself, without lease wrapper or version.
		local ok, profile = pcall(Profile.read, stored)
		if not ok then
			return nil
		end
		return profile
	end
	return nil
end

local function withRetry(store: Store, call: () -> (boolean, any)): (boolean, any)
	local delays = store.retryDelays
	for attempt = 1, #delays + 1 do
		local ok, result = call()
		if ok then
			return true, result
		end
		if attempt <= #delays then
			sleep(delays[attempt])
		end
	end
	return false, nil
end

function ProfileStore.new(datastore: any?, owner: string?, retryDelays: { number }?): Store
	local resolved: any = datastore
	if resolved == nil and script ~= nil and RunService ~= nil and not RunService:IsStudio() then
		resolved = (DataStoreService :: any):GetDataStore(ProfileStore.DATASTORE_NAME)
	end
	local resolvedOwner = owner or if script ~= nil and HttpService ~= nil
		then (HttpService :: any):GenerateGUID(false)
		else "lune-test"
	local store: Store = {
		datastore = resolved,
		owner = resolvedOwner,
		retryDelays = retryDelays or { 0.5, 1, 2 },
		active = {},
		load = function(self: Store, userId: number): (Profile.Data?, string?)
			if self.datastore == nil then
				self.active[userId] = true
				return Profile.new(), nil
			end
			local key = tostring(userId)
			local ok, row = withRetry(self, function(): (boolean, any)
				local success, value = pcall(function()
					return self.datastore:UpdateAsync(key, function(stored: any)
						if stored == nil then
							return wrapRow(self, Profile.new(), false)
						end
						local profile = rowProfile(self, stored)
						if not profile then
							return nil
						end
						return wrapRow(self, profile, false)
					end)
				end)
				return success, value
			end)
			if not ok then
				return nil, "Progresso temporariamente indisponível."
			end
			if type(row) ~= "table" or row.owner ~= self.owner then
				return nil, "Progresso em uso em outro servidor. Tente entrar novamente."
			end
			local parsedOk, profile = pcall(Profile.read, row.profile)
			if not parsedOk then
				return nil, "Progresso incompatível com esta versão."
			end
			self.active[userId] = true
			return profile, nil
		end,
		write = function(self: Store, userId: number, profile: Profile.Data, release: boolean?): boolean
			if self.datastore == nil then
				return true
			end
			if not self.active[userId] then
				return false
			end
			local key = tostring(userId)
			local doRelease = release == true
			local ok, row = withRetry(self, function(): (boolean, any)
				local success, value = pcall(function()
					return self.datastore:UpdateAsync(key, function(stored: any)
						if type(stored) ~= "table" or stored.owner ~= self.owner then
							return nil
						end
						return wrapRow(self, profile, doRelease)
					end)
				end)
				return success, value
			end)
			if doRelease or (ok and row == nil) then
				self.active[userId] = nil
			end
			if not ok or type(row) ~= "table" then
				return false
			end
			-- A transform aborted returns the stored row unchanged; only a row
			-- still owned by this server (or a released row) counts as written.
			return doRelease or row.owner == self.owner
		end,
		grantReceipt = function(
			self: Store,
			userId: number,
			receiptId: string,
			productId: number,
			products: { [string]: Receipts.Product }
		): (string, number, Profile.Data?)
			if self.datastore == nil or not self.active[userId] then
				return "unavailable", 0, nil
			end
			local key = tostring(userId)
			-- Pre-check: duplicate or unknown product needs no write at all.
			local preOk, preRow = withRetry(self, function(): (boolean, any)
				local success, value = pcall(function()
					return self.datastore:GetAsync(key)
				end)
				return success, value
			end)
			if not preOk then
				return "unavailable", 0, nil
			end
			local preProfile = rowProfile(self, preRow)
			if not preProfile then
				return "unavailable", 0, nil
			end
			if Profile.hasReceipt(preProfile, receiptId) then
				return "duplicate", 0, preProfile
			end
			local known = false
			for _, candidate in products do
				if candidate.id == productId and candidate.id > 0 then
					known = true
					break
				end
			end
			if not known then
				return "unknown", 0, preProfile
			end
			local preTokens = preProfile.tokens
			local ok, row = withRetry(self, function(): (boolean, any)
				local success, value = pcall(function()
					return self.datastore:UpdateAsync(key, function(stored: any)
						if type(stored) ~= "table" or stored.owner ~= self.owner then
							return nil
						end
						local current = rowProfile(self, stored)
						if not current then
							return nil
						end
						local outcome = Receipts.grant(current, receiptId, productId, products)
						if outcome ~= "granted" and outcome ~= "duplicate" then
							return nil
						end
						return wrapRow(self, current, false)
					end)
				end)
				return success, value
			end)
			if not ok or type(row) ~= "table" then
				return "unavailable", 0, nil
			end
			if row.owner ~= self.owner then
				return "unavailable", 0, nil
			end
			local parsedOk, updated = pcall(Profile.read, row.profile)
			if not parsedOk then
				return "unavailable", 0, nil
			end
			local granted = updated.tokens - preTokens
			if granted > 0 then
				return "granted", granted, updated
			end
			return "duplicate", 0, updated
		end,
	}
	return store
end

return ProfileStore
