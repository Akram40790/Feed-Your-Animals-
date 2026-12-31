-- Wysokość liczymy z widocznego ciała. Niewidzialny uchwyt ma inny środek.
local storage=script.Parent.Parent
local Ghosts=require(storage.Ghosts)
local Creatures=require(storage.Creatures)
local Stance=require(storage.Creatures.Stance)
local Motion={}
local V,F,A=Vector3.new,CFrame.new,CFrame.Angles
local Y=Vector3.yAxis
local function ease(t) t=math.clamp(t,0,1) return t*t*(3-2*t) end

-- Wypustki, piasek i plamy trawy mogą mieć wyłączone CanQuery.
function Motion.floor(point)
 local world=workspace:FindFirstChild("Worlds")
 if not world then return point end
 local rp=RaycastParams.new()
 rp.FilterType=Enum.RaycastFilterType.Include
 rp.FilterDescendantsInstances={world}
 local hit=workspace:Raycast(point+Y*4,-Y*10,rp)
 if not hit or math.abs(hit.Position.Y-point.Y)>1 then return point end
 local surface=hit.Position.Y
 for _,p in ipairs(hit.Instance.Parent:GetChildren()) do
  if p:IsA("BasePart") and (p.Name=="Wypustki4x4" or p.Name=="Plama") and p.Transparency<.95 then
   local at=p.CFrame:PointToObjectSpace(point)
   if math.abs(at.X)<=p.Size.X*.5 and math.abs(at.Z)<=p.Size.Z*.5 and math.abs(at.Y)<1 then
    surface=math.max(surface,p.Position.Y+p.Size.Y*.5)
   end
  end
 end
 return V(point.X,surface,point.Z)
end

function Motion.new(parent,id,mutation)
 local model=Ghosts.make(id,1.3,true,mutation)
 local rig=model:FindFirstChild("Creature")
 local body=rig and rig:FindFirstChild("Body")
 local mode=model:GetAttribute("Creature")
 local voxel=rig~=nil and rig:GetAttribute("Voxel")~=nil
 local flies=voxel and rig:GetAttribute("Flies")~=nil
 local air=not voxel and (mode=="fly" or mode=="float" or not body)
 local light=model.PrimaryPart:FindFirstChildOfClass("PointLight")
 if light then light.Enabled=false end
 local self={model=model,air=air,name=Ghosts.LIST[id].model}
 local initial=model:GetScale()
 local cf,size
 if body then cf,size=body.CFrame,body.Size else cf,size=model:GetBoundingBox() end
 local rel=model:GetPivot():ToObjectSpace(cf)
 local span=rel.XVector:Abs()*size.X+rel.YVector:Abs()*size.Y+rel.ZVector:Abs()*size.Z
 self.sole=(span.Y*.5-rel.Y)/initial
 self.height=span.Y/initial
 self.width=span.X/initial
 self.depth=span.Z/initial
 self.bob=(air or flies) and .43 or 0
 if voxel then -- punkt zero modelu lezy na ziemi, a rogi sa zmierzone w pozie stania
  local k=rig:GetScale()/initial
  local low,high=rig:GetAttribute("Low"),rig:GetAttribute("High")
  self.sole=-model:GetPivot():PointToObjectSpace(rig:GetPivot().Position).Y/initial
  self.height=high.Y*k
  self.width=(high.X-low.X)*k
  self.depth=(high.Z-low.Z)*k
  self.pace=rig:GetAttribute("Pace")*k
 end
 self.hover=if air then (if mode=="fly" then 1.57 else 1.08) else 0
 self.mouth=rig and (rig:FindFirstChild("jaw",true) or rig:FindFirstChild("Jaw",true) or rig:FindFirstChild("head",true) or rig:FindFirstChild("Head",true))
 model:PivotTo(F(0,-500,0))
 model.Parent=parent
 Creatures.play(model,air and "move" or "idle",1)
 local previousSize=-1
 local before,rate
 local rest
 local marks={}
 if rig and not air then
  for _,key in ipairs({"flf.L","flf.R","hlf.L","hlf.R","FPL","FPR","PawFL","PawFR","BPL","BPR","PawBL","PawBR","APL","APR","CPL","CPR","DPL","DPR"}) do
   local bone=rig:FindFirstChild(key,true)
   if bone then
    local shadow=Instance.new("Part")
    shadow.Name="PawShadow"
    shadow.Anchored=true shadow.CanCollide=false shadow.CanQuery=false shadow.CanTouch=false
    shadow.CastShadow=false shadow.Shape=Enum.PartType.Cylinder shadow.Transparency=1
    shadow.Material=Enum.Material.SmoothPlastic shadow.Color=Color3.fromRGB(57,36,55)
    shadow.Parent=parent
    table.insert(marks,{bone,shadow})
   end
  end
 end
 function self:pose(point,angle,scale,t,lift,eye,walking,dt)
  if math.abs(model:GetScale()-scale)>.0005 then model:ScaleTo(scale) end
  local rise=lift
  if air then rise+=scale*(self.hover+.28*math.sin(t*3.4)+.11*math.sin(t*6.8)) end
  local roll=if air then .064*math.sin(2.7*t) else 0
  local yaw=angle+(if air then .12*math.sin(t*1.72) else 0)
  model:PivotTo(F(point+Y*(self.sole*scale+.019+rise))*A(0,yaw,roll))
  if voxel then
   if walking and before and dt>0 then
    local now=math.clamp(((point-before)*V(1,0,1)).Magnitude/dt/(self.pace*scale),.5,3)
    rate=rate and rate+(now-rate)*math.min(dt*8,1) or now
   end
   before=point
   Creatures.play(model,walking and (flies and "fly" or "move") or "idle",walking and (flies and 1.1 or rate or 1.5) or 1)
  else
   Creatures.play(model,(air or walking) and "move" or "idle",walking and 1.58 or (air and 1.06 or .86))
  end
  if not air and not walking and rig and rig.PrimaryPart:FindFirstChild("root") and eye then
   if math.abs(previousSize-scale)>.0005 then
    previousSize=scale
    rest=Stance.build(rig,self.name,scale)
   end
   rest(math.max(t,0),math.min(dt,.06),eye,ease((t+.15)/.4))
  end
  for _,pair in ipairs(marks) do
   local paw=pair[1].TransformedWorldCFrame.Position
   local shade=pair[2]
   shade.Size=V(.016,.68*scale,.91*scale)
   shade.CFrame=F(paw.X,point.Y+.01,paw.Z)*A(0,yaw,math.pi/2)
   shade.Transparency=walking and 1 or 1-.18*math.exp(-lift*2)
  end
 end
 function self:destroy()
  for _,pair in ipairs(marks) do pair[2]:Destroy() end
  model:Destroy()
 end
 return self
end
return Motion
