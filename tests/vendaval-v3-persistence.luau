-- Lune test: Vendaval V3 persistence rules (Profile.read, Receipts.grant,
-- ProfileStore lease/migration/atomic receipt) against a fake DataStore.
-- Run: lune run tests/vendaval-v3-persistence.luau
local Profile = require("../library/templates/vendaval-v3/shared/Profile")
local Receipts = require("../library/templates/vendaval-v3/shared/Receipts")
local ProfileStore = require("../library/templates/vendaval-v3/server/ProfileStore")

local PRODUCTS = {
	tokens_60 = { id = 1001, tokens = 60 },
	tokens_180 = { id = 1002, tokens = 180 },
}

local function fakeStore(failUpdate: boolean?)
	local data = {}
	local store = {}
	function store:GetAsync(key)
		return data[key]
	end
	function store:UpdateAsync(key, fn)
		if failUpdate then
			error("datastore down")
		end
		local newValue = fn(data[key])
		if newValue ~= nil then
			data[key] = newValue
		end
		return data[key]
	end
	store._data = data
	return store
end

-- Profile.read: defaults, clamps, legacy migration, future version rejected.
local fresh = Profile.read(nil)
assert(fresh.version == 1 and fresh.tokens == 0 and fresh.rating == 1000 and fresh.active == "fire")
local clamped = Profile.read({ version = 1, tokens = -50, rating = 99999, wins = 1 / 0, best = -3 })
assert(clamped.tokens == 0 and clamped.rating == 5000 and clamped.wins == 0 and clamped.best == 0)
local legacy = Profile.read({ looks = { fire = { name = "Velho", temperament = "Ousado", saddle = "couro" } }, tokens = 2000000 })
assert(legacy.version == 1 and legacy.tokens == 1000000 and legacy.looks.fire.name == "Velho")
assert(not pcall(Profile.read, { version = 2, tokens = 0 }), "future version must be rejected, never reset")

-- Receipts.grant: pure rules (duplicate / unknown / grant once).
local profile = Profile.new()
local outcome, granted = Receipts.grant(profile, "r1", 1001, PRODUCTS)
assert(outcome == "granted" and granted == 60 and profile.tokens == 60)
outcome, granted = Receipts.grant(profile, "r1", 1001, PRODUCTS)
assert(outcome == "duplicate" and granted == 0 and profile.tokens == 60, "same receipt must never double-grant")
outcome, granted = Receipts.grant(profile, "r2", 9999, PRODUCTS)
assert(outcome == "unknown" and granted == 0 and profile.tokens == 60)

-- ProfileStore: load / write round-trip through the fake DataStore.
local fake = fakeStore()
local store = ProfileStore.new(fake, "owner-a", {})
local loaded, loadErr = store:load(111)
assert(loaded ~= nil and loadErr == nil and loaded.version == 1, "fresh load returns a new profile")
loaded.tokens = 120
assert(store:write(111, loaded, false), "write persists")
local reloaded = store:load(111)
assert(reloaded ~= nil and reloaded.tokens == 120, "reload returns the saved tokens")

-- grantReceipt: atomic grant, duplicate, unknown product.
local result, amount, updated = store:grantReceipt(111, "buy-1", 1001, PRODUCTS)
assert(result == "granted" and amount == 60 and updated ~= nil and updated.tokens == 180)
result, amount = store:grantReceipt(111, "buy-1", 1001, PRODUCTS)
assert(result == "duplicate" and amount == 0, "second grant of the same receipt is a duplicate")
local afterDup = store:load(111)
assert(afterDup ~= nil and afterDup.tokens == 180, "duplicate grant adds no tokens")
result, amount = store:grantReceipt(111, "buy-2", 4242, PRODUCTS)
assert(result == "unknown" and amount == 0)
local afterUnknown = store:load(111)
assert(afterUnknown ~= nil and afterUnknown.tokens == 180, "unknown product writes nothing")

-- Lease: a second server cannot take over a live lease, but can after expiry.
local storeB = ProfileStore.new(fake, "owner-b", {})
local stolen, stealErr = storeB:load(111)
assert(stolen == nil and stealErr ~= nil, "live lease must not be taken over")
fake._data["111"].untilAt = os.time() - 1
local reclaimed = storeB:load(111)
assert(reclaimed ~= nil and reclaimed.tokens == 180, "expired lease is reclaimable")

-- Legacy row migration through the store: raw profile without version or lease.
local fakeLegacy = fakeStore()
fakeLegacy._data["222"] = { looks = { fire = { name = "Antigo", temperament = "Sereno", saddle = "couro" } }, tokens = 42 }
local storeLegacy = ProfileStore.new(fakeLegacy, "owner-a", {})
local migrated = storeLegacy:load(222)
assert(migrated ~= nil and migrated.version == 1 and migrated.tokens == 42 and migrated.looks.fire.name == "Antigo")
assert(fakeLegacy._data["222"].owner == "owner-a", "migrated row is wrapped with a lease")

-- Future-version row is never overwritten.
local fakeFuture = fakeStore()
fakeFuture._data["333"] = { version = 2, tokens = 5 }
local storeFuture = ProfileStore.new(fakeFuture, "owner-a", {})
local futureLoaded, futureErr = storeFuture:load(333)
assert(futureLoaded == nil and futureErr ~= nil, "future version must fail load, not reset progress")
assert(fakeFuture._data["333"].version == 2, "future-version row is left untouched")

-- Failing DataStore: load fails (no silent fresh profile) and grant is unavailable.
local failing = fakeStore(true)
local storeFail = ProfileStore.new(failing, "owner-a", {})
local failedLoad = storeFail:load(444)
assert(failedLoad == nil, "failed load must not hand out a fresh profile")
local failResult = storeFail:grantReceipt(444, "buy-9", 1001, PRODUCTS)
assert(failResult == "unavailable", "failed grant must be NotProcessedYet, never PurchaseGranted")

-- Receipt pruning: 205 grants keep at most 200 receipts.
local fakeMany = fakeStore()
local storeMany = ProfileStore.new(fakeMany, "owner-a", {})
storeMany:load(555)
for i = 1, 205 do
	local r = storeMany:grantReceipt(555, "bulk-" .. i, 1001, PRODUCTS)
	assert(r == "granted", "bulk grant " .. i .. " must succeed")
end
local many = storeMany:load(555)
local receiptCount = 0
for _ in many.receipts do
	receiptCount += 1
end
assert(receiptCount <= Profile.MAX_RECEIPTS, "receipts are pruned to the cap")
assert(many.tokens == 205 * 60, "bulk grants sum exactly once each")

print("Vendaval V3 persistence: validation, lease, migration, atomic receipts and failure paths verified.")
