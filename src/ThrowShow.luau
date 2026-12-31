-- Sterowanie kamerą i oprawą lokalnego rzutu. Gra i nagrody pozostają po stronie serwera.
local Run=game:GetService("RunService")
local storage=script.Parent.Parent
local Food=require(script.Parent)
local Ghosts=require(storage.Ghosts)
local Creatures=require(storage.Creatures)
local Sfx=require(storage.Sfx)
local Settings=require(storage.GameSettings)
local Motion=require(script.Parent.PetMotion)
local Paw=require(script.Parent.LuckyPaw)
local Power=require(script.Parent.PowerThrow)
local Impact=require(script.Parent.Impact)
local V,F,A=Vector3.new,CFrame.new,CFrame.Angles
local Y,Z=Vector3.yAxis,Vector3.zAxis
local pi=math.pi
local Lighting=game:GetService("Lighting")
local BRIGHT=Color3.fromRGB(172,170,178)
local Show={}
local function sm(t,a,b)
 local x=math.clamp((t-a)/(b-a),0,1)
 return x*x*(3-2*x)
end

function Show.open(player,order)
 local folder=Instance.new("Folder")
 folder.Name="FeedingEffects"
 folder.Parent=workspace
 local camera=workspace.CurrentCamera
 local scope={folder=folder,camera=camera,player=player,order=order,fov=camera.FieldOfView,focus=camera.Focus}
 function scope:clear()
  if self.gui then self.gui:Destroy() end
  if self.lens then self.lens:Destroy() end
  if self.shade then Lighting.Ambient,Lighting.OutdoorAmbient=self.shade[1],self.shade[2] if self.shade[3] then self.shade[3].Density=self.shade[4] end end
  if self.restore then self.restore() end
  self.folder:Destroy()
  if camera.Parent then
   camera.FieldOfView=self.fov
   camera.Focus=self.focus
  end
 end
 return scope
end

-- Kolejne etapy są przerywalne. Kamera leci za jedzeniem od dłoni aż na ziemię, a ciastko LUCK gra w tym czasie na obrazie.
function Show.play(scope,info,hand,alive,skipping,showCard,clear)
 local cam=scope.camera
 local caught=info.landing~=nil and info.ghost~=nil
 local dir=V(info.velocity.X,0,info.velocity.Z)
 dir=dir.Magnitude>.01 and dir.Unit or -Z
 local right=dir:Cross(Y)
 local flight=info.flight
 local candy=Food.makeCandy(true,info.candy or 1)
 candy:ScaleTo(1.02)
 candy:PivotTo(F(hand))
 candy.Parent=scope.folder
 local trail=Power.trail(candy)
 local function rolling() return alive() and not skipping() end
 local function run(length,step)
  local elapsed=0
  while elapsed<length and rolling() do
   local dt=Run.PreRender:Wait()
   if not rolling() then break end
   elapsed=math.min(elapsed+dt,length)
   step(elapsed/length,dt,elapsed)
  end
 end
 local function aim(cf,fov,distance)
  cam.CFrame=cf
  cam.FieldOfView=fov
  cam.Focus=cf*F(0,0,-distance)
 end
 local function locate(t)
  local p=Food.positionAt(info.origin,info.velocity,t)
  p+=(hand-info.origin)*(1-sm(t,0,.4))
  return p
 end
 local initial=cam.CFrame
 local fov=cam.FieldOfView
 local start=os.clock()
 local released=false
 local function endCharge()
  if released then return end
  local t=os.clock()-start
  scope.power.step(Food.WINDUP+t)
  released=t>1.04
 end
 if not caught then
  run(flight,function(x,dt,t)
   endCharge()
   local p=locate(t)
   candy:PivotTo(F(p)*A(-t*3,t,0))
   trail(t,true)
   aim(initial:Lerp(F(p-dir*17+Y*7,p),sm(x,0,.4)),48,17)
  end)
  return
 end
 local landing=Motion.floor(info.landing)
 local world=workspace.Worlds
 local wc=world:GetPivot().Position
 local half=world.Size*.5
 local size=Settings.get(scope.player,"sameSize") and 1 or Ghosts.showSize(info.ghost,info.weight)
 local mutation=info.mutation or 0
 local fast=skipping()
 local first=Motion.new(scope.folder,info.ghost,fast and mutation or 0)
 local final=first
 if not fast and mutation>0 then final=Motion.new(scope.folder,info.ghost,mutation) end
 local viewport=cam.ViewportSize
 local aspect=math.max(.38,viewport.X/viewport.Y)
 local height=first.height
 local wide=first.width+.36*first.depth
 local baseDistance=math.max(15,height*2.7,wide*1.98/aspect)+first.depth*.39
 local depth=math.min(baseDistance*math.max(size,1)+6,2*half.Z-40)
 local point=landing-Z*math.clamp(first.depth*.44,2.1,3.8)
 local function spotFor(big,room)
  local edge=math.max(1,half.X-14-math.max(wide*.65,7)*big)
  return Motion.floor(V(math.clamp(point.X,wc.X-edge,wc.X+edge),landing.Y,
   math.clamp(point.Z,wc.Z-half.Z+16,wc.Z+half.Z-room-4)))
 end
 -- je tam, gdzie spadlo jedzenie, a olbrzym na czas pokazu przesuwa sie tam, gdzie ma dosc miejsca
 local home,stop=spotFor(1,baseDistance+6),spotFor(math.max(size,1),depth)
 local place=stop
 local ui=Paw.new(scope,info,stop,fast)
 local limit=math.max(1,size)
 -- jasniejsze cienie na czas pokazu: slonce swieci zwierzakowi w plecy, wiec inaczej przod jest ciemny
 local function shine(amount,far)
  local air=Lighting:FindFirstChildOfClass("Atmosphere")
  scope.shade=scope.shade or {Lighting.Ambient,Lighting.OutdoorAmbient,air,air and air.Density}
  if air and far then air.Density=scope.shade[4]/(1+far/130) end -- olbrzyma ogladamy z daleka, wiec mgla musi byc rzadsza
  Lighting.Ambient=scope.shade[1]:Lerp(BRIGHT,amount)
  Lighting.OutdoorAmbient=scope.shade[2]:Lerp(BRIGHT,amount)
 end
 local function makeRoom()
  if scope.restore then return end
  local width=math.max(11,wide*limit*.84)
  local there=clear(stop,width,depth,math.max(14,first.depth*limit))
  local here=(home-stop).Magnitude>1 and clear(home,math.max(11,wide*.84),baseDistance+6,14)
  scope.restore=function() there() if here then here() end end
 end
 local offset=landing-info.landing+Y*1.23
 local hold=Food.cookieTime(info)
 local airtime=flight+hold
 local function follow(elapsed)
  endCharge()
  local t=Food.flightAt(elapsed,flight,hold)
  local x=t/flight
  local p=locate(t)+offset*x*x
  candy:PivotTo(F(p)*A(-t*3.1,t*1.6,.11*math.sin(5*t)))
  trail(t,true)
  -- kamera od pierwszej chwili patrzy na jedzenie i dogania je
  local blend=sm(elapsed,0,.75)
  local eye=initial.Position:Lerp(p+right*(8*math.cos(x*3.7))+Y*(3.25+sm(x,.64,1)*6)-dir*10,blend)
  local turn=initial.Rotation:Lerp(F(eye,p+dir).Rotation,sm(elapsed,0,.3))
  local rush=math.sin(math.pi*x)
  -- podczas ciastka jedzenie jest nizej na ekranie, pod ciastkiem
  local under=.135*sm(elapsed,0,.4)*(1-sm(elapsed,hold*.82,hold+.25))
  aim(F(eye)*turn*A(under,0,.05*rush*math.sin(x*9)),fov+(44-fov)*blend+7*rush,12)
 end
 if rolling() then
  run(hold,function(x,_,t)
   follow(t)
   ui:spin(x)
  end)
 end
 ui:finishSpin()
 if rolling() then
  makeRoom()
  local approach=math.max(.75,Ghosts.sceneLength()-hold-.72)
  place=home
  local startPos=home-Z*9+Vector3.xAxis*2
  local function position(u)
   local where=startPos:Lerp(home,sm(u,0,1))
   return where+Y*(math.sin(math.pi*u)*first.bob)
  end
  local beginPet=math.min(.34,flight)
  local function viewPet(x)
   local eye=home+V(7-5*x,6.6,baseDistance*.95)
   return F(eye,home+Y*(height*.46+first.hover)+Z*.8)
  end
  run(airtime-hold,function(x,dt,t)
   follow(t+hold)
   local u=math.max(0,t-flight+beginPet)/(approach+beginPet)
   first:pose(position(u),pi+.18,1,-1,0,nil,true,dt)
   ui:banner(x*.47)
  end)
  trail(flight,false)
  local landed,landedFov=cam.CFrame,cam.FieldOfView
  -- uderzenie: ziemia odpowiada na rzut, a zwierzak podskakuje, gdy dobiegnie do niego fala
  local hit=rolling() and Impact.new(scope.folder,landing,Impact.strength(info.origin,landing,info.luck or 1),info.luck or 1)
  local shaking=Settings.get(scope.player,"shake")
  local squash=Impact.squash(candy)
  local thud=1
  local SCARE,SCARED=.2,.42
  run(approach,function(x,dt,t)
   while thud<=#hit.hits and t>=hit.hits[thud] do
    local loud=thud==1 and 1 or .4
    Sfx.play("Land",1-.25*hit.power,loud*(.9+.5*hit.power))
    if thud==1 then Sfx.play("Boom",.85-.25*hit.power,.3+.6*hit.power) end
    for _,s in Impact.sounds(landing) do Sfx.play(s[1],(s[2] or 1)*(thud==1 and 1-.15*hit.power or 1.15),(s[3] or 1)*loud*(.7+.5*hit.power)) end
    thud+=1
   end
   hit.step(t)
   local scared=math.clamp((t-SCARE)/SCARED,0,1)
   local jump=math.sin(math.min(scared*1.25,1)*pi)*(.7+1.5*hit.power)
   local u=(t+beginPet-scared*SCARED)/(approach+beginPet-SCARED)
   first:pose(position(u)-Z*math.sin(scared*pi)*(.5+.7*hit.power),pi+.18,1,-.8,jump,nil,scared<=0 or scared>=1,dt)
   local lift,flat=hit.food(t)
   squash(F(landing+Y*(1.15*flat+lift))*A(.12*math.min(lift,1.5),t,0),flat)
   ui:banner(.47+.53*x)
   local near=sm(t,.12,math.min(1,approach)) -- plynnie od jedzenia do zwierzaka, bez ciecia
   aim(landed:Lerp(viewPet(x),near),landedFov+(36-landedFov)*near,baseDistance)
   if shaking then cam.CFrame*=hit.shake(t) end
   shine(sm(x,0,1))
  end)
  if hit then
   squash(F(landing+Y*1.15)*A(0,approach,0))
   hit.destroy()
  end
  if rolling() then Creatures.once(first.model,"eat",1.77) end
  local chewed=false
  run(.72,function(x,dt,t)
   first:pose(home,pi+.18,1,t-.32,0,cam.CFrame.Position,false,dt)
   local mouth=first.mouth and first.mouth.TransformedWorldCFrame.Position+Z*.46 or first.model:GetPivot().Position
   local amount=sm(x,.25,.72)
   candy:ScaleTo(math.max(.012,1.02*(1-sm(x,.41,.72))))
   candy:PivotTo(F((landing+Y*1.15):Lerp(mouth,amount)))
   if not chewed and x>=.63 then Sfx.play("Bite") Sfx.play("Chew") chewed=true end
   aim(viewPet(1),36,baseDistance)
  end)
 end
 candy:Destroy()
 if not alive() then return end
 if not released then
  local charge=scope.folder:FindFirstChild("Windup")
  if charge then charge:Destroy() end
 end
 makeRoom()
 local age=0
 local lastAngle=pi+.19
 local function frame(pet,scale,lift,n,t,dt)
  age+=dt
  local focus=place+Y*((height*.515+first.hover)*scale+lift*.8)
  local dist=baseDistance*scale
  -- olbrzyma ogladamy z daleka, wiec kamera kolysze sie mniej, zeby nie wyjechac za sciany swiata
  local azimuth=(.07+.195*math.sin(age*1.12))*math.min(1,85/dist)
  local eye=focus+V(math.sin(azimuth)*dist,dist*.151,math.cos(azimuth)*dist)
  aim(F(eye,focus),36,dist)
  shine(1,dist)
  pet:pose(place,lastAngle,scale,age+.45,lift,eye,false,dt)
  ui:stage(n,t,dist,scale)
 end
 run(1.37,function(x,dt,t) frame(first,1,0,1,t,dt) end)
 run(1.45,function(x,dt,t)
  local a=sm(t,0,.55)
  lastAngle=pi+.19+.14*a
  if place~=stop then place=home:Lerp(stop,a) end
  frame(first,1+(size-1)*a,math.sin(a*pi)*math.min(size,1.5),2,t,dt)
 end)
 if first~=final then first:destroy() end
 place=stop
 if mutation>0 then run(1.56,function(x,dt,t) frame(final,size,0,3,t,dt) end) end
 if not alive() then return end
 local clicked=showCard()
 local elapsed=0
 while alive() and not clicked() do
  local dt=Run.PreRender:Wait()
  elapsed+=dt
  frame(final,size,0,4,elapsed,dt)
 end
end

-- Pozostali gracze widzą lot i karmienie bez przejęcia swojej kamery.
local active={}
function Show.observe(info,hand)
 local player=info.thrower
 if not player then return end
 if active[player] then active[player]:Destroy() end
 local group=Instance.new("Folder")
 group.Name="NearbyFeeding"
 active[player]=group
 group.Parent=workspace
 local function run(seconds,fn)
  local elapsed=0
  while elapsed<seconds and group.Parent do
   local dt=Run.PreRender:Wait()
   if not group.Parent then return end
   elapsed=math.min(seconds,elapsed+dt)
   fn(elapsed/seconds,dt,elapsed)
  end
 end
 local ok,err=pcall(function()
  local candy=Food.makeCandy(true,info.candy or 1)
  candy:ScaleTo(1.02)
  candy.Parent=group
  local trail=Power.trail(candy)
  local ground=info.landing and Motion.floor(info.landing)
  local hold=ground and Food.cookieTime(info) or 0
  run(info.flight+hold,function(x,_,elapsed)
   local t=Food.flightAt(elapsed,info.flight,hold)
   local here=Food.positionAt(info.origin,info.velocity,t)+(hand-info.origin)*(1-sm(t,0,.4))
   if ground then here+=(ground-info.landing+Y*1.15)*(t/info.flight)^2 end
   candy:PivotTo(F(here)*A(-t*3.1,elapsed*1.6,0))
   trail(elapsed,true)
  end)
  if not group.Parent or not ground or not info.ghost then return end
  trail(0,false)
  local pet=Motion.new(group,info.ghost,info.mutation)
  local base=Motion.floor(ground-Z*2.7)
  local seen=false
  for _,s in Impact.sounds(ground) do Sfx.near(s[1],ground,160,s[2],.6*(s[3] or 1)) end
  local hit=Impact.new(group,ground,Impact.strength(info.origin,ground,info.luck or 1),info.luck or 1,true)
  run(Ghosts.sceneLength()-hold,function(x,dt,t)
   if hit then
    hit.step(t)
    candy:PivotTo(F(ground+Y*(1.15+hit.food(t)))*A(0,t,0))
    if t>1.25 then hit.destroy() hit=nil end
   end
   local u=sm(x,0,.54)
   local shrink=sm(x,.83,1)
   pet:pose(base-Z*10*(1-u),pi+.18,1-.94*shrink,t,0,nil,u<1,dt)
   if x>=.54 and not seen then Creatures.once(pet.model,"eat",1.77) seen=true end
   if x>.73 and candy.Parent then candy:Destroy() Sfx.near("Chew",ground,140,1,.7) end
  end)
 end)
 group:Destroy()
 if active[player]==group then active[player]=nil end
 if not ok then warn("Widok karmienia: "..tostring(err)) end
end

return Show
