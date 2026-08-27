--!strict

const Lifecycles = require("@pkg/lifecycles")

--- Closing(self) - Holds server shutdown until every handler finishes.
return Lifecycles.Closing
