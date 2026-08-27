export type Service = { enabled: boolean?, priority: number? }

const Service = {}

function Service.new<T>(metadata: T & Service): T
	return metadata
end

return Service
