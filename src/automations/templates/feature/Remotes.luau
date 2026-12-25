--!strict

const Network = require("@pkg/network")
const Schema = require("@pkg/schema")

return Network.define("__NAME__", {
	Request = Network.reliable(Schema.string(1, 50)):client(),
	Changed = Network.reliable(Schema.string(1, 50)):server(),
})
