--!strict
--- Writes `sourcemap.json`, which gives luau-lsp the type of everything in the game:
--- the files of the project, and what every-plugin saw in Studio.
---
---   embr run sourcemap
---
--- The editor runs it each time a file is made or deleted.

local shell = require("./core/shell")
local tree = require("./core/tree")

shell.main(tree.write_sourcemap)
