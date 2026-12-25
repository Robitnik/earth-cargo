local ext=dofile('mod/lua/ge/extensions/earthCargo.lua')
local m=ext.test
local s=m.fresh()
local a,b=s.sites[1],s.sites[2]
a.speed,b.speed=0,0
assert(not m.book(s,1,1,1,1))
assert(not m.book(s,1,2,1,3))
assert(m.book(s,1,2,1,1))
assert(not m.book(s,1,2,2,2))
assert(not m.stop(s,b))
a.speed=2
assert(not m.stop(s,a))
a.speed=0
assert(m.stop(s,a))
local price=s.job.price
m.drive(s,100)
assert(s.vehicles[1].fuel==70)
s.vehicles[1].fuel=61
assert(m.service(s,b,false) and s.cash==1485)
assert(not m.service(s,b,false))
assert(m.stop(s,b) and s.cash==1485+price and s.rep==1)
assert(not m.stop(s,b))
assert(m.book(s,2,5,3,3))
m.drive(s,800)
assert(s.vehicles[3].broken and not m.stop(s,b))
assert(m.service(s,b,true) and m.stop(s,b))
m.drive(s,799)
assert(s.vehicles[3].fuel==500)
s.vehicles[3].fuel=0
assert(m.service(s,{lat=0,lon=0,speed=0},false))
assert(s.job.cost==180+825+60)
local state,click,hit,gps
local pos=a
local function noop() end
function jsonReadFile() end
function jsonWriteFile(_,data) state=data end
ui_imgui={ImVec4=noop,ImVec2=noop,ProgressBar=noop,PushStyleColor2=noop,PopStyleColor=noop,Begin=function() return true end,End=noop,TextUnformatted=noop,Separator=noop,SameLine=noop,
 Button=function(name)
   if name:match('###ec_(%w+)$')==click then assert(not hit) hit=true return true end
   return false
 end}
local function shop(n)
  return {name='Market',lat=a.lat+n/100,lon=a.lon,speed=0}
end
beamngEarth_api={version=function() return 1 end,ready=function() return true end,
 pose=function() return pos end,place=function() return {} end,has=function() return true end,
 teleport=function(x,y) pos={lat=x,lon=y,speed=0} return true end,
 gpsSet=function(x,y) gps=x return true end,gpsClear=function() gps=nil end,
 places=function(x,y,o,cb)
   if not o.cursor then
     cb({pending=true})
     cb({places={shop(2),shop(1),shop(1)},next='page2'})
   else
     local closed=shop(4)
     closed.open='permanently_closed'
     cb({places={shop(3),closed},complete=true})
   end
   return 1
 end}
local function press(id)
  click,hit=id,false
  ext.onUpdate(1)
  assert(hit,'missing button '..id)
end
press('size') press('size')
press('ab') press('accept') press('stop')
assert(state.job.loaded)
pos=b
press('gps')
assert(state.job.jump and state.rep==0)
press('cancel') press('back') press('cancel') press('confirm')
pos=a
press('retail') press('city') press('country') press('country') press('record') press('spawn') press('retail') press('radius') press('scan')
press('order') press('order') press('chain') press('product') press('count') press('count')
press('accept')
local j=state.job
assert(#j.route==3 and j.remaining==900)
local price=j.price
press('stop')
local function travel(n)
  assert(gps==shop(n).lat)
  click=false
  for i=1,12 do pos=shop(n-1+i/12) ext.onUpdate(1) end
  press('stop')
end
travel(1)
assert(j.offer and j.remaining==600 and j.price==price)
local bonus=j.offer.pay
press('yes')
assert(j.remaining==624 and j.price==price)
travel(2)
assert(j.price==price+bonus and j.remaining==300)
press('no')
travel(3)
assert(not state.job and not gps and state.cash==1500+price+bonus and state.rep==1)
press('ab') press('origin') press('vehicle') press('cargo') press('dest')
press('accept') press('fuel') press('repair')
