export type Controller = { enabled: boolean?, priority: number? }

const Controller = {}

function Controller.new<T>(metadata: T & Controller): T
	return metadata
end

return Controller
