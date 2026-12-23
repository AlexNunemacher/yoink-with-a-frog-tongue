--[[
	FreeChestClient (StarterPlayer.StarterPlayerScripts, LocalScript)
	The hub's Free Chest (Map.Shops.FreeChest). Step into its ring -> MenuFreeChest opens (ShopRings).
	  1. Favorite the game  -> GO opens Roblox's favorite prompt (AvatarEditorService), turns DONE once favorited.
	  2. Like the game      -> just a friendly ask: Roblox can't tell if you liked it, so it never blocks the chest.
	  CLAIM (after step 1)  -> Remotes.ClaimFree; the server gives ShopConfig.FreeChest once and ShopUI shows
	                           the "You got" panel. Afterwards the chest in the world shows open.
]]
local AvatarEditorService = game:GetService("AvatarEditorService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ClientData = require(ReplicatedStorage:WaitForChild("ClientData"))
local Responsive = require(ReplicatedStorage:WaitForChild("UIResponsive")) -- 2026-12-16: 44 px tap zones on touch

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local gui = pg:WaitForChild("MenuFreeChest")
local body = gui:WaitForChild("Fenetre"):WaitForChild("Corps")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local claimRemote = remotes:WaitForChild("ClaimFree", 30)

local favorited = false
local claimed = false
local busy = false

local GREEN = Color3.fromRGB(70, 200, 80)
local GREY = Color3.fromRGB(120, 125, 135)
local BLUE = Color3.fromRGB(60, 150, 255)

local function setButton(btn: GuiObject, label: string, color: Color3)
	for _, n in { "Texte", "Ombre" } do
		local t = btn:FindFirstChild(n)
		if t and t:IsA("TextLabel") then
			t.Text = label
			-- centred on the button (it sat to the right, next to an icon we hide)
			t.AnchorPoint = Vector2.new(0.5, 0.5)
			t.Position = UDim2.new(0.5, 0, 0.5, if n == "Ombre" then -1 else -3)
			t.Size = UDim2.new(1, -10, t.Size.Y.Scale, t.Size.Y.Offset)
		end
	end
	local face = btn:FindFirstChild("Face")
	local fond = face and face:FindFirstChild("Fond")
	if fond and fond:IsA("Frame") then fond.BackgroundColor3 = color end
	if face and face:IsA("CanvasGroup") then face.GroupColor3 = Color3.new(1, 1, 1) end
	if face and face:IsA("GuiObject") and not fond then face.BackgroundColor3 = color end
	local icon = btn:FindFirstChild("Icone")
	if icon then icon.Visible = false end
end

local stepFav = body:WaitForChild("Etape_Like")
local stepLike = body:WaitForChild("Etape_Groupe")
local claimBtn = body:WaitForChild("Reclamer")
local help = body:WaitForChild("Aide")

stepFav.Texte.Text = "1. Favorite the game ⭐"
stepLike.Texte.Text = "2. Tap 👍 on the game page!"
body.TitreRecompense.Text = "Your free reward:"

-- the two reward slots + the rest in the line under them
local cases = body:WaitForChild("Recompenses")
local c1, c2 = cases:FindFirstChild("Case_1"), cases:FindFirstChild("Case_2")
local function emojiIcon(case, emoji: string)
	local icon = case:FindFirstChild("Icone")
	if not icon then return end
	icon.ImageTransparency = 1
	local e = icon:FindFirstChild("Emoji") or Instance.new("TextLabel")
	e.Name = "Emoji"
	e.BackgroundTransparency = 1
	e.Size = UDim2.fromScale(1.1, 1.1)
	e.AnchorPoint = Vector2.new(0.5, 0.5)
	e.Position = UDim2.fromScale(0.5, 0.5)
	e.TextScaled = true
	e.Text = emoji
	e.Parent = icon
end
if c1 then c1.Nom.Text = "Lucky Yoinks"; c1.Quantite.Text = "x3"; c1.Etiquette.Text = "Rare or better!"; emojiIcon(c1, "🍀") end
-- 2026-12-16: the Free Chest gives a Bug Jar (was a crate; ShopConfig.FreeChest)
if c2 then c2.Nom.Text = "Bug Jar"; c2.Quantite.Text = "x1"; c2.Etiquette.Text = "a critter!"; emojiIcon(c2, "🐞") end
body.TitreRecompense.Text = "Free: 3 Lucky Yoinks, a Bug Jar, x2 Luck 15 min + coins!"
body.TitreRecompense.TextScaled = true

local function openChestInWorld()
	local chest = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Shops")
	chest = chest and chest:FindFirstChild("FreeChest")
	if not chest then return end
	local lock = chest:FindFirstChild("Lock")
	if lock and lock:IsA("BasePart") then
		lock.Transparency = 1
		for _, k in lock:GetDescendants() do if k:IsA("BasePart") then k.Transparency = 1 end end -- the keyhole
	end
	local padlock = chest:FindFirstChild("Padlock") -- v162 Blender padlock (body + keyhole meshes)
	for _, k in (padlock and padlock:GetDescendants() or {}) do if k:IsA("BasePart") then k.Transparency = 1 end end
	local lid = chest:FindFirstChild("Lid")
	if lid and lid:IsA("BasePart") and not lid:GetAttribute("Opened") then
		lid:SetAttribute("Opened", true)
		local box = chest:FindFirstChild("Box")
		local hinge = if box then box.Position.Y + box.Size.Y / 2 else lid.Position.Y
		local back = lid.CFrame * CFrame.new(0, 0, -lid.Size.Z / 2) -- the chest's front is +Z, the hinge is at the back
		local pivot = CFrame.new(back.Position.X, hinge, back.Position.Z) * lid.CFrame.Rotation
		local rel = pivot:Inverse() * lid.CFrame
		TweenService:Create(lid, TweenInfo.new(0.6, Enum.EasingStyle.Back), { CFrame = pivot * CFrame.Angles(math.rad(-70), 0, 0) * rel }):Play()
		-- v162: the Blender chest's lid is several meshes (wood, gold bands, hasp) in LidParts: they swing with it
		local extra = chest:FindFirstChild("LidParts")
		for _, p in (extra and extra:GetDescendants() or {}) do
			if p:IsA("BasePart") then
				local r = pivot:Inverse() * p.CFrame
				TweenService:Create(p, TweenInfo.new(0.6, Enum.EasingStyle.Back), { CFrame = pivot * CFrame.Angles(math.rad(-70), 0, 0) * r }):Play()
			end
		end
	end
end

local function refresh()
	if claimed then
		setButton(stepFav.Etat, "DONE", GREEN)
		setButton(claimBtn, "CLAIMED ✅", GREY)
		help.Text = "See you next update! 🐸"
		openChestInWorld()
		return
	end
	setButton(stepFav.Etat, if favorited then "DONE" else "GO", if favorited then GREEN else BLUE)
	setButton(claimBtn, "CLAIM", if favorited then GREEN else GREY)
	help.Text = if favorited then "Tap CLAIM!" elseif Responsive.IsTouch() then "Favorite it to open!" else "Favorite the game to open it!"
end
setButton(stepLike.Etat, "👍", BLUE)

local function checkFavorite()
	local ok, fav = pcall(AvatarEditorService.GetFavorite, AvatarEditorService, game.PlaceId, Enum.AvatarItemType.Asset)
	if ok and fav then favorited = true end
	refresh()
end

local function favorite()
	if favorited or claimed then return end
	pcall(AvatarEditorService.PromptSetFavorite, AvatarEditorService, game.PlaceId, Enum.AvatarItemType.Asset, true)
end
stepFav.Etat.Activated:Connect(favorite)
AvatarEditorService.PromptSetFavoriteCompleted:Connect(function(result)
	if result == Enum.AvatarPromptResult.Success then favorited = true end
	task.delay(0.5, checkFavorite)
end)

local function like()
	help.Text = "Thanks! Tap 👍 under the game's name on Roblox 💚"
end
stepLike.Etat.Activated:Connect(like)

local function claim()
	if busy or claimed then return end
	if not favorited then
		help.Text = "Favorite the game first! ⭐"
		return
	end
	busy = true
	local ok, res, msg = pcall(function() return claimRemote:InvokeServer() end)
	busy = false
	if ok and res then
		claimed = true
		gui.Basculer:Fire(false)
	else
		help.Text = tostring(msg or "Try again in a moment")
	end
	refresh()
end
claimBtn.Activated:Connect(claim)
-- 2026-12-16 (UI audit): GO / the like step are 44 tall = ~26 px on a phone; touch gets 44 px+ tap zones
Responsive.MinTap(stepFav.Etat, favorite)
Responsive.MinTap(stepLike.Etat, like)
Responsive.MinTap(claimBtn, claim)

local function fromData(d)
	if d and d.FreeChestClaimed then claimed = true end
	refresh()
end
ClientData.Changed:Connect(fromData)
fromData(ClientData.Get and ClientData.Get() or nil)
task.spawn(checkFavorite)
gui.Fenetre:GetPropertyChangedSignal("Visible"):Connect(function()
	if gui.Fenetre.Visible and not claimed then checkFavorite() end
end)
