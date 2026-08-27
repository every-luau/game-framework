export type Canvas = { enabled: boolean?, priority: number?, guiName: string }

const Canvas = {}

function Canvas.new<T>(metadata: T & Canvas): T
	return metadata
end

return Canvas
