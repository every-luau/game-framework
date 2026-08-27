export type Tool = { enabled: boolean?, priority: number?, toolName: string }

const Tool = {}

function Tool.new<T>(metadata: T & Tool): T
	return metadata
end

return Tool
