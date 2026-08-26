--!strict
--- Shapes for the hive tooling: what an experience sells and awards.
---
--- Declarations live in .hive.toml and are hand-edited. State lives in
--- .hive.lock and is written by the tool. Keeping them apart is what makes a
--- deletion detectable: drop a declaration and its lock entry is orphaned. It
--- also means a sync never rewrites .hive.toml, so its comments survive.
---
--- Environments are not here. They belong to .game.toml, read through
--- lune/common/game.luau, so one file defines every universe and place id.

export type Kind = "gamePasses" | "badges"

export type GamePass = {
	name: string,
	description: string?,
	price: number?,
	isForSale: boolean?,
	icon: string?,
}

export type Badge = {
	name: string,
	description: string?,
	isActive: boolean?,
	icon: string?,
}

export type Options = { badges: boolean?, output: string? }

export type Manifest = {
	options: Options?,
	gamePasses: { [string]: GamePass }?,
	badges: { [string]: Badge }?,
}

--- One id parked for reuse, named DeprecatedNN on the Roblox side.
export type Retired = { id: number, name: string }

export type EnvironmentLock = {
	gamePasses: { [string]: number },
	badges: { [string]: number },
	retiredGamePasses: { Retired },
	retiredBadges: { Retired },
}

export type Lock = { version: number?, [string]: any }

--- What one sync step would do, so `status` can print it without acting.
export type Action = "create" | "revive" | "update" | "retire"

export type Plan = {
	action: Action,
	kind: Kind,
	slug: string,
	id: number?,
	detail: string?,
}

return {}
