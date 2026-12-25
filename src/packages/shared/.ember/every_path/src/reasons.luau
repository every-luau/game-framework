--!strict

export type Status = "READY" | "WAITING" | "WALKING" | "ARRIVED" | "FAILED"
export type Reason = "NO_PATH" | "TOO_FAR" | "STUCK" | "GONE" | "STOPPED" | "ERRORED"

const Status = table.freeze({
	Ready = "READY" :: "READY",
	Waiting = "WAITING" :: "WAITING",
	Walking = "WALKING" :: "WALKING",
	Arrived = "ARRIVED" :: "ARRIVED",
	Failed = "FAILED" :: "FAILED",
})

const Reason = table.freeze({
	NoPath = "NO_PATH" :: "NO_PATH",
	TooFar = "TOO_FAR" :: "TOO_FAR",
	Stuck = "STUCK" :: "STUCK",
	Gone = "GONE" :: "GONE",
	Stopped = "STOPPED" :: "STOPPED",
	Errored = "ERRORED" :: "ERRORED",
})

return table.freeze({
	Status = Status,
	Reason = Reason,
})
