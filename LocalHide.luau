--[[
	LocalHide (ReplicatedStorage.LocalHide, ModuleScript, client only)
	2026-12-15 (owner: "whenever capturing a critter right now, if another critter spawns while doing this, part of the
	critter is invisible, fix this"). Several client systems hide or fade things on YOUR screen for a while (the egg
	hatch hides every other animal, the hatch camera fades what stands in front of the egg, ClearView fades blockers
	during the tug / gym cameras, the hatch hides your frog). Each one used to save a part's LocalTransparencyModifier
	itself and write it back at the end. When two of them touched the same part, the second one saved the FIRST one's
	"hidden" value as the part's original, and whichever finished last wrote its value back: parts of critters (the
	ones in the camera's line to the egg, often the one that just spawned) stayed invisible after the scene.
	Now there is one owner: every system hides under its own reason, the part shows the strongest hide of all the
	reasons holding it, and it gets back the value it had before the FIRST hide once the LAST reason lets go.
	API:
	  LocalHide.Fade(inst, reason, amount?) : BasePart / Decal (or a particle effect): LocalTransparencyModifier at least
	                                          `amount` (default 1) while `reason` holds it
	  LocalHide.Unfade(inst, reason)
	  LocalHide.Disable(inst, reason)       : BillboardGui, SurfaceGui, ParticleEmitter, Beam, Trail, Light, Highlight,
	                                          Fire, Smoke, Sparkles: Enabled = false while `reason` holds it
	  LocalHide.HideTree(root, reason)      : everything under `root` is hidden (parts faded to 1, effects off), and so
	                                          is anything added under it later (a critter that spawns or streams in
	                                          mid-scene) until Release(reason)
	  LocalHide.Release(reason)             : lets go of everything `reason` holds (parts, effects, trees)
	  LocalHide.Has(inst, reason?) -> bool  : held by `reason` (or by anyone)
	Code that writes LocalTransparencyModifier / Enabled directly on something held here is overridden when the hide
	ends, so hide through this module.
]]
local LocalHide = {}

local ltm = {} -- [inst] = { base = number, by = { [reason] = number } }
local en = {} -- [inst] = { base = boolean, by = { [reason] = true } }
local byReason = {} -- [reason] = { [inst] = true }
local trees = {} -- [reason] = { [root] = RBXScriptConnection }

local FX = { "BillboardGui", "SurfaceGui", "ParticleEmitter", "Beam", "Trail", "Light", "Highlight", "Fire", "Smoke", "Sparkles" }
local function isLtm(inst: Instance): boolean
	return inst:IsA("BasePart") or inst:IsA("Decal")
end
local function isFx(inst: Instance): boolean
	for _, c in FX do
		if inst:IsA(c) then return true end
	end
	return false
end

local function index(reason: string, inst: Instance)
	local set = byReason[reason]
	if not set then
		set = {}
		byReason[reason] = set
	end
	set[inst] = true
end

local function applyLtm(inst: Instance, st)
	local v = st.base
	for _, a in st.by do
		if a > v then v = a end
	end
	if (inst :: any).LocalTransparencyModifier ~= v then (inst :: any).LocalTransparencyModifier = v end
end

-- effects can be faded too (they have the same property); HideTree still switches them off
local FADE_FX = { "ParticleEmitter", "Beam", "Trail", "Fire", "Smoke", "Sparkles" }
local function canFade(inst: Instance): boolean
	if isLtm(inst) then return true end
	for _, c in FADE_FX do
		if inst:IsA(c) then return true end
	end
	return false
end

function LocalHide.Fade(inst: Instance, reason: string, amount: number?)
	if not (inst and canFade(inst)) then return end
	local st = ltm[inst]
	if not st then
		st = { base = (inst :: any).LocalTransparencyModifier, by = {} }
		ltm[inst] = st
	end
	st.by[reason] = math.clamp(amount or 1, 0, 1)
	index(reason, inst)
	applyLtm(inst, st)
end

local function unfade(inst: Instance, reason: string)
	local st = ltm[inst]
	if not (st and st.by[reason]) then return end
	st.by[reason] = nil
	if next(st.by) == nil then
		ltm[inst] = nil
		(inst :: any).LocalTransparencyModifier = st.base
	else
		applyLtm(inst, st)
	end
end
function LocalHide.Unfade(inst: Instance, reason: string)
	unfade(inst, reason)
	local set = byReason[reason]
	if set and not (en[inst] and en[inst].by[reason]) then set[inst] = nil end
end

function LocalHide.Disable(inst: Instance, reason: string)
	if not (inst and isFx(inst)) then return end
	local st = en[inst]
	if not st then
		st = { base = (inst :: any).Enabled, by = {} }
		en[inst] = st
	end
	st.by[reason] = true
	index(reason, inst)
	if (inst :: any).Enabled then (inst :: any).Enabled = false end
end

local function enable(inst: Instance, reason: string)
	local st = en[inst]
	if not (st and st.by[reason]) then return end
	st.by[reason] = nil
	if next(st.by) == nil then
		en[inst] = nil
		(inst :: any).Enabled = st.base
	end
end

local function hideOne(d: Instance, reason: string)
	if isLtm(d) then
		LocalHide.Fade(d, reason, 1)
	elseif isFx(d) then
		LocalHide.Disable(d, reason)
	end
end

function LocalHide.HideTree(root: Instance?, reason: string)
	if not root then return end
	local t = trees[reason]
	if not t then
		t = {}
		trees[reason] = t
	end
	if t[root] and t[root].Connected then return end
	for _, d in root:GetDescendants() do hideOne(d, reason) end
	-- a critter that spawns, streams in or grows a part while the hide holds is hidden the moment it arrives
	t[root] = root.DescendantAdded:Connect(function(d) hideOne(d, reason) end)
end

function LocalHide.Release(reason: string)
	local t = trees[reason]
	trees[reason] = nil
	if t then
		for _, c in t do c:Disconnect() end
	end
	local set = byReason[reason]
	byReason[reason] = nil
	if set then
		for inst in set do
			unfade(inst, reason)
			enable(inst, reason)
		end
	end
end

function LocalHide.Has(inst: Instance, reason: string?): boolean
	local a, b = ltm[inst], en[inst]
	if reason then
		return (a ~= nil and a.by[reason] ~= nil) or (b ~= nil and b.by[reason] ~= nil)
	end
	return a ~= nil or b ~= nil
end

return LocalHide
