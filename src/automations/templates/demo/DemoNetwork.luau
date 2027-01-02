--!strict

const Network = require("@pkg/network")
const Schema = require("@pkg/schema")

--[=[
	@class DemoNetwork

	one remote of each kind. `:client()` and `:server()` say who sends

	| Remote | Kind | For |
	| --- | --- | --- |
	| `Wave`, `Waved` | reliable | what matters, and arrives in order |
	| `Spark` | unreliable | an effect, which can get lost |
	| `Aim` | newest | a value that keeps changing |
	| `Buy` | query | a question with an answer |
]=]
return Network.define("Demo", {
	Wave = Network.reliable():client(),
	Waved = Network.reliable(Schema.string(1, 20)):server(),
	Spark = Network.unreliable(Schema.vector3()):server(),
	Aim = Network.newest(Schema.vector3()):client(),
	Buy = Network.query(Schema.string(1, 30), Schema.boolean()):client(),
})
