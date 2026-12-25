--!strict

const ContentProvider = game:GetService("ContentProvider")
const TweenService = game:GetService("TweenService")

const Void = require("../packages/roblox/Void")

export type State = "idle" | "hover" | "pressed" | "off" | "cooldown"

export type Picture = {
	image: string,
	offset: Vector2,
	size: Vector2,
}

export type Face = {
	gui: GuiObject,
	is_plain: boolean,
	state: State,
	icon: ImageLabel?,
	icon_changes: boolean,
	image_changes: boolean,
	up: Picture,
	down: Picture?,
	text: TextLabel?,
	count: TextLabel?,
	color: Color3,
	shade: GuiObject?,
	shade_gradient: UIGradient?,
	countdown: TextLabel?,
	void: Void.Void,
}

const FADE = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

const WHITE = Color3.fromRGB(255, 255, 255)
const BLACK = Color3.fromRGB(0, 0, 0)

const SHADE = 0.3
const EDGE = 0.001

const SHEET = "rbxassetid://140007660247389"
const SHEET_SIZE = Vector2.new(144, 144)
const UP: Picture = { image = SHEET, offset = Vector2.zero, size = SHEET_SIZE }
const DOWN: Picture = { image = SHEET, offset = Vector2.new(144, 0), size = SHEET_SIZE }

const SOFT = 0.5
const DARKER = 0.75
const ICON_FADE: { [State]: number } = { off = 0.6 }
const TEXT_FADE: { [State]: number } = { off = 0.6, cooldown = 1 }

const face = {}

const function label(self: Face, name: string): TextLabel
	const made = self.void:add(Instance.new("TextLabel"))
	made.Name = name
	made.AnchorPoint = Vector2.new(0.5, 0.5)
	made.BackgroundTransparency = 1
	made.Font = Enum.Font.BuilderSansBold
	made.TextColor3 = WHITE
	made.TextScaled = true

	return made
end

const function outline(text: TextLabel)
	const stroke = Instance.new("UIStroke")
	stroke.Color = BLACK
	stroke.Thickness = 2
	stroke.Transparency = 0.3
	stroke.Parent = text
end

const function is_default(self: Face): boolean
	return self.is_plain and self.up == UP
end

const function darker(color: Color3): Color3
	return Color3.new(color.R * DARKER, color.G * DARKER, color.B * DARKER)
end

const function content_color(self: Face): Color3
	if self.state == "pressed" then
		return if is_default(self) then BLACK else darker(self.color)
	end

	return if self.state == "hover" then darker(self.color) else self.color
end

const function arrange(self: Face)
	const icon, text = self.icon, self.text
	if icon then
		icon.Position = UDim2.fromScale(0.5, if text then 0.4 else 0.5)
		icon.Size = if text then UDim2.fromScale(0.42, 0.42) else UDim2.fromScale(0.5, 0.5)
	end

	if text then
		text.Position = UDim2.fromScale(0.5, if icon then 0.75 else 0.5)
		text.Size = if icon then UDim2.fromScale(0.66, 0.22) else UDim2.fromScale(0.76, 0.32)
	end
end

const function fade(instance: Instance?, goals: { [string]: any })
	if instance then
		TweenService:Create(instance, FADE, goals):Play()
	end
end

function face.plain(): GuiButton
	const gui = Instance.new("ImageButton")
	gui.Name = "ThumbButton"
	gui.AnchorPoint = Vector2.new(0.5, 0.5)
	gui.AutoButtonColor = false
	gui.BackgroundTransparency = 1
	gui.ScaleType = Enum.ScaleType.Fit
	gui.Selectable = false

	return gui
end

const function show_picture(self: Face, picture: Picture)
	const gui = self.gui :: ImageButton
	gui.Image = picture.image
	gui.ImageRectOffset = picture.offset
	gui.ImageRectSize = picture.size
end

function face.new(gui: GuiObject, is_plain: boolean): Face
	const void = Void.new()
	const self: Face = {
		gui = gui,
		is_plain = is_plain,
		state = "idle",
		icon = nil,
		icon_changes = true,
		image_changes = true,
		up = UP,
		down = DOWN,
		text = nil,
		count = nil,
		color = WHITE,
		shade = nil,
		shade_gradient = nil,
		countdown = nil,
		void = void,
	}

	if is_plain then
		show_picture(self, UP)
	end

	return self
end

function face.paint(self: Face, state: State)
	self.state = state

	const color = content_color(self)
	const softness = if is_default(self) then SOFT else 0
	fade(self.icon, {
		ImageColor3 = if self.icon_changes then color else WHITE,
		ImageTransparency = ICON_FADE[state] or if self.icon_changes then softness else 0,
	})

	fade(self.text, { TextColor3 = color, TextTransparency = TEXT_FADE[state] or softness })

	if self.is_plain then
		const down = if state == "pressed" then self.down else nil
		const is_dark = self.image_changes and not down and (state == "pressed" or state == "hover")

		show_picture(self, down or self.up)
		fade(self.gui, {
			ImageColor3 = if is_dark then darker(self.color) else self.color,
			ImageTransparency = if state == "off" then 0.5 else 0,
		})
	end
end

const function whole(image: string): Picture
	task.spawn(function()
		ContentProvider:PreloadAsync({ image } :: any)
	end)

	return { image = image, offset = Vector2.zero, size = Vector2.zero }
end

function face.set_background(self: Face, image: string, changes_color: boolean)
	self.up = whole(image)
	self.down = nil
	self.image_changes = changes_color

	if self.shade then
		self.void:clean_item(self.shade)
		self.shade = nil
	end

	face.paint(self, self.state)
end

function face.set_pressed_background(self: Face, image: string)
	self.down = whole(image)
	face.paint(self, self.state)
end

function face.set_icon(self: Face, image: string, changes_color: boolean)
	local icon = self.icon
	if not icon then
		const made = self.void:add(Instance.new("ImageLabel"))
		made.Name = "Icon"
		made.AnchorPoint = Vector2.new(0.5, 0.5)
		made.BackgroundTransparency = 1
		made.ScaleType = Enum.ScaleType.Fit
		made.ZIndex = 2
		made.Parent = self.gui

		icon = made
		self.icon = made
	end

	(icon :: ImageLabel).Image = image
	self.icon_changes = changes_color

	arrange(self)
	face.paint(self, self.state)
end

function face.set_text(self: Face, said: string)
	local text = self.text
	if not text then
		const made = label(self, "Label")
		made.ZIndex = 2
		made.Parent = self.gui

		text = made
		self.text = made
	end

	(text :: TextLabel).Text = said

	arrange(self)
	face.paint(self, self.state)
end

function face.set_color(self: Face, color: Color3?)
	self.color = color or WHITE
	face.paint(self, self.state)
end

function face.set_count(self: Face, said: string?)
	local count = self.count
	if not count then
		const made = label(self, "Count")
		made.Position = UDim2.fromScale(0.84, 0.16)
		made.Size = UDim2.fromScale(0.5, 0.34)
		made.ZIndex = 5
		outline(made)
		made.Parent = self.gui

		count = made
		self.count = made
	end

	(count :: TextLabel).Text = said or ""
	(count :: TextLabel).Visible = said ~= nil
end

--[ COOLDOWN ]--

const function shade_of(self: Face): GuiObject
	const gui = self.gui
	if not is_default(self) and gui:IsA("ImageButton") and gui.Image ~= "" and gui.BackgroundTransparency >= 1 then
		const image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Image = gui.Image
		image.ImageColor3 = BLACK
		image.ImageRectOffset = gui.ImageRectOffset
		image.ImageRectSize = gui.ImageRectSize
		image.ScaleType = gui.ScaleType
		image.SliceCenter = gui.SliceCenter
		image.SliceScale = gui.SliceScale
		image.TileSize = gui.TileSize

		return image
	end

	const frame = Instance.new("Frame")
	frame.BackgroundColor3 = BLACK
	frame.BorderSizePixel = 0

	if is_default(self) then
		const round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(1, 0)
		round.Parent = frame

		return frame
	end

	const corner = gui:FindFirstChildOfClass("UICorner")
	if corner then
		corner:Clone().Parent = frame
	end

	return frame
end

const function make_shade(self: Face)
	const shade = self.void:add(shade_of(self))
	shade.Name = "Cooldown"
	shade.AnchorPoint = Vector2.new(0.5, 0.5)
	shade.Position = UDim2.fromScale(0.5, 0.5)
	shade.Size = UDim2.fromScale(1, 1)
	shade.ZIndex = 3

	const gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Parent = shade

	shade.Parent = self.gui
	self.shade = shade
	self.shade_gradient = gradient
end

const function make_countdown(self: Face)
	const countdown = label(self, "Countdown")
	countdown.Position = UDim2.fromScale(0.5, 0.5)
	countdown.Size = UDim2.fromScale(0.7, 0.42)
	countdown.ZIndex = 4

	outline(countdown)
	countdown.Parent = self.gui
	self.countdown = countdown
end

const function covered(part: number): NumberSequence
	const edge = math.clamp(1 - part, EDGE, 1 - EDGE)
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(edge - EDGE / 2, 1),
		NumberSequenceKeypoint.new(edge, SHADE),
		NumberSequenceKeypoint.new(1, SHADE),
	})
end

function face.draw_cooldown(self: Face, remaining: number, total: number)
	if not self.shade then
		make_shade(self)
	end

	if not self.countdown then
		make_countdown(self)
	end

	const shade, countdown = self.shade :: GuiObject, self.countdown :: TextLabel
	const gradient = self.shade_gradient :: UIGradient

	shade.Visible = true
	countdown.Visible = true
	gradient.Transparency = covered(remaining / total)
	countdown.Text = if remaining >= 1 then tostring(math.ceil(remaining)) else string.format("%.1f", remaining)
end

function face.hide_cooldown(self: Face)
	const shade, countdown = self.shade, self.countdown
	if shade and countdown then
		shade.Visible = false
		countdown.Visible = false
	end
end

return face
