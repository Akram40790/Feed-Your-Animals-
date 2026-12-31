-- Efekty są tylko na kliencie. Kamienie nie mają kolizji i nie zmieniają terenu.
local Food=require(script.Parent)
local Sfx=require(script.Parent.Parent.Sfx)
local Settings=require(script.Parent.Parent.GameSettings)
local PowerThrow={}
local V,F,A = Vector3.new,CFrame.new,CFrame.Angles
local pi,sin,cos,rad = math.pi,math.sin,math.cos,math.rad
local C = Color3.fromHex
local Y,Z = Vector3.yAxis,Vector3.zAxis
local neon=Enum.Material.Neon
local rng=Random.new()
local function rand(a,b) return rng:NextNumber(a,b) end
local function ramp(t,a,b) return math.clamp((t-a)/(b-a),0,1) end
local function sm(t,a,b) local f=ramp(t,a,b) return f*f*(3-2*f) end
local function part(parent,col,material)
	local p=Instance.new("Part")
	p.Anchored=true
	p.CanCollide=false
	p.CanTouch=false
	p.CanQuery=false
	p.CastShadow=false
	p.TopSurface=Enum.SurfaceType.Smooth
	p.BottomSurface=Enum.SurfaceType.Smooth
	p.Color=C(col)
	p.Material=material or Enum.Material.SmoothPlastic
	p.Parent=parent
	return p
end
local function rod(p,a,b,w,trans,h)
 local len=(a-b).Magnitude
 if trans>=1 or len<.005 or w<.003 then p.Transparency=1 return end
 p.Size=V(w,h or w,len+.018) p.CFrame=CFrame.lookAt((a+b)*.5,b) p.Transparency=trans
end

local function polar(a) return V(cos(a),0,sin(a)) end

function PowerThrow.begin(folder,character,root,humanoid,direction,player)
 local demo=Instance.new("Folder")
 demo.Name="Windup"
 demo.Parent=folder
 local right=direction:Cross(Y).Unit
 local Z=-direction
 local height=math.max(humanoid.HipHeight+root.Size.Y*.5,root.Size.Y*1.35)
 local rp=RaycastParams.new()
 rp.FilterType=Enum.RaycastFilterType.Exclude
 rp.FilterDescendantsInstances={character,folder}
 rp.RespectCanCollide=true
 local floor=workspace:Raycast(root.Position,-Y*(height+2),rp)
 local origin=floor and floor.Position or root.Position-Y*height
 local unit=math.clamp(height/4.15,.62,3.8)
 local shaking=Settings.get(player,"shake")
 local pulse=part(demo,"FFA446")
 pulse.Transparency=1
 local light=Instance.new("PointLight")
 light.Color=C("FFBF61")
 light.Range=11*unit
 light.Parent=pulse
 local release=origin+Y*6*unit
 local previous=-1
 local cracks,rocks,dust,rings,bolts={},{},{},{},{}
local center=origin+right*.74+Y*.055+Z*.39
 local ember,white=C("FF7A14"),C("FFF3BE")
 local hearth=part(demo,"FFA446") hearth.Transparency=1 hearth.Size=V(.2,.2,.2) hearth.CFrame=F(center+Y*1.6*unit)
 local heat=Instance.new("PointLight") heat.Color=C("FF9A3C") heat.Range=13*unit heat.Brightness=0 heat.Parent=hearth
local function fissure(a,b,w,delay)
 table.insert(cracks,{part(demo,"402638"),part(demo,"FF9D19",neon),a,b,w,delay,((a+b)*.5-center).Magnitude/unit})
end
for j=1,8 do
 local theta=j*.785+rand(-.16,.16)
 local pos=center+.22*polar(theta)
 for k=1,5 do
  local tip=pos+polar(theta+rand(-.57,.57))*rand(.8,1.58)*unit
  fissure(pos,tip,.45-k*.057,.29+k*.035+rand(0,.045))
  if k==3 then
   local c=tip+polar(theta+1.05)*rand(.55,1.32)
   fissure(tip,c,.12,.43+k*.044)
   fissure(c,c+polar(theta+.54)*.59,.07,.49+k*.044)
  end
  pos=tip
 end
end
for j=1,28 do
 local a=j*2.4 local dir=polar(a)
 local r=j<=16 and rand(2.83,4.4) or rand(3.2,6)
 local size=(j<=16 and rand(.72,1.48) or rand(.19,.62))*unit
 local p=part(demo,({"CB8946","80472E","E4A84E","A86436"})[j%4+1])
 p.Size=V(size,size*rand(.55,1.12),size*rand(.71,1.47)) p.CastShadow=true
 local cap=part(demo,j%2==0 and "FFE49C" or "EDC570")
 cap.Size=V(p.Size.X+.012,.10,p.Size.Z+.015)
 table.insert(rocks,{p,cap,dir,r*unit,size,rand(0,6),rand(.18,.84),j<=16,rand(0,.3)})
end
for j=1,28 do
 local p=part(demo,j%3==0 and "FFF6AF" or (j%3==1 and "36EEFF" or "FF8B22"),neon)
 table.insert(dust,{p,rand(0,2*pi),rand(.06,.14),rand(.6,1.4),rand(0,1),rand(2,7)})
end
for j=1,3 do
 local row={} for k=1,20 do row[k]=part(demo,({"FFF1AC","42EFFF","FFF9CE"})[j],neon) end
 table.insert(rings,row)
end
for j=1,3 do local row={} for k=1,10 do row[k]=part(demo,j%2==1 and "63EFFF" or "FFE586",neon) end table.insert(bolts,row) end

 local function step(elapsed)
  if elapsed>Food.WINDUP+1.04 then
   if demo.Parent then demo:Destroy() end
   return
  end
  local t=elapsed*1.8/Food.WINDUP
  local dt=t-1.8
  local flying=dt>=0
  local grip=character:FindFirstChild("Candy") or character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
  if not flying and grip then release=grip:GetPivot().Position end
  local foodpos=release
  local power=sm(t,.34,1.58)
  pulse.CFrame=F(foodpos)
  light.Brightness=(.1+.5*power)*(1-sm(dt,.02,.36))
  if previous<.34 and t>=.34 then Sfx.play("Boom",.73,.63) end
  if previous<.02 and t>=.02 then Sfx.play("Open",.6,1.6) end -- kucniecie
  if previous<.36 and t>=.36 then Sfx.play("Crack") end
  if previous<.5 and t>=.5 then Sfx.play("Stones",1.1) end
  if previous<.8 and t>=.8 then Sfx.play("Zap",.8,.6) end
  if previous<1.82 and t>=1.82 then Sfx.play("Whoosh") end
  if previous<2.12 and t>=2.12 then Sfx.play("Stones",.9,.8) end -- kamienie spadaja
  if previous<1.35 and t>=1.35 then Sfx.play("Swing",1.3,.73) end
  if previous<1.7 and t>=1.7 then Sfx.play("Throw",1.1,1) end
  if previous<1.8 and t>=1.8 then Sfx.play("Boom",1.2,.69) end
  previous=t
 local disappear=sm(t,2.14,2.82)
 heat.Brightness=(.75*power+1.1*math.exp(-math.max(dt,0)*5)*(flying and 1 or 0))*(1-disappear)
 local blast=flying and math.exp(-dt*4.5) or 0
 for _,v in ipairs(cracks) do
  local a,b,w=v[3],v[4],v[5]
  local extent=sm(t,v[6],v[6]+.11)
  local endp=a:Lerp(b,extent)
  if extent<1 or disappear>0 or not v[8] then rod(v[1],a,endp,w*1.5,disappear,.045) v[8]=extent>=1 end
  local wave=(.5+.5*sin(t*13-v[7]*1.5))^3*power
  v[2].Color=ember:Lerp(white,math.min(1,.15*power+.75*wave+blast))
  rod(v[2],a+Y*.028,endp+Y*.028,w*(.36+.26*power+.34*wave+.6*blast),.04+.96*disappear,.03)
 end
 for i,v in ipairs(rocks) do
  local p,cap,dir,r,size,ph,h,big,delay=table.unpack(v)
  local u=t-.33-delay
  local jump=math.max(0,1-((u-.17)/.17)^2)
  local lift=sm(u,0,.32)
  local base=big and size*.22 or size*.3
  local function rise(at,k) return big and (.06+h*.55*k+h*.9*power*(.6+.4*sin(at*4+ph))) or (.2+k*h+power*h*4.85+.3*sin(at*5+ph)*power) end
  local air,out,turn=0,0,0
  if dt<=0 then
   air=rise(t,jump) turn=t
   if power>.1 then air+=.05*sin(t*61+ph*7)*power end
  else
   -- zwykly rzut ukosny z jednym odbiciem
   local v0,g=(big and 7 or 11)+h*5,74
   local h0=rise(1.8,0)
   local hit=(v0+math.sqrt(v0*v0+2*g*h0))/g
   local v1=(g*hit-v0)*.27
   local again=2*v1/g
   if dt<hit then air=h0+v0*dt-.5*g*dt*dt
   elseif dt<hit+again then local q=dt-hit air=v1*q-.5*g*q*q end
   out=math.min(dt,hit)*(big and 5 or 11)+math.clamp(dt-hit,0,again)*3
   turn=1.8+math.min(dt,hit)*2.2+math.clamp(dt-hit,0,again)*.8
  end
  local fall=sm(dt,.8,1.03)
  local pos=center+dir*(r+out)+Y*(air*lift+base-size*(1.1*(1-lift)+1.1*fall))
  local cf=F(pos)*A(.36*sin(ph)+jump*.25+(big and (turn-1.8*sm(t,0,1.8))*1.1 or turn*2),ph+turn*.4,.49*cos(ph)+(big and 0 or turn*.6))
  p.CFrame=cf cap.CFrame=cf*F(0,p.Size.Y*.5,0)
  p.Transparency=(u<0 or fall>=1) and 1 or 0 cap.Transparency=p.Transparency
 end
 for i,v in ipairs(dust) do
  local p,a,w,s,phase,r=table.unpack(v)
  local cycle=(t*s+phase)%1
  local dir=polar(a+t*.57)
  local pos=center+dir*r*(1-.46*cycle)+Y*(cycle*5.7*unit)
  local vec=Y*(.16+.58*cycle)+polar(a+t*.57+1.57)*.22
  local alpha=1-sm(t,.31,.72)*math.sin(pi*cycle)
  if flying then
   local u=dt*s
   local out=right*cos(a)+Y*sin(a)-Z*.5
   pos=release+out*(1+u*r*3)-Z*u*15
   vec=(out-Z)*(.6+phase*1.4)
   alpha=sm(u,.04,.62)
  end
  rod(p,pos,pos+vec,w,alpha)
 end
 for i,row in ipairs(rings) do
  local u=ramp(t,({.32,1.76,1.82})[i],({.94,2.33,2.25})[i])
  local radius=.54+(1-(1-u)^2)*(i==1 and 7 or (i==2 and 10 or 5))
  local function at(a)
   if i==3 then return release+(right*cos(a)+Y*sin(a)+Z*sin(a)*.35)*radius*unit-Z*3*u end
   return center+polar(a)*radius*unit+Y*(.25+u*.36)
  end
  for k,p in ipairs(row) do
   rod(p,at(k*pi/10),at((k+1)*pi/10),(.17-.13*u),u==0 and 1 or u^1.4)
  end
 end
 for i,row in ipairs(bolts) do
  local u=sm(t,.6+i*.09,1.59)
  local function at(k)
   local f=k/10
   local theta=i*pi*2/3+t*4+f*2.1
   local goal=foodpos+polar(theta)*1.3
   return center:Lerp(goal,f)+polar(theta)*((1-f)*3.9)+Y*(.17+.13*sin(k*2+t*24))
  end
  for k,p in ipairs(row) do
   rod(p,at(k-1),at(k),.05+.075*k/10,(t>1.795 or k>u*10) and 1 or .12)
  end
 end

 end
 local function camera(elapsed)
  local t=elapsed*1.8/Food.WINDUP
  local charge=sm(t,0,1.56)
  local punch=sm(t,1.6,1.84)
  local angle=.32+charge*.84+punch*.34
  local radius=18.6-2.1*charge+4.1*punch
  local eye=origin+((right*sin(angle)-Z*cos(angle))*radius+Y*(8.7-charge*3.1+punch*1.35))*unit
  local focus=origin+(Y*(3.54+.6*charge)-Z*(.5+2.2*punch))*unit
  local hitting=t>1.8 and math.exp(-(t-1.8)*9) or 0
  local shake=shaking and (.16*sm(t,.30,.34)*(1-sm(t,.34,.68))+.035*charge*(1-punch)+.22*hitting)*unit or 0
  local shot=F(eye,focus)*F(shake*sin(99*t),shake*cos(76*t),0)*A(0,0,rad(-3.2*charge+4.4*punch))
  return shot,43+5*sm(t,.3,.49)-10*charge+24*punch
 end
 return {step=step,camera=camera,hand=function() return release end}
end

-- Ślad porusza się wzdłuż rzeczywistej trajektorii jedzenia.
function PowerThrow.trail(candy)
 local trails={}
 for n,col in ipairs({"FFF4CE","42EDFF","FFBE26","87FFFA"}) do
  local a,b=Instance.new("Attachment"),Instance.new("Attachment")
  a.Parent=candy.PrimaryPart b.Parent=candy.PrimaryPart
  local band=Instance.new("Trail")
  band.Attachment0=a band.Attachment1=b
  band.Color=ColorSequence.new(C(col))
  band.LightEmission=1 band.FaceCamera=true band.Lifetime=n==1 and .5 or .38
  band.MaxLength=34 band.MinLength=.025
  band.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.25),NumberSequenceKeypoint.new(.4,.55),NumberSequenceKeypoint.new(1,1)})
  band.WidthScale=NumberSequence.new(1,.03)
  band.Parent=candy.PrimaryPart
  trails[n]={a,b,band}
 end
 local sparks=Instance.new("ParticleEmitter")
 sparks.Texture="rbxasset://textures/particles/sparkles_main.dds"
 sparks.Color=ColorSequence.new(C("FFF6C8"),C("FFB52E")) sparks.LightEmission=1
 sparks.Size=NumberSequence.new(.9,0) sparks.Transparency=NumberSequence.new(0,1)
 sparks.Lifetime=NumberRange.new(.35,.65) sparks.Rate=42 sparks.Speed=NumberRange.new(2,7) sparks.SpreadAngle=Vector2.new(180,180)
 sparks.Parent=candy.PrimaryPart
 return function(t,on)
  sparks.Enabled=on
  for n,row in ipairs(trails) do
   local angle=t*12+n*pi*2/3
   local r=n==1 and 0 or 1.2+.25*sin(t*9+n)
   local w=n==1 and .3 or .13
   local center=V(r*cos(angle),r*sin(angle),.15)
   row[1].Position=center+Y*w row[2].Position=center-Y*w
   row[3].Enabled=on
  end
 end
end
return PowerThrow
