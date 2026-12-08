--!strict
-- Pure Robux receipt rules for Vendaval V3 (no Instances, no DataStore, safe under Lune).
-- The grant itself must run inside a DataStore UpdateAsync transform (see
-- server/ProfileStore.grantReceipt) so the receipt mark and the token grant are
-- persisted atomically. This module only decides, it never persists.
-- Idempotency: granting the same receipt twice grants tokens exactly once.
-- Dual require: in Roblox the module lives under VendavalV3Shared, under Lune it is
-- required by relative path (same idiom as shared/Flight.luau).
local Profile = if script then require(script.Parent.Profile) else require("./Profile")

local Receipts = {}

export type Product = { id: number, tokens: number }

-- Returns ("granted" | "duplicate" | "unknown", tokensGranted).
function Receipts.grant(profile: Profile.Data, receiptId: string, productId: number, products: { [string]: Product }): (string, number)
	if receiptId == "" then
		return "unknown", 0
	end
	if Profile.hasReceipt(profile, receiptId) then
		return "duplicate", 0
	end
	local product: Product? = nil
	for _, candidate in products do
		if candidate.id == productId then
			product = candidate
			break
		end
	end
	if not product or product.id <= 0 then
		return "unknown", 0
	end
	local granted = math.clamp(math.floor(product.tokens), 0, Profile.MAX_TOKENS)
	Profile.addReceipt(profile, receiptId, os.time())
	profile.tokens = math.clamp(profile.tokens + granted, 0, Profile.MAX_TOKENS)
	return "granted", granted
end

return Receipts
