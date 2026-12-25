--!strict
--- Shows what a sync would do. Changes nothing.

local project = require("../core/project")
local report = require("../core/report")

return function(self: project.Project)
	report.plan(project.plan(self))
end
