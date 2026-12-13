--!strict
-- Lettering on parts. A SurfaceGui left on its default sizing draws on an 800 x 600 canvas and
-- squeezes that onto the part, which stretches the text on anything that isn't 4:3. Sized per
-- stud instead, a letter keeps its proportions on a sign of any shape.

local Sign = {}

function Sign.surface(part: BasePart, pixelsPerStud: number): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = pixelsPerStud
	gui.LightInfluence = 0.2
	gui.Parent = part
	return gui
end

-- One centered line. Text is `size` pixels tall and only shrinks (evenly, both ways) if it is too
-- long to fit, so short and long names both look right.
function Sign.line(
	parent: Instance,
	text: string,
	position: UDim2,
	area: UDim2,
	size: number,
	color: Color3,
	font: Enum.Font?
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = position
	label.Size = area
	label.Font = font or Enum.Font.GothamBold
	label.TextColor3 = color
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextScaled = true
	label.Text = text
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = size
	limit.Parent = label
	label.Parent = parent
	return label
end

return Sign
