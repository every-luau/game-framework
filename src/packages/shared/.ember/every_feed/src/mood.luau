--!strict

export type Mood = "NEW" | "AWAY" | "BORED" | "FRUSTRATED" | "FLOW" | "CALM"

return table.freeze({
	New = "NEW" :: "NEW",
	Away = "AWAY" :: "AWAY",
	Bored = "BORED" :: "BORED",
	Frustrated = "FRUSTRATED" :: "FRUSTRATED",
	Flow = "FLOW" :: "FLOW",
	Calm = "CALM" :: "CALM",
})
