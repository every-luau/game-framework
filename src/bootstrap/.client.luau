--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const Lifecycles = require("@addons/shared/lifecycles")
const Bootstrapper = require("@pkg/bootstrapper")

const addons = ReplicatedStorage:WaitForChild("Addons")
const client_addons = script.Parent:WaitForChild("Addons")
const features = script.Parent:WaitForChild("Features")

client_addons:WaitForChild("interfaces")
const Interfaces = require("@addons/client/interfaces")

Bootstrapper.new():add(addons:WaitForChild("remotes")):add(features):start():catch(warn):await()
Lifecycles.connect(features)
Interfaces.connect(features)
