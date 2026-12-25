-- Vehicle VM. Keep the baseline separate from fuel nodes, which BeamNG rewrites every frame.
local M={}
local supports,base,applied={},0,0
local function restore()
  for id,m in pairs(supports) do obj:setNodeMass(id,m) end
  supports,base,applied={},0,0
end
local function tanks()
  local list,skip={},{}
  for _,t in pairs(energyStorage.getStorages()) do
    for id in pairs(t.fuelNodes or {}) do skip[id]=true end
    if (t.energyType=='gasoline' or t.energyType=='diesel') and t.capacity and t.remainingVolume then
      table.insert(list,t)
    end
  end
  return list,skip
end
local function setup(skip)
  for _,node in pairs(v.data.nodes) do
    local id=node.cid
    if id and not skip[id] and not node.wheelID and not node.isTire and node.pos then
      local m=obj:getNodeMass(id)
      if m>=2 and node.pos.y>=-0.35 then
        supports[id]=m
        base=base+m
      end
    end
  end
end
function M.sync(kg,fill,token)
  local list,skip=tanks()
  if base==0 then setup(skip) end
  local liters,cap,added=0,0,0
  for _,t in ipairs(list) do
    if fill then
      added=added+math.max(0,t.capacity-t.remainingVolume)
      t:setRemainingVolume(t.capacity)
    end
    liters=liters+(fill and t.capacity or t.remainingVolume)
    cap=cap+t.capacity
  end
  -- Reject implausible class choices instead of putting a semi load on a small van.
  if kg~=applied and base>0 then
    if kg>base*5 then kg=0 end
    for id,m in pairs(supports) do obj:setNodeMass(id,m*(1+kg/base)) end
    applied=kg
  end
  obj:queueGameEngineLua(string.format('if earthCargo then earthCargo.receive(%d,%d,%.8f,%.4f,%.3f,%.3f,%.4f) end',
    obj:getID(),token,liters,cap,base,applied,added))
end
M.onExtensionUnloaded=restore
M.onReset=restore
M.clear=restore
return M
