--[[
	@name buttons
	@description a line of buttons under the text of a row
]]

local Buttons = {}

local function padY(render)
	return render:scaled(render.config.padX * 0.49)
end

local function style(render, button)
	local color = render.theme.text
	button.FontFace = render.config.font
	button.TextSize = render:scaled(render.config.textSize)
	button.TextColor3 = color
	button.BackgroundColor3 = color

	local padX = UDim.new(0, render:scaled(render.config.padX))
	local pad = UDim.new(0, math.floor(padY(render) * 1.5))
	local padding = button.Padding
	padding.PaddingLeft = padX
	padding.PaddingRight = padX
	padding.PaddingTop = pad
	padding.PaddingBottom = pad
	button.Corner.CornerRadius = render:cornerRadius()
end

local function sameNames(item, list)
	if #item.buttonNames ~= #list then
		return false
	end

	for index, button in list do
		if item.buttonNames[index] ~= button.text then
			return false
		end
	end

	return true
end

local function clear(item)
	if item.buttonHolder then
		item.buttonHolder:Destroy()
	end

	item.buttonHolder = nil
	item.buttonNames = nil
end

local function build(render, item, list)
	local holder = Instance.new("Frame")
	holder.Name = "Buttons"
	holder.AutomaticSize = Enum.AutomaticSize.XY
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.ZIndex = 4

	local layout = Instance.new("UIListLayout")
	layout.Name = "Layout"
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = holder

	item.buttonHolder = holder
	item.buttonNames = {}

	for index, entry in list do
		item.buttonNames[index] = entry.text

		local button = Instance.new("TextButton")
		button.Name = entry.text
		button.AutomaticSize = Enum.AutomaticSize.XY
		button.BackgroundTransparency = 0.86
		button.BorderSizePixel = 0
		button.LayoutOrder = index
		button.Size = UDim2.new()
		button.Text = entry.text
		button.ZIndex = 4

		local padding = Instance.new("UIPadding")
		padding.Name = "Padding"
		padding.Parent = button

		local corner = Instance.new("UICorner")
		corner.Name = "Corner"
		corner.Parent = button

		-- . . the event is read on click, an update of the row can bring another callback
		button.Activated:Connect(function()
			local current = item.event and item.event.buttons and item.event.buttons[index]
			if current and not item.dead then
				current.callback()
			end
		end)

		style(render, button)
		button.Parent = holder
	end

	holder:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if not item.dead then
			render:layout()
		end
	end)

	holder.Parent = item.frame
end

function Buttons.size(render, item)
	local holder = item.buttonHolder
	if not holder then
		return Vector2.zero
	end

	local size = holder.AbsoluteSize
	return Vector2.new(size.X + render:scaled(render.config.padX * 1.08) * 2, size.Y + padY(render))
end

function Buttons.layout(render, item)
	local holder = item.buttonHolder
	if not holder then
		return
	end

	holder.Layout.Padding = UDim.new(0, render:scaled(4))
	holder.Position = UDim2.fromOffset(render:scaled(render.config.padX * 1.08), item.label.AbsoluteSize.Y)

	for _, button in holder:GetChildren() do
		if button:IsA("TextButton") then
			style(render, button)
		end
	end
end

function Buttons.sync(render, item)
	local list = item.event and item.event.buttons
	if not list or #list == 0 then
		clear(item)
		return
	end

	if item.buttonHolder and sameNames(item, list) then
		return
	end

	clear(item)
	build(render, item, list)
end

return Buttons
