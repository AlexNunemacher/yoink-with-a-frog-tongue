--[[
	ConfirmBox (ReplicatedStorage.ConfirmBox, ModuleScript, client only)
	Phase 10: the "Are you sure?" box before selling critters and before pond purchases.
	  ConfirmBox.Ask({ Title, Text, Yes, No, Color }) -> boolean   (yields until the player answers)
	Big chunky buttons (YES green / NO red), dark glass window, pops in with a bounce. Esc / B = No.
	Only one box at a time: asking again while one is open answers the old one with No.
]]
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ConfirmBox = {}

local FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local GREEN = Color3.fromRGB(88, 214, 72)
local RED = Color3.fromRGB(235, 70, 70)

local gui, window, title, body, yesBtn, noBtn, scale, coinImg
local pending -- the BindableEvent of the open question

local function corner(p, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = p
end
local function stroke(p, color, thick)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thick
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = p
	return s
end
local function label(parent, size, pos, textSize)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = size
	t.Position = pos
	t.FontFace = FONT
	t.TextSize = textSize
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextWrapped = true
	t.RichText = true
	local s = Instance.new("UIStroke")
	s.Thickness = 2.5
	s.Color = Color3.fromRGB(20, 20, 30)
	s.Parent = t
	t.Parent = parent
	return t
end
local function button(parent, text, color, x)
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
	b.Size = UDim2.fromOffset(170, 62)
	b.AnchorPoint = Vector2.new(0.5, 0)
	b.Position = UDim2.new(x, 0, 1, -84)
	b.BackgroundColor3 = color
	b.FontFace = FONT
	b.TextSize = 30
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = text
	corner(b, 14)
	stroke(b, color:Lerp(Color3.new(0, 0, 0), 0.45), 3)
	local ts = Instance.new("UIStroke")
	ts.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	ts.Thickness = 2.5
	ts.Color = Color3.fromRGB(20, 20, 30)
	ts.Parent = b
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200))
	g.Rotation = 90
	g.Parent = b
	b.Parent = parent
	return b
end

local function build()
	local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = Instance.new("ScreenGui")
	gui.Name = "ConfirmBox"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 90
	gui.Enabled = false
	gui.Parent = pg
	local dim = Instance.new("TextButton") -- tapping outside = No
	dim.Text = ""
	dim.AutoButtonColor = false
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 0.45
	dim.Size = UDim2.fromScale(1, 1)
	dim.Parent = gui
	window = Instance.new("Frame")
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromOffset(460, 270)
	window.BackgroundColor3 = Color3.fromRGB(28, 32, 48)
	window.BackgroundTransparency = 0.08
	window.Parent = gui
	corner(window, 18)
	stroke(window, Color3.fromRGB(12, 14, 22), 4)
	scale = Instance.new("UIScale")
	scale.Parent = window
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 64)
	header.BackgroundColor3 = Color3.fromRGB(255, 196, 46)
	header.Parent = window
	corner(header, 18)
	title = label(header, UDim2.new(1, -24, 1, 0), UDim2.fromOffset(12, 0), 34)
	-- session 32: a coin picture in the header whenever the question is about coins
	coinImg = Instance.new("ImageLabel")
	coinImg.Name = "Coin"
	coinImg.BackgroundTransparency = 1
	coinImg.Image = "rbxassetid://81781760189273"
	coinImg.AnchorPoint = Vector2.new(1, 0.5)
	coinImg.Position = UDim2.new(1, -12, 0.5, 0)
	coinImg.Size = UDim2.fromOffset(48, 48)
	coinImg.ZIndex = title.ZIndex + 1
	coinImg.Visible = false
	coinImg.Parent = header
	body = label(window, UDim2.new(1, -40, 0, 100), UDim2.fromOffset(20, 76), 24)
	yesBtn = button(window, "YES", GREEN, 0.28)
	noBtn = button(window, "NO", RED, 0.72)
	local function answer(v)
		if pending then
			local ev = pending
			pending = nil
			gui.Enabled = false
			ev:Fire(v)
		end
	end
	yesBtn.Activated:Connect(function() answer(true) end)
	noBtn.Activated:Connect(function() answer(false) end)
	dim.Activated:Connect(function() answer(false) end)
	UserInputService.InputBegan:Connect(function(input)
		if pending and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB) then answer(false) end
		if pending and input.KeyCode == Enum.KeyCode.ButtonA then answer(true) end
	end)
end

function ConfirmBox.Ask(opts: { Title: string?, Text: string?, Yes: string?, No: string?, Color: Color3? }): boolean
	if not gui then build() end
	if pending then pending:Fire(false) end
	title.Text = opts.Title or "ARE YOU SURE?"
	body.Text = opts.Text or ""
	coinImg.Visible = string.find(string.lower(body.Text), "coin") ~= nil
	yesBtn.Text = opts.Yes or "YES"
	noBtn.Text = opts.No or "NO"
	window.Header.BackgroundColor3 = opts.Color or Color3.fromRGB(255, 196, 46)
	local cam = workspace.CurrentCamera
	local s = math.clamp(math.min(cam.ViewportSize.X / 560, cam.ViewportSize.Y / 380), 0.6, 1.15) -- phones
	scale.Scale = s * 0.6
	gui.Enabled = true
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = s }):Play()
	local ev = Instance.new("BindableEvent")
	pending = ev
	local result = ev.Event:Wait()
	ev:Destroy()
	return result == true
end

return ConfirmBox
