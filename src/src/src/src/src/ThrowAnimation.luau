-- Animacja rzutu cukierkiem (postacie R15). Kazdy gracz liczy ja u siebie dla rzucajacego,
-- bo ustawienie stawow (Transform) nie przesyla sie miedzy graczami.
local RunService = game:GetService("RunService")

local Food = require(script.Parent)

local ThrowAnimation = {}

-- Ruch rzutu R15. Wspólny czas wypuszczenia przedmiotu dla wszystkich klientów.
local KEYS = {}
local poses = {
 {0, 0,0,0, 0,0,0, 24,0,-8,68, 15,0,-10,30, 8,-9,6,-9},
 {.34,-13,-10,0, -26,-14,-5,38,0,-16,72, 40,0,16,62, 62,-98,48,-78},
 {.67,-5,-19,0,-10,-23,-9,45,-8,55,90, 67,0,10,26, 47,-62,26,-46},
 {1.19,7,-24,0,12,-32,-6,150,-8,58,50, 66,0,-13,8, 86,-95,6,-23},
 {1.54,11,-34,0,19,-44,-7,174,-8,60,58, 74,0,-17,6, 98,-104,10,-32},
 {1.69,-4,-14,0,4,-34,-8,160,-4,50,78, 50,0,-10,28, 38,-34,-14,-14},
 {1.8,-8,9,0,-13,13,6,126,0,10,9, -18,0,-24,41,37,-32,-18,-22},
 {1.98,-15,21,0,-35,35,14,48,0,-28,15, -36,0,-28,33,45,-53,-31,-55},
 {2.36,-7,11,0,-15,10,3,33,0,-18,25, -19,0,-20,32,28,-33,-11,-19},
 {2.84,0,0,0,0,0,0,10,0,8,14,10,0,-8,14,8,-9,6,-9},
}
for _, v in ipairs(poses) do
	local t,x,y,z,wx,wy,wz,rx,ry,rz,elbow,lx,ly,lz,other,lh,lk,rh,rk = table.unpack(v)
	local pose = {
		Root = {x,y,z}, Waist = {wx,wy,wz}, Neck = {-.73*(x+wx),-.8*(y+wy),-.7*wz},
		RightShoulder = {rx,ry,rz}, RightElbow = {elbow,0,0}, RightWrist = {-18,0,0},
		LeftShoulder = {lx,ly,lz}, LeftElbow = {other,0,0},
		LeftHip = {lh-x,-y*.75,-12}, LeftKnee = {lk,0,0}, LeftAnkle = {-lh-lk,0,10},
		RightHip = {rh-x,-y*.55,11}, RightKnee = {rk,0,0}, RightAnkle = {math.clamp(-rh-rk,-30,30),0,-10},
	}
	table.insert(KEYS,{time = t * Food.WINDUP / 1.8, weight = (t==0 or t==2.84) and 0 or 1, pose = pose})
end

local function ease(x: number): number
	return x * x * (3 - 2 * x)
end

local function angles(pose, name: string): Vector3
	local a = pose[name]
	return if a then Vector3.new(a[1], a[2], a[3]) else Vector3.zero
end

local playing: { [Model]: RBXScriptConnection } = {}

-- keys: inny ruch zapisany tak samo jak KEYS (np. zamach kijem)
function ThrowAnimation.play(character: Model, keys: any?)
	local KEYS = keys or KEYS
	local names = {}
	for _, key in KEYS do
		for name in key.pose do
			names[name] = true
		end
	end
	if playing[character] then
		playing[character]:Disconnect()
	end
	local joints = {}
	for _, item in character:GetDescendants() do
		if names[item.Name] and (item:IsA("AnimationConstraint") or item:IsA("Motor6D")) then
			joints[item.Name] = item
		end
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local unit = root and root.Size.Y / 2.76 or 1
	local started = os.clock()
	local connection
	connection = RunService.PreSimulation:Connect(function()
		local t = os.clock() - started
		local last = KEYS[#KEYS]
		if t >= last.time or not character.Parent then
			connection:Disconnect()
			if playing[character] == connection then
				playing[character] = nil
			end
			return
		end
		local n = 1
		while KEYS[n + 1].time <= t do
			n += 1
		end
		local a, b = KEYS[n], KEYS[n + 1]
		local x = (t - a.time) / (b.time - a.time)
		x = if b.fast then x * x else ease(x)
		local weight = math.lerp(a.weight, b.weight, x)
		-- na poczatku i na koncu poza sie nie zmienia, tylko przechodzi z i do zwyklego ruchu postaci
		local from = if a.weight == 0 then b.pose else a.pose
		local to = if b.weight == 0 then a.pose else b.pose
		for name, joint in joints do
			local turn
			if keys then
				turn = angles(from, name):Lerp(angles(to, name), x)
			else
				-- plynna krzywa przez wszystkie pozy: ruch nie zatrzymuje sie na kazdej z nich
				local before, after = KEYS[n - 1], KEYS[n + 2]
				local p0, p1 = angles(from, name), angles(to, name)
				local span = b.time - a.time
				local m0 = if before and before.weight > 0 then (p1 - angles(before.pose, name)) * (span / (b.time - before.time)) else Vector3.zero
				local m1 = if after and after.weight > 0 then (angles(after.pose, name) - p0) * (span / (after.time - a.time)) else Vector3.zero
				local u = math.clamp((t - a.time) / span, 0, 1)
				local u2, u3 = u * u, u * u * u
				turn = p0 * (2*u3 - 3*u2 + 1) + m0 * (u3 - 2*u2 + u) + p1 * (3*u2 - 2*u3) + m1 * (u3 - u2)
				-- miesnie drza, gdy zbiera sie energia
				local power = math.clamp((t - 0.7) / 0.7, 0, 1) * (if t < Food.WINDUP * 0.85 then 1 else 0)
				turn += Vector3.new(math.sin(t * 71), math.sin(t * 57), 0) * power * 0.9
			end
			local goal = CFrame.fromOrientation(math.rad(turn.X), math.rad(turn.Y), math.rad(turn.Z))
			if not keys and name == "Root" then
				local u = t * 1.8 / Food.WINDUP
				local function phase(start, finish)
					return ease(math.clamp((u-start)/(finish-start),0,1))
				end
				local crouch = 1.25*phase(0,.34)*(1-phase(.34,1.05))
				local reach = phase(1.54,1.95)*(1-phase(2.07,2.84))
				local sway = .33*phase(.38,1.22)-.62*phase(1.51,1.9)
				goal = CFrame.new(Vector3.new(sway,-.66*crouch-.41*reach,-.79*reach)*unit) * goal
			end
			joint.Transform = joint.Transform:Lerp(goal, weight)
		end
	end)
	playing[character] = connection
end

function ThrowAnimation.isPlaying(character: Model): boolean
	return playing[character] ~= nil
end

return ThrowAnimation
