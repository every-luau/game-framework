--!strict

const Lighting = game:GetService("Lighting")
const Players = game:GetService("Players")
const ReplicatedFirst = game:GetService("ReplicatedFirst")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const SoundService = game:GetService("SoundService")
const StarterGui = game:GetService("StarterGui")
const Workspace = game:GetService("Workspace")

const Stream = require("@pkg/stream")

--[=[
	@class stream
	@client

	the ScreenGuis and the instances of the game as [Streams](https://every-luau.github.io/libraries/stream).
	their types come from `sourcemap.json`, so there is nothing to write here for a new one
]=]
const stream = {}

--[ TYPES ]--

type Gui<K> = index<typeof(StarterGui), K>
type Named<K> = index<index<typeof(game), "*">, K>

--[=[
	@type InstanceOf<S>
	@within stream

	the type of the ScreenGui a stream gives

	```lua
	const UI = stream.ui("ShopUI")

	type ShopUI = stream.InstanceOf<typeof(UI)>
	```
]=]
export type InstanceOf<S> = Stream.InstanceOf<S>

--[=[
	@within stream
	@function ui
	@param name string
	@return Stream<ScreenGui> -- with the type of everything in it

	emits the ScreenGui of the player called `name`, and never nil

	```lua
	const UI = stream.ui("ShopUI")

	UI:child("Main"):child("Title"):property("Text"):listen(print)
	```
]=]
function stream.ui<K>(name: K | ""): Stream.Stream<Gui<K>, Gui<K>, never>
	const player = Players.LocalPlayer
	if not player then
		error("[stream] only a client has a ScreenGui to find", 2)
	end

	return Stream.child(player, "PlayerGui"):child((name :: any) :: string, "ScreenGui"):skip_nil() :: any
end

--[=[
	@within stream
	@function instance
	@param name string
	@return Stream<Instance> -- with the type of everything called `name`, such as `Part | Model`

	emits every instance called `name` that the player can see, one after the other, then
	each new one as it appears. it looks in the workspace, ReplicatedStorage, ReplicatedFirst,
	Lighting, SoundService and the player, PlayerGui included. scripts are left out, and so
	is an instance renamed later

	```lua
	stream.instance("Door"):listen(function(door)
		if door:IsA("Model") then
			door:ScaleTo(2)
		end
	end)
	```

	:::info
	a method such as `property` follows the last one only. for a single instance, go to it with
	[Stream.child]
	:::
]=]
function stream.instance<K>(name: K | ""): Stream.Stream<Named<K>, Named<K> & Instance, never>
	return Stream.new(function(emit: (value: any) -> (), void: Stream.Void)
		const roots: { Instance } = {
			Workspace,
			ReplicatedStorage,
			ReplicatedFirst,
			Lighting,
			SoundService,
			Players.LocalPlayer,
		}
		const found: { Instance } = {}

		const function is_wanted(instance: Instance): boolean
			return instance.Name == name :: any and not instance:IsA("LuaSourceContainer")
		end

		for _, root in roots do
			for _, instance in root:GetDescendants() do
				if is_wanted(instance) then
					table.insert(found, instance)
				end
			end

			void:add(
				root.DescendantAdded:Connect(function(instance: Instance)
					if is_wanted(instance) then
						emit(instance)
					end
				end)
			)
		end

		for _, instance in found do
			emit(instance)
		end
	end) :: any
end

return table.freeze(stream)
