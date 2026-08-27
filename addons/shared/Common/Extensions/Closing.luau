--!strict

const Lifecycles = require("@lifecycles")

--- Closing(self) - Holds server shutdown until every handler finishes.
return Lifecycles.Closing
