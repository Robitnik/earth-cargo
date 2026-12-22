local M = {}
local path = '/settings/earthCargo_v1.json'
local fleet = {
  {name='Van', capacity=900, tank=70, burn=9, rate=1.2},
  {name='Box truck', capacity=5000, tank=150, burn=18, rate=2.2},
  {name='Semi', capacity=22000, tank=500, burn=33, rate=3.6}
}
local loads = {
  {name='Flowers', kg=300, bonus=1.25},
  {name='Furniture', kg=2800, bonus=1},
  {name='Steel', kg=18000, bonus=1}
}
local function distance(a,b)
  local x = math.rad(a.lat-b.lat)/2
  local y = math.rad(a.lon-b.lon)/2
  local h = math.sin(x)^2 + math.cos(math.rad(a.lat))*math.cos(math.rad(b.lat))*math.sin(y)^2
  return 12742*math.asin(math.sqrt(math.min(1,h)))
end
local function fresh()
  return {cash=1500, rep=0, vehicles={{fuel=70},{fuel=150},{fuel=500}},
    sites={
      {city='Lviv',name='Station',lat=49.839,lon=23.995},
      {city='Lviv',name='East',lat=49.838,lon=24.076},
      {city='Lviv',name='South',lat=49.793,lon=24.016},
      {city='Stryi',name='Centre',lat=49.257,lon=23.854},
      {city='Przemysl PL',name='Centre',lat=49.783,lon=22.77}
    }}
end
local function site(s)
  local j=s.job
  return s.sites[j.loaded and j.dest or j.start]
end
local function book(s,a,b,v,c)
  if s.job or a==b or loads[c].kg>fleet[v].capacity then return false end
  local km=distance(s.sites[a],s.sites[b])
  if km<0.5 then return false end
  local price=math.floor((35+km*fleet[v].rate)*loads[c].bonus)
  s.job={start=a,dest=b,v=v,c=c,price=price,km=0,cost=0,loaded=false}
  return true
end
local function drive(s,km)
  local j=s.job
  local t=s.vehicles[j.v]
  if t.broken or t.fuel<=0 then return end
  t.fuel=math.max(0,t.fuel-km*fleet[j.v].burn/100)
  t.wear=(t.wear or 0)+km/8
  j.km=j.km+km
  if t.wear>=100 then t.broken=true end
end
local function near(p,q)
  return p and not p.camera and math.abs(p.speed)<0.5 and distance(p,q)<0.2
end
local function service(s,p,repair)
  local j=s.job
  if not j or p.camera or math.abs(p.speed)>=0.5 then return false end
  local t=s.vehicles[j.v]
  local depot=false
  for _,q in ipairs(s.sites) do if near(p,q) then depot=true end end
  local cost
  if repair then
    if (t.wear or 0)==0 then return false end
    cost=math.ceil(t.wear*1.8)
    t.wear,t.broken=0,false
  else
    cost=math.ceil((fleet[j.v].tank-t.fuel)*1.65)
    if cost==0 then return false end
    t.fuel=fleet[j.v].tank
  end
  cost=cost+(depot and 0 or 60)
  s.cash,j.cost=s.cash-cost,j.cost+cost
  return true
end
local function stop(s,p)
  local j=s.job
  if not j or not near(p,site(s)) then return false end
  local t=s.vehicles[j.v]
  if t.broken or t.fuel<=0 then return false end
  if not j.loaded then j.loaded=true return true end
  s.cash,s.rep=s.cash+j.price,s.rep+1
  s.last=j.price-j.cost
  s.job=nil
  return true
end

local s,prev,elapsed=nil,nil,0
local a,b,v,c=1,2,1,1
local compact=false
local function save() jsonWriteFile(path,s,true) end
local function navigate(api)
  local q=site(s)
  api.gpsSet(q.lat,q.lon,q.city..' '..q.name)
end
local function label(q) return q.city..' / '..q.name end
function M.onUpdate(dt)
  local api=rawget(_G,'beamngEarth_api')
  if not api or api.version()~=1 or not api.ready() then prev=nil return end
  local p=api.pose()
  if not p or p.camera then prev=nil return end
  if not s then s=jsonReadFile(path) or fresh() end
  local j=s.job
  if j and prev then
    local km=distance(prev,p)
    if km<0.15 then drive(s,km) else j.jump=true end
    elapsed=elapsed+dt
    if elapsed>10 then save() elapsed=0 end
  end
  prev=p
  local im=ui_imgui
  local function line(fmt,...) im.TextUnformatted(string.format(fmt,...)) end
  if im.Begin('Earth Cargo',nil,im.WindowFlags_AlwaysAutoResize) then
    line('EUR %d | Reputation %d',s.cash,s.rep)
    if im.Button(compact and 'Expand' or 'Minimize') then compact=not compact end
    if not compact and not j then
      if s.last then line('Last trip cash flow: EUR %d',s.last) end
      if im.Button('Save current depot') then
        local place=api.place() or {}
        table.insert(s.sites,{city=place.place or 'Custom',name='Depot '..(#s.sites+1),lat=p.lat,lon=p.lon})
        a=#s.sites
        save()
      end
      if im.Button('Origin: '..label(s.sites[a])) then a=a%#s.sites+1 end
      if im.Button('Vehicle: '..fleet[v].name) then v=v%#fleet+1 end
      if im.Button('Cargo: '..loads[c].name..' '..loads[c].kg..' kg') then c=c%#loads+1 end
      if im.Button('Destination: '..label(s.sites[b])) then b=b%#s.sites+1 end
      local preview={sites=s.sites}
      if book(preview,a,b,v,c) then
        line('Direct %.1f km | EUR %d',distance(s.sites[a],s.sites[b]),preview.job.price)
        if im.Button('Accept + GPS') then s.job=preview.job save() navigate(api) end
      else line('Check capacity (%d kg) and distance (min 500 m)',fleet[v].capacity) end
    elseif not compact then
      local t=s.vehicles[j.v]
      line('%s | %s | EUR %d',fleet[j.v].name,loads[j.c].name,j.price)
      line('%s: %s',j.loaded and 'Deliver' or 'Collect',label(site(s)))
      line('%.2f km away | driven %.1f km',distance(p,site(s)),j.km)
      line('%.2f L | wear %.1f%% | spent EUR %d',t.fuel,t.wear or 0,j.cost)
      if t.broken or t.fuel<=0 then line('Service required') end
      if im.Button('GPS') then navigate(api) end
      line('Stop within 200 m. Roadside service +60 EUR')
      if im.Button('Fill tank') and service(s,p,false) then save() end
      if im.Button('Repair') and service(s,p,true) then save() end
      if j.jump then line('Position jump. Cancel and restart.')
      elseif im.Button(j.loaded and 'Unload' or 'Load') and stop(s,p) then
        save()
        if s.job then navigate(api) else api.gpsClear() end
      end
      if s.job and im.Button('Cancel job') then s.job=nil save() api.gpsClear() end
    end
  end
  im.End()
end
M.test={fresh=fresh,book=book,drive=drive,service=service,stop=stop}
return M
