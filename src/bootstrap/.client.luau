--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const Lifecycles = require("@addons/shared/lifecycles")
const Bootstrapper = require("@pkg/bootstrapper")

const addons = ReplicatedStorage:WaitForChild("Addons")
const features = script.Parent:WaitForChild("Features")

Bootstrapper.new():add(addons:WaitForChild("remotes")):add(features):start():catch(warn):await()
Lifecycles.connect(features)
