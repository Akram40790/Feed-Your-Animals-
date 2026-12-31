-- STWORY: nowe modele duszkow. Kazdy model lezy w folderze Models pod nazwa duszka, np. "Bee Ghost".
-- Gdy modelu brakuje albo stwory sa wylaczone, Ghosts.make buduje dawnego duszka z klockow.
-- W modelu: RootPart ze szkieletem, MeshPart "Body" i "Glow", przod to -Z, ziemia w punkcie 0, wielkosc jak duszek w skali 1.
-- Atrybuty modelu: Texture0 (zwykly) i Texture1-5 (mutacje), Glow0-5 (kolory swiecacych czesci),
-- GlowTextured (swiecace czesci maja wiele kolorow), Moves (sposob ruchu), idle / move / fly / eat / special (animacje).
-- Nowe zwierzeta z klockow maja tez: Voxel (nazwa pliku), Pace (studow na sekunde przy zwyklym kroku w skali 1),
-- Flies (jak czesto leca zamiast isc, 0-1), Low i High (rogi stojacego zwierzecia).
-- Poprzednie modele leza w ServerStorage.StareZwierzeta: zeby do nich wrocic, wystarczy przeniesc je tu pod nazwa Models.
local Creatures = {}

Creatures.ACTIVE = true -- false = wszedzie dawne duszki
Creatures.GROUND = -2.667 -- tu sa stopy stwora; razem z polozeniem "Handle" daje to 4.6 * wielkosc nad ziemia

local models = script:WaitForChild("Models")

function Creatures.find(name: string): Model?
	return if Creatures.ACTIVE then models:FindFirstChild(name) else nil
end

-- Wklada stwora do modelu duszka jako "Creature" i przyczepia go do "Handle"
function Creatures.dress(template: Model, into: Model, handle: BasePart, scale: number, anchored: boolean, mutation: number?)
	local copy = template:Clone()
	copy.Name = "Creature"
	copy:ScaleTo(copy:GetScale() * scale)
	copy:PivotTo(CFrame.new(0, Creatures.GROUND * scale, 0))
	local number = mutation or 0
	local texture = template:GetAttribute("Texture" .. number)
	for _, part in copy:GetChildren() do
		if not part:IsA("BasePart") then
			continue
		end
		part.Anchored = anchored
		part.CanCollide, part.CanTouch, part.CanQuery, part.Massless = false, false, false, true
		if part.Name == "Body" then
			part.TextureID = texture
		elseif part.Name == "Glow" then
			part.CastShadow = false
			if template:GetAttribute("GlowTextured") and (number == 0 or not template:GetAttribute("Voxel")) then
				part.Material = Enum.Material.SmoothPlastic
				part.TextureID = texture
			else
				-- wielkie swiecace czesci olbrzyma sa troche ciemniejsze, bo inaczej ich blask zalewa ekran
				part.Color = template:GetAttribute("Glow" .. number):Lerp(Color3.new(), 0.15 * math.clamp((scale - 4) / 5, 0, 1))
			end
		end
	end
	if not anchored then
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = handle, copy.PrimaryPart
		weld.Parent = copy.PrimaryPart
	end
	into:SetAttribute("Creature", template:GetAttribute("Moves"))
	copy.Parent = into
end

-- Skad i gdzie patrzy kamera obrazka, zeby caly stwor byl widoczny (kat widzenia 30 stopni)
local views: { [string]: { Vector3 } } = {}
function Creatures.view(name: string): (Vector3?, Vector3?)
	local template = Creatures.find(name)
	if not template then
		return nil, nil
	end
	if not views[name] then
		local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
		for _, part in { template.Body, template.Glow } do
			local at = template:GetPivot():PointToObjectSpace(part.Position)
			low, high = low:Min(at - part.Size / 2), high:Max(at + part.Size / 2)
		end
		low, high = template:GetAttribute("Low") or low, template:GetAttribute("High") or high
		local size = high - low
		local middle = (low + high) / 2 + Vector3.yAxis * Creatures.GROUND
		local reach = math.max(size.Y, size.X * 0.9 + size.Z * 0.45)
		local away = reach * 1.06 / (2 * math.tan(math.rad(15))) + size.Z * 0.3
		views[name] = { middle + Vector3.new(-0.42, 0.16, -1).Unit * away, middle }
	end
	return views[name][1], views[name][2]
end

-- ANIMACJE, tylko u gracza. Zmiana ruchu jest plynna.
local playing: { [Model]: { tracks: { [string]: AnimationTrack }, now: string? } } = setmetatable({}, { __mode = "k" }) :: any
local animations: { [string]: Animation } = {}

local function trackOf(creature: Model, clip: string): AnimationTrack?
	local state = playing[creature]
	if not state then
		state = { tracks = {} }
		playing[creature] = state
	end
	local track = state.tracks[clip]
	if not track then
		local controller = creature:FindFirstChild("AnimationController")
		local animator = controller and controller:FindFirstChildOfClass("Animator")
		local id = creature:GetAttribute(clip)
		if not animator or not id or not creature:IsDescendantOf(workspace) then
			return nil -- jeszcze sie nie wczytal
		end
		local animation = animations[id]
		if not animation then
			animation = Instance.new("Animation")
			animation.AnimationId = id
			animations[id] = animation
		end
		track = animator:LoadAnimation(animation)
		state.tracks[clip] = track
	end
	return track
end

-- "idle" i "move" graja w kolko; ponowne wywolanie zmienia tylko szybkosc
function Creatures.play(owner: Instance, clip: string, speed: number?)
	local creature = owner:FindFirstChild("Creature") :: Model?
	local track = creature and trackOf(creature, clip)
	if not creature or not track then
		return
	end
	local state = playing[creature]
	if state.now ~= clip then
		local old = state.now and state.tracks[state.now]
		local fade = if clip == "fly" or state.now == "fly" then 0.6 else 0.25 -- start i ladowanie trwaja dluzej
		if old then
			old:Stop(fade)
		end
		state.now = clip
		track.Looped = true
		track:Play(fade, 1, speed or 1)
		if clip == "idle" then
			track.TimePosition = math.random() * (if creature:GetAttribute("Voxel") then 3.9 else 2.9) -- stwory nie ruszaja sie w jednym rytmie
		end
	else
		track:AdjustSpeed(speed or 1)
	end
end

-- "eat" i "special" graja raz, na wierzchu
function Creatures.once(owner: Instance, clip: string, speed: number?)
	local creature = owner:FindFirstChild("Creature") :: Model?
	local track = creature and trackOf(creature, clip)
	if track and not track.IsPlaying then
		track.Looped = false
		track:Play(0.15, 1, speed or 1)
		if creature:GetAttribute("Voxel") then
			task.delay(2.65 / (speed or 1), track.Stop, track, 0.3) -- ruch trwa 3 s, koniec plynnie przechodzi w stanie
		end
	end
end

-- Czy gra teraz "special" (wtedy zwierze nie stoi, tylko pokazuje, co potrafi)
function Creatures.showing(owner: Instance): boolean
	local creature = owner:FindFirstChild("Creature") :: Model?
	local state = creature and playing[creature]
	local track = state and state.tracks.special
	return track ~= nil and track.IsPlaying
end

function Creatures.stop(owner: Instance)
	local creature = owner:FindFirstChild("Creature") :: Model?
	local state = creature and playing[creature]
	if state and state.now then
		for _, track in state.tracks do
			track:Stop(0)
		end
		state.now = nil
	end
end

return Creatures
