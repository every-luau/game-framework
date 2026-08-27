const Array = require("@addons/shared/Table/Array")
const Dictionary = require("@addons/shared/Table/Dictionary")
const Set = require("@addons/shared/Table/Set")

return table.freeze({
	ClassName = {
		Array = Array.ClassName,
		Dictionnary = Dictionary.ClassName,
		Set = Set.ClassName,
	},
	Array = Array.new,
	Dictionary = Dictionary.new,
	Set = Set.new,
})
