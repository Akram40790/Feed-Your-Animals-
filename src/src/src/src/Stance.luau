-- STANIE: jak zwierze stoi na karcie po trafieniu i w bazie, gdy sie zatrzyma.
-- Stopy sa przyklejone do ziemi, a cialo nad nimi oddycha i przenosi ciezar. Glowa rozglada sie i wraca do gracza,
-- uszy czasem drgna, a na poczatku zwierze przezuwa ostatni kes i podnosi glowe.
-- Ptaki, owady i ryby nie graja tu animacji lotu: maja zlozone skrzydla i opieraja sie o ziemie.
-- Kosci modeli sa ustawione rowno z modelem (przod to -Z), wiec obroty ponizej sa zwyklymi obrotami X, Y, Z w stopniach.
local RunService = game:GetService("RunService")

local Stance = {}

type Pose = { [string]: { number } }
-- still = bez animacji z modelu; y = o ile przesunac cale zwierze w gore lub w dol (skala 1)
-- pose = obroty kosci; nazwa bez .L / .R oznacza obie strony, a prawa jest odbiciem lewej
-- wing = zlozone skrzydlo: kosc -> kierunek skrzydla po zlozeniu i kierunek jego gornej strony (lewa strona)
-- look = najwiekszy obrot glowy, sway = jak mocno pracuje cialo
type Wing = { bone: string, from: Vector3, span: Vector3, top: Vector3, under: string? }
type Info = { still: boolean?, y: number?, pose: Pose?, wing: { Wing }?, look: number?, sway: number?, body: string? }

local v = Vector3.new
local function bird(from1: Vector3, from2: Vector3, span1: Vector3, span2: Vector3): { Wing }
	return {
		{ bone = "w1", from = from1, span = span1, top = v(-1, 0.25, 0) },
		{ bone = "w2", from = from2, span = span2, top = v(-1, 0.25, 0), under = "w1" },
	}
end

local MODELS: { [string]: Info } = {
	["Parrot Ghost"] = { wing = bird(v(-0.7, 0.4, 0.1), v(-2.3, 0.9, 0), v(-0.3, -0.8, 0.25), v(0.02, -0.36, 0.9)), pose = { tail2 = { -5, 0, 0 } } },
	["Rainbow Ghost"] = { wing = bird(v(-0.7, 0.4, 0.3), v(-2.2, 0.7, 0.2), v(-0.35, -0.7, 0.1), v(-0.12, -0.42, 0.85)) },
	["Thunder Ghost"] = { still = true, y = -0.38, wing = bird(v(-0.7, 0.5, 0.2), v(-2.4, 0.7, -0.1), v(-0.3, -0.7, 0.25), v(0.02, -0.3, 0.95)) },
	["DJ Ghost"] = { pose = { w1 = { 0, 38, 14 }, w2 = { 0, 26, 8 }, f0 = { 0, 0, 38 }, f1 = { 0, 0, 22 }, f2 = { 0, 0, 6 } } },
	["Statue Ghost"] = { pose = { w1 = { 0, 38, 10 }, w2 = { 0, 26, 8 }, f0 = { 0, 0, 38 }, f1 = { 0, 0, 22 }, f2 = { 0, 0, 6 } } },
	["Dragon Ghost"] = { pose = { w1 = { 0, 34, 0 }, w2 = { 0, 22, 8 }, f0 = { 0, 0, 34 }, f1 = { 0, 0, 24 }, f2 = { 0, 0, 12 } } },
	["Bee Ghost"] = {
		still = true, y = -1.22, look = 16,
		pose = { abd1 = { -14, 0, 0 }, abd2 = { -10, 0, 0 } },
		wing = {
			{ bone = "w1", from = v(-3.1, 1.5, 1.3), span = v(-0.5, 0.3, 0.9), top = v(-0.2, 1, 0) },
			{ bone = "v1", from = v(-2.3, 0.5, 2), span = v(-0.7, 0.16, 0.8), top = v(-0.2, 1, 0) },
		},
	},
	["Fairy Ghost"] = { still = true, y = -1.78, look = 14, pose = { body = { -36, 0, 0 }, head = { 28, 0, 0 }, abd1 = { -34, 0, 0 }, abd2 = { -16, 0, 0 }, w1 = { 8, 0, 10 }, v1 = { -14, 0, 4 }, str1 = { -30, 0, 0 } } },
	["Water Ghost"] = { still = true, y = -1.5, look = 9, pose = { body = { 5, 0, 0 }, head = { 4, 0, 0 }, w1 = { 0, 0, -7 }, pel = { 0, 0, -24 }, tail1 = { -6, 7, 0 }, tail2 = { -4, 10, 0 }, tail3 = { 0, 12, 0 } } },
	["Cosmic Ghost"] = { still = true, y = -1.42, look = 9, pose = { body = { 15, 0, 0 }, head = { 4, 0, 0 }, w1 = { 0, 0, -10 }, w2 = { 0, 0, 20 }, f0 = { 0, 0, 22 }, tail1 = { -11, 6, 0 }, tail2 = { -6, 10, 0 }, tail3 = { -3, 12, 0 } } },
	["Jellyfish Ghost"] = { still = true, y = -0.1, look = 10 },
	["Donut Ghost"] = { look = 8 },
	["Pharaoh Ghost"] = { look = 9 },
	["Black Hole Ghost"] = { look = 14 },
	["Knight Ghost"] = { look = 10 },
}
Stance.MODELS = MODELS

-- Nogi z trzech kosci: gorna, dolna, stopa; dz = o ile stopa stoi dalej (+ do tylu), zeby zwierze nie stalo jak stol
local LEGS = {
	{ "flu", "fll", "flf", -0.1, 0.1 },
	{ "hlu", "hll", "hlf", 0.13, -0.07 },
	{ "l0u", "l0l", "l0f", 0, 0 }, { "l1u", "l1l", "l1f", 0, 0 }, { "l2u", "l2l", "l2f", 0, 0 }, { "l3u", "l3l", "l3f", 0, 0 },
	{ "lu0", "ll0", "lf0", 0, 0 }, { "lu1", "ll1", "lf1", 0, 0 }, { "lu2", "ll2", "lf2", 0, 0 }, { "lu3", "ll3", "lf3", 0, 0 },
}

local function ease(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function turn(angles: { number }): CFrame
	return CFrame.fromOrientation(math.rad(angles[1]), math.rad(angles[2]), math.rad(angles[3]))
end

-- Odbicie obrotu na druga strone ciala
local function mirror(cf: CFrame): CFrame
	local _, _, _, a, b, c, d, e, f, g, h, i = cf:GetComponents()
	return CFrame.new(0, 0, 0, a, -b, -c, -d, e, f, -g, h, i)
end

-- Uklad skrzydla: X = wzdluz skrzydla, Y = gorna strona
local function frame(span: Vector3, top: Vector3): CFrame
	local x = span.Unit
	local z = x:Cross(top).Unit
	return CFrame.fromMatrix(Vector3.zero, x, z:Cross(x), z)
end

local function between(a: Vector3, b: Vector3): CFrame
	return CFrame.fromRotationBetweenVectors(a.Unit, b.Unit)
end

-- Przygotowuje zwierze i zwraca funkcje, ktora uklada kosci dla czasu t. eye = na kogo patrzy (swiat), size = jak duze i ciezkie.
-- share: 1 = calkiem stoi, 0 = tylko animacja z modelu, pomiedzy = plynne przejscie. Do 1.7 s zwierze przezuwa ostatni kes.
function Stance.build(creature: Model, name: string, size: number): (number, number, Vector3?, number?) -> ()
	local info: Info = MODELS[name] or {}
	local scale = creature:GetScale()
	local rootPart = creature.PrimaryPart :: BasePart
	local order: { Bone }, bind: { [Bone]: Vector3 }, at: { [string]: Bone } = {}, {}, {}
	local spot: { [Bone]: Vector3 } = {} -- gdzie kosc jest w modelu, gdy nic sie nie rusza
	local function walk(from: Instance, where: Vector3)
		for _, bone in from:GetChildren() do
			if bone:IsA("Bone") then
				bind[bone] = bone.CFrame.Position
				spot[bone] = where + bone.CFrame.Position
				at[bone.Name] = bone
				table.insert(order, bone)
				walk(bone, spot[bone])
			end
		end
	end
	-- "root" lezy w srodku modelu i jest obrocony razem z nim, wiec od niego licza sie wszystkie polozenia
	local root = rootPart:FindFirstChild("root") :: Bone
	bind[root], spot[root], at.root = Vector3.zero, Vector3.zero, root
	table.insert(order, root)
	walk(root, Vector3.zero)

	-- stale ustawienie: skrzydla, tulow, ogon
	local fixed: { [Bone]: CFrame } = {}
	for key, angles in info.pose or {} do
		local cf = turn(angles)
		if at[key] then
			fixed[at[key]] = cf
		else
			fixed[at[key .. ".L"]], fixed[at[key .. ".R"]] = cf, mirror(cf)
		end
	end
	local folded: { [string]: CFrame } = {}
	for _, wing in info.wing or {} do
		local whole = frame(wing.span, wing.top) * frame(wing.from, Vector3.yAxis):Inverse()
		folded[wing.bone] = whole
		local cf = if wing.under then folded[wing.under]:Inverse() * whole else whole
		fixed[at[wing.bone .. ".L"]], fixed[at[wing.bone .. ".R"]] = cf, mirror(cf)
	end

	-- nogi
	local legs = {}
	local tall = 0
	for _, names in LEGS do
		for side, mark in { ".L", ".R" } do
			local a, b, c = at[names[1] .. mark], at[names[2] .. mark], at[names[3] .. mark]
			if a and b and c then
				local long = (spot[a] - spot[c]).Magnitude
				tall = math.max(tall, spot[a].Y - spot[c].Y)
				table.insert(legs, { a = a, b = b, c = c, foot = spot[c] + Vector3.zAxis * names[3 + side] * long, one = bind[b], two = bind[c], knee = spot[b] - (spot[a] + spot[c]) / 2 })
			end
		end
	end
	local legOf = {}
	local skip = {}
	for _, leg in legs do
		legOf[leg.a] = leg
		skip[leg.b], skip[leg.c] = true, true
	end

	local loose = {} -- krople, pylek i planeta kraza dalej tak, jak w animacji
	for key, bone in at do
		loose[bone] = key:match("^drop%d") or key:match("^dust%d") or key == "planet"
	end

	-- glowy: glowna i ewentualne boczne, kazda ze swoja szyja
	local heads = {}
	local main = nil
	for _, key in { "head", "head1", "head2" } do
		local bone = at[key]
		if bone then
			local chain = { bone }
			local up = bone.Parent
			while up and up:IsA("Bone") and up.Name:match("^neck") do
				table.insert(chain, up)
				up = up.Parent
			end
			local head = { bone = bone, chain = chain, yaw = 0, pitch = 0, toYaw = 0, toPitch = 0, nextAt = 1.8 + #heads * 0.7, watch = true, limit = info.look or (if #chain > 1 then 34 else 20) }
			table.insert(heads, head)
			main = main or head
		end
	end
	local ears = {}
	for key, bone in at do
		if key:match("^ear%d?%.") and not key:match("^ear2") then
			table.insert(ears, { bone = bone, at = 1.5 + math.random() * 4, sign = if key:match("L$") then 1 else -1 })
		end
	end
	local tails = {}
	for n = 1, 5 do
		tails[n] = at["tail" .. n]
	end

	local calm = 1 / (1 + 0.09 * math.max(size - 1, 0)) -- ciezkie zwierzeta ruszaja sie wolniej
	local sway = info.sway or 1
	local body = at.body or at.hips or at.coil
	local written: { [Bone]: CFrame }, before: { [Bone]: CFrame } = {}, {}
	local seed = math.random() * 100

	-- Co teraz pokazuje animacja modelu, bez tego, co dolozylo stanie
	local function played(bone: Bone): CFrame
		local base = bone.Transform
		if written[bone] == base then
			base = before[bone] -- animacja nic nie zmienila od ostatniego razu
		end
		before[bone] = base
		return base
	end

	return function(t: number, dt: number, eye: Vector3?, share: number?)
		local all = share or 1
		local mixed = all < 1
		local extra: { [Bone]: CFrame } = {}
		local slow = t * calm
		local breath = math.sin(slow * 2.1)
		local shift = math.noise(slow * 0.32, seed) * 2 -- przenoszenie ciezaru z nogi na noge
		local lean = math.noise(slow * 0.27, seed + 9) * 2

		-- glowy
		local up = ease((t - 0.5) / 1.1) -- podnosi glowe znad jedzenia
		local pivot = creature:GetPivot()
		for n, head in heads do
			if t > head.nextAt then
				head.nextAt = t + (1.6 + math.random() * 2.6) / calm
				head.watch = n == 1 and math.random() < 0.62
				head.toYaw = (math.random() * 2 - 1) * head.limit
				head.toPitch = (math.random() * 14 - 5)
			end
			local yaw, pitch = head.toYaw, head.toPitch
			if head.watch and eye then
				local to = pivot:PointToObjectSpace(eye) - spot[head.bone]
				local aside = math.deg(math.atan2(-to.X, -to.Z))
				if math.abs(aside) < head.limit * 2 + 20 then -- za plecy sie nie oglada
					yaw = math.clamp(aside, -head.limit, head.limit)
					pitch = math.clamp(math.deg(math.atan2(to.Y, Vector2.new(to.X, to.Z).Magnitude)), -8, 12)
				end
			end
			local follow = 1 - math.exp(-dt * 5 * calm)
			head.yaw += (yaw - head.yaw) * follow
			head.pitch += (pitch - head.pitch) * follow
			local parts = #head.chain
			local down = -30 * (1 - up) * math.min(head.limit / 20, 1)
			for _, bone in head.chain do
				extra[bone] = turn({ (head.pitch * up + down + breath * 1.1) / parts, head.yaw * up / parts, -head.yaw * up * 0.12 / parts })
			end
		end
		-- przezuwa ostatni kes
		if t < 1.7 then
			local open = math.max(math.sin(t * 11), 0) * 12 * (1 - ease((t - 1.2) / 0.5))
			for _, key in { "jaw", "jaw1", "jaw2" } do
				if at[key] then
					extra[at[key]] = turn({ -open, 0, 0 })
				end
			end
		end
		for _, ear in ears do
			local x = (t - ear.at) / 0.32
			if x > 1 then
				ear.at = t + 1.5 + math.random() * 5
			elseif x > 0 then
				extra[ear.bone] = turn({ -10 * math.sin(x * math.pi), 0, ear.sign * 16 * math.sin(x * math.pi * 2) })
			end
		end
		for n, bone in tails do
			extra[bone] = turn({ math.sin(slow * 1.3 - n * 0.6) * 1.6, math.sin(slow * 1.05 - n * 0.7) * (2 + n), 0 })
		end
		if info.wing or info.pose then -- skrzydla lekko unosza sie z oddechem
			for _, key in { "w1", "v1" } do
				local left, right = at[key .. ".L"], at[key .. ".R"]
				if left and right then
					local cf = turn({ 0, 0, -breath * 1.3 - math.max(math.noise(slow * 0.5, seed + 3) - 0.3, 0) * 14 })
					extra[left], extra[right] = cf, mirror(cf)
				end
			end
		end
		if name == "Jellyfish Ghost" then
			for key, bone in at do
				local arm, part = key:match("^te(%d)_(%d)$")
				if not arm then
					arm, part = key:match("^or(%d)_(%d)$")
				end
				if arm then
					local wave = math.sin(slow * 1.7 + tonumber(arm) * 1.05 - tonumber(part) * 0.8) * 4
					extra[bone] = turn({ wave, 0, wave * 0.7 })
				elseif key:match("^sk%d$") then
					local out = v(spot[bone].X, 0, spot[bone].Z).Unit
					extra[bone] = CFrame.fromAxisAngle(Vector3.yAxis:Cross(out), math.rad(5 * breath))
				end
			end
		end

		-- od tulowia do koncowek; place = gdzie kosc jest w modelu
		local place: { [Instance]: CFrame } = { [rootPart] = CFrame.identity }
		for _, bone in order do
			local mother = place[bone.Parent :: Instance]
			if skip[bone] then
				continue -- noga jest juz ulozona razem z biodrem
			end
			local leg = legOf[bone]
			if leg then
				local hip = mother * bind[bone]
				local to = leg.foot - hip
				local one, two = leg.one.Magnitude, leg.two.Magnitude
				local far = math.clamp(to.Magnitude, math.abs(one - two) + 0.01, (one + two) * 0.999)
				local way = to.Unit
				local side = leg.knee - way * leg.knee:Dot(way)
				side = if side.Magnitude > 0.001 then side.Unit else v(0, 0, -1)
				local along = (one * one - two * two + far * far) / (2 * far)
				local knee = way * along + side * math.sqrt(math.max(one * one - along * along, 0))
				local first = between(leg.one, knee)
				local second = between(leg.two, way * far - knee)
				local wanted = { [leg.a] = mother.Rotation:Inverse() * first, [leg.b] = first:Inverse() * second, [leg.c] = second:Inverse() }
				for part, cf in wanted do
					if mixed then
						part.Transform = played(part):Lerp(cf, all)
						written[part] = part.Transform
					else
						played(part)
						part.Transform = cf
						written[part] = part.Transform
					end
				end
				place[leg.a] = CFrame.new(hip) * first
				place[leg.b] = CFrame.new(hip + knee) * second
				place[leg.c] = CFrame.new(hip + way * far)
				continue
			end
			local anim = played(bone)
			local base = if info.still and not loose[bone] then CFrame.identity else anim
			local cf = base * (fixed[bone] or CFrame.identity) * (extra[bone] or CFrame.identity)
			if bone == root and info.y then
				cf += Vector3.yAxis * info.y * scale
			elseif bone == body then
				if creature:GetAttribute("Moves") == "float" then
					cf = cf.Rotation -- nie unosi sie, tylko dotyka ziemi
				end
				if tall > 0 then
					local drop = tall * (-0.035 + 0.012 * breath)
					cf = CFrame.new(shift * 0.05 * tall * sway, drop, lean * 0.03 * tall * sway) * cf * turn({ lean * 0.8, 0, -shift * 1.3 * sway })
				elseif info.still then
					cf *= turn({ breath * 0.7, 0, shift * 0.8 })
				end
			end
			bone.Transform = if mixed then anim:Lerp(cf, all) else cf
			written[bone] = bone.Transform
			place[bone] = mother * CFrame.new(bind[bone]) * cf
		end
	end
end

-- Uruchamia stanie. owner = zwierze z Ghosts.make, size = Ghosts.sizeOf(waga). Konczy sie, gdy zwierze znika.
function Stance.start(owner: Model, name: string, size: number)
	local creature = owner:FindFirstChild("Creature") :: Model?
	if not creature then
		return
	end
	local step = Stance.build(creature, name, size)
	local t = 0
	local loop: RBXScriptConnection
	loop = RunService.PreSimulation:Connect(function(dt)
		if not creature:IsDescendantOf(workspace) then
			loop:Disconnect()
			return
		end
		t += dt
		step(t, dt, workspace.CurrentCamera.CFrame.Position)
	end)
end

return Stance
