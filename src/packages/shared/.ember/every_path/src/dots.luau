--!strict

const route = require("./route")

const SIZE = Vector3.new(0.6, 0.6, 0.6)
const WALK = Color3.fromRGB(80, 200, 120)
const JUMP = Color3.fromRGB(255, 170, 60)
const LINK = Color3.fromRGB(90, 160, 255)

const dots = {}

function dots.draw(steps: { route.Step }): Folder
	const folder = Instance.new("Folder")
	folder.Name = "PathSteps"

	for _, step in steps do
		const dot = Instance.new("Part")
		dot.Anchored = true
		dot.CanCollide = false
		dot.CanQuery = false
		dot.CanTouch = false
		dot.CastShadow = false
		dot.Color = if step.jump then JUMP elseif step.link then LINK else WALK
		dot.Material = Enum.Material.Neon
		dot.Shape = Enum.PartType.Ball
		dot.Size = SIZE
		dot.Position = step.position
		dot.Parent = folder
	end

	folder.Parent = workspace
	return folder
end

return dots
