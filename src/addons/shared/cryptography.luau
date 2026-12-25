--!strict

--[=[
	@class Cryptography

	Re-exports the vendored `daily3014/cryptography` package under the shared
	alias, so Framework modules can `require("@addons/shared/cryptography")`
	instead of reaching into `packages/luau` directly.

	See `@luau/cryptography` (daily3014/cryptography) for the actual API:
	`.Hashing`, `.Checksums`, `.Utilities` (incl. `.CSPRNG`), `.Encryption`,
	`.Verification`.
]=]

return require("@luau/cryptography")
