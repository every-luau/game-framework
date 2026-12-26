--!strict

const Network = require("@pkg/network")
const Schema = require("@pkg/schema")

--[ CONSTANTS ]--

const TONES: { "trace" | "phase" | "success" | "warn" | "error" } = { "trace", "phase", "success", "warn", "error" }

--[ TYPES ]--

export type Tone = "trace" | "phase" | "success" | "warn" | "error"

export type Row = {
	key: string,
	tone: Tone,
	fields: { [string]: string },
	buttons: { string },
}

export type Graph = {
	name: string,
	value: number,
	tone: Tone?,
	unit: string?,
	range: { number }?,
	warnAt: number?,
	failAt: number?,
	warnBelow: number?,
	failBelow: number?,
}

export type Entry = {
	tone: Tone,
	scope: string,
	action: string,
	fields: { [string]: string },
}

--[ INTERNAL ]--

const name = Schema.string(1, 60)
const tone = Schema.enum(TONES)
const fields = Schema.map(name, Schema.string(0, 200), 0, 20)

--[=[
	@class DebugNetwork

	the remotes between the two halves of the debug, `@addons/server/debug` and
	`@addons/client/debug`. a game uses those, never this
]=]
return Network.define("Debug", {
	Access = Network.query(Schema.empty(), Schema.boolean()):client(),
	Watch = Network.reliable(Schema.boolean()):client(),
	Press = Network.reliable(Schema.struct({ key = name, button = name })):client(),

	Snapshot = Network.reliable(
		Schema.struct({
			rows = Schema.array(
				Schema.struct({ key = name, tone = tone, fields = fields, buttons = Schema.array(name, 0, 12) }),
				0,
				40
			),
			graphs = Schema.array(
				Schema.struct({
					name = name,
					value = Schema.number(),
					tone = Schema.optional(tone),
					unit = Schema.optional(Schema.string(0, 12)),
					range = Schema.optional(Schema.array(Schema.number(), 0, 2)),
					warnAt = Schema.optional(Schema.number()),
					failAt = Schema.optional(Schema.number()),
					warnBelow = Schema.optional(Schema.number()),
					failBelow = Schema.optional(Schema.number()),
				}),
				0,
				20
			),
		})
	):server(),

	Log = Network.reliable(
		Schema.struct({ tone = tone, scope = name, action = Schema.string(1, 200), fields = fields })
	):server(),
})
