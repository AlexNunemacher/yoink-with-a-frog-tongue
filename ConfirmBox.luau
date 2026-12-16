--[[
	ConfirmBox (ReplicatedStorage.ConfirmBox, ModuleScript, client only)
	Phase 10: the "Are you sure?" box before selling critters and before pond purchases.
	  ConfirmBox.Ask({ Title, Text, Yes, No, Color }) -> boolean   (yields until the player answers)
	Big chunky buttons (YES green / NO red), dark glass window, pops in with a bounce. Esc / B = No.
	Only one box at a time: asking again while one is open answers the old one with No.
	2026-12-15 UI audit: rebuilt with the Stud UI kit (StudUI.Window + 3D stud buttons, Montserrat, extruded text,
	dark glass body) instead of a flat hand-made box; header gradient from opts.Color; NO is gray (owner rule: no red
	buttons); hover / press / sounds from StudMotion. Same API.
]]
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ConfirmBox = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UI = require(ReplicatedStorage:WaitForChild("StudUI"))
local Motion = require(ReplicatedStorage:WaitForChild("StudMotion"))
local W, H = 480, 300
local DEFAULT = Color3.fromRGB(255, 196, 46)

local gui, window, title, body, yesBtn, noBtn, scale, coinImg, headFond, sons
local pending -- the BindableEvent of the open question

-- a 3-stop vertical header gradient from one color (lighter top, darker bottom), like UI.HeaderThemes
local function headerSeq(c: Color3): ColorSequence
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, c:Lerp(Color3.new(1, 1, 1), 0.35)),
		ColorSequenceKeypoint.new(0.5, c),
		ColorSequenceKeypoint.new(1, c:Lerp(Color3.new(0, 0, 0), 0.22)),
	})
end

local function build()
	local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = Instance.new("ScreenGui")
	gui.Name = "ConfirmBox"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 90
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = pg
	sons = Instance.new("Folder")
	sons.Name = "Sons"
	sons.Parent = gui
	Motion.CreateSounds(sons)
	local dim = Instance.new("TextButton") -- tapping outside = No
	dim.Name = "Fond"
	dim.Text = ""
	dim.AutoButtonColor = false
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 0.45
	dim.Size = UDim2.fromScale(1, 1)
	dim.Parent = gui
	local win = UI.Window(gui, { Size = Vector2.new(W, H), Title = "ARE YOU SURE?", Header = headerSeq(DEFAULT),
		Icon = "rbxassetid://108603309206651", Visible = true, TitleWidth = W - 86 - 66 }) -- Question Mark sticker
	window = win.Fenetre
	window.ZIndex = 2
	scale = win.WindowScale
	title = win.Titre
	-- long questions shrink instead of running under the X
	title.TextScaled = true
	local tc = Instance.new("UITextSizeConstraint"); tc.MaxTextSize = 44; tc.MinTextSize = 16; tc.Parent = title
	headFond = win.Entete:FindFirstChild("Fond", true)
	-- session 32: a coin picture whenever the question is about coins (now a tilted sticker on the body's corner)
	coinImg = UI.Image(win.Corps, "rbxassetid://81781760189273", { Name = "Coin", Size = UDim2.fromOffset(52, 52),
		Position = UDim2.new(1, -18, 0, 14), Rotation = 10, ZIndex = 12 })
	coinImg.Visible = false
	body = UI.Text(win.Corps, "", { Name = "Texte", Size = UDim2.new(1, -56, 0, 112), Position = UDim2.new(0.5, 0, 0, 66),
		Max = 26, Min = 14, Rich = true, Thickness = 2.4, ZIndex = 6 })
	body.TextWrapped = true
	local ch = win.Corps.Size.Y.Offset
	yesBtn = UI.Button(win.Corps, { Name = "Oui", Theme = "green", Size = Vector2.new(176, 64), Text = "YES", TextSize = 32,
		Position = UDim2.fromOffset(W * 0.28, ch - 46), ZIndex = 3 })
	noBtn = UI.Button(win.Corps, { Name = "Non", Theme = "gray", Size = Vector2.new(176, 64), Text = "NO", TextSize = 32,
		Position = UDim2.fromOffset(W * 0.72, ch - 46), ZIndex = 3 })
	Motion.BindButton(yesBtn, 1.05, sons)
	Motion.BindButton(noBtn, 1.05, sons)
	if win.Fermer then Motion.BindButton(win.Fermer, 1.06, sons) end
	local function answer(v)
		if pending then
			local ev = pending
			pending = nil
			Motion.Play(sons, "Fermeture", 0.82)
			gui.Enabled = false
			ev:Fire(v)
		end
	end
	yesBtn.Activated:Connect(function() answer(true) end)
	noBtn.Activated:Connect(function() answer(false) end)
	dim.Activated:Connect(function() answer(false) end)
	if win.Fermer then win.Fermer.Activated:Connect(function() answer(false) end) end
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
	UI.SetButtonText(yesBtn, opts.Yes or "YES")
	UI.SetButtonText(noBtn, opts.No or "NO")
	local dg = headFond and headFond:FindFirstChild("Degrade")
	if dg then dg.Color = headerSeq(opts.Color or DEFAULT) end
	local cam = workspace.CurrentCamera
	local s = math.clamp(math.min(cam.ViewportSize.X / 580, cam.ViewportSize.Y / 400), 0.6, 1.15) -- phones
	scale.Scale = s * 0.6
	gui.Enabled = true
	Motion.Play(sons, "Ouverture", 1)
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = s }):Play()
	local ev = Instance.new("BindableEvent")
	pending = ev
	local result = ev.Event:Wait()
	ev:Destroy()
	return result == true
end

return ConfirmBox
