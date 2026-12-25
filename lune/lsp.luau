--!strict
--- Refreshes the editor's private copies of the tools its extensions run.
---
---   embr run lsp
---
--- The larvae and luau-lsp extensions keep their helper processes alive for as
--- long as the window is open, which locks the binaries they launched. When
--- those are embr's shims in ~/.ember/bin, `embr install` cannot replace them and
--- dies with os error 32.
---
--- So the extensions point at copies embr does not manage, and this script keeps
--- those copies in step with the versions pinned in ember.toml:
---
---   larvae -> ~/.larvae/bin/larvae   (larvae.path)
---   rojo   -> ./.editor-bin/rojo     (luau-lsp.sourcemap.rojoPath)
---
--- Copying is skipped when a copy already reports the pinned version, so this
--- is safe to run with the editor open. It only has real work to do after a pin
--- changes, and then it needs the window closed (or the extension disabled).
---
--- Like every other script under lune/, this one is run straight by lune and is
--- never processed by larvae, so it is plain Luau: no `const`, no dialect.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local SUFFIX = if process.os == "windows" then ".exe" else ""

type Managed = {
	tool: string,
	binary: string,
	directory: string,
}

type Manifest = {
	tools: { [string]: string }?,
}

local function home(): string
	local value = process.env.USERPROFILE or process.env.HOME

	if not value or value == "" then
		error("neither USERPROFILE nor HOME is set", 0)
	end

	return (string.gsub(value, "\\", "/"))
end

--- The version `tool = "owner/name@version"` pins under [tools] in ember.toml.
local function pinnedVersion(manifest: Manifest, tool: string): string
	for _, pin in manifest.tools or {} do
		local owner, version = string.match(pin, "^(.-)@(.+)$")

		if owner == tool and version then
			return version
		end
	end

	error(`{tool} is not pinned under [tools] in ember.toml`, 0)
end

--- Whatever `<binary> --version` reports, or nil when it will not run.
local function versionOf(path: string): string?
	if not fs.isFile(path) then
		return nil
	end

	local result = process.exec(path, { "--version" })

	if not result.ok then
		return nil
	end

	-- output looks like "larvae 0.6.0" or "Rojo 7.6.1"
	return string.match(result.stdout, "([%d][%d%.]*)%s*$")
end

local function refresh(manifest: Manifest, entry: Managed): boolean
	local version = pinnedVersion(manifest, entry.tool)
	local slug = string.gsub(entry.tool, "/", "_")

	local source = `{home()}/.ember/tools/{slug}/{version}/{entry.binary}{SUFFIX}`
	local target = `{entry.directory}/{entry.binary}{SUFFIX}`

	if versionOf(target) == version then
		print(`{entry.binary} {version} is already current at {target}`)
		return true
	end

	if not fs.isFile(source) then
		error(`{source} is missing; run \`embr install\` first`, 0)
	end

	if not fs.isDir(entry.directory) then
		fs.writeDir(entry.directory)
	end

	if not pcall(fs.copy, source, target, true) then
		-- Windows will not replace a running executable, and the extension
		-- holds this one open for the life of the window.
		stdio.ewrite(
			table.concat({
				`could not replace {target}: the editor is running it.`,
				"Close the window (or disable the extension), run this again, then reopen.",
				"",
			}, "\n")
		)

		return false
	end

	print(`copied {entry.binary} {version} to {target}`)

	return true
end

local function run()
	local manifest = serde.decode("toml", fs.readFile("ember.toml")) :: Manifest

	local managed: { Managed } = {
		{ tool = "larvae-luau/larvae", binary = "larvae", directory = `{home()}/.larvae/bin` },
		{ tool = "rojo-rbx/rojo", binary = "rojo", directory = "./.editor-bin" },
	}

	local failed = false

	for _, entry in managed do
		if not refresh(manifest, entry) then
			failed = true
		end
	end

	if failed then
		error("some copies are stale; see above", 0)
	end
end

local ok, failure = pcall(run)

if not ok then
	stdio.ewrite(tostring(failure) .. "\n")
	process.exit(1)
end
