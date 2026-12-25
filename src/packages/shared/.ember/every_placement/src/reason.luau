--!strict

export type Reason =
	"INVALID"
	| "MISSING"
	| "OUTSIDE"
	| "TOO_HIGH"
	| "OFF_GRID"
	| "OVERLAP"
	| "FLOATING"
	| "SUPPORTS"
	| "REFUSED"

return table.freeze({
	Invalid = "INVALID" :: "INVALID",
	Missing = "MISSING" :: "MISSING",
	Outside = "OUTSIDE" :: "OUTSIDE",
	TooHigh = "TOO_HIGH" :: "TOO_HIGH",
	OffGrid = "OFF_GRID" :: "OFF_GRID",
	Overlap = "OVERLAP" :: "OVERLAP",
	Floating = "FLOATING" :: "FLOATING",
	Supports = "SUPPORTS" :: "SUPPORTS",
	Refused = "REFUSED" :: "REFUSED",
})
