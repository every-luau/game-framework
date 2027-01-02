--!strict
--- Kona, made to run on Lune. Nothing else requires `vendor/kona`, so another library
--- can take its place here.

local process = require("@lune/process")
local stdio = require("@lune/stdio")
local task = require("@lune/task")

local Command = require("../vendor/kona/core/Command")
local RuntimeAdapter = require("../vendor/kona/adapters/RuntimeAdapter")
local Schema = require("../vendor/kona/core/Schema")
local Style = require("../vendor/kona/tui/Style")

local function get_env(name: string): string?
	return process.env[name]
end

local function has_colors(): boolean
	return (get_env("NO_COLOR") or "") == "" and get_env("TERM") ~= "dumb" and get_env("CI") == nil
end

local function adapter(arguments: { string }): RuntimeAdapter.RuntimeAdapter
	local colors = has_colors()

	return {
		runtimeName = "lune",
		capabilities = RuntimeAdapter.createCapabilities({ ansi = colors }),

		getArgs = function()
			return arguments
		end,
		getEnv = get_env,
		cwd = function()
			return process.cwd
		end,
		exit = function(code: number)
			process.exit(code)
		end,

		writeStdout = stdio.write,
		writeStderr = stdio.ewrite,
		isStdoutTTY = function()
			return colors
		end,
		isStderrTTY = function()
			return colors
		end,
		getTerminalSize = function()
			return RuntimeAdapter.DEFAULT_TERMINAL_SIZE
		end,

		readLine = function()
			return nil
		end,
		setRawMode = function()
			return false
		end,
		readRawByte = function()
			return nil
		end,

		spawn = function(callback: () -> ())
			return task.spawn(callback)
		end,
		wait = function(seconds: number?)
			return task.wait(seconds)
		end,
	}
end

return table.freeze({
	Command = Command,
	adapter = adapter,
	string = Schema.string,
	boolean = Schema.boolean,
	style = Style.fromAdapter(adapter({})),
})
