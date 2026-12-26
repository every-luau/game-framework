--!strict

local net = require("@lune/net")
local serde = require("@lune/serde")

local key = require("./key")
local manifest = require("./manifest")

export type News = { [string]: string }

local SECRET = "DISCORD_WEBHOOK"
local LONGEST_TITLE = 256
local LONGEST_TEXT = 4096
local LONGEST_MESSAGE = 2000

local HIDDEN = { chore = true, ci = true, test = true, docs = true, refactor = true, build = true, style = true }

local discord = { SECRET = SECRET }

local function cut(text: string, longest: number): string
	if (utf8.len(text) or #text) <= longest then
		return text
	end

	local last = utf8.offset(text, longest) or longest
	return `{string.sub(text, 1, last - 1)}…`
end

--[=[
	@within discord
	@function webhooks
	@param secret string
	@return (string?, { [string]: string })

	Reads the secret: one URL for every channel, or `players=URL staff=URL`.
]=]
function discord.webhooks(secret: string): (string?, { [string]: string })
	local every: string? = nil
	local named: { [string]: string } = {}

	for word in string.gmatch(secret, "%S+") do
		local name, url = string.match(word, "^([%w_]+)=(https://.+)$")
		if name and url then
			named[name] = url
		elseif string.match(word, "^https://") then
			every = word
		else
			error(`{SECRET} must be a URL, or name=URL for each channel of {manifest.FILE}`, 0)
		end
	end

	return every, named
end

--[=[
	@within discord
	@function changes
	@param messages { string } -- of the commits
	@return string

	What players may care about: features and fixes, without the prefix of the commit.
]=]
function discord.changes(messages: { string }): string
	local lines = {}
	for _, message in messages do
		local subject = string.match(message, "^[^\r\n]*") or ""
		local kind, rest = string.match(subject, "^(%a+)%b():%s*(.+)$")

		if not kind then
			kind, rest = string.match(subject, "^(%a+)!?:%s*(.+)$")
		end

		if not (kind and HIDDEN[string.lower(kind)]) and not string.match(subject, "^Merge ") and subject ~= "" then
			table.insert(lines, `- {rest or subject}`)
		end
	end

	return table.concat(lines, "\n")
end

--[=[
	@within discord
	@function payload
	@param channel Channel
	@param news News -- the value of each placeholder
	@return any
]=]
function discord.payload(channel: manifest.Channel, news: News): any
	local function fill(text: string): string
		return (string.gsub(text, "{(%w+)}", news))
	end

	return {
		content = if channel.message then cut(fill(channel.message), LONGEST_MESSAGE) else nil,
		username = channel.username,
		avatar_url = channel.avatar,
		allowed_mentions = { parse = { "roles", "users", "everyone" } },
		embeds = {
			{
				title = cut(fill(channel.title), LONGEST_TITLE),
				description = cut(fill(channel.text), LONGEST_TEXT),
				url = news.play,
				color = channel.color,
				image = if channel.image then { url = channel.image } else nil,
			},
		},
	}
end

--[=[
	@within discord
	@function announce
	@param channels { [string]: Channel }
	@param event string -- "release", "prerelease" or "rollback"
	@param news () -> News -- only called when a channel wants the event

	Tells every channel that wants the event. The URL of a webhook is a secret, so no
	error shows it.
]=]
function discord.announce(channels: { [string]: manifest.Channel }, event: string, news: () -> News)
	local every, named = discord.webhooks(key.read(SECRET) or "")
	local failed = {}
	local values: News? = nil

	for name, channel in channels do
		if not table.find(channel.events, event) then
			continue
		end

		local url = named[name] or every
		if not url then
			print(`discord.{name}: {SECRET} has no URL for it, nothing was sent`)
			continue
		end

		local known = values or news()
		values = known

		local sent, response = pcall(function()
			return net.request({
				url = url,
				method = "POST",
				headers = { ["Content-Type"] = "application/json" },
				body = serde.encode("json", discord.payload(channel, known)),
			})
		end)

		if sent and response.ok then
			print(`discord.{name}: sent`)
		else
			table.insert(failed, `discord.{name} {if sent then `answered {response.statusCode}` else "could not be reached"}`)
		end
	end

	if #failed > 0 then
		error(table.concat(failed, ", "), 0)
	end
end

return discord
