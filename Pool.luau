--[[
	Pool (ReplicatedStorage, ModuleScript), v162t
	Object pooling (owner's reference video: "a reusable library of objects instead of constantly creating and
	destroying" temporary things). A pool keeps finished objects parked out of sight and hands them out again,
	so the tongue, pop-up text and water ripples are made once and reused instead of new instances every yoink.

	local pool = Pool.new(make, reset?, max?)
	  make()        -> builds a fresh object (only when the pool is empty)
	  reset(obj)    -> optional: put it back to its starting look before it is handed out again
	  max           -> how many parked objects to keep (extra ones are destroyed), default 24
	local obj = pool:Get()          -- parented by you
	pool:Release(obj)               -- park it (parent nil, kept for the next Get)
	pool:ReleaseAfter(obj, seconds) -- park it later
]]
local Pool = {}
Pool.__index = Pool

function Pool.new(make: () -> Instance, reset: ((Instance) -> ())?, max: number?)
	return setmetatable({ make = make, reset = reset, max = max or 24, free = {}, out = {} }, Pool)
end

function Pool:Get()
	local obj = table.remove(self.free)
	if not obj then obj = self.make() end
	if self.reset then self.reset(obj) end
	self.out[obj] = true
	return obj
end

function Pool:Release(obj: Instance)
	if not obj or not self.out[obj] then return end
	self.out[obj] = nil
	if #self.free >= self.max then obj:Destroy(); return end
	obj.Parent = nil
	table.insert(self.free, obj)
end

function Pool:ReleaseAfter(obj: Instance, seconds: number)
	task.delay(seconds, self.Release, self, obj)
end

return Pool
