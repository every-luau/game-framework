--!strict
--- Deletes everything the build writes.
---
---   embr run clean
---
--- larvae never prunes dist/, so `dev` and `build` run this first: a file
--- deleted or renamed in src/ would otherwise live on in the game.
---
--- Like every other script under lune/, this one is run straight by lune and is
--- never processed by larvae, so it is plain Luau: no `const`, no dialect.

local fs = require("@lune/fs")

for _, path in { "dist", ".larvae", ".places" } do
	if fs.isDir(path) then
		fs.removeDir(path)
	end
end

for _, path in { "default.project.json", "sourcemap.json", "game.rbxl" } do
	if fs.isFile(path) then
		fs.removeFile(path)
	end
end
