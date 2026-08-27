const Array = require("@common/Table/Array")
const Dictionary = require("@common/Table/Dictionary")
const Set = require("@common/Table/Set")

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
