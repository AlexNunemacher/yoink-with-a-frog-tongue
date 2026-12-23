--[[
	CoinIcons (StarterPlayerScripts, LocalScript) - session 32
	"Everywhere that displays coins gets the coin logo." Watches the whole PlayerGui and adds the coin
	picture (CoinIcon module) to:
	  - every coin price button (GuiButton "AchatArgent") that has no icon of its own
	    (Lollipop Gym, Ladybug Lucy, Coach Cricket, Bucky, Evolve ...)
	  - every coins progress bar label ("Pieces" > "Valeur", e.g. Evolve, Coach Cricket)
	The coin hides by itself when the button says OWNED / EQUIP / MAX (CoinIcon "money" mode).
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CoinIcon = require(ReplicatedStorage:WaitForChild("CoinIcon"))

local pg = Players.LocalPlayer:WaitForChild("PlayerGui")

local function check(d: Instance)
	if d:IsA("TextLabel") then
		local p = d.Parent
		if not p then return end
		if d.Name == "Texte" and p.Name == "AchatArgent" and p:IsA("GuiButton") and not p:FindFirstChild("Icone") then
			CoinIcon.Attach(d)
		elseif d.Name == "Valeur" and p.Name == "Pieces" and not (p.Parent and p.Parent.Name == "SetReward") then -- (that chip has its own coin)
			CoinIcon.Attach(d)
		end
	end
end

for _, d in pg:GetDescendants() do check(d) end
pg.DescendantAdded:Connect(function(d)
	-- let the menu's own script name and fill it first
	task.defer(check, d)
end)
