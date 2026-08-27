export type Lifecycle = { enabled: boolean?, priority: number? }

const Lifecycle = {}

function Lifecycle.new<T>(metadata: T & Lifecycle): T
	return metadata
end

return Lifecycle
