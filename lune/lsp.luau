--!strict
--- Refreshes the editor's private copy of larvae.
---
---   lpm run lsp
---
--- The larvae VS Code extension keeps its language server running for as long
--- as the window is open, which locks the binary it launched. When that binary
--- is lpm's shim, `lpm install` cannot replace it and dies with os error 32.
---
--- So the extension points at a copy lpm does not manage, and this script keeps
--- that copy in step with the version pinned in lpm.toml. Run it after bumping
--- larvae, with the editor closed or right before reloading the window.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local TOOL = "larvae-luau/larvae"

local function home(): string
	local value = process.env.USERPROFILE or process.env.HOME

	if not value or value == "" then
		error("neither USERPROFILE nor HOME is set", 0)
	end

	return (string.gsub(value, "\\", "/"))
end

local function pinnedVersion(): string
	local manifest = serde.decode("toml", fs.readFile("lpm.toml")) :: { tools: { [string]: string }? }

	for _, pin in manifest.tools or {} do
		local owner, version = string.match(pin, "^(.-)@(.+)$")

		if owner == TOOL and version then
			return version
		end
	end

	error(`{TOOL} is not pinned under [tools] in lpm.toml`, 0)
end

local function run()
	local version = pinnedVersion()
	local suffix = if process.os == "windows" then ".exe" else ""
	local slug = string.gsub(TOOL, "/", "_")

	local source = `{home()}/.lpm/tools/{slug}/{version}/larvae{suffix}`
	local directory = `{home()}/.larvae-lsp`
	local target = `{directory}/larvae{suffix}`

	if not fs.isFile(source) then
		error(`{source} is missing; run \`lpm install\` first`, 0)
	end

	if not fs.isDir(directory) then
		fs.writeDir(directory)
	end

	local copied = pcall(fs.copy, source, target, true)

	if not copied then
		-- Windows will not replace a running executable, and the extension holds
		-- this one open for the life of the window.
		error(
			table.concat(
				{
					`could not replace {target}: the editor is running it.`,
					"Close the window (or disable the larvae extension), run this again,",
					"then reopen. The copy only needs refreshing when the pin changes.",
				},
				"\n"
			),
			0
		)
	end

	print(`copied larvae {version} to {target}`)
	print("set larvae.path to it in your editor, then reload the window")
end

local ok, failure = pcall(run)

if not ok then
	stdio.ewrite(tostring(failure) .. "\n")
	process.exit(1)
end
