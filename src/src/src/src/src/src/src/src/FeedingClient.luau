-- Sterowanie lokalnym rzutem, pomijaniem i powrotem do gry.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local foodModule = ReplicatedStorage:WaitForChild("Food")
local Food = require(foodModule)
local Ghosts = require(ReplicatedStorage:WaitForChild("Ghosts"))
local ThrowShow = require(foodModule:WaitForChild("ThrowShow"))
local PowerThrow = require(foodModule:WaitForChild("PowerThrow"))
local Balance = require(ReplicatedStorage:WaitForChild("Balance"))
local ThrowAnimation = require(foodModule:WaitForChild("ThrowAnimation"))
local Sfx = require(ReplicatedStorage:WaitForChild("Sfx"))
local GameSettings = require(ReplicatedStorage:WaitForChild("GameSettings"))
local throwFood = foodModule:WaitForChild("ThrowFood")
local skipScene = foodModule:WaitForChild("SkipScene")
local foodThrown = foodModule:WaitForChild("FoodThrown")
local inputs = ReplicatedStorage:WaitForChild("Inputs")
local context = inputs:WaitForChild("FeedingContext")
local throwAction = context:WaitForChild("Throw")
local continueContext = inputs:WaitForChild("ContinueContext")
local continueAction = continueContext:WaitForChild("Continue")

local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("FeedingGui")
local hint = gui:WaitForChild("Hint")
local button = gui:WaitForChild("ThrowButton")
local ThrowRing = require(foodModule:WaitForChild("ThrowRing"))
local ring = ThrowRing.new(gui)
local bar = ring.frame
local result = gui:WaitForChild("Result")
local comboLabel = gui:WaitForChild("Combo")
local flash = ring.flash
local BAR_HOME = UDim2.new(0.5, 0, 1, -76) -- nad paskiem ekwipunku
bar.Position = BAR_HOME
throwAction:WaitForChild("TouchBinding").UIButton = button

local catchGui = playerGui:WaitForChild("CatchGui")
local card = catchGui:WaitForChild("Card")
local continueLabel = catchGui:WaitForChild("Continue")
local clickArea = catchGui:WaitForChild("ClickArea")
local topLid, bottomLid = catchGui:WaitForChild("Top"), catchGui:WaitForChild("Bottom")

local GRADES = {
	Excellent = { text = "EXCELLENT!", color = Color3.fromRGB(64, 224, 208), size = 1.45 },
	Perfect = { text = "PERFECT!", color = Color3.fromRGB(110, 240, 110), size = 1.25 },
	Good = { text = "GOOD!", color = Color3.fromRGB(255, 220, 90) },
	Weak = { text = "WEAK...", color = Color3.fromRGB(255, 130, 115) },
}
-- Dzwieki trafienia: { nagranie, szybkosc odtwarzania (wysokosc), glosnosc }
local LOW_NOTE, HIGH_NOTE = "rbxassetid://92005223886431", "rbxassetid://72644163309528"
local NOTES = {
	Weak = { LOW_NOTE, 0.5, 0.5 },
	Good = { LOW_NOTE, 1, 0.6 },
	Perfect = { HIGH_NOTE, 1, 0.7 },
	Excellent = { HIGH_NOTE, 1.5, 0.8 },
}
local STREAK_NOTES = { 1, 1.122, 1.26, 1.335, 1.5 } -- z kazdym krokiem serii dzwiek jest wyzszy (do, re, mi, fa, sol)
local COMBO_COLORS = {
	[2] = Color3.fromRGB(255, 226, 90),
	[3] = Color3.fromRGB(255, 178, 60),
	[4] = Color3.fromRGB(255, 120, 90),
	[5] = Color3.fromRGB(255, 110, 230),
}
local SHAKE_TIME = 0.35
local CARD_DELAY = 0.6 -- po tylu sekundach mozna kliknac, zeby zamknac karte
local RETURN_TIME = 0.6 -- powrot kamery do gracza

-- SKIP prowadzi prosto do podsumowania.
local Ui = require(ReplicatedStorage:WaitForChild("Ui"))
local skipGui = Instance.new("ScreenGui")
skipGui.Name = "SkipGui"
skipGui.ResetOnSpawn = false
skipGui.Enabled = false
skipGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
skipGui.DisplayOrder = catchGui.DisplayOrder + 1
skipGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
skipGui.Parent = playerGui
local skipButton, skipLabel = Ui.button(skipGui, "SKIP", Ui.BLUE, UDim2.new(1, -12, 1, -12), UDim2.fromOffset(111, 40))
skipButton.Name = "Skip"
skipButton.AnchorPoint = Vector2.new(1, 1)

local skipping = false
local sceneOn = false -- trwa czesc sceny, ktora mozna pominac
local function showSkip()
	local pad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
	skipLabel.Text = if pad then `{(UserInputService:GetStringForKeyCode(Enum.KeyCode.ButtonA):gsub("^Button", ""))}: SKIP` else "SKIP"
	skipGui.Enabled = sceneOn and not skipping
	continueContext.Enabled = skipGui.Enabled and pad -- na padzie ten sam przycisk potem zamyka karte
end
local function skip()
	if sceneOn and not skipping then
		skipping = true
		skipScene:FireServer()
		showSkip()
	end
end
local function setScene(on: boolean)
	sceneOn = on
	showSkip()
end
skipButton.Activated:Connect(skip)
continueAction.Pressed:Connect(skip)

local lastThrow = 0
local watching = false -- trwa scena z moim cukierkiem
local myBar = Food.barOf(player) -- pasek, na ktory gracz teraz patrzy
local shakenAt, shake = -1, 0 -- kiedy pasek zaczal drzec i jak mocno (w pikselach)
local frozenUntil = 0 -- po rzucie znacznik na chwile staje, zeby bylo widac trafienie

local function ease(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local speaker = Instance.new("AudioDeviceOutput")
speaker.Name = "ThrowSpeaker"
speaker.Player = player
speaker.Parent = script
local players = {}
for _, asset in { LOW_NOTE, HIGH_NOTE } do
	local note = Instance.new("AudioPlayer")
	note.Asset = asset
	note.Parent = speaker
	local wire = Instance.new("Wire")
	wire.SourceInstance, wire.TargetInstance = note, speaker
	wire.Parent = note
	players[asset] = note
end

local function playNote(grade: string, streak: number)
	local info = NOTES[grade]
	local note = players[info[1] ]
	note:Stop()
	note.TimePosition = 0
	note.PlaybackSpeed = info[2] * (STREAK_NOTES[streak] or 1)
	note.Volume = info[3] * Sfx.level()
	note:Play()
	if grade == "Excellent" then
		Sfx.excellent(streak)
	end
end

-- Powieki duszka: 0 = zamkniete, 1 = calkiem otwarte
local function setLids(open: number)
	local size = UDim2.fromScale(1, (1 - math.clamp(open, 0, 1)) / 2)
	topLid.Size, bottomLid.Size = size, size
end

-- Cukierek znika z dloni rzucajacego. Zwraca miejsce, z ktorego wylatuje.
local function leaveHand(character: Model?): Vector3?
	local candy = character and character:FindFirstChild("Candy")
	if candy then
		for _, part in candy:GetDescendants() do
			if part:IsA("BasePart") then
				part.LocalTransparencyModifier = 1
			elseif part:IsA("Light") then
				part.Enabled = false
			end
		end
	end
	local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
	return hand and hand.Position
end

-- Podloga i sciany swiatow, ktore zostaja widoczne, gdy pokazujemy duszka
local SHELL = {
	Pole = true, Wypustki4x4 = true, Sciana = true, Wierzch = true, Zwis = true,
	Granica = true, Brzeg = true, Woda = true, Krater = true, Filar = true, Plama = true,
	Kryjowka = true,
}

-- Granice klocka w ukladzie swiatow
local function boundsOf(part: BasePart, space: CFrame): (Vector3, Vector3)
	local cf = space:ToObjectSpace(part.CFrame)
	local half = part.Size / 2
	local x, y, z = cf.XVector * half.X, cf.YVector * half.Y, cf.ZVector * half.Z
	local reach = x:Abs() + y:Abs() + z:Abs()
	return cf.Position - reach, cf.Position + reach
end

local function overlaps(low1: Vector3, high1: Vector3, low2: Vector3, high2: Vector3): boolean
	return low1.X < high2.X and high1.X > low2.X
		and low1.Y < high2.Y and high1.Y > low2.Y
		and low1.Z < high2.Z and high1.Z > low2.Z
end

-- Chowa u tego gracza drzewa, budowle i skaly z podanego miejsca, zawsze w calosci:
-- razem z kazdym klockiem, ktory sie z nimi styka. Zwraca funkcje, ktora je przywraca.
-- blocks: zamiast miejsca wybiera klocki (srodek i rozmiar w ukladzie swiatow); wtedy znikaja tez slupy.
local function hideScenery(worlds: Model, low: Vector3?, high: Vector3?, blocks: ((CFrame, Vector3) -> boolean)?, middle: number?): () -> ()
	local space = worlds:GetPivot()
	local left, hidden = {}, {}
	for _, part in worlds:GetDescendants() do
		if part:IsA("BasePart") and (not SHELL[part.Name] or (blocks and part.Name == "Filar")) then
			local at = space:PointToObjectSpace(part.Position)
			if middle and math.abs(at.Z - middle) > 270 then
				continue -- za daleko, zeby cokolwiek zaslonic
			end
			if math.abs(at.X) > worlds.Size.X / 2 - 9 then
				continue -- to, co rosnie na scianach i ich polkach, nigdy nie zaslania duszka
			end
			local a, b = boundsOf(part, space)
			table.insert(left, { part = part, low = a, high = b })
		end
	end
	local queue = {}
	if low and high then
		table.insert(queue, { low = low, high = high })
	end
	if blocks then
		for _, item in left do
			if blocks(space:ToObjectSpace(item.part.CFrame), item.part.Size) then
				table.insert(queue, item)
			end
		end
	end
	while #queue > 0 do
		local area = table.remove(queue)
		for n = #left, 1, -1 do
			local item = left[n]
			if overlaps(item.low, item.high, area.low, area.high) then
				left[n] = left[#left]
				left[#left] = nil
				item.part.LocalTransparencyModifier = 1
				table.insert(hidden, item.part)
				table.insert(queue, item)
			end
		end
	end
	return function()
		for _, part in hidden do
			part.LocalTransparencyModifier = 0
		end
	end
end

-- Odsłaniamy tylko miejsce prezentacji i przywracamy je po zakończeniu.
local function clearStage(point, width, distance, back)
	local worlds = workspace.Worlds
	local at = worlds:GetPivot():PointToObjectSpace(point)
	return hideScenery(worlds,
		Vector3.new(at.X - width, -worlds.Size.Y/2, at.Z - back),
		Vector3.new(at.X + width, worlds.Size.Y/2, at.Z + distance + 5),
		nil, at.Z)
end

-- Kierunek od gracza do miejsca pod kursorem, a na telefonie i padzie kierunek kamery
local function aimDirection(root: BasePart): Vector3
	local camera = workspace.CurrentCamera
	if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
		local mouse = UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 1200, Food.rayParams())
		return (if hit then hit.Position else ray.Origin + ray.Direction * 1200) - root.Position
	end
	return camera.CFrame.LookVector
end

local shownResult = 0
local function showText(text: string, color: Color3, size: number, seconds: number)
	shownResult += 1
	local shown = shownResult
	result.Text = text
	result.TextColor3 = color
	result.Visible = true
	local scale = result:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = result
	scale.Scale = 0.5
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = size }):Play()
	task.delay(seconds, function()
		if shown == shownResult then
			result.Visible = false
		end
	end)
end

-- Napis serii nad paskiem: "COMBO x3  +14 studs"
local function showCombo(streak: number, pop: boolean?)
	comboLabel.Visible = streak >= 2
	if streak < 2 then
		return
	end
	local more = Food.streakDistance(streak)
	local top = if streak == Food.MAX_STREAK then " MAX" else ""
	comboLabel.Text = `COMBO x{streak}{top}  <font size="20" color="#FFFFFF">+{more} studs</font>`
	comboLabel.TextColor3 = COMBO_COLORS[streak]
	if pop then
		comboLabel.Pop.Scale = 1.5
		TweenService:Create(comboLabel.Pop, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end
end

-- Trafienie: napis, blysk paska w kolorze trafienia, drzenie i dzwiek
local function showHit(grade: string, before: number)
	local info = GRADES[grade]
	local streak = Food.nextStreak(before, grade)
	showText(info.text, info.color, info.size or 1, 0.9)
	showCombo(streak, true)
	if before >= 2 and streak == 0 then
		comboLabel.Visible = true
		comboLabel.Text = "COMBO LOST"
		comboLabel.TextColor3 = Color3.fromRGB(205, 205, 215)
	end
	flash.Color = info.color:Lerp(Color3.new(1, 1, 1), 0.35)
	local shaking = GameSettings.get(player, "shake")
	if shaking then
		flash.Transparency = 0.1
		TweenService:Create(flash, TweenInfo.new(0.4), { Transparency = 1 }):Play()
	end
	ring.edge(info.color)
	shakenAt, shake = os.clock(), if not shaking then 0 elseif grade == "Excellent" then 12 elseif grade == "Perfect" then 9 else 5
	playNote(grade, streak)
end

-- Główny przycisk zatwierdza wynik również na padzie i ekranie dotykowym.
local connections = {}
local function disconnectCard()
	for _,connection in ipairs(connections) do connection:Disconnect() end
	table.clear(connections)
end

local function showCard()
	setScene(false)
	disconnectCard()
	local input = UserInputService.PreferredInput
	if input == Enum.PreferredInput.Touch then
		continueLabel.Text = "Tap anywhere to continue"
	elseif input == Enum.PreferredInput.Gamepad then
		continueLabel.Text = `Press {(UserInputService:GetStringForKeyCode(Enum.KeyCode.ButtonA):gsub("^Button", ""))} to continue`
	else
		continueLabel.Text = "Click anywhere to continue"
	end

	-- Klikniecia sprzed pokazania napisu sie nie licza, zeby rzut nie zamknal karty.
	local opened = os.clock()
	local done = false
	local function close()
		if os.clock() - opened >= CARD_DELAY then
			done = true
			for _, connection in connections do
				connection:Disconnect()
			end
		end
	end
	clickArea.Visible = true
	continueContext.Enabled = true
	table.insert(connections, clickArea.Activated:Connect(close))
	table.insert(connections, continueAction.Pressed:Connect(close))
	return function()
		continueLabel.Visible = os.clock() - opened >= CARD_DELAY
		return done
	end
end

local function hideCard()
	disconnectCard()
	card.Visible = false
	continueLabel.Visible = false
	clickArea.Visible = false
	continueContext.Enabled = false
	catchGui.Enabled = false
	setLids(1)
end

-- Pokazuje aktualny pasek: miejsce strefy i serie
local function showBar()
	myBar = Food.barOf(player)
	ring.edge()
	bar.Position = BAR_HOME
	showCombo(myBar.streak)
end

-- Nowy gracz widzi, ze pierwsze rzuty maja wieksze szczescie, o ile wieksze i ile ich zostalo
local luckLabel = comboLabel:Clone()
luckLabel.Name = "BeginnerLuck"
luckLabel.Pop:Destroy()
luckLabel.RichText = true
luckLabel.TextColor3 = Color3.fromRGB(120, 255, 130)
luckLabel.Position = UDim2.new(0.5, 0, 1, -236)
luckLabel.Size = UDim2.new(0.8, 0, 0, 50)
luckLabel.Visible = false
luckLabel.Parent = gui

-- Zmniejszona moc rzutu (z ustawien) widac przy rzucaniu, zeby nikt o niej nie zapomnial
local limitLabel = luckLabel:Clone()
limitLabel.Name = "ThrowLimit"
limitLabel.TextColor3 = Color3.fromRGB(255, 196, 84)
limitLabel.AnchorPoint = Vector2.new(0.5, 0)
limitLabel.Position = hint.Position + UDim2.fromOffset(0, 46)
limitLabel.Size = UDim2.new(0.8, 0, 0, 26)
limitLabel.TextWrapped = false
limitLabel.Parent = gui
local function showLimit()
	local power, limited = Food.powerOf(player)
	limitLabel.Visible = limited and not watching
	if limited then
		limitLabel.Text = `Throw Power: {Ghosts.short(power)} <font color="#FFFFFF">of {Ghosts.short(player.leaderstats.Power.Value)}  (Settings)</font>`
	end
end
GameSettings.changed(player, "throwPower", showLimit)
task.spawn(function()
	player:WaitForChild("leaderstats"):WaitForChild("Power").Changed:Connect(showLimit)
	showLimit()
end)

-- Wskaznik zalezy od wysokosci ekranu, a napisy stoja nad nim
local function fitRing()
	local size = math.clamp(gui.AbsoluteSize.Y * 0.28, 140, 215)
	ring.scale.Scale = size / 240
	local top = size + 76
	comboLabel.Position = UDim2.new(0.5, 0, 1, -top - 8)
	result.Position = UDim2.new(0.5, 0, 1, -top - 50)
	luckLabel.Position = UDim2.new(0.5, 0, 1, -top - 46)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitRing)
fitRing()

-- Na telefonie mozna tez stuknac w sam wskaznik
local tapArea = Instance.new("TextButton")
tapArea.Name = "TapArea"
tapArea.BackgroundTransparency = 1
tapArea.Text = ""
tapArea.Size = UDim2.fromScale(1, 1)
tapArea.ZIndex = 20
tapArea.Visible = false
tapArea.Parent = bar
local tapBinding = Instance.new("InputBinding")
tapBinding.UIButton = tapArea
tapBinding.Parent = throwAction

local function refresh()
	local left, luck = player:GetAttribute("LuckyThrows") or 0, Balance.BEGINNER
	luckLabel.Visible = left > 0 and not watching
	luckLabel.Text = `BEGINNER'S LUCK: {left} {if left == 1 then "throw" else "throws"} left<br/><font color="#FFFFFF">x{luck.mutation} mutations   x{luck.heavy} heavy animals   x{luck.rare} rarer animals</font>`
	local inside = player:GetAttribute("InFeedZone") == true
	context.Enabled = inside and not watching
	gui.Enabled = inside or watching
	bar.Visible = not watching or os.clock() < frozenUntil
	hint.Visible = not watching and not player:GetAttribute("Tutorial") -- samouczek ma wlasna podpowiedz
	comboLabel.Visible = comboLabel.Visible and bar.Visible
	showLimit()
	if not watching then
		showBar()
	end
	local input = UserInputService.PreferredInput
	button.Visible = input == Enum.PreferredInput.Touch and not watching
	tapArea.Visible = button.Visible
	if input == Enum.PreferredInput.Touch then
		hint.Text = "Tap on the rainbow to throw far!"
	elseif input == Enum.PreferredInput.Gamepad then
		hint.Text = "Press " .. (UserInputService:GetStringForKeyCode(Enum.KeyCode.ButtonR2):gsub("^Button", "")) .. " on the rainbow!"
	else
		hint.Text = "Click on the rainbow to throw far!"
	end
end

local answer = nil
local function throwAndWatch(character: Model, root: BasePart, humanoid: Humanoid, direction: Vector3)
	watching, skipping, answer = true, false, nil
	refresh()
	local camera = workspace.CurrentCamera
	local original = camera.CFrame
	local offset = original.Position - root.Position
	local speed, turning = humanoid.WalkSpeed, humanoid.AutoRotate
	local scope = ThrowShow.open(player, catchGui.DisplayOrder)
	local function alive()
		return player.Character == character and root.Parent ~= nil and humanoid.Health > 0 and workspace.CurrentCamera == camera
	end
	local movementRestored = false
	local function freeMovement()
		if movementRestored then return end
		movementRestored = true
		if humanoid.Parent then humanoid.WalkSpeed, humanoid.AutoRotate = speed, turning end
	end
	local ok, problem = xpcall(function()
		camera.CameraType = Enum.CameraType.Scriptable
		setLids(1)
		catchGui.Enabled = true
		card.Visible = false
		humanoid.WalkSpeed, humanoid.AutoRotate = 0, false
		scope.power = PowerThrow.begin(scope.folder, character, root, humanoid, direction, player)
		ThrowAnimation.play(character)
		Sfx.play("Swing")
		local facing = root.CFrame.Rotation
		local began = os.clock()
		local afterClick = false
		while alive() do
			local t = os.clock() - began
			if (answer and t >= Food.WINDUP) or t > Food.WINDUP + 2 then break end
			if not afterClick and t > .65 then
				afterClick = true
				refresh()
				if not GameSettings.get(player,"alwaysSkip") then setScene(true) end
			end
			local x = ease(t / .23)
			root.CFrame = CFrame.new(root.Position) * facing:Lerp(CFrame.lookAlong(Vector3.zero,direction),x)
			root.AssemblyLinearVelocity *= Vector3.yAxis
			local elapsed = math.min(t,Food.WINDUP)
			scope.power.step(elapsed)
			local goal, fov = scope.power.camera(elapsed)
			camera.CFrame = original:Lerp(goal,x)
			camera.Focus = CFrame.new(root.Position)
			camera.FieldOfView = scope.fov + (fov - scope.fov)*x
			RunService.PreRender:Wait()
		end
		freeMovement()
		if not alive() then return end
		local info = answer
		if info then
			if GameSettings.get(player,"alwaysSkip") then
				sceneOn = true
				skip()
			end
			local origin = scope.power.hand()
			leaveHand(character)
			ThrowShow.play(scope,info,origin,alive,function() return skipping end,showCard,clearStage)
			if not info.ghost then Sfx.play("Note",.5,.6) showText("MISSED!", GRADES.Weak.color,1,1.2) end
		end
	end,debug.traceback)
	freeMovement()
	setScene(false)
	hideCard()
	local endShot, endFov = camera.CFrame, camera.FieldOfView
	scope:clear()
	if not ok then
		warn("Animacja rzutu: "..tostring(problem))
		if answer and not skipping then skipScene:FireServer() end
	end
	if alive() then
		local t = 0
		while t < RETURN_TIME and alive() do
			t += RunService.PreRender:Wait()
			local blend = ease(t / RETURN_TIME)
			camera.CFrame = endShot:Lerp(CFrame.new(root.Position+offset)*original.Rotation,blend)
			camera.FieldOfView = endFov + (scope.fov-endFov)*blend
		end
	end
	if camera.Parent then
		camera.FieldOfView = scope.fov
		camera.CameraType = Enum.CameraType.Custom
		local now = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if now then camera.CameraSubject = now end
	end
	watching = false
	answer = nil
	refresh()
end

-- Klikniecie w przycisk albo okno nie jest rzutem
local mouse = player:GetMouse()
local function isOverGui(): boolean
	if UserInputService.PreferredInput ~= Enum.PreferredInput.KeyboardAndMouse then
		return false
	end
	for _, item in player.PlayerGui:GetGuiObjectsAtPosition(mouse.X, mouse.Y) do
		if item:IsA("GuiButton") or item.Active then
			return true
		end
	end
	return false
end

throwAction.Pressed:Connect(function()
	if isOverGui() then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if watching or not player:GetAttribute("InFeedZone") or not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	if os.clock() - lastThrow < Food.COOLDOWN then
		return
	end
	lastThrow = os.clock()
	local now = workspace:GetServerTimeNow()
	local wanted = aimDirection(root)
	throwFood:FireServer(wanted, now)
	ring.point(Food.markerAt(now, myBar), myBar.center)
	frozenUntil = os.clock() + 0.6
	showHit((Food.timing(now, myBar)), myBar.streak)
	throwAndWatch(character, root, humanoid, Food.direction(wanted, -workspace.Worlds:GetPivot().ZVector))
end)

foodThrown.OnClientEvent:Connect(function(info)
	if info.thrower == player then
		answer = info
	else
		-- Inni tez widza zamach, a cukierek wylatuje dopiero na jego koncu.
		local character = info.thrower and info.thrower.Character
		if character then
			ThrowAnimation.play(character)
		end
		task.wait(Food.WINDUP)
		local hand = leaveHand(character) or info.origin
		ThrowShow.observe(info, hand)
	end
end)

player:GetAttributeChangedSignal("LuckyThrows"):Connect(refresh)
player:GetAttributeChangedSignal("InFeedZone"):Connect(refresh)
player:GetAttributeChangedSignal("Tutorial"):Connect(refresh)
for _, name in { "BarCenter", "BarPeriod", "BarStreak" } do
	player:GetAttributeChangedSignal(name):Connect(function()
		if not watching then
			showBar()
		end
	end)
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
refresh()

RunService.PreRender:Connect(function()
	if gui.Enabled and os.clock() >= frozenUntil then
		ring.point(Food.markerAt(workspace:GetServerTimeNow(), myBar), myBar.center)
	end
	local left = 1 - (os.clock() - shakenAt) / SHAKE_TIME
	if left > 0 then
		local t = os.clock() * 70
		bar.Position = BAR_HOME + UDim2.fromOffset(math.sin(t) * shake * left, math.cos(t * 1.3) * shake * 0.5 * left)
	elseif shake > 0 then
		shake = 0
		bar.Position = BAR_HOME
	end
end)
